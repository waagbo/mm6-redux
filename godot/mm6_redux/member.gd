extends RefCounted
## A member of the party as MM6.exe keeps one, the character record, and the numbers the
## game works out from it in play: its stats, level, full hit points and spell points,
## armour class, recovery, and the blow and the shot.  The record comes from the build
## (world.json "party"), the tables from MM6.exe (world.json "party_rules").  See
## docs/FORMATS.md, "The member record".
##
## Each routine is the game's, term by term.  Some terms come from what the viewer does not
## keep yet and are 0 here, said where they are: active spells (0x483800), enchanted items
## and artifacts (0x482e80), hired people (0x467f30) and broken items.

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
const GOOD := 17            # the worst condition of a member without any (0x482d30)
# Masteries, the top two bits of a skill byte.
const NORMAL := 0
const EXPERT := 1
const MASTER := 2
# Body slots (member + 0x1428 + 4 x slot).
const OFF_HAND := 0
const HAND := 1
const BOW := 2
const ARMOUR := 3
# Kinds of item (items.txt's Equip Stat as the parser numbers it, 0x449090).
const WEAPON := 0
const WEAPON2 := 1
const MISSILE := 2
const SHIELD := 4
# Skill groups (items.txt's Skill Group; skill group n is skill n - 1, 0 is a club).
const STAFF := 1
const SWORD := 2
const DAGGER := 3
const AXE := 4
const SPEAR := 5
const BOW_GROUP := 6
const MACE := 7
const BLASTER := 8
const SHIELD_GROUP := 9
const LEATHER := 10
const CHAIN := 11
const PLATE := 12
const BLASTERS := [64, 65]  # items: with one in the hand, a shot is worked out as a blow (0x47e82c)
# Skills, by their place in the record.
const BODYBUILDING := 24
const MEDITATION := 25
const BORN_ROLL := 6        # the birth year is the build's less rand() % this (0x483e4d)


## Work out member `m`'s numbers from its record by the game's routines and keep them in
## it: full_hp, full_sp, ac, endurance (for death), melee and ranged ({attack, dice [count,
## sides, add], delay, sound}; ranged null without a bow), stun and struck (the sounds of
## being hit).  `worst` is its worst condition by the game's number (GOOD for none) and
## `year` the clock's year.
static func work_out(m: Dictionary, r: Dictionary, worst: int, year: int) -> void:
	var age := int(year) - int(m.born) + int(m.bonus.age)
	m.full_hp = full_hp(m, r, worst, age)
	m.full_sp = full_sp(m, r, worst, age)
	m.ac = armour_class(m, r, worst, age)
	# Death (0x47ff33) adds the base Endurance and what items give it, not the worked-out one.
	m.endurance = int(m.stats[ENDURANCE]) + item_bonus(m, r, ENDURANCE)
	m.melee = {attack = blow_attack(m, r, worst, age), dice = blow_dice(m, r, worst, age),
		delay = maxi(int(r.least_blow), recovery(m, r, worst, age, false)), sound = _swing(m, r)}
	m.ranged = null
	if worn(m, r, BOW).size() > 0:
		var bow: Dictionary = worn(m, r, BOW)
		m.ranged = {attack = shot_attack(m, r, worst, age), dice = [int(bow.mod1[0]), int(bow.mod1[1]), int(bow.mod2)],
			delay = recovery(m, r, worst, age, true), sound = int(r.shoot)}
	# A blow on the member stuns it for 20 less its Endurance bonus (0x431df7).
	m.stun = int(r.stun) - bonus(r, stat(m, r, ENDURANCE, worst, age))
	var body: Dictionary = worn(m, r, ARMOUR)
	m.struck = r.struck[0 if not body.is_empty() and int(body.group) in [CHAIN, PLATE] else 1]


## Stat `k` as the game works it out (0x47d960 Might, 0x47daa0, 0x47dbe0, 0x47dd20, 0x47de60
## Accuracy, 0x47dfa0 Speed, 0x47e0e0 Luck): the base times its share by age, times its share
## by the worst condition, plus active spells, items and the bonus field.  (Luck also gets 5,
## 20 or 10 from three kinds of hired people, 0x47e0f4.)
static func stat(m: Dictionary, r: Dictionary, k: int, worst: int, age: int) -> int:
	var v := int(m.stats[k]) * age_share(r, k, age) / 100
	v = v * int(r.condition_shares[k][worst]) / 100
	return v + spell_bonus(m, k) + item_bonus(m, r, k) + int(m.bonus.stats[k])


## A stat's share by age, in percent (0x482d80): by the band the age falls in.
static func age_share(r: Dictionary, k: int, age: int) -> int:
	for band in r.age_steps.size():
		if age < int(r.age_steps[band]):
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
static func full_hp(m: Dictionary, r: Dictionary, worst: int, age: int) -> int:
	var cls := int(m.cls_number)
	var hp := (level(m, r) + bonus(r, stat(m, r, ENDURANCE, worst, age))) * int(r.hp_per_level[cls])
	hp += skill_bonus(m, r, FULL_HP) + item_bonus(m, r, FULL_HP) + int(r.hp_base[cls / 3]) + int(m.bonus.hp)
	return maxi(1, hp)


