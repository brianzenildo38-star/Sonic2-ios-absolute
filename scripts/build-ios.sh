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
IOS_SDK="${IOS_SDK:-iphoneos}"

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

case "$IOS_SDK" in
    iphoneos)
        IOS_PLATFORM_DEST="iOS"
        IOS_MIN_VERSION_FLAG="-miphoneos-version-min=13.0"
        ;;
    iphonesimulator)
        IOS_PLATFORM_DEST="iOS Simulator"
        IOS_MIN_VERSION_FLAG="-mios-simulator-version-min=13.0"
        ;;
    *)
        fail "Unsupported IOS_SDK '$IOS_SDK'; use iphoneos or iphonesimulator."
        ;;
esac

require_dir "$ENGINE/RSDKv4"
require_file "$ENGINE/RSDKv4/RetroEngine.hpp"
require_file "$ENGINE/RSDKv4/Reader.cpp"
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
require_file "$ROOT/scripts/patch-ios-mod-scripts.py"

mkdir -p "$BUILD" "$DEPS" "$INSTALL" "$OUTPUT"
SDK="$(xcrun --sdk "$IOS_SDK" --show-sdk-path)"
CC="$(xcrun --sdk "$IOS_SDK" --find clang)"
AR="$(xcrun --sdk "$IOS_SDK" --find ar)"
RANLIB="$(xcrun --sdk "$IOS_SDK" --find ranlib)"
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

# The engine's stock CheckRSDKFile() uses a bare relative filename on iOS.
# Always open the base data pack from the app's writable Documents directory.
reader = path.parent / "Reader.cpp"
# Team Forever's RSDKv4 compiler resolves operands in the variableNames loop.
# Normalize Sonic 2 Absolute's keyDown/keyPress aliases immediately before
# that lookup (not at the later Storing Values section).
script_cpp = path.parent / "Script.cpp"
script_cpp_text = script_cpp.read_text()
script_lookup_marker = """                value = -1;
                for (int i = 0; i < VAR_MAX_CNT; ++i) {
                    if (StrComp(funcName, variableNames[i]))
                        value = i;
                }"""
script_lookup_patch = """                // Accept Sonic 2 Absolute input aliases before variable lookup.
                if (strncasecmp(funcName, "keyDown.", 8) == 0) {
                    char normalizedName[0x80];
                    snprintf(normalizedName, sizeof(normalizedName), "inputDown.%s", funcName + 8);
                    StrCopy(funcName, normalizedName);
                }
                else if (strncasecmp(funcName, "keyPress.", 9) == 0) {
                    char normalizedName[0x80];
                    snprintf(normalizedName, sizeof(normalizedName), "inputPress.%s", funcName + 9);
                    StrCopy(funcName, normalizedName);
                }

                value = -1;
                for (int i = 0; i < VAR_MAX_CNT; ++i) {
                    if (StrComp(funcName, variableNames[i]))
                        value = i;
                }"""
if script_lookup_patch not in script_cpp_text:
    if script_lookup_marker not in script_cpp_text:
        raise SystemExit("Could not locate Script.cpp variableNames lookup loop.")
    script_cpp_text = script_cpp_text.replace(script_lookup_marker, script_lookup_patch, 1)
    script_cpp.write_text(script_cpp_text)
    print("Added keyDown/keyPress aliases immediately before variableNames lookup.")
else:
    print("Correct keyDown/keyPress lookup aliases are already present.")

# Absolute's 471 script files use inconsistent casing for valid native opcodes
# (for example Abs/abs and PlaySfx/playsfx). RSDK's StrComp is case-sensitive.
# Apply a case-insensitive comparison only to native opcode lookup on this iOS
# build. Keep funcName untouched because it is also used to find argument text.
script_name_helper_marker = """void ConvertFunctionText(char *text)
{"""
script_name_helper = """static bool iOSScriptNameEqualIgnoreCase(const char *a, const char *b)
{
    if (!a || !b)
        return a == b;

    while (*a && *b) {
        unsigned char ca = static_cast<unsigned char>(*a);
        unsigned char cb = static_cast<unsigned char>(*b);
        if (ca >= 'A' && ca <= 'Z')
            ca = static_cast<unsigned char>(ca - 'A' + 'a');
        if (cb >= 'A' && cb <= 'Z')
            cb = static_cast<unsigned char>(cb - 'A' + 'a');
        if (ca != cb)
            return false;
        ++a;
        ++b;
    }
    return *a == *b;
}

void ConvertFunctionText(char *text)
{"""
if script_name_helper not in script_cpp_text:
    if script_name_helper_marker not in script_cpp_text:
        raise SystemExit("Could not locate ConvertFunctionText() for the iOS opcode-name helper.")
    script_cpp_text = script_cpp_text.replace(script_name_helper_marker, script_name_helper, 1)
    script_cpp.write_text(script_cpp_text)
    print("Added case-insensitive matching for registered iOS script opcodes.")
else:
    print("iOS case-insensitive opcode matching is already present.")

# SetClassicFadeOut is a longer legacy name than the engine's SetClassicFade.
# Preserve the original token and map it to the native opcode separately.
classic_fade_patch = """    int opcode     = 0;
    int opcodeSize = 0;
    int textPos    = 0;
    int namePos    = 0;
    for (namePos = 0; text[namePos] != '(' && text[namePos]; ++namePos) funcName[namePos] = text[namePos];
    funcName[namePos] = 0;
"""
classic_fade_replacement = """    int opcode     = 0;
    int opcodeSize = 0;
    int textPos    = 0;
    int namePos    = 0;
    for (namePos = 0; text[namePos] != '(' && text[namePos]; ++namePos) funcName[namePos] = text[namePos];
    funcName[namePos] = 0;
    // Keep the original command text intact: its longer name determines
    // where the first argument begins in the source line.
    bool classicFadeAlias = iOSScriptNameEqualIgnoreCase(funcName, "SetClassicFadeOut");
"""
if classic_fade_replacement not in script_cpp_text:
    if classic_fade_patch not in script_cpp_text:
        raise SystemExit("Could not locate ConvertFunctionText() function-name extraction.")
    script_cpp_text = script_cpp_text.replace(classic_fade_patch, classic_fade_replacement, 1)
    script_cpp.write_text(script_cpp_text)
    print("Mapped SetClassicFadeOut to the engine's native SetClassicFade opcode.")
