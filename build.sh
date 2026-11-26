#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

TARGET=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --target)
      if [ "$#" -lt 2 ]; then
        echo "ОШИБКА: для --target требуется значение (windows | linux)" >&2
        exit 2
      fi
      TARGET="$2"
      shift 2
      ;;
    --target=*)
      TARGET="${1#*=}"
      shift
      ;;
    -h|--help)
      echo "Использование: ./build.sh [--target windows|linux]"
      exit 0
      ;;
    *)
      echo "ОШИБКА: неизвестный аргумент: $1" >&2
      exit 2
      ;;
  esac
done

if [ -z "$TARGET" ]; then
  UNAME_S="$(uname -s 2>/dev/null || echo "${OS:-}")"
  case "$UNAME_S" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT)
      TARGET="windows"
      ;;
    Linux*)
      TARGET="linux"
      ;;
    *)
      echo "ОШИБКА: неподдерживаемая ОС '$UNAME_S'. Укажите --target windows или --target linux." >&2
      exit 1
      ;;
  esac
fi

case "$TARGET" in
  windows|linux) ;;
  *)
    echo "ОШИБКА: неизвестный --target '$TARGET' (ожидается windows или linux)" >&2
    exit 2
    ;;
esac

# Поиск Flutter SDK (Linux PATH, ~/development/flutter, стандартные пути Windows под Git Bash/MSYS2)
if ! command -v flutter >/dev/null 2>&1; then
  FLUTTER_CANDIDATES=("$HOME/development/flutter/bin" "$HOME/flutter/bin")
  if [ "$TARGET" = "windows" ]; then
    WIN_LOCAL="${LOCALAPPDATA:-}"
    WIN_PROFILE="${USERPROFILE:-}"
    if command -v cygpath >/dev/null 2>&1; then
      [ -n "$WIN_LOCAL" ] && FLUTTER_CANDIDATES+=("$(cygpath -u "$WIN_LOCAL")/flutter/bin")
      [ -n "$WIN_PROFILE" ] && FLUTTER_CANDIDATES+=("$(cygpath -u "$WIN_PROFILE")/development/flutter/bin" "$(cygpath -u "$WIN_PROFILE")/flutter/bin")
    fi
    FLUTTER_CANDIDATES+=("/c/src/flutter/bin" "/c/flutter/bin")
  fi
  for candidate in "${FLUTTER_CANDIDATES[@]}"; do
    if [ -d "$candidate" ] && { [ -x "$candidate/flutter" ] || [ -f "$candidate/flutter.bat" ]; }; then
      export PATH="$candidate:$PATH"
      break
    fi
  done
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "ОШИБКА: Flutter SDK не найден в PATH или стандартных директориях." >&2
  exit 1
fi

echo "==> Цель сборки: $TARGET"

if [ "$TARGET" = "windows" ] && command -v taskkill.exe >/dev/null 2>&1; then
  MSYS_NO_PATHCONV=1 taskkill.exe /F /IM Tsundoku.exe >/dev/null 2>&1 || true
  MSYS_NO_PATHCONV=1 taskkill.exe /F /IM tsundoku_flutter.exe >/dev/null 2>&1 || true
fi

echo "==> Очистка dist/..."
rm -rf dist && mkdir -p dist/Tsundoku-Portable

