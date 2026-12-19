"""Event scripts (.EVT) and their string tables (.STR).

Record: u8 size, u16 event, u8 step, u8 opcode, args. Interpreter dispatch: MM6.exe 0x43c948
(opcode - 1 indexes the table at 0x43e3c8). Variables: compare switch at 0x43fe68.
"""
import struct

Z = "z"  # trailing zero-terminated string
OPS = {
    0x01: ("Exit", "B", "_"),
    0x02: ("EnterHouse", "I", "house"),
    0x03: ("PlaySound", "Iii", "sound x y"),
    0x04: ("Hint", "B", "str"),
    0x05: ("MazeInfo", "B", "str"),
    0x06: ("MoveToMap", "6iBB" + Z, "x y z yaw pitch speedZ house icon map"),
    0x07: ("OpenChest", "B", "chest"),
    0x08: ("FaceExpression", "BB", "who expression"),
    0x09: ("DamagePlayer", "BBi", "who damageType amount"),
    0x0A: ("SetSnow", "BB", "effect on"),
    0x0B: ("SetTexture", "I" + Z, "facet texture"),
    0x0C: ("SetTextureOutdoors", "II" + Z, "model facet texture"),
    0x0D: ("SetSprite", "IB" + Z, "decoration visible sprite"),
    0x0E: ("Compare", "BiB", "var value jump"),
    0x0F: ("SetDoorState", "BB", "door state"),
    0x10: ("Add", "Bi", "var value"),
    0x11: ("Subtract", "Bi", "var value"),
    0x12: ("Set", "Bi", "var value"),
    0x13: ("SummonMonsters", "BBBiii", "mapMonster tier count x y z"),
    0x14: ("Nop14", None, ""),
    0x15: ("CastSpell", "BBB6i", "spell mastery skill fromX fromY fromZ toX toY toZ"),
    0x16: ("SpeakNPC", "I", "npc"),
    0x17: ("SetFacetBit", "IIB", "facet bit on"),
    0x18: ("SetFacetBitOutdoors", "IIIB", "model facet bit on"),
    0x19: ("RandomGoTo", "6B", "a b c d e f"),
    0x1A: ("Question", "IIIB", "str answer1 answer2 jump"),
    0x1B: ("Nop1B", None, ""),
    0x1C: ("Nop1C", None, ""),
    0x1D: ("StatusText", "I", "str"),
    0x1E: ("SetMessage", "I", "str"),
    0x1F: ("OnTimer", "6BHH", "yearly monthly weekly hour minute second halfMinutes _"),
    0x20: ("SetLight", "IB", "light on"),
    0x21: ("SimpleMessage", "B", "_"),
    0x22: ("SummonObject", "iiiiiBB", "object x y z speed count randomAngle"),
    0x23: ("ForPlayer", "B", "who"),
    0x24: ("GoTo", "B", "jump"),
    0x25: ("OnLoadMap", "B", "_"),
    0x26: ("OnRefillTimer", "6BHH", "yearly monthly weekly hour minute second halfMinutes _"),
    0x27: ("SetNPCTopic", "IBI", "npc index target"),
    0x28: ("MoveNPC", "II", "npc house"),
    0x29: ("GiveItem", "BBI", "strength type item"),
    0x2A: ("ChangeEvent", "I", "target"),
    0x2B: ("CheckSkill", "BBiB", "skill mastery level jump"),
}

_STATS = "Might Intellect Personality Endurance Speed Accuracy Luck".split()
_RES = "Fire Electricity Cold Poison Magic".split()
VARS = {1: "Sex", 2: "Class", 3: "HP", 4: "HasFullHP", 5: "SP", 6: "HasFullSP", 7: "AC", 8: "ACBonus",
        9: "BaseLevel", 0xA: "LevelBonus", 0xB: "Age", 0xC: "Award", 0xD: "Experience", 0x10: "QBit", 0x11: "Item",
        0x12: "Hour", 0x13: "DayOfYear", 0x14: "DayOfWeek", 0x15: "Gold", 0x16: "GoldRandom", 0x17: "Food",
        0x18: "FoodRandom", 0x68: "MainCondition", 0xCD: "AutonoteBit", 0xD5: "PlayerBit", 0xD6: "NpcHired",
        0xD7: "Reputation", 0xDE: "Flying", 0xDF: "HasNpcProfession", 0xE0: "CircusPrize", 0xE1: "SkillPoints",
        0xE2: "Month"}
