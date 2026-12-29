extends RefCounted
## What the spells do (docs/FORMATS.md, "Spells"), behind one call: cast() has a caster cast
## a spell at a target.  What a member's own cast takes, its spell points and its recovery,
## and what refuses it, is settled before that, in member_casts(), which is what the
## Spellbook (spellbook.gd) asks for.  Missiles in flight, and what they do where they
## stop, are the fighting's (combat.gd); it asks here for a spell's damage.  The spells'
## names, costs, recovery, missiles and sounds are the game's (world.json "spells").
##
## Built are the attack spells, those that last on the party or a member until their time is
## up (active_spells.gd), and those that change a creature or raise a dead one
## (creature_states.gd), in the table BUILT; Armageddon goes on in armageddon.gd.  A member who
## chooses another is told so, and keeps its spell points.
##
## Some of those that last are for one member until the caster has the mastery to cast them on
## everyone.  The game then asks which (0x422000): the world stands still while it does, and
## asked() takes the answer.
##
## Not as in the game yet: a cursed member's cast does not fail half the time (0x422c56).

const Member := preload("res://member.gd")

const Party := preload("res://party.gd")
const ActiveSpells := preload("res://active_spells.gd")
const OnMember := ActiveSpells.OnMember
const OnParty := ActiveSpells.OnParty
const OnCreature := ActiveSpells.OnCreature
const Sounds := preload("res://sounds.gd")

