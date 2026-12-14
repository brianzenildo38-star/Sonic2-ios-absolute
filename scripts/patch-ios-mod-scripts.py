#!/usr/bin/env python3
"""Make Absolute's optional desktop/editor APIs safe in the iOS game package.

The bundled Team Forever RSDKv4 engine does not register every newer Absolute
script extension. The script compiler resolves every statement even when its
runtime branch is not taken, so these calls can stop title/level script loading.
Only the private staged copy inside the IPA is changed; user-assets/ stays intact.
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

# iOS has no Discord Rich Presence integration. IntToStr in this mod is used
# only to assemble those presence strings. The remaining APIs are editor,
# controller-light, or debug-overlay features that are not used by the game loop.
# SetSfxPitch is implemented natively by the iOS mixer and is deliberately kept.
NOOP_FUNCTIONS = {
    "AddEditorVariable",
    "AddEnumVariable",
    "AssignInputSlotToDevice",
    "ClearPresenceType",
    "DrawArrow",
    "DrawLine",
    "DrawRectWorld",
    "IntToStr",
    "SetActiveVariable",
    "SetControllerLEDColour",
    "SetPresenceDetails",
    "SetPresenceLargeImage",
    "SetPresenceSmallImage",
    "SetPresenceSmallText",
    "SetPresenceState",
    "SetVariableAlias",
    "UpdatePresence",
}

# DrawClassicFadeOut and ClassicTint share the same eight-argument fade API.
REMAP_FUNCTIONS = {"DrawClassicFadeOut": "ClassicTint"}
CALL_RE = re.compile(r"^(?P<indent>\s*)(?P<name>[A-Za-z_][A-Za-z0-9_]*)\s*\(")


def split_inline_comment(line: str) -> tuple[str, str]:
    """Split // comments without mistaking text inside a quoted string."""
    in_string = False
    escaped = False
    for i in range(len(line) - 1):
        ch = line[i]
        if in_string:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_string = False
        else:
            if ch == '"':
                in_string = True
            elif ch == "/" and line[i + 1] == "/":
                return line[:i], line[i:]
    return line, ""


def patch_tree(script_root: Path) -> dict[str, int]:
    if not script_root.is_dir():
        raise SystemExit(f"Script directory not found: {script_root}")

    counts = {name: 0 for name in NOOP_FUNCTIONS | set(REMAP_FUNCTIONS)}
    touched_files = 0

    for path in sorted(script_root.rglob("*.txt")):
        original = path.read_text(encoding="utf-8", errors="strict")
        lines = original.splitlines(keepends=True)
        updated: list[str] = []
        file_changed = False

        for line_number, line in enumerate(lines, 1):
            body, comment = split_inline_comment(line.rstrip("\r\n"))
            match = CALL_RE.match(body)
            if not match:
                updated.append(line)
                continue

            name = match.group("name")
            newline = "\r\n" if line.endswith("\r\n") else "\n" if line.endswith("\n") else ""
            if name in NOOP_FUNCTIONS:
                # Each unsupported call must occupy a standalone source line.
                call_text = body[match.end() - 1:].strip()
                if not call_text.endswith(")"):
                    raise SystemExit(
                        f"Unsupported multiline/compound call {name} at {path}:{line_number}"
                    )
                updated.append(
                    f'{match.group("indent")}// iOS compatibility: omitted unsupported {name} call.'
                    f'{(" " + comment) if comment else ""}{newline}'
                )
                counts[name] += 1
                file_changed = True
            elif name in REMAP_FUNCTIONS:
                replacement = REMAP_FUNCTIONS[name]
                updated.append(
                    body[:match.start("name")] + replacement + body[match.end("name"):]
                    + comment + newline
                )
                counts[name] += 1
                file_changed = True
            else:
                updated.append(line)

        if file_changed:
            path.write_text("".join(updated), encoding="utf-8", newline="")
            touched_files += 1

    # Ensure none of the unsupported calls remain executable.
    remaining: list[str] = []
    for path in script_root.rglob("*.txt"):
        for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            body, _ = split_inline_comment(line)
            match = CALL_RE.match(body)
            if match and match.group("name") in NOOP_FUNCTIONS | set(REMAP_FUNCTIONS):
                remaining.append(f"{path}:{line_number}: {match.group('name')}")
    if remaining:
        raise SystemExit("Unsupported iOS calls remain:\n" + "\n".join(remaining[:30]))

    if counts["SetPresenceDetails"] < 1 or counts["DrawClassicFadeOut"] < 1:
        raise SystemExit("Expected title/presence and classic-fade compatibility calls were not found.")

    print(f"Patched {touched_files} script files under {script_root}")
    for name, count in sorted(counts.items()):
        if count:
            print(f"  {name}: {count}")
    return counts





