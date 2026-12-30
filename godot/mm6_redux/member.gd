extends RefCounted
## A member of the party as MM6.exe keeps one, the member record, and the numbers the game
## works out from it in play: its stats, level, full hit points and spell points, armour
## class, recovery, and the blow and the shot.  The record comes from the build (world.json
## "party"), the tables from MM6.exe (world.json "party_rules").  See docs/FORMATS.md, "The
## member record".
##
## work_out() keeps the member's worst condition and age in it (`worst`, `age`), as the game
## reads them from the record and the clock; the other routines take them from there.
##
## The record holds the member's active spells (`active`) and points at the party's
## (`party_active`), active_spells.gd, which add to the numbers too.
##
## Each routine is the game's, term by term.  Some terms come from what the viewer does not
## keep yet and are 0 here, said where they are: enchanted items and artifacts (0x482e80),
## hired people (0x467f30) and broken items.

const ActiveSpells := preload("res://active_spells.gd")
const OnMember := ActiveSpells.OnMember
const OnParty := ActiveSpells.OnParty

# Stats, by the numbers the game's bonus routines take (0x483800, 0x482e80, 0x483930).
const MIGHT := 0
const INTELLECT := 1
const PERSONALITY := 2
const ENDURANCE := 3
const ACCURACY := 4
const SPEED := 5
const LUCK := 6
const FULL_HP := 7
const FULL_SP := 8
const AC := 9
const LEVEL := 14
const ATTACK := 15
const DAMAGE := 16
const SHOOT := 19
# The active spell of the member that adds its power to each (0x483800).
const RAISED_BY := {MIGHT: OnMember.MIGHT, INTELLECT: OnMember.INTELLECT, PERSONALITY: OnMember.PERSONALITY, ENDURANCE: OnMember.ENDURANCE,
	ACCURACY: OnMember.ACCURACY, SPEED: OnMember.SPEED, LUCK: OnMember.LUCK, AC: OnMember.STONE_SKIN, ATTACK: OnMember.BLESS, SHOOT: OnMember.BLESS,
	DAMAGE: OnMember.HEROISM}
# And the party's that adds its power to each resistance (0x483800), by its name in `r.resistances`.
const PROTECTED_BY := {"Fire": OnParty.FIRE, "Electricity": OnParty.ELECTRICITY, "Cold": OnParty.COLD, "Poison": OnParty.POISON,
	"Magic": OnParty.MAGIC}
const HASTE_SAVES := 25     # points of delay Haste takes off a blow's and a shot's recovery (0x481e26)
const HANDFUL := 5          # describe() names up to this many spells; more it counts by school
const GOOD := 17            # the worst condition (0x482d30) of a member without any (party.gd has their numbers)
## Masteries, the top two bits of a skill byte.
enum Mastery {NORMAL, EXPERT, MASTER}
## Body slots (member + 0x1428 + 4 x slot); 4-15 are the helm, belt, cloak, gauntlets,
## boots, amulet and rings.
enum Slot {OFF_HAND, HAND, BOW, ARMOUR}
## Kinds of item: items.txt's Equip Stat as the parser numbers it (0x449090).
enum Kind {WEAPON, WEAPON2, MISSILE, ARMOUR, SHIELD, HELM, BELT, CLOAK, GAUNTLETS, BOOTS, RING, AMULET, WEAPONW}
## Skill groups: items.txt's Skill Group (group n is skill n - 1 of the record; a club has none).
enum Group {CLUB, STAFF, SWORD, DAGGER, AXE, SPEAR, BOW, MACE, BLASTER, SHIELD, LEATHER, CHAIN, PLATE}
const BLASTERS := [64, 65]  # items: with one in the hand, a shot is worked out as a blow (0x47e82c)
# Skills, by their place in the record.
const FIRE := 12            # the first of the nine schools of magic, Fire ... Dark
const SCHOOLS := 9          # schools of magic, with
const SCHOOL_SPELLS := 11   # spells each: the first of school k (0 Fire ... 8 Dark) is 11k + 1
const BODYBUILDING := 24
const MEDITATION := 25
const PERCEPTION := 26
const BORN_ROLL := 6        # the birth year is the build's less rand() % this (0x483e4d)


