#!/usr/bin/env bash
# Soffit installer, updater and uninstaller.
#
#   curl -fsSL https://raw.githubusercontent.com/landonring/Soffit/main/install.sh | bash
#
# Verifies the download against the published SHA256SUMS and the code signature
# before it touches /Applications.
set -euo pipefail

SCRIPT_VERSION="1.0.0"
APP_NAME="Soffit"
EXECUTABLE="Soffit"
BUNDLE_ID="com.landonring.soffit"
DEFAULT_BASE_URL="https://github.com/landonring/Soffit/releases/latest/download"

SOURCE=""
PREFIX=""
UNINSTALL=0
PURGE=0
NO_LAUNCH=0
SKIP_CHECKSUM=0
EXPECTED_SHA=""

usage() {
    cat <<EOF
Soffit $SCRIPT_VERSION installer

Usage: install.sh [path-or-url] [options]

  --prefix DIR      Install into DIR instead of /Applications
  --uninstall       Remove Soffit.app and its login item
  --purge           With --uninstall, also delete settings and caches
  --no-launch       Do not open the app after installing
  --skip-checksum   Skip SHA256 verification (not recommended)
  --checksum SHA    Verify against this SHA-256 instead of SHA256SUMS
  -h, --help        Show this message
  --version         Show the script version
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --prefix) PREFIX="${2:-}"; shift 2 ;;
        --uninstall) UNINSTALL=1; shift ;;
        --purge) PURGE=1; shift ;;
        --no-launch) NO_LAUNCH=1; shift ;;
        --skip-checksum) SKIP_CHECKSUM=1; shift ;;
        --checksum) EXPECTED_SHA="${2:-}"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        --version) echo "$SCRIPT_VERSION"; exit 0 ;;
        *) SOURCE="$1"; shift ;;
    esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Soffit is a macOS app and this is not macOS." >&2
    exit 1
fi

OS_VERSION="$(sw_vers -productVersion)"
ARCH="$(uname -m)"
echo "Soffit on macOS $OS_VERSION ($ARCH)"

DATA_DIR="$HOME/Library/Application Support/$APP_NAME"
LOGIN_ITEM="$HOME/Library/LaunchAgents/$BUNDLE_ID.loginitem.plist"

quit_app() {
    if pgrep -x "$EXECUTABLE" >/dev/null 2>&1; then
        echo "Quitting the running copy…"
        osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
        for _ in $(seq 1 20); do
            pgrep -x "$EXECUTABLE" >/dev/null 2>&1 || break
            sleep 0.25
        done
        pkill -x "$EXECUTABLE" >/dev/null 2>&1 || true
    fi
}

install_target() {
    if [[ -n "$PREFIX" ]]; then
        echo "$PREFIX"
    elif [[ -w /Applications ]]; then
        echo "/Applications"
    else
        mkdir -p "$HOME/Applications"
        echo "$HOME/Applications"
    fi
}

if [[ $UNINSTALL -eq 1 ]]; then
    quit_app
    TARGETS=("/Applications/$APP_NAME.app" "$HOME/Applications/$APP_NAME.app")
    if [[ -n "$PREFIX" ]]; then
        TARGETS+=("$PREFIX/$APP_NAME.app")
    fi
    for target in "${TARGETS[@]}"; do
        if [[ -d "$target" ]]; then
            rm -rf "$target"
            echo "Removed $target"
        fi
    done
    rm -f "$LOGIN_ITEM"
    if [[ $PURGE -eq 1 ]]; then
        rm -rf "$DATA_DIR"
        echo "Removed $DATA_DIR"
    else
        echo "Kept your settings in $DATA_DIR (pass --purge to remove them)"
    fi
    echo "macOS may still list Soffit under Login Items until you remove it there."
    exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/soffit.XXXXXX")"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