else:
    print("SetClassicFadeOut compatibility alias is already present.")

# Match the legacy command to the native opcode without shortening funcName.
# ConvertFunctionText must retain the original text offset because the alias
# is three characters longer than SetClassicFade.
lookup_old = "if (StrComp(funcName, functions[i].name)) {"
lookup_new = 'if (StrComp(funcName, functions[i].name) || iOSScriptNameEqualIgnoreCase(funcName, functions[i].name) || (classicFadeAlias && StrComp(functions[i].name, "SetClassicFade"))) {'
if lookup_new not in script_cpp_text:
    if lookup_old not in script_cpp_text:
        raise SystemExit("Could not locate ConvertFunctionText opcode lookup.")
    script_cpp_text = script_cpp_text.replace(lookup_old, lookup_new, 1)
offset_old = "textPos    = StrLength(functions[i].name);"
offset_new = "textPos    = StrLength(funcName);"
if offset_new not in script_cpp_text:
    if offset_old not in script_cpp_text:
        raise SystemExit("Could not locate ConvertFunctionText argument offset.")
    script_cpp_text = script_cpp_text.replace(offset_old, offset_new, 1)

# Record iOS touch hit-tests so simulator checks can prove the scripts receive
# finger positions inside the virtual d-pad and action-button rectangles.
touch_rect_old = """                    if (touchDown[f] && touchX[f] > scriptEng.operands[0] && touchX[f] < scriptEng.operands[2] && touchY[f] > scriptEng.operands[1]
                        && touchY[f] < scriptEng.operands[3]) {
                        scriptEng.checkResult = f;
                    }"""
touch_rect_new = """                    if (touchDown[f] && touchX[f] > scriptEng.operands[0] && touchX[f] < scriptEng.operands[2] && touchY[f] > scriptEng.operands[1]
                        && touchY[f] < scriptEng.operands[3]) {
                        scriptEng.checkResult = f;
#if RETRO_PLATFORM == RETRO_iOS
                        static Uint32 lastIOSTouchHitLog = 0;
                        Uint32 now = SDL_GetTicks();
                        if (now - lastIOSTouchHitLog >= 300) {
                            PrintLog("[iOS touch] hit rect=(%d,%d,%d,%d) finger=(%d,%d)",
                                     scriptEng.operands[0], scriptEng.operands[1],
                                     scriptEng.operands[2], scriptEng.operands[3],
                                     touchX[f], touchY[f]);
                            lastIOSTouchHitLog = now;
                        }
#endif
                    }"""
if touch_rect_new not in script_cpp_text:
    if touch_rect_old not in script_cpp_text:
        raise SystemExit("Could not locate FUNC_CHECKTOUCHRECT for iOS touch-hit diagnostics.")
    script_cpp_text = script_cpp_text.replace(touch_rect_old, touch_rect_new, 1)
    print("Added iOS CheckTouchRect hit diagnostics.")
else:
    print("iOS CheckTouchRect hit diagnostics are already present.")

script_cpp.write_text(script_cpp_text)
print("Fixed SetClassicFadeOut opcode alias and preserved its full argument offset.")

reader_text = reader.read_text()
reader_old = """    char filePathBuffer[0x100];
#if RETRO_PLATFORM == RETRO_OSX
    sprintf(filePathBuffer, "%s/%s", gamePath, filePath);
#else
    sprintf(filePathBuffer, "%s", filePath);
#endif"""
reader_new = """    char filePathBuffer[0x100];
#if RETRO_PLATFORM == RETRO_iOS
    const char *documentsPath = getDocumentsPath();
    if (!documentsPath || !documentsPath[0]) {
        PrintLog("iOS Documents path is unavailable while opening data pack '%s'.", filePath);
        return false;
    }
    snprintf(filePathBuffer, sizeof(filePathBuffer), "%s/%s", documentsPath, filePath);
#elif RETRO_PLATFORM == RETRO_OSX
    snprintf(filePathBuffer, sizeof(filePathBuffer), "%s/%s", gamePath, filePath);
#else
    snprintf(filePathBuffer, sizeof(filePathBuffer), "%s", filePath);
#endif"""
if reader_new not in reader_text:
    if reader_old not in reader_text:
        raise SystemExit("Could not locate CheckRSDKFile() path construction in Reader.cpp.")
    reader_text = reader_text.replace(reader_old, reader_new, 1)
    reader.write_text(reader_text)
    print("Changed iOS Data.rsdk lookup to the absolute Documents path.")
else:
    print("Absolute iOS Data.rsdk lookup is already present.")

reader_loose_old = "#if RETRO_PLATFORM == RETRO_OSX || RETRO_PLATFORM == RETRO_ANDROID"
reader_loose_new = "#if RETRO_PLATFORM == RETRO_OSX || RETRO_PLATFORM == RETRO_ANDROID || RETRO_PLATFORM == RETRO_iOS"
if reader_loose_new not in reader_text:
    if reader_loose_old not in reader_text:
        raise SystemExit("Could not locate LoadFile() platform path condition in Reader.cpp.")
    reader_text = reader_text.replace(reader_loose_old, reader_loose_new, 1)
    reader.write_text(reader_text)
    print("Routed iOS loose-file reads through gamePath/Documents.")
else:
    print("iOS loose-file reads already use gamePath/Documents.")

# Resolve loose Scripts/ files from the active mod directory on iOS.
# This is needed because the engine's forceUseScripts path is relative to
# Documents, while the bundled mod scripts live under Documents/mods/<mod>/.
script_patch = """#if RETRO_PLATFORM == RETRO_OSX || RETRO_PLATFORM == RETRO_ANDROID || RETRO_PLATFORM == RETRO_iOS
#if RETRO_USE_MOD_LOADER
    if (addPath) {"""