## Work out member `m`'s numbers from its record by the game's routines and keep them in
## it: worst and age, full_hp, full_sp, ac, endurance (for death), melee and ranged
## ({attack, dice [count, sides, add], delay, sound}; ranged null without a bow), stun and
## struck (the sounds of being hit).  `worst` is its worst condition by the game's number
## (GOOD for none) and `year` the clock's year.
static func work_out(m: Dictionary, r: Dictionary, worst: int, year: int) -> void:
	m.worst = worst
	m.age = age(m, year)
	m.full_hp = full_hp(m, r)
	m.full_sp = full_sp(m, r)
	m.ac = armour_class(m, r)
	# Death (0x47ff33) adds the base Endurance and what items give it, not the worked-out one.
	m.endurance = int(m.stats[ENDURANCE]) + item_bonus(m, r, ENDURANCE)
	m.melee = {attack = blow_attack(m, r), dice = blow_dice(m, r),
		delay = maxi(int(r.least_blow), recovery(m, r, false)), sound = _swing(m, r)}
	m.ranged = null
	var bow := worn(m, r, Slot.BOW)
	if not bow.is_empty():
		m.ranged = {attack = shot_attack(m, r), dice = [int(bow.mod1[0]), int(bow.mod1[1]), int(bow.mod2)],
			delay = recovery(m, r, true), sound = int(r.shoot_sound)}
	# A blow on the member stuns it for 20 less its Endurance bonus (0x431df7).
	m.stun = int(r.stun) - bonus(r, stat(m, r, ENDURANCE))
	var body := worn(m, r, Slot.ARMOUR)
	m.struck = r.struck[0 if not body.is_empty() and int(body.group) in [Group.CHAIN, Group.PLATE] else 1]


## Member `m`'s age in year `year` (0x482920): the year less its birth year, plus its age
## bonus.
static func age(m: Dictionary, year: int) -> int:
	return year - int(m.born) + int(m.bonus.age)


## Stat `k` as the game works it out (0x47d960 Might, 0x47daa0, 0x47dbe0, 0x47dd20, 0x47de60
## Accuracy, 0x47dfa0 Speed, 0x47e0e0 Luck): the base times its share by age, times its share
## by the worst condition, plus active spells, items and the bonus field.  (Luck also gets 5,
## 20 or 10 from three kinds of hired people, 0x47e0f4.)  `raised` is the viewer's own: what
## Shift+K adds (party.gd, learn()).
static func stat(m: Dictionary, r: Dictionary, k: int) -> int:
	var v := int(m.stats[k]) * age_share(r, k, int(m.age)) / 100
	v = v * int(r.condition_shares[k][int(m.worst)]) / 100
	return v + spell_bonus(m, k) + item_bonus(m, r, k) + int(m.bonus.stats[k]) + int(m.get("raised", 0))


## A stat's share by age, in percent (0x482d80): by the band the age falls in.
static func age_share(r: Dictionary, k: int, years: int) -> int:
	for band in r.age_steps.size():
		if years < int(r.age_steps[band]):
			return int(r.age_shares[k][band])
	return 100


## The bonus a stat's value gives (0x482dc0): the first threshold it reaches, from the top.
static func bonus(r: Dictionary, value: int) -> int:
	for i in r.stat_steps.size():
		if value >= int(r.stat_steps[i]) or int(r.stat_steps[i]) == 0:
			return int(r.stat_bonuses[i])
	return int(r.stat_bonuses[-1])


## The level (0x47d930): base and bonus field, active spells and items.
static func level(m: Dictionary, r: Dictionary) -> int:
	return int(m.level) + int(m.bonus.level) + spell_bonus(m, LEVEL) + item_bonus(m, r, LEVEL)


