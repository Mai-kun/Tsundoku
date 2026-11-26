param(
    [string]$DataDir = "data-dev",
    [int]$Port = 5198,
    [switch]$Keep
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot
try {
    $nodeArgs = @("scripts/seed-dev-db.mjs", "--data-dir", $DataDir, "--port", "$Port")
    if ($Keep) {
        $nodeArgs += "--keep"
    }
    & node @nodeArgs
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
} finally {
    Pop-Location
}
