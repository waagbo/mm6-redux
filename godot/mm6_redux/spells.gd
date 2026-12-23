extends RefCounted
## What the spells do (docs/FORMATS.md, "Spells"), behind one call: cast() has a caster cast
## a spell at a target.  What a member's own cast takes, its spell points and its recovery,
## and what refuses it, is settled before that, in member_casts(), which is what the
## Spellbook (spellbook.gd) asks for.  Missiles in flight, and what they do where they
## stop, are the fighting's (combat.gd); it asks here for a spell's damage.  The spells'
## names, costs, recovery, missiles and sounds are the game's (world.json "spells").
##
## Built are Fire's eight attack spells and Spirit Arrow.  A member who chooses another is
## told so, and keeps its spell points.
##
## Not as in the game yet: a cursed member's cast does not fail half the time (0x422c56),
## and Dark spells are not free on the first day of a year (0x422c11).

const Member := preload("res://member.gd")

const Sounds := preload("res://sounds.gd")

const METEOR_SHOWER := 9    # the spells that have a rule of their own below, by the game's numbers
const INFERNO := 10
# How a spell is cast: one missile at the target, a fan of them (_fan), meteors (_meteors),
# or a strike at once at everyone round the party or in view.
enum Cast {MISSILE, FAN, METEORS, AROUND, IN_VIEW}
const SKILL := -1           # as many dice as the caster has points of skill
# The spells that are built, by the game's numbers, with what each does:
#   damage   [add, dice, least, most] (0x47f0a0): `add`, and what each of the dice gives,
#            `least` to `most`, for each creature or missile anew;
#   cast     Cast.MISSILE if it is not said;
#   rolls    its missile must roll to hit, as an arrow (0x431867);
#   bursts   its missile hurts everyone near where it stops (0x45d584, 0x45ca3d);
#   falls    its missile passes through creatures (0x45c984).
const BUILT := {
	2: {damage = [0, 1, 1, 8], rolls = true},                               # Flame Arrow (0x47f0c3)
	4: {damage = [0, SKILL, 1, 4]},                                         # Fire Bolt (0x47f0df)
	6: {damage = [0, SKILL, 1, 6], bursts = true},                          # Fireball (0x47f10a)
	7: {damage = [6, SKILL, 1, 1], cast = Cast.AROUND},                     # Ring of Fire (0x47f131)
	8: {damage = [4, SKILL, 1, 3], cast = Cast.FAN},                        # Fire Blast (0x47f13f)
	METEOR_SHOWER: {damage = [8, SKILL, 1, 1], cast = Cast.METEORS, bursts = true, falls = true},      # (0x47f165)
	INFERNO: {damage = [12, SKILL, 1, 1], cast = Cast.IN_VIEW},             # (0x47f173)
	11: {damage = [15, SKILL, 1, 15]},                                      # Incinerate (0x47f181)
	45: {damage = [0, 1, 1, 6], rolls = true},                              # Spirit Arrow (0x47f3a4)
}
# The spells aimed at a creature, which Ctrl+click may cast (the bytes at 0x421f98).
const AIMED := [2, 4, 6, 7, 8, 9, 10, 11, 13, 15, 18, 20, 22, 24, 26, 28, 30, 32, 34, 35, 37, 39, 41, 42, 43, 44, 45, 58,
	61, 62, 63, 65, 70, 76, 80, 81, 82, 86, 87, 90, 91, 92, 93, 95, 96, 97, 99]
const RING_REACH := [5.12, 10.24, 10.24]    # metres from the party Ring of Fire reaches, by mastery (512 and 1024 units, 0x42398e)
const INFERNO_REACH := 40.96        # metres Inferno reaches (4096 units, 0x424142)
const BLASTS := [3, 5, 7]           # Fire Blast's missiles by mastery (0x423b4f),
const BLAST_FAN := 2048 * 60 / 360  # spread over 60 degrees, in the game's 2048ths of a turn
const METEORS := [8, 12, 16]        # meteors by the caster's mastery: Normal, Expert, Master (0x423d39)
const METEOR_HIGH := 25.0   # metres above the target the meteors start (2500 units, 0x43ee0d), and
const METEOR_HIGHER := 10.0 # up to this much higher (rand % 1000, 0x43eec6)
const METEOR_SPREAD := 512  # units: each meteor after the first falls at a spot up to this far beside the target (0x43ef8f)
const METEORS_AHEAD := 20.48        # metres (2048 units) before the party they fall with no target (0x423ddd)

var game: Node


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
## (0x422be5, 0x422bec).
func cost(m: Dictionary, spell: int) -> Dictionary:
	var s := entry(spell)
	var mastery := int(skill_for(m, spell)[1])
	return {points = int(s.points[mastery]), recovery = float(s.recovery[mastery])}