## Full hit points (0x481ea0): (level + Endurance bonus) times the class's hit points a
## level, plus Bodybuilding, items, the class's base and the bonus field; at least 1.
static func full_hp(m: Dictionary, r: Dictionary) -> int:
	var cls := int(m.cls_number)
	var hp := (level(m, r) + bonus(r, stat(m, r, ENDURANCE))) * int(r.hp_per_level[cls])
	hp += skill_bonus(m, r, FULL_HP) + item_bonus(m, r, FULL_HP) + int(r.hp_base[cls / 3]) + int(m.bonus.hp)
	return maxi(1, hp)


## Full spell points (0x482090): for a class that casts, (level + the bonus of its casting
## stat, a Druid's two together) times the class's spell points a level, plus Meditation,
## items, the class's base and the bonus field; below 1 it is 0.  Knights have none.
static func full_sp(m: Dictionary, r: Dictionary) -> int:
	var cls := int(m.cls_number)
	var stats: Array = r.sp_stats[cls]
	if stats.is_empty():
		return 0
	var sum := level(m, r)
	for k in stats:
		sum += bonus(r, stat(m, r, int(k)))
	var sp := sum * int(r.sp_per_level[cls]) + skill_bonus(m, r, FULL_SP) + item_bonus(m, r, FULL_SP) \
		+ int(r.sp_base[cls / 3]) + int(m.bonus.sp)
	return sp if sp >= 1 else 0


## Armour class (0x482700): the Speed bonus, the armour skills, active spells, items and the
## bonus field; below 1 it is 0.
static func armour_class(m: Dictionary, r: Dictionary) -> int:
	var ac := bonus(r, stat(m, r, SPEED)) + skill_bonus(m, r, AC) + spell_bonus(m, AC) \
		+ item_bonus(m, r, AC) + int(m.bonus.ac)
	return ac if ac >= 1 else 0


## Recovery after a blow or a shot (0x481a80), in the game's points of delay: the weapon's
## (the bow's for a shot; for a blow the hand's, or the off hand's when it is longer; a club's
## with none), the body armour's and the shield's (half at Expert, none at Master), less the
## Speed bonus, the weapon skill's level at Expert for a sword, an axe or a bow, and 25 with
## Haste; at least 0.  (An enchanted weapon of swiftness takes 20 off.)  A blow's recovery is
## then at least 30 (0x42a237).
static func recovery(m: Dictionary, r: Dictionary, ranged: bool) -> int:
	var delays: Array = r.delays
	var off := worn(m, r, Slot.OFF_HAND)
	var weapon := worn(m, r, Slot.BOW if ranged else Slot.HAND)
	var delay := int(delays[Group.CLUB if weapon.is_empty() else int(weapon.group)])
	if not ranged and not off.is_empty() and int(delays[int(off.group)]) > delay:
		weapon = off
		delay = int(delays[int(off.group)])
	var body := worn(m, r, Slot.ARMOUR)
	var armour := 0 if body.is_empty() else _by_mastery(m, int(body.group), int(delays[int(body.group)]))
	var shield := 0
	if not off.is_empty() and int(off.type) == Kind.SHIELD:
		shield = _by_mastery(m, int(off.group), int(delays[int(off.group)]))
	var skilled := 0
	if not weapon.is_empty() and int(weapon.group) in [Group.SWORD, Group.AXE, Group.BOW]:
		var s := _skill(m, int(weapon.group))
		if int(s[1]) >= Mastery.EXPERT:
			skilled = int(s[0])
	var haste := HASTE_SAVES if m.active.has(OnMember.HASTE) else 0
	return maxi(0, delay + armour + shield - bonus(r, stat(m, r, SPEED)) - skilled - haste)


## The attack bonus of a blow (0x47e270): the Accuracy bonus, the weapon skill, active
## spells, the weapons' own bonus and the bonus field.
static func blow_attack(m: Dictionary, r: Dictionary) -> int:
	return bonus(r, stat(m, r, ACCURACY)) + skill_bonus(m, r, ATTACK) + spell_bonus(m, ATTACK) \
		+ item_bonus(m, r, ATTACK) + int(m.bonus.attack)


