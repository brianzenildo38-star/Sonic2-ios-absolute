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
require_file "$ENGINE/RSDKv4/Networking.cpp"
require_file "$ENGINE/RSDKv4/Video.cpp"
require_file "$ENGINE/RSDKv4/NativeObjects/All.cpp"
require_file "$ENGINE/RSDKv4/NativeObjects/RetroGameLoop.cpp"
require_file "$ENGINE/RSDKv4/NativeObjects/PauseMenu.cpp"
require_file "$ENGINE/dependencies/all/tinyxml2/tinyxml2.cpp"
require_file "$ENGINE/dependencies/all/theoraplay/theoraplay.c"
require_file "$ENGINE/dependencies/all/theoraplay/theoraplay.h"
require_file "$ENGINE/dependencies/all/stb-image/stb_image.h"
require_dir "$ENGINE/dependencies/all/asio/asio/include"
require_dir "$ENGINE/dependencies/ios/Assets.xcassets"
require_file "$ENGINE/dependencies/ios/Base.lproj/LaunchScreen.storyboard"

mkdir -p "$BUILD" "$DEPS" "$INSTALL" "$OUTPUT"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
CC="$(xcrun --sdk iphoneos --find clang)"
AR="$(xcrun --sdk iphoneos --find ar)"
RANLIB="$(xcrun --sdk iphoneos --find ranlib)"
export SDKROOT="$SDK"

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
    print("Added RETRO_iOS to the SDL2 platform list.")
else:
    raise SystemExit("Could not locate the expected SDL2 platform condition in RetroEngine.hpp.")

old_apple = """#elif defined __APPLE__
#if __IPHONEOS__"""
new_apple = """#elif defined __APPLE__
#include <TargetConditionals.h>
#if TARGET_OS_IPHONE"""
if new_apple in text:
    print("iOS Apple platform detection is already present.")
elif old_apple in text:
    text = text.replace(old_apple, new_apple, 1)
    print("Changed Apple platform detection to TargetConditionals.h.")
else:
    raise SystemExit("Could not locate the legacy __IPHONEOS__ platform test in RetroEngine.hpp.")

old_sdl = """#elif RETRO_USING_SDL2
#include <SDL2/SDL.h>
#include <vorbis/vorbisfile.h>"""
new_sdl = """#elif RETRO_PLATFORM == RETRO_iOS
#include <SDL.h>
#include <vorbis/vorbisfile.h>
#elif RETRO_USING_SDL2
#include <SDL2/SDL.h>
#include <vorbis/vorbisfile.h>"""
if new_sdl in text:
    print("iOS SDL header branch is already present.")
elif old_sdl in text:
    text = text.replace(old_sdl, new_sdl, 1)
    print("Added the flat SDL framework header for iOS.")
else:
    raise SystemExit("Could not locate the generic SDL2 header branch in RetroEngine.hpp.")

documents_decl = """#if RETRO_PLATFORM == RETRO_iOS
const char *getDocumentsPath(void);
#endif
"""
touch_marker = "#define RETRO_USING_TOUCH"
if documents_decl not in text:
    if touch_marker not in text:
        raise SystemExit("Could not find RETRO_USING_TOUCH insertion point.")
    text = text.replace(touch_marker, touch_marker + chr(10) + documents_decl, 1)
    print("Added iOS Documents path declaration.")
else:
    print("iOS Documents path declaration is already present.")

path.write_text(text)

# Userdata.cpp owns the save-file calls and needs the iOS bridge declaration
# in its own translation unit. Keep it unconditional: non-iOS builds do not
# call the function, while iOS resolves it from ios_main.mm.
userdata = path.parent / "Userdata.cpp"
userdata_text = userdata.read_text()
userdata_include = '#include "RetroEngine.hpp"'
userdata_decl = 'extern const char *getDocumentsPath(void);'
if userdata_decl not in userdata_text:
    if userdata_include not in userdata_text:
        raise SystemExit("Could not find the RetroEngine.hpp include in Userdata.cpp.")
    userdata_text = userdata_text.replace(userdata_include, userdata_include + chr(10) + userdata_decl, 1)
    userdata.write_text(userdata_text)
    print("Added the Documents path bridge declaration directly to Userdata.cpp.")
else:
    print("Userdata.cpp already declares the Documents path bridge.")
PY

