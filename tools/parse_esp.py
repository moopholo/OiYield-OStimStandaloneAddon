#!/usr/bin/env python3
"""Dump OStimDefeat.esp - masters, QUST records, attached scripts and CK properties.

    uv run python tools/parse_esp.py [path-to.esp]

Hand-debugging aid for "did the CK actually save what I think it saved?".  The
parsing lives in skyrim_formats.py, shared with the CI validator, so both agree
about what the plugin contains.
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from skyrim_formats import read_esp  # noqa: E402

DEFAULT = Path(__file__).resolve().parent.parent / "OStimDefeat.esp"

PROP_TYPES = {1: "OBJECT", 2: "STRING", 3: "INT", 4: "FLOAT", 5: "BOOL"}


def main() -> int:
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT
    if not path.is_file():
        print(f"error: {path} not found", file=sys.stderr)
        return 1

    esp = read_esp(path)
    print(f"FILE: {path}  ({path.stat().st_size} bytes)\n")

    print("=== TES4 HEADER ===")
    print(f"  record flags: 0x{esp.header_flags:08X}  (ESL/light flag 0x200 = "
          f"{'SET' if esp.is_light else 'not set'})")
    print(f"  HEDR version={esp.hedr_version}  numRecords={esp.num_records}  "
          f"nextObjectID=0x{esp.next_object_id:X}")
    print(f"  author: {esp.author}")
    print(f"  masters ({len(esp.masters)}):")
    for i, m in enumerate(esp.masters):
        used = "used" if i in esp.referenced_master_indices else "UNUSED"
        print(f"    [{i:02X}] {m:<20} {used}")

    print("\n=== QUST RECORDS ===")
    for q in esp.quests:
        print(f"\nQUST  FormID=0x{q.form_id:08X}  (local 0x{q.local_id:06X})  "
              f"EDID='{q.editor_id}'  FULL='{q.full_name}'")
        print(f"      DNAM flags=0x{q.flags:04X}  StartGameEnabled={q.start_game_enabled}")
        if not q.scripts:
            print("      (no VMAD / no scripts attached)")
            continue
        for scr in q.scripts:
            print(f"      SCRIPT: {scr.name}  (props={len(scr.props)})")
            for p in scr.props:
                kind = PROP_TYPES.get(p.type_id, f"type{p.type_id}")
                if p.form_id is not None:
                    print(f"         .{p.name} = {kind} formID=0x{p.form_id:08X} "
                          f"(local 0x{p.form_id & 0xFFFFFF:06X})")
                else:
                    print(f"         .{p.name} = {kind} {p.value!r}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
