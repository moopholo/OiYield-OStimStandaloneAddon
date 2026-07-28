"""Readers for the Skyrim SE file formats OiYield ships.

Pure standard library, no Creation Kit required, so this runs in CI on Linux.

  * PEX  - compiled Papyrus (`Scripts/*.pex`).  Big-endian on SSE.
  * PSC  - Papyrus source (`Source/Scripts/*.psc`).  Symbol/literal extraction.
  * ESP  - the plugin (`OStimDefeat.esp`).  Header, masters and QUST records.

Consumed by `validate_release.py` (the CI gate) and `parse_esp.py` (hand debugging).
"""

from __future__ import annotations

import re
import struct
import zlib
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path

# ---------------------------------------------------------------- PEX (compiled Papyrus)

PEX_MAGIC = 0xFA57C0DE


@dataclass
class Pex:
    """A parsed .pex header + string table.

    Only the header and string table are decoded.  That is deliberate: the string
    table already contains every identifier and string literal the compiler saw,
    which is all the staleness check needs, and it avoids decoding the bytecode.
    """

    path: Path
    major: int
    minor: int
    game_id: int
    compiled: datetime
    source_name: str
    user: str
    machine: str
    strings: list[str]

    @property
    def version(self) -> str:
        return f"{self.major}.{self.minor}"

    @property
    def lowered(self) -> set[str]:
        return {s.lower() for s in self.strings}


def read_pex(path: str | Path) -> Pex:
    """Parse a Skyrim SE .pex.  Raises ValueError if the magic or layout is wrong."""
    path = Path(path)
    blob = path.read_bytes()
    if len(blob) < 16:
        raise ValueError(f"{path.name}: too short to be a .pex ({len(blob)} bytes)")

    # SSE .pex is BIG-endian (Skyrim LE and Fallout 4 are little-endian).
    magic, major, minor, game_id, compiled = struct.unpack_from(">IBBHQ", blob, 0)
    if magic != PEX_MAGIC:
        raise ValueError(f"{path.name}: bad magic 0x{magic:08X}, expected 0x{PEX_MAGIC:08X}")

    off = 16

    def wstring() -> str:
        # Length-prefixed, NOT null-terminated - which is why `strings(1)` runs
        # adjacent entries together and cannot be used to inspect these files.
        nonlocal off
        (n,) = struct.unpack_from(">H", blob, off)
        off += 2
        s = blob[off : off + n].decode("utf-8", "replace")
        off += n
        return s

    source_name, user, machine = wstring(), wstring(), wstring()
    (count,) = struct.unpack_from(">H", blob, off)
    off += 2
    strings = [wstring() for _ in range(count)]

    return Pex(
        path=path,
        major=major,
        minor=minor,
        game_id=game_id,
        compiled=datetime.fromtimestamp(compiled, timezone.utc),
        source_name=source_name,
        user=user,
        machine=machine,
        strings=strings,
    )


# ------------------------------------------------------------------- PSC (Papyrus source)

_ESCAPES = {"n": "\n", "t": "\t", "\\": "\\", '"': '"'}


@dataclass
class Psc:
    path: Path
    script_name: str = ""
    functions: list[str] = field(default_factory=list)
    events: list[str] = field(default_factory=list)
    states: list[str] = field(default_factory=list)
    properties: list[str] = field(default_factory=list)
    literals: list[str] = field(default_factory=list)

    @property
    def symbols(self) -> list[str]:
        return self.functions + self.events + self.states + self.properties


def _strip_comments(text: str) -> str:
    """Remove `;` line comments, `;/ ... /;` blocks and `{ ... }` doc comments.

    Quote-aware, so a `;` or `{` inside a string literal survives.  Doc comments are
    stripped even though the compiler *does* store them in the string table - matching
    them exactly would mean reproducing the compiler's whitespace handling, and the
    identifiers and real literals are a strong enough staleness signal on their own.
    """
    out: list[str] = []
    i, n = 0, len(text)
    in_str = False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if text.startswith(";/", i):  # block comment
            end = text.find("/;", i + 2)
            i = n if end == -1 else end + 2
            continue
        if c == ";":  # line comment
            end = text.find("\n", i)
            i = n if end == -1 else end
            continue
        if c == "{":  # doc comment
            end = text.find("}", i)
            i = n if end == -1 else end + 1
            out.append(" ")
            continue
        out.append(c)
        i += 1
    return "".join(out)