VALUE_RE = re.compile(r"\bobject\.value(\d+)\b", re.IGNORECASE)
MAX_OBJECT_VALUES = 512


def extend_object_values(script_root: Path, engine_script_cpp: Path) -> int:
    """Grow the engine's per-object value slots to what the scripts use.

    Team Forever's Vita snapshot only knows Object.Value0..Value47, while
    Sonic 2 Absolute's player script uses higher slots (Value48 and up). Any
    unknown operand stops script parsing, so title and stages never load.
    """
    engine_dir = engine_script_cpp.parent
    object_hpp = engine_dir / "Object.hpp"
    if not object_hpp.is_file():
        raise SystemExit(f"Engine Object.hpp not found: {object_hpp}")

    highest = -1
    for path in script_root.rglob("*.txt"):
        text = path.read_text(encoding="utf-8", errors="strict")
        for found in VALUE_RE.finditer(text):
            highest = max(highest, int(found.group(1)))

    needed = highest + 1
    if needed <= 48:
        print("Scripts use only Object.Value0-47; no engine extension needed.")
        return 48
    total = ((needed + 7) // 8) * 8
    if total > MAX_OBJECT_VALUES:
        raise SystemExit(f"Scripts use Object.Value{highest}; refusing more than {MAX_OBJECT_VALUES} slots.")

    header = object_hpp.read_text(encoding="utf-8")
    header, count = re.subn(r"int values\[\d+\];", f"int values[{total}];", header, count=1)
    if count != 1:
        raise SystemExit("Could not find 'int values[N];' in Object.hpp.")
    object_hpp.write_text(header, encoding="utf-8")

    text = engine_script_cpp.read_text(encoding="utf-8")
    if '"object.value48"' in text:
        raise SystemExit("Script.cpp already has Object.Value48; refusing an uncertain second patch.")
    extra = range(48, total)

    def insert_after(pattern: str, addition: str, label: str) -> None:
        nonlocal text
        text, n = re.subn(pattern, lambda m: m.group(0) + addition, text, count=1)
        if n != 1:
            raise SystemExit(f"Could not locate {label} in Script.cpp.")

    insert_after(r'[ \t]*"object\.value47",[ \t]*\r?\n',
                 "".join(f'    "object.value{i}",\n' for i in extra), "variable names")
    insert_after(r'[ \t]*VAR_OBJECTVALUE47,[ \t]*\r?\n',
                 "".join(f"    VAR_OBJECTVALUE{i},\n" for i in extra), "variable enum")
    insert_after(r"case VAR_OBJECTVALUE47: \{\s*scriptEng\.operands\[i\] = objectEntityList\[arrayVal\]\.values\[47\];\s*break;\s*\}[ \t]*\r?\n",
                 "".join(
                     f"                    case VAR_OBJECTVALUE{i}: {{\n"
                     f"                        scriptEng.operands[i] = objectEntityList[arrayVal].values[{i}];\n"
                     f"                        break;\n"
                     f"                    }}\n" for i in extra), "value read cases")
    insert_after(r"case VAR_OBJECTVALUE47: \{\s*objectEntityList\[arrayVal\]\.values\[47\] = scriptEng\.operands\[i\];\s*break;\s*\}[ \t]*\r?\n",
                 "".join(
                     f"                    case VAR_OBJECTVALUE{i}: {{\n"
                     f"                        objectEntityList[arrayVal].values[{i}] = scriptEng.operands[i];\n"
                     f"                        break;\n"
                     f"                    }}\n" for i in extra), "value write cases")
    text, n = re.subn(r"scriptEng\.operands\[1\] < 48\b", f"scriptEng.operands[1] < {total}", text)
    if n != 2:
        raise SystemExit(f"Expected two Get/SetObjectValue bounds checks, found {n}.")
    engine_script_cpp.write_text(text, encoding="utf-8")
    print(f"Extended Object.Value slots from 48 to {total} (scripts use up to Value{highest}).")
    return total

def validate_native_calls(script_root: Path, engine_script_cpp: Path) -> int:
    """Fail the iOS package if an executable script calls a missing opcode."""
    if not engine_script_cpp.is_file():
        raise SystemExit(f"Engine script function table not found: {engine_script_cpp}")

    engine_text = engine_script_cpp.read_text(encoding="utf-8", errors="strict")
    registered = {
        name.lower()
        for name in re.findall(r'FunctionInfo\("([^"]+)"\s*,', engine_text)
    }
    if not registered:
        raise SystemExit("Could not read native FunctionInfo names from Script.cpp.")

    # 'foreach' is parsed as a language construct rather than an opcode.
    # SetClassicFadeOut is mapped to native SetClassicFade by build-ios.sh.
    compatibility_names = {"foreach", "setclassicfadeout"}
    compiled_events = {"objectmain", "objectdraw", "objectstartup"}
    call_names: set[str] = set()
    errors: list[str] = []

    for path in sorted(script_root.rglob("*.txt")):
        in_compiled_event = False
        in_function = False
        for line_number, line in enumerate(path.read_text(encoding="utf-8", errors="strict").splitlines(), 1):
            body, _ = split_inline_comment(line)
            statement = body.strip()
            if not statement:
                continue

            event_match = re.match(r"^event\s+([A-Za-z_][A-Za-z0-9_]*)\s*$", statement, re.I)
            if event_match:
                in_compiled_event = event_match.group(1).lower() in compiled_events
                in_function = False
                continue

            normalized = statement.lower().replace(" ", "")
            if normalized == "endevent":
                in_compiled_event = False
                in_function = False
                continue

            if not in_compiled_event:
                if re.match(r"^(?:(?:public|private)\s+)?function\s+[A-Za-z_][A-Za-z0-9_]*\s*$", statement, re.I):
                    in_function = True
                    continue
                if normalized == "endfunction":
                    in_function = False
                    continue

            if not (in_compiled_event or in_function):
                continue

            call = CALL_RE.match(body)
            if not call:
                continue
            name = call.group("name")
            normalized_name = name.lower()
            if normalized_name in compatibility_names:
                call_names.add(normalized_name)
                continue
            if normalized_name not in registered:
                errors.append(f"{path}:{line_number}: unregistered native call {name}")
            else:
                call_names.add(normalized_name)

    if errors:
        raise SystemExit(
            "Unknown native script calls would cause SCRIPT PARSING FAILED:\n"
            + "\n".join(errors[:50])
        )

    print(
        f"Validated {len(call_names)} native call names across compiled ObjectMain/ObjectDraw/"
        f"ObjectStartup events and script functions against {len(registered)} engine opcodes."
    )
    return len(call_names)

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("scripts", type=Path, help="Path to Sonic 2 Absolute Data/Scripts")
    parser.add_argument(
        "engine_script_cpp",
        type=Path,
        nargs="?",
        help="Optional pinned engine Script.cpp used to validate every executable script call",
    )
    args = parser.parse_args()
    patch_tree(args.scripts)
    if args.engine_script_cpp is not None:
        extend_object_values(args.scripts, args.engine_script_cpp)
        validate_native_calls(args.scripts, args.engine_script_cpp)


if __name__ == "__main__":
    main()
