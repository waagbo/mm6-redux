"""Bitmaps, sprites, palettes, PCX and bitmap fonts."""
import io
import struct
import zlib

import numpy as np
from PIL import Image

from .lod import cstr, unpack


def palette(tail: bytes) -> np.ndarray:
    return np.frombuffer(tail[:768], np.uint8).reshape(256, 3)


KEYS = {(0, 252, 252), (252, 0, 252), (0, 255, 255), (255, 0, 255)}


def indexed_to_rgba(idx, pal, transparent0):
    rgba = np.full(idx.shape + (4,), 255, np.uint8)
    rgba[..., :3] = pal[idx]
    if transparent0:
        rgba[idx == 0] = 0
    return Image.fromarray(rgba, "RGBA")


def decode_bitmap(entry: bytes):
    """Return (Image, info). 8-bit indexed; mip levels (if any) follow the base image."""
    p = unpack(entry)
    if not p.width:  # palNNN
        return None, p
    idx = np.frombuffer(p.data[: p.width * p.height], np.uint8).reshape(p.height, p.width)
    pal = palette(p.tail)
    # icons flag colour-keying with bit 0x200; textures/icons without it key on a magic colour 0
    key = bool(p.bits & 0x200) or tuple(int(c) for c in pal[0]) in KEYS
    return indexed_to_rgba(idx, pal, key), p


def decode_sprite(entry: bytes, palettes):
    """Sprite: 32-byte header, per-scanline (i16 first, i16 last, u32 offset), zlib 8-bit runs."""
    packed, w, h, pal, _u, yskip, _rt, raw = struct.unpack_from("<IHHHHHHI", entry, 12 + 0)
    body_at = 32 + 8 * h
    body = entry[body_at : body_at + packed]
    if body_at + packed != len(entry):
        raise ValueError("sprite size mismatch")
    if raw:
        body = zlib.decompress(body)
        if len(body) != raw:
            raise ValueError("sprite unpacked size mismatch")
    idx = np.zeros((h, w), np.uint8)
    used = 0
    for y in range(h):
        a, b, off = struct.unpack_from("<hhI", entry, 32 + 8 * y)
        if a < 0:
            continue
        idx[y, a : b + 1] = np.frombuffer(body, np.uint8, b - a + 1, off)
        used += b - a + 1
    if used != len(body):
        raise ValueError(f"sprite runs cover {used} of {len(body)} bytes")
    return indexed_to_rgba(idx, palettes[pal], True), {"w": w, "h": h, "palette": pal, "yskip": yskip}


def decode_pcx(data: bytes) -> Image.Image:
    return Image.open(io.BytesIO(data)).convert("RGB")


def _glyph_table(data, first, last, height):
    """Two layouts exist. Normal: 256 * (i32 left, width, right), 256 * u32 offset.
    Old (calig.fnt only): 256 * u8 width, 256 * u32 offset, no side bearings."""
    for old in (False, True):
        glyphs = []
        for c in range(256):
            if old:
                a, w, r = 0, data[32 + c], 0
                off = struct.unpack_from("<I", data, 32 + 256 + c * 4)[0]
            else:
                a, w, r = struct.unpack_from("<iii", data, 32 + c * 12)
                off = struct.unpack_from("<I", data, 32 + 256 * 12 + c * 4)[0]
            glyphs.append((a, w, r, off))
        base = 32 + (256 * 5 if old else 256 * 16)
        if base + max(g[3] + g[1] * height for g in glyphs[first : last + 1]) == len(data):
            return glyphs, base
    raise ValueError("unknown font layout")


def decode_font(data: bytes):
    """Return (atlas Image, glyph list). Pixel 0 = empty, 1 = shadow, 255 = ink."""
    first, last, bpp = data[0], data[1], data[2]
    height = struct.unpack_from("<H", data, 5)[0]
    glyphs, base = _glyph_table(data, first, last, height)
    used = [g for i, g in enumerate(glyphs) if first <= i <= last and g[1] > 0]
    cw = max(g[1] for g in used)
    atlas = np.zeros((16 * (height + 1), 16 * (cw + 1), 4), np.uint8)
    meta = []
    for c in range(first, last + 1):
        a, w, cc, off = glyphs[c]
        if w <= 0:
            continue
        px = np.frombuffer(data, np.uint8, w * height, base + off).reshape(height, w)
        x, y = (c % 16) * (cw + 1), (c // 16) * (height + 1)
        cell = atlas[y : y + height, x : x + w]
        cell[px == 255] = (255, 255, 255, 255)
        cell[px == 1] = (0, 0, 0, 255)
        meta.append(dict(code=c, x=x, y=y, width=w, height=height, left=a, right=cc))
    end = max(g[3] + g[1] * height for g in used)
    return Image.fromarray(atlas, "RGBA"), dict(first=first, last=last, bpp=bpp, height=height, glyphs=meta,
                                                _consumed=base + end, _size=len(data))


def load_palettes(bitmaps_lod):
    pals = {}
    for e in bitmaps_lod:
        if e.name.lower().startswith("pal") and e.name[3:].isdigit():
            pals[int(e.name[3:])] = palette(unpack(e.data).tail)
    return pals
