extends RefCounted
## What the spells do (docs/FORMATS.md, "Spells"), behind one call: cast() has a caster cast
## a spell at a target.  What a member's own cast takes, its spell points and its recovery,
## and what refuses it, is settled before that, in member_casts(), which is what the
## Spellbook (spellbook.gd) asks for.  The viewer's keys Shift+X and Shift+Z go through
## cast() too, as a caster of their own.  Missiles in flight, and what they do where they
## stop, are the fighting's (combat.gd); it asks here for a spell's damage.  The spells'
## names, costs, recovery, missiles and sounds are the game's (world.json "spells").
##
## Three spells are built: Fireball, Meteor Shower and Spirit Arrow.  A member who chooses
## another is told so, and keeps its spell points.
##
## Not as in the game yet: a cursed member's cast does not fail half the time (0x422c56) and
## a weak one's spells do full damage (0x4318cc), as the viewer has no such conditions; Dark
## spells are not free on the first day of a year (0x422c11).

const Member := preload("res://member.gd")

const FIREBALL := 6         # the spells, by the game's numbers
const METEOR_SHOWER := 9
const SPIRIT_ARROW := 45
const BUILT := [FIREBALL, METEOR_SHOWER, SPIRIT_ARROW]
const ROLLED := [SPIRIT_ARROW]      # its missile must roll to hit, as an arrow (0x431867)
const METEORS := [8, 12, 16]        # meteors by the caster's mastery: Normal, Expert, Master (0x43edc6)
const METEOR_HIGH := 25.0   # metres above the target the meteors start (2500 units, 0x43ee0d), and
const METEOR_HIGHER := 10.0 # up to this much higher (rand % 1000, 0x43eec6)
const METEOR_SPREAD := 512  # units: each meteor after the first falls at a spot up to this far beside the target (0x43ef8f)
const VIEWER_SKILL := 10    # the caster of the viewer's keys: Fire Magic at 10, Master (the viewer's
const VIEWER_MASTERY := Member.Mastery.MASTER       # own; the game's Zoltan starts at 1, Normal)

var game: Node


func setup(g: Node) -> void:
	game = g


## Spell `spell` of world.json "spells", or {}: {name, short, school (0-8), resistance,
## points and recovery (each at Normal, Expert, Master), object, sound}.
func entry(spell: int) -> Dictionary:
	return game.world.get("spells", {}).get(str(spell), {})


# ---- casting ---------------------------------------------------------------------------------

## Member `n` casts `spell` (0x422580).  One who cannot act yet does not.  At its mastery
## of the spell's school the spell costs spell points and recovery (0x422be5, 0x422bec);
## with too few points nothing is cast, and the status bar says so (0x422c37).  The
## recovery is the table's as it stands: Speed does not shorten it (0x425ce9).  True if it
## was cast.
func member_casts(n: int, spell: int) -> bool:
	var team: RefCounted = game.team
	var s := entry(spell)
	if s.is_empty() or not team.is_ready(n):
		return false
	if not BUILT.has(spell):
		game.say("%s is not part of the viewer yet." % s.name, game.combat.SAID)
		return false
	var m: Dictionary = team.members[n - 1]
	var skill: Array = m.skills[Member.FIRE + int(s.school)]
	var cost := int(s.points[skill[1]])
	if int(m.sp) < cost:
		game.say(_text("too_few"), game.combat.SAID)
		return false
	if not _allowed(spell):
		return false
	m.sp = int(m.sp) - cost
	team.recover(n, float(s.recovery[skill[1]]))
	cast({member = n, skill = int(skill[0]), mastery = int(skill[1])}, spell, game.combat.picked())
	return true


## The viewer's own keys Shift+X and Shift+Z: the selected member (or else the first who can
## act) casts Fireball or Meteor Shower as a Master of Fire Magic at skill VIEWER_SKILL,
## whatever its own skills, spell points and recovery.
func viewer_casts(spell: int) -> void:
	var team: RefCounted = game.team
	var n: int = team.selected
	for k in team.members.size():
		if n == 0 and team.able(k + 1):
			n = k + 1
	if n > 0 and _allowed(spell):
		cast({member = n, skill = VIEWER_SKILL, mastery = VIEWER_MASTERY}, spell, game.combat.picked())


## False where the game does not let `spell` be cast, after its line about it: Meteor
## Shower indoors (0x43ede4).
func _allowed(spell: int) -> bool:
	if spell == METEOR_SHOWER and game.level.inside:
		game.say(_text("no_meteors"), game.combat.SAID)
		return false
	return true


## `caster`, {member (1-4), skill, mastery (Member.Mastery)}, casts `spell` at creature
## `target`, or with null straight ahead: its missile flies, or its meteors fall, and its
## sound plays (0x43f99c).
func cast(caster: Dictionary, spell: int, target: RefCounted) -> void:
	var s := entry(spell)
	var combat: Node = game.combat
	if s.is_empty() or game.level.herd == null or not combat.has_object(int(s.object)):
		return
	var what := caster.duplicate()
	what.spell = spell
	if spell == METEOR_SHOWER:
		_meteors(int(s.object), target.place if target != null else _aimed_at(), what)
	else:
		combat.launch(int(s.object), combat.party_shoots_from(),
			game.level.herd.middle(target) if target != null else combat.straight_ahead(), what)
	game.sound(int(s.sound))


## Where the crosshair (or the free pointer) meets the world, within PICK; or that far ahead.
func _aimed_at() -> Vector3:
	var ray: Array = game.aim(null, game.combat.PICK)
	if ray.is_empty():
		ray = [game.player.camera.global_position, game.combat.straight_ahead()]
	var hit: Dictionary = game.level.ray(ray[0], ray[1])
	return ray[1] if hit.is_empty() else hit.position


## Meteor Shower (0x43edc6): by the caster's mastery 8, 12 or 16 meteors, all from 25 to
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

## A spell's damage (0x47f0a0): Fireball 1-6 for each point of skill (0x47f10a), a meteor 8
## plus the skill (0x47f165), Spirit Arrow 1-6 whatever the skill (0x47f3a4).
func damage(spell: int, skill: int) -> int:
	match spell:
		FIREBALL:
			return game.combat.roll(skill, 6)
		METEOR_SHOWER:
			return 8 + skill
		SPIRIT_ARROW:
			return game.combat.roll(1, 6)
	return 0


## A line of global.txt that casting says.
func _text(key: String) -> String:
	return String(game.world.get("combat_texts", {}).get(key, ""))
