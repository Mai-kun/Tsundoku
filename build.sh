#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

TARGET=""
CLI_VERSION=""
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
    --version)
      if [ "$#" -lt 2 ]; then
        echo "ОШИБКА: для --version требуется значение (например, 1.2.3)" >&2
        exit 2
      fi
      CLI_VERSION="$2"
      shift 2
      ;;
    --version=*)
      CLI_VERSION="${1#*=}"
      shift
      ;;
    -h|--help)
      echo "Использование: ./build.sh [--target windows|linux] [--version X.Y.Z]"
      exit 0
      ;;
    *)
      echo "ОШИБКА: неизвестный аргумент: $1" >&2
      exit 2
      ;;
  esac
done

VERSION_FILE="$ROOT/VERSION"
VERSION="${CLI_VERSION:-${VERSION:-}}"
if [ -z "$VERSION" ]; then
  if [ ! -f "$VERSION_FILE" ]; then
    echo "ОШИБКА: корневой файл VERSION не найден: $VERSION_FILE" >&2
    exit 1
  fi
  VERSION="$(cat "$VERSION_FILE")"
fi
VERSION="$(printf '%s' "$VERSION" | tr -d '\r[:space:]')"
VERSION="${VERSION#v}"
if ! printf '%s' "$VERSION" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$'; then
  echo "ОШИБКА: некорректная версия '$VERSION' (ожидается X.Y.Z)" >&2
  exit 2
fi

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

echo "==> Цель сборки: $TARGET | Версия: $VERSION"
echo "==> Исходники UI: $ROOT/tsundoku-flutter ($(git rev-parse --short HEAD 2>/dev/null || true))"

# Assemble both binaries before replacing any installed build files.
PORTABLE_DIR="$ROOT/dist/Tsundoku-Portable"
mkdir -p "$ROOT/dist"
STAGE_DIR="$(mktemp -d "$ROOT/dist/.tsundoku-build.XXXXXX")"
trap 'rm -rf -- "$STAGE_DIR"' EXIT

# 1. Нативный Flutter Desktop UI: сборка Release бандла в dist/Tsundoku-Portable/ui
if [ "$TARGET" = "windows" ]; then
  echo "==> Шаг 1: Сборка нативного Flutter Desktop (Windows Release)..."
  (cd tsundoku-flutter && flutter build windows --release --build-name="$VERSION" --build-number=1 --dart-define="TSUNDOKU_VERSION=$VERSION")
  cp -r tsundoku-flutter/build/windows/x64/runner/Release "$STAGE_DIR/ui"
  if [ ! -s "$STAGE_DIR/ui/tsundoku_flutter.exe" ] || [ ! -s "$STAGE_DIR/ui/data/app.so" ]; then
    echo "ОШИБКА: сборка Windows не содержит tsundoku_flutter.exe или data/app.so" >&2
    exit 1
  fi
  for runtime in msvcp140.dll vcruntime140.dll vcruntime140_1.dll; do
    if [ ! -s "$STAGE_DIR/ui/$runtime" ]; then
      echo "ОШИБКА: Visual C++ Redistributable DLL $runtime отсутствует в пакете UI." >&2
      exit 1
    fi
  done
else
  echo "==> Шаг 1: Сборка нативного Flutter Desktop (Linux Release)..."
  (cd tsundoku-flutter && flutter build linux --release --build-name="$VERSION" --build-number=1 --dart-define="TSUNDOKU_VERSION=$VERSION")
  cp -r tsundoku-flutter/build/linux/x64/release/bundle "$STAGE_DIR/ui"
  if [ ! -s "$STAGE_DIR/ui/tsundoku_flutter" ]; then
    echo "ОШИБКА: сборка Linux не содержит tsundoku_flutter" >&2
    exit 1
  fi
  chmod +x "$STAGE_DIR/ui/tsundoku_flutter"
fi

