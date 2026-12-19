#!/usr/bin/env python3
"""Decode every Might and Magic VI asset into open formats.

usage: extract.py [--game game] [--out extracted] [--only images,sprites,tables,scripts,maps,sounds,videos] [--mp4]
"""
import argparse
import csv
import io
import json
import struct
import subprocess
import sys
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np  # noqa: E402

from mm6 import evt, gltf, images, maps, tables  # noqa: E402
from mm6.lod import Lod, cstr, unpack, unpack_map  # noqa: E402

STEPS = ["images", "sprites", "tables", "scripts", "maps", "sounds", "videos"]


class Ctx:
    def __init__(self, game, out):
        self.game, self.out = game, out
        self.icons = Lod(game / "data/icons.lod")
        self.bitmaps = Lod(game / "data/BITMAPS.LOD")
        self.bin = {e.name.split(".")[0].upper(): tables.parse(e.name, unpack(e.data).data)
                    for e in self.icons if e.name.lower().endswith(".bin")}

    def dir(self, *p):
        d = self.out.joinpath(*p)
        d.mkdir(parents=True, exist_ok=True)
        return d

    def text(self, name):
        return unpack(self.icons.get(name)).data.decode("cp1252")

    def rows(self, name):
        return list(csv.reader(io.StringIO(self.text(name), newline=""), delimiter="\t"))

    def column(self, name, col, alt=None):
        out = {}
        for r in self.rows(name):
            if r and r[0].strip().isdigit() and len(r) > col:
                v = r[col].strip() or (alt is not None and len(r) > alt and r[alt].strip()) or ""
                out.setdefault(int(r[0]), v)
        return out


def dump(path, obj):
    path.write_text(json.dumps(obj, indent=1, ensure_ascii=False, default=lambda o: o.item()), encoding="utf-8")


def do_images(x):
    meta, n = {}, 0
    for lod, sub in ((x.bitmaps, "bitmaps"), (x.icons, "icons")):
        d, pal = x.dir("images", sub), {}
        for e in lod:
            low = e.name.lower()
            if "." in e.name:
                body = unpack(e.data).data
                if low.endswith(".pcx"):
                    images.decode_pcx(body).save(x.dir("images", "screens") / (low[:-4] + ".png"))
                    n += 1
                elif low.endswith(".fnt"):
                    img, info = images.decode_font(body)
                    f = x.dir("fonts")
                    img.save(f / (low[:-4] + ".png"))
                    dump(f / (low[:-4] + ".json"), {k: v for k, v in info.items() if k[0] != "_"})
                    n += 1
                continue
            img, p = images.decode_bitmap(e.data)
            if img is None:
                pal[low] = images.palette(p.tail).tolist()
                continue
            img.save(d / (low + ".png"))
            n += 1
            meta[f"{sub}/{low}"] = dict(name=e.name, width=p.width, height=p.height, palette=p.palette_id, bits=p.bits)
        dump(x.dir("palettes") / f"{sub}.json", pal)
    dump(x.dir("images") / "index.json", meta)
    return f"{n} images and fonts"


def do_sprites(x):
    pals = images.load_palettes(x.bitmaps)
    lod = {e.name.lower(): e for e in Lod(x.game / "data/SPRITES.LOD")}
    want = {}
    for r in x.bin["DSFT"]:
        s = r["sprite"].lower()
        for k in [s] if s in lod else [s + c for c in "01234567"]:
            if k in lod and r["palette"] in pals:
                want.setdefault(k, set()).add(r["palette"])
    d, rd, meta, n, nr = x.dir("sprites"), x.dir("sprites", "recolored"), {}, 0, 0
    for k, e in lod.items():
        img, info = images.decode_sprite(e.data, pals)
        img.save(d / (k + ".png"))
        n += 1
        alt = sorted(want.get(k, set()) - {info["palette"]})
        for p in alt:
            images.decode_sprite(e.data, {**pals, info["palette"]: pals[p]})[0].save(rd / f"{k}.p{p:03d}.png")
            nr += 1
        meta[k] = dict(info, name=e.name, used_palettes=sorted(want.get(k, set())))
    dump(d / "index.json", meta)
    return f"{n} sprites, {nr} palette variants"


def do_tables(x):
    d = x.dir("tables")
    for k, rows in x.bin.items():
        dump(d / (k.lower() + ".json"), rows)
    n = 0
    for e in x.icons:
        if e.name.lower().endswith(".txt"):
            with open(d / (e.name.lower()[:-4] + ".csv"), "w", newline="", encoding="utf-8") as f:
                csv.writer(f).writerows(x.rows(e.name))
            n += 1
    return f"{len(x.bin)} binary tables, {n} text tables"


def do_scripts(x):
    d = x.dir("scripts")
    names = dict(item=x.column("ITEMS.TXT", 2), house=x.column("2DEvents.txt", 5), npc=x.column("NPCdata.txt", 1),
                 quest=x.column("Quests.txt", 1, 3), award=x.column("Awards.txt", 1),
                 autonote=x.column("Autonote.txt", 1))
    strs = {e.name.lower()[:-4]: dict(enumerate(evt.parse_str(unpack(e.data).data)))
            for e in x.icons if e.name.lower().endswith(".str")}
    n = total = 0
    old = []
    for e in x.icons:
        if not e.name.lower().endswith(".evt"):
            continue
        stem = e.name.lower()[:-4]
        recs, obsolete = evt.parse_evt(unpack(e.data).data)
        if obsolete:
            old.append(e.name)
        s = x.column("npctext.txt", 1) if stem == "global" else strs.get(stem, {})
        dump(d / (stem + ".json"), dict(obsolete=obsolete, strings=s, records=recs))
        (d / (stem + ".txt")).write_text(evt.render(recs, s, names), encoding="utf-8")
        n, total = n + 1, total + len(recs)
    return f"{n} scripts, {total} instructions (obsolete dev leftovers: {', '.join(old)})"


