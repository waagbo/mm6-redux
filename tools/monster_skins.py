"""Tier skins for the 3D monster models.

MM6 draws each monster once and recolours it with a palette per tier (Goblin, Goblin Shaman, Goblin King).
A model in assets/models was generated from the tier A sprites, so its texture carries the tier A colours.
This reads how every sprite pixel changes colour between tier A and tiers B and C, and applies the same
change to the model's texture. UVs are untouched, so one skin fits the static and the rigged model alike,
unless the rigged model was generated separately: then it gets <name>_rigged_skin_*.jpg of its own.
A model whose colours drifted too far from the sprite's for that is dyed by material instead (MATERIALS).

    python tools/monster_skins.py                 # every monster in MONSTERS
    python tools/monster_skins.py goblin rat

Writes <name>_skin_a.jpg (the texture as embedded, brightened to the sprite's for a model in TONE, or dyed for one in
MATERIALS), _skin_b.jpg, _skin_c.jpg and monsters.json to assets/models.
A flyer's entry there also says how high it hovers ("hover"), once this has run for it since that was added: the
checks and tools/hand_rig find its ground by that.
"""
import argparse
import csv
import io
import json
import struct
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from fix_rig import Glb

# model file stem -> DMONLIST name without the tier letter
MONSTERS = {
    "archer": "Archer", "bat": "Bat", "bloodsucker": "Bloodsucker", "cobra": "Cobra",
    "goblin": "Goblin", "mage": "PeasantM2", "peasant_female": "PeasantF1", "peasant_male": "PeasantM1",
    "rat": "Rat", "spider": "Spider", "lizardman": "LizardArch", "hermit": "PeasantM3", "cutpurse": "PeasantF3",
    "druid": "Druidess", "dragon": "DragonCover", "drake": "DragonFly",
    "barbarian": "Barbarian", "skeleton": "Skeleton", "ogre": "Ogre", "titan": "Titan",
    "jackalman": "Jackalman", "werewolf": "Werewolf", "dwarf": "Dwarf", "demon": "Demon", "minotaur": "Minotaur",
    "fighter": "FighterChain", "thug": "FighterLeath", "death_knight": "KnightPlate",
    "guard": "Guard", "cannibal": "PeasantM4", "cannibal_female": "PeasantF4", "cleric": "Cleric",
    "thief": "Thief", "monk": "Monk", "lich": "Lich", "ooze": "Ooze", "ghost": "Ghost",
}
GRID = 52          # lookup table points per channel
SOFT = 6.0         # colour distance, in 8-bit units, over which neighbouring palette entries blend
# models whose generated texture came out much darker than the sprite (the druid's cloak: deep green where the
# sprite's is mid green, so tier B's rose became near black): their skins, tier A's too, first get the
# brightness of the sprite's tier A pixels, colour family by colour family
TONE = {"druid"}
# models where a grey that keeps its colour in every tier lies beside a grey that changes (the female Cannibal's
# feathers, a yellowish grey, beside her mauve hide): how many times more a colour's distance from grey counts
# than its brightness when the nearest palette colours are looked for. 1, as for the others, tints the feathers
CHROMA = {"cannibal_female": 24.0}
# models whose texture drifted so far from the sprite that the nearest palette colour belongs to another material (the
# Cleric: pale gold taken for skin, his skin for the cape; the Thief: a cloak near his hose; the Monk: hands in a pink
# that his sprite has not; the Lich: a cuirass as grey as the bracers, which change where it does not): every material's
# colour in the model's texture, its colour in the sprite's tiers A, B and C (the middle of its lit pixels in the stand
# frames), and where on the model it is found if a mix of two others looks like it: the least and the most x, y (from the
# feet) and z. All three skins are then made from this table and the palettes are not asked. A material that is right as it is
# (the Lich's bones) stands there with its own colour four times, so that no other one's takes hold of it. The Ooze is
# here for being darker than its sprite: half of that is shadow, which TONE would paint on it in black. The Ghost is
# here for his white cloth, which came out grey, and for the lining that mend.py painted
ANY = 9.0
MATERIALS = {"cleric": [
    ((126, 58, 28), (186, 94, 62), (182, 182, 182), (232, 22, 20), None),           # cape
    ((51, 82, 49), (92, 144, 92), (78, 106, 176), (214, 138, 100), None),           # tunic, piping
    ((132, 134, 74), (140, 160, 82), (50, 46, 96), (224, 186, 186), ((-ANY, ANY), (0, 0.95), (-ANY, ANY))),     # hose
    ((210, 178, 114), (190, 156, 52), (190, 156, 52), (190, 156, 52), None),        # gold
    ((190, 134, 104), (216, 145, 112), (216, 145, 112), (216, 145, 112), None),     # skin
    ((84, 56, 24), (124, 86, 32), (124, 86, 32), (124, 86, 32), ((-0.36, 0.1), (1.63, ANY), (-ANY, ANY))),      # hair
    ((82, 49, 28), (110, 66, 26), (124, 72, 16), (124, 72, 16), ((0.40, ANY), (0, ANY), (0.1, ANY))),           # staff's wood
    ((92, 50, 34), (130, 82, 28), (130, 82, 28), (130, 82, 28), ((-0.40, 0.10), (0.86, 1.13), (-0.03, ANY))),    # belt
], "thief": [
    ((42, 52, 35), (76, 88, 61), (80, 67, 94), (90, 56, 56), None),                 # cloak
    ((75, 108, 84), (111, 152, 116), (158, 119, 150), (158, 100, 100), None),       # shirt
    ((11, 12, 17), (32, 32, 38), (32, 32, 38), (32, 32, 38), None),                 # hose
    ((60, 45, 35), (102, 70, 62), (102, 70, 62), (102, 70, 62), None),              # jerkin
    ((83, 48, 36), (83, 48, 36), (83, 48, 36), (83, 48, 36), None),                 # boots, seams of the bracers
    ((68, 54, 24), (93, 65, 19), (93, 65, 19), (93, 65, 19), None),                 # belt
    ((115, 80, 68), (115, 80, 68), (115, 80, 68), (115, 80, 68), None),             # satchel
    ((195, 145, 135), (221, 166, 149), (221, 166, 149), (221, 166, 149), None),     # skin
    ((176, 172, 172), (176, 172, 172), (176, 172, 172), (176, 172, 172), None),     # steel
    ((24, 18, 16), (24, 18, 16), (24, 18, 16), (24, 18, 16), ((-0.09, 0.08), (1.62, 1.83), (0.02, ANY))),       # hair
], "monk": [
    ((77, 33, 17), (68, 28, 9), (29, 33, 68), (92, 18, 18), None),                  # wool
    ((109, 64, 43), (97, 44, 17), (46, 52, 97), (121, 29, 29), None),              # its lit threads
    ((216, 198, 172), (179, 153, 132), (176, 176, 179), (203, 155, 155), None),     # cord
    ((230, 166, 155), (161, 132, 106), (151, 151, 161), (185, 130, 130), None),     # hands
    ((14, 4, 4), (12, 3, 3), (6, 7, 12), (22, 6, 6), None),                         # the dark in the hood
], "lich": [
    ((91, 90, 94), (104, 104, 114), (92, 122, 48), (170, 30, 30), ((0.19, ANY), (0.88, 1.14), (-ANY, ANY))),  # bracers
    ((91, 90, 94), (104, 104, 114), (92, 122, 48), (170, 30, 30), ((-ANY, -0.19), (0.88, 1.14), (-ANY, ANY))),
    ((95, 91, 89), (104, 95, 86), (92, 102, 50), (140, 60, 48), ((-0.08, 0.08), (1.48, 1.56), (-ANY, ANY))),  # collar
    ((108, 103, 103), (108, 103, 103), (95, 112, 70), (150, 80, 76), ((-0.09, 0.09), (0.97, 1.15), (0.08, ANY))),    # buckle
    ((133, 129, 124), (133, 129, 124), (112, 136, 78), (172, 62, 60),               # studs on the boots
     ((-0.16, 0.16), (0.32, 0.38), (-0.01, ANY))),
    ((77, 108, 118), (77, 108, 118), (100, 135, 55), (190, 45, 45), None),          # stones on chest and crown
    ((107, 97, 97), (107, 97, 97), (107, 97, 97), (107, 97, 97), None),             # cuirass
    ((149, 85, 64), (175, 94, 68), (175, 94, 68), (175, 94, 68), ((-0.12, 0.12), (1.25, 1.50), (0.05, ANY))),  # its marks
    ((96, 50, 33), (130, 67, 45), (130, 67, 45), (130, 67, 45), ((-0.20, 0.20), (1.25, 1.56), (-ANY, -0.05))),
    ((17, 7, 5), (28, 19, 18), (28, 19, 18), (28, 19, 18), ((-ANY, ANY), (1.20, 1.60), (-ANY, ANY))),  # its shoulders
    ((10, 7, 5), (10, 7, 5), (10, 7, 5), (10, 7, 5), None),                         # belt
    ((203, 179, 145), (203, 179, 145), (203, 179, 145), (203, 179, 145), None),     # bones
    ((193, 172, 141), (58, 56, 62), (58, 56, 62), (58, 56, 62), ((-0.062, 0.062), (0.999, 1.014), (-0.092, 0.047))),  # belt's inside
    ((201, 81, 42), (226, 55, 38), (226, 55, 38), (226, 55, 38), ((-0.06, 0.06), (1.65, 1.71), (0.03, ANY))),  # eyes
    ((191, 159, 78), (191, 159, 78), (191, 159, 78), (191, 159, 78), None),         # crown
    ((131, 115, 113), (188, 160, 152), (188, 160, 152), (188, 160, 152),            # its prongs
     ((-ANY, ANY), (1.74, ANY), (-ANY, ANY))),
    ((142, 117, 77), (142, 117, 77), (142, 117, 77), (142, 117, 77), None),         # sleeves, loincloth
    ((52, 15, 5), (52, 15, 5), (52, 15, 5), (52, 15, 5), None),                     # boots
    ((104, 41, 16), (104, 41, 16), (104, 41, 16), (104, 41, 16), None),             # their tops
    ((219, 13, 6), (219, 13, 6), (219, 13, 6), (219, 13, 6), None),                 # red marks on both
], "ghost": [
    ((150, 152, 151), (194, 191, 193), (194, 191, 193), (194, 191, 193), None),     # shroud
    ((34, 34, 35), (50, 50, 51), (50, 50, 51), (50, 50, 51), None),                 # its lining: lighter than the
    # sprite's (40 to 48), for the viewer's light leaves it darker than the sprite has it
    ((34, 34, 35), (34, 34, 35), (34, 34, 35), (34, 34, 35), ((-0.25, 0.25), (1.52, ANY), (-ANY, ANY))),       # the hood's
    ((24, 18, 27), (50, 45, 60), (28, 35, 60), (60, 23, 23), None),                 # jerkin
    ((30, 28, 33), (54, 49, 64), (31, 38, 65), (65, 26, 26), ((-0.13, 0.13), (1.00, 1.38), (0.25, ANY))),      # its ribs
    ((110, 108, 112), (143, 138, 143), (143, 138, 143), (143, 138, 143),
     ((-0.20, 0.20), (0.95, 1.42), (0.15, ANY))),                                   # the shroud's edge beside those
    ((136, 126, 86), (152, 138, 104), (152, 138, 104), (152, 138, 104), None),      # bones
    ((157, 135, 103), (112, 86, 64), (112, 86, 64), (112, 86, 64), ((-0.085, 0.085), (1.62, 1.80), (0.18, ANY))),    # skull
    ((111, 167, 59), (150, 240, 90), (40, 84, 214), (240, 36, 22), ((-0.07, 0.06), (1.72, 1.78), (0.30, ANY))),      # eyes
], "ooze": [
    ((28, 101, 29), (47, 161, 44), (178, 37, 37), (167, 145, 72), None),            # slime, all of it
]}


