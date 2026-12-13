#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGINE="$ROOT/engine"
BUILD="$ROOT/build/ios"
DEPS="$BUILD/deps"
INSTALL="$DEPS/install"
SDL_SOURCE="$BUILD/SDL2-src"
SDL_DERIVED="$BUILD/sdl-derived"
OUTPUT="$BUILD/output"

fail() {
    echo "::error::$*" >&2
    exit 1
}

require_file() {
    [[ -f "$1" ]] || fail "Missing required source file: $1"
}

require_dir() {
    [[ -d "$1" ]] || fail "Missing required source directory: $1"
}

require_dir "$ENGINE/RSDKv4"
require_file "$ENGINE/RSDKv4/RetroEngine.hpp"
require_file "$ENGINE/RSDKv4/RetroEngine.cpp"
require_file "$ENGINE/RSDKv4/ModAPI.cpp"
require_file "$ENGINE/RSDKv4/NativeObjects/All.cpp"
require_file "$ENGINE/dependencies/all/tinyxml2/tinyxml2.cpp"
require_file "$ENGINE/dependencies/all/theoraplay/theoraplay.c"
require_dir "$ENGINE/dependencies/all/asio/asio/include"
require_dir "$ENGINE/dependencies/ios/Assets.xcassets"
require_file "$ENGINE/dependencies/ios/Base.lproj/LaunchScreen.storyboard"

mkdir -p "$BUILD" "$DEPS" "$INSTALL" "$OUTPUT"

echo "Patching the engine platform selection so iOS uses SDL2."
python3 - "$ENGINE/RSDKv4/RetroEngine.hpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
old = "|| RETRO_PLATFORM == RETRO_ANDROID || RETRO_PLATFORM == RETRO_SWITCH || RETRO_PLATFORM == RETRO_VITA"
new = old + " || RETRO_PLATFORM == RETRO_iOS"

if new in text:
    print("iOS SDL2 platform flag is already present.")
elif old in text:
    text = text.replace(old, new, 1)
    path.write_text(text)
    print("Added RETRO_iOS to the SDL2 platform list.")
else:
    raise SystemExit("Could not locate the expected SDL2 platform condition in RetroEngine.hpp.")
PY

echo "Building libogg for arm64 iOS."
git clone --depth 1 --branch v1.3.5 https://github.com/xiph/ogg.git "$DEPS/ogg"
cmake -S "$DEPS/ogg" -B "$BUILD/ogg-build" -G Xcode \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT=iphoneos \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
    -DBUILD_TESTING=OFF \
    -DINSTALL_DOCS=OFF \
    -DINSTALL_PKG_CONFIG_MODULE=OFF \
    -DINSTALL_CMAKE_PACKAGE_MODULE=ON \
    -DCMAKE_INSTALL_PREFIX="$INSTALL"
cmake --build "$BUILD/ogg-build" --config Release
cmake --install "$BUILD/ogg-build" --config Release --prefix "$INSTALL"

echo "Building libvorbis for arm64 iOS."
git clone --depth 1 --branch v1.3.7 https://github.com/xiph/vorbis.git "$DEPS/vorbis"
cmake -S "$DEPS/vorbis" -B "$BUILD/vorbis-build" -G Xcode \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT=iphoneos \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
    -DCMAKE_PREFIX_PATH="$INSTALL" \
    -DBUILD_SHARED_LIBS=OFF \
    -DINSTALL_CMAKE_PACKAGE_MODULE=OFF \
    -DCMAKE_INSTALL_PREFIX="$INSTALL"
cmake --build "$BUILD/vorbis-build" --config Release
cmake --install "$BUILD/vorbis-build" --config Release --prefix "$INSTALL"

require_file "$INSTALL/lib/libogg.a"
require_file "$INSTALL/lib/libvorbis.a"
require_file "$INSTALL/lib/libvorbisfile.a"

echo "Building SDL2's official iOS framework."
git clone --depth 1 --branch release-2.30.11 https://github.com/libsdl-org/SDL.git "$SDL_SOURCE"
xcodebuild \
    -project "$SDL_SOURCE/Xcode/SDL/SDL.xcodeproj" \
    -target "Framework-iOS" \
    -configuration Release \
    -sdk iphoneos \
    -derivedDataPath "$SDL_DERIVED" \
    CODE_SIGNING_ALLOWED=NO

SDL_FRAMEWORK="$(find "$SDL_DERIVED/Build/Products" -type d -name SDL2.framework -print -quit)"
[[ -n "$SDL_FRAMEWORK" ]] || fail "SDL2.framework was not produced by the Framework-iOS target."
ditto "$SDL_FRAMEWORK" "$BUILD/SDL2.framework"
require_file "$SDL_SOURCE/src/main/uikit/SDL_uikit_main.c"

echo "Generating the Xcode project."
command -v xcodegen >/dev/null 2>&1 || fail "XcodeGen is not installed."
(
    cd "$ROOT"
    xcodegen generate --spec ios/project.yml
)

echo "Compiling the unsigned iPhone application."
xcodebuild \
    -project "$ROOT/ios/Sonic2Absolute.xcodeproj" \
    -scheme Sonic2Absolute \
    -configuration Release \
    -sdk iphoneos \
    -destination "generic/platform=iOS" \
    -derivedDataPath "$BUILD/derived" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO

APP="$BUILD/derived/Build/Products/Release-iphoneos/Sonic2Absolute.app"
require_dir "$APP"

rm -rf "$BUILD/Payload"
mkdir -p "$BUILD/Payload" "$OUTPUT"
ditto "$APP" "$BUILD/Payload/Sonic2Absolute.app"
(
    cd "$BUILD"
    /usr/bin/zip -qry "$OUTPUT/Sonic2Absolute-unsigned.ipa" Payload
)
require_file "$OUTPUT/Sonic2Absolute-unsigned.ipa"

echo "Unsigned IPA created: $OUTPUT/Sonic2Absolute-unsigned.ipa"
echo "Game data is intentionally not bundled. Copy your own Data.rsdk and the mods folder into the app's Documents folder through Files."