script_replacement = """#if RETRO_PLATFORM == RETRO_iOS && RETRO_USE_MOD_LOADER
    if (forceUseScripts && !forceFolder && std::string(filePathBuf).rfind("Scripts/", 0) == 0) {
        for (int modIndex = 0; modIndex < modList.size(); ++modIndex) {
            if (!modList[modIndex].active)
                continue;
            char scriptPath[0x100];
            snprintf(scriptPath, sizeof(scriptPath), "%smods/%s/Data/%s",
                     modsPath, modList[modIndex].folder.c_str(), filePathBuf);
            FileIO *scriptFile = fOpen(scriptPath, "rb");
            if (scriptFile) {
                fClose(scriptFile);
                StrCopy(filePathBuf, scriptPath);
                forceFolder = true;
                addPath = false;
                PrintLog("Resolved iOS mod script '%s' to '%s'", filePath, filePathBuf);
                break;
            }
        }
    }
#endif

#if RETRO_PLATFORM == RETRO_OSX || RETRO_PLATFORM == RETRO_ANDROID || RETRO_PLATFORM == RETRO_iOS
#if RETRO_USE_MOD_LOADER
    if (addPath) {"""
reader_text = reader.read_text()
if script_replacement not in reader_text:
    if script_patch not in reader_text:
        raise SystemExit("Could not locate Reader.cpp loose-file path block for script lookup patch.")
    reader_text = reader_text.replace(script_patch, script_replacement, 1)
    reader.write_text(reader_text)
    print("Added active-mod Scripts/ lookup for iOS.")
else:
    print("Active-mod Scripts/ lookup for iOS is already present.")

# Patch the engine entry point so iOS never launches into the developer menu.
main_cpp = path.parent / "main.cpp"
main_text = main_cpp.read_text()
main_old = """#if !RETRO_USE_ORIGINAL_CODE
    parseArguments(argc, argv);
#endif

    SDL_SetHint(SDL_HINT_WINRT_HANDLE_BACK_BUTTON, "1");"""
main_new = """#if !RETRO_USE_ORIGINAL_CODE
    parseArguments(argc, argv);
#endif

#if RETRO_PLATFORM == RETRO_iOS
    // The iOS app is a retail-style launch: never expose the desktop developer
    // console/menu, even if SDL or the host supplies a console=true argument.
    Engine.devMenu = false;
    Engine.consoleEnabled = false;
#endif

    SDL_SetHint(SDL_HINT_WINRT_HANDLE_BACK_BUTTON, "1");"""
if main_new not in main_text:
    if main_old not in main_text:
        raise SystemExit("Could not locate main.cpp startup argument block.")
    main_text = main_text.replace(main_old, main_new, 1)
    main_cpp.write_text(main_text)
    print("Disabled developer menu and console mode for iOS startup.")
else:
    print("iOS developer menu/console startup override is already present.")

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

# The default settings.ini path also needs to be explicit on iOS. BASE_PATH is
# empty in this port, and a relative write can land outside Documents.
settings_old = """#elif RETRO_PLATFORM == RETRO_OSX || RETRO_PLATFORM == RETRO_ANDROID
    sprintf(buffer, "%s/settings.ini", gamePath);
#else
    sprintf(buffer, BASE_PATH "settings.ini");
#endif"""
settings_new = """#elif RETRO_PLATFORM == RETRO_OSX || RETRO_PLATFORM == RETRO_ANDROID
    sprintf(buffer, "%s/settings.ini", gamePath);
#elif RETRO_PLATFORM == RETRO_iOS
    snprintf(buffer, sizeof(buffer), "%s/settings.ini", getDocumentsPath());
#else
    sprintf(buffer, BASE_PATH "settings.ini");
#endif"""
if settings_new not in userdata_text:
    if settings_old not in userdata_text:
        raise SystemExit("Could not locate settings.ini path selection in Userdata.cpp.")
    userdata_text = userdata_text.replace(settings_old, settings_new, 1)
    userdata.write_text(userdata_text)
    print("Routed iOS settings.ini reads/writes to Documents.")
else:
    print("iOS settings.ini already uses Documents.")

# On iOS, save redirection can target a mod-relative path. Set gamePath and
# modsPath to the app's absolute Documents directory instead of leaving them
# empty (BASE_PATH is intentionally empty because the app chdirs into Documents).
userdata_path_block = """        sceIoMkdir(dirBuffer, 0777);
    }
#endif

    char buffer[0x100];"""
userdata_path_replacement = """        sceIoMkdir(dirBuffer, 0777);
    }
#elif RETRO_PLATFORM == RETRO_iOS
    {
        const char *documentsPath = getDocumentsPath();
        if (documentsPath && documentsPath[0]) {
            snprintf(gamePath, sizeof(gamePath), "%s/", documentsPath);
#if RETRO_USE_MOD_LOADER
            snprintf(modsPath, sizeof(modsPath), "%s/", documentsPath);
#endif
        }
    }
#endif

    char buffer[0x100];"""
if "const char *documentsPath = getDocumentsPath();" not in userdata_text:
    if userdata_path_block not in userdata_text:
        raise SystemExit("Could not locate the end of InitUserdata() platform setup.")
    userdata_text = userdata_text.replace(userdata_path_block, userdata_path_replacement, 1)
    userdata.write_text(userdata_text)
    print("Set iOS gamePath/modsPath to the absolute Documents directory for save redirection.")
else:
    print("iOS gamePath/modsPath Documents setup is already present.")