def glb_texture(path):
    """The first image embedded in a .glb, as bytes."""
    data = path.read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + n])
    view = doc["bufferViews"][doc["images"][0]["bufferView"]]
    start = 20 + n + 8 + view.get("byteOffset", 0)
    return data[start:start + view["byteLength"]]


def tiers(extracted, base):
    """[(dmonlist name, display name, palette id, sprite scale, height, radius)] for tiers A, B, C."""
    tables = extracted / "tables"
    monlist = {m["name"].lower(): m for m in json.loads((tables / "dmonlist.json").read_text())}
    stand = {}
    for f in json.loads((tables / "dsft.json").read_text()):
        stand.setdefault(f["group"].lower(), f)
    shown = {}
    for r in csv.reader(open(tables / "monsters.csv", encoding="latin-1")):
        if r and r[0].isdigit():
            shown[r[1].lower()] = (int(r[0]), r[2])
    out = []
    for t in "ABC":
        m = monlist[(base + t).lower()]
        f = stand[m["actStand"].lower()]
        num, name = shown[(base + t).lower()]
        out.append(dict(tier=t, id=num, monster=base + t, name=name, palette=f["palette"], sprite=f["sprite"].lower(),
                        spriteScale=round(f["scale"], 3), height=m["height"], radius=m["radius"],
                        attackSeconds=stand[m["actAttack"].lower()]["totalTime"] / 16,    # a DSFT tick is 1/16 s
                        deathSeconds=stand[m["actDie"].lower()]["totalTime"] / 16,
                        flinchSeconds=stand[m["actStun"].lower()]["totalTime"] / 16,
                        fidgetSeconds=stand[m["actFidget"].lower()]["totalTime"] / 16))
    return out