def _unescape(raw: str) -> str:
    out: list[str] = []
    i, n = 0, len(raw)
    while i < n:
        if raw[i] == "\\" and i + 1 < n:
            out.append(_ESCAPES.get(raw[i + 1], raw[i + 1]))
            i += 2
        else:
            out.append(raw[i])
            i += 1
    return "".join(out)


# `Actor[] Function Foo(`, `int Function Bar(`, `Function Baz(`
_RE_FUNC = re.compile(
    r"^\s*(?:(?:[A-Za-z_]\w*(?:\[\])?)\s+)?Function\s+([A-Za-z_]\w*)\s*\(", re.I | re.M
)
_RE_EVENT = re.compile(r"^\s*Event\s+([A-Za-z_]\w*)\s*\(", re.I | re.M)
_RE_STATE = re.compile(r"^\s*(?:Auto\s+)?State\s+([A-Za-z_]\w*)", re.I | re.M)
_RE_PROP = re.compile(r"^\s*[A-Za-z_]\w*(?:\[\])?\s+Property\s+([A-Za-z_]\w*)", re.I | re.M)
_RE_NAME = re.compile(r"^\s*Scriptname\s+([A-Za-z_]\w*)", re.I | re.M)
_RE_STR = re.compile(r'"((?:[^"\\]|\\.)*)"')


def read_psc(path: str | Path) -> Psc:
    path = Path(path)
    src = _strip_comments(path.read_text(encoding="utf-8", errors="replace"))
    name = _RE_NAME.search(src)
    literals = {_unescape(m.group(1)) for m in _RE_STR.finditer(src)}
    return Psc(
        path=path,
        script_name=name.group(1) if name else "",
        functions=sorted({m.group(1) for m in _RE_FUNC.finditer(src)}),
        events=sorted({m.group(1) for m in _RE_EVENT.finditer(src)}),
        states=sorted({m.group(1) for m in _RE_STATE.finditer(src)}),
        properties=sorted({m.group(1) for m in _RE_PROP.finditer(src)}),
        literals=sorted(s for s in literals if s.strip()),
    )


# ------------------------------------------------------------------------- ESP (plugin)

FLAG_COMPRESSED = 0x00040000
FLAG_LIGHT = 0x00000200  # ESL / "light master"
ESL_FORMID_MIN, ESL_FORMID_MAX = 0x800, 0xFFF


@dataclass
class Record:
    type: bytes
    form_id: int
    flags: int
    data: bytes

    @property
    def local_id(self) -> int:
        return self.form_id & 0xFFFFFF

    @property
    def master_index(self) -> int:
        return self.form_id >> 24


@dataclass
class ScriptProp:
    name: str
    type_id: int
    value: object
    form_id: int | None = None


@dataclass
class AttachedScript:
    name: str
    props: list[ScriptProp] = field(default_factory=list)


@dataclass
class Quest:
    form_id: int
    editor_id: str = ""
    full_name: str = ""
    flags: int = 0
    scripts: list[AttachedScript] = field(default_factory=list)

    @property
    def local_id(self) -> int:
        return self.form_id & 0xFFFFFF

    @property
    def start_game_enabled(self) -> bool:
        return bool(self.flags & 0x0001)


@dataclass
class Esp:
    path: Path
    header_flags: int
    hedr_version: float
    num_records: int
    next_object_id: int
    author: str
    masters: list[str]
    quests: list[Quest]
    referenced_master_indices: set[int]

    @property
    def is_light(self) -> bool:
        return bool(self.header_flags & FLAG_LIGHT)

    @property
    def unused_masters(self) -> list[str]:
        return [m for i, m in enumerate(self.masters) if i not in self.referenced_master_indices]


def _subrecords(blob: bytes):
    """Yield (type, payload). Handles the XXXX large-size override."""
    i, override = 0, None
    while i + 6 <= len(blob):
        stype = blob[i : i + 4]
        (size,) = struct.unpack_from("<H", blob, i + 4)
        i += 6
        if stype == b"XXXX":
            (override,) = struct.unpack_from("<I", blob, i)
            i += size
            continue
        if override is not None:
            size, override = override, None
        yield stype, blob[i : i + size]
        i += size