## The damage of a blow (0x47e410) as dice [count, sides, add]: the hand's weapon's dice,
## one more with a spear and the off hand empty, plus its own bonus (Mod2), the Might bonus,
## the weapon skill at Master for an axe or a spear, at Expert for a mace, active spells and
## the bonus field.  Bare hands roll no dice.  The game rolls at least 1.  (Not here: a
## second weapon in the off hand rolls too, a dagger at Master triples one blow in ten, and
## slaying weapons double it against their kind; nothing puts a second weapon, a Master or
## such an item on a member yet.)
static func blow_dice(m: Dictionary, r: Dictionary) -> Array:
	var add := bonus(r, stat(m, r, MIGHT)) + skill_bonus(m, r, DAMAGE) + spell_bonus(m, DAMAGE) \
		+ int(m.bonus.damage)
	var hand := worn(m, r, Slot.HAND)
	if hand.is_empty():
		return [0, 1, add]
	var count := int(hand.mod1[0])
	if int(hand.group) == Group.SPEAR and worn(m, r, Slot.OFF_HAND).is_empty():
		count += 1
	return [count, int(hand.mod1[1]), int(hand.mod2) + add]


## The attack bonus of a shot (0x47e810): with a blaster in the hand that of a blow; else the
## Accuracy bonus, the bow skill, active spells, the bow's own bonus and the bonus field.
static func shot_attack(m: Dictionary, r: Dictionary) -> int:
	var hand = m.worn.get(str(Slot.HAND))
	if hand != null and int(hand) in BLASTERS:
		return blow_attack(m, r)
	return bonus(r, stat(m, r, ACCURACY)) + skill_bonus(m, r, SHOOT) + spell_bonus(m, SHOOT) \
		+ item_bonus(m, r, SHOOT) + int(m.bonus.shoot)


## What skills add to stat `k` (0x483930).  Hit points: Bodybuilding's level times its
## mastery + 1 times the class's hit points a level; spell points the same with Meditation.
## Armour class: for each item worn, its armour skill's level (a shield's times its mastery
## + 1; a staff and a spear only from Expert).  A blow's attack: the level of the first
## weapon's skill, in slot order.  A blow's damage: the first weapon's skill level, for an
## axe or a spear at Master and a mace from Expert.  A shot: the bow's (or a blaster's)
## skill level.  A blaster's level counts 3 times at Master.  (Hired people add more,
## 0x483946.)
static func skill_bonus(m: Dictionary, r: Dictionary, k: int) -> int:
	var cls := int(m.cls_number)
	match k:
		FULL_HP:
			var s: Array = m.skills[BODYBUILDING]
			return int(r.hp_per_level[cls]) * (int(s[1]) + 1) * int(s[0])
		FULL_SP:
			var s: Array = m.skills[MEDITATION]
			return int(r.sp_per_level[cls]) * (int(s[1]) + 1) * int(s[0])
		AC:
			var sum := 0
			for item in _worn_items(m, r):
				var g := int(item.group)
				if g == Group.CLUB:
					continue
				var s := _skill(m, g)
				if g == Group.SHIELD:
					sum += int(s[0]) * (int(s[1]) + 1)
				elif g in [Group.LEATHER, Group.CHAIN, Group.PLATE] \
						or (g in [Group.STAFF, Group.SPEAR] and int(s[1]) >= Mastery.EXPERT):
					sum += int(s[0])
			return sum
		ATTACK:
			for item in _worn_items(m, r):
				var g := int(item.group)
				if int(item.type) <= Kind.WEAPON2 and g != Group.CLUB and g <= Group.BLASTER and g != Group.BOW:
					return _weapon_level(m, g)
			return 0
		DAMAGE:
			for item in _worn_items(m, r):
				var g := int(item.group)
				if int(item.type) <= Kind.WEAPON2 and g in [Group.AXE, Group.SPEAR, Group.MACE]:
					var s := _skill(m, g)
					var needs := Mastery.EXPERT if g == Group.MACE else Mastery.MASTER
					return int(s[0]) if int(s[1]) >= needs else 0
			return 0
		SHOOT:
			for item in _worn_items(m, r):
				if int(item.group) in [Group.BOW, Group.BLASTER]:
					return _weapon_level(m, int(item.group))
			return 0
	return 0


