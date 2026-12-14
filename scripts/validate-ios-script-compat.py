#!/usr/bin/env python3
"""Fail an iOS package build when a mod script calls an unknown engine opcode."""
from __future__ import annotations

import argparse
import re
import sys
from collections import Counter
from pathlib import Path

FUNCTION_INFO_RE = re.compile(r'FunctionInfo\s*\(\s*"([^"]+)"')
CALL_RE = re.compile(r"^\s*(?P<name>[A-Za-z_][A-Za-z0-9_]*)\s*\(")
ALIASES = {"setclassicfadeout": "setclassicfade"}
SCRIPT_KEYWORDS = {
    "foreach", "function", "publicalias", "privatealias", "publicvalue",
    "privatevalue", "publictable", "privatetable", "if", "while",
}


def strip_comment(line: str) -> str:
    """Remove // comments without treating quoted URL/text contents as comments."""
    in_string = False
    escaped = False
    for i in range(len(line) - 1):
        ch = line[i]
        if in_string:
            if escaped:
                escaped = False
            elif ch == "\\\\":
                escaped = True
            elif ch == '"':
                in_string = False
        elif ch == '"':
            in_string = True
        elif ch == "/" and line[i + 1] == "/":
            return line[:i]
    return line


def load_native_names(engine_script: Path) -> set[str]:
    source = engine_script.read_text(encoding="utf-8", errors="strict")
    names = {match.group(1).casefold() for match in FUNCTION_INFO_RE.finditer(source)}
    if not names:
        raise SystemExit(f"No FunctionInfo registrations found in {engine_script}")
    return names


def validate(script_root: Path, engine_script: Path) -> int:
    if not script_root.is_dir():
        raise SystemExit(f"Script directory not found: {script_root}")

    native_names = load_native_names(engine_script)
    unknown: list[str] = []
    call_counts: Counter[str] = Counter()
    file_count = 0

    for path in sorted(script_root.rglob("*.txt")):
        file_count += 1
        for line_number, raw_line in enumerate(
            path.read_text(encoding="utf-8", errors="strict").splitlines(), 1
        ):
            match = CALL_RE.match(strip_comment(raw_line))
            if not match:
                continue

            name = match.group("name")
            key = name.casefold()
            if key in SCRIPT_KEYWORDS:
                continue

            resolved_name = ALIASES.get(key, key)
            call_counts[key] += 1
            if resolved_name not in native_names:
                unknown.append(f"{path}:{line_number}: {name}")

    if unknown:
        print(
            f"ERROR: {len(unknown)} unresolved script opcode call(s) in {file_count} files:",
            file=sys.stderr,
        )
        for item in unknown[:80]:
            print(f"  {item}", file=sys.stderr)
        if len(unknown) > 80:
            print(f"  ... and {len(unknown) - 80} more", file=sys.stderr)
        return 1

    print(f"Validated {file_count} script files against {len(native_names)} engine opcodes.")
    print(f"Recognized {len(call_counts)} distinct top-level call names; no unresolved opcodes remain.")
    return 0


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("scripts", type=Path)
    parser.add_argument("engine_script", type=Path)
    args = parser.parse_args()
    raise SystemExit(validate(args.scripts, args.engine_script))


if __name__ == "__main__":
    main()
