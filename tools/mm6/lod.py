"""LOD archive container (Might and Magic VI, version tag "MMVI" / "GameMMVI").

0x000  char[4]   "LOD\\0"
0x004  char[..]  version tag, description, uninitialised junk
0x100  root directory record: char[16] name, u32 start, u32 size, u32 ?, u32 count
start  count * 32-byte records: char[16] name, u32 offset (from start), u32 size, u32[2] zero
"""
import struct
import zlib
from dataclasses import dataclass


def cstr(b: bytes) -> str:
    return b.split(b"\0", 1)[0].decode("cp1252", "replace")


@dataclass
class Entry:
    name: str
    data: bytes


class Lod:
    def __init__(self, path):
        with open(path, "rb") as f:
            d = f.read()
        if d[:4] != b"LOD\0":
            raise ValueError(f"{path}: not a LOD archive")
        self.version = cstr(d[4:0x50])
        self.root = cstr(d[0x100:0x110])
        start, size, _, count = struct.unpack_from("<IIII", d, 0x110)
        if start + size != len(d):
            raise ValueError(f"{path}: directory size does not match file size")
        self.entries = []
        for i in range(count):
            rec = d[start + i * 32 : start + i * 32 + 32]
            off, sz = struct.unpack_from("<II", rec, 16)
            self.entries.append(Entry(cstr(rec[:16]), d[start + off : start + off + sz]))

    def __iter__(self):
        return iter(self.entries)

    def get(self, name):
        for e in self.entries:
            if e.name.lower() == name.lower():
                return e.data
        raise KeyError(name)


@dataclass
class Packed:
    """Payload of every icons.lod / BITMAPS.LOD entry: 48-byte header + data (+ palette)."""
    name: str
    image_size: int
    width: int
    height: int
    palette_id: int
    bits: int
    data: bytes
    tail: bytes  # 768-byte RGB palette for images, empty for files


def unpack(entry: bytes) -> Packed:
    (img, packed, w, h, _wl, _hl, _wm, _hm, pal, _x, raw, bits) = struct.unpack_from("<IIHHHHHHHHII", entry, 16)
    body = entry[48 : 48 + packed]
    if len(body) != packed:
        raise ValueError("truncated payload")
    if raw:
        body = zlib.decompress(body)
        if len(body) != raw:
            raise ValueError("unpacked size mismatch")
    return Packed(cstr(entry[:16]), img, w, h, pal, bits, body, entry[48 + packed :])


def unpack_map(entry: bytes) -> bytes:
    """Payload of Games.lod entries: u32 packed, u32 unpacked, zlib stream."""
    packed, raw = struct.unpack_from("<II", entry, 0)
    if 8 + packed != len(entry):
        raise ValueError("packed size mismatch")
    # CD3.blv and d08.blv were patched in place by the developers: zlib header, but a gzip
    # trailer (crc32, size) and then leftover bytes of the previous, longer stream.
    z = zlib.decompressobj(-15)
    out = z.decompress(entry[10:]) + z.flush()
    check = z.unused_data[:4]
    if len(out) != raw:
        raise ValueError("unpacked size mismatch")
    if check != struct.pack(">I", zlib.adler32(out)) and check != struct.pack("<I", zlib.crc32(out)):
        raise ValueError("checksum mismatch")
    return out