## Full spell points (0x482090): for a class that casts, (level + the bonus of its casting
## stat, a Druid's two together) times the class's spell points a level, plus Meditation,
## items, the class's base and the bonus field; below 1 it is 0.  Knights have none.
static func full_sp(m: Dictionary, r: Dictionary, worst: int, age: int) -> int:
	var cls := int(m.cls_number)
	var stats: Array = r.sp_stats[cls]
	if stats.is_empty():
		return 0
	var sum := level(m, r)
	for k in stats:
		sum += bonus(r, stat(m, r, int(k), worst, age))
	var sp := sum * int(r.sp_per_level[cls]) + skill_bonus(m, r, FULL_SP) + item_bonus(m, r, FULL_SP) \
		+ int(r.sp_base[cls / 3]) + int(m.bonus.sp)
	return sp if sp >= 1 else 0


## Armour class (0x482700): the Speed bonus, the armour skills, active spells, items and the
## bonus field; below 1 it is 0.
static func armour_class(m: Dictionary, r: Dictionary, worst: int, age: int) -> int:
	var ac := bonus(r, stat(m, r, SPEED, worst, age)) + skill_bonus(m, r, AC) + spell_bonus(m, AC) \
		+ item_bonus(m, r, AC) + int(m.bonus.ac)
	return ac if ac >= 1 else 0


## Recovery after a blow or a shot (0x481a80), in the game's points of delay: the weapon's
## (the bow's for a shot; for a blow the hand's, or the off hand's when it is longer; a club's
## with none), the body armour's and the shield's (half at Expert, none at Master), less the
## Speed bonus and the weapon skill's level at Expert for a sword, an axe or a bow; at least
## 0.  (Haste takes 25 off and a weapon of swiftness 20: active spells and enchantments.)  A
## blow's recovery is then at least 30 (0x42a237).
static func recovery(m: Dictionary, r: Dictionary, worst: int, age: int, ranged: bool) -> int:
	var delays: Array = r.delays
	var weapon := {}
	var delay := int(delays[0])
	if ranged:
		weapon = worn(m, r, BOW)
		if not weapon.is_empty():
			delay = int(delays[int(weapon.group)])
	else:
		weapon = worn(m, r, HAND)
		var last := int(delays[0])
		if not weapon.is_empty():
			last = int(delays[int(weapon.group)])
			delay = last
		var off: Dictionary = worn(m, r, OFF_HAND)
		if not off.is_empty() and int(delays[int(off.group)]) > last:
			weapon = off
			delay = int(delays[int(off.group)])
	var body: Dictionary = worn(m, r, ARMOUR)
	var armour := 0 if body.is_empty() else _by_mastery(m, int(body.group), int(delays[int(body.group)]))
	var off_hand: Dictionary = worn(m, r, OFF_HAND)
	var shield := 0
	if not off_hand.is_empty() and int(off_hand.type) == SHIELD:
		shield = _by_mastery(m, int(off_hand.group), int(delays[int(off_hand.group)]))
	var skilled := 0
	if not weapon.is_empty() and int(weapon.group) in [SWORD, AXE, BOW_GROUP]:
		var s: Array = m.skills[int(weapon.group) - 1]
		if int(s[1]) >= EXPERT:
			skilled = int(s[0])
	return maxi(0, delay + armour + shield - bonus(r, stat(m, r, SPEED, worst, age)) - skilled)


## The attack bonus of a blow (0x47e270): the Accuracy bonus, the weapon skill, active
## spells, the weapons' own bonus and the bonus field.
static func blow_attack(m: Dictionary, r: Dictionary, worst: int, age: int) -> int:
	return bonus(r, stat(m, r, ACCURACY, worst, age)) + skill_bonus(m, r, ATTACK) + spell_bonus(m, ATTACK) \
		+ item_bonus(m, r, ATTACK) + int(m.bonus.attack)


## The damage of a blow (0x47e410) as dice [count, sides, add]: the hand's weapon's dice,
## one more with a spear and the off hand empty, plus its own bonus (Mod2), the Might bonus,
## the weapon skill at Master for an axe or a spear, at Expert for a mace, active spells and
## the bonus field.  Bare hands roll no dice.  The game rolls at least 1.  (Not here: a
## second weapon in the off hand rolls too, a dagger at Master triples one blow in ten, and
## slaying weapons double it against their kind; nothing puts a second weapon, a Master or
## such an item on a member yet.)
static func blow_dice(m: Dictionary, r: Dictionary, worst: int, age: int) -> Array:
	var add := bonus(r, stat(m, r, MIGHT, worst, age)) + skill_bonus(m, r, DAMAGE) + spell_bonus(m, DAMAGE) \
		+ int(m.bonus.damage)
	var hand: Dictionary = worn(m, r, HAND)
	if hand.is_empty():
		return [0, 1, add]
	var count := int(hand.mod1[0])
	if int(hand.group) == SPEAR and worn(m, r, OFF_HAND).is_empty():
		count += 1
	return [count, int(hand.mod1[1]), int(hand.mod2) + add]