# How a spell is cast: one missile at the target, or whoever is there the way the party looks
# or up in an arc straight before it (LOB_UP), a fan of them (_fan), meteors (_meteors), or a
# strike at once at everyone round the party or in view; and Moon Ray (_moon_ray) and
# Armageddon (armageddon.gd), each in its own way.  RAISE is for the nearest body in view.
# ACTIVE sends nothing: it lasts (_give).
enum Cast {MISSILE, AHEAD, LOB, FAN, METEORS, AROUND, IN_VIEW, MOON_RAY, ARMAGEDDON, RAISE, ACTIVE}
const SKILL := -1           # as many dice as the caster has points of skill
const DAY := [5, 21]        # the hours the sun shines for a spell: from the one until the other (0x42333a),
const NIGHT := [21, 5]      # and those the moon does (0x4297b7)
# How strong an active spell is and the minutes it lasts, each [add, each]: `add`, and for each
# point of skill what `each` says by the caster's mastery, Normal, Expert, Master.
const POWERLESS := [0, [0, 0, 0]]
const HOURS := [0, [60, 60, 60]]            # an hour for each point of skill
const FOR_A_FIGHT := [64, [5, 5, 15]]       # what lasts for a fight or two
const BRACING := [5, [1, 1, 1]]             # what Stone Skin, Bless and Heroism add
const RAISING := [10, [2, 3, 3]]            # what the spells that raise a statistic add
const PROTECTING := [0, [1, 2, 3]]          # what the protections add to a resistance
const AN_HOUR := [64, [10, 15, 60]]         # what the Hour of Power leaves lasts, but for its Haste
const STATISTICS := [OnMember.LUCK, OnMember.INTELLECT, OnMember.PERSONALITY, OnMember.ACCURACY, OnMember.SPEED, OnMember.MIGHT, OnMember.ENDURANCE]
const HASTE := {on_member = [OnMember.HASTE], power = POWERLESS, lasts = [64, [1, 1, 3]]}
const FIRST_STARS := 1020        # the stars over the faces for a spell without any of its own: the game's first overlay (0x4361a0)
# The spells that are built, by the game's numbers, with what each does:
#   damage   [add, dice, least, most] (0x47f0a0): `add`, and what each of the dice gives,
#            `least` to `most`, for each creature or missile anew;
#   share    instead of dice, [a, b]: a + b x the skill hundredths of the hit points the
#            creature has left (0x47f37d);
#   cast     Cast.MISSILE if it is not said;
#   sends    how many missiles a fan has by the caster's mastery: Normal, Expert, Master;
#   at_target  its fan spreads about the way to the target, not about the way the party looks;
#   half_up  its missiles start at half of the party's height (0x42322d), not a third;
#   rolls    its missile must roll to hit, as an arrow (0x431867);
#   bursts   its missile hurts everyone near where it stops (0x45d584, 0x45ca3d);
#   shards   its missile hurts nobody, but breaks where it stops into shards, this object,
#            that do the damage (0x45caa6);
#   undead   it is for the UNDEAD alone (0x45cf61), and no resistance helps them (0x4318f3);
#   through  its missile passes through creatures (0x45c984);
#   roams    nothing but a creature stops its missile (0x45cffe, 0x45cc3f): it bounces off
#            walls; the ground lets it through, or if it falls it rolls on the ground;
#   far      its missile also bursts further than combat.gd's RANGE from its start (0x45c70f);
#   outdoors it is refused indoors, with this line (world.json "combat_texts");
#   indoors  and it is refused outdoors with this one;
#   hours    it is only cast in these hours, from the first until the second.
# Of a spell that changes a creature, which creature_states.gd carries out:
#   puts     the state (OnCreature) it leaves the creature in, for as many minutes as `lasts` says;
#   strong   and how strong that is, by the caster's mastery: Normal, Expert, Master;
#   living   it is for all but the UNDEAD;
#   quiet    its explosion only shows on those it takes hold of;
#   stuns    its missile delays the creature's next attack: this much of the table's recovery for
#            each point of skill, by the caster's mastery;
#   kills    its missile kills the creature, in this many of a hundred casts for each point of
#            skill, by the caster's mastery;
#   contains its missile also leaves the creature in any of the states;
#   dispels  it ends every state of a creature;
#   raises   it raises a dead creature with full hit points of at most this for each point of
#            skill, by the caster's mastery.
# Of a spell that lasts, Cast.ACTIVE:
#   gives    what it leaves, each {on_member or on_party, power, lasts}: the places it takes in a
#            member's active spells (OnMember) or in the party's (OnParty), how strong it is and how
#            long it lasts;
#   for_all  the mastery from which it is for everyone; below that it asks for one member
#            (the bytes at 0x42244c).  Without it, it is always for everyone;
#   shows    the overlay it shows on the faces of those it is for, where that is not its own
#            object: 0 for none.
const BUILT := {
	2: {damage = [0, 1, 1, 8], rolls = true},                               # Flame Arrow (0x47f0c3)
	3: {cast = Cast.ACTIVE, gives = [{on_party = [OnParty.FIRE], power = PROTECTING, lasts = HOURS}]},      # Protection from Fire (0x4236e3)
	4: {damage = [0, SKILL, 1, 4]},                                         # Fire Bolt (0x47f0df)
	5: {cast = Cast.ACTIVE, gives = [HASTE], for_all = Member.Mastery.EXPERT},     # Haste (0x42379f)
	6: {damage = [0, SKILL, 1, 6], bursts = true},                          # Fireball (0x47f10a)
	7: {damage = [6, SKILL, 1, 1], cast = Cast.AROUND},                     # Ring of Fire (0x47f131)
	8: {damage = [4, SKILL, 1, 3], cast = Cast.FAN, sends = [3, 5, 7]},     # Fire Blast (0x47f13f; its fan 0x423b4f)
	9: {damage = [8, SKILL, 1, 1], cast = Cast.METEORS, bursts = true, through = true, outdoors = "no_meteors"},     # Meteor Shower (0x47f165; 0x423d39)
	10: {damage = [12, SKILL, 1, 1], cast = Cast.IN_VIEW, indoors = "no_inferno"},         # Inferno (0x47f173; 0x424142)
	11: {damage = [15, SKILL, 1, 15]},                                      # Incinerate (0x47f181)
	13: {damage = [0, 1, 2, 6]},                                            # Static Charge (0x47f1a7)
	14: {cast = Cast.ACTIVE, gives = [{on_party = [OnParty.ELECTRICITY], power = PROTECTING, lasts = HOURS}]},      # Protection from Electricity (0x42439d)
	15: {damage = [2, SKILL, 1, 1], cast = Cast.FAN, sends = [3, 5, 7], at_target = true, roams = true},       # Sparks (0x47f1c0; 0x424467)
	17: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.SHIELD], power = POWERLESS, lasts = FOR_A_FIGHT}], for_all = Member.Mastery.EXPERT},      # Shield (0x42472a)
	18: {damage = [0, SKILL, 1, 8]},                                        # Lightning Bolt (0x47f1ce)
	20: {damage = [10, SKILL, 1, 10]},                                      # Implosion (0x47f1f9)
	22: {damage = [20, SKILL, 1, 1], cast = Cast.METEORS, bursts = true, through = true, outdoors = "no_starburst"}, # Starburst (0x47f36f; 0x424ab3)
	24: {damage = [0, 2, 1, 3]},                                            # Cold Beam (0x47f21f)
	25: {cast = Cast.ACTIVE, gives = [{on_party = [OnParty.COLD], power = PROTECTING, lasts = HOURS}]},      # Protection from Cold (0x424f99)
	26: {damage = [2, SKILL, 1, 2], cast = Cast.FAN, sends = [1, 3, 5], at_target = true},     # Poison Spray (0x47f23f; 0x425063)
	28: {damage = [0, SKILL, 1, 7]},                                        # Ice Bolt (0x47f269)
	30: {damage = [9, SKILL, 0, 8], half_up = true},                        # Acid Burst (0x47f290)
	32: {damage = [12, SKILL, 1, 2], shards = 3092},                        # Ice Blast (0x47f2b4)
	34: {stuns = [2, 4, 4]},                                                # Stun (0x45d91b)
	35: {damage = [0, 1, 3, 8], rolls = true},                              # Magic Arrow (0x47f2de)
	36: {cast = Cast.ACTIVE, gives = [{on_party = [OnParty.MAGIC], power = PROTECTING, lasts = HOURS}]},     # Protection from Magic (0x426087)
	37: {damage = [5, SKILL, 1, 3]},                                        # Deadly Swarm (0x47f2f7)
	38: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.STONE_SKIN], power = BRACING, lasts = FOR_A_FIGHT}], for_all = Member.Mastery.EXPERT},    # Stone Skin (0x426151)
	39: {damage = [0, SKILL, 1, 5], rolls = true, half_up = true},          # Blades (0x47f31d)
	41: {damage = [0, SKILL, 1, 8], cast = Cast.AHEAD, bursts = true, roams = true},       # Rock Blast (0x47f344; 0x426405)
	42: {puts = OnCreature.STONED, lasts = [0, [5, 10, 20]]},               # Turn to Stone (0x423492)
	43: {damage = [20, SKILL, 1, 1], cast = Cast.LOB, bursts = true, far = true, outdoors = "spell_fails"},        # Death Blossom (0x47f36f; 0x426575)
	44: {share = [25, 2]},                                                  # Mass Distortion (0x47f37d)
	45: {damage = [0, 1, 1, 6], rolls = true},                              # Spirit Arrow (0x47f3a4)
	46: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.BLESS], power = BRACING, lasts = FOR_A_FIGHT}], for_all = Member.Mastery.EXPERT},         # Bless (0x4266e4)
	48: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.LUCK], power = RAISING, lasts = HOURS}], for_all = Member.Mastery.MASTER},      # Lucky Day (0x42698d)
	50: {cast = Cast.ACTIVE, gives = [{on_party = [OnParty.GUARDIAN_ANGEL], power = POWERLESS, lasts = HOURS}], shows = 0},      # Guardian Angel (0x426b97)
	51: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.HEROISM], power = BRACING, lasts = FOR_A_FIGHT}], for_all = Member.Mastery.EXPERT},       # Heroism (0x426c21)
	52: {puts = OnCreature.AFRAID, lasts = [0.05, [3, 3, 3]], cast = Cast.IN_VIEW, undead = true},          # Turn Undead (0x426e16): three seconds of the clock more than Mass Fear
	56: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.INTELLECT, OnMember.PERSONALITY], power = RAISING, lasts = HOURS}], for_all = Member.Mastery.MASTER},      # Meditation (0x427359)
	58: {damage = [5, SKILL, 1, 2]},                                        # Mind Blast (0x47f3bb)
	59: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.ACCURACY], power = RAISING, lasts = HOURS}], for_all = Member.Mastery.MASTER},  # Precision (0x4275cd)
	61: {puts = OnCreature.CHARMED, lasts = [0, [3, 6, 12]]},               # Charm (0x423492)
	62: {puts = OnCreature.AFRAID, lasts = [0, [3, 3, 3]], cast = Cast.IN_VIEW, living = true},             # Mass Fear (0x427819)
	63: {puts = OnCreature.FEEBLEMINDED, lasts = [0, [5, 5, 5]]},           # Feeblemind (0x423492)
	65: {damage = [12, SKILL, 1, 12]},                                      # Psychic Shock (0x47f3e5)
	69: {cast = Cast.ACTIVE, gives = [{on_party = [OnParty.POISON], power = PROTECTING, lasts = HOURS}]},    # Protection from Poison (0x427ebb)
	70: {damage = [8, SKILL, 1, 2]},                                        # Harm (0x47f40b)
	73: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.SPEED], power = RAISING, lasts = HOURS}], for_all = Member.Mastery.MASTER},     # Speed (0x428114)
	75: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.MIGHT, OnMember.ENDURANCE], power = RAISING, lasts = HOURS}], for_all = Member.Mastery.MASTER},      # Power (0x4283b8)
	76: {damage = [30, SKILL, 1, 5], half_up = true},                       # Flying Fist (0x47f435)
	80: {dispels = true, cast = Cast.IN_VIEW},                              # Dispel Magic (0x4287fd)
	81: {puts = OnCreature.SLOWED, lasts = [0, [3, 3, 3]]},                 # Slow (0x423492)
	82: {damage = [16, SKILL, 1, 16], undead = true},                       # Destroy Undead (0x47f45b)
	83: {cast = Cast.ACTIVE, gives = [{on_member = STATISTICS, power = [10, [2, 3, 4]], lasts = [0, [120, 180, 240]]}]},     # Day of the Gods (0x428a43)
	84: {damage = [25, SKILL, 1, 1], cast = Cast.IN_VIEW, indoors = "no_prismatic_light"}, # Prismatic Light (0x47f485; 0x428c23)
	85: {cast = Cast.ACTIVE, gives = [{on_member = [OnMember.BLESS, OnMember.HEROISM, OnMember.STONE_SKIN], power = BRACING, lasts = AN_HOUR},       # Hour of Power (0x428da4)
		{on_member = [OnMember.SHIELD], power = POWERLESS, lasts = AN_HOUR}, {on_member = [OnMember.HASTE], power = POWERLESS, lasts = [64, [2, 3, 12]]}]},
	86: {puts = OnCreature.PARALYSED, lasts = [0, [3, 3, 3]]},              # Paralyze (0x423492)
	87: {damage = [20, SKILL, 1, 20], outdoors = "spell_fails", hours = DAY},              # Sun Ray (0x47f493; 0x423323)
	89: {raises = [10, 20, 30], cast = Cast.RAISE},                         # Reanimate (0x429104)
	90: {damage = [25, SKILL, 1, 10], half_up = true, roams = true},        # Toxic Cloud (0x47f4b9)
	91: {puts = OnCreature.CURSED, lasts = [0, [2, 3, 4]], cast = Cast.IN_VIEW, quiet = true},              # Mass Curse (0x42928b)
	92: {damage = [6, SKILL, 1, 6], cast = Cast.FAN, sends = [3, 5, 7], at_target = true, half_up = true},     # Shrapmetal (0x47f4df; 0x429445)
	93: {puts = OnCreature.SHRUNK, lasts = [0, [5, 5, 5]], strong = [2, 3, 4]},            # Shrinking Ray (0x423492; 0x45d7c3)
	94: {cast = Cast.ACTIVE, gives = [{on_party = [OnParty.FIRE, OnParty.COLD, OnParty.ELECTRICITY, OnParty.MAGIC, OnParty.POISON, OnParty.FEATHER_FALL, OnParty.WIZARD_EYE],
		power = [0, [2, 3, 4]], lasts = [240, [60, 60, 60]]}], shows = FIRST_STARS},        # Day of Protection (0x4295fe)
	95: {kills = [3, 4, 5]},                                                # Finger of Death (0x423492; 0x45d60d)
	96: {damage = [0, SKILL, 1, 4], cast = Cast.MOON_RAY, outdoors = "no_moon_ray", hours = NIGHT},        # Moon Ray (0x42988f; 0x4297a1)
	97: {damage = [0, SKILL, 1, 25], bursts = true},                        # Dragon Breath (0x47f52d)
	98: {damage = [50, SKILL, 1, 1], cast = Cast.ARMAGEDDON, outdoors = "no_armageddon"},  # Armageddon (0x401870; 0x4299e1)
	99: {damage = [50, SKILL, 1, 1], bursts = true, contains = true},       # Dark Containment (0x47f55e; 0x45d0fc)
}
const UNDEAD := [24, 31, 51]        # Ghosts, Liches and Skeletons: (a tier's number - 1) / 3
# The spells aimed at a creature, which Ctrl+click may cast (the bytes at 0x421f98).
const AIMED := [2, 4, 6, 7, 8, 9, 10, 11, 13, 15, 18, 20, 22, 24, 26, 28, 30, 32, 34, 35, 37, 39, 41, 42, 43, 44, 45, 58,
	61, 62, 63, 65, 70, 76, 80, 81, 82, 86, 87, 90, 91, 92, 93, 95, 96, 97, 99]
