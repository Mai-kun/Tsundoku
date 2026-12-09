#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="$HOME/.local/share/Tsundoku"
BACKUP_DIR="$DATA_DIR/backups"
TARGET_DIR="${1:-${TSUNDOKU_INSTALL_DIR:-}}"

echo "==> 1. Создание страховочного бэкапа базы данных..."
mkdir -p "$BACKUP_DIR"
if [ -f "$DATA_DIR/tracker.db" ]; then
    cp "$DATA_DIR/tracker.db" "$BACKUP_DIR/tracker_$(date +%Y%m%d_%H%M%S).db"
    # Оставляем только последние 10 автобэкапов
    ls -1t "$BACKUP_DIR"/tracker_*.db 2>/dev/null | tail -n +11 | xargs -r rm --
    echo "    Бэкап сохранён в $BACKUP_DIR"
fi

echo "==> 2. Сборка свежей версии Tsundoku..."
cd "$REPO_DIR"
# Если используешь git и хочешь стягивать с GitHub, раскомментируй:
# git pull --ff-only
./build.sh --target linux

if [ -n "$TARGET_DIR" ]; then
    echo "==> 2.1. Обновление портативной папки ($TARGET_DIR) с сохранением пользовательских данных..."
    SRC_PORTABLE="$REPO_DIR/dist/Tsundoku-Portable"
    mkdir -p "$TARGET_DIR"

    # Обновляем бинарник, lib/, ui/ и скрипты; data/, data-dev/, Databases/,
    # settings.jsonc, storage.json, .secret.key и ui/connections.json никогда не перезаписываются.
    install -m 0755 "$SRC_PORTABLE/Tsundoku" "$TARGET_DIR/Tsundoku.new"
    mv -f "$TARGET_DIR/Tsundoku.new" "$TARGET_DIR/Tsundoku"
    [ -f "$SRC_PORTABLE/openapi.json" ] && cp "$SRC_PORTABLE/openapi.json" "$TARGET_DIR/openapi.json"
    [ -f "$SRC_PORTABLE/icon.png" ] && cp "$SRC_PORTABLE/icon.png" "$TARGET_DIR/icon.png"
    [ -f "$SRC_PORTABLE/install-linux.sh" ] && install -m 0755 "$SRC_PORTABLE/install-linux.sh" "$TARGET_DIR/install-linux.sh"
    [ -f "$SRC_PORTABLE/uninstall-linux.sh" ] && install -m 0755 "$SRC_PORTABLE/uninstall-linux.sh" "$TARGET_DIR/uninstall-linux.sh"

    if [ -d "$SRC_PORTABLE/lib" ]; then
        mkdir -p "$TARGET_DIR/lib"
        cp -a --remove-destination "$SRC_PORTABLE/lib/." "$TARGET_DIR/lib/"
    fi

    if [ -d "$SRC_PORTABLE/ui" ]; then
        mkdir -p "$TARGET_DIR/ui"
        if command -v rsync >/dev/null 2>&1; then
            rsync -a \
                --exclude='connections.json' \
                --exclude='settings.jsonc' \
                --exclude='settings.schema.json' \
                "$SRC_PORTABLE/ui/" "$TARGET_DIR/ui/"
        else
            CONNECTIONS_BAK=""
            SETTINGS_BAK=""
            if [ -f "$TARGET_DIR/ui/connections.json" ]; then
                CONNECTIONS_BAK="$(mktemp)"
                cp "$TARGET_DIR/ui/connections.json" "$CONNECTIONS_BAK"
            fi
            if [ -f "$TARGET_DIR/ui/settings.jsonc" ]; then
                SETTINGS_BAK="$(mktemp)"
                cp "$TARGET_DIR/ui/settings.jsonc" "$SETTINGS_BAK"
            fi
            cp -a --remove-destination "$SRC_PORTABLE/ui/." "$TARGET_DIR/ui/"
            if [ -n "$CONNECTIONS_BAK" ]; then
                mv -f "$CONNECTIONS_BAK" "$TARGET_DIR/ui/connections.json"
            fi
            if [ -n "$SETTINGS_BAK" ]; then
                mv -f "$SETTINGS_BAK" "$TARGET_DIR/ui/settings.jsonc"
            fi
        fi
        chmod +x "$TARGET_DIR/ui/tsundoku_flutter" 2>/dev/null || true
    fi
fi

echo "==> 3. Перезапуск пользовательского сервиса..."
if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet tsundoku.service; then
    systemctl --user restart tsundoku.service
    echo "==> Готово! Сервис Tsundoku обновлён и перезапущен."
else
    echo "==> Сборка завершена! Запусти: systemctl --user start tsundoku.service"
fi
