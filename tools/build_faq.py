#!/usr/bin/env python3
"""Build the data of the interactive FAQ in docs/faq: every map of the game with its
buildings, the people in them, and every scripted trigger, trap and secret, explained.

usage: build_faq.py [--game game] [--ex extracted] [--out docs/faq/data]

Reads the tables and scripts in extracted/ (make init) and the map files in the game's
Games.lod. What it writes is decoded from the game, so it stays local: docs/faq/data is
ignored by git, and the page in docs/faq only shows what is there.
"""
import argparse
import csv
import json
import re
import shutil
import sys
from datetime import date
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mm6 import evt, maps  # noqa: E402
from mm6.lod import Lod, unpack_map  # noqa: E402

# Character conditions, in the order of the game's Condition variables.
CONDITIONS = ["Cursed", "Weak", "Asleep", "Afraid", "Drunk", "Insane", "Poisoned (mild)", "Diseased (mild)",
              "Poisoned (medium)", "Diseased (medium)", "Poisoned (severe)", "Diseased (severe)", "Paralyzed",
              "Unconscious", "Dead", "Stoned", "Eradicated"]
MONTHS = "January February March April May June July August September October November December".split()
MASTERY = ["Normal", "Expert", "Master"]
WHO = {0: "the first character", 1: "the second character", 2: "the third character",
       3: "the fourth character", 4: "the active character", 5: "every character", 6: "a random character"}
# A Compare on these is "equals one of"; on QBit, Item and the like "has"; on the rest "at least".
EQUAL = {"DayOfYear", "DayOfWeek", "Month", "Class", "Sex", "MainCondition"}
HAS = {"QBit", "Item", "Award", "AutonoteBit", "PlayerBit", "NpcHired", "Flying", "HasFullHP", "HasFullSP"}
PARTY = {"QBit", "Item", "Award", "AutonoteBit", "Gold", "GoldRandom", "Food", "FoodRandom", "Reputation",
         "NpcHired", "DayOfYear", "DayOfWeek", "Month", "Hour", "Flying", "CircusPrize"}
# Face attribute bits a script switches (SetFacetBit): what turning each on does.
FACET_BITS = {0x10: ("turns {n} into liquid", "turns {n} back into solid floor"),
              0x2000: ("hides {n}", "reveals {n}"),
              0x4000: ("animates {n}", "stops the animation of {n}"),
              0x20000000: ("lets the party pass through {n}", "makes {n} solid again")}
F_INVISIBLE, F_CLICK, F_TOUCH = 0x2000, 0x02000000, 0x04000000
GROUPS = [("out", "Towns and the outdoors"), ("d", "Dungeons"), ("t", "Temples"), ("cd", "Castles"),
          ("x", "Special places")]
DROP = "\0drop"     # a condition that marks a way through as not worth telling
NEW_GAME = "oute3"   # where MM6.exe puts a new party; every outdoor map has a "Party Start" mark
LIMIT = 48          # paths through one event before its explanation falls back to the script


def rows(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.reader(f))


def numbered(path, col, alt=None):
    out = {}
    for r in rows(path):
        if r and r[0].strip().isdigit() and len(r) > col:
            v = r[col].strip() or (alt is not None and len(r) > alt and r[alt].strip()) or ""
            out.setdefault(int(r[0]), v)
    return out


def words(name):
    """BaseMight -> Base Might, FireResistance -> Fire Resistance."""
    return re.sub(r"(?<=[a-z])(?=[A-Z])", " ", name)


def spans(values):
    """[84, 85, 86, 90] -> '84-86, 90'"""
    vs, out = sorted(set(values)), []
    for v in vs:
        if out and v == out[-1][1] + 1:
            out[-1][1] = v
        else:
            out.append([v, v])
    return ", ".join(f"{a}" if a == b else f"{a}-{b}" for a, b in out)


def quote(s):
    s = " ".join(str(s).replace("\r", " ").replace("\n", " ").split())
    return f'"{s}"'


def bare(name):
    """'A Sword in a Stone' -> 'sword in a stone', to follow 'the'."""
    name = re.sub(r"^(a|an|the)\s+", "", name, flags=re.I)
    return name[:1].lower() + name[1:] if name[1:2].islower() or " " in name else name


def plural(n, one, many=None):
    return f"{n} {one if n == 1 else (many or one + 's')}"