const FREE_HOURS := {7: 12, 8: 0}   # Light and Dark: in the first minute of this hour their spells are free (0x422bfe)
const RING_REACH := [5.12, 10.24, 10.24]    # metres from the party Ring of Fire reaches, by mastery (512 and 1024 units, 0x42398e)
const VIEW_REACH := 40.96           # metres a strike at everyone in view reaches, and Reanimate (4096 units, 0x424142, 0x429148)
const FAN_ANGLE := 2048 * 60 / 360  # a fan of missiles spreads over 60 degrees, in the game's 2048ths of a turn
const LOB_UP := PI / 4.0    # Death Blossom leaves this steeply up (256 of the game's 2048ths of a turn, 0x426575)
const METEORS := [8, 12, 16]        # meteors by the caster's mastery: Normal, Expert, Master (0x423d39)
const METEOR_HIGH := 25.0   # metres above the target the meteors start (2500 units, 0x43ee0d), and
const METEOR_HIGHER := 10.0 # up to this much higher (rand % 1000, 0x43eec6)
const METEOR_SPREAD := 512  # units: each meteor after the first falls at a spot up to this far beside the target (0x43ef8f)
const METEORS_AHEAD := 20.48        # metres (2048 units) before the party they fall with no target (0x423ddd)
const ASKED_DELAY := 300.0 / Party.REAL_TIME    # the least recovery after a spell cast on a chosen member: 300 ticks (0x42c3a7, 0x482c80)
const ASKING := 2.0         # seconds "Select Target" stands in the status bar