# 2. Актуальная OpenAPI-схема: генерация идёт на обычной (не-AOT) Release-сборке —
#    процесс строит хост в памяти с временной папкой данных и закрывается сразу после
#    выгрузки файла: сервер, трей, воркеры и миграции реальной БД не запускаются.
echo "==> Шаг 2: Экспорт openapi.json..."
if [ "$TARGET" = "windows" ]; then
  MSYS_NO_PATHCONV=1 dotnet build MediaTracker.Server/MediaTracker.Server.csproj -c Release -p:PublishAot=false -p:Version="$VERSION" --nologo -v q
  SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/win-x64/Tsundoku.dll"
  [ -f "$SERVER_DLL" ] || SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll"
else
  dotnet build MediaTracker.Server/MediaTracker.Server.csproj -c Release -p:PublishAot=false -p:Version="$VERSION" --nologo -v q
  SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll"
  [ -f "$SERVER_DLL" ] || SERVER_DLL="MediaTracker.Server/bin/Release/net10.0/linux-x64/Tsundoku.dll"
fi
dart run scripts/export_openapi.dart "$SERVER_DLL" "$STAGE_DIR/openapi.json"

# 3. Монолитный NativeAOT-бинарник: Kestrel + трей + лаунчер
if [ "$TARGET" = "windows" ]; then
  echo "==> Шаг 3: Публикация NativeAOT (dotnet publish -r win-x64)..."
  dotnet publish MediaTracker.Server -c Release -r win-x64 -p:Version="$VERSION" -o "$STAGE_DIR"
  if [ ! -s "$STAGE_DIR/Tsundoku.exe" ]; then
    echo "ОШИБКА: публикация Windows не содержит Tsundoku.exe" >&2
    exit 1
  fi
else
  echo "==> Шаг 3: Публикация NativeAOT (dotnet publish -r linux-x64)..."
  dotnet publish MediaTracker.Server -c Release -r linux-x64 -p:Version="$VERSION" -o "$STAGE_DIR"
  chmod +x "$STAGE_DIR/Tsundoku"

  # Нативные библиотеки (.so кодеков и sqlite) не должны мусорить в корне портативной папки:
  # складываем их в lib/. Бинарник ищет их там через RUNPATH $ORIGIN/lib.
  mkdir -p "$STAGE_DIR/lib"
  for library in "$STAGE_DIR"/*.so*; do
    [ -e "$library" ] || continue
    mv -- "$library" "$STAGE_DIR/lib/"
  done
fi

dart run scripts/check_openapi.dart docs/openapi.json "$STAGE_DIR/openapi.json" "$VERSION"

# Keep portable databases and settings when replacing the shipped files.
mkdir -p "$PORTABLE_DIR"
if [ -e "$PORTABLE_DIR/ui" ]; then
  mv -- "$PORTABLE_DIR/ui" "$STAGE_DIR/.previous-ui"
fi
install_bundle() {
  local artifact
  for artifact in "$STAGE_DIR"/*; do
    case "${artifact##*/}" in ui|data) continue ;; esac
    cp -r -- "$artifact" "$PORTABLE_DIR/" || return 1
  done
  mv -- "$STAGE_DIR/ui" "$PORTABLE_DIR/ui"
}
if ! install_bundle; then
  if [ -e "$STAGE_DIR/.previous-ui" ]; then
    mv -- "$STAGE_DIR/.previous-ui" "$PORTABLE_DIR/ui"
  fi
  exit 1
fi

if [ "$TARGET" = "windows" ]; then
  echo "==> Сборка завершена успешно!"
  echo "    Портативная папка: dist/Tsundoku-Portable/Tsundoku.exe (сервер + трей + лаунчер + ui/)"
  exit 0
fi

# 4. Linux-специфичные файлы: установщики, .desktop и монолитный AppImage
cp install-linux.sh uninstall-linux.sh dist/Tsundoku-Portable/
cp tsundoku-flutter/web/icons/default.png dist/Tsundoku-Portable/icon.png
chmod +x dist/Tsundoku-Portable/install-linux.sh dist/Tsundoku-Portable/uninstall-linux.sh

echo "==> Шаг 4: Упаковка AppImage..."
cat > dist/Tsundoku-Portable/Tsundoku.desktop <<DESKTOP
[Desktop Entry]
Type=Application
Name=Tsundoku
Comment=Персональный трекер медиатеки
Exec=/opt/tsundoku/Tsundoku
Icon=/opt/tsundoku/icon.png
Categories=Office;Viewer;
Terminal=false
StartupWMClass=tsundoku_flutter
DESKTOP