class Faq:
    def __init__(self, game, ex):
        self.ex = ex
        self.games = Lod(game / "data/Games.lod")
        T = lambda n: ex / "tables" / f"{n}.csv"
        self.items = numbered(T("items"), 2)
        self.spells = numbered(T("spells"), 2)
        self.harmless = {k for k, v in numbered(T("spells"), 3).items() if v.lower() == "none"}
        self.quests = numbered(T("quests"), 1)
        self.qnotes = numbered(T("quests"), 3, 2)
        self.qstart = {b for b, n in numbered(T("quests"), 2).items() if "party starts" in n.lower()}
        self.awards = numbered(T("awards"), 1)
        self.autonotes = numbered(T("autonote"), 1)
        self.topics = numbered(T("npctopic"), 1)
        self.jobs = numbered(T("npcprof"), 1)
        self.skills = [r[0].strip() for r in rows(T("skilldes"))[1:] if r]
        self.classes = [r[0].strip() for r in rows(T("class")) if r][1:]
        self.stats = {r[2].strip().lower().split(".")[0]: r for r in rows(T("mapstats")) if len(r) > 2 and r[0].strip().isdigit()}
        self.titles = {k: v["title"] for k, v in json.loads((ex / "maps" / "index.json").read_text()).items()}
        self.monsters = {r[1].strip().lower(): r[2].strip() for r in rows(T("monsters")) if len(r) > 2 and r[0].strip().isdigit()}
        self.objects = {o["id"]: o["name"] for o in json.loads((ex / "tables" / "dobjlist.json").read_text())}
        self.decor = {d["name"].lower(): d for d in json.loads((ex / "tables" / "ddeclist.json").read_text())}
        self.chest_kinds = [c["name"] for c in json.loads((ex / "tables" / "dchest.json").read_text())]
        pad = lambda r, n: r + [""] * (n - len(r))
        num = lambda c: int(c) if c.strip().isdigit() else 0
        self.houses = {}
        for r in rows(T("2devents")):
            if not (r and r[0].strip().isdigit()):
                continue
            r = pad(r, 24)
            self.houses[int(r[0])] = dict(id=int(r[0]), kind=r[2].strip(), square=r[3].strip(), name=r[5].strip(),
                                          owner=r[6].strip(), title=r[7].strip(), open=num(r[18]), close=num(r[19]),
                                          routes=[c.strip() for c in r[13:16]], exitpic=num(r[20]), exitmap=num(r[21]))
        self.npcs = {}
        for r in rows(T("npcdata")):
            if not (r and r[0].strip().isdigit()):
                continue
            r = pad(r, 14)
            self.npcs[int(r[0])] = dict(id=int(r[0]), name=r[1].strip(), pic=num(r[2]), house=num(r[6]),
                                        job=self.jobs.get(num(r[7]), "") if num(r[7]) else "",
                                        topics=[t for t in (num(r[10]), num(r[11]), num(r[12])) if t])
        self.dialogue = self.script("global")
        self.order = [k for k in self.titles if self.titles[k] != "pending"]
        self.maps = {}

    # ---- scripts ------------------------------------------------------------------
    def script(self, stem):
        """{event id: [op, ...]} with the strings of the map's .str table filled in."""
        p = self.ex / "scripts" / f"{stem}.json"
        if not p.exists():
            return {}
        src = json.loads(p.read_text())
        strings = {int(k): v for k, v in src["strings"].items()}
        out = {}
        for r in src["records"]:
            o = dict(r)
            for k in ("str", "answer1", "answer2"):
                if k in o:
                    o[k + "_text"] = strings.get(o[k], "").strip()
            if "var" in o:
                o["var"] = evt.VARS.get(o["var"], f"Var{o['var']}")
            out.setdefault(r["event"], []).append(o)
        # A Hint on a building repeats the low byte of the house's number, not a string.
        for ops in out.values():
            houses = {o["house"] & 0xFF: o["house"] for o in ops if o["op"] in ("EnterHouse", "MoveToMap") and o.get("house")}
            for o in ops:
                if o["op"] == "Hint" and o.get("str") in houses:
                    o["str_text"] = self.houses.get(houses[o["str"]], {}).get("name", o.get("str_text", ""))
        return out

    def map_name(self, target, here):
        t = str(target).lower().split(".")[0]
        return here if t in ("0", "") else t

    def title(self, stem):
        return self.titles.get(stem, stem)

    # ---- one map ------------------------------------------------------------------
    def load(self, stem):
        inside = any(e.name.lower() == stem + ".blv" for e in self.games.entries)
        m = (maps.parse_blv if inside else maps.parse_odm)(unpack_map(self.games.get(stem + (".blv" if inside else ".odm"))))
        dl = maps.parse_delta(unpack_map(self.games.get(stem + (".dlv" if inside else ".ddm"))), m)
        return inside, m, dl

    def build(self, stem):
        inside, m, dl = self.load(stem)
        ev = self.script(stem)
        M = dict(stem=stem, title=self.title(stem), kind="indoor" if inside else "outdoor", code=stem.upper(),
                 file=stem + (".blv" if inside else ".odm"), inside=inside, m=m, dl=dl, ev=ev, entries=[])
        # where each event sits: faces (indoor), model faces (outdoor), decorations
        carriers = {}
        center = lambda b: [(b[0] + b[1]) / 2, (b[2] + b[3]) / 2, (b[4] + b[5]) / 2]
        if inside:
            M["facepos"] = lambda i: center(m.faces[i].bbox) if 0 <= i < len(m.faces) else None
            for i, f in enumerate(m.faces):
                if f.event:
                    carriers.setdefault(f.event, []).append(dict(kind="face", pos=center(f.bbox), attr=f.attributes,
                                                                 tex=f.texture, type=f.type))
            V = m.vertices
            M["doorpos"] = {}
            for d in dl.doors:
                vs = [V[v] for v in d["vertices"] if v < len(V)]
                if vs:
                    M["doorpos"][d["id"]] = [sum(v[k] for v in vs) / len(vs) for k in range(3)]
        else:
            def facepos(key):
                mi, fi = key
                if 0 <= mi < len(m.models) and 0 <= fi < len(m.models[mi].faces):
                    return center(m.models[mi].faces[fi].bbox)
            M["facepos"] = facepos
            M["doorpos"] = {}
            for mi, mod in enumerate(m.models):
                for f in mod.faces:
                    if f.event:
                        carriers.setdefault(f.event, []).append(dict(kind="face", pos=center(f.bbox), attr=f.attributes,
                                                                     tex=f.texture, type=f.type, model=mod.name))
        for i, d in enumerate(m.decorations):
            if d.extra[1]:
                dec = self.decor.get(d.name.lower(), {})
                carriers.setdefault(d.extra[1], []).append(dict(kind="decoration", pos=list(d.pos), index=i,
                                                                what=bare((dec.get("gameName") or d.name).strip())))
        M["carriers"] = carriers
        M["decpos"] = {i: list(d.pos) for i, d in enumerate(m.decorations)}
        M["decname"] = {i: bare((self.decor.get(d.name.lower(), {}).get("gameName") or d.name).strip())
                        for i, d in enumerate(m.decorations)}
        start = next((list(d.pos) for d in m.decorations if d.name == "Party Start"), None)
        M["start"] = start
        # bounds and the picture behind the map
        if inside:
            xs = [v[0] for v in m.vertices] or [0]
            ys = [v[1] for v in m.vertices] or [0]
            M["bounds"] = [min(xs), min(ys), max(xs), max(ys)]
        else:
            M["bounds"] = [-32768, -32768, 32768, 32768]
        # the encounter slots of MapStats: creature names by strength
        row = self.stats.get(stem)
        slots = []
        for s in (1, 2, 3):
            pic = row[13 + 4 * (s - 1)].strip() if row and len(row) > 16 + 4 * (s - 1) else ""
            if pic in ("", "0"):
                slots.append(None)
                continue
            names = [self.monsters.get((pic + t).lower(), pic + t) for t in "ABC"]
            slots.append(dict(names=names, difficulty=row[15 + 4 * (s - 1)].strip(), count=row[16 + 4 * (s - 1)].strip()))
        M["slots"] = slots
        if row:
            M["stats"] = dict(number=int(row[0]), reset=row[5].strip(), lock=row[6].strip(), trap=row[7].strip(),
                              treasure=row[8].strip(), encounter=row[9].strip())
        return M

    # ---- what an event does: every way through it ------------------------------------
    def paths(self, ops, start):
        """All the ways from op index `start` to an Exit: [(state, effects)], effects are ops."""
        index_of = lambda step: next((k for k, o in enumerate(ops) if o["step"] >= step), len(ops))
        out = []

        def go(i, st, effects, seen):
            while True:
                if len(out) > LIMIT:
                    raise OverflowError
                if i >= len(ops) or ops[i]["op"] == "Exit":
                    out.append((st, effects))
                    return
                if i in seen:
                    out.append((st, effects + [dict(op="_loop")]))
                    return
                seen = seen | {i}
                o = ops[i]
                op = o["op"]
                if op == "Compare":
                    # a run of Compares on the same variable to the same place is one test
                    vals, k = [o.get("value")], i + 1
                    while k < len(ops) and ops[k]["op"] == "Compare" and ops[k].get("var") == o.get("var") \
                            and ops[k].get("jump") == o.get("jump") and o.get("var") in EQUAL:
                        vals.append(ops[k].get("value"))
                        k += 1
                    key = (o.get("var"), None if o.get("var") in PARTY or str(o.get("var")).startswith("MapVar") else st.who)
                    t = st.decide(key, o.get("var"), vals)
                    if t is not True:
                        go(k, st.assume(key, o.get("var"), vals, False), effects, seen)
                    if t is False:
                        return
                    st = st.assume(key, o.get("var"), vals, True)
                    i = index_of(o.get("jump", 0))
                    continue
                if op == "GoTo":
                    i = index_of(o.get("jump", 0))
                    continue
                if op == "RandomGoTo":
                    targets = [o[c] for c in "abcdef" if o.get(c)]
                    for t in sorted(set(targets)):
                        go(index_of(t), st.note(("random", targets.count(t), len(targets))), effects, seen)
                    return
                if op == "Question":
                    go(index_of(o.get("jump", 0)), st.note(("answer", o.get("answer1_text", ""), o.get("answer2_text", ""),
                                                            o.get("str_text", ""), True)), effects, seen)
                    st = st.note(("answer", o.get("answer1_text", ""), o.get("answer2_text", ""), o.get("str_text", ""), False))
                    i += 1
                    continue
                if op == "CheckSkill":
                    cond = ("skill", o.get("skill"), o.get("mastery"), o.get("level"))
                    go(index_of(o.get("jump", 0)), st.note(cond + (True,)), effects, seen)
                    st = st.note(cond + (False,))
                    i += 1
                    continue
                if op == "ForPlayer":
                    st = st.copy()
                    st.who = o.get("who", 4)
                elif op in ("Set", "Add", "Subtract"):
                    key = (o.get("var"), None if o.get("var") in PARTY or str(o.get("var")).startswith("MapVar") else st.who)
                    st = st.write(key, o.get("var"), op, o.get("value"))
                    effects = effects + [dict(o, who=st.who)]
                elif op == "MoveToMap":
                    effects = effects + [dict(o, who=st.who)]
                elif op not in ("Hint", "MazeInfo", "OnLoadMap", "OnTimer", "OnRefillTimer", "Nop14", "Nop1B", "Nop1C"):
                    effects = effects + [dict(o, who=st.who)]
                i += 1

        go(start, State(), [], frozenset())
        return out

    def entries_of(self, ops):
        """Where an event starts: (index, trigger) for use, map load and timers."""
        starts, first = [], next((o for o in ops if o["op"] not in ("Hint", "MazeInfo")), None)
        if first is None:
            return starts
        if first["op"] not in ("OnTimer", "OnLoadMap", "OnRefillTimer"):
            starts.append((0, "use"))
        for k, o in enumerate(ops):
            if o["op"] == "OnLoadMap":
                starts.append((k + 1, "load"))
            elif o["op"] in ("OnTimer", "OnRefillTimer"):
                starts.append((k + 1, "timer:" + self.period(o)))
        return starts

    @staticmethod
    def period(o):
        for k, word in (("yearly", "every year"), ("monthly", "every month"), ("weekly", "every week")):
            if o.get(k):
                return word
        secs = o.get("hour", 0) * 3600 + o.get("minute", 0) * 60 + o.get("second", 0) + o.get("halfMinutes", 0) * 30
        if not secs:
            return "on a timer"
        if secs % 3600 == 0:
            return "every " + plural(secs // 3600, "game hour")
        if secs % 60 == 0:
            return "every " + plural(secs // 60, "game minute")
        return "every " + plural(secs, "game second")


class State:
    """What a way through an event has assumed about the variables it tested, in terms of
    their values when the event began, and what it has written to them since."""

    def __init__(self):
        self.vars, self.notes, self.who, self.order = {}, [], 4, []

    def copy(self):
        s = State()
        s.vars = {k: dict(v) for k, v in self.vars.items()}
        s.notes, s.who, s.order = list(self.notes), self.who, list(self.order)
        return s

    def note(self, cond):
        s = self.copy()
        s.notes.append(cond)
        s.order.append(("note", len(s.notes) - 1))
        return s

    def slot(self, key):
        if key not in self.vars:
            self.vars[key] = dict(lo=None, hi=None, off=0, known=None, has=None, inset=None, out=set())
            self.order.append(("var", key))
        return self.vars[key]

    def decide(self, key, var, vals):
        v = self.vars.get(key)
        if v is None:
            return None
        if var in HAS:
            want = vals[0]
            have = v["known"] if v["known"] is not None else v["has"]
            if isinstance(have, dict):
                if want in have:
                    return have[want]
            return None
        if var in EQUAL:
            s = set(vals)
            if v["known"] is not None:
                return v["known"] in s
            if v["inset"] is not None:
                if v["inset"] <= s:
                    return True
                if not v["inset"] & s:
                    return False
            if s <= v["out"]:
                return False
            return None
        t = min(vals)
        if v["known"] is not None:
            return v["known"] >= t
        t -= v["off"]
        if v["lo"] is not None and v["lo"] >= t:
            return True
        if v["hi"] is not None and v["hi"] <= t:
            return False
        return None

    def assume(self, key, var, vals, truth):
        s = self.copy()
        v = s.slot(key)
        if var in HAS:
            for want in vals:
                if v["known"] is not None and want in v["known"]:
                    continue
                v["has"] = dict(v["has"] or {})
                v["has"][want] = truth
        elif var in EQUAL:
            if truth:
                v["inset"] = set(vals) if v["inset"] is None else v["inset"] & set(vals)
            else:
                v["out"] = v["out"] | set(vals)
        else:
            t = min(vals) - v["off"]
            if truth:
                v["lo"] = t if v["lo"] is None else max(v["lo"], t)
            else:
                v["hi"] = t if v["hi"] is None else min(v["hi"], t)
        return s

    def write(self, key, var, op, value):
        s = self.copy()
        v = s.vars.get(key)
        if v is None:      # written before it was ever tested: no assumption to keep
            v = s.vars[key] = dict(lo=None, hi=None, off=0, known=None, has=None, inset=None, out=set())
        if var in HAS:
            v["known"] = dict(v["known"] or {})
            v["known"][value] = op != "Subtract"
        elif var in EQUAL or op == "Set":
            v["known"] = value
        elif v["known"] is not None:
            v["known"] += value if op == "Add" else -value
        else:
            v["off"] += value if op == "Add" else -value
        return s


# ---- the words ---------------------------------------------------------------------------
class Words:
    """Turns conditions and effects into sentences, for one map (its variables, its entries)."""

    def __init__(self, faq, M):
        self.f, self.M = faq, M
        self.flag_users = {}       # MapVarN -> {event id: {"set", "add", "sub", "test", "refill"}}
        self.refills = {}          # MapVarN -> (value a timer puts back, how often)
        for eid, ops in M["ev"].items():
            timer = None
            for o in ops:
                if o["op"] in ("OnRefillTimer", "OnTimer", "OnLoadMap"):
                    timer = o
                v = o.get("var", "")
                if str(v).startswith("MapVar"):
                    use = {"Compare": "test", "Add": "add", "Subtract": "sub"}.get(o["op"], "set")
                    if use == "set" and not o.get("value"):
                        use = "reset"
                    if use != "test" and timer is not None and timer["op"] != "OnLoadMap":
                        use = "refill"
                        short = timer["op"] == "OnTimer" and not any(timer.get(k) for k in ("yearly", "monthly", "weekly", "hour"))
                        self.refills[v] = (o.get("value", 0), Faq.period(timer).replace("every ", "each "), short)
                    self.flag_users.setdefault(v, {}).setdefault(eid, set()).add(use)
        self.event_label = {}      # event id -> "S4 \"Lever\""
        self.current = None

    def who(self, w, var=None):
        if var in PARTY:
            return "the party"
        return WHO.get(w, "the active character")

    def item(self, i):
        return quote(self.f.items.get(i, f"item {i}"))

    def qbit(self, b):
        q = self.f.quests.get(b, "")
        return ("quest", quote(q)) if q else ("flag", quote(self.f.qnotes.get(b, "") or f"quest bit {b}"))

    def var_name(self, var):
        if var.startswith("Skill") and var[5:].isdigit():
            i = int(var[5:])
            return (self.f.skills[i] if i < len(self.f.skills) else var) + " skill"
        if var.startswith("Condition") and var[9:].isdigit():
            i = int(var[9:])
            return CONDITIONS[i] if i < len(CONDITIONS) else var
        return {"BaseLevel": "level", "HP": "hit points", "SP": "spell points", "AC": "armor class", "Age": "age",
                "Experience": "experience", "Gold": "gold", "Food": "food", "Reputation": "reputation",
                "SkillPoints": "skill points", "ACBonus": "armor class bonus", "LevelBonus": "level bonus",
                "BaseLevel ": "level"}.get(var, words(var).lower())

    # conditions -------------------------------------------------------------------
    def conditions(self, st):
        out = []
        for kind, ref in st.order:
            if kind == "note":
                out.append(self.note(st.notes[ref]))
                continue
            key = ref
            var, w = key
            v = st.vars[key]
            if var in HAS:
                for want, truth in (v["has"] or {}).items():
                    out.append(self.has(var, want, truth, w))
            elif var in EQUAL:
                if v["inset"] is not None:
                    out.append(self.equal(var, v["inset"], True, w))
                elif v["out"]:
                    out.append(self.equal(var, v["out"], False, w))
            elif var.startswith("Condition") and (v["lo"] is not None or v["hi"] is not None):
                c = self.var_name(var).lower()
                yes = v["lo"] is not None and v["lo"] >= 1
                who = {5: ("someone is", "nobody is")}.get(w, (f"{self.who(w)} is", f"{self.who(w)} is not"))
                out.append(f"{who[0 if yes else 1]} {c}")
            elif v["lo"] is not None or v["hi"] is not None:
                out.append(self.ranged(var, v["lo"], v["hi"], w))
        return [c for c in out if c]

    def note(self, n):
        if n[0] == "random":
            return f"by chance ({n[1]} in {n[2]})"
        if n[0] == "answer":
            answers = " or ".join(quote(a) for a in n[1:3] if a)
            asked = f" to {quote(n[3])}" if n[3] else ""
            return f"you answer {answers}{asked}" if n[4] else f"any other answer{asked}"
        if n[0] == "skill":
            skill = self.f.skills[n[1]] if n[1] < len(self.f.skills) else f"skill {n[1]}"
            m = MASTERY[n[2]] if n[2] < len(MASTERY) else n[2]
            return f"{'someone has' if n[4] else 'nobody has'} {skill} at {m} rank {n[3]} or better"
        return str(n)

    def has(self, var, want, truth, w):
        yes = "" if truth else "not "
        if var == "QBit":
            kind, text = self.qbit(want)
            if kind == "quest":
                return f"{'with' if truth else 'without'} the quest {text}"
            return f"{'after' if truth else 'before'} {text}"
        if var == "Item":
            return f"the party {'has' if truth else 'does not have'} {self.item(want)}"
        if var == "Award":
            return f"{'with' if truth else 'without'} the award {quote(self.f.awards.get(want, want))}"
        if var == "AutonoteBit":
            return f"autonote {quote(self.f.autonotes.get(want, want))} is {yes}known"
        if var == "PlayerBit":
            return ("this character has done it before" if truth else "the first time for this character")
        if var == "NpcHired":
            return f"{quote(self.f.npcs.get(want, {}).get('name', want))} is {yes}in the party"
        if var == "Flying":
            return "the party is flying" if truth else "the party is on the ground"
        if var == "HasFullHP":
            return f"{self.who(w)} {'has' if truth else 'does not have'} full hit points"
        if var == "HasFullSP":
            return f"{self.who(w)} {'has' if truth else 'does not have'} full spell points"
        return f"{var} {want} {'set' if truth else 'not set'}"

    def equal(self, var, vals, truth, w):
        vals = sorted(vals)
        if var == "DayOfYear":
            return f"{'on' if truth else 'not on'} day{'s' if len(vals) > 1 else ''} {spans([v + 1 for v in vals])} of the year"
        if var == "DayOfWeek":
            return f"{'on' if truth else 'not on'} weekday {spans([v + 1 for v in vals])}"
        if var == "Month":
            names = ", ".join(MONTHS[v] if 0 <= v < 12 else str(v) for v in vals)
            return f"{'in' if truth else 'not in'} {names}"
        if var == "Class":
            names = " or ".join(self.f.classes[v] if 0 <= v < len(self.f.classes) else f"class {v}" for v in vals)
            return f"{self.who(w)} is {'' if truth else 'not '}a {names}"
        return f"{var} {'is' if truth else 'is not'} {spans(vals)}"

    def ranged(self, var, lo, hi, w):
        if var.startswith("MapVar"):
            return self.mapvar(var, lo, hi)
        who = self.who(w, var)
        name = self.var_name(var)
        if var in ("Gold", "Food"):
            if hi == 1 and lo is None:
                return f"the party has no {name}"
            if lo == 1 and hi is None:
                return f"the party has some {name}"
        if var == "Hour":
            fmt = lambda h: f"{h // 100:02d}:{h % 100:02d}" if h >= 100 else f"{h:02d}:00"
            if lo is not None and hi is None:
                return f"the time is {fmt(lo)} or later"
            if hi is not None and lo is None:
                return f"the time is before {fmt(hi)}"
            return f"the time is from {fmt(lo)} to before {fmt(hi)}"
        if var.startswith("Skill") and var[5:].isdigit() and w == 5:
            if hi == 1 and lo is None:
                return f"nobody has the {name}"
            if lo == 1 and hi is None:
                return f"someone has the {name}"
            return f"someone's {name} is at least {lo}" if lo is not None else f"nobody's {name} is {hi} or more"
        if w == 5 and who != "the party":
            if lo is not None and hi is None:
                return f"someone's {name} is at least {lo}"
            if hi is not None and lo is None:
                return f"nobody's {name} is {hi} or more"
        whose = "the party's" if who == "the party" else (who + "'s")
        if lo is not None and hi is not None:
            return f"{whose} {name} is {lo}" if hi == lo + 1 else f"{whose} {name} is {lo} to {hi - 1}"
        if lo is not None:
            return f"{whose} {name} is at least {lo}"
        return f"{whose} {name} is below {hi}"

    def mapvar(self, var, lo, hi):
        users = self.flag_users.get(var, {})
        writes = {"set", "add", "sub"}
        others = sorted(e for e, u in users.items() if e != self.current and u & writes)
        resets = sorted(e for e, u in users.items() if e != self.current and "reset" in u and not u & writes)
        mine_ops = users.get(self.current, set())
        mine = bool(mine_ops & (writes | {"reset"}))
        label = ", ".join(self.event_label.get(e, f"event {e}") for e in others[:4]) + (" ..." if len(others) > 4 else "")
        undo = ", ".join(self.event_label.get(e, f"event {e}") for e in resets[:3]) + (" ..." if len(resets) > 3 else "")
        refill = self.refills.get(var)
        if refill and refill[2] and mine and not others:
            return "" if hi is not None and lo is None else DROP      # a timer that only keeps it from firing twice at once
        if refill and mine and not others:
            back, when, _ = refill
            if back > 0 and "sub" in mine_ops:          # a stock of uses that the timer fills up again
                if lo is not None and hi is None:
                    return f"while uses are left ({back} {when})" if lo == 1 else f"while at least {lo} uses are left"
                if hi is not None and lo is None:
                    return f"once the {back} uses of {when.replace('each ', 'the ')} are spent" if hi == 1 else f"with fewer than {hi} uses left"
            if back == 0:                               # used since the timer last cleared it
                if lo is not None and hi is None:
                    return f"if already used {when.replace('each ', 'this ')}"
                if hi is not None and lo is None:
                    return f"the first time {when}"
        if lo is not None and hi == lo + 1 and lo > 0 and (others or mine):
            if not others:
                return {1: "the second time", 2: "the third time"}.get(lo, f"after {lo} uses")
            return f"once {label} {'has' if len(others) == 1 else 'have'} been used" if lo == 1 else f"map counter {var[6:]} is {lo}"
        if others and not mine:
            if lo is not None and hi is None:
                return f"once {label} {'has' if len(others) == 1 else 'have'} been used" + (f" (map counter {var[6:]} at least {lo})" if lo > 1 else "")
            if hi is not None and lo is None:
                return f"until {label} {'has' if len(others) == 1 else 'have'} been used" + (f" (map counter {var[6:]} below {hi})" if hi > 1 else "")
        if mine and not others and resets:
            if hi == 1 and lo is None:
                return f"the first time (again after {undo} resets it)"
            if lo == 1 and hi is None:
                return f"every time after the first (until {undo} resets it)"
        if mine and not others:
            if hi == 1 and lo is None:
                return "the first time"
            if lo == 1 and hi is None:
                return "every time after the first"
            if lo is not None and hi is None:
                return f"after {lo} uses"
            if hi is not None and lo is None:
                return f"the first {hi} times" if hi > 1 else "the first time"
        name = "map counter " + var[6:]
        rng = (f"{name} is {lo}" if hi == lo + 1 else f"{name} is {lo} to {hi - 1}") if lo is not None and hi is not None \
            else f"{name} is at least {lo}" if lo is not None else f"{name} is below {hi}"
        return rng + (f" (also changed by {label})" if others else "")

    # effects ----------------------------------------------------------------------
    def effects(self, effs, links):
        out, doors, i = [], {}, 0
        msg = None
        for o in effs:
            op = o["op"]
            if op == "SetDoorState":
                doors.setdefault({0: "closes", 1: "opens", 2: "opens or closes"}.get(o.get("state"), "moves"), []).append(o.get("door"))
                pos = self.M["doorpos"].get(o.get("door"))
                if pos:
                    links.append(("door", pos, f"door {o.get('door')}"))
                continue
            if doors:
                out.append(self.door_text(doors))
                doors = {}
            if op == "SetMessage":
                msg = o.get("str_text", "")
                continue
            if op == "SimpleMessage" and msg is not None:
                out.append(("says", f"shows {quote(msg)}"))
                continue
            t = self.effect(o, links)
            if t:
                out.append(t)
        if doors:
            out.append(self.door_text(doors))
        # the same thing several times over is said once, with how often
        merged = []
        for kind, text in out:
            if merged and merged[-1][1] == text:
                merged[-1][2] += 1
            elif merged and merged[-1][0] == kind and kind in ("look", "light", "walls") and merged[-1][1].split(" ")[0] == text.split(" ")[0]:
                merged[-1][2] += 1
            else:
                merged.append([kind, text, 1])
        said = []
        for kind, text, n in merged:
            if n > 1:
                hit = re.match(r"summons (\d+) (.*)", text)
                text = f"summons {n} groups of {hit.group(1)} {hit.group(2)}" if hit else f"{text} (x{n})"
            said.append((kind, text))
        return said

    @staticmethod
    def door_text(doors):
        return ("door", "; ".join(f"{verb} door{'s' if len(ds) > 1 else ''} {', '.join(str(d) for d in sorted(set(ds)))}"
                                  for verb, ds in doors.items()))

    def effect(self, o, links):
        op, f, M = o["op"], self.f, self.M
        who = self.who(o.get("who", 4))
        if op == "StatusText":
            return ("says", f"says {quote(o.get('str_text', ''))}") if o.get("str_text") else None
        if op == "EnterHouse":
            return ("house", f"enters {quote(f.houses.get(o.get('house'), {}).get('name', o.get('house')))}")
        if op == "MoveToMap":
            target = f.map_name(o.get("map", ""), M["stem"])
            if target == M["stem"]:
                links.append(("teleport", [o["x"], o["y"], o["z"]], "teleport destination"))
                return ("teleport", "teleports the party to another spot on this map")
            via = f.houses.get(o.get("house"), {}).get("name") if o.get("house") else None
            return ("exit", f"takes the party to {f.title(target)} [{target.upper()}]" + (f" (the door says {quote(via)})" if via and via != f.title(target) else ""))
        if op == "OpenChest":
            return ("chest", f"opens chest {o.get('chest')}")
        if op == "DamagePlayer":
            return ("trap", f"deals {o.get('amount')} damage to {WHO.get(o.get('who'), 'the active character')}")
        if op == "CastSpell":
            name = f.spells.get(o.get("spell"), f"spell {o.get('spell')}")
            src = [o.get("fromX", 0), o.get("fromY", 0), o.get("fromZ", 0)]
            if any(src):
                links.append(("spell", src, f"{name} comes from here"))
            m = MASTERY[o.get("mastery", 0)] if o.get("mastery", 0) < len(MASTERY) else o.get("mastery")
            if o.get("spell") in f.harmless:
                return ("bonus", f"casts {name} on the party (skill {o.get('skill')}, {m})")
            return ("trap", f"casts {name} at the party (skill {o.get('skill')}, {m})")
        if op == "SummonMonsters":
            slot = M["slots"][o.get("mapMonster", 1) - 1] if 1 <= o.get("mapMonster", 1) <= 3 else None
            tier = o.get("tier", 1)
            name = slot["names"][tier - 1] if slot and 1 <= tier <= 3 else f"creatures of slot {o.get('mapMonster')}"
            links.append(("summon", [o.get("x", 0), o.get("y", 0), o.get("z", 0)], f"{o.get('count')} x {name}"))
            return ("ambush", f"summons {o.get('count')} {name}")
        if op == "SummonObject":
            name = f.objects.get(o.get("object"), f"object {o.get('object')}")
            links.append(("spell", [o.get("x", 0), o.get("y", 0), o.get("z", 0)], name))
            return ("trap", f"makes {plural(o.get('count', 1), name)} appear")
        if op == "GiveItem":
            if o.get("item"):
                return ("bonus", f"gives {self.item(o['item'])}")
            return ("bonus", f"gives a random item of treasure level {o.get('strength')}")
        if op == "SpeakNPC":
            return ("npc", f"{f.npcs.get(o.get('npc'), {}).get('name', o.get('npc'))} speaks to the party")
        if op == "SetNPCTopic":
            return ("quest", f"changes what {f.npcs.get(o.get('npc'), {}).get('name', o.get('npc'))} talks about")
        if op == "MoveNPC":
            n = f.npcs.get(o.get("npc"), {}).get("name", o.get("npc"))
            h = f.houses.get(o.get("house"), {}).get("name")
            return ("npc", f"{n} moves to {quote(h)}" if h else f"{n} leaves")
        if op == "SetTexture" or op == "SetTextureOutdoors":
            key = o.get("facet") if op == "SetTexture" else (o.get("model"), o.get("facet"))
            p = M["facepos"](key)
            if p:
                links.append(("look", p, "changes look"))
            return ("look", "changes the look of a wall")
        if op == "SetFacetBit" or op == "SetFacetBitOutdoors":
            key = o.get("facet") if op == "SetFacetBit" else (o.get("model"), o.get("facet"))
            p = M["facepos"](key)
            words_ = FACET_BITS.get(o.get("bit"))
            if words_ is None:
                return ("walls", f"changes a surface (bit {o.get('bit'):#x})")
            text = words_[0 if o.get("on") else 1].format(n="a surface")
            if p:
                links.append(("walls", p, text))
            return ("walls", text)
        if op == "SetSprite":
            p = M["decpos"].get(o.get("decoration"))
            if p:
                links.append(("look", p, "changes look"))
            name = M["decname"].get(o.get("decoration"), "a decoration")
            return ("look", f"{'hides' if not o.get('visible') else 'changes the look of'} the {name}")
        if op == "SetLight":
            return ("light", f"turns a light {'on' if o.get('on') else 'off'}")
        if op == "SetSnow":
            return ("look", f"{'starts' if o.get('on') else 'stops'} snow")
        if op == "ChangeEvent":
            return ("other", f"replaces this place's event with event {o.get('target')}")
        if op in ("PlaySound", "FaceExpression"):
            return None
        if op in ("Set", "Add", "Subtract"):
            return self.change(o)
        if op == "_loop":
            return ("other", "(and repeats)")
        return ("other", op)

    def change(self, o):
        op, var, val, f = o["op"], o.get("var", ""), o.get("value", 0), self.f
        who = self.who(o.get("who", 4), var)
        to = "" if who in ("the party",) else f" ({who})"
        sign = "-" if op == "Subtract" else "+"
        if var.startswith("MapVar"):
            return None
        if var == "QBit":
            kind, text = self.qbit(val)
            if kind == "quest":
                return ("quest", f"gives the quest {text}" if op != "Subtract" else f"ends the quest {text}")
            return ("quest", f"marks {text}" if op != "Subtract" else f"clears {text}")
        if var == "Item":
            return ("bonus", f"gives {self.item(val)}") if op != "Subtract" else ("quest", f"takes {self.item(val)}")
        if var == "Award":
            return ("bonus", f"award {quote(f.awards.get(val, val))}") if op != "Subtract" else ("quest", f"removes award {quote(f.awards.get(val, val))}")
        if var == "AutonoteBit":
            return ("note", f"autonote {quote(f.autonotes.get(val, val))}")
        if var == "PlayerBit":
            return None
        if var == "NpcHired":
            n = f.npcs.get(val, {}).get("name", val)
            return ("npc", f"{n} joins the party" if op != "Subtract" else f"{n} leaves the party")
        if var in ("Gold", "Food"):
            if op == "Set":
                return ("bonus", f"sets {var.lower()} to {val}")
            return ("bonus" if op == "Add" else "cost", f"{sign}{val} {var.lower()}")
        if var in ("GoldRandom", "FoodRandom"):
            return ("bonus" if op == "Add" else "cost", f"{sign}random {var[:-6].lower()} (up to {val})")
        if var.startswith("Condition") and var[9:].isdigit():
            c = CONDITIONS[int(var[9:])] if int(var[9:]) < len(CONDITIONS) else var
            if op == "Subtract" or (op == "Set" and not val):
                return ("bonus", f"cures {c}{to}")
            return ("trap", f"makes {who} {c.lower()}")
        if var == "MainCondition":
            if not val or op == "Subtract":
                return ("bonus", f"cures all conditions{to}")
            c = CONDITIONS[val] if val < len(CONDITIONS) else val
            return ("trap", f"makes {who} {str(c).lower()}")
        if var == "Class":
            name = f.classes[val] if 0 <= val < len(f.classes) else f"class {val}"
            return ("bonus", f"promotes {who} to {name}")
        if var.startswith("Base") and var[4:] in ("Might", "Intellect", "Personality", "Endurance", "Speed", "Accuracy", "Luck"):
            kind = "bonus" if op == "Add" else "curse" if op == "Subtract" else "bonus"
            return (kind, f"{sign if op != 'Set' else '= '}{val} {var[4:]} permanently{to}")
        if var.endswith("Bonus") and var[:-5] in ("Might", "Intellect", "Personality", "Endurance", "Speed", "Accuracy", "Luck",
                                                   "Fire Resistance", "FireResistance", "ElectricityResistance",
                                                   "ColdResistance", "PoisonResistance", "MagicResistance", "AC", "Level"):
            what = {"AC": "armor class", "Level": "levels"}.get(var[:-5], words(var[:-5]))
            return ("bonus" if op != "Subtract" else "curse", f"{sign}{val} {what} until you rest{to}")
        if var.endswith("Resistance"):
            return ("bonus" if op != "Subtract" else "curse", f"{sign}{val} {words(var)} permanently{to}")
        if var == "Experience":
            return ("bonus" if op != "Subtract" else "curse", f"{sign}{val} experience{to}")
        if var == "SkillPoints":
            return ("bonus", f"{sign}{val} skill points{to}")
        if var.startswith("Skill") and var[5:].isdigit():
            n = self.var_name(var)
            return ("bonus", f"teaches {n}{to}" if op == "Set" else f"{sign}{val} {n}{to}")
        if var == "HP":
            return ("bonus" if op != "Subtract" else "trap", f"{'heals' if op != 'Subtract' else 'takes'} {val} hit points{to}")
        if var == "SP":
            return ("bonus" if op != "Subtract" else "curse", f"{'restores' if op != 'Subtract' else 'drains'} {val} spell points{to}")
        if var == "Age":
            return ("curse" if op == "Add" else "bonus", f"{'ages' if op == 'Add' else 'makes'} {who} {val} years {'older' if op == 'Add' else 'younger'}")
        if var == "Reputation":
            return ("other", f"reputation {sign}{val}")
        return ("other", f"{op.lower()} {words(var)} {val}{to}")


def describe(faq, M, W, eid, ops):
    """One event: its name, how it is set off, and one sentence for every way through it."""
    W.current = eid
    hint = next((o.get("str_text", "") for o in ops if o["op"] == "Hint"), "")
    outcomes, links, kinds = [], [], set()
    try:
        for start, trigger in faq.entries_of(ops):
            for st, effs in faq.paths(ops, start):
                conds = W.conditions(st)
                if DROP in conds:
                    continue
                conds = [c for c in conds if c]
                said = W.effects(effs, links)
                kinds |= {k for k, _ in said}
                if not said and not conds:
                    continue
                outcomes.append(dict(when=trigger, conds=conds, does=[t for _, t in said] or ["nothing happens"]))
        explained = True
    except OverflowError:
        explained = False
        effs = [dict(o, who=4) for o in ops if o["op"] not in ("Hint", "MazeInfo", "Compare", "GoTo", "Exit", "ForPlayer",
                                                               "OnLoadMap", "OnTimer", "OnRefillTimer", "RandomGoTo")]
        outcomes = summary(faq, W, ops, links, kinds)
    outcomes = merge(outcomes)
    # what a trigger is for comes first; "Refreshing!" and "nothing happens" after
    plain = lambda o: all(t.startswith(("says ", "shows ", "nothing happens")) for t in o["does"])
    order = {"use": 0, "load": 1}
    outcomes.sort(key=lambda o: (order.get(o["when"], 2), plain(o)))
    if len(outcomes) > 16:
        links.clear()
        outcomes = summary(faq, W, ops, links, kinds)
    # drop the empty ways when there are others with something in them
    full = [o for o in outcomes if o["does"] != ["nothing happens"]]
    if full and len(full) < len(outcomes) and len(outcomes) > 3:
        outcomes = full
    for o in ops:
        if o["op"] in ("DamagePlayer", "SummonMonsters", "SummonObject") or o["op"] == "CastSpell" and o.get("spell") not in faq.harmless:
            kinds.add("trap" if o["op"] != "SummonMonsters" else "ambush")
    when = {o["when"] for o in outcomes}
    quiet = not kinds - {"look", "light", "door", "walls"} and when and not when & {"use"}
    return dict(hint=hint, outcomes=outcomes, links=links, kinds=kinds, explained=explained,
                bookkeeping=not outcomes or quiet)


def merge(outcomes):
    """Ways through that end alike are told once, with only the conditions they share, but
    only where no other way through also meets those conditions (so the merged line is true)."""
    groups = {}
    for o in outcomes:
        groups.setdefault((o["when"], tuple(o["does"])), []).append(o)
    out = []
    for (when, does), members in groups.items():
        if len(members) == 1:
            out.append(members[0])
            continue
        common = [c for c in members[0]["conds"] if all(c in m["conds"] for m in members)]
        clash = any(o["when"] == when and tuple(o["does"]) != does and all(c in o["conds"] for c in common)
                    for o in outcomes)
        out.extend(members if clash else [dict(when=when, conds=common, does=list(does))])
    return out


def summary(faq, W, ops, links, kinds):
    """An event with too many ways through to tell one by one: everything it can do, once."""
    effs = [dict(o, who=4) for o in ops if o["op"] not in ("Hint", "MazeInfo", "Compare", "GoTo", "Exit", "ForPlayer",
                                                           "OnLoadMap", "OnTimer", "OnRefillTimer", "RandomGoTo")]
    said = []
    for o in effs:
        if o["op"] == "SetDoorState":
            t = W.door_text({"opens or closes": [o.get("door")]})
        elif o["op"] == "SetMessage":
            t = ("says", f"shows {quote(o.get('str_text', ''))}") if o.get("str_text") else None
        elif o["op"] == "Question":
            answers = " or ".join(quote(a) for a in (o.get("answer1_text"), o.get("answer2_text")) if a)
            t = ("riddle", f"asks {quote(o.get('str_text', ''))} (the answer: {answers})")
        elif o["op"] == "SimpleMessage":
            t = None
        else:
            t = W.effect(o, links)
        if t and t[1] not in [x[1] for x in said]:
            said.append(t)
    kinds |= {k for k, _ in said}
    starts = faq.entries_of(ops)
    whens = [w for _, w in starts]
    return [dict(when="use" if "use" in whens else whens[0] if whens else "use",
                 conds=["depending on what was done before (see the script), it can"],
                 does=[t for _, t in said] or ["nothing happens"])]


def raw_script(ops, faq):
    """The script as the game has it, one step a line, for the curious."""
    lines = []
    for o in ops:
        args = []
        for k, v in o.items():
            if k in ("event", "step", "op") or k.endswith("_text") or k == "who" and o["op"] != "ForPlayer":
                continue
            if k == "who":
                v = evt.WHO.get(v, v)
            if k == "jump":
                v = f"-> {v}"
                args.append(v)
                continue
            args.append(f"{k}={v}" if k not in ("var",) else str(v))
        note = o.get("str_text") or ""
        if o.get("var") == "QBit":
            note = faq.quests.get(o.get("value")) or faq.qnotes.get(o.get("value"), "")
        elif o.get("var") == "Item" or o["op"] == "GiveItem" and o.get("item"):
            note = faq.items.get(o.get("value") or o.get("item"), "")
        elif o["op"] == "EnterHouse":
            note = faq.houses.get(o.get("house"), {}).get("name", "")
        elif o["op"] == "CastSpell":
            note = faq.spells.get(o.get("spell"), "")
        lines.append(f"{o['step']:3d}: {o['op']} {', '.join(str(a) for a in args)}" + (f"   ; {note}" if note else ""))
    return lines


SURFACE = {1: "wall", 3: "floor", 4: "floor", 5: "ceiling", 6: "ceiling"}


def trigger_text(carriers, starts, outdoors=False):
    """How an event is set off, in words."""
    out = []
    faces = [c for c in carriers if c["kind"] == "face"]
    decs = [c for c in carriers if c["kind"] == "decoration"]
    ways = {}
    for c in faces:
        a = c["attr"]
        how = "click or walk onto" if a & F_CLICK and a & F_TOUCH else "click" if a & F_CLICK else \
            "walk onto" if a & F_TOUCH else "touch"
        what = "a building" if outdoors else SURFACE.get(c.get("type"), "surface")
        if a & F_INVISIBLE:
            what = "an invisible " + ("spot" if what in ("floor", "a building") else what)
        elif not outdoors:
            what = ("a " if how != "walk onto" else "a spot of the ") + what if what != "floor" else \
                ("a spot of the floor" if how != "click" else "the floor")
        ways.setdefault(how, []).append(what)
    for how, whats in ways.items():
        kinds = list(dict.fromkeys(whats))
        what = kinds[0] if len(kinds) == 1 else "an object"
        if how == "touch":
            out.append(f"on {what.replace('the floor', 'a spot of the floor')}, but set to fire neither on a click nor when walked onto")
        else:
            out.append(f"{how} {what}")
    if decs:
        names = sorted({d["what"] for d in decs})
        out.append("click the " + " / ".join(names))
    for _, t in starts:
        if t == "load":
            out.append("when the party enters the map")
        elif t.startswith("timer:"):
            out.append(t[6:])
    return out


def spots(carriers, near=320):
    """Positions of an event's carriers, with near ones taken as one spot."""
    out = []
    for c in carriers:
        p = c["pos"]
        for s in out:
            if abs(s[0] - p[0]) < near and abs(s[1] - p[1]) < near and abs(s[2] - p[2]) < 400:
                break
        else:
            out.append([round(p[0]), round(p[1]), round(p[2])])
    return out


def build_all(faq, out):
    all_maps = {}
    for stem in faq.order:
        try:
            all_maps[stem] = faq.build(stem)
        except Exception as e:     # noqa: BLE001
            print(f"  {stem}: not readable ({e})")
    # Who goes where: map events that move into a map, houses that lead on, coaches and boats.
    arrivals = {s: [] for s in all_maps}
    for stem, M in all_maps.items():
        for eid, ops in M["ev"].items():
            for o in ops:
                if o["op"] == "MoveToMap":
                    t = faq.map_name(o.get("map", ""), stem)
                    if t != stem and t in arrivals:
                        arrivals[t].append(dict(source=stem, event=eid, pos=[o["x"], o["y"], o["z"]],
                                                house=o.get("house") or 0))
    house_map, house_spots = {}, {}
    for stem, M in all_maps.items():
        for eid, ops in M["ev"].items():
            for o in ops:
                if o["op"] in ("EnterHouse", "MoveToMap") and o.get("house"):
                    house_map.setdefault(o["house"], stem)
                    if o["op"] == "EnterHouse":
                        house_spots.setdefault(o["house"], []).extend(M["carriers"].get(eid, []))

    # people: where each NPC starts, where scripts move them, who joins or speaks where
    moves = {}
    for eid, ops in faq.dialogue.items():
        for o in ops:
            if o["op"] == "MoveNPC":
                moves.setdefault(o["npc"], []).append(dict(house=o["house"], by=f"dialogue event {eid}"))
    for stem, M in all_maps.items():
        for eid, ops in M["ev"].items():
            for o in ops:
                if o["op"] == "MoveNPC":
                    moves.setdefault(o["npc"], []).append(dict(house=o["house"], by=f"{stem.upper()} event {eid}"))

    # quests in the dialogue: what each topic starts and ends, following SetNPCTopic
    topic_quests = {}
    for eid, ops in faq.dialogue.items():
        gives = [o["value"] for o in ops if o["op"] in ("Set", "Add") and o.get("var") == "QBit" and faq.quests.get(o["value"])]
        ends = [o["value"] for o in ops if o["op"] == "Subtract" and o.get("var") == "QBit" and faq.quests.get(o["value"])]
        nexts = [o["target"] for o in ops if o["op"] == "SetNPCTopic"]
        topic_quests[eid] = (gives, ends, nexts)

    # topics a person can be given later, by anyone's talk or by a map's script
    handed = {}
    for ops in [*faq.dialogue.values(), *(o for M in all_maps.values() for o in M["ev"].values())]:
        for o in ops:
            if o["op"] == "SetNPCTopic" and o.get("target"):
                handed.setdefault(o["npc"], []).append(o["target"])

    def npc_topics(n):
        seen, todo, out = set(), list(n["topics"]) + handed.get(n["id"], []), []
        while todo:
            t = todo.pop(0)
            if t in seen or not t:
                continue
            seen.add(t)
            out.append(t)
            for nxt in topic_quests.get(t, ([], [], []))[2]:
                todo.append(nxt)
        return out

    npcs_out = {}
    for i, n in faq.npcs.items():
        if not n["name"]:
            continue
        ts = npc_topics(n)
        gives = sorted({q for t in ts for q in topic_quests.get(t, ([], [], []))[0]})
        ends = sorted({q for t in ts for q in topic_quests.get(t, ([], [], []))[1]})
        first = [faq.topics.get(t, "") for t in n["topics"]]
        npcs_out[i] = dict(id=i, name=n["name"], job=n["job"], pic=n["pic"], house=n["house"],
                           topics=[t for t in first if t], gives=gives, ends=ends,
                           moves=[dict(house=m["house"], name=faq.houses.get(m["house"], {}).get("name", ""),
                                       map=house_map.get(m["house"], ""), by=m["by"]) for m in moves.get(i, [])],
                           places=[])

    result_maps = []
    for stem, M in all_maps.items():
        result_maps.append(map_entries(faq, M, all_maps, arrivals, npcs_out, house_map))

    # quest index
    quests = []
    for bit, text in sorted(faq.quests.items()):
        if not text:
            continue
        givers = [n["id"] for n in npcs_out.values() if bit in n["gives"]]
        takers = [n["id"] for n in npcs_out.values() if bit in n["ends"]]
        events = []
        for mm in result_maps:
            for e in mm["entries"]:
                if bit in e.get("qbits", []):
                    events.append([mm["stem"], e["id"]])
        if givers or takers or events or bit in faq.qstart:
            quests.append(dict(bit=bit, text=text, givers=givers, takers=takers, events=events, start=bit in faq.qstart))

    for n in npcs_out.values():
        n.pop("house", None)
    unused = [dict(stem=k, file=k) for k, t in faq.titles.items() if t == "pending"]
    data = dict(built=date.today().isoformat(), maps=result_maps,
                npcs=sorted(npcs_out.values(), key=lambda n: n["name"].lower()), quests=quests, unused=unused)
    return data


def map_entries(faq, M, all_maps, arrivals, npcs, house_map):
    stem, inside = M["stem"], M["inside"]
    W = Words(faq, M)
    entries, counters = [], {}

    def new(cat, prefix, **kw):
        counters[prefix] = counters.get(prefix, 0) + 1
        e = dict(id=f"{prefix}{counters[prefix]}", cat=cat, **kw)
        entries.append(e)
        return e

    ev = M["ev"]
    # sort the events: buildings, chests, doors, exits, everything else
    plain_house, plain_chest, plain_door, plain_exit, scripted = {}, {}, {}, {}, {}
    for eid, ops in sorted(ev.items()):
        kinds = {o["op"] for o in ops} - {"Hint", "MazeInfo", "Exit", "PlaySound", "Nop14", "Nop1B", "Nop1C"}
        if not kinds:
            continue
        if kinds == {"EnterHouse"}:
            plain_house[eid] = ops
        elif kinds == {"OpenChest"}:
            plain_chest[eid] = ops
        elif kinds <= {"MoveToMap", "EnterHouse"} and any(faq.map_name(o.get("map", ""), stem) != stem
                                                           for o in ops if o["op"] == "MoveToMap"):
            plain_exit[eid] = ops
        elif kinds == {"SetDoorState"}:
            carriers = M["carriers"].get(eid, [])
            far = False
            for o in ops:
                p = M["doorpos"].get(o.get("door"))
                for c in carriers:
                    if p and (abs(p[0] - c["pos"][0]) > 700 or abs(p[1] - c["pos"][1]) > 700):
                        far = True
            hint = next((o.get("str_text", "") for o in ops if o["op"] == "Hint"), "")
            if far or not carriers or (hint and hint.lower() not in ("door", "gate", "doors", "cell door", "portcullis")):
                scripted[eid] = ops
            else:
                plain_door[eid] = ops
        else:
            scripted[eid] = ops

    # buildings, and the people who live in them
    by_house = {}
    for eid, ops in plain_house.items():
        for o in ops:
            if o["op"] == "EnterHouse":
                by_house.setdefault(o["house"], []).append(eid)
    for eid, ops in scripted.items():
        for o in ops:
            if o["op"] == "EnterHouse":
                by_house.setdefault(o["house"], [])
    for hid in sorted(by_house, key=lambda h: (faq.houses.get(h, {}).get("kind", "").startswith("House"), h)):
        h = faq.houses.get(hid, dict(name=f"house {hid}", kind="", owner="", title="", open=0, close=0, routes=[]))
        if h["kind"] in ("Dungeon Ent", "Temple Ent") and not by_house[hid]:
            continue
        routes = []
        if h["kind"] in ("Boats", "Stables"):
            for cell in h.get("routes", []):
                hit = re.match(r"^(.*?)\s+([A-E]\d)\s*,(.*)$", cell)
                if hit:
                    parts = [x.strip() for x in hit.group(3).split(",") if x.strip()]
                    days = parts[-1] if parts and parts[-1].isdigit() else ""
                    routes.append(dict(to=hit.group(1).strip(), square=hit.group(2),
                                       map=f"out{hit.group(2).lower()}", days=[x for x in parts if not x.isdigit()],
                                       travel=int(days) if days else None))
        carriers = [c for e in by_house[hid] for c in M["carriers"].get(e, [])]
        if not carriers:
            carriers = [c for e, ops in scripted.items() if any(o["op"] == "EnterHouse" and o["house"] == hid for o in ops)
                        for c in M["carriers"].get(e, [])]
        people = sorted(i for i, n in npcs.items() if faq.npcs[i]["house"] == hid)
        later = sorted(i for i, n in npcs.items() if any(m["house"] == hid for m in n["moves"]))
        e = new("building", "B", name=h["name"], kind=h["kind"], keeper=h.get("owner", ""), title=h.get("title", ""),
                routes=routes,
                hours=[h["open"], h["close"]] if h.get("open") or h.get("close") else None, house=hid,
                people=people, later=[i for i in later if i not in people], spots=spots(carriers), events=by_house[hid])
        for i in people + e["later"]:
            npcs[i]["places"].append(dict(map=stem, entry=e["id"], house=h["name"], later=i in e["later"]))

    # the scripted events: secrets, triggers and traps. Bookkeeping (a timer that only resets
    # variables, a map load that only puts the looks back) is left out of the list.
    shown = [eid for eid, ops in scripted.items()
             if not (describe(faq, M, W, eid, ops)["bookkeeping"] and not M["carriers"].get(eid))]
    ids = {eid: f"S{n + 1}" for n, eid in enumerate(shown)}
    for eid in shown:
        hint = next((o.get("str_text", "") for o in scripted[eid] if o["op"] == "Hint"), "")
        W.event_label[eid] = f"{ids[eid]}" + (f" ({quote(hint)})" if hint else "")
    for eid in shown:
        ops = scripted[eid]
        d = describe(faq, M, W, eid, ops)
        carriers = M["carriers"].get(eid, [])
        starts = faq.entries_of(ops)
        how = trigger_text(carriers, starts, not inside)
        sp = spots(carriers)
        tags = set()
        k = d["kinds"]
        if k & {"trap", "ambush", "curse"}:
            tags.add("trap")
        if k & {"bonus", "cost"}:
            tags.add("bonus")
        if k & {"teleport"}:
            tags.add("teleport")
        if k & {"quest", "npc", "note"}:
            tags.add("quest")
        if k & {"door", "walls"}:
            tags.add("switch")
        if any(c["kind"] == "face" and c["attr"] & (F_TOUCH | F_INVISIBLE) for c in carriers) and not starts == [(0, "use")] or \
                any(c["kind"] == "face" and c["attr"] & F_TOUCH for c in carriers):
            tags.add("hidden")
        if any(o["op"] in ("Question",) for o in ops):
            tags.add("riddle")
        if any(o.get("var") == "Skill26" for o in ops):
            tags.add("secret")
        if not d["hint"] and carriers and k & {"door", "walls", "teleport"}:
            tags.add("secret")
        if not carriers and not any(t != "use" for _, t in starts):
            tags.add("unplaced")
        if not tags:
            tags.add("other")
        cat = "trap" if "trap" in tags else "secret"
        qbits = sorted({o["value"] for o in ops if o.get("var") == "QBit"})
        e = dict(cat=cat, name=d["hint"] or (carriers[0]["what"].capitalize() if carriers and carriers[0]["kind"] == "decoration" else ""),
                event=eid, how=how, tags=sorted(tags), outcomes=d["outcomes"], spots=sp,
                links=[dict(kind=k_, to=[round(v) for v in p], label=lab) for k_, p, lab in dedupe_links(d["links"])],
                script=raw_script(ops, faq), qbits=qbits, id=ids[eid])
        entries.append(e)
        # people found through this event
        for o in ops:
            if o.get("var") == "NpcHired" and o["op"] in ("Set", "Add") and o.get("value") in npcs:
                npcs[o["value"]]["places"].append(dict(map=stem, entry=e["id"], joins=True))
            if o["op"] == "SpeakNPC" and o.get("npc") in npcs:
                npcs[o["npc"]]["places"].append(dict(map=stem, entry=e["id"], speaks=True))

    # chests
    chest_events = {}
    for eid, ops in list(plain_chest.items()) + list(scripted.items()):
        for o in ops:
            if o["op"] == "OpenChest":
                chest_events.setdefault(o["chest"], []).append(eid)
    for n, c in enumerate(M["dl"].chests):
        evs = chest_events.get(n, [])
        if not evs and not c["items"]:
            continue
        carriers = [x for e in evs for x in M["carriers"].get(e, [])]
        items = []
        for it in c["items"]:
            if it["id"] > 0:
                items.append(faq.items.get(it["id"], f"item {it['id']}"))
            else:
                items.append(f"random item (treasure level {-it['id']})")
        hint = next((o.get("str_text", "") for e in evs for o in ev[e] if o["op"] == "Hint" and o.get("str_text")), "")
        new("chest", "C", name=hint or "Chest", chest=n, kind=faq.chest_kinds[c["type"]] if c["type"] < len(faq.chest_kinds) else "",
            items=items, spots=spots(carriers), via=[ids[e] for e in evs if e in ids], hidden=not carriers)

    # doors that are just doors
    if plain_door:
        all_spots = [s for e in plain_door for s in spots(M["carriers"].get(e, []))]
        new("door", "D", name=plural(len(plain_door), "ordinary door"), spots=all_spots,
            events=sorted(plain_door))

    # ways out: to other maps, and the edges of the outdoors
    for eid, ops in plain_exit.items():
        o = next(o for o in ops if o["op"] == "MoveToMap")
        t = faq.map_name(o.get("map", ""), stem)
        via = faq.houses.get(o.get("house"), {}).get("name") if o.get("house") else ""
        locked = None
        new("exit", "E", name=f"To {faq.title(t)}", target=t, via=via or "", spots=spots(M["carriers"].get(eid, [])),
            locked=locked, event=eid)
    for e in entries:
        if e["cat"] in ("secret", "trap"):
            for out in e["outcomes"]:
                for t in out["does"]:
                    hit = re.search(r"takes the party to (.*?) \[(\w[\w-]*)\]", t)
                    if hit:
                        tgt = hit.group(2).lower()
                        if not any(x["cat"] == "exit" and x.get("target") == tgt and x.get("via_event") == e["id"] for x in entries):
                            new("exit", "E", name=f"To {faq.title(tgt)}", target=tgt, via="", spots=e["spots"],
                                via_event=e["id"])
    neighbors = {}
    if stem.startswith("out") and len(stem) == 5:
        col, row = "abcde".index(stem[3]), int(stem[4])
        for side, dc, dr in (("north", 0, -1), ("south", 0, 1), ("west", -1, 0), ("east", 1, 0)):
            c, r = col + dc, row + dr
            if 0 <= c < 5 and 1 <= r <= 3:
                neighbors[side] = f"out{'abcde'[c]}{r}"
    arrive = []
    for a in arrivals.get(stem, []):
        src = all_maps.get(a["source"])
        label = next((o.get("str_text", "") for o in src["ev"].get(a["event"], []) if o["op"] == "Hint"), "") if src else ""
        arrive.append(dict(source=a["source"], to=[round(v) for v in a["pos"]], label=label))
    # a map entered from several places, or several times from one, keeps each spot once
    seen, kept = set(), []
    for a in arrive:
        key = (a["source"], a["to"][0] // 256, a["to"][1] // 256)
        if key not in seen:
            seen.add(key)
            kept.append(a)
    for a in kept:
        new("arrival", "A", name=f"Arrive from {faq.title(a['source'])}", source=a["source"], spots=[a["to"]])
    if M["start"]:
        first = stem == NEW_GAME
        new("arrival", "A", name="Party start (new game)" if first else "Default arrival point",
            newgame=first, spots=[[round(v) for v in M["start"]]])

    # creatures: the ones placed by name, peasants, and the spawn points
    named = {}
    peasants = []
    for a in M["dl"].actors:
        if a["name"].strip().lower() == "peasant":
            peasants.append([a["pos"][0], a["pos"][1], a["pos"][2]])
        else:
            named.setdefault(a["name"].strip(), []).append(list(a["pos"]))
    for name, ps in named.items():
        new("creature", "M", name=name, spots=spots([dict(pos=p) for p in ps]))
    if peasants:
        new("creature", "M", name=plural(len(peasants), "peasant"), peasant=True, spots=[list(p) for p in peasants])
    spawn_groups = {}
    for s in M["m"].spawns:
        if s.type == 3 and 1 <= s.index <= 12:
            slot = (s.index - 1) % 3
            tier = None if s.index <= 3 else (s.index - 4) // 3
            spawn_groups.setdefault((slot, tier), []).append(list(s.pos))
    for (slot, tier), ps in sorted(spawn_groups.items(), key=lambda kv: (kv[0][0], -1 if kv[0][1] is None else kv[0][1])):
        info = M["slots"][slot] if slot < len(M["slots"]) else None
        if not info:
            continue
        name = " / ".join(info["names"]) if tier is None else info["names"][tier]
        new("spawn", "N", name=name, tier=tier, slot=slot + 1, count=info["count"] if tier is None else "1",
            spots=[list(p) for p in ps])
    items_ground = {}
    for o in M["dl"].objects:
        if o.get("item"):
            items_ground.setdefault(faq.items.get(o["item"]["id"], f"item {o['item']['id']}"), []).append(list(o["pos"]))
    for name, ps in sorted(items_ground.items()):
        new("item", "I", name=name, spots=[list(p) for p in ps])

    for e in entries:
        e["spots"] = [[round(v) for v in p] for p in e.get("spots", [])]
    out = dict(stem=stem, title=M["title"], kind=M["kind"], code=M["code"], file=M["file"], bounds=M["bounds"],
               stats=M.get("stats"), slots=M["slots"], neighbors=neighbors, entries=entries,
               image=f"maps/{stem}.png" if not inside else None, geometry=f"maps/{stem}.js" if inside else None)
    return out


def dedupe_links(links):
    seen, out = set(), []
    for k, p, lab in links:
        key = (k, round(p[0] / 64), round(p[1] / 64))
        if key not in seen:
            seen.add(key)
            out.append((k, p, lab))
    return out


def geometry(faq, stem):
    """Indoor maps: the wall lines the game's own map draws, as [x1, y1, x2, y2, z]."""
    inside, m, dl = faq.load(stem)
    lines = {}
    wall = lambda f: 0 <= f < len(m.faces) and m.faces[f].type in (1, 2)
    for v1, v2, f1, f2, z, _flags in m.outlines:
        a, b = m.vertices[v1][:2], m.vertices[v2][:2]
        if a != b and (wall(f1) or wall(f2)):
            lines.setdefault((min(a, b), max(a, b)), z)
    # the floors, to shade the rooms: their outline in the plane, and their height
    floors = []
    for f in m.faces:
        if f.normal[2] > 40000 and not f.attributes & 0x1 and len(f.verts) >= 3:
            pts = [m.vertices[i] for i in f.verts]
            floors.append([round(sum(p[2] for p in pts) / len(pts))] + [c for p in pts for c in p[:2]])
    return dict(lines=[[*a, *b, z] for (a, b), z in lines.items()], floors=floors)


def main():
    a = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    a.add_argument("--game", type=Path, default=Path("game"))
    a.add_argument("--ex", type=Path, default=Path("extracted"))
    a.add_argument("--out", type=Path, default=Path("docs/faq/data"))
    o = a.parse_args()
    faq = Faq(o.game, o.ex)
    data = build_all(faq, o.out)
    tmp = o.out.with_name(o.out.name + ".new")
    shutil.rmtree(tmp, ignore_errors=True)
    (tmp / "maps").mkdir(parents=True)
    (tmp / "faces").mkdir()
    for mm in data["maps"]:
        if mm["image"]:
            src = o.ex / "images" / "icons" / f"{mm['stem']}.png"
            if src.exists():
                Image.open(src).convert("RGB").save(tmp / mm["image"])
            else:
                mm["image"] = None
        else:
            g = geometry(faq, mm["stem"])
            (tmp / mm["geometry"]).write_text(f"FAQ.geometry({json.dumps(mm['stem'])},{json.dumps(g, separators=(',', ':'))});\n")
    pics = {n["pic"] for n in data["npcs"] if n["places"]}
    for p in sorted(pics):
        src = o.ex / "images" / "icons" / f"npc{p:03d}.png"
        if src.exists():
            shutil.copyfile(src, tmp / "faces" / f"npc{p:03d}.png")
    (tmp / "faq.js").write_text("window.FAQ_DATA = " + json.dumps(data, separators=(",", ":"), ensure_ascii=False) + ";\n",
                                encoding="utf-8")
    shutil.rmtree(o.out, ignore_errors=True)
    tmp.rename(o.out)
    n = sum(len(m["entries"]) for m in data["maps"])
    print(f"faq: {len(data['maps'])} maps, {n} entries, {sum(1 for x in data['npcs'] if x['places'])} people placed, "
          f"{len(data['quests'])} quests -> {o.out}")


if __name__ == "__main__":
    main()