def hover(extracted, tier):
    """How far under a flyer's feet its place is, where it comes to lie when it dies: the blank rows below its stand
    sprite, as a share of the figure's height. The viewer draws the model as high above its place. 0 for a creature
    that walks."""
    table = csv.reader(open(extracted / "tables" / "monsters.csv", encoding="latin-1"))
    if not any(r[0] == str(tier["id"]) and r[9].strip().upper() == "Y" for r in table if len(r) > 9):
        return 0
    names = (tier["sprite"] + "0", tier["sprite"])           # a sprite drawn from one side has no direction digit to add
    path = next(p for n in names if (p := extracted / "sprites" / f"{n}.png").exists())
    picture = Image.open(path).convert("RGBA")
    _, top, _, bottom = picture.getchannel("A").getbbox()
    return round((picture.height - bottom) / (bottom - top), 4)


def colour_pairs(sprites, index, pal_a, pal_b):
    """Sprite colour under palette A -> (colour under palette B, pixel count), over every frame drawn with both."""
    def frame(name, pal):
        p = sprites / f"{name}.png" if index[name]["palette"] == pal else sprites / "recolored" / f"{name}.p{pal:03d}.png"
        return np.asarray(Image.open(p).convert("RGBA")).reshape(-1, 4).astype(np.uint64)

    seen = Counter()
    for name, info in index.items():
        used = info.get("used_palettes", [])
        if pal_a not in used or pal_b not in used:
            continue
        a, b = frame(name, pal_a), frame(name, pal_b)
        keep = a[:, 3] > 0
        key = (a[keep, 0] << 40 | a[keep, 1] << 32 | a[keep, 2] << 24 | b[keep, 0] << 16 | b[keep, 1] << 8 | b[keep, 2])
        for k, c in zip(*np.unique(key, return_counts=True)):
            seen[int(k)] += int(c)
    best = {}
    for k, c in seen.items():                     # two palette slots can share a tier A colour: keep the commoner
        a = k >> 24
        if a not in best or c > best[a][1]:
            best[a] = (k & 0xFFFFFF, c)
    unpack = lambda v: [(v >> 16) & 255, (v >> 8) & 255, v & 255]
    src = np.array([unpack(a) for a in best], np.float32)
    dst = np.array([unpack(b) for b, _ in best.values()], np.float32)
    cnt = np.array([c for _, c in best.values()], np.float32)
    return src, dst, cnt


