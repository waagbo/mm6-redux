"""What the game's tables say about a monster's sprite animations. Shared by the scripts beside it."""
import csv
import json
from pathlib import Path

from PIL import Image

TICK = 1 / 16                      # DSFT times are in sixteenths of a second
ACTS = (("stand", "actStand"), ("walk", "actWalk"), ("attack", "actAttack"), ("shoot", "actShoot"),
        ("flinch", "actStun"), ("die", "actDie"), ("dead", "actDead"), ("fidget", "actFidget"))


class Tables:
    def __init__(self, extracted=Path("extracted")):
        self.dir = Path(extracted)
        tables = self.dir / "tables"
        self.dsft = json.loads((tables / "dsft.json").read_text())
        self.monsters = {m["name"].lower(): m for m in json.loads((tables / "dmonlist.json").read_text())}
        self.start = {}
        for i, f in enumerate(self.dsft):
            if f["group"]:
                self.start.setdefault(f["group"].lower(), i)
        self.index = {k.lower(): v for k, v in json.loads((self.dir / "sprites" / "index.json").read_text()).items()}
        self.shown, self.missile = {}, {}
        for r in csv.reader(open(tables / "monsters.csv", encoding="latin-1")):
            if r and r[0].isdigit():
                name = r[1].lower().replace(" ", "")        # "DragonCave A" is DMONLIST's DragonCaveA
                self.shown[name] = r[2]
                self.missile[name] = r[19].strip() if len(r) > 19 else ""

    def group(self, name):
        """The frames of a DSFT group, in order. A frame's flag bit 0 says another follows."""
        key = name.lower()
        i = self.start.get(key, self.start.get(key.rstrip("0123456789")))
        frames = []
        while i is not None and i < len(self.dsft):
            frames.append(self.dsft[i])
            if not self.dsft[i]["flags"] & 1:
                break
            i += 1
        return frames

    def base(self, name):
        """A DMONLIST name without its tier letter, whether it was given with one or not."""
        low = name.lower()
        if low + "a" in self.monsters:
            return name
        if low in self.monsters and low[-1] in "abc":
            return name[:-1]
        raise SystemExit(f"no monster called {name} in dmonlist.json; try sprite_poses.py --find")

    def tiers(self, monster):
        """The keys in `monsters` of a creature's kind: its tiers A, B and C, or the one of a body without tiers."""
        low = monster.lower()
        three = [low[:-1] + t for t in "abc"]
        return three if low in three and all(n in self.monsters for n in three) else [low]

    def monster(self, name, tier="a"):
        """The DMONLIST entry of one tier (a, b or c)."""
        return self.monsters[(self.base(name) + tier).lower()]

    def shoots_arrows(self, name):
        return any(self.missile.get((self.base(name) + t).lower(), "").lower() == "arrow" for t in "abc")

    def acts(self, name, tier="a"):
        """{act: [frames]} for the acts in ACTS that have frames. Each frame carries its tier's palette."""
        m = self.monster(name, tier)
        return {act: fr for act, key in ACTS if m.get(key) and (fr := self.group(m[key]))}

    def file(self, sprite, view=0, palette=None):
        """The picture of a frame seen from a direction (0 front, 1 front 3/4, 2 side, 3 back 3/4, 4 back).
        A frame drawn from one side only has a single picture, whatever view is asked for.

        The game stores each picture once, in whichever tier's colours it was drawn, and recolours it for
        the others; the extraction keeps those as recolored/<name>.pNNN.png. Give the frame's palette to
        get the colours of its tier: the plain file is tier B's for some monsters (the Lizard Man)."""
        s = sprite.lower()
        for cand in (f"{s}{view}", s, f"{s}0"):
            p = self.dir / "sprites" / f"{cand}.png"
            if p.exists():
                own = self.index.get(cand, {}).get("palette")
                tinted = self.dir / "sprites" / "recolored" / f"{cand}.p{palette:03d}.png" if palette else None
                return tinted if tinted and own != palette and tinted.exists() else p
        return None

    def palette(self, sprite):
        """The palette of the first DSFT frame that uses this picture: tier A's, as the tables are ordered."""
        low = sprite.lower()
        return next((f["palette"] for f in self.dsft if f["sprite"].lower() == low), None)

    def views(self, sprite):
        return sum((self.dir / "sprites" / f"{sprite.lower()}{v}.png").exists() for v in range(5)) or 1

    def picture(self, sprite, view=0, palette=None):
        p = self.file(sprite, view, palette)
        return Image.open(p).convert("RGBA") if p else None


def seconds(frames):
    return sum(f["time"] for f in frames) * TICK