## F, the game's S (0x42b167): the selected member casts its quick spell; with none, or with
## too few spell points for it, the member attacks, as with Q.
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
## picked()) or else the nearest one in view.  One who cannot act yet does not.  At its mastery
## of the spell's school the spell costs spell points and recovery (0x422be5, 0x422bec);
## with too few points nothing is cast, and the status bar says so (0x422c37).  The
## recovery is the table's as it stands: Speed does not shorten it (0x425ce9).  True if it
## was cast.
func member_casts(n: int, spell: int, at = null) -> bool:
	var team: RefCounted = game.team
	var s := entry(spell)
	if s.is_empty() or not team.is_ready(n):
		return false
	if not BUILT.has(spell):
		game.say("%s is not part of the viewer yet." % s.name, game.combat.SAID)
		return false
	var m: Dictionary = team.members[n - 1]
	var skill := skill_for(m, spell)
	var takes := cost(m, spell)
	if int(m.sp) < takes.points:
		game.say(_text("too_few"), game.combat.SAID)
		return false
	if not _allowed(spell):
		return false
	m.sp = int(m.sp) - takes.points
	team.recover(n, takes.recovery)
	cast({member = n, skill = int(skill[0]), mastery = int(skill[1])}, spell, game.combat.picked(at))
	return true


## False where the game does not let `spell` be cast, after its line about it and the sound
## of a spell that fails (0x4297cc): Meteor Shower indoors (0x423d39), Inferno outdoors
## (0x424142).
func _allowed(spell: int) -> bool:
	var line := ""
	if spell == METEOR_SHOWER and game.level.inside:
		line = "no_meteors"
	elif spell == INFERNO and not game.level.inside:
		line = "no_inferno"
	if line == "":
		return true
	game.say(_text(line), game.combat.SAID)
	game.sound(Sounds.SPELL_FAILS)
	return false


## `caster`, {member (1-4), skill, mastery (Member.Mastery)}, casts `spell` at creature
## `target`, or with null straight ahead: its missile flies, its meteors fall, or it strikes
## everyone it reaches at once, and its sound plays (0x43f99c), whether or not anyone is
## there to be hurt.
func cast(caster: Dictionary, spell: int, target: RefCounted) -> void:
	var s := entry(spell)
	var combat: Node = game.combat
	if not BUILT.has(spell) or s.is_empty() or game.level.herd == null or not combat.has_object(int(s.object)):
		return
	var what := caster.duplicate()
	what.spell = spell
	match int(BUILT[spell].get("cast", Cast.MISSILE)):
		Cast.METEORS:
			_meteors(int(s.object), target.place if target != null else _ahead(), what)
		Cast.FAN:
			_fan(int(s.object), what)
		Cast.AROUND:
			combat.strike(combat.around(RING_REACH[int(what.mastery)]), int(s.object), what)
		Cast.IN_VIEW:
			combat.strike(combat.in_view(INFERNO_REACH), int(s.object), what)
		_:
			combat.launch(int(s.object), combat.party_shoots_from(),
				game.level.herd.middle(target) if target != null else combat.straight_ahead(), what)
	game.sound(int(s.sound))


## Where a Meteor Shower at nobody falls (0x423ddd): METEORS_AHEAD before the party, whichever
## way it looks up or down, at the height of its feet.
func _ahead() -> Vector3:
	return game.player.global_position - Basis(Vector3.UP, game.player.global_rotation.y).z * METEORS_AHEAD


## Fire Blast (0x423b4f): by the caster's mastery 3, 5 or 7 missiles, at nobody in
## particular: they spread evenly over 60 degrees about the way the party looks, and as
## far up or down as it looks.
func _fan(object: int, what: Dictionary) -> void:
	var from: Vector3 = game.combat.party_shoots_from()
	var ahead: Vector3 = -game.player.camera.global_transform.basis.z
	var gap: int = BLAST_FAN / (int(BLASTS[int(what.mastery)]) - 1)
	for turn in range(-(BLAST_FAN / 2), BLAST_FAN / 2 + 1, gap):
		game.combat.launch(object, from, from + ahead.rotated(Vector3.UP, turn * TAU / 2048.0), what.duplicate())


## Meteor Shower (0x423d39): by the caster's mastery 8, 12 or 16 meteors, all from 25 to
## 35 m straight above the target, the first falling at the target and each of the others
## at a spot up to 5.12 m beside it.  The meteors fall on their way (they have no
## no-gravity flag) and burst where they land.
func _meteors(object: int, target: Vector3, what: Dictionary) -> void:
	var rng: RandomNumberGenerator = game.combat.rng
	var beside := Vector3.ZERO
	for k in METEORS[int(what.mastery)]:
		var from := target + Vector3(0.0, METEOR_HIGH + METEOR_HIGHER * float(rng.randi() % 1000) / 1000.0, 0.0)
		game.combat.launch(object, from, target + beside, what.duplicate())
		beside = Vector3(float(rng.randi() % (2 * METEOR_SPREAD) - METEOR_SPREAD), 0.0,
			float(rng.randi() % (2 * METEOR_SPREAD) - METEOR_SPREAD)) / 100.0


# ---- what a spell does ----------------------------------------------------------------------

## True if BUILT says `what` of `spell`: "rolls", "bursts", "falls".
static func does(spell: int, what: String) -> bool:
	return BUILT.get(spell, {}).get(what, false)


## A spell's damage (0x47f0a0) by its caster's skill, for each creature or missile anew.
func damage(spell: int, skill: int) -> int:
	var d: Array = BUILT[spell].damage
	var dice: int = skill if d[1] == SKILL else d[1]
	if d[2] == d[3]:        # always the same: the game does not roll for it
		return d[0] + dice * d[2]
	return d[0] + dice * (d[2] - 1) + game.combat.roll(dice, d[3] - d[2] + 1)


## A line of global.txt that casting says.
func _text(key: String) -> String:
	return String(game.world.get("combat_texts", {}).get(key, ""))
