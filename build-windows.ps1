$ErrorActionPreference = "Stop"

# Разрешаем выполнение скриптов строго в текущем процессе (без изменения политики ОС/пользователя)
try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force } catch {}

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $Root

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    $candidates = @(
        "C:\src\flutter\bin",
        (Join-Path $env:LOCALAPPDATA "flutter\bin"),
        (Join-Path $env:USERPROFILE "development\flutter\bin"),
        (Join-Path $env:USERPROFILE "flutter\bin")
    )
    foreach ($candidate in $candidates) {
        if (Test-Path (Join-Path $candidate "flutter.bat")) {
            $env:PATH = "$candidate;$env:PATH"
            break
        }
    }
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "Flutter SDK not found in PATH or standard Windows directories."
}

$DistDir = Join-Path $Root "dist"
$PortableDir = Join-Path $DistDir "Tsundoku-Portable"
$UiOutDir = Join-Path $PortableDir "ui"
$WwwRootDir = Join-Path $Root "MediaTracker.Server\wwwroot"
$FlutterDir = Join-Path $Root "tsundoku-flutter"

Write-Host "==> Очистка dist\..."
if (Test-Path $DistDir) {
    Remove-Item -Recurse -Force $DistDir
}
New-Item -ItemType Directory -Force -Path $PortableDir | Out-Null

# 1. Фронтенд: компиляция Flutter Web Canvas (WASM) и копирование в MediaTracker.Server/wwwroot
Write-Host "==> Шаг 1/4: Сборка Flutter Web Canvas (WASM)..."
if (Test-Path $WwwRootDir) {
    Remove-Item -Recurse -Force $WwwRootDir
}
New-Item -ItemType Directory -Force -Path $WwwRootDir | Out-Null

Push-Location $FlutterDir
try {
    flutter build web --wasm
    if ($LASTEXITCODE -ne 0) { throw "flutter build web --wasm завершился с кодом $LASTEXITCODE" }
}
finally {
    Pop-Location
}

Copy-Item -Recurse -Force (Join-Path $FlutterDir "build\web\*") $WwwRootDir
if (-not (Test-Path (Join-Path $WwwRootDir "index.html"))) {
    throw "ОШИБКА: MediaTracker.Server\wwwroot\index.html не найден — Web-билд не собрался?"
}

# 2. Нативный Flutter Windows Desktop UI: сборка Release бандла в dist\Tsundoku-Portable\ui
Write-Host "==> Шаг 2/4: Сборка нативного Flutter Desktop (Windows Release)..."
Push-Location $FlutterDir
try {
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw "flutter build windows --release завершился с кодом $LASTEXITCODE" }
}
finally {
    Pop-Location
}

New-Item -ItemType Directory -Force -Path $UiOutDir | Out-Null
$WinReleaseDir = Join-Path $FlutterDir "build\windows\x64\runner\Release"
Copy-Item -Recurse -Force (Join-Path $WinReleaseDir "*") $UiOutDir

if (-not (Test-Path (Join-Path $UiOutDir "tsundoku_flutter.exe"))) {
    throw "ОШИБКА: dist\Tsundoku-Portable\ui\tsundoku_flutter.exe не найден — Desktop UI не собрался?"
}

# 3. Актуальная OpenAPI-схема: генерация на обычной (не-AOT) Release-сборке
Write-Host "==> Шаг 3/4: Экспорт openapi.json..."
dotnet build MediaTracker.Server\MediaTracker.Server.csproj -c Release -p:PublishAot=false --nologo -v q
if ($LASTEXITCODE -ne 0) { throw "dotnet build -c Release завершился с кодом $LASTEXITCODE" }

$ServerReleaseDll = Join-Path $Root "MediaTracker.Server\bin\Release\net10.0\win-x64\Tsundoku.dll"
if (-not (Test-Path $ServerReleaseDll)) {
    $ServerReleaseDll = Join-Path $Root "MediaTracker.Server\bin\Release\net10.0\Tsundoku.dll"
}
$OpenApiOut = Join-Path $PortableDir "openapi.json"
dotnet $ServerReleaseDll --export-openapi $OpenApiOut
if ($LASTEXITCODE -ne 0) { throw "Экспорт openapi.json завершился с кодом $LASTEXITCODE" }

# 4. Монолитный NativeAOT-бинарник: Kestrel + трей + лаунчер в одном Tsundoku.exe
Write-Host "==> Шаг 4/4: Публикация NativeAOT (dotnet publish -r win-x64)..."
dotnet publish MediaTracker.Server -c Release -r win-x64 -o $PortableDir
if ($LASTEXITCODE -ne 0) { throw "dotnet publish завершился с кодом $LASTEXITCODE" }

if (-not (Test-Path (Join-Path $PortableDir "Tsundoku.exe"))) {
    throw "ОШИБКА: dist\Tsundoku-Portable\Tsundoku.exe не найден."
}

$PortableWwwRoot = Join-Path $PortableDir "wwwroot"
if (-not (Test-Path (Join-Path $PortableWwwRoot "index.html"))) {
    Copy-Item -Recurse -Force $WwwRootDir $PortableWwwRoot
}

Write-Host "==> Сборка завершена успешно!"
Write-Host "    Портативная папка: dist\Tsundoku-Portable\Tsundoku.exe (сервер + трей + лаунчер + ui\)"
