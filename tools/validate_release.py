#!/usr/bin/env python3
"""Pre-release gate for OiYield.  Run by CI on every PR and before every release.

    uv run --with pyyaml python tools/validate_release.py

The Creation Kit's Papyrus compiler cannot run on a CI runner, so the compiled
`Scripts/*.pex` are committed to the repo.  That makes "source edited, build.bat
never re-run" the single most likely way to ship a broken release - the docs and
sources would say one thing and the shipped bytecode would do another.

The strongest check here closes exactly that hole: a .pex embeds a string table
holding every function, state, property and string literal the compiler saw, so
the source can be diffed against the binary without a compiler.

Also cross-checks the three files that have to agree about the quest FormID -
the ESP, the Acheron consequence YAML, and the shipped scripts - because a
mismatch there makes the mod silently do nothing in-game.

Exit code 0 = pass (warnings allowed), 1 = at least one error.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from skyrim_formats import (  # noqa: E402
    ESL_FORMID_MAX,
    ESL_FORMID_MIN,
    read_esp,
    read_pex,
    read_psc,
)

ROOT = Path(__file__).resolve().parent.parent

PLUGIN = "OStimDefeat.esp"
CONSEQUENCE_YAML = Path("SKSE/Acheron/Consequences/Hostile/OStimDefeat.yaml")
SCRIPT_NAMES = ["OStimDefeat_Main", "OStimDefeat_MCM"]

# Acheron 1.11.x consequence schema (see Acheron's own SKSE/Acheron/Consequences/Example.yml).
YAML_REQUIRED = ["Version", "Name", "Quest"]
YAML_KNOWN = {
    "Version", "Name", "Description", "Quest", "Priority", "Cooldown",
    "Teleport", "InCombat", "Hidden", "Requirements", "Conditions",
}
EXPECTED_SCHEMA_VERSION = 2

# SSE-compiled Papyrus.  gameID 1 = Skyrim; pex format 3.2 is what the SSE CK emits.
EXPECTED_PEX_VERSION = "3.2"
EXPECTED_GAME_ID = 1


class Report:
    def __init__(self, verbose: bool) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []
        self.verbose = verbose

    def ok(self, msg: str) -> None:
        if self.verbose:
            print(f"  \033[32mok\033[0m    {msg}")

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)
        print(f"  \033[33mwarn\033[0m  {msg}")

    def err(self, msg: str) -> None:
        self.errors.append(msg)
        print(f"  \033[31mFAIL\033[0m  {msg}")

    def section(self, title: str) -> None:
        print(f"\n\033[1m{title}\033[0m")


# --------------------------------------------------------------------------- checks


def check_shipped_files(r: Report) -> None:
    r.section("Shipped files")
    required = [Path(PLUGIN), CONSEQUENCE_YAML]
    required += [Path("Scripts") / f"{n}.pex" for n in SCRIPT_NAMES]
    required += [Path("Source/Scripts") / f"{n}.psc" for n in SCRIPT_NAMES]
    for rel in required:
        if (ROOT / rel).is_file():
            r.ok(f"{rel} present ({(ROOT / rel).stat().st_size} bytes)")
        else:
            r.err(f"{rel} is missing")

    # A .pex with no matching .psc means a script was deleted from source but its
    # stale binary is still being packaged and loaded by the game.
    for pex in sorted((ROOT / "Scripts").glob("*.pex")):
        if not (ROOT / "Source/Scripts" / f"{pex.stem}.psc").is_file():
            r.err(f"Scripts/{pex.name} has no matching Source/Scripts/{pex.stem}.psc")


def check_pex_freshness(r: Report) -> None:
    """The staleness gate: every symbol and literal in the .psc must be in the .pex."""
    r.section("Compiled scripts match their source")
    for name in SCRIPT_NAMES:
        pex_path = ROOT / "Scripts" / f"{name}.pex"
        psc_path = ROOT / "Source/Scripts" / f"{name}.psc"
        if not (pex_path.is_file() and psc_path.is_file()):
            continue

        print(f"  \033[1m{name}\033[0m")
        try:
            pex = read_pex(pex_path)
        except ValueError as exc:
            r.err(str(exc))
            continue
        psc = read_psc(psc_path)

        if pex.version != EXPECTED_PEX_VERSION:
            r.warn(f"{name}.pex is format {pex.version}, expected {EXPECTED_PEX_VERSION}")
        if pex.game_id != EXPECTED_GAME_ID:
            r.err(f"{name}.pex has gameID {pex.game_id}, expected {EXPECTED_GAME_ID} (Skyrim)")
        if pex.source_name.lower() != psc_path.name.lower():
            r.err(f"{name}.pex was compiled from '{pex.source_name}', expected '{psc_path.name}'")
        if psc.script_name and psc.script_name.lower() != name.lower():
            r.err(f"{psc_path.name} declares Scriptname '{psc.script_name}', expected '{name}'")

        table = pex.lowered
        missing_syms = [s for s in psc.symbols if s.lower() not in table]
        if missing_syms:
            r.err(
                f"{name}.pex is STALE - declared in source but absent from the compiled "
                f"string table: {', '.join(sorted(missing_syms))}.  Re-run build.bat and "
                f"commit Scripts/{name}.pex."
            )
        else:
            r.ok(f"all {len(psc.symbols)} declared symbols present in the .pex")

        exact = set(pex.strings)
        missing_lits = [s for s in psc.literals if s not in exact]
        if missing_lits:
            sample = "; ".join(repr(s) for s in sorted(missing_lits)[:4])
            r.err(
                f"{name}.pex is STALE - {len(missing_lits)} string literal(s) in the source "
                f"are absent from the compiled string table, e.g. {sample}.  "
                f"Re-run build.bat and commit Scripts/{name}.pex."
            )
        else:
            r.ok(f"all {len(psc.literals)} string literals present in the .pex")

        r.ok(f"compiled {pex.compiled:%Y-%m-%d %H:%M:%S} UTC")


def check_esp(r: Report):
    r.section("Plugin")
    esp_path = ROOT / PLUGIN
    if not esp_path.is_file():
        return None
    try:
        esp = read_esp(esp_path)
    except Exception as exc:  # noqa: BLE001 - surface any malformed-plugin failure
        r.err(f"{PLUGIN} could not be parsed: {exc}")
        return None

    r.ok(f"parsed: {len(esp.quests)} QUST record(s), {len(esp.masters)} master(s)")
    for q in esp.quests:
        r.ok(f"QUST 0x{q.local_id:06X} '{q.editor_id}' startGameEnabled={q.start_game_enabled}")

    # Every script attached in the CK must actually ship, or the quest runs with no logic.
    shipped = {n.lower() for n in SCRIPT_NAMES}
    for q in esp.quests:
        for scr in q.scripts:
            if scr.name.lower() in shipped:
                r.ok(f"QUST 0x{q.local_id:06X} -> {scr.name} (shipped)")
            else:
                r.err(f"QUST 0x{q.local_id:06X} attaches script '{scr.name}' but it is not shipped")

    # A None-valued object property is a CK property the author forgot to fill in.
    for q in esp.quests:
        for scr in q.scripts:
            for prop in scr.props:
                if prop.type_id == 1 and prop.form_id == 0:
                    r.err(f"{scr.name}.{prop.name} is an unfilled (None) property in the CK")

    if esp.is_light:
        bad = [q for q in esp.quests if not (ESL_FORMID_MIN <= q.local_id <= ESL_FORMID_MAX)]
        if bad:
            ids = ", ".join(f"0x{q.local_id:06X}" for q in bad)
            r.err(
                f"{PLUGIN} is ESL-flagged but has FormIDs outside 0x800-0xFFF: {ids}. "
                f"The game will not load these."
            )
        else:
            r.ok("ESL flag set and all FormIDs are inside the 0x800-0xFFF range")
    else:
        r.ok("not ESL-flagged (occupies a full load-order slot)")

    if esp.unused_masters:
        r.warn(
            f"{PLUGIN} declares master(s) no record references: "
            f"{', '.join(esp.unused_masters)}.  Remove them in xEdit "
            f"(right-click -> Clean Masters) to drop needless dependencies."
        )
    else:
        r.ok(f"all {len(esp.masters)} masters are referenced")

    return esp


def check_consequence_yaml(r: Report, esp) -> None:
    r.section("Acheron consequence")
    try:
        import yaml
    except ImportError:
        r.warn("pyyaml not installed - skipping YAML checks (run via `uv run --with pyyaml`)")
        return

    path = ROOT / CONSEQUENCE_YAML
    if not path.is_file():
        return
    try:
        doc = yaml.safe_load(path.read_text(encoding="utf-8"))
    except yaml.YAMLError as exc:
        r.err(f"{CONSEQUENCE_YAML} is not valid YAML: {exc}")
        return
    if not isinstance(doc, dict):
        r.err(f"{CONSEQUENCE_YAML} must be a YAML mapping")
        return

    for key in YAML_REQUIRED:
        if key in doc:
            r.ok(f"'{key}' present")
        else:
            r.err(f"{CONSEQUENCE_YAML} is missing required key '{key}'")

    for key in doc:
        if key not in YAML_KNOWN:
            r.warn(f"{CONSEQUENCE_YAML} has unrecognised key '{key}' - Acheron will ignore it")

    if doc.get("Version") != EXPECTED_SCHEMA_VERSION:
        r.warn(
            f"{CONSEQUENCE_YAML} declares schema Version {doc.get('Version')!r}, "
            f"this repo targets {EXPECTED_SCHEMA_VERSION}"
        )

    # The critical cross-check.  If Quest: and the ESP disagree, Acheron registers the
    # consequence, the player sets a weight for it, and nothing ever happens in-game.
    quest_ref = str(doc.get("Quest", ""))
    m = re.fullmatch(r"\s*0[xX]([0-9A-Fa-f]+)\s*\|\s*(.+?)\s*", quest_ref)
    if not m:
        r.err(f"Quest: '{quest_ref}' is not in the required '0xFORMID|Plugin.esp' form")
    else:
        form_id, plugin = int(m.group(1), 16), m.group(2)
        if plugin.lower() != PLUGIN.lower():
            r.err(f"Quest: points at plugin '{plugin}' but this repo ships '{PLUGIN}'")
        elif esp is not None:
            match = next((q for q in esp.quests if q.local_id == form_id), None)
            if match is None:
                known = ", ".join(f"0x{q.local_id:X}" for q in esp.quests)
                r.err(
                    f"Quest: 0x{form_id:X} does not exist in {PLUGIN} "
                    f"(it has {known}).  Acheron would never start the consequence."
                )
            else:
                r.ok(f"Quest: 0x{form_id:X} resolves to '{match.editor_id}' in {PLUGIN}")
                if match.start_game_enabled:
                    r.warn(
                        f"consequence quest '{match.editor_id}' is Start Game Enabled; "
                        f"Acheron expects to start it on demand"
                    )

    reqs = doc.get("Requirements") or []
    if isinstance(reqs, list):
        for req in reqs:
            if not str(req).lower().endswith((".esp", ".esm", ".esl")):
                r.err(f"Requirements entry '{req}' is not a plugin filename")
            else:
                r.ok(f"requires {req}")


# ----------------------------------------------------------------------------- main


def main() -> int:
    ap = argparse.ArgumentParser(description="Validate the OiYield release payload.")
    ap.add_argument("-q", "--quiet", action="store_true", help="only show warnings and errors")
    ap.add_argument(
        "--strict", action="store_true", help="treat warnings as errors (used for tagged releases)"
    )
    args = ap.parse_args()

    r = Report(verbose=not args.quiet)
    print(f"\033[1mValidating OiYield release payload\033[0m  ({ROOT})")

    check_shipped_files(r)
    check_pex_freshness(r)
    esp = check_esp(r)
    check_consequence_yaml(r, esp)

    print()
    if r.errors:
        print(f"\033[31m{len(r.errors)} error(s), {len(r.warnings)} warning(s) - NOT releasable\033[0m")
        return 1
    if r.warnings and args.strict:
        print(f"\033[31m{len(r.warnings)} warning(s) and --strict was given - failing\033[0m")
        return 1
    print(f"\033[32mPassed with {len(r.warnings)} warning(s)\033[0m")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