var game: Node
var asking := {}            # {member, spell}: who waits to be told whom to cast it on, or {}


func setup(g: Node) -> void:
	game = g


## Spell `spell` of world.json "spells", or {}: {name, short, school (0-8), resistance,
## points and recovery (each at Normal, Expert, Master), object, sound}.
func entry(spell: int) -> Dictionary:
	return game.world.get("spells", {}).get(str(spell), {})


# ---- casting ---------------------------------------------------------------------------------

## The skill of member `m` in `spell`'s school, [level, mastery].
func skill_for(m: Dictionary, spell: int) -> Array:
	return m.skills[Member.FIRE + int(entry(spell).school)]


## What `spell` costs member `m` at its mastery, {points, recovery}, by the game's table
## (0x422be5, 0x422bec); the points are not taken while it is_free().
func cost(m: Dictionary, spell: int) -> Dictionary:
	var s := entry(spell)
	var mastery := int(skill_for(m, spell)[1])
	return {points = int(s.points[mastery]), recovery = float(s.recovery[mastery])}


## True in the one minute of every day in which `spell` takes no spell points: a Dark one the
## minute after midnight, a Light one the minute after noon (0x422bfe).
func is_free(spell: int) -> bool:
	return game.minute() == 0 and FREE_HOURS.get(int(entry(spell).school), -1) == game.hour()


