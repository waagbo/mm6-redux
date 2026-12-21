"""Tests of coverage.py, run as the command it is, on a small invented game.

    .venv/bin/python .claude/skills/sprite-to-3d/scripts/test_coverage.py

The game's own tables may not be in the repository, so the maps, creatures and models here are made up, in the
shape tools/extract.py and tools/monster_skins.py write them.
"""
import csv
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent / "coverage.py"


class Game:
    """An extracted/ folder and an assets/ folder with only what the report reads."""

    def __init__(self, root):
        self.extracted, self.models, self.sheets = root / "extracted", root / "models", root / "refs"
        for d in ("tables", "maps", "scripts", "sprites"):
            (self.extracted / d).mkdir(parents=True)
        self.models.mkdir()
        self.sheets.mkdir()
        self.index, self.stats, self.houses, self.monsters, self.listing = {}, [], [], [], {}
        self.spelt = {}      # a monster's name -> how monsters.csv spells it, where that differs

    def map(self, stem, title, slots=(), actors=(), spawns=(), script=()):
        """`slots`: its MapStats creatures; `actors`: placed ones, by monster name; `spawns`: monster spawn indices."""
        inside = not stem.startswith("out")
        self.index[stem] = dict(title=title, kind="indoor" if inside else "outdoor")
        row = [str(len(self.stats) + 1), title, stem.capitalize() + (".Blv" if inside else ".Odm")] + ["0"] * 26
        for k, slot in enumerate(slots):
            row[13 + 4 * k] = slot
        self.stats.append(row)
        ids = [m[0].lower() for m in self.monsters]
        self.json(f"maps/{stem}.json", dict(actors=[dict(name="Someone", monster=ids.index(a.lower()) + 1) for a in actors],
                                            spawns=[dict(kind="monster", index=i) for i in spawns] + [dict(kind="item", index=2)]))
        self.json(f"scripts/{stem}.json", dict(records=list(script)))

    def creature(self, base, *names):
        """The three tiers of a creature kind, with the names the game shows for them."""
        self.monsters += [(base + t, name) for t, name in zip("ABC", names)]

    def creature_without_tiers(self, monster, name):
        """The Hive has such: one body, whose monster name ends in no tier letter."""
        self.monsters.append((monster, name))

    def house(self, number, *exits):
        """`exits`: the picture and the map number of its "Other Exits"; without them the row ends early, as the game's do."""
        self.houses.append([str(number)] + ["x"] * 9 + (["x"] * 10 + list(exits) if exits else []))

    def model(self, key, base, *files, sheet=False, lost=()):
        """A model in monsters.json for a creature kind. `files`: its rig and clips; `lost`: listed, but gone from disk."""
        self.listing[key] = dict(model=f"{key}.glb", **{f: f"{key}_{f}.glb" for f in (*files, *lost)},
                                 tiers=[dict(tier=t, monster=base + t) for t in "ABC"])
        for name in (f"{key}.glb", *(f"{key}_{f}.glb" for f in files)):
            (self.models / name).touch()
        if sheet:
            (self.sheets / f"{key}_sheet.png").touch()

    def json(self, name, data):
        (self.extracted / name).write_text(json.dumps(data))

    def table(self, name, rows):
        with open(self.extracted / "tables" / f"{name}.csv", "w", newline="", encoding="latin-1") as f:
            csv.writer(f).writerows([["#", "a heading"], *rows])

    def report(self, *maps):
        self.json("maps/index.json", self.index)
        self.json("tables/dmonlist.json", [dict(name=n) for n, _ in self.monsters])
        self.json("tables/dsft.json", [])
        self.json("sprites/index.json", {})
        (self.models / "monsters.json").write_text(json.dumps(self.listing))
        self.table("mapstats", self.stats)
        self.table("2devents", self.houses)
        self.table("monsters", [[str(i), self.spelt.get(n, n), shown] for i, (n, shown) in enumerate(self.monsters, 1)])
        return subprocess.run([sys.executable, SCRIPT, *maps, "--extracted", self.extracted, "--models", self.models,
                               "--sheets", self.sheets], capture_output=True, text=True)