for _i, _s in enumerate(_STATS):
    VARS.update({0x19 + _i: _s + "Bonus", 0x20 + _i: "Base" + _s, 0x27 + _i: "Current" + _s, 0xCE + _i: _s + "AtLeastBase"})
for _i, _s in enumerate(_RES):
    VARS.update({0x2E + _i: _s + "Resistance", 0x33 + _i: _s + "ResistanceBonus"})
VARS.update({0x38 + i: f"Skill{i}" for i in range(31)})
VARS.update({0x57 + i: f"Condition{i}" for i in range(17)})
VARS.update({0x69 + i: f"MapVar{i}" for i in range(100)})
VARS.update({0xD8 + i: f"DayCounter{i + 1}" for i in range(6)})
WHO = {0: "Player1", 1: "Player2", 2: "Player3", 3: "Player4", 4: "Current", 5: "All", 6: "Random"}


def parse_str(data):
    parts = data.split(b"\0")
    if parts and parts[-1] == b"":
        parts.pop()
    return [p.decode("cp1252") for p in parts]


def parse_evt(data):
    """Return (records, obsolete). Leftover development files use a 1-byte event id and/or
    shorter arguments; those are decoded leniently, with odd-sized arguments kept as raw hex."""
    err = None
    for head, strict in (("<HBB", True), ("<BBB", True), ("<HBB", False), ("<BBB", False)):
        try:
            return _parse(data, head, strict), (head, strict) != ("<HBB", True)
        except ValueError as e:
            err = err or e
    raise err


def _parse(data, head, strict):
    hs = struct.calcsize(head)
    out, o = [], 0
    while o < len(data):
        n = data[o]
        rec = data[o + 1 : o + 1 + n]
        if len(rec) != n or n < hs:
            raise ValueError("bad record")
        ev, step, op = struct.unpack_from(head, rec)
        if op not in OPS:
            raise ValueError(f"unknown opcode {op:#x}")
        name, fmt, fields = OPS[op]
        arg, vals = rec[hs:], {}
        if fmt is None:
            vals = {"raw": arg.hex()}
        else:
            z = fmt.endswith(Z)
            st = struct.Struct("<" + fmt.rstrip(Z))
            if len(arg) < st.size or (not z and len(arg) != st.size):
                if strict:
                    raise ValueError(f"{name}: {len(arg)} argument bytes")
                vals = {"raw": arg.hex()}
            else:
                got = list(st.unpack_from(arg))
                if z:
                    got.append(arg[st.size :].split(b"\0")[0].decode("cp1252"))
                vals = dict(zip(fields.split(), got))
                vals.pop("_", None)
        out.append(dict(event=ev, step=step, op=name, **vals))
        o += 1 + n
    return out


def render(recs, strings, names):
    """Readable listing. strings: {index: text}. names: dict of lookup dicts (item, house, npc, quest, award, autonote)."""
    lines, cur = [], None
    q = lambda s: '"' + s.replace("\r", "").replace("\n", " ") + '"'
    # A Hint on a building repeats the low byte of the house id rather than a string index.
    houses = {(r["event"], r["house"] & 0xFF): r["house"] for r in recs if r["op"] == "EnterHouse" and "house" in r}
    for r in recs:
        if r["event"] != cur:
            cur = r["event"]
            lines.append(f"\nevent {cur}")
        a, note = [], ""
        for k, v in r.items():
            if k in ("event", "step", "op"):
                continue
            if k == "str":
                house = houses.get((r["event"], v)) if r["op"] == "Hint" else None
                note = q(names["house"].get(house, "?")) if house else q(strings[v]) if v in strings else "?"
                a.append(str(v))
            elif k == "var":
                a.append(VARS.get(v, f"var{v:#x}"))
            elif k == "who":
                a.append(WHO.get(v, str(v)))
            elif k == "jump":
                a.append(f"-> {v}")
            else:
                a.append(f"{k}={v}")
            kind = {"house": "house", "npc": "npc", "item": "item"}.get(k)
            if kind and v and v in names.get(kind, {}):
                note = (note + " " + q(names[kind][v])).strip()
            if k == "value":
                kind = {0x10: "quest", 0x11: "item", 0xC: "award", 0xCD: "autonote"}.get(r["var"])
                if kind and v in names.get(kind, {}):
                    note = q(names[kind][v])
        lines.append(f"  {r['step']:3d}: {r['op']} {', '.join(a)}" + (f"    ; {note}" if note else ""))
    return "\n".join(lines).lstrip("\n") + "\n"