## F, the game's S (0x42b167): the selected member casts its quick spell; with none, or with
## too few spell points for it, the member attacks, as with Q.  The key looks at the table's
## points (0x42b1cd), also while the spell is_free().
func quick_or_attack() -> void:
	var n: int = game.team.selected
	if n == 0:
		return
	var m: Dictionary = game.team.members[n - 1]
	var spell := int(m.quick)
	if spell == 0 or int(m.sp) < cost(m, spell).points:
		game.combat.attack()
	else:
		member_casts(n, spell)


## Ctrl+click on a living creature (0x420b2d): the selected member casts its quick spell at
## it, if that is one of the spells AIMED at a creature; it never attacks.  `at` as for
## combat.gd's picked().
func quick_at(at = null) -> void:
	var n: int = game.team.selected
	if n > 0 and AIMED.has(int(game.team.members[n - 1].quick)):
		member_casts(n, int(game.team.members[n - 1].quick), at)


## Member `n` casts `spell` (0x422580) at the creature aimed at (`at` as for combat.gd's
## picked()) or else the nearest one in view that is not peaceful.  One who cannot act yet does
## not.  At its mastery of the spell's school the spell costs spell points, unless it is_free(),
## and recovery (0x422be5, 0x422bec); with too few points nothing is cast, and the status bar
## says so (0x422c37).  The recovery is the table's as it stands: Speed does not shorten it
## (0x425ce9), and only Dispel Magic's is less, by the points of skill (0x4287fd).  A spell for one
## member first asks for that one, and nothing is spent until it is named (asked()).  True if it
## was cast.
func member_casts(n: int, spell: int, at = null) -> bool:
	var team: RefCounted = game.team
	var s := entry(spell)
	if s.is_empty() or not team.is_ready(n):
		return false
	stop_asking()       # a new cast takes the place of one that waits for its member (0x422124)
	if not BUILT.has(spell):
		game.say("%s is not part of the viewer yet." % s.name, game.combat.SAID)
		return false
	if _is_for_one(n, spell):
		_ask(n, spell)
		return false
	return _spend(n, spell, {}, at)