# 1. Фронтенд: компиляция Flutter Web Canvas (WASM) и копирование в MediaTracker.Server/wwwroot
echo "==> Шаг 1: Сборка Flutter Web Canvas (WASM)..."
rm -rf MediaTracker.Server/wwwroot
mkdir -p MediaTracker.Server/wwwroot
(cd tsundoku-flutter && flutter build web --wasm)
cp -r tsundoku-flutter/build/web/* MediaTracker.Server/wwwroot/

if [ ! -f MediaTracker.Server/wwwroot/index.html ]; then
  echo "ОШИБКА: MediaTracker.Server/wwwroot/index.html не найден — Web-билд не собрался?" >&2
  exit 1
fi

# 2. Нативный Flutter Desktop UI: сборка Release бандла в dist/Tsundoku-Portable/ui
if [ "$TARGET" = "windows" ]; then
  echo "==> Шаг 2: Сборка нативного Flutter Desktop (Windows Release)..."
  (cd tsundoku-flutter && flutter build windows --release)
  mkdir -p dist/Tsundoku-Portable/ui
  cp -r tsundoku-flutter/build/windows/x64/runner/Release/* dist/Tsundoku-Portable/ui/
  if [ ! -f dist/Tsundoku-Portable/ui/tsundoku_flutter.exe ]; then
    echo "ОШИБКА: dist/Tsundoku-Portable/ui/tsundoku_flutter.exe не найден — Desktop UI не собрался?" >&2
    exit 1
  fi
else
  echo "==> Шаг 2: Сборка нативного Flutter Desktop (Linux Release)..."
  (cd tsundoku-flutter && flutter build linux --release)
  mkdir -p dist/Tsundoku-Portable/ui
  cp -r tsundoku-flutter/build/linux/x64/release/bundle/* dist/Tsundoku-Portable/ui/
  chmod +x dist/Tsundoku-Portable/ui/tsundoku_flutter
  if [ ! -f dist/Tsundoku-Portable/ui/tsundoku_flutter ]; then
    echo "ОШИБКА: dist/Tsundoku-Portable/ui/tsundoku_flutter не найден — Desktop UI не собрался?" >&2
    exit 1
  fi
fi

# 3. Актуальная OpenAPI-схема: генерация идёт на обычной (не-AOT) Release-сборке —
#    процесс строит хост в памяти с временной папкой данных и закрывается сразу после
#    выгрузки файла: сервер, браузер, трей, воркеры и миграции реальной БД не запускаются.
echo "==> Шаг 3: Экспорт openapi.json..."
if [ "$TARGET" = "windows" ]; then
  MSYS_NO_PATHCONV=1 dotnet build MediaTracker.Server/MediaTracker.Server.csproj -c Release -p:PublishAot=false --nologo -v q
  SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/win-x64/Tsundoku.dll"
  [ -f "$SERVER_DLL" ] || SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll"
else
  dotnet build MediaTracker.Server/MediaTracker.Server.csproj -c Release -p:PublishAot=false --nologo -v q
  SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll"
  [ -f "$SERVER_DLL" ] || SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/linux-x64/Tsundoku.dll"
fi
dotnet "$SERVER_DLL" --export-openapi dist/Tsundoku-Portable/openapi.json

# 4. Монолитный NativeAOT-бинарник: Kestrel + трей + лаунчер
if [ "$TARGET" = "windows" ]; then
  echo "==> Шаг 4: Публикация NativeAOT (dotnet publish -r win-x64)..."
  dotnet publish MediaTracker.Server -c Release -r win-x64 -o dist/Tsundoku-Portable
  if [ ! -f dist/Tsundoku-Portable/Tsundoku.exe ]; then
    echo "ОШИБКА: dist/Tsundoku-Portable/Tsundoku.exe не найден." >&2
    exit 1
  fi
else
  echo "==> Шаг 4: Публикация NativeAOT (dotnet publish -r linux-x64)..."
  dotnet publish MediaTracker.Server -c Release -r linux-x64 -o dist/Tsundoku-Portable
  chmod +x dist/Tsundoku-Portable/Tsundoku

  # Нативные библиотеки (.so кодеков и sqlite) не должны мусорить в корне портативной папки:
  # складываем их в lib/. Бинарник ищет их там через RUNPATH $ORIGIN/lib.
  mkdir -p dist/Tsundoku-Portable/lib
  mv dist/Tsundoku-Portable/*.so* dist/Tsundoku-Portable/lib/ 2>/dev/null || true
fi

# Убедимся, что wwwroot присутствует в портативной папке
if [ ! -f dist/Tsundoku-Portable/wwwroot/index.html ]; then
  cp -r MediaTracker.Server/wwwroot dist/Tsundoku-Portable/
fi

if [ "$TARGET" = "windows" ]; then
  echo "==> Сборка завершена успешно!"
  echo "    Портативная папка: dist/Tsundoku-Portable/Tsundoku.exe (сервер + трей + лаунчер + ui/)"
  exit 0
fi

# 5. Linux-специфичные файлы: установщики, .desktop и монолитный AppImage
cp install-linux.sh uninstall-linux.sh dist/Tsundoku-Portable/
chmod +x dist/Tsundoku-Portable/install-linux.sh dist/Tsundoku-Portable/uninstall-linux.sh

echo "==> Шаг 5: Упаковка AppImage..."
cat > dist/Tsundoku-Portable/Tsundoku.desktop <<DESKTOP
[Desktop Entry]
Type=Application
Name=Tsundoku
Comment=Персональный трекер медиатеки
Exec=/opt/tsundoku/Tsundoku
Icon=/opt/tsundoku/wwwroot/icons/default.png
Categories=Office;Viewer;
Terminal=false
StartupWMClass=tsundoku_flutter
DESKTOP

APPDIR="$ROOT/dist/Tsundoku.AppDir"
APPIMAGE_OUT="$ROOT/dist/Tsundoku.AppImage"
mkdir -p "$APPDIR/bin"
cp dist/Tsundoku-Portable/Tsundoku "$APPDIR/bin/Tsundoku"
chmod +x "$APPDIR/bin/Tsundoku"

cp dist/Tsundoku-Portable/lib/*.so* "$APPDIR/bin/" 2>/dev/null || true
chmod +x "$APPDIR/bin/"*.so* 2>/dev/null || true
cp -r dist/Tsundoku-Portable/wwwroot "$APPDIR/wwwroot"

mkdir -p "$APPDIR/ui"
cp -r dist/Tsundoku-Portable/ui/* "$APPDIR/ui/"
chmod +x "$APPDIR/ui/tsundoku_flutter"

cat > "$APPDIR/AppRun" <<'APPRUN'
#!/bin/sh
SELF=$(readlink -f "$0")
HERE=${SELF%/*}
export PATH="${HERE}/bin:${PATH}"
export LD_LIBRARY_PATH="${HERE}/bin:${LD_LIBRARY_PATH}"
export MALLOC_ARENA_MAX=2
export MALLOC_TRIM_THRESHOLD_=131072
export DOTNET_CONTENTROOT="${HERE}"
export ASPNETCORE_CONTENTROOT="${HERE}"
exec "${HERE}/bin/Tsundoku" "$@"
APPRUN
chmod +x "$APPDIR/AppRun"

cat > "$APPDIR/tsundoku.desktop" <<DESKTOP
[Desktop Entry]
Name=Tsundoku
Exec=AppRun
Icon=tsundoku
Type=Application
Categories=Utility;
StartupWMClass=tsundoku_flutter
DESKTOP

ICON_SRC="tsundoku-flutter/web/icons/default.png"
[ -f "$ICON_SRC" ] || ICON_SRC="tsundoku-flutter/web/icons/Icon-512.png"
[ -f "$ICON_SRC" ] || ICON_SRC="mediatracker-ui/public/icons/default.png"
[ -f "$ICON_SRC" ] || ICON_SRC="mediatracker-ui/public/icon-512.png"
cp "$ICON_SRC" "$APPDIR/tsundoku.png"
ln -sf tsundoku.png "$APPDIR/.DirIcon"

mkdir -p "$APPDIR/usr/share/metainfo" "$APPDIR/usr/share/applications"
cat > "$APPDIR/usr/share/metainfo/io.github.Maikun.Tsundoku.appdata.xml" <<'APPDATA'
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>io.github.Maikun.Tsundoku</id>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <name>Tsundoku</name>
  <summary>Personal media library tracker</summary>
  <description>
    <p>
      Tsundoku (MediaTracker) is a personal tracker for anime, manga, books,
      movies, TV shows and games with external metadata aggregation.
    </p>
  </description>
  <launchable type="desktop-id">tsundoku.desktop</launchable>
  <url type="homepage">https://github.com/Mai-kun/Tsundoku</url>
  <developer id="io.github.maikun">
    <name>Mai-kun</name>
  </developer>
  <content_rating type="oars-1.1"/>
  <releases>
    <release version="1.0.0" date="2026-11-05"/>
  </releases>
</component>
APPDATA

cp "$APPDIR/tsundoku.desktop" "$APPDIR/usr/share/applications/tsundoku.desktop"

if command -v appstreamcli >/dev/null 2>&1; then
  appstreamcli validate "$APPDIR/usr/share/metainfo/io.github.Maikun.Tsundoku.appdata.xml"
fi

if command -v appimagetool >/dev/null 2>&1; then
  ARCH=x86_64 appimagetool --no-appstream "$APPDIR" "$APPIMAGE_OUT"
else
  TOOL_DIR="$HOME/.cache/tsundoku-build"
  TOOL="$TOOL_DIR/appimagetool"
  if [ ! -x "$TOOL" ]; then
    echo "    appimagetool не найден — скачиваю в $TOOL_DIR..."
    mkdir -p "$TOOL_DIR"
    curl -fsSL -o "$TOOL.download" \
      "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
    chmod +x "$TOOL.download"
    mv "$TOOL.download" "$TOOL"
  fi
  ARCH=x86_64 "$TOOL" --appimage-extract-and-run --no-appstream "$APPDIR" "$APPIMAGE_OUT"
fi
chmod +x "$APPIMAGE_OUT"
rm -rf "$APPDIR"

stray="$(find dist -mindepth 1 -maxdepth 1 ! -name 'Tsundoku.AppImage' ! -name 'Tsundoku-Portable')"
if [ -n "$stray" ]; then
  echo "ПРЕДУПРЕЖДЕНИЕ: посторонние файлы в корне dist/:" >&2
  echo "$stray" >&2
fi

echo "==> Сборка завершена успешно!"
echo "    AppImage монолит: dist/Tsundoku.AppImage"
echo "    Портативная папка: dist/Tsundoku-Portable/Tsundoku  (сервер + трей + лаунчер + ui/)"
