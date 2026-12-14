#!/usr/bin/env python3
"""Extend RSDKv4 object script storage to 64 slots for Sonic 2 Absolute mods."""
from pathlib import Path
import sys

engine = Path(sys.argv[1])
script = engine / "RSDKv4/Script.cpp"
obj = engine / "RSDKv4/Object.hpp"

def replace_once(text, old, new, label):
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected exactly one insertion point, found {count}")
    return text.replace(old, new, 1)

s = script.read_text()
names = "".join(f'    "object.value{i}",\n' for i in range(48, 64))
s = replace_once(s, '    "object.value47",\n\n    // Stage Properties', '    "object.value47",\n' + names + '\n    // Stage Properties', "variable name table")
enum = "".join(f"    VAR_OBJECTVALUE{i},\n" for i in range(48, 64))
s = replace_once(s, "    VAR_OBJECTVALUE47,\n    VAR_STAGESTATE,", "    VAR_OBJECTVALUE47,\n" + enum + "    VAR_STAGESTATE,", "variable enum")

read_cases = "".join(
    f"                    case VAR_OBJECTVALUE{i}: {{\n"
    f"                        scriptEng.operands[i] = objectEntityList[arrayVal].values[{i}];\n"
    f"                        break;\n"
    f"                    }}\n" for i in range(48, 64)
)
s = replace_once(s,
    "                    case VAR_OBJECTVALUE47: {\n                        scriptEng.operands[i] = objectEntityList[arrayVal].values[47];\n                        break;\n                    }\n                    case VAR_STAGESTATE:",
    "                    case VAR_OBJECTVALUE47: {\n                        scriptEng.operands[i] = objectEntityList[arrayVal].values[47];\n                        break;\n                    }\n" + read_cases + "                    case VAR_STAGESTATE:",
    "variable read cases")

write_cases = "".join(
    f"                    case VAR_OBJECTVALUE{i}: {{\n"
    f"                        objectEntityList[arrayVal].values[{i}] = scriptEng.operands[i];\n"
    f"                        break;\n"
    f"                    }}\n" for i in range(48, 64)
)
s = replace_once(s,
    "                    case VAR_OBJECTVALUE47: {\n                        objectEntityList[arrayVal].values[47] = scriptEng.operands[i];\n                        break;\n                    }\n                    case VAR_STAGESTATE:",
    "                    case VAR_OBJECTVALUE47: {\n                        objectEntityList[arrayVal].values[47] = scriptEng.operands[i];\n                        break;\n                    }\n" + write_cases + "                    case VAR_STAGESTATE:",
    "variable write cases")

bound_old = "if (scriptEng.operands[1] < 48)"
bound_count = s.count(bound_old)
if bound_count != 2:
    raise SystemExit(f"Object value bounds: expected 2 occurrences (GetObjectValue and SetObjectValue), found {bound_count}")
s = s.replace(bound_old, "if (scriptEng.operands[1] < 64)")
script.write_text(s)

o = obj.read_text()
o = replace_once(o, "int values[48];", "int values[64];", "Entity storage")
obj.write_text(o)
print("Extended object.value storage and script aliases from 48 to 64 slots.")