def recolour(tex, src, dst, cnt, chroma=1.0):
    """Shift every texel by the shift of the palette colours nearest to it, `chroma` as in CHROMA."""
    spread = lambda rgb: rgb + (chroma - 1) * (rgb - rgb.mean(-1, keepdims=True))
    axis = np.linspace(0, 255, GRID, dtype=np.float32)
    grid = np.stack(np.meshgrid(axis, axis, axis, indexing="ij"), -1).reshape(-1, 3)
    shift, near = np.empty_like(grid), spread(src)[None]
    for i in range(0, len(grid), 8192):
        d2 = ((spread(grid[i:i + 8192])[:, None, :] - near) ** 2).sum(-1)
        w = cnt[None] ** 0.25 / (d2 + SOFT ** 2) ** 2
        shift[i:i + 8192] = (w[..., None] * (dst - src)[None]).sum(1) / w.sum(1, keepdims=True)
    shift = shift.reshape(GRID, GRID, GRID, 3)

    px = np.asarray(tex, np.float32)
    f = px * ((GRID - 1) / 255.0)
    i0 = np.clip(np.floor(f).astype(np.int32), 0, GRID - 2)
    t = f - i0
    out = np.zeros_like(px)
    for dr in (0, 1):
        for dg in (0, 1):
            for db in (0, 1):
                w = (t[..., 0] if dr else 1 - t[..., 0]) * (t[..., 1] if dg else 1 - t[..., 1]) * (t[..., 2] if db else 1 - t[..., 2])
                out += w[..., None] * shift[i0[..., 0] + dr, i0[..., 1] + dg, i0[..., 2] + db]
    return Image.fromarray(np.clip(px + out, 0, 255).astype(np.uint8), "RGB")