def do_maps(x):
    d = x.dir("maps")
    games = Lod(x.game / "data/Games.lod")
    tex = {}
    for e in x.bitmaps:
        img, p = images.decode_bitmap(e.data)
        if img:
            tex[e.name.lower()] = (p.width, p.height, img.getextrema()[3][0] < 255)
    titles = {r[2].strip().lower(): r[1].strip() for r in x.rows("MapStats.txt") if len(r) > 2 and r[0].strip().isdigit()}
    index, n = {}, 0
    for e in games:
        low = e.name.lower()
        stem, ext = low.rsplit(".", 1)
        if ext not in ("blv", "odm"):
            continue
        inside = ext == "blv"
        m = (maps.parse_blv if inside else maps.parse_odm)(unpack_map(e.data))
        dl = maps.parse_delta(unpack_map(games.get(stem + (".dlv" if inside else ".ddm"))), m)
        if m.left or dl.left:
            raise ValueError(f"{e.name}: unparsed bytes")
        title = titles.get(low, m.name or stem)
        gltf.export(m, dl, x.bin["DTILE"], tex, "../images/bitmaps", d / (stem + ".gltf"), title)
        j = dict(file=e.name, title=title, kind=m.kind, internalName=m.name,
                 decorations=[dict(name=o.name, id=o.id, flags=o.flags, pos=o.pos, yaw=o.yaw, extra=o.extra) for o in m.decorations],
                 spawns=[dict(kind={2: "item", 3: "monster"}.get(s.type, s.type), index=s.index, pos=s.pos,
                              radius=s.radius, flags=s.flags) for s in m.spawns],
                 actors=dl.actors, objects=dl.objects, chests=dl.chests)
        ev = lambda fs: [dict(face=i, event=f.event, cog=f.cog, texture=f.texture, attributes=f.attributes, bbox=f.bbox)
                         for i, f in enumerate(fs) if f.event or f.cog]
        if inside:
            j.update(lights=[dict(pos=l[:3], radius=l[3], attributes=l[4], brightness=l[5]) for l in m.lights],
                     doors=dl.doors, faceEvents=ev(m.faces),
                     sectors=[{k: v for k, v in s.__dict__.items()} for s in m.sectors])
        else:
            from PIL import Image
            Image.frombytes("L", (128, 128), m.height).save(d / (stem + ".height.png"))
            j.update(sky=m.sky, tilesets=m.tilesets, tiles=[maps.tile_id(m, t) for t in m.tiles],
                     tileAttributes=list(m.attrs),
                     models=[dict(name=b.name, faceEvents=ev(b.faces)) for b in m.models])
        dump(d / (stem + ".json"), j)
        index[stem] = dict(title=title, kind=m.kind)
        n += 1
    dump(d / "index.json", index)
    return f"{n} maps"


def do_sounds(x):
    b = (x.game / "Sounds/Audio.snd").read_bytes()
    d, (n,) = x.dir("sounds"), struct.unpack_from("<I", b)
    for i in range(n):
        r = b[4 + i * 52 : 56 + i * 52]
        off, size, raw = struct.unpack_from("<III", r, 40)
        s = b[off : off + size]
        if size != raw:
            s = zlib.decompress(s)
        if len(s) != raw or s[:4] != b"RIFF":
            raise ValueError("bad sound " + cstr(r[:40]))
        (d / (cstr(r[:40]).lower() + ".wav")).write_bytes(s)
    return f"{n} sounds"


def do_videos(x, mp4):
    d, n, bad = x.dir("videos"), 0, []
    for v in ("Anims1.vid", "Anims2.vid"):
        b = (x.game / "Anims" / v).read_bytes()
        (c,) = struct.unpack_from("<I", b)
        ents = [(cstr(b[4 + i * 44 : 44 + i * 44]).lower(), struct.unpack_from("<I", b, 44 + i * 44)[0]) for i in range(c)]
        ends = [o for _, o in ents[1:]] + [len(b)]
        for (name, off), end in zip(ents, ends):
            smk = d / (name if name.endswith(".smk") else name + ".smk")
            smk.write_bytes(b[off:end])
            n += 1
            if mp4:
                r = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(smk), "-vf",
                                    "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-c:v", "libx264", "-crf", "14", "-pix_fmt", "yuv420p",
                                    "-c:a", "aac", "-b:a", "160k", str(smk.with_suffix(".mp4"))], capture_output=True, text=True)
                if r.returncode or r.stderr.strip():
                    bad.append((smk.name, r.stderr.strip().splitlines()[-1:] or r.returncode))
    return f"{n} videos" + (f"; ffmpeg messages: {bad}" if bad else "")


def main():
    a = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    a.add_argument("--game", type=Path, default=Path("game"))
    a.add_argument("--out", type=Path, default=Path("extracted"))
    a.add_argument("--only", default=",".join(STEPS))
    a.add_argument("--mp4", action="store_true", help="also convert videos to H.264 (needs ffmpeg)")
    o = a.parse_args()
    x = Ctx(o.game, o.out)
    for s in o.only.split(","):
        fn = globals()["do_" + s]
        print(f"{s}: {fn(x, o.mp4) if s == 'videos' else fn(x)}", flush=True)


if __name__ == "__main__":
    main()
