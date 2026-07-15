import struct, sys

path = sys.argv[1] if len(sys.argv) > 1 else r"C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition\Data\OStimDefeat.esp"
data = open(path, "rb").read()
print(f"FILE: {path}  ({len(data)} bytes)\n")

def read_subrecords(blob):
    """Yield (type, payload) for subrecords in a record's data blob. Handles XXXX override."""
    i = 0
    override = None
    while i + 6 <= len(blob):
        stype = blob[i:i+4]
        size = struct.unpack_from("<H", blob, i+4)[0]
        i += 6
        if stype == b"XXXX":
            override = struct.unpack_from("<I", blob, i)[0]
            i += size
            continue
        if override is not None:
            size = override
            override = None
        yield stype, blob[i:i+size]
        i += size

def parse_records(blob, base_off=0, depth=0):
    i = 0
    out = []
    while i + 24 <= len(blob):
        rtype = blob[i:i+4]
        size = struct.unpack_from("<I", blob, i+4)[0]
        if rtype == b"GRUP":
            # GRUP: size includes the 24-byte header
            label = blob[i+8:i+12]
            gtype = struct.unpack_from("<I", blob, i+12)[0]
            inner = blob[i+24:i+size]
            out += parse_records(inner, base_off+i+24, depth+1)
            i += size
        else:
            flags = struct.unpack_from("<I", blob, i+8)[0]
            formid = struct.unpack_from("<I", blob, i+12)[0]
            recdata = blob[i+24:i+24+size]
            if flags & 0x00040000:  # compressed
                import zlib
                decomp_size = struct.unpack_from("<I", recdata, 0)[0]
                recdata = zlib.decompress(recdata[4:])
            out.append((rtype, formid, flags, recdata))
            i += 24 + size
    return out

# TES4 header is the first record
records = parse_records(data)

# Masters + header
for rtype, formid, flags, rd in records:
    if rtype == b"TES4":
        print("=== TES4 HEADER ===")
        print(f"  record flags: 0x{flags:08X}  (ESL/light flag 0x00000200 = {'SET' if flags & 0x200 else 'not set'})")
        masters = []
        for st, pl in read_subrecords(rd):
            if st == b"HEDR":
                ver, nrec, nextid = struct.unpack_from("<fII", pl, 0)
                print(f"  HEDR version={ver}  numRecords={nrec}  nextObjectID=0x{nextid:X}")
            elif st == b"CNAM":
                print(f"  author: {pl.rstrip(chr(0).encode()).decode(errors='replace')}")
            elif st == b"MAST":
                masters.append(pl.rstrip(b"\x00").decode(errors="replace"))
        print(f"  masters ({len(masters)}): {masters}")
        print()

def decode_vmad(blob):
    """Decode a VMAD script subrecord (quest fragment layout not needed—just scripts+props)."""
    off = 0
    version, objformat = struct.unpack_from("<hh", blob, off); off += 4
    script_count = struct.unpack_from("<H", blob, off)[0]; off += 2
    scripts = []
    def rdstr(o):
        ln = struct.unpack_from("<H", blob, o)[0]
        return blob[o+2:o+2+ln].decode(errors="replace"), o+2+ln
    for _ in range(script_count):
        name, off = rdstr(off)
        status = blob[off]; off += 1
        propcount = struct.unpack_from("<H", blob, off)[0]; off += 2
        props = []
        for _p in range(propcount):
            pname, off = rdstr(off)
            ptype = blob[off]; off += 1
            pstatus = blob[off]; off += 1
            val = None
            if ptype == 1:  # object union
                if objformat == 2:   # unused(2), aliasID(2), formID(4)
                    unused, alias, fid = struct.unpack_from("<HhI", blob, off)
                else:                # format 1: formID(4), aliasID(2), unused(2)
                    fid, alias, unused = struct.unpack_from("<IhH", blob, off)
                off += 8
                val = f"OBJECT formID=0x{fid:08X} (local 0x{fid & 0xFFFFFF:06X}) alias={alias}"
            elif ptype == 2:  # string
                s, off = rdstr(off); val = f'STRING "{s}"'
            elif ptype == 3:
                val = f"INT {struct.unpack_from('<i', blob, off)[0]}"; off += 4
            elif ptype == 4:
                val = f"FLOAT {struct.unpack_from('<f', blob, off)[0]}"; off += 4
            elif ptype == 5:
                val = f"BOOL {blob[off]}"; off += 1
            else:
                val = f"<type {ptype} unparsed>"; off = len(blob)
            props.append((pname, ptype, val))
        scripts.append((name, status, props))
    return version, objformat, scripts

print("=== QUST RECORDS ===")
for rtype, formid, flags, rd in records:
    if rtype == b"QUST":
        edid = ""; full = ""; vmad = None
        for st, pl in read_subrecords(rd):
            if st == b"EDID":
                edid = pl.rstrip(b"\x00").decode(errors="replace")
            elif st == b"FULL":
                full = pl.rstrip(b"\x00").decode(errors="replace")
            elif st == b"VMAD":
                vmad = pl
            elif st == b"DNAM":
                # quest flags: byte0 bit0 = Start Game Enabled
                qflags = struct.unpack_from("<H", pl, 0)[0] if len(pl)>=2 else 0
                sge = bool(qflags & 0x0001)
        qflags = 0; sge = None
        for st, pl in read_subrecords(rd):
            if st == b"DNAM" and len(pl) >= 2:
                qflags = struct.unpack_from("<H", pl, 0)[0]
                sge = bool(qflags & 0x0001)
        print(f"\nQUST  FormID=0x{formid:08X}  (local 0x{formid & 0xFFFFFF:06X})  EDID='{edid}'  FULL='{full}'")
        print(f"      DNAM flags=0x{qflags:04X}  StartGameEnabled={sge}")
        if vmad:
            try:
                v, of, scripts = decode_vmad(vmad)
                print(f"      VMAD v{v} objformat{of}  scripts={len(scripts)}")
                for name, status, props in scripts:
                    print(f"        SCRIPT: {name}  (props={len(props)})")
                    for pname, ptype, val in props:
                        print(f"           .{pname} = {val}")
            except Exception as e:
                print(f"      VMAD decode error: {e}")
        else:
            print("      (no VMAD / no scripts attached)")
