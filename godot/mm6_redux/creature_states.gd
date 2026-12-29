extends RefCounted
## What the spells do that change a creature instead of hurting it (docs/FORMATS.md, "Creature
## states"): where their missiles stop, and to everyone they reach at once.  The table BUILT of
## spells.gd says which state each leaves; what a state then does to its creature is
## creatures.gd's and combat.gd's.  And Reanimate, which raises a dead one.  combat.gd keeps this,
## and lends its explosions and sounds.

const Spells := preload("res://spells.gd")
const OnCreature := preload("res://active_spells.gd").OnCreature
const HOLD := 30            # a spell takes hold of a creature if a roll below its resistance to Magic + its level + HOLD is below HOLD (0x421e90)

const STUN := 10            # Stun delays its creature by this much of the table's recovery, and more by the caster's skill (0x45d91b)
# The states Dark Containment tries to leave its creature in, one after the other (0x45d0fc), each
# for up to as many halves of a minute of the clock, and as strong as one of three masteries.
const CONTAINED := [OnCreature.SHRUNK, OnCreature.STONED, OnCreature.PARALYSED, OnCreature.CURSED, OnCreature.SLOWED, OnCreature.CHARMED, OnCreature.AFRAID, OnCreature.FEEBLEMINDED]
const HALVES := 30

var game: Node


func setup(g: Node) -> void:
	game = g


## Whether a spell takes hold of creature `c` (0x421e90): its resistance to Magic and its level
## are against it, whatever the caster's skill, and from IMMUNE up none does.
func takes_hold(c: RefCounted) -> bool:
	var kind: Dictionary = game.level.herd.kind(c)
	var res: int = game.combat.resistance(kind, "Magic")
	return res < game.combat.IMMUNE and game.combat.rng.randi() % (res + int(kind.get("level", 1)) + HOLD) < HOLD


## A missile that changes a creature stops at `at`, on creature `c`, or with null on a wall or
## the ground.  It does no damage and angers nobody.
func lands(mi: Dictionary, at: Vector3, c: RefCounted) -> void:
	var rule: Dictionary = Spells.BUILT[mi.spell]
	if rule.has("puts"):
		# Only where it takes hold does it turn into its explosion, with the spell's next
		# sound; else it is gone without a sign (0x45d747).
		if c != null and takes_hold(c):
			game.combat.explode(int(mi.object), at)
			game.combat.play_stop(mi, at)
			_put(c, mi)
		return
	game.combat.explode(int(mi.object), at)
	if rule.has("stuns"):
		game.combat.play_stop(mi, at)
		if c != null and takes_hold(c):
			game.level.herd.delay(c, STUN + rule.stuns[int(mi.mastery)] * int(mi.skill))
			c.push = mi.velocity.normalized() * game.combat.KNOCK_MOST * game.combat.KNOCK_SPEED
	elif c != null and game.combat.rng.randi() % 100 < rule.kills[int(mi.mastery)] * int(mi.skill) and takes_hold(c):
		game.level.herd.kill(c)     # no line says so, and it brings no experience (0x45d60d)


## Dark Containment's missile stops on creature `c` (0x45d0fc): each of the states takes hold of
## it, or does not, on its own.
func contain(c: RefCounted) -> void:
	var rng: RandomNumberGenerator = game.combat.rng
	for state in CONTAINED:
		var minutes := (rng.randi() % HALVES + 1) / 2.0
		var mastery := rng.randi() % 3
		if takes_hold(c):
			game.level.herd.put_into(c, state, game.time + minutes, mastery + 2, mastery)


## Reanimate on the dead creature `c` (0x429104): its explosion shows, and it rises if its full hit
## points are not more than the caster has power over.  True if it does.  `object` and `what` as for
## strike().
func raise(c: RefCounted, object: int, what: Dictionary) -> bool:
	var herd: Node = game.level.herd
	game.combat.show_struck(c, object)
	if herd.full_hp(c) > Spells.BUILT[what.spell].raises[int(what.mastery)] * int(what.skill):
		return false
	herd.raise(c)
	return true


## A spell changes `creatures` at once, without a missile: those of them it is for, and that it
## takes hold of; nothing helps the undead against one for them alone (0x426e16).  Its
## explosion shows on each it is for (0x427819), or if it is a quiet one on those it takes hold
## of (0x42928b).  Dispel Magic also stops a push (0x4287fd).  `object` and `what` are as for
## combat.gd's strike().
func strike(creatures: Array, object: int, what: Dictionary) -> void:
	var herd: Node = game.level.herd
	for c in creatures:
		if not Spells.concerns(what.spell, herd.kind(c)):
			continue
		var took := Spells.does(what.spell, "undead") or takes_hold(c)
		if took or not Spells.does(what.spell, "quiet"):
			game.combat.show_struck(c, object)
		if Spells.does(what.spell, "dispels"):
			c.push = Vector3.ZERO
			if took:
				herd.dispel(c)
		elif took:
			_put(c, what)


## Creature `c` is in the state that the spell of `what`, a missile or a caster (combat.gd,
## launch()), leaves it in.
func _put(c: RefCounted, what: Dictionary) -> void:
	var rule: Dictionary = Spells.BUILT[what.spell]
	var power: int = rule.strong[int(what.mastery)] if rule.has("strong") else 0
	game.level.herd.put_into(c, rule.puts, game.time + Spells.by_skill(rule.lasts, what), power, int(what.mastery))
