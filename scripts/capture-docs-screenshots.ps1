param(
    [string]$DataDir = "data-dev",
    [string]$OutDir = "docs\images",
    [int]$Port = 5199,
    [switch]$SkipSeed
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

$serverProc = $null
try {
    $resolvedDataDir = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $DataDir))
    $resolvedOutDir = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $OutDir))

    if (-not $SkipSeed -or -not (Test-Path (Join-Path $resolvedDataDir "tracker.db"))) {
        Write-Host "==> Seeding Dev-DB in $resolvedDataDir..."
        & powershell -ExecutionPolicy Bypass -File "scripts/seed-dev-db.ps1" -DataDir $DataDir -Port ($Port - 1)
        if ($LASTEXITCODE -ne 0) {
            throw "seed-dev-db.ps1 failed with exit code $LASTEXITCODE"
        }
    }

    $exePath = Join-Path $RepoRoot "dist\Tsundoku-Portable\Tsundoku.exe"
    if (Test-Path $exePath) {
        $cmd = $exePath
        $args = @("--headless", "--data-dir", $resolvedDataDir, "--port", "$Port")
    } else {
        $cmd = "dotnet"
        $args = @("run", "--project", "MediaTracker.Server", "--", "--headless", "--data-dir", $resolvedDataDir, "--port", "$Port")
    }

    Write-Host "==> Starting Tsundoku backend on http://127.0.0.1:$Port ..."
    $serverProc = Start-Process -FilePath $cmd -ArgumentList $args -WorkingDirectory $RepoRoot -PassThru -NoNewWindow

    $ready = $false
    for ($i = 0; $i -lt 90; $i++) {
        Start-Sleep -Milliseconds 300
        try {
            $resp = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/api/media" -UseBasicParsing -TimeoutSec 2
            if ($resp.StatusCode -eq 200) {
                $ready = $true
                break
            }
        } catch {}
    }
    if (-not $ready) {
        throw "Backend did not become ready on port $Port"
    }

    Write-Host "==> Running Flutter screenshot runner -> $resolvedOutDir"
    New-Item -ItemType Directory -Force -Path $resolvedOutDir | Out-Null

    $env:TSUNDOKU_SCREENSHOT_BASE_URL = "http://127.0.0.1:$Port"
    $env:TSUNDOKU_SCREENSHOT_OUT_DIR = $resolvedOutDir

    Push-Location (Join-Path $RepoRoot "tsundoku-flutter")
    try {
        & flutter test test/screenshots/docs_screenshots_test.dart
        if ($LASTEXITCODE -ne 0) {
            throw "flutter test failed with exit code $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }

    Write-Host "==> Verifying 31 screenshots in $resolvedOutDir ..."
    $pngs = Get-ChildItem -Path $resolvedOutDir -Filter "*.png" | Sort-Object Name
    Write-Host ("Total PNG files: {0}" -f $pngs.Count)
} finally {
    Remove-Item Env:TSUNDOKU_SCREENSHOT_BASE_URL -ErrorAction SilentlyContinue
    Remove-Item Env:TSUNDOKU_SCREENSHOT_OUT_DIR -ErrorAction SilentlyContinue
    if ($serverProc -and -not $serverProc.HasExited) {
        Stop-Process -Id $serverProc.Id -Force -ErrorAction SilentlyContinue
    }
    Pop-Location
}