# RSDK's resolver must handle relative paths such as "mods" when the iOS
# working directory is Documents. An empty parent path must mean current_path,
# not an empty directory_iterator (which can throw and terminate startup).
modapi = path.parent / "ModAPI.cpp"
modapi_text = modapi.read_text()
if "parentPath = fs::current_path(cwdError)" not in modapi_text:
    start = modapi_text.find("fs::path resolvePath(fs::path given)\n{")
    end = modapi_text.find("\nvoid InitMods()", start)
    if start < 0 or end < 0:
        raise SystemExit("Could not locate ModAPI.cpp resolvePath() for the iOS-safe path fix.")
    replacement = r"""fs::path resolvePath(fs::path given)
{
    if (given.empty())
        return given;

#if RETRO_PLATFORM != RETRO_SWITCH && RETRO_PLATFORM != RETRO_VITA
    if (given.is_relative()) {
        std::error_code cwdError;
        const fs::path cwd = fs::current_path(cwdError);
        if (!cwdError)
            given = cwd / given;
    }
#endif

    fs::path parentPath = given.parent_path();
    if (parentPath.empty()) {
        std::error_code cwdError;
        parentPath = fs::current_path(cwdError);
        if (cwdError)
            return given;
    }

    std::error_code iterError;
    fs::directory_iterator it(parentPath, iterError);
    const fs::directory_iterator end;
    if (iterError)
        return given;

    auto foldCase = [](std::string value) {
        for (char &ch : value) {
            if (ch >= 'A' && ch <= 'Z')
                ch = static_cast<char>(ch - 'A' + 'a');
        }
        return value;
    };
    const std::string wantedName = foldCase(given.filename().string());

    while (it != end) {
        const fs::path candidate = it->path();
        if (foldCase(candidate.filename().string()) == wantedName)
            return candidate;

        it.increment(iterError);
        if (iterError)
            break;
    }
    return given;
}
"""
    modapi_text = modapi_text[:start] + replacement + modapi_text[end:]
    if "#include <system_error>" not in modapi_text:
        modapi_text = modapi_text.replace(
            "#include <filesystem>",
            "#include <filesystem>\n#include <system_error>",
            1
        )
    modapi.write_text(modapi_text)
    print("Patched ModAPI.cpp resolvePath() for iOS Documents-relative paths.")
else:
    print("ModAPI.cpp already contains the iOS-safe path resolver.")

# SDL may report more touch points than the engine's fixed eight-slot arrays.
engine_cpp = path.parent / "RetroEngine.cpp"
engine_text = engine_cpp.read_text()
touch_old = """int count = SDL_GetNumTouchFingers(Engine.sdlEvents.tfinger.touchId);
                touches   = 0;"""
touch_new = """#if RETRO_PLATFORM == RETRO_iOS
                if (Engine.sdlEvents.type == SDL_FINGERDOWN) {
                    PrintLog("[iOS touch] SDL finger-down x=%.3f y=%.3f",
                             Engine.sdlEvents.tfinger.x, Engine.sdlEvents.tfinger.y);
                }
#endif
                int count = SDL_GetNumTouchFingers(Engine.sdlEvents.tfinger.touchId);
                if (count > 8)
                    count = 8;
                touches   = 0;"""
if touch_new not in engine_text:
    if touch_old not in engine_text:
        raise SystemExit("Could not locate SDL touch enumeration for the bounds check.")
    engine_text = engine_text.replace(touch_old, touch_new, 1)
    engine_cpp.write_text(engine_text)
    print("Added an eight-finger bound to the touch input array.")
else:
    print("Touch input array bound is already present.")

# Keep the accelerated renderer as the preferred path, but do not abort iOS
# startup when SDL cannot create it; retry with SDL's software renderer.
drawing = path.parent / "Drawing.cpp"
drawing_text = drawing.read_text()
renderer_old = """    Engine.renderer = SDL_CreateRenderer(Engine.window, -1, SDL_RENDERER_ACCELERATED);

    if (!Engine.renderer) {"""
renderer_new = """    Engine.renderer = SDL_CreateRenderer(Engine.window, -1, SDL_RENDERER_ACCELERATED);

#if RETRO_PLATFORM == RETRO_iOS
    if (!Engine.renderer) {
        PrintLog("Accelerated renderer unavailable; trying SDL software renderer. SDL error: %s", SDL_GetError());
        SDL_ClearError();
        Engine.renderer = SDL_CreateRenderer(Engine.window, -1, SDL_RENDERER_SOFTWARE);
    }
#endif

    if (!Engine.renderer) {"""
if renderer_new not in drawing_text:
    if renderer_old not in drawing_text:
        raise SystemExit("Could not locate SDL renderer creation for the iOS fallback.")
    drawing_text = drawing_text.replace(renderer_old, renderer_new, 1)
    drawing.write_text(drawing_text)
    print("Added iOS software-renderer fallback.")
else:
    print("iOS software-renderer fallback is already present.")

# The upstream mobile path assumes SDL always reports a desktop display mode.
# Initialize the mode and try display bounds before falling back to the normal
# 426px logical width; this prevents invalid dimensions or division by zero.
mobile_display_old = """    SDL_DisplayMode dm;
    SDL_GetDesktopDisplayMode(0, &dm);

    bool landscape = dm.h < dm.w;
    int h          = landscape ? dm.w : dm.h;
    int w          = landscape ? dm.h : dm.w;

    SCREEN_XSIZE = ((float)SCREEN_YSIZE * h / w);
    if (SCREEN_XSIZE % 2)
        ++SCREEN_XSIZE;

    if (SCREEN_XSIZE >= 500)
        SCREEN_XSIZE = 500;"""
mobile_display_new = """    SDL_DisplayMode dm = {};
    int displayW = 0;
    int displayH = 0;
    if (SDL_GetDesktopDisplayMode(0, &dm) == 0) {
        displayW = dm.w;
        displayH = dm.h;
    }

    if (displayW <= 0 || displayH <= 0) {
        SDL_Rect bounds = {};
        if (SDL_GetDisplayBounds(0, &bounds) == 0) {
            displayW = bounds.w;
            displayH = bounds.h;
        }
    }

    if (displayW > 0 && displayH > 0) {
        bool landscape = displayH < displayW;
        int h          = landscape ? displayW : displayH;
        int w          = landscape ? displayH : displayW;
        SCREEN_XSIZE   = ((float)SCREEN_YSIZE * h / w);
    }
    else {
        PrintLog("WARNING: SDL could not query the display size; using default logical width.");
        SCREEN_XSIZE = DEFAULT_SCREEN_XSIZE;
    }

    if (SCREEN_XSIZE % 2)
        ++SCREEN_XSIZE;

    if (SCREEN_XSIZE >= 500)
        SCREEN_XSIZE = 500;"""
if mobile_display_new not in drawing_text:
    if mobile_display_old not in drawing_text:
        raise SystemExit("Could not locate the mobile display-mode block in Drawing.cpp.")
    drawing_text = drawing_text.replace(mobile_display_old, mobile_display_new, 1)
    print("Added validated iOS/mobile display-mode detection and safe fallback.")

