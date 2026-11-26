$ErrorActionPreference = "Stop"

try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force } catch {}

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $Root

$BashCmd = Get-Command bash -ErrorAction SilentlyContinue
$BashExe = if ($BashCmd) { $BashCmd.Source } else { $null }

if (-not $BashExe -or $BashExe -like "*\System32\bash.exe") {
    $gitBashCandidates = @(
        "C:\Program Files\Git\bin\bash.exe",
        "C:\Program Files\Git\usr\bin\bash.exe",
        "C:\Program Files (x86)\Git\bin\bash.exe"
    )
    foreach ($candidate in $gitBashCandidates) {
        if (Test-Path $candidate) {
            $BashExe = $candidate
            break
        }
    }
}

if (-not $BashExe) {
    throw "Git Bash / MSYS2 bash.exe not found. Please install Git for Windows or run ./build.sh directly."
}

& $BashExe ./build.sh --target windows @args
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
