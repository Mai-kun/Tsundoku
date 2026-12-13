# Read-only local triage. Emit JSON, never raw event text, logs, paths or dumps.
[CmdletBinding()]
param(
    [ValidateRange(1, 365)] [int] $Days = 30,
    [string] $Executable,
    [string] $SessionLog
)
$ErrorActionPreference = 'Stop'
$appNames = @('Tsundoku.exe', 'tsundoku_flutter.exe')

function Get-VersionField([string] $Value) {
    if ($Value -match '^[0-9]{1,6}(\.[0-9]{1,6}){1,3}\z') { return $Value }
}

function Get-HexField([string] $Value) {
    if ($Value -match '^(?:0x)?([a-f0-9]{1,16})\z') {
        return '0x' + $Matches[1].ToLowerInvariant()
    }
}

function Get-CrashRecord($Event) {
    $record = [ordered]@{
        record = $Event.RecordId
        utc = $Event.TimeCreated.ToUniversalTime().ToString('o')
        id = $Event.Id
    }
    if ($Event.Id -eq 1026 -and $Event.ProviderName -eq '.NET Runtime') {
        if ($Event.Properties[0].Value -match '^Application: (Tsundoku(?:_flutter)?\.exe)\r?\n') {
            $record.application = $Matches[1]
            return $record
        }
        return
    }

    $module = $moduleVersion = $code = $offset = $null
    $fields = @{}
    foreach ($data in ([xml] $Event.ToXml()).Event.EventData.Data) {
        if ($data.Name) { $fields[$data.Name] = $data.InnerText }
    }
    if ($Event.Id -eq 1000 -and $Event.ProviderName -eq 'Application Error') {
        $app = $fields.AppName
        $version = $fields.AppVersion
        $module = $fields.ModuleName
        $moduleVersion = $fields.ModuleVersion
        $code = $fields.ExceptionCode
        $offset = $fields.FaultingOffset
        $record.processId = Get-HexField $fields.ProcessId
    } elseif ($Event.Id -eq 1001 -and $Event.ProviderName -eq 'Windows Error Reporting') {
        $app = $fields.P1
        $version = $fields.P2
        # The WER parameter order is signature-specific.
        if ($fields.EventName -in @('APPCRASH', 'BEX', 'BEX64')) {
            $record.signature = $fields.EventName
            $module = $fields.P4
            $moduleVersion = $fields.P5
            if ($fields.EventName -eq 'APPCRASH') {
                $code = $fields.P7
                $offset = $fields.P8
            } else {
                $code = $fields.P8
                $offset = $fields.P7
            }
        } else {
            $record.signature = 'other'
        }
    } else { return }
    if ($app -notin $appNames) { return }

    $record.application = $app
    $record.version = Get-VersionField $version
    if ($module -match '^[a-z0-9_.-]{1,100}\.(dll|exe)\z') { $record.module = $module }
    $record.moduleVersion = Get-VersionField $moduleVersion
    $record.exception = Get-HexField $code
    $record.offset = Get-HexField $offset
    return $record
}

$start = (Get-Date).AddDays(-$Days)
$result = [ordered]@{ sinceUtc = $start.ToUniversalTime().ToString('o') }
try {
    $result.events = @(Get-WinEvent -FilterHashtable @{
        LogName = 'Application'; Id = 1000, 1001, 1026; StartTime = $start
    } | ForEach-Object { Get-CrashRecord $_ })
} catch {
    if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }
    $result.events = @()
}

if ($Executable) {
    $file = Get-Item -LiteralPath $Executable
    if ($file.Name -notin $appNames) { throw 'Expected a Tsundoku executable' }
    $reader = [IO.BinaryReader]::new($file.OpenRead())
    try {
        if ($reader.ReadUInt16() -ne 0x5a4d) { throw 'Missing DOS signature' }
        $reader.BaseStream.Position = 60
        $reader.BaseStream.Position = $reader.ReadUInt32()
        if ($reader.ReadUInt32() -ne 0x4550) { throw 'Missing PE signature' }
        $machine = $reader.ReadUInt16()
        $result.suppliedBinary = [ordered]@{
            application = $file.Name
            version = Get-VersionField $file.VersionInfo.FileVersion
            architecture = switch ($machine) {
                34404 { 'x64' }
                43620 { 'arm64' }
                332 { 'x86' }
                default { 'other' }
            }
            sha256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
    } finally { $reader.Dispose() }
}

if ($SessionLog) {
    $result.session = @(foreach ($line in (Get-Content -LiteralPath $SessionLog -Encoding UTF8 -Tail 5000)) {
        if ($line -notmatch '^\[([0-9-]{10} [0-9:.]{12})\]') { continue }
        $timestamp = $Matches[1]
        $state = switch -Regex ($line) {
            'Tsundoku starting\.' { 'starting'; break }
            'System tray icon created' { 'tray-ready'; break }
            'Tsundoku API server listening' { 'listening'; break }
            'Tray: exit requested|Application is shutting down|POST /api/system/shutdown' { 'shutdown-requested'; break }
        }
        if ($state) { @{ localTime = $timestamp; state = $state } }
    })
}
$result | ConvertTo-Json -Depth 4