# Make the diagnostic file path explicit instead of relying on the process
# working directory. The iOS app exposes its Documents directory to Files.
debug_path = path.parent / "Debug.hpp"
debug_text = debug_path.read_text()
old_path = """#else
        sprintf(pathBuffer, BASE_PATH "log.txt");
#endif"""
new_path = """#elif RETRO_PLATFORM == RETRO_iOS
        snprintf(pathBuffer, sizeof(pathBuffer), "%s/log.txt", getDocumentsPath());
#else
        sprintf(pathBuffer, BASE_PATH "log.txt");
#endif"""
count = debug_text.count(old_path)
if count != 2 and new_path not in debug_text:
    raise SystemExit(f"Expected two log path blocks in Debug.hpp, found {count}; refusing an uncertain patch.")
if old_path in debug_text:
    debug_text = debug_text.replace(old_path, new_path)
    debug_path.write_text(debug_text)
    print("Routed both iOS PrintLog overloads directly to Documents/log.txt.")
else:
    print("Explicit iOS Documents log path is already present.")

# iOS is a mobile device just like Android. The original condition overwrote
# the dynamic screen width with the desktop configuration (426 * scale), which
# then desynchronized rendering and touch coordinate dimensions.
screen_dimensions_old = """#if RETRO_PLATFORM != RETRO_ANDROID
    SetScreenDimensions(SCREEN_XSIZE_CONFIG * Engine.windowScale, SCREEN_YSIZE * Engine.windowScale);
#else
    SetScreenDimensions(SCREEN_XSIZE, SCREEN_YSIZE);
#endif"""
screen_dimensions_new = """#if RETRO_PLATFORM == RETRO_ANDROID || RETRO_PLATFORM == RETRO_iOS
    SetScreenDimensions(SCREEN_XSIZE, SCREEN_YSIZE);
#else
    SetScreenDimensions(SCREEN_XSIZE_CONFIG * Engine.windowScale, SCREEN_YSIZE * Engine.windowScale);
#endif"""
if screen_dimensions_new not in drawing_text:
    if screen_dimensions_old not in drawing_text:
        raise SystemExit("Could not locate SetScreenDimensions platform selection in Drawing.cpp.")
    drawing_text = drawing_text.replace(screen_dimensions_old, screen_dimensions_new, 1)
    print("Kept iOS screen, renderer and touch dimensions on the mobile coordinate path.")
    drawing.write_text(drawing_text)
else:
    print("iOS mobile screen-dimension path is already present.")
PY

echo "Enabling persistent iOS startup diagnostics."
python3 - "$ENGINE/RSDKv4/Debug.hpp" "$ENGINE/RSDKv4/RetroEngine.cpp" <<'PY'
from pathlib import Path
import sys

debug = Path(sys.argv[1])
text = debug.read_text()
old = "if (engineDebugMode) {"
new = "if (engineDebugMode || RETRO_PLATFORM == RETRO_iOS) {"
count = text.count(old)
if count != 2 and new not in text:
    raise SystemExit(f"Expected two PrintLog guards in Debug.hpp, found {count}; refusing an uncertain patch.")
if old in text:
    text = text.replace(old, new)
    debug.write_text(text)
    print("Enabled PrintLog-to-log.txt on iOS.")
else:
    print("iOS PrintLog logging is already enabled.")

engine = Path(sys.argv[2])
text = engine.read_text()
replacements = [
    ("    InitUserdata();", "    InitUserdata();\n    PrintLog(\"iOS startup: InitUserdata complete\");"),
    ("    InitMods();", "    InitMods();\n    PrintLog(\"iOS startup: InitMods complete\");"),
    ("    CheckRSDKFile(dest);", "    PrintLog(\"iOS startup: checking data pack '%s'\", dest);\n    CheckRSDKFile(dest);\n    PrintLog(\"iOS startup: data pack check complete\");"),
    ("    if (LoadGameConfig(\"Data/Game/GameConfig.bin\")) {", "    PrintLog(\"iOS startup: loading Data/Game/GameConfig.bin\");\n    if (LoadGameConfig(\"Data/Game/GameConfig.bin\")) {\n        PrintLog(\"iOS startup: GameConfig loaded\");"),
    ("        if (InitRenderDevice()) {", "        PrintLog(\"iOS startup: initializing render device\");\n        if (InitRenderDevice()) {\n            PrintLog(\"iOS startup: render device ready\");"),
    ("            if (InitAudioPlayback()) {", "            PrintLog(\"iOS startup: initializing audio\");\n            if (InitAudioPlayback()) {\n                PrintLog(\"iOS startup: audio initialization complete\");"),
    ("                InitFirstStage();", "                PrintLog(\"iOS startup: initializing first stage\");\n                InitFirstStage();\n                PrintLog(\"iOS startup: first stage initialized\");"),
]
for old, new in replacements:
    if new in text:
        continue
    if old not in text:
        raise SystemExit(f"Expected engine marker not found: {old!r}; refusing an uncertain patch.")
    text = text.replace(old, new, 1)
engine.write_text(text)
print("Added startup checkpoints for data, GameConfig, rendering, audio, and first stage.")
PY

echo "Adding native SFX pitch support for Sonic 2 Absolute."
python3 - "$ENGINE/RSDKv4/Audio.hpp" "$ENGINE/RSDKv4/Audio.cpp" "$ENGINE/RSDKv4/Script.cpp" <<'PY'
from pathlib import Path
import sys

audio_h, audio_cpp, script_cpp = map(Path, sys.argv[1:])

def replace_once(path: Path, old: str, new: str, label: str) -> None:
    text = path.read_text()
    if new in text:
        print(f"{label} is already present.")
        return
    if old not in text:
        raise SystemExit(f"Could not locate {label} insertion point in {path}.")
    path.write_text(text.replace(old, new, 1))
    print(f"Applied {label}.")