def hsv(rgb):
    """Hue (0-1), saturation and value of 8-bit RGB colours."""
    rgb = rgb / 255.0
    mx, d = rgb.max(-1), rgb.max(-1) - rgb.min(-1)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    dd = np.maximum(d, 1e-6)
    h = np.where(mx == r, (g - b) / dd % 6, np.where(mx == g, (b - r) / dd + 2, (r - g) / dd + 4)) / 6
    return h, np.where(mx > 0, d / np.maximum(mx, 1e-6), 0), mx


def match_tone(tex, src, cnt, bins=12):
    """Give the texture's saturated colours, per hue bin, the brightness spread of the sprite's colours src
    (pixel counts cnt), by matching quantiles; greys and near-greys keep theirs."""
    px = np.asarray(tex, np.float32)
    h, s, v = hsv(px)
    hs, ss, vs = hsv(src)
    matched, q = v.copy(), np.linspace(0, 1, 21)
    for k in range(bins):
        in_tex = (h >= k / bins) & (h < (k + 1) / bins) & (s > 0.2)
        in_spr = (hs >= k / bins) & (hs < (k + 1) / bins) & (ss > 0.2)
        if in_tex.sum() < 2000 or cnt[in_spr].sum() < 2000:
            continue
        order = np.argsort(vs[in_spr])
        w = np.cumsum(cnt[in_spr][order])
        matched[in_tex] = np.interp(v[in_tex], np.quantile(v[in_tex], q), np.interp(q, w / w[-1], vs[in_spr][order]))
    v2 = v + (matched - v) * np.clip((s - 0.15) / 0.2, 0, 1)
    scale = np.where(v > 1e-3, v2 / np.maximum(v, 1e-3), 1)[..., None]
    return Image.fromarray(np.clip(px * scale, 0, 255).astype(np.uint8), "RGB")


def triangles(glb, size):
    """(The corners of the model's triangles, which of them each texel of its texture lies on: its number from 1 on, 0
    where none uses it.)"""
    uv = glb.attr("TEXCOORD_0") * size
    corners = glb.get(glb.prim["indices"]).reshape(-1, 3).astype(int)
    drawn = Image.new("I", (size, size), 0)
    pen = ImageDraw.Draw(drawn)
    for k, own in enumerate(uv[corners].reshape(-1, 6).tolist()):
        pen.polygon(own, fill=k + 1, outline=k + 1)
    return corners, np.asarray(drawn)


