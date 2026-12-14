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


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("scripts", type=Path, help="Path to Sonic 2 Absolute Data/Scripts")
    args = parser.parse_args()
    patch_tree(args.scripts)


if __name__ == "__main__":
    main()
