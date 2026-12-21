"""Which creatures of a region still need work? Reads an outdoor map and every dungeon entered from it.

    python coverage.py outd2                  # Bootleg Bay and its dungeons
    python coverage.py outd2 outd3            # two regions in one report

Run from the repository root with the project's Python (.venv/bin/python). It only reads.
"""
import argparse
import csv
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True          # keep the skill folder free of caches
sys.path.insert(0, str(Path(__file__).parent))
from sprites import Tables

FILES = ("rigged", "walking", "running", "attack", "flinch", "fidget", "death")
STATES = ("still a sprite", "old model", "HD model")


def number(cell):
    return int(cell) if cell.strip().isdigit() else 0


class Maps:
    """The game's maps: how one leads into another, and which creatures come to each."""

    def __init__(self, extracted):
        self.dir = extracted
        self.about = self.json("maps/index")
        self.stats = {r[2].strip().lower().split(".")[0]: r for r in self.rows("mapstats")}
        self.stem = {int(r[0]): stem for stem, r in self.stats.items()}
        self.houses = {int(r[0]): r for r in self.rows("2devents")}

    def json(self, name):
        return json.loads((self.dir / f"{name}.json").read_text())

    def rows(self, table):
        """The numbered rows of a table: the others are headings."""
        with open(self.dir / "tables" / f"{table}.csv", newline="", encoding="latin-1") as f:
            return [r for r in csv.reader(f) if r and r[0].strip().isdigit()]

    def script(self, stem):
        return self.json(f"scripts/{stem}")["records"]

    def dungeons(self, stem):
        """The indoor maps whose entrance is on this map: a script leads in, or a building's "Other Exits" does."""
        found = set()
        for r in self.script(stem):
            if r["op"] == "MoveToMap":
                found.add(str(r["map"]).lower().split(".")[0])       # "0" is a spot on the same map
            elif r["op"] == "EnterHouse" and r["house"] in self.houses:
                exits = self.houses[r["house"]][20:22]              # picture and map; a short row has none
                if len(exits) == 2 and number(exits[0]):
                    found.add(self.stem.get(number(exits[1])))
        return [s for s in self.stats if s in found and self.about[s]["kind"] == "indoor"]

    def monsters(self, stem, tables):
        """The DMONLIST names of the creatures of a map: placed ones, and those of the MapStats slots that a spawn
        point or a script brings in. A slot stands for its three tiers: tier A's name is given for it."""
        placed = self.json(f"maps/{stem}")
        names = list(tables.monsters)
        found = {names[a["monster"] - 1] for a in placed["actors"]}
        # an index is 1-3 for a group of that slot, and 4-12 for one creature: 4-6 tier A, 7-9 B, 10-12 C
        slots = {(s["index"] - 1) % 3 for s in placed["spawns"] if s["kind"] == "monster"}
        slots |= {r["mapMonster"] - 1 for r in self.script(stem) if r["op"] == "SummonMonsters"}
        return found | {self.stats[stem][13 + 4 * s].strip().lower() + "a" for s in slots}


def tiers(tables, monster):
    """The names a creature kind has in DMONLIST: its tiers A, B and C, or the one name of a body without tiers."""
    names = [monster[:-1] + t for t in "abc"]
    return names if monster in names and all(n in tables.monsters for n in names) else [monster]


class Models:
    """The 3D models made so far. A creature has the model that lists it by its DMONLIST name, as in the build:
    the names shown for it do not tell two kinds apart (there are two Cannibals)."""

    def __init__(self, models, sheets):
        self.dir, self.sheets = models, sheets
        self.listing = json.loads((models / "monsters.json").read_text())
        self.key = {t["monster"].lower(): key for key, entry in self.listing.items() for t in entry["tiers"]}

    def of(self, monster):
        """What a creature is shown as, its model's name, and which of FILES that model has."""
        key = self.key.get(monster)
        if not key:
            return STATES[0], "-", []
        entry = self.listing[key]
        return (STATES[2 if (self.sheets / f"{key}_sheet.png").exists() else 1], key,
                [f for f in FILES if f in entry and (self.dir / entry[f]).exists()])


def table(rows):
    """Print rows of cells in columns, at least two spaces apart."""
    wide = [max(map(len, column)) for column in zip(*rows)]
    for row in rows:
        print("  ".join(cell.ljust(w) for cell, w in zip(row, wide)).rstrip())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("maps", nargs="+")
    ap.add_argument("--extracted", type=Path, default=Path("extracted"))
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--sheets", type=Path, default=Path("assets/models_hd/refs"))
    a = ap.parse_args()
    maps = Maps(a.extracted)
    asked = [m.lower().split(".")[0] for m in a.maps]
    for m in asked:
        if m not in maps.stats:
            sys.exit(f"no map called {m}; the outdoor maps are " + ", ".join(
                f"{s} {about['title']}" for s, about in maps.about.items() if about["kind"] == "outdoor"))
    stems = list(dict.fromkeys(s for m in asked for s in (m, *maps.dungeons(m))))
    tables, models = Tables(a.extracted), Models(a.models, a.sheets)
    where = {}                                    # the kind's names -> the maps it is on
    for stem in stems:
        for names in {tuple(tiers(tables, m)) for m in maps.monsters(stem, tables)}:
            where.setdefault(names, []).append(stem)
    rows, count, done = [], dict.fromkeys(STATES, 0), 0
    for names, on in where.items():
        name = tables.monsters[names[0]]["name"]
        shown_as, key, files = models.of(names[0])
        count[shown_as] += 1
        done += shown_as == STATES[2] and len(files) == len(FILES)
        rows.append((name[:-1] if len(names) == 3 else name, " / ".join(tables.shown[n] for n in names), shown_as, key,
                     ", ".join(files) or "-", ", ".join(on)))
    rows.sort(key=lambda r: (STATES.index(r[2]), r[0]))
    print(f"{len(stems)} maps: " + ", ".join(f"{s} {maps.about[s]['title']}" for s in stems))
    print(f"{len(rows)} creature kinds: " + ", ".join(f"{n} {state}" for state, n in count.items()))
    print(f"{done} of {len(rows)} done (HD model, rigged, with all six clips)\n")
    table([("kind", "tiers", "shown as", "model", "rig and clips", "maps"), *rows])


if __name__ == "__main__":
    main()