def _records(blob: bytes) -> list[Record]:
    out: list[Record] = []
    i = 0
    while i + 24 <= len(blob):
        rtype = blob[i : i + 4]
        (size,) = struct.unpack_from("<I", blob, i + 4)
        if rtype == b"GRUP":
            out += _records(blob[i + 24 : i + size])  # GRUP size includes its header
            i += size
            continue
        flags, form_id = struct.unpack_from("<II", blob, i + 8)
        data = blob[i + 24 : i + 24 + size]
        if flags & FLAG_COMPRESSED:
            data = zlib.decompress(data[4:])
        out.append(Record(rtype, form_id, flags, data))
        i += 24 + size
    return out


def _decode_vmad(blob: bytes) -> list[AttachedScript]:
    off = 0
    _version, objformat = struct.unpack_from("<hh", blob, off)
    off += 4
    (script_count,) = struct.unpack_from("<H", blob, off)
    off += 2

    def rdstr() -> str:
        nonlocal off
        (n,) = struct.unpack_from("<H", blob, off)
        s = blob[off + 2 : off + 2 + n].decode("utf-8", "replace")
        off += 2 + n
        return s

    scripts: list[AttachedScript] = []
    for _ in range(script_count):
        name = rdstr()
        off += 1  # status
        (propcount,) = struct.unpack_from("<H", blob, off)
        off += 2
        props: list[ScriptProp] = []
        for _p in range(propcount):
            pname = rdstr()
            ptype = blob[off]
            off += 2  # type + status
            form_id = None
            if ptype == 1:  # object union
                if objformat == 2:
                    _unused, _alias, form_id = struct.unpack_from("<HhI", blob, off)
                else:
                    form_id, _alias, _unused = struct.unpack_from("<IhH", blob, off)
                off += 8
                value = f"0x{form_id:08X}"
            elif ptype == 2:
                value = rdstr()
            elif ptype == 3:
                (value,) = struct.unpack_from("<i", blob, off)
                off += 4
            elif ptype == 4:
                (value,) = struct.unpack_from("<f", blob, off)
                off += 4
            elif ptype == 5:
                value = bool(blob[off])
                off += 1
            else:
                raise ValueError(f"unhandled VMAD property type {ptype} on '{pname}'")
            props.append(ScriptProp(pname, ptype, value, form_id))
        scripts.append(AttachedScript(name, props))
    return scripts


def read_esp(path: str | Path) -> Esp:
    path = Path(path)
    records = _records(path.read_bytes())

    header_flags = 0
    hedr_version = 0.0
    num_records = next_object_id = 0
    author = ""
    masters: list[str] = []
    quests: list[Quest] = []
    referenced: set[int] = set()

    for rec in records:
        if rec.type == b"TES4":
            header_flags = rec.flags
            for st, pl in _subrecords(rec.data):
                if st == b"HEDR":
                    hedr_version, num_records, next_object_id = struct.unpack_from("<fII", pl, 0)
                elif st == b"CNAM":
                    author = pl.rstrip(b"\x00").decode("utf-8", "replace")
                elif st == b"MAST":
                    masters.append(pl.rstrip(b"\x00").decode("utf-8", "replace"))
            continue

        referenced.add(rec.master_index)
        if rec.type != b"QUST":
            continue

        q = Quest(form_id=rec.form_id)
        for st, pl in _subrecords(rec.data):
            if st == b"EDID":
                q.editor_id = pl.rstrip(b"\x00").decode("utf-8", "replace")
            elif st == b"FULL":
                q.full_name = pl.rstrip(b"\x00").decode("utf-8", "replace")
            elif st == b"DNAM" and len(pl) >= 2:
                (q.flags,) = struct.unpack_from("<H", pl, 0)
            elif st == b"VMAD":
                q.scripts = _decode_vmad(pl)
        for scr in q.scripts:
            for prop in scr.props:
                if prop.form_id is not None:
                    referenced.add(prop.form_id >> 24)
        quests.append(q)

    # The plugin's own records use master index == len(masters); that is not a master.
    referenced.discard(len(masters))

    return Esp(
        path=path,
        header_flags=header_flags,
        hedr_version=hedr_version,
        num_records=num_records,
        next_object_id=next_object_id,
        author=author,
        masters=masters,
        quests=quests,
        referenced_master_indices=referenced,
    )