## What the items worn add to stat `k` (0x482e80).  Armour class: the Mod1 and Mod2 of each
## piece of armour, shield, helm, belt, cloak, gauntlets, boots, ring and amulet.  A blow's
## attack: the Mod2 of the weapons in the hand and the off hand; a shot's: the bow's.
## (Enchantments and artifacts add to the stats, resistances and the rest: items here have
## none.)
static func item_bonus(m: Dictionary, r: Dictionary, k: int) -> int:
	match k:
		AC:
			var sum := 0
			for item in _worn_items(m, r):
				if int(item.type) >= Kind.ARMOUR and int(item.type) <= Kind.AMULET:
					sum += int(item.mod1[0]) + int(item.mod2)
			return sum
		ATTACK:
			var sum := 0
			for slot in [Slot.HAND, Slot.OFF_HAND]:
				var item := worn(m, r, slot)
				if not item.is_empty() and int(item.type) <= Kind.MISSILE:
					sum += int(item.mod2)
			return sum
		SHOOT:
			var bow := worn(m, r, Slot.BOW)
			return 0 if bow.is_empty() else int(bow.mod2)
	return 0


## What active spells add to stat `k` (0x483800): the power of the member's spell that raises
## it.  (A resistance is raised by the party's: resistance().)
static func spell_bonus(m: Dictionary, k: int) -> int:
	return m.active.power(RAISED_BY[k]) if RAISED_BY.has(k) else 0


## Member `m`'s resistance to damage of the kind `by`, by the name combat.gd gives it (0x47f670):
## the base, the bonus and the party's active spell against it; 0 to what nothing resists.
## (Items and hired people add to it too; the viewer keeps neither yet.)
static func resistance(m: Dictionary, r: Dictionary, by: String) -> int:
	for k in r.resistances.size():
		var name := String(r.resistances[k])
		if by != "" and name.to_lower().begins_with(by):
			return int(m.resistances[k]) + int(m.bonus.resistances[k]) + m.party_active.power(PROTECTED_BY[name])
	return 0


## Where member `m` keeps the number that a script changes by the variable `v`, as [what holds
## it, its place in that].  A Current statistic is changed through its bonus (0x440d7e: one
## case for both).
static func _place(m: Dictionary, r: Dictionary, v: String) -> Array:
	match v:
		"BaseLevel":
			return [m, "level"]
		"LevelBonus":
			return [m.bonus, "level"]
		"ACBonus":
			return [m.bonus, "ac"]
		"Age":
			return [m.bonus, "age"]
	var holder: Dictionary = m.bonus if v.ends_with("Bonus") or v.begins_with("Current") else m
	var name := v.trim_prefix("Base").trim_prefix("Current").trim_suffix("Bonus")
	if name.ends_with("Resistance"):
		return [holder.resistances, r.resistances.find(name.trim_suffix("Resistance"))]
	return [holder.stats, r.stats.find(name)]


## What a script's Compare reads of member `m` for the variable `v` (the switch at 0x43fe68):
## hit points, spell points, and armour class, age and a Current statistic as they are worked
## out; a skill's whole byte; else the base or the bonus alone.
static func read(m: Dictionary, r: Dictionary, v: String) -> int:
	match v:
		"HP":
			return int(m.hp)
		"SP":
			return int(m.sp)
		"AC":
			return int(m.ac)
		"Age":
			return int(m.age)
	if v.begins_with("Current"):
		return stat(m, r, r.stats.find(v.trim_prefix("Current")))
	if v.begins_with("Skill"):
		return _skill_byte(m.skills[int(v.trim_prefix("Skill"))])
	var at := _place(m, r, v)
	return int(at[0][at[1]])


## Whether member `m` has skill `k` as a script's CheckSkill asks (0x43c94f): at least at `level`,
## which its mastery does not count towards, as it does in Compare (read()), and with `mastery` itself: 0 asks for
## none, 1 for Expert's bit and 2 for Master's, so a Master does not pass for an Expert.
static func skilled(m: Dictionary, k: int, mastery: int, level: int) -> bool:
	var s: Array = m.skills[k]
	return int(s[0]) >= level and (mastery == Mastery.NORMAL or int(s[1]) == mastery)