## Member `n` pays for `spell` and casts it: the rest of member_casts().  `more` joins what
## cast() is told of the caster: {on} for a spell cast on a chosen member, whose recovery is
## then at least ASKED_DELAY, with too few spell points too.  Reanimate with nobody dead in view
## takes the points and nothing else (0x4297cc).
func _spend(n: int, spell: int, more := {}, at = null) -> bool:
	var team: RefCounted = game.team
	var m: Dictionary = team.members[n - 1]
	var skill := skill_for(m, spell)
	var takes := cost(m, spell)
	if does(spell, "dispels"):
		takes.recovery = maxf(takes.recovery - int(skill[0]), 0.0)
	if more.has("on"):
		takes.recovery = maxf(takes.recovery, ASKED_DELAY)
		team.recover(n, ASKED_DELAY)
	if is_free(spell):
		takes.points = 0
	if int(m.sp) < takes.points:
		game.say(_text("too_few"), game.combat.SAID)
		return false
	var refused := _refusal(m, spell)
	if refused != "":
		game.say(_text(refused), game.combat.SAID)
		game.sound(Sounds.SPELL_FAILS)
		return false
	m.sp = int(m.sp) - takes.points
	var raises: bool = BUILT[spell].get("cast") == Cast.RAISE
	var target: RefCounted = game.combat.nearest_body(VIEW_REACH) if raises else game.combat.picked(at, true)
	if raises and target == null:
		game.say(_text("no_target"), game.combat.SAID)
		game.sound(Sounds.SPELL_FAILS)
		return false
	team.recover(n, takes.recovery)
	cast({member = n, skill = int(skill[0]), mastery = int(skill[1])}.merged(more), spell, target)
	return true


# ---- a spell for one member ----------------------------------------------------------------------

## `spell` is for one member as member `n` casts it, not for everyone.
func _is_for_one(n: int, spell: int) -> bool:
	return int(skill_for(game.team.members[n - 1], spell)[1]) < int(BUILT[spell].get("for_all", Member.Mastery.NORMAL))


## Ask whom member `n` is to cast `spell` on (0x422000): "Select Target" in the status bar, and
## the world and its clock stand still (0x4194b1) until a face or its key is chosen, or Esc.
func _ask(n: int, spell: int) -> void:
	asking = {member = n, spell = spell}
	game.hold_world(true)
	game.point_at_faces(true)
	game.say(_text("select_target"), ASKING)


func is_asking() -> bool:
	return not asking.is_empty()


## Nobody is asked any more, and nothing is spent: Esc (0x42be55), or the party is elsewhere.
func stop_asking() -> void:
	if not is_asking():
		return
	asking = {}
	game.hold_world(false)
	game.point_at_faces(false)


## Member `on` (1-4) is the one asked for, able to act or not: the spell is cast on it
## (0x42c3a7).
func asked(on: int) -> void:
	if not is_asking() or on < 1 or on > game.team.members.size():
		return
	var who := asking
	stop_asking()
	_spend(who.member, who.spell, {on = on})


## The line of "combat_texts" with which the game refuses member `m`'s `spell` here and now,
## or "": some are only cast outdoors or indoors, or at some hours, and Armageddon only
## when none shakes the ground and one, two or three times a day by the member's mastery
## (0x429a00).  The line comes with the sound of a spell that fails, and nothing is spent
## (0x4297cc).
func _refusal(m: Dictionary, spell: int) -> String:
	var rule: Dictionary = BUILT[spell]
	if game.level.inside and rule.has("outdoors"):
		return rule.outdoors
	if not game.level.inside and rule.has("indoors"):
		return rule.indoors
	if rule.has("hours") and not _is_between(rule.hours, game.hour()):
		return "spell_fails"
	if rule.get("cast") == Cast.ARMAGEDDON and (game.combat.armageddon.is_on() or int(m.armageddons) > int(skill_for(m, spell)[1])):
		return "spell_fails"
	return ""


