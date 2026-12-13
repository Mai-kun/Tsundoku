# Synthetic event providers, no Windows log or file access.
$ErrorActionPreference = 'Stop'
function New-TestEvent($Id, $Provider, $Fields) {
    $event = [pscustomobject]@{
        Id = $Id
        ProviderName = $Provider
        RecordId = 42
        TimeCreated = [datetime] '2026-01-02T03:04:05Z'
        Fields = $Fields
        Properties = @(@{ Value = "Application: Tsundoku.exe`nPRIVATE" })
    }
    $event | Add-Member ScriptMethod ToXml {
        $items = foreach ($key in $this.Fields.Keys) {
            '<Data Name="{0}">{1}</Data>' -f $key, $this.Fields[$key]
        }
        "<Event><EventData>$items</EventData></Event>"
    }
    return $event
}

function Get-WinEvent($FilterHashtable) {
    New-TestEvent 1000 'Application Error' @{
        AppName = 'Tsundoku.exe'; AppVersion = '0.9.0.0'; ExceptionCode = 'C0000409'
        ModuleName = 'ucrtbase.dll'; FaultingOffset = '0x00123'; AppPath = 'C:\PRIVATE'
    }
    New-TestEvent 1001 'Windows Error Reporting' @{
        P1 = 'tsundoku_flutter.exe'; EventName = 'APPCRASH'; P7 = 'c0000005'
        P4 = 'C:\PRIVATE.dll'; P8 = '0065'; P9 = 'PRIVATE'
    }
    New-TestEvent 1001 'Windows Error Reporting' @{
        P1 = 'Tsundoku.exe'; EventName = 'BEX64'; P7 = '0067'; P8 = 'c0000409'
    }
    New-TestEvent 1001 'Windows Error Reporting' @{
        P1 = 'Tsundoku.exe'; EventName = 'PRIVATE'; P7 = 'deadbeef'
    }
    New-TestEvent 1026 '.NET Runtime' @{}
    New-TestEvent 1000 'Application Error' @{ AppName = 'Unrelated.exe' }
    New-TestEvent 1000 'Unrelated' @{ AppName = 'Tsundoku.exe' }
}

function Get-Content($LiteralPath, $Encoding, $Tail) {
    '[2026-01-02 03:04:05.001] Tsundoku starting. PRIVATE'
    '[2026-01-02 03:04:05.002] PRIVATE'
    '[2026-01-02 03:04:05.003] Tray: exit requested PRIVATE'
}

$json = & "$PSScriptRoot/collect_windows_crash.ps1" -SessionLog 'PRIVATE'
if ($json -match 'PRIVATE|Unrelated|deadbeef') { throw 'Unexpected event, path or log text' }
$result = $json | ConvertFrom-Json
$events = $result.events
if ($events.Count -ne 5 -or $events[0].exception -ne '0xc0000409' -or
    $events[0].module -ne 'ucrtbase.dll' -or $events[0].offset -ne '0x00123' -or
    $events[1].exception -ne '0xc0000005' -or $events[1].offset -ne '0x0065' -or
    $events[2].exception -ne '0xc0000409' -or $events[2].offset -ne '0x0067' -or
    $events[3].signature -ne 'other' -or $events[4].id -ne 1026) { throw 'Wrong event mapping' }
if (($result.session.state -join ',') -ne 'starting,shutdown-requested') { throw 'Wrong markers' }
Write-Output 'PASS: provider and process filters, APPCRASH/BEX64, redaction and session markers'