replace_once(audio_h,
"""    byte loopSFX;
    sbyte pan;
};""",
"""    byte loopSFX;
    sbyte pan;
    int pitch;
    double samplePosition;
};""", "SFX pitch channel state")
replace_once(audio_h,
"void SetSfxAttributes(int sfx, int loopCount, sbyte pan);\n",
"void SetSfxAttributes(int sfx, int loopCount, sbyte pan);\nvoid SetSfxPitch(int sfx, int pitch);\n",
"SetSfxPitch declaration")
replace_once(audio_cpp,
"""    sfxInfo->loopSFX      = loop;
    sfxInfo->pan          = 0;
    UnlockAudioDevice();""",
"""    sfxInfo->loopSFX      = loop;
    sfxInfo->pan          = 0;
    sfxInfo->pitch        = 100;
    sfxInfo->samplePosition = 0.0;
    UnlockAudioDevice();""", "SFX pitch default initialization")
replace_once(audio_cpp,
"""    sfxInfo->sfxID       = sfx;
    UnlockAudioDevice();
}""",
"""    sfxInfo->sfxID       = sfx;
    UnlockAudioDevice();
}

void SetSfxPitch(int sfx, int pitch)
{
    // Absolute expresses pitch as a percentage: 100 is normal speed.
    if (pitch < 25)
        pitch = 25;
    if (pitch > 400)
        pitch = 400;

    LockAudioDevice();
    for (int i = 0; i < CHANNEL_COUNT; ++i) {
        if (sfxChannels[i].sfxID == sfx)
            sfxChannels[i].pitch = pitch;
    }
    UnlockAudioDevice();
}

""", "SetSfxPitch implementation")

old_mix = """            if (sfx->samplePtr) {
                Sint16 buffer[MIX_BUFFER_SAMPLES];

                size_t samples_done = 0;
                while (samples_done != samples_to_do) {
                    size_t sampleLen = (sfx->sampleLength < samples_to_do - samples_done) ? sfx->sampleLength : samples_to_do - samples_done;
                    memcpy(&buffer[samples_done], sfx->samplePtr, sampleLen * sizeof(Sint16));

                    samples_done += sampleLen;
                    sfx->samplePtr += sampleLen;
                    sfx->sampleLength -= sampleLen;

                    if (sfx->sampleLength == 0) {
                        if (sfx->loopSFX) {
                            sfx->samplePtr    = sfxList[sfx->sfxID].buffer;
                            sfx->sampleLength = sfxList[sfx->sfxID].length;
                        }
                        else {
                            MEM_ZEROP(sfx);
                            sfx->sfxID = -1;
                            break;
                        }
                    }
                }

#if RETRO_USING_SDL1 || RETRO_USING_SDL2
                ProcessAudioMixing(mix_buffer, buffer, (int)samples_done, sfxVolume, sfx->pan);
#endif
            }
"""
new_mix = """            if (sfx->samplePtr) {
                // SFX buffers have already been converted to the active SDL
                // channel layout. Resample by whole audio frames so stereo
                // left/right samples remain paired while pitch changes.
                Sint16 buffer[MIX_BUFFER_SAMPLES];
                memset(buffer, 0, sizeof(buffer));

                int channels = audioDeviceFormat.channels > 0 ? audioDeviceFormat.channels : 2;
                const size_t framesToDo = samples_to_do / (size_t)channels;
                const double pitchStep = (double)(sfx->pitch > 0 ? sfx->pitch : 100) / 100.0;
                size_t framesDone = 0;

                while (framesDone < framesToDo) {
                    size_t availableFrames = sfx->sampleLength / (size_t)channels;
                    if (availableFrames == 0) {
                        if (sfx->loopSFX && sfxList[sfx->sfxID].buffer && sfxList[sfx->sfxID].length >= (size_t)channels) {
                            sfx->samplePtr = sfxList[sfx->sfxID].buffer;
                            sfx->sampleLength = sfxList[sfx->sfxID].length;
                            sfx->samplePosition = 0.0;
                            availableFrames = sfx->sampleLength / (size_t)channels;
                        }
                        else {
                            MEM_ZEROP(sfx);
                            sfx->sfxID = -1;
                            break;
                        }
                    }

                    while (sfx->samplePosition >= (double)availableFrames) {
                        if (sfx->loopSFX && availableFrames > 0) {
                            sfx->samplePosition -= (double)availableFrames;
                            sfx->samplePtr = sfxList[sfx->sfxID].buffer;
                            sfx->sampleLength = sfxList[sfx->sfxID].length;
                            availableFrames = sfx->sampleLength / (size_t)channels;
                        }
                        else {
                            MEM_ZEROP(sfx);
                            sfx->sfxID = -1;
                            break;
                        }
                    }
                    if (sfx->sfxID < 0 || !sfx->samplePtr || availableFrames == 0)
                        break;

                    const size_t index0 = (size_t)sfx->samplePosition;
                    const size_t index1 = index0 + 1 < availableFrames ? index0 + 1 : index0;
                    const double fraction = sfx->samplePosition - (double)index0;
                    for (int channel = 0; channel < channels; ++channel) {
                        const Sint16 first = sfx->samplePtr[index0 * (size_t)channels + (size_t)channel];
                        const Sint16 second = sfx->samplePtr[index1 * (size_t)channels + (size_t)channel];
                        const double value = (double)first + ((double)second - (double)first) * fraction;
                        buffer[framesDone * (size_t)channels + (size_t)channel] = (Sint16)value;
                    }

                    sfx->samplePosition += pitchStep;
                    ++framesDone;
                }

#if RETRO_USING_SDL1 || RETRO_USING_SDL2
                // The zero-initialized tail is silence when a non-looping SFX
                // ends part-way through this callback.
                ProcessAudioMixing(mix_buffer, buffer, (int)samples_to_do, sfxVolume, sfx->pan);
#endif
            }
"""
if old_mix not in audio_cpp.read_text() and new_mix not in audio_cpp.read_text():
    raise SystemExit("Could not locate the existing SFX audio mixer.")
replace_once(audio_cpp, old_mix, new_mix, "frame-preserving SFX pitch resampler")