## True if `hour` is from `hours`[0] until `hours`[1], over midnight if the second is less.
static func _is_between(hours: Array, hour: int) -> bool:
	return (hour >= hours[0] and hour < hours[1]) if hours[0] < hours[1] else (hour >= hours[0] or hour < hours[1])


## `caster`, {member (1-4), skill, mastery (Member.Mastery)}, casts `spell` at creature
## `target`, or with null straight ahead (some never look at the target: Cast): its missile
## flies, its meteors fall, it strikes everyone it reaches at once, or the ground begins to
## shake, and its sound plays (0x43f99c), whether or not anyone is there to be hurt; only a
## Reanimate that raises nobody makes none (0x429b63).  A spell that lasts is for everyone, or
## for member `caster.on` if it is named.
func cast(caster: Dictionary, spell: int, target: RefCounted) -> void:
	var s := entry(spell)
	var combat: Node = game.combat
	if not BUILT.has(spell) or s.is_empty() or game.level.herd == null:
		return
	var what := caster.duplicate()
	what.spell = spell
	var from: Vector3 = combat.party_shoots_from(0.5 if does(spell, "half_up") else combat.SHOT_HIGH)
	match int(BUILT[spell].get("cast", Cast.MISSILE)):
		Cast.METEORS:
			_meteors(int(s.object), target.place if target != null else _ahead(), what)
		Cast.AHEAD:
			combat.launch(int(s.object), from, from + _look(), what)
		Cast.LOB:
			combat.launch(int(s.object), from, from + Basis(Vector3.UP, game.player.global_rotation.y) * Vector3(0.0, sin(LOB_UP), -cos(LOB_UP)), what)
		Cast.FAN:
			_fan(int(s.object), from, game.level.herd.middle(target) - from if target != null and does(spell, "at_target") else _look(), what)
		Cast.AROUND:
			combat.strike(combat.around(RING_REACH[int(what.mastery)]), int(s.object), what)
		Cast.IN_VIEW:
			(combat.creature_states if changes(spell) else combat).strike(combat.in_view(VIEW_REACH), int(s.object), what)
		Cast.MOON_RAY:
			_moon_ray(int(s.object), what)
		Cast.ARMAGEDDON:
			game.team.members[int(what.member) - 1].armageddons += 1
			combat.armageddon.start(int(what.skill))
		Cast.RAISE:
			if target == null or not combat.creature_states.raise(target, int(s.object), what):
				return
		Cast.ACTIVE:
			_give(what)
		_:
			combat.launch(int(s.object), from, game.level.herd.middle(target) if target != null else combat.straight_ahead(), what)
	game.sound(int(s.sound))


## Where a Meteor Shower or a Starburst at nobody falls (0x423ddd): METEORS_AHEAD before the party, whichever
## way it looks up or down, at the height of its feet.
func _ahead() -> Vector3:
	return game.player.global_position - Basis(Vector3.UP, game.player.global_rotation.y).z * METEORS_AHEAD


## The way the party looks, up and down included.
func _look() -> Vector3:
	return -game.player.camera.global_transform.basis.z


## A fan of missiles from `from`: as many as the caster's mastery sends, spread evenly over
## 60 degrees about `ahead`, all as far up or down as it (0x423b4f, 0x424467).
func _fan(object: int, from: Vector3, ahead: Vector3, what: Dictionary) -> void:
	var count := int(BUILT[what.spell].sends[int(what.mastery)])
	for k in count:
		var turn := k * (FAN_ANGLE / (count - 1)) - FAN_ANGLE / 2 if count > 1 else 0
		game.combat.launch(object, from, from + ahead.rotated(Vector3.UP, turn * TAU / 2048.0), what.duplicate())