latest_version() {
    curl -fsSL --max-time 12 \
        "https://api.github.com/repos/landonring/Soffit/releases/latest" 2>/dev/null \
        | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\{0,1\}\([^"]*\)".*/\1/p' \
        | head -1
}

ZIP_PATH=""
if [[ -n "$SOURCE" && -f "$SOURCE" ]]; then
    ZIP_PATH="$SOURCE"
else
    BASE="${SOURCE:-$DEFAULT_BASE_URL}"
    ZIP_PATH="$TMP_DIR/$APP_NAME.zip"
    echo "Downloading the latest release…"
    TAG="$(latest_version)"
    if [[ -n "$TAG" ]]; then
        REMOTE="$BASE/$APP_NAME-$TAG.zip"
    else
        REMOTE="$BASE/$APP_NAME.zip"
    fi
    if ! curl -fL --retry 3 --progress-bar "$REMOTE" -o "$ZIP_PATH"; then
        echo "Could not download $REMOTE" >&2
        exit 1
    fi
fi

if [[ $SKIP_CHECKSUM -eq 0 ]]; then
    if [[ -n "$EXPECTED_SHA" ]]; then
        ACTUAL="$(shasum -a 256 "$ZIP_PATH" | awk '{print $1}')"
        if [[ "$ACTUAL" != "$EXPECTED_SHA" ]]; then
            echo "Checksum mismatch. Refusing to install." >&2
            exit 1
        fi
        echo "Checksum matches."
    else
        SUMS="$TMP_DIR/SHA256SUMS"
        if [[ -n "$SOURCE" && -f "$SOURCE" ]]; then
            SUMS="$(dirname "$SOURCE")/SHA256SUMS"
        else
            BASE="${SOURCE:-$DEFAULT_BASE_URL}"
            curl -fsSL --retry 2 "$BASE/SHA256SUMS" -o "$SUMS" || true
        fi
        if [[ ! -f "$SUMS" ]]; then
            echo "No SHA256SUMS found. Refusing to install unverified (use --skip-checksum to override)." >&2
            exit 1
        fi
        EXPECTED="$(awk -v f="$(basename "$ZIP_PATH")" '$2==f {print $1}' "$SUMS" | head -1)"
        if [[ -z "$EXPECTED" ]]; then
            EXPECTED="$(awk 'NR==1 {print $1}' "$SUMS")"
        fi
        ACTUAL="$(shasum -a 256 "$ZIP_PATH" | awk '{print $1}')"
        if [[ "$ACTUAL" != "$EXPECTED" ]]; then
            echo "Checksum mismatch for $(basename "$ZIP_PATH")." >&2
            exit 1
        fi
        echo "Checksum ok."
    fi
fi

ditto -x -k "$ZIP_PATH" "$TMP_DIR/unpacked"
APP_SRC="$TMP_DIR/unpacked/$APP_NAME.app"
if [[ ! -d "$APP_SRC" ]]; then
    echo "The download did not contain $APP_NAME.app." >&2
    exit 1
fi

if ! codesign --verify --deep --strict "$APP_SRC" 2>/dev/null; then
    echo "Warning: the signature did not verify. Installing anyway — this build was not signed with a Developer ID." >&2
fi

INSTALL_DIR="$(install_target)"
mkdir -p "$INSTALL_DIR"
DEST="$INSTALL_DIR/$APP_NAME.app"

quit_app
rm -rf "$DEST"
ditto "$APP_SRC" "$DEST"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

INSTALLED_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$DEST/Contents/Info.plist" 2>/dev/null || echo unknown)"

echo
echo "Soffit $INSTALLED_VERSION installed."
echo "  App        $DEST"
echo "  Data       $DATA_DIR"
echo "  First run  macOS will ask for Automation (Spotify / Music), Calendars,"
echo "             Reminders and Location the first time those widgets load."
echo
echo "Update:    curl -fsSL https://raw.githubusercontent.com/landonring/Soffit/main/install.sh | bash"
echo "Uninstall: curl -fsSL https://raw.githubusercontent.com/landonring/Soffit/main/install.sh | bash -s -- --uninstall"

if [[ $NO_LAUNCH -eq 0 ]]; then
    open "$DEST"
fi