replace_once(script_cpp,
'    FunctionInfo("SetSfxAttributes", 3),',
'    FunctionInfo("SetSfxAttributes", 3),\n    FunctionInfo("SetSfxPitch", 2),',
"SetSfxPitch script function registration")
replace_once(script_cpp,
"    FUNC_SETSFXATTRIBUTES,\n",
"    FUNC_SETSFXATTRIBUTES,\n    FUNC_SETSFXPITCH,\n",
"SetSfxPitch opcode enumeration")
replace_once(script_cpp,
"""            case FUNC_SETSFXATTRIBUTES:
                opcodeSize = 0;
                SetSfxAttributes(scriptEng.operands[0], scriptEng.operands[1], scriptEng.operands[2]);
                break;
""",
"""            case FUNC_SETSFXATTRIBUTES:
                opcodeSize = 0;
                SetSfxAttributes(scriptEng.operands[0], scriptEng.operands[1], scriptEng.operands[2]);
                break;
            case FUNC_SETSFXPITCH:
                opcodeSize = 0;
                SetSfxPitch(scriptEng.operands[0], scriptEng.operands[1]);
                break;
""", "SetSfxPitch interpreter case")
PY
echo "Adding simulator-only mobile-touch test option."
python3 - "$ENGINE/RSDKv4/RetroEngine.cpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
old = "    ReadSaveRAMData();"
new = """    ReadSaveRAMData();
#if RETRO_PLATFORM == RETRO_iOS
    // CI opts in explicitly; normal iPhone preferences are never overwritten.
    if (SDL_getenv("SONIC2_IOS_TEST_TOUCH")) {
        saveRAM[295] = 1;
        PrintLog("[iOS test] mobile virtual controls enabled for simulator test.");
    }
#endif"""
if new not in text:
    if text.count(old) != 1:
        raise SystemExit("Could not uniquely locate ReadSaveRAMData() for the simulator-only touch override.")
    text = text.replace(old, new, 1)
    path.write_text(text)
    print("Added opt-in simulator mobile-control test override.")
else:
    print("Simulator mobile-control test override is already present.")
PY

echo "Adding iOS stage-load diagnostics."
python3 - "$ENGINE/RSDKv4/Scene.cpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
old = "            LoadStageFiles();"
new = """            LoadStageFiles();
#if RETRO_PLATFORM == RETRO_iOS
            {
                const char *iosStageFolder = stageList[activeStageList][stageListPosition].folder;
                if (Engine.gameMode == ENGINE_SCRIPTERROR) {
                    PrintLog("[iOS runtime] SCRIPT_ERROR list=%d scene=%d folder=%s",
                             activeStageList, stageListPosition, iosStageFolder);
                }
                else {
                    PrintLog("[iOS runtime] STAGE_READY list=%d scene=%d folder=%s",
                             activeStageList, stageListPosition, iosStageFolder);
                }
            }
#endif"""
if new not in text:
    if text.count(old) != 1:
        raise SystemExit("Could not uniquely locate ProcessStage() LoadStageFiles() call.")
    text = text.replace(old, new, 1)
    path.write_text(text)
    print("Added iOS per-stage ready/error diagnostics.")
else:
    print("iOS stage diagnostics are already present.")
PY

echo "Adding a deterministic simulator selector for the first regular stage."
python3 - "$ENGINE/RSDKv4/RetroEngine.cpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
old = """    if (LoadGameConfig("Data/Game/GameConfig.bin")) {
        PrintLog("iOS startup: GameConfig loaded");
        PrintLog("iOS startup: initializing render device");
        if (InitRenderDevice()) {"""
new = """    if (LoadGameConfig("Data/Game/GameConfig.bin")) {
        PrintLog("iOS startup: GameConfig loaded");
#if RETRO_PLATFORM == RETRO_iOS
        // UI tests select a real stage from GameConfig instead of guessing a
        // folder name such as Zone01, which is not guaranteed to exist.
        if (SDL_getenv("SONIC2_IOS_TEST_FIRST_REGULAR_STAGE")) {
            startList_Game = STAGELIST_REGULAR;
            startStage_Game = 0;
            startPlayer = 0;
            PrintLog("[iOS test] selecting first regular stage from GameConfig.");
        }
#endif
        if (InitRenderDevice()) {"""
if new not in text:
    if old not in text:
        raise SystemExit("Could not locate LoadGameConfig() startup block for simulator stage selection.")
    text = text.replace(old, new, 1)
    path.write_text(text)
    print("Added deterministic first-regular-stage selection for iOS simulator tests.")
else:
    print("Deterministic iOS simulator stage selection is already present.")
PY

echo "Building libogg for arm64 iOS."
rm -rf "$DEPS/ogg" "$BUILD/ogg-build"
git clone --depth 1 --branch v1.3.5 https://github.com/xiph/ogg.git "$DEPS/ogg"
cmake -S "$DEPS/ogg" -B "$BUILD/ogg-build" -G Xcode \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$IOS_SDK" \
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
    export CFLAGS="-O2 -arch arm64 -isysroot $SDK $IOS_MIN_VERSION_FLAG"
    export LDFLAGS="-arch arm64 -isysroot $SDK $IOS_MIN_VERSION_FLAG -L$INSTALL/lib"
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
    -DCMAKE_OSX_SYSROOT="$IOS_SDK" \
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
    -sdk "$IOS_SDK" \
    -destination "generic/platform=$IOS_PLATFORM_DEST" \
    -derivedDataPath "$SDL_DERIVED" \
    CODE_SIGNING_ALLOWED=NO

SDL_FRAMEWORK="$(find "$SDL_DERIVED/Build/Products" -type d -name SDL2.framework -print -quit)"
[[ -n "$SDL_FRAMEWORK" ]] || fail "SDL2.framework was not produced by the Framework-iOS target."
ditto "$SDL_FRAMEWORK" "$BUILD/SDL2.framework"
require_file "$SDL_SOURCE/src/main/uikit/SDL_uikit_main.c"

echo "Adding the opening attribution screen."
echo "Using autoresizing launch-screen labels for portrait/landscape iPhone layouts."
LAUNCH_STORYBOARD="$ENGINE/dependencies/ios/Base.lproj/LaunchScreen.storyboard"
require_file "$LAUNCH_STORYBOARD"
python3 "$ROOT/scripts/add-ios-launch-credits.py" "$LAUNCH_STORYBOARD"