## Meteor Shower (0x423d39) and Starburst (0x424ab3): by the caster's mastery 8, 12 or 16
## meteors or stars, all from 25 to 35 m straight above the target, the first falling at the
## target and each of the others at a spot up to 5.12 m beside it.  They fall on their way
## (they have no no-gravity flag) and burst where they land.
func _meteors(object: int, target: Vector3, what: Dictionary) -> void:
	var rng: RandomNumberGenerator = game.combat.rng
	var beside := Vector3.ZERO
	for k in METEORS[int(what.mastery)]:
		var from := target + Vector3(0.0, METEOR_HIGH + METEOR_HIGHER * float(rng.randi() % 1000) / 1000.0, 0.0)
		game.combat.launch(object, from, target + beside, what.duplicate())
		beside = Vector3(float(rng.randi() % (2 * METEOR_SPREAD) - METEOR_SPREAD), 0.0,
			float(rng.randi() % (2 * METEOR_SPREAD) - METEOR_SPREAD)) / 100.0


## Moon Ray (0x4297a1): it rolls its damage once.  Everyone in view loses that many hit
## points, and every member gets as many (party.gd, heal()).
func _moon_ray(object: int, what: Dictionary) -> void:
	var points := damage(what.spell, int(what.skill), 0)
	game.combat.drain(game.combat.in_view(VIEW_REACH), object, points)
	for n in range(1, game.team.members.size() + 1):
		game.team.heal(n, points)


## A spell that lasts begins, on the party or on each member it is for, and shows its stars on
## their faces.  A Weak member gets no Haste (0x42379f), but the stars.
func _give(what: Dictionary) -> void:
	var team: RefCounted = game.team
	var rule: Dictionary = BUILT[what.spell]
	var whom: Array = [what.on] if what.has("on") else range(1, team.members.size() + 1)
	for part in rule.gives:
		var power := int(by_skill(part.power, what))
		var until: float = game.time + by_skill(part.lasts, what)
		for place in part.get("on_party", []):
			team.active.begin(place, until, power, int(what.mastery))
		for n in whom:
			for place in part.get("on_member", []):
				if place != OnMember.HASTE or not team.has(n, Party.WEAK):
					team.members[n - 1].active.begin(place, until, power, int(what.mastery))
	for n in whom:
		team.refresh(n)
	if game.overlay != null:
		game.overlay.show_on_faces(int(rule.get("shows", entry(what.spell).object)), whom)


## [add, each] of BUILT for the caster `what`: `add`, and what `each` says by its mastery for
## each point of its skill.
static func by_skill(sum: Array, what: Dictionary) -> float:
	return sum[0] + sum[1][int(what.mastery)] * int(what.skill)


# ---- what a spell does ----------------------------------------------------------------------

## True if BUILT says `what` of `spell`: "at_target", "half_up", "rolls", "bursts", "undead",
## "through", "roams", "far", "living", "quiet", "contains", "dispels".
static func does(spell: int, what: String) -> bool:
	return BUILT.get(spell, {}).get(what, false)


## True if `spell` changes a creature instead of hurting it (creature_states.gd).
static func changes(spell: int) -> bool:
	return ["puts", "stuns", "kills", "dispels"].any(func(key: String) -> bool: return BUILT.get(spell, {}).has(key))


## The object `spell`'s missile breaks into where it stops, or 0.
static func shard(spell: int) -> int:
	return BUILT.get(spell, {}).get("shards", 0)


## False if `spell` does nothing to a creature of `kind` (creatures.gd): one that is for the
## undead alone (0x45cf61) to anyone else, or one that is for the living (0x427819) to them.
static func concerns(spell: int, kind: Dictionary) -> bool:
	var undead := UNDEAD.has((int(kind.get("id", 0)) - 1) / 3)
	return not does(spell, "living") if undead else not does(spell, "undead")


## A spell's damage (0x47f0a0) by its caster's skill, for each creature or missile anew, to
## one with `hp` hit points left.
func damage(spell: int, skill: int, hp: int) -> int:
	if BUILT[spell].has("share"):
		var share: Array = BUILT[spell].share
		return hp * (share[0] + share[1] * skill) / 100
	var d: Array = BUILT[spell].damage
	var dice: int = skill if d[1] == SKILL else d[1]
	if d[2] == d[3]:        # always the same: the game does not roll for it
		return d[0] + dice * d[2]
	return d[0] + dice * (d[2] - 1) + game.combat.roll(dice, d[3] - d[2] + 1)


## A line of global.txt that casting says.
func _text(key: String) -> String:
	return String(game.world.get("combat_texts", {}).get(key, ""))
