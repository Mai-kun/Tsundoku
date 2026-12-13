#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

DIST_DIR="$ROOT/dist"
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
    --dist-dir=?*)
      DIST_DIR="${1#*=}"
      shift
      ;;
    -h|--help)
      echo "Использование: ./build.sh [--target windows|linux] [--version X.Y.Z] [--dist-dir=DIR]"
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

# Stage on the destination filesystem. Only one build may publish here.
mkdir -p -- "$DIST_DIR"
DIST_DIR="$(cd -- "$DIST_DIR" && pwd)"
STAGE_DIR="$DIST_DIR/.tsundoku-build"
PORTABLE_DIR="$STAGE_DIR/Tsundoku-Portable"
if ! mkdir -- "$STAGE_DIR"; then
  echo "Build in progress or interrupted. Inspect $STAGE_DIR before retrying." >&2
  exit 1
fi

# The source disappears only after its rename succeeds. On any failure undo
# those renames in reverse order, including newly added files and the image.
pending=()
finish_build() {
  local status=$? i path failed=0
  trap '' INT TERM HUP
  if (( status != 0 )); then
    for ((i=${#pending[@]}-1; i>=0; i--)); do
      path="${pending[i]}"
      if [[ ! -e "$STAGE_DIR/$path" ]]; then
        mv -T -- "$DIST_DIR/$path" "$STAGE_DIR/$path" || failed=1
      fi
      if [[ -e "$STAGE_DIR/previous/$path" ]]; then
        mv -T -- "$STAGE_DIR/previous/$path" "$DIST_DIR/$path" || failed=1
      fi
    done
  fi
  if (( failed )); then
    echo "Rollback incomplete. Previous files retained in $STAGE_DIR/previous" >&2
  else
    rm -rf -- "$STAGE_DIR" || echo "Build staging retained in $STAGE_DIR" >&2
  fi
  exit "$status"
}
trap finish_build EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

publish_bundle() {
  local item path
  local dest="$DIST_DIR/Tsundoku-Portable"
  local files=()
  # Root and UI can both contain local profiles. Only replace compiler assets,
  # generated resources and installers. Never copy a profile into the image.
  if [[ -L "$dest" || -L "$dest/ui" || -f "$dest" ]]; then
    echo "Refusing unsafe portable output: $dest" >&2
    exit 1
  fi
  mkdir "$STAGE_DIR/previous"
  if [[ ! -e "$dest" ]]; then
    files+=("$PORTABLE_DIR")
  else
    mkdir "$STAGE_DIR/previous/Tsundoku-Portable"
    for item in "$PORTABLE_DIR"/*; do
      if [[ "$item" == "$PORTABLE_DIR/ui" && -d "$dest/ui" ]]; then
        mkdir "$STAGE_DIR/previous/Tsundoku-Portable/ui"
        files+=("$item"/*)
      else
        files+=("$item")
      fi
    done
  fi
  if [[ "$TARGET" == linux ]]; then files+=("$STAGE_DIR/Tsundoku.AppImage"); fi
  for item in "${files[@]}"; do
    path="${item#"$STAGE_DIR/"}"
    if [[ -L "$DIST_DIR/$path" || -L "$item" ||
          ( -d "$DIST_DIR/$path" && -f "$item" ) ||
          ( -f "$DIST_DIR/$path" && -d "$item" ) ]]; then
      echo "Refusing linked or mismatched output: $path" >&2
      exit 1
    fi
    pending+=("$path")
    if [[ -e "$DIST_DIR/$path" ]]; then
      mv -T -- "$DIST_DIR/$path" "$STAGE_DIR/previous/$path"
    fi
    mv -T -- "$item" "$DIST_DIR/$path"
  done
}

mkdir -p "$PORTABLE_DIR/ui"
# 1. Stage only Flutter release assets, even if a developer ran the build locally.
(cd tsundoku-flutter && flutter build "$TARGET" --release --build-name="$VERSION" --build-number=1 --dart-define="TSUNDOKU_VERSION=$VERSION")
if [[ "$TARGET" == windows ]]; then
  ui=tsundoku-flutter/build/windows/x64/runner/Release
  cp -r -- "$ui/data" "$ui"/*.dll "$ui/tsundoku_flutter.exe" "$PORTABLE_DIR/ui/"
  required=(tsundoku_flutter.exe data/app.so flutter_windows.dll msvcp140.dll vcruntime140.dll vcruntime140_1.dll)
  rid=win-x64
else
  ui=tsundoku-flutter/build/linux/x64/release/bundle
  cp -r -- "$ui/data" "$ui/lib" "$ui/tsundoku_flutter" "$PORTABLE_DIR/ui/"
  chmod +x "$PORTABLE_DIR/ui/tsundoku_flutter"
  required=(tsundoku_flutter lib/libapp.so lib/libflutter_linux_gtk.so)
  rid=linux-x64
fi
for runtime in data/icudtl.dat "${required[@]}"; do
  if [[ ! -s "$PORTABLE_DIR/ui/$runtime" ]]; then
    echo "Missing or empty Flutter runtime file: $runtime" >&2
    exit 1
  fi
done

# 2. Актуальная OpenAPI-схема: генерация идёт на обычной (не-AOT) Release-сборке —
#    процесс строит хост в памяти с временной папкой данных и закрывается сразу после
#    выгрузки файла: сервер, трей, воркеры и миграции реальной БД не запускаются.
echo "==> Шаг 2: Экспорт openapi.json..."
dotnet build MediaTracker.Server/MediaTracker.Server.csproj -c Release -p:PublishAot=false -p:Version="$VERSION" --nologo -v q -o "$STAGE_DIR/schema-host"
dart run scripts/export_openapi.dart "$STAGE_DIR/schema-host/Tsundoku.dll" "$PORTABLE_DIR/openapi.json"

# 3. Publish separately so web content rules cannot inject local JSON or data.
native="$STAGE_DIR/native"
dotnet publish MediaTracker.Server -c Release -r "$rid" -p:Version="$VERSION" -o "$native"
if [[ "$TARGET" == windows ]]; then
  test -s "$native/Tsundoku.exe"
  test -s "$native/e_sqlite3.dll"
  mv -- "$native/Tsundoku.exe" "$native"/*.dll "$PORTABLE_DIR/"
else
  test -s "$native/Tsundoku"
  test -s "$native/libe_sqlite3.so"
  chmod +x "$native/Tsundoku"
  mv -- "$native/Tsundoku" "$PORTABLE_DIR/"
  # The portable executable has RUNPATH $ORIGIN/lib.
  mkdir "$PORTABLE_DIR/lib"
  mv -- "$native"/*.so* "$PORTABLE_DIR/lib/"
fi
for file in Tsundoku.dbg Tsundoku.pdb; do
  if [[ -f "$native/$file" ]]; then mv -- "$native/$file" "$PORTABLE_DIR/"; fi
done
if [[ -f "$native/Resources/genres-dictionary.json" ]]; then
  mkdir "$PORTABLE_DIR/Resources"
  mv -- "$native/Resources/genres-dictionary.json" "$PORTABLE_DIR/Resources/"
fi

dart run scripts/check_openapi.dart docs/openapi.json "$PORTABLE_DIR/openapi.json" "$VERSION"

if [ "$TARGET" = "windows" ]; then
  publish_bundle
  echo "==> $DIST_DIR/Tsundoku-Portable/Tsundoku.exe"
  exit 0
fi

# 4. Linux-специфичные файлы: установщики, .desktop и монолитный AppImage
cp install-linux.sh uninstall-linux.sh "$PORTABLE_DIR/"
cp tsundoku-flutter/web/icons/default.png "$PORTABLE_DIR/icon.png"
chmod +x "$PORTABLE_DIR/install-linux.sh" "$PORTABLE_DIR/uninstall-linux.sh"

echo "==> Шаг 4: Упаковка AppImage..."
cat > "$PORTABLE_DIR/Tsundoku.desktop" <<DESKTOP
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
APPIMAGE_OUT="$STAGE_DIR/Tsundoku.AppImage"
mkdir -p "$APPDIR/bin"
cp "$PORTABLE_DIR/Tsundoku" "$APPDIR/bin/Tsundoku"
cp "$PORTABLE_DIR/icon.png" "$APPDIR/bin/icon.png"
cp "$PORTABLE_DIR/openapi.json" "$APPDIR/"
chmod +x "$APPDIR/bin/Tsundoku"

for library in "$PORTABLE_DIR"/lib/*.so*; do
  [ -e "$library" ] || continue
  cp -- "$library" "$APPDIR/bin/"
  chmod +x "$APPDIR/bin/${library##*/}"
done

cp -r "$PORTABLE_DIR/ui" "$APPDIR/ui"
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

cp "$PORTABLE_DIR/icon.png" "$APPDIR/tsundoku.png"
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
test -s "$APPIMAGE_OUT"
publish_bundle
echo "==> $DIST_DIR/Tsundoku.AppImage"
echo "==> $DIST_DIR/Tsundoku-Portable/Tsundoku"