echo "Generating the iOS app icon."
ICON_OUTPUT="$ROOT/ios/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
mkdir -p "$(dirname "$ICON_OUTPUT")"
env -u SDKROOT swift "$ROOT/scripts/generate-ios-icon.swift" "$ICON_OUTPUT"
require_file "$ICON_OUTPUT"

# Optional private game payload. Keep these user-owned assets out of public source control.
# Expected input:
#   user-assets/Data.rsdk
#   user-assets/mods/modconfig.ini
#   user-assets/mods/Sonic 2 Absolute/mod.ini
# Alternatively, place the original ModOnly ZIP in user-assets/.
USER_ASSETS="$ROOT/user-assets"
GAME_DATA="$BUILD/GameData"
rm -rf "$GAME_DATA"
mkdir -p "$GAME_DATA"

if [[ -d "$USER_ASSETS" ]]; then
    require_file "$USER_ASSETS/Data.rsdk"
    RSDK_MAGIC="$(dd if="$USER_ASSETS/Data.rsdk" bs=1 count=6 2>/dev/null || true)"
    [[ "$RSDK_MAGIC" == "RSDKvB" ]] || fail "user-assets/Data.rsdk does not have the expected RSDKvB signature."

    # Accept only the two explicitly audited Sonic 2 mobile data packs:
    # the Team Forever reference pack and the Data.rsdk distributed in this
    # repository's V1 release. The latter was recorded during asset inspection.
    # Keep MD5 and CRC32 paired so a random RSDKvB file cannot pass validation.
    RSDK_MD5="$(python3 -c 'import hashlib,sys; print(hashlib.md5(open(sys.argv[1], "rb").read()).hexdigest())' "$USER_ASSETS/Data.rsdk")"
    RSDK_CRC32="$(python3 -c 'import zlib,sys; f=open(sys.argv[1], "rb"); print("%08x" % (zlib.crc32(f.read()) & 0xffffffff))' "$USER_ASSETS/Data.rsdk")"
    case "$RSDK_MD5:$RSDK_CRC32" in
        6f1244f8d6e3822778f69bce2d1e8558:ac8a2fc1)
            echo "Validated Team Forever reference Sonic 2 mobile data pack."
            ;;
        0ddb91fff9bcb7828e06b8b9924a4b42:4b801b09)
            echo "Validated the audited Data.rsdk supplied in Release V1."
            ;;
        *)
            fail "Unsupported Data.rsdk asset: MD5=$RSDK_MD5 CRC32=$RSDK_CRC32. Refusing to package an unverified game data file."
            ;;
    esac

    ditto "$USER_ASSETS/Data.rsdk" "$GAME_DATA/Data.rsdk"

    if [[ -d "$USER_ASSETS/mods" ]]; then
        ditto "$USER_ASSETS/mods" "$GAME_DATA/mods"
    else
        MOD_ZIP="$(find "$USER_ASSETS" -maxdepth 1 -type f -iname '*modonly*.zip' -print -quit)"
        [[ -n "$MOD_ZIP" ]] || fail "Provide user-assets/mods/ or a ModOnly ZIP in user-assets/."
        mkdir -p "$BUILD/modonly-extract"
        ditto "$MOD_ZIP" "$BUILD/ModOnly.zip"
        /usr/bin/ditto -x -k "$BUILD/ModOnly.zip" "$BUILD/modonly-extract"
        if [[ -d "$BUILD/modonly-extract/Mods" ]]; then
            ditto "$BUILD/modonly-extract/Mods" "$GAME_DATA/mods"
        else
            fail "The ModOnly ZIP does not contain the expected Mods/ directory."
        fi
    fi

    require_file "$GAME_DATA/mods/modconfig.ini"
    require_file "$GAME_DATA/mods/Sonic 2 Absolute/mod.ini"
    IOS_SCRIPT_DIR="$GAME_DATA/mods/Sonic 2 Absolute/Data/Scripts"
    require_dir "$IOS_SCRIPT_DIR"
    echo "Patching unsupported desktop/editor script APIs in the staged iOS game data."
    python3 "$ROOT/scripts/patch-ios-mod-scripts.py" "$IOS_SCRIPT_DIR" "$ENGINE/RSDKv4/Script.cpp"
    echo "Staged Data.rsdk and Sonic 2 Absolute assets for the Xcode resource bundle."
else
    echo "::warning::No user-assets directory found. This build contains the RSDK engine only and will not be playable until game files are imported into Documents."
fi


echo "Generating the iOS Xcode project."
command -v xcodegen >/dev/null 2>&1 || fail "XcodeGen is not installed."
xcodegen generate --spec "$ROOT/ios/project.yml" --project "$ROOT/ios"
xcodebuild -list -project "$ROOT/ios/Sonic2Absolute.xcodeproj"

echo "Compiling the unsigned iPhone application."
xcodebuild \
    -project "$ROOT/ios/Sonic2Absolute.xcodeproj" \
    -scheme Sonic2Absolute \
    -configuration Release \
    -sdk "$IOS_SDK" \
    -destination "generic/platform=$IOS_PLATFORM_DEST" \
    -derivedDataPath "$BUILD/derived" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO

APP="$BUILD/derived/Build/Products/Release-$IOS_SDK/Sonic2Absolute.app"
require_dir "$APP"
if [[ -f "$GAME_DATA/Data.rsdk" ]]; then
    require_file "$APP/GameData/Data.rsdk"
    require_file "$APP/GameData/mods/Sonic 2 Absolute/mod.ini"
fi

rm -rf "$BUILD/Payload"
mkdir -p "$BUILD/Payload" "$OUTPUT"
ditto "$APP" "$BUILD/Payload/Sonic2Absolute.app"
(
    cd "$BUILD"
    /usr/bin/zip -qry "$OUTPUT/Sonic2Absolute-unsigned.ipa" Payload
)
require_file "$OUTPUT/Sonic2Absolute-unsigned.ipa"

echo "Unsigned IPA created: $OUTPUT/Sonic2Absolute-unsigned.ipa"