## A script's Set (`how` 0), Add (1) or Subtract (-1) of the variable `v` on the record of
## member `m` (the switches at 0x440834, 0x441303 and 0x44212f).  Set keeps the low byte of
## the value and Add stops at 255; Subtract takes the low byte from a level and an armour class
## (0x442541, 0x44254d, 0x442559); the age's bonus takes any (0x440b69).
static func write(m: Dictionary, r: Dictionary, v: String, how: int, value: int) -> void:
	if v.begins_with("Skill"):
		_write_skill(m, int(v.trim_prefix("Skill")), how, value)
		return
	if how < 0 and v in ["BaseLevel", "LevelBonus", "ACBonus"]:
		value &= 0xff
	var at := _place(m, r, v)
	var sum := int(at[0][at[1]]) + how * value
	if v == "Age":
		at[0][at[1]] = value if how == 0 else sum
	else:
		at[0][at[1]] = value & 0xff if how == 0 else mini(sum, 255)


## A script's Set, Add or Subtract of skill `k` works on the record's byte.  Set and Add of a
## value up to 63 do the same (0x440fb9, 0x441db8): the mastery goes, and the value's bits join
## the level's.  Of a higher one Set replaces the level and joins the value's top bits to the
## mastery's (0x440fae), and Add adds it to the level up to 60, so always 60, and keeps the
## mastery (0x441d96).  The authors probably meant a value up to 63 for the level and a higher
## one for the mastery, and swapped the two masks.  Subtract takes the value from the byte
## (0x44291f).
static func _write_skill(m: Dictionary, k: int, how: int, value: int) -> void:
	var byte := _skill_byte(m.skills[k])
	if how < 0:
		byte -= value
	elif value <= 0x3f:
		byte = (byte & 0x3f) | value
	elif how == 0:
		byte = (byte & 0xc0) | value
	else:
		byte = (byte & 0xc0) | mini((byte & 0x3f) + (value & 0xff), 60)
	byte &= 0xff
	# Both mastery bits together, which no script of the game leaves, are kept as Master alone.
	m.skills[k] = [byte & 0x3f, Mastery.MASTER if byte & 0x80 else byte >> 6]


## A skill as the record's byte: the level, with 64 for Expert and 128 for Master.
static func _skill_byte(s: Array) -> int:
	return int(s[0]) + (int(s[1]) << 6)


## The skills that Shift+K gives member `m`: of the schools of magic and Perception, those its
## class can learn (the build's table from MM6.exe, 0x4c2694).
static func taught(m: Dictionary, r: Dictionary) -> Array:
	return (range(FIRE, FIRE + SCHOOLS) + [PERCEPTION]).filter(func(k: int) -> bool:
		return r.can_learn[int(m.cls_number) / 3].has(float(k)))


## Member `m` learns the skills of taught(), each at `skill` with `mastery`, and every spell of
## the schools among them.
static func learn(m: Dictionary, r: Dictionary, skill: int, mastery: int) -> void:
	m.spells = []
	for k in taught(m, r):
		m.skills[k] = [skill, mastery]
		if k != PERCEPTION:
			var school: int = k - FIRE
			m.spells.append_array(range(school * SCHOOL_SPELLS + 1, (school + 1) * SCHOOL_SPELLS + 1))


## The item member `m` wears in body slot `slot`, as party_rules lists it; {} for none.
static func worn(m: Dictionary, r: Dictionary, slot: int) -> Dictionary:
	var n = m.worn.get(str(slot))
	return {} if n == null else r.items.get(str(int(n)), {})


## Every item member `m` wears, in the order of its body slots.
static func _worn_items(m: Dictionary, r: Dictionary) -> Array:
	var out: Array = []
	for slot in 16:
		var item := worn(m, r, slot)
		if not item.is_empty():
			out.append(item)
	return out


## Member `m`'s skill of skill group `g`, [level, mastery].
static func _skill(m: Dictionary, g: int) -> Array:
	return m.skills[g - 1]


