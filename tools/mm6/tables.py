"""Record tables stored as *.BIN in icons.lod. All start with a u32 record count."""
import struct

from .lod import cstr

# name -> (struct format, field names). 'Ns' fields become strings.
SCHEMAS = {
    "DDECLIST": ("<32s32shhhhhHh2x", "name gameName type height radius lightRadius sft flags sound"),
    "DCHEST": ("<32sBBh", "name gridWidth gridHeight texture"),
    "DIFT": ("<12s12shhhh", "group icon time totalTime flags index"),
    "DMONLIST": ("<HHHH4H32s10s10s10s10s10s10s10s10s10s10s",
                 "height radius velocity toHitRadius soundAttack soundDie soundGetHit soundFidget name "
                 "actStand actWalk actAttack actShoot actStun actDie actDead actFidget act8 act9"),
    "DOBJLIST": ("<32shhhHhhHHBBBB", "name id radius height flags sft lifetime trail speed r g b pad"),
    "DOVERLAY": ("<HHhH", "id type sft pad"),
    "DPFT": ("<HHhhH", "portrait index time totalTime flags"),
    "DSOUNDS": ("<32sIII17i", "name id type flags " + " ".join(f"x{i}" for i in range(17))),
    "DTFT": ("<12shhhH", "name index time totalTime flags"),
    "DTILE": ("<16shhhhH", "name id bitmap tileset section flags"),
}


def parse(name: str, data: bytes):
    stem = name.rsplit(".", 1)[0].upper()
    if stem == "DSFT":
        return parse_dsft(data)
    fmt, fields = SCHEMAS[stem]
    fields = fields.split()
    size = struct.calcsize(fmt)
    (count,) = struct.unpack_from("<I", data)
    if 4 + count * size != len(data):
        raise ValueError(f"{name}: {count} records of {size} bytes != {len(data)} bytes")
    rows = []
    for i in range(count):
        vals = struct.unpack_from(fmt, data, 4 + i * size)
        rows.append({k: cstr(v) if isinstance(v, bytes) else v for k, v in zip(fields, vals)})
    return rows


def parse_dsft(data: bytes):
    """Sprite frame table: frames (56 bytes) then a u16 index of each group's first frame."""
    frames, groups = struct.unpack_from("<II", data)
    if 8 + frames * 56 + groups * 2 != len(data):
        raise ValueError("DSFT size mismatch")
    rows = []
    for i in range(frames):
        g, s, *rest = struct.unpack_from("<12s12s8hiHhhhhh", data, 8 + i * 56)
        rows.append(dict(index=i, group=cstr(g), sprite=cstr(s), scale=rest[8] / 65536, flags=rest[9],
                         light=rest[10], palette=rest[11], paletteIndex=rest[12], time=rest[13], totalTime=rest[14]))
    starts = struct.unpack_from(f"<{groups}H", data, 8 + frames * 56)
    for n, s in enumerate(starts):
        if s < frames:
            rows[s].setdefault("groupId", n)
    return rows