def places(path, size):
    """Where on the model each texel of its texture lies (x, y from the feet, z), NaN where no triangle uses it."""
    glb = Glb(path)
    at = glb.attr("POSITION")
    corners, drawn = triangles(glb, size)
    middle = np.concatenate([[[np.nan] * 3], at[corners].mean(1) - [0, at[:, 1].min(), 0]])
    return middle[drawn]


def shade(rgb):
    """A colour as a place where two shades of one material lie close: mostly its hue, a little its brightness."""
    total = np.maximum(rgb.sum(-1, keepdims=True), 1)
    return np.concatenate([rgb / total * 400, total / 12], -1)


def dye(tex, at, table, tier):
    """Give each material of MATERIALS its colour in a tier; `at` is places(). A texel moves by what its material moves,
    more where it is brighter than the material and less in its shadows, so folds, weave and a face's features stay."""
    px = np.asarray(tex, np.float32)
    own = np.array([row[0] for row in table], np.float32)
    shift = np.array([row[1 + tier] for row in table], np.float32) - own
    light = px.sum(-1, keepdims=True)
    w = 1 / (((shade(px)[:, :, None] - shade(own)) ** 2).sum(-1) + 9) ** 3
    for k, row in enumerate(table):
        if row[4]:                                      # at home it wins from what it looks like, elsewhere it is not
            least, most = np.transpose(row[4])
            w[..., k] *= np.where(((at < least) | (at > most)).any(-1), 0, 30)
    w /= w.sum(-1, keepdims=True)
    out = px + ((light / own.sum(-1)) * w) @ shift
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*", default=list(MONSTERS))
    ap.add_argument("--extracted", type=Path, default=Path("extracted"))
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    sprites = a.extracted / "sprites"
    index = json.loads((sprites / "index.json").read_text())
    manifest_path = a.models / "monsters.json"
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    for name in a.names:
        info = tiers(a.extracted, MONSTERS[name])
        # a model that had to be regenerated in a T-pose for rigging has its own texture, so its own skins
        sources = {"skin": a.models / f"{name}.glb"}
        rigged = a.models / f"{name}_rigged.glb"
        if rigged.exists() and glb_texture(rigged) != glb_texture(sources["skin"]):
            sources["riggedSkin"] = rigged
        for key, source in sources.items():
            stem = name + ("_rigged" if key == "riggedSkin" else "") + "_skin_"
            raw = glb_texture(source)
            tex = Image.open(io.BytesIO(raw)).convert("RGB")
            if name in MATERIALS:
                at = places(source, tex.width)
                for k, t in enumerate(info):
                    dye(tex, at, MATERIALS[name], k).save(a.models / f"{stem}{t['tier'].lower()}.jpg", quality=93, subsampling=0)
                    print(f"{source.name} {t['tier']} {t['name']}: {len(MATERIALS[name])} materials dyed")
            else:
                if name in TONE:
                    src, _, cnt = colour_pairs(sprites, index, info[0]["palette"], info[0]["palette"])
                    tex = match_tone(tex, src, cnt)
                    tex.save(a.models / f"{stem}a.jpg", quality=93, subsampling=0)
                else:
                    (a.models / f"{stem}a.jpg").write_bytes(raw)
                for t in info[1:]:
                    src, dst, cnt = colour_pairs(sprites, index, info[0]["palette"], t["palette"])
                    recolour(tex, src, dst, cnt, CHROMA.get(name, 1.0)).save(a.models / f"{stem}{t['tier'].lower()}.jpg", quality=93, subsampling=0)
                    print(f"{source.name} {t['tier']} {t['name']}: {len(src)} palette colours")
            for t in info:
                t[key] = f"{stem}{t['tier'].lower()}.jpg"
        files = {k: f"{name}_{k}.glb" for k in ("rigged", "walking", "running", "attack", "flinch", "fidget", "death") if (a.models / f"{name}_{k}.glb").exists()}
        above = hover(a.extracted, info[0])
        manifest[name] = dict(model=f"{name}.glb", **files, **({"hover": above} if above else {}), tiers=info)
    manifest_path.write_text(json.dumps(manifest, indent=1) + "\n")


if __name__ == "__main__":
    main()