class Coverage(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.game = Game(Path(folder.name))

    def report(self, *maps):
        run = self.game.report(*maps)
        self.assertEqual(run.returncode, 0, run.stderr)
        return run.stdout

    def kinds(self, *maps):
        """The report's table: {kind: {column: cell}}."""
        lines = self.report(*maps).splitlines()
        top = next(i for i, line in enumerate(lines) if line.startswith("kind "))
        cells = [re.split(r"  +", line) for line in lines[top:] if line]
        return {row[0]: dict(zip(cells[0], row)) for row in cells[1:]}

    def test_lists_the_map_and_every_dungeon_entered_from_it(self):
        g = self.game
        g.map("outx1", "Long Beach", script=[
            dict(event=90, op="MoveToMap", map="D91.Blv", house=0),
            dict(event=91, op="MoveToMap", map="0", house=0),               # another spot on the same map
            dict(event=92, op="MoveToMap", map="OutX2.Odm", house=0),       # the next region
            dict(event=93, op="EnterHouse", house=7),
            dict(event=94, op="EnterHouse", house=8)])
        g.map("outx2", "Far Hills", script=[dict(event=90, op="MoveToMap", map="D93.Blv", house=0)])
        g.map("d91", "Wet Cave")
        g.map("sewer", "Old Sewer")
        g.map("d93", "Dry Cave")
        g.house(7, "3", "4")                       # a building with a way on into map number 4
        g.house(8)
        self.assertIn("3 maps: outx1 Long Beach, d91 Wet Cave, sewer Old Sewer\n", self.report("outx1"))

    def test_finds_creatures_however_they_come_to_a_map(self):
        g = self.game
        for base in ("Crab", "Gull", "Wolf", "Imp", "Newt", "Yeti"):
            g.creature(base, base, f"Big {base}", f"King {base}")
        g.creature_without_tiers("zWarden", "The Warden")
        g.map("outx1", "Long Beach", slots=("Gull", "Wolf", "Yeti"), actors=("CrabA", "crabC"), spawns=(1, 8),
              script=[dict(event=90, op="MoveToMap", map="D91.Blv", house=0)])
        g.map("d91", "Wet Cave", slots=("Newt", "Imp"), actors=("CrabB", "zWarden"),
              script=[dict(event=5, op="SummonMonsters", mapMonster=2, tier=3, count=4)])
        kinds = self.kinds("outx1")
        self.assertEqual({k: row["maps"] for k, row in kinds.items()}, {
            "Crab": "outx1, d91",      # placed
            "Gull": "outx1",           # a random spawn point: a group of the map's first creature
            "Wolf": "outx1",           # a fixed one: 8 is the second creature's middle tier
            "Imp": "d91",              # called up by a script
            "zWarden": "d91"})         # Yeti and Newt are in the maps' lists, but nothing brings them in
        self.assertEqual(kinds["Crab"]["tiers"], "Crab / Big Crab / King Crab")
        self.assertEqual(kinds["zWarden"]["tiers"], "The Warden")

    def test_tells_a_sprite_an_old_model_and_an_HD_model_apart(self):
        g = self.game
        for base in ("Crab", "Gull", "Wolf", "WolfF"):
            g.creature(base, *(("Wolf", "Grey Wolf", "Old Wolf") if "Wolf" in base else (base,) * 3))
        g.map("outx1", "Long Beach", actors=("CrabA", "GullA", "WolfA", "wolffB"))
        clips = ("walking", "running", "attack", "flinch", "fidget", "death")
        g.model("beach_crab", "Crab", "rigged", *clips, sheet=True)
        g.model("bird", "Gull", "flinch", "fidget", lost=["death"])
        g.model("wolf", "wolf", "rigged", *clips)
        kinds = self.kinds("outx1")
        self.assertEqual({k: (row["shown as"], row["model"], row["rig and clips"]) for k, row in kinds.items()}, {
            "Crab": ("HD model", "beach_crab", "rigged, " + ", ".join(clips)),
            "Gull": ("old model", "bird", "flinch, fidget"),
            "Wolf": ("old model", "wolf", "rigged, " + ", ".join(clips)),
            "WolfF": ("still a sprite", "-", "-")})      # called a Wolf too, but the wolf's model is not hers

    def test_does_not_count_a_model_that_is_listed_but_gone(self):
        g = self.game
        g.creature("Crab", *("Crab",) * 3)
        g.map("outx1", "Long Beach", actors=("CrabA",))
        g.model("crab", "Crab", "rigged", sheet=True)
        (g.models / "crab.glb").unlink()
        self.assertEqual(self.kinds("outx1")["Crab"]["shown as"], "still a sprite")

    def test_finds_the_names_of_a_creature_the_monster_table_spells_with_a_space(self):
        g = self.game
        g.creature("Newt", "Newt", "Big Newt", "King Newt")
        g.spelt = {"NewtA": "Newt A", "NewtB": "Newt B", "NewtC": "Newt C"}      # the game does so for DragonCave
        g.map("outx1", "Long Beach", slots=("Newt",), spawns=(1,))
        self.assertEqual(self.kinds("outx1")["Newt"]["tiers"], "Newt / Big Newt / King Newt")

    def test_counts_what_is_left_and_puts_it_first(self):
        g = self.game
        for base in ("Ant", "Bee", "Crab", "Dodo"):
            g.creature(base, *(base,) * 3)
        g.map("outx1", "Long Beach", actors=("AntA", "BeeA", "CrabA", "DodoA"))
        g.model("ant", "Ant", "rigged", "walking", "running", "attack", "flinch", "fidget", "death", sheet=True)
        g.model("bee", "Bee", "flinch", "fidget", "death", sheet=True)
        g.model("crab", "Crab", "rigged", "walking", "running", "attack", "flinch", "fidget", "death")
        self.assertEqual(list(self.kinds("outx1")), ["Dodo", "Crab", "Ant", "Bee"])
        report = self.report("outx1")
        self.assertIn("4 creature kinds: 1 still a sprite, 1 old model, 2 HD model\n", report)
        self.assertIn("1 of 4 done (HD model, rigged, with all six clips)\n", report)

    def test_names_the_maps_there_are_when_asked_for_another(self):
        self.game.map("outx1", "Long Beach")
        run = self.game.report("outx9")
        self.assertEqual(run.returncode, 1)
        self.assertEqual(run.stderr, "no map called outx9; the outdoor maps are outx1 Long Beach\n")

    def test_takes_a_map_name_as_the_game_writes_it(self):
        self.game.map("outx1", "Long Beach")
        self.assertIn("1 maps: outx1 Long Beach\n", self.report("OutX1.Odm"))


if __name__ == "__main__":
    unittest.main()