## A weapon skill's level as the attack it adds (0x483930): a blaster's 3 times at Master.
static func _weapon_level(m: Dictionary, g: int) -> int:
	var s := _skill(m, g)
	return int(s[0]) * (3 if g == Group.BLASTER and int(s[1]) == Mastery.MASTER else 1)


## An armour's or a shield's delay by the member's mastery of its skill (0x481c10): half at
## Expert, none at Master.
static func _by_mastery(m: Dictionary, g: int, delay: int) -> int:
	var mastery := int(_skill(m, g)[1])
	if mastery == Mastery.MASTER:
		return 0
	return delay / 2 if mastery == Mastery.EXPERT else delay


## The sound of a blow (0x42a353): the hand's weapon's, a club's with bare hands.
static func _swing(m: Dictionary, r: Dictionary) -> int:
	var hand := worn(m, r, Slot.HAND)
	return int(r.swing[Group.CLUB if hand.is_empty() else int(hand.group)])


## The spells member `m` knows, for the party's list: their names, or how many of each school
## if they are more than a HANDFUL.
static func _knows(m: Dictionary, r: Dictionary) -> String:
	if m.spells.is_empty():
		return "no spells"
	if m.spells.size() <= HANDFUL:
		return ", ".join(m.spells.map(func(n) -> String: return String(r.spells.get(str(int(n)), str(n)))))
	var counts: Array = []
	for school in SCHOOLS:
		var known: int = m.spells.filter(func(n) -> bool: return (int(n) - 1) / SCHOOL_SPELLS == school).size()
		if known > 0:
			counts.append("%d %s" % [known, r.skills[FIRE + school]])
	return ", ".join(counts) + " spells"


## Member `m`'s record in lines for the party's list (Shift+Tab): class, level and the
## spells it knows, the worked-out stats, the skills with their mastery, and the numbers it
## fights with.  With more than a HANDFUL of spells, schools of the same skill and mastery
## stand together: "Fire/Air Expert 4".
static func describe(m: Dictionary, r: Dictionary) -> Array:
	var stats: Array = []
	for k in 7:
		stats.append("%s %d" % [r.stats[k], stat(m, r, k)])
	var skills: Array = []
	var before := 0             # the skill before this one that the member has
	for k in m.skills.size():
		var s: Array = m.skills[k]
		if int(s[0]) == 0:
			continue
		var at := " %s %d" % [r.masteries[int(s[1])], int(s[0])]
		if m.spells.size() > HANDFUL and before >= FIRE and k < FIRE + SCHOOLS and m.skills[before] == s:
			skills[-1] = skills[-1].trim_suffix(at) + "/" + r.skills[k] + at
		else:
			skills.append(r.skills[k] + at)
		before = k
	return ["%s, %s, level %d. Knows %s" % [m.name, m.cls, level(m, r), _knows(m, r)],
		", ".join(stats), ", ".join(skills), _fights(m, r)]


## The worked-out numbers member `m` fights with: armour class, the blow and the shot, each with
## its attack, damage and recovery, and what it resists, equal ones together, so that the list
## fits 4:3: "Fire/Cold 20, Magic 10", or "all kinds 40".
static func _fights(m: Dictionary, r: Dictionary) -> String:
	var out := "Armour class %d" % m.ac
	for way in [["blow", m.melee], ["shot", m.ranged]]:
		if way[1] != null:
			var dice: Array = way[1].dice
			out += ", %s %+d for %dd%d%s every %d" % [way[0], way[1].attack, dice[0], dice[1],
				"%+d" % dice[2] if int(dice[2]) != 0 else "", way[1].delay]
	var kinds := {}     # how much -> what is resisted so
	for name: String in r.resistances:
		var points := resistance(m, r, name.to_lower())
		if points != 0:
			kinds[points] = kinds.get(points, []) + [name]
	var resists := kinds.keys().map(func(points: int) -> String:
		return "%s %d" % ["all kinds" if kinds[points].size() == r.resistances.size() else "/".join(kinds[points]), points])
	return out + ("" if resists.is_empty() else ". Resists " + ", ".join(resists))