echo "Building libogg for arm64 iOS."
rm -rf "$DEPS/ogg" "$BUILD/ogg-build"
git clone --depth 1 --branch v1.3.5 https://github.com/xiph/ogg.git "$DEPS/ogg"
cmake -S "$DEPS/ogg" -B "$BUILD/ogg-build" -G Xcode \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT=iphoneos \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
    -DBUILD_TESTING=OFF \
    -DINSTALL_DOCS=OFF \
    -DINSTALL_PKG_CONFIG_MODULE=ON \
    -DINSTALL_CMAKE_PACKAGE_MODULE=ON \
    -DCMAKE_INSTALL_PREFIX="$INSTALL"
cmake --build "$BUILD/ogg-build" --config Release
cmake --install "$BUILD/ogg-build" --config Release --prefix "$INSTALL"
require_file "$INSTALL/lib/libogg.a"

echo "Building the Theora decoder for arm64 iOS (video playback dependency)."
rm -rf "$DEPS/theora" "$DEPS/libtheora-1.1.1"
mkdir -p "$DEPS/theora"
curl --fail --location --retry 3 \
    https://downloads.xiph.org/releases/theora/libtheora-1.1.1.tar.xz \
    --output "$DEPS/libtheora-1.1.1.tar.xz"
tar -xJf "$DEPS/libtheora-1.1.1.tar.xz" -C "$DEPS"
THEORA_SOURCE="$DEPS/libtheora-1.1.1"
(
    cd "$THEORA_SOURCE"
    export CC AR RANLIB
    export CPPFLAGS="-I$INSTALL/include"
    export CFLAGS="-O2 -arch arm64 -isysroot $SDK -miphoneos-version-min=13.0"
    export LDFLAGS="-arch arm64 -isysroot $SDK -miphoneos-version-min=13.0 -L$INSTALL/lib"
    export PKG_CONFIG_PATH="$INSTALL/lib/pkgconfig"
    ./configure \
        --host=arm-apple-darwin \
        --prefix="$INSTALL" \
        --disable-shared \
        --enable-static \
        --disable-encode \
        --disable-examples \
        --disable-spec \
        --disable-asm
    make -j"$(sysctl -n hw.ncpu)"
    make install
)
require_file "$INSTALL/include/theora/theoradec.h"
require_file "$INSTALL/lib/libtheoradec.a"

echo "Building libvorbis for arm64 iOS."
rm -rf "$DEPS/vorbis" "$BUILD/vorbis-build"
git clone --depth 1 --branch v1.3.7 https://github.com/xiph/vorbis.git "$DEPS/vorbis"
cmake -S "$DEPS/vorbis" -B "$BUILD/vorbis-build" -G Xcode \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT=iphoneos \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
    -DCMAKE_PREFIX_PATH="$INSTALL" \
    -DOGG_INCLUDE_DIR="$INSTALL/include" \
    -DOGG_LIBRARY="$INSTALL/lib/libogg.a" \
    -DBUILD_SHARED_LIBS=OFF \
    -DINSTALL_CMAKE_PACKAGE_MODULE=OFF \
    -DCMAKE_INSTALL_PREFIX="$INSTALL"
cmake --build "$BUILD/vorbis-build" --config Release
cmake --install "$BUILD/vorbis-build" --config Release --prefix "$INSTALL"
require_file "$INSTALL/lib/libvorbis.a"
require_file "$INSTALL/lib/libvorbisfile.a"

echo "Building SDL2's official iOS framework."
rm -rf "$SDL_SOURCE" "$SDL_DERIVED" "$BUILD/SDL2.framework"
git clone --depth 1 --branch release-2.30.11 https://github.com/libsdl-org/SDL.git "$SDL_SOURCE"
xcodebuild \
    -project "$SDL_SOURCE/Xcode/SDL/SDL.xcodeproj" \
    -scheme "Framework-iOS" \
    -configuration Release \
    -sdk iphoneos \
    -destination "generic/platform=iOS" \
    -derivedDataPath "$SDL_DERIVED" \
    CODE_SIGNING_ALLOWED=NO

SDL_FRAMEWORK="$(find "$SDL_DERIVED/Build/Products" -type d -name SDL2.framework -print -quit)"
[[ -n "$SDL_FRAMEWORK" ]] || fail "SDL2.framework was not produced by the Framework-iOS target."
ditto "$SDL_FRAMEWORK" "$BUILD/SDL2.framework"
require_file "$SDL_SOURCE/src/main/uikit/SDL_uikit_main.c"

echo "Generating the iOS Xcode project."
command -v xcodegen >/dev/null 2>&1 || fail "XcodeGen is not installed."
xcodegen generate --spec "$ROOT/ios/project.yml" --project "$ROOT/ios"
xcodebuild -list -project "$ROOT/ios/Sonic2Absolute.xcodeproj"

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
echo "Game data is intentionally not bundled. Copy your own Data.rsdk and the Mods folder into the app's Documents folder through Files."