## The attack bonus of a shot (0x47e810): with a blaster in the hand that of a blow; else the
## Accuracy bonus, the bow skill, active spells, the bow's own bonus and the bonus field.
static func shot_attack(m: Dictionary, r: Dictionary, worst: int, age: int) -> int:
	var hand = m.worn.get(str(HAND))
	if hand != null and int(hand) in BLASTERS:
		return blow_attack(m, r, worst, age)
	return bonus(r, stat(m, r, ACCURACY, worst, age)) + skill_bonus(m, r, SHOOT) + spell_bonus(m, SHOOT) \
		+ item_bonus(m, r, SHOOT) + int(m.bonus.shoot)


## What skills add to stat `k` (0x483930).  Hit points: Bodybuilding's level times its
## mastery + 1 times the class's hit points a level; spell points the same with Meditation.
## Armour class: for each item worn, its armour skill's level (a shield's times its mastery
## + 1; a staff and a spear only from Expert).  A blow's attack: the level of the first
## weapon's skill, in slot order (a blaster's times 3 at Master).  A blow's damage: the
## first weapon's skill level, for an axe or a spear at Master and a mace from Expert.  A
## shot: the bow's (or a blaster's) skill level.  (Hired people add more, 0x483946.)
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
				if g < STAFF or g > PLATE:
					continue
				var s: Array = m.skills[g - 1]
				if g == SHIELD_GROUP:
					sum += int(s[0]) * (int(s[1]) + 1)
				elif g in [LEATHER, CHAIN, PLATE] or (g in [STAFF, SPEAR] and int(s[1]) >= EXPERT):
					sum += int(s[0])
			return sum
		ATTACK:
			for item in _worn_items(m, r):
				var g := int(item.group)
				if int(item.type) > WEAPON2 or g < STAFF or g > BLASTER or g == BOW_GROUP:
					continue
				var s: Array = m.skills[g - 1]
				return int(s[0]) * (3 if int(s[1]) == MASTER else 1) if g == BLASTER else int(s[0])
			return 0
		DAMAGE:
			for item in _worn_items(m, r):
				var g := int(item.group)
				if int(item.type) > WEAPON2 or not g in [AXE, SPEAR, MACE]:
					continue
				var s: Array = m.skills[g - 1]
				var needs := EXPERT if g == MACE else MASTER
				return int(s[0]) if int(s[1]) >= needs else 0
			return 0
		SHOOT:
			for item in _worn_items(m, r):
				var g := int(item.group)
				if g == BOW_GROUP:
					return int(m.skills[g - 1][0])
				if g == BLASTER:
					var s: Array = m.skills[g - 1]
					return int(s[0]) * (3 if int(s[1]) == MASTER else 1)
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
				if int(item.type) >= 3 and int(item.type) <= 11:
					sum += int(item.mod1[0]) + int(item.mod2)
			return sum
		ATTACK:
			var sum := 0
			for slot in [HAND, OFF_HAND]:
				var item: Dictionary = worn(m, r, slot)
				if not item.is_empty() and int(item.type) <= MISSILE:
					sum += int(item.mod2)
			return sum
		SHOOT:
			var bow: Dictionary = worn(m, r, BOW)
			return 0 if bow.is_empty() else int(bow.mod2)
	return 0


## What active spells add to stat `k` (0x483800): the power of the member's or the party's
## spell that raises it.  The viewer keeps no active spells yet.
static func spell_bonus(_m: Dictionary, _k: int) -> int:
	return 0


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


## An armour's or a shield's delay by the member's mastery of its skill (0x481c10): half at
## Expert, none at Master.
static func _by_mastery(m: Dictionary, group: int, delay: int) -> int:
	var mastery := int(m.skills[group - 1][1])
	if mastery == MASTER:
		return 0
	return delay / 2 if mastery == EXPERT else delay


## The sound of a blow (0x42a353): the hand's weapon's, a club's with bare hands.
static func _swing(m: Dictionary, r: Dictionary) -> int:
	var hand: Dictionary = worn(m, r, HAND)
	return int(r.swing[0 if hand.is_empty() else int(hand.group)])


## Member `m`'s record in lines for the party's list (Shift+Tab): class and level, the
## worked-out stats, the skills with their mastery, and the spells it knows.
static func describe(m: Dictionary, r: Dictionary, worst: int, year: int) -> Array:
	var age := int(year) - int(m.born) + int(m.bonus.age)
	var stats: Array = []
	for k in 7:
		stats.append("%s %d" % [r.stats[k], stat(m, r, k, worst, age)])
	var skills: Array = []
	for k in m.skills.size():
		var s: Array = m.skills[k]
		if int(s[0]) > 0:
			skills.append("%s %s %d" % [r.skills[k], r.masteries[int(s[1])], int(s[0])])
	var spells: Array = m.spells.map(func(n) -> String: return String(r.spells.get(str(int(n)), str(n))))
	return ["%s, %s, level %d" % [m.name, m.cls, level(m, r)], "  " + ", ".join(stats),
		"  " + ", ".join(skills), "  Knows " + (", ".join(spells) if not spells.is_empty() else "no spells")]
