#!/usr/bin/env bash
# Builds Soffit.app, signs it with whatever identity is available, and packages
# a zip plus SHA256SUMS in dist/.
set -euo pipefail

APP_NAME="Soffit"
EXECUTABLE="Soffit"
BUNDLE_ID="com.landonring.soffit"
VERSION="${VERSION:-2.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
CONTENTS="$APP/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

echo "==> Building $APP_NAME $VERSION ($BUILD_NUMBER)"

rm -rf "$DIST"
mkdir -p "$MACOS_DIR" "$RES_DIR"

# ---- Universal binary -------------------------------------------------------
build_arch() {
    local arch="$1"
    local scratch="$2"
    swift build -c release --arch "$arch" --scratch-path "$scratch" >/dev/null
    local bin
    bin="$(swift build -c release --arch "$arch" --scratch-path "$scratch" --show-bin-path)/$EXECUTABLE"
    if [[ ! -f "$bin" ]]; then
        echo "!! $arch build produced no binary at $bin" >&2
        return 1
    fi
    echo "$bin"
}

ARM_BIN=""
X86_BIN=""
if ARM_BIN="$(build_arch arm64 "$ROOT/.build-arm64" 2>/dev/null)"; then
    echo "    arm64   ok"
else
    echo "    arm64   unavailable, will build native only"
    ARM_BIN=""
fi

if X86_BIN="$(build_arch x86_64 "$ROOT/.build-x86" 2>/dev/null)"; then
    echo "    x86_64  ok"
else
    echo "    x86_64  unavailable, will build native only"
    X86_BIN=""
fi

if [[ -n "$ARM_BIN" && -n "$X86_BIN" ]]; then
    lipo -create "$ARM_BIN" "$X86_BIN" -output "$MACOS_DIR/$EXECUTABLE"
    echo "    universal binary"
else
    swift build -c release >/dev/null
    NATIVE="$(swift build -c release --show-bin-path)/$EXECUTABLE"
    cp "$NATIVE" "$MACOS_DIR/$EXECUTABLE"
    echo "    native binary only: $(uname -m)"
fi
chmod +x "$MACOS_DIR/$EXECUTABLE"

# ---- Info.plist -------------------------------------------------------------
cp "$ROOT/Info.plist" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$CONTENTS/Info.plist"

# ---- Icon -------------------------------------------------------------------
ICON_SRC="$ROOT/Resources/icon-1024.png"
if [[ -f "$ICON_SRC" ]]; then
    ICONSET="$DIST/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for size in 16 32 64 128 256 512; do
        sips -z "$size" "$size" "$ICON_SRC" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z "$double" "$double" "$ICON_SRC" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    done
    cp "$ICON_SRC" "$ICONSET/icon_512x512@2x.png"
    iconutil -c icns "$ICONSET" -o "$RES_DIR/AppIcon.icns"
    rm -rf "$ICONSET"
    echo "    icon ok"
fi

# ---- Sign -------------------------------------------------------------------
IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(.*\)"/\1/p' | head -1 || true)"
SIGN_MODE="ad-hoc"
SIGN_ARGS=(--force --deep --entitlements "$ROOT/Soffit.entitlements")

if [[ -n "$IDENTITY" ]]; then
    if [[ "$IDENTITY" == Developer\ ID\ Application:* ]]; then
        SIGN_ARGS+=(--options runtime --timestamp --sign "$IDENTITY")
        SIGN_MODE="Developer ID ($IDENTITY)"
    elif [[ "$IDENTITY" == Apple\ Development:* ]]; then
        SIGN_ARGS+=(--sign "$IDENTITY")
        SIGN_MODE="Apple Development ($IDENTITY)"
    fi
fi

if [[ "$SIGN_MODE" == "ad-hoc" ]]; then
    SIGN_ARGS+=(--entitlements "$ROOT/Soffit.entitlements" --sign -)
fi

codesign "${SIGN_ARGS[@]}" "$APP"
codesign --verify --deep --strict "$APP"
echo "    signed: $SIGN_MODE"

# ---- Notarize (only when explicitly configured) -----------------------------
if [[ -n "${NOTARY_PROFILE:-}" && "$SIGN_MODE" == Developer\ ID* ]]; then
    ZIP_FOR_NOTARY="$DIST/notarize.zip"
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP_FOR_NOTARY"
    xcrun notarytool submit "$ZIP_FOR_NOTARY" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    rm -f "$ZIP_FOR_NOTARY"
    echo "    notarized and stapled"
else
    echo "    notarization skipped (no Developer ID profile; terminal installs do not need it)"
fi

# ---- Package ----------------------------------------------------------------
ZIP_NAME="$APP_NAME-$VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$DIST/$ZIP_NAME"
cp "$ROOT/install.sh" "$DIST/install.sh"

cd "$DIST"
shasum -a 256 "$ZIP_NAME" > SHA256SUMS
cd "$ROOT"

SIZE="$(du -sh "$APP" | cut -f1)"
BIN_SIZE="$(du -h "$MACOS_DIR/$EXECUTABLE" | cut -f1)"

echo
echo "==> $APP_NAME.app  ($SIZE, executable $BIN_SIZE, $(lipo -archs "$MACOS_DIR/$EXECUTABLE" 2>/dev/null || echo native))"
echo "==> Publish these three files from dist/:"
echo "    install.sh"
echo "    $ZIP_NAME"
echo "    SHA256SUMS"