APPDIR="$STAGE_DIR/Tsundoku.AppDir"
APPIMAGE_OUT="$ROOT/dist/Tsundoku.AppImage"
mkdir -p "$APPDIR/bin"
cp dist/Tsundoku-Portable/Tsundoku "$APPDIR/bin/Tsundoku"
cp dist/Tsundoku-Portable/icon.png "$APPDIR/bin/icon.png"
cp dist/Tsundoku-Portable/openapi.json "$APPDIR/"
chmod +x "$APPDIR/bin/Tsundoku"

for library in "$PORTABLE_DIR"/lib/*.so*; do
  [ -e "$library" ] || continue
  cp -- "$library" "$APPDIR/bin/"
  chmod +x "$APPDIR/bin/${library##*/}"
done

mkdir -p "$APPDIR/ui"
cp -r dist/Tsundoku-Portable/ui/* "$APPDIR/ui/"
chmod +x "$APPDIR/ui/tsundoku_flutter"

cat > "$APPDIR/AppRun" <<'APPRUN'
#!/bin/sh
# Extraction uses a private cache. Keep managed sockets and other temp files
# in the original temp location after the AppImage runtime has unpacked us.
if [ "${TSUNDOKU_APPIMAGE_PROCESS_TMPDIR+x}" = x ]; then
  if [ -n "$TSUNDOKU_APPIMAGE_PROCESS_TMPDIR" ]; then
    export TMPDIR="$TSUNDOKU_APPIMAGE_PROCESS_TMPDIR"
  else
    unset TMPDIR
  fi
  unset TSUNDOKU_APPIMAGE_PROCESS_TMPDIR
fi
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
cp "$ICON_SRC" "$APPDIR/tsundoku.png"
ln -sf tsundoku.png "$APPDIR/.DirIcon"

mkdir -p "$APPDIR/usr/share/metainfo" "$APPDIR/usr/share/applications"
cat > "$APPDIR/usr/share/metainfo/io.github.Maikun.Tsundoku.appdata.xml" <<APPDATA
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
    <release version="${VERSION}" date="$(date +%Y-%m-%d)"/>
  </releases>
</component>
APPDATA

cp "$APPDIR/tsundoku.desktop" "$APPDIR/usr/share/applications/tsundoku.desktop"

if command -v appstreamcli >/dev/null 2>&1; then
  appstreamcli validate "$APPDIR/usr/share/metainfo/io.github.Maikun.Tsundoku.appdata.xml"
fi

TOOL="$STAGE_DIR/appimagetool"
APPIMAGE_RUNTIME="$STAGE_DIR/runtime-x86_64"
curl -fsSL --retry 2 --connect-timeout 10 --max-time 120 -o "$TOOL" \
  "https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage"
curl -fsSL --retry 2 --connect-timeout 10 --max-time 120 -o "$APPIMAGE_RUNTIME" \
  "https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64"
printf '%s  %s\n' \
  ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0 "$TOOL" \
  2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d "$APPIMAGE_RUNTIME" \
  | sha256sum --check
chmod +x "$TOOL"
ARCH=x86_64 "$TOOL" --appimage-extract-and-run --runtime-file "$APPIMAGE_RUNTIME" --no-appstream "$APPDIR" "$APPIMAGE_OUT"
chmod +x "$APPIMAGE_OUT"
stray="$(find dist -mindepth 1 -maxdepth 1 ! -name 'Tsundoku.AppImage' ! -name 'Tsundoku-Portable' ! -name "${STAGE_DIR##*/}")"
if [ -n "$stray" ]; then
  echo "ПРЕДУПРЕЖДЕНИЕ: посторонние файлы в корне dist/:" >&2
  echo "$stray" >&2
fi

echo "==> Сборка завершена успешно!"
echo "    AppImage монолит: dist/Tsundoku.AppImage"
echo "    Портативная папка: dist/Tsundoku-Portable/Tsundoku  (сервер + трей + лаунчер + ui/)"
