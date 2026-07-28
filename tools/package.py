#!/usr/bin/env python3
"""Build the MO2 / Vortex installable archive.

    uv run python tools/package.py 1.2.0          -> dist/OiYield-1.2.0.zip

The archive root IS the game's `Data` folder, which is what mod managers expect:
a zip laid out this way installs with no "set data directory" prompt in MO2 and
no manual fiddling in Vortex.

Written in Python rather than shell so it behaves identically on the maintainer's
Windows machine (Git for Windows ships no `zip`) and on the Linux CI runner.
Output is deterministic - fixed entry timestamps and sorted paths - so rebuilding
the same commit produces a byte-identical archive.
"""

from __future__ import annotations

import argparse
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"

# Everything here lands at the archive root, i.e. directly inside Data/.
#   Source/Scripts/*.psc is shipped on purpose: Data/Source/Scripts is the stock
#   location for Papyrus sources, and the README points addon authors at them.
SHIP_FILES = ["OStimDefeat.esp", "README.md"]
SHIP_GLOBS = [
    ("Scripts", "*.pex"),
    ("Source/Scripts", "*.psc"),
    ("SKSE/Acheron/Consequences/Hostile", "*.yaml"),
]

# Fixed DOS timestamp (1980-01-01) keeps the zip reproducible across builds.
FIXED_DATE = (1980, 1, 1, 0, 0, 0)


def collect() -> list[tuple[Path, str]]:
    """Return (absolute source path, archive-relative path) pairs, sorted."""
    out: list[tuple[Path, str]] = []
    missing: list[str] = []

    for rel in SHIP_FILES:
        p = ROOT / rel
        if p.is_file():
            out.append((p, rel))
        else:
            missing.append(rel)

    for subdir, pattern in SHIP_GLOBS:
        found = sorted((ROOT / subdir).glob(pattern))
        if not found:
            missing.append(f"{subdir}/{pattern}")
        out += [(p, f"{subdir}/{p.name}") for p in found]

    if missing:
        print(f"error: nothing to package for: {', '.join(missing)}", file=sys.stderr)
        raise SystemExit(1)

    return sorted(out, key=lambda pair: pair[1])


def build(version: str) -> Path:
    entries = collect()
    DIST.mkdir(parents=True, exist_ok=True)
    out = DIST / f"OiYield-{version}.zip"
    if out.exists():
        out.unlink()

    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for src, arcname in entries:
            info = zipfile.ZipInfo(arcname, date_time=FIXED_DATE)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            zf.writestr(info, src.read_bytes())

    print(f"Built {out.relative_to(ROOT)}  ({out.stat().st_size:,} bytes)")
    print("\nArchive contents (root = Skyrim's Data folder):")
    for _src, arcname in entries:
        print(f"  {arcname}")
    return out


def main() -> int:
    ap = argparse.ArgumentParser(description="Build the OiYield mod archive.")
    ap.add_argument("version", help="version string for the filename, e.g. 1.2.0")
    args = ap.parse_args()
    build(args.version.lstrip("v"))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
