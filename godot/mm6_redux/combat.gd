extends Node
## Fighting, by MM6.exe's rules (docs/FORMATS.md, "Fighting"): the selected member's
## attack (Q, the game's A; or a click on a hostile creature), the blows and missiles of
## the creatures that come for the party, searching the dead, picking up things on the ground,
## and what happens when the whole party is down.  Also the missiles of the party's spells,
## their bursts and what they do to whoever they reach; casting them is spells.gd.  What the
## creatures do is creatures.gd; who in the party can act, and their hit points, are party.gd.
## This node lives in the world's viewport, so it stands still with the world behind the menu
## and the panels.
##
## Not the game's, in what a body gives and in the things on the ground (docs/FORMATS.md, "What a
## body gives", "Things on the ground"):
## - The item that the Treasure column gives by chance is not rolled.
## - The party can carry any number of things, so an item always has room.
## - Gold and an item found together sound once.  The game plays the sound for each.
## - Only E and a click search a body and pick a thing up.  In the game Space does too; here it jumps.
## - The party has an item or does not have it: a second one of the same number is not counted.

const Sounds := preload("res://sounds.gd")
const Party := preload("res://party.gd")
const Member := preload("res://member.gd")
const Spells := preload("res://spells.gd")
const Armageddon := preload("res://armageddon.gd")
const CreatureStates := preload("res://creature_states.gd")
const Missile := preload("res://missile.gd")
const ActiveSpells := preload("res://active_spells.gd")
const TICK := 1.0 / 128.0
const MELEE := 4.072        # metres (407.2 units, 0x42a19d): this near a creature's rim the member strikes
const PICK := 51.2          # the A key's reach for a creature when none is aimed at (0x42a430(5120))
const SEARCH := 5.12        # a body is searched, and a thing on the ground picked up, from nearer than this (the pick depth 512, 0x420b0e, 0x4207b2)
const SEER_BITS := {506: 184, 455: 185}     # an item that is found -> the quest bit that notes it for the seer (0x421835)
const CLOSE_SHOT := 10.24   # a shot from nearer than this rolls to hit as a blow does (range class 1),
const MID_SHOT := 25.6      # from nearer than this one and a half times as hard (2), further twice (3)
const RANGE := 50.2         # metres (5020) a missile flies before it is gone without effect (0x45c754), all but Death Blossom's (0x45c70f)
const BLOW_REACH := 51.52   # metres (5120 + 32): a creature's blow lands at the end of its swing if the party is this near (0x430b50)
const ARROW := 500          # the object the party's bows shoot (spell 100, 0x422c9a)
const SHOTS := [500, 590]   # a creature's arrow and its laser bolt: they roll to hit (0x431e5e), and Shield halves what they do (0x431f3e)
const PARTY_HEIGHT := 1.75  # metres: a missile hits the party within it, and
const SHOT_HIGH := 1.0 / 3.0        # the party's arrows start this share of it up (0x422c9a)
const PARTY_BODY := 0.5     # metres from the party's middle line a missile must come to hit it (the viewer's own)
const MISSILE_START := 0.75 # share of a creature's height its missiles start at (0x401ed3)
const ROLLS := [1.0, 1.0, 1.5, 2.0]     # the roll to hit is this many times harder by range class (0x421cb0)
# What a creature's resistance is called by the damage kind of an attack's Type column
# (0x447937): Physical, Magic, Fire, Electricity, Cold, Poison; Energy has none.
const RESIST := {ph = "phys", m = "magic", f = "fire", el = "elec", c = "cold", p = "poison"}
const IMMUNE := 200         # a resistance this high takes all damage away (0x421dc0)
# Where a party that is all down wakes up (0x453ec1): New Sorpigal, facing north.
const REVIVE := {map = "oute3", x = -9728, y = -11319, z = 160, yaw = 512}
const WEEK := 7              # days that pass while the party is down
const SAID := 2.0           # seconds a line about a hit stays in the status bar
const GRAVITY := 6.4        # metres a second, every second, that a missile falls if the object list lets it (5 units a second every tick, 0x4625b2)
const BLAST := 5.12         # metres (512 units): how far the explosion of a spell that bursts reaches (0x45d584, 0x45ca3d)
const BLAST_PARTY := 0.32   # the party is hit this much further off (+32, 0x430bbe); a creature its radius further
const BLAST_SIGHT := 0.5    # a creature must see the explosion from this high to be hurt (z + 50, 0x430dc2)
const BURST_OFF := 0.05     # metres before the place it bursts on that a sight of it ends, the viewer's own
const KNOCK := 20           # a spell pushes a creature it hurts at KNOCK x the damage / its full hit points (0x431989),
const KNOCK_MOST := 10      # at most this,
const KNOCK_SPEED := 0.5    # times this many metres a second (50 units, 0x431a3e)
const STRUCK_HIGH := 0.8    # a creature a spell strikes at once shows its explosion this share of its height up (-0.8, 0x4b9408)
const SHARD_WAYS := 8       # Ice Blast's shards leave at every eighth of a turn from its flight but straight on (0x45cafd),
const SHARD_SPEED := 10.0   # level, at this many metres a second (1000 units, 0x45cb0d)
const MISSILE_BODY := 0.16  # metres off a wall that Ice Blast's missile breaks and one that roams turns: the viewer's own, about their radius
const BOUNCE_KEEPS := 58500.0 / 65536.0     # the share of its speed a missile keeps where it bounces (0x462c90), and each frame of the game that it rolls (0x462550),
const BOUNCE_LEAST := 0.125 # and it is thrown back at this share of it at least (0x4629e1)
const LEAPS := 0.5          # Sparks leap up from a level floor at this share of the speed they fell on it with,
const LEAP_LEAST := 0.1     # but not at less than this, in metres a second (10 units, 0x46294b)
const FLAT := 0.999         # a face with a normal this steep is a level floor (0x46293b, 0x463446):
const FLOOR_OFF := 0.02     # it goes on this far above it (its body 1 unit up, 0x463463, and the next look for a face 1 more, 0x4630bf),
const ON_FLOOR := 0.05      # and is still on it this far above it (3 units, 0x4624db, and FLOOR_OFF),
const LIES := 0.2           # and lies still once it goes slower than this over it (20 units, 0x46297e, 0x463472)
const CURSE := 50           # percent of a cursed creature's blows, arrows and laser bolts that fail (0x431c3e)
const SKILL_ROLL := 5       # each point of skill adds this to a spell's roll to hit (0x431867)

var game: Node
var rng := RandomNumberGenerator.new()
var missiles: Array = []    # each {node, object, at, start, velocity, left (seconds), falls, bounces, roams, what it is: member n (with spell, skill, mastery), creature c, attack, or harmless}
var bursts: Array = []      # explosions being shown: {node, left (seconds)}
var armageddon := Armageddon.new()      # the one that shakes the ground now, if any
var creature_states := CreatureStates.new()     # what the spells do that change a creature


func setup(g: Node) -> void:
	game = g
	rng.randomize()
	armageddon.setup(g)
	creature_states.setup(g)


## Forget the missiles in flight, the explosions and an Armageddon: the map they were in is gone.
func clear() -> void:
	armageddon.stop()
	for mi in missiles + bursts:
		mi.gone = true          # _process may be at work on them
		if is_instance_valid(mi.node):
			mi.node.queue_free()
	missiles.clear()
	bursts.clear()


func _herd() -> Node:
	return game.level.herd if game.level != null else null


# ---- the party attacks ------------------------------------------------------------------------

## Q, or a click on a hostile creature (0x429ec0): the selected member attacks the
## creature aimed at, or else the nearest one in view.  Near enough, a blow; further, a
## shot if the member has a bow; else the member passes its turn.  Either way it then
## recovers, and the gold frame moves on.
func attack(at = null) -> void:
	var team: RefCounted = game.team
	var n: int = team.selected
	var herd := _herd()
	if n == 0 or not team.is_ready(n) or herd == null:
		return
	var m: Dictionary = team.members[n - 1]
	var c := picked(at)
	var party: Vector3 = game.player.global_position
	if c != null and _reach(c, party) <= MELEE:
		_blow(n, c)
		team.recover(n, float(m.melee.delay))
		game.sound(int(m.melee.sound))
	elif m.get("ranged") != null:
		shoot(n, herd.middle(c) if c != null else straight_ahead())
		team.recover(n, float(m.ranged.delay))
		game.sound(int(m.ranged.sound))
	else:
		# Too far, and nothing to shoot with: the member dodges and passes (0x42a1b4).
		team.recover(n, float(m.melee.delay))
		game.sound(int(m.melee.sound))


## The creature an attack or, `to_cast`, a spell is for: the one aimed at (`at` as for use()) if
## it can be hit, or else the nearest one in view; null if there is none.
func picked(at = null, to_cast := false) -> RefCounted:
	var c = game.creature(at, PICK)
	return c if c != null and _herd().hittable(c) else nearest_in_view(to_cast)


## Where a shot goes with nobody to shoot at: PICK away, the way the party looks.
func straight_ahead() -> Vector3:
	var cam: Camera3D = game.player.camera
	return cam.global_position - cam.global_transform.basis.z * PICK


## Where the party's arrows and spells start: SHOT_HIGH of its height above its feet (0x422c9a),
## or another `share` of it.
func party_shoots_from(share := SHOT_HIGH) -> Vector3:
	return game.player.global_position + Vector3(0.0, PARTY_HEIGHT * share, 0.0)


## How far creature `c`'s rim is from the party: straight, less its radius (0x42a19d).
func _reach(c: RefCounted, party: Vector3) -> float:
	return maxf(c.place.distance_to(party) - c.radius, 0.0)


## The nearest creature in view within PICK, as the game picks one from what it has drawn
## (0x42a430), or null.  A spell passes over those that are peaceful, an attack does not
## (0x422700, 0x42a019).
func nearest_in_view(to_cast := false) -> RefCounted:
	for c in in_view(PICK):
		if not to_cast or _herd().hostility(c) != 0:
			return c
	return null


## The nearest body in view within `reach` metres, or null (0x45bf20): that of a creature that is
## dead, not of one that is still dying.
func nearest_body(reach: float) -> RefCounted:
	var bodies := in_view(reach, true)
	return bodies[0] if not bodies.is_empty() else null


## The creatures in view that are not dying or dead, or with `dead` those that are dead, within
## `reach` metres in front of the eye, the nearest first; peaceful ones and those that are held
## too.  (For a spell the game takes those with a pixel in the picture it has drawn, 0x45be00;
## here a creature's middle must be seen.)
func in_view(reach: float, dead := false) -> Array:
	var cam: Camera3D = game.player.camera
	var eye := cam.global_position
	var herd := _herd()
	var seen: Array = []
	for c in herd.all:
		if not (c.state == herd.DEAD if dead else herd.alive(c)):
			continue
		var mid: Vector3 = c.place + Vector3(0.0, herd.LYING / 2.0, 0.0) if dead else herd.middle(c)
		var depth := -(cam.global_transform.affine_inverse() * mid).z
		if depth > 0.0 and depth < reach and cam.is_position_in_frustum(mid) and game.level.sees(eye, mid):
			seen.append([depth, c])
	seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return seen.map(func(s: Array) -> RefCounted: return s[1])


## The creatures within `reach` metres of the party that are not dying or dead, seen or
## not, by the game's quick measure from its feet to theirs (0x45c0d0).
func around(reach: float) -> Array:
	var herd := _herd()
	var party: Vector3 = game.player.global_position
	return herd.all.filter(func(c: RefCounted) -> bool:
		return herd.alive(c) and Party.distance(c.place - party) <= reach)


## Member `n` strikes creature `c` (0x430e50): the roll to hit, then the weapon's dice with
## the Might bonus (0x47e410), at least 1, and half of that if the member is Weak.
func _blow(n: int, c: RefCounted) -> void:
	var m: Dictionary = game.team.members[n - 1]
	if not _hits(int(m.melee.attack), int(_herd().kind(c).get("ac", 0)), 1):
		return
	_wound(n, c, _weapon_damage(n, m.melee.dice), "Phys")


## A weapon's damage for member `n`: its dice and add, at least 1, halved if the member is
## Weak (0x430f24 for a blow, 0x4315ba for an arrow).
func _weapon_damage(n: int, dice: Array) -> int:
	return game.team.weakened(n, maxi(1, roll(int(dice[0]), int(dice[1])) + int(dice[2])))


## A member's roll to hit armour class `ac` with `attack` (0x421cb0): a random number
## below AC + 2 x attack + 30, plus `bonus`, must reach AC + 15, half as much again from
## range class 2, twice as much from 3.
func _hits(attack: int, ac: int, range_class: int, bonus := 0) -> bool:
	return rng.randi() % (ac + 2 * attack + 30) + bonus >= (ac + 15) * ROLLS[range_class]


## Damage done to creature `c` by member `n`, less what its resistance takes away.  With none
## left nothing happens: it is not made hostile either (0x431303).
func _wound(n: int, c: RefCounted, damage: int, type: String) -> void:
	damage = 0 if _is_stone(c) else resisted(damage, resistance(_herd().kind(c), type))
	if damage > 0:
		_hurt(n, c, damage)


## Creature `c` is stone, which no blow, arrow or spell can hurt (0x430f36, 0x431915) but Moon Ray
## (drain()).
func _is_stone(c: RefCounted) -> bool:
	return c.states.has(ActiveSpells.OnCreature.STONED)


## Creature `c` loses `damage` hit points to member `n`, and a kill brings experience.  If
## Show Damage is on the status bar says so (global.txt 164 and 175; for a spell, named
## `spell`, 134).  An explosion also pushes the creature (`push`, metres a second).
func _hurt(n: int, c: RefCounted, damage: int, push: Variant = null, spell := "") -> void:
	var herd := _herd()
	var name: String = game.team.members[n - 1].name
	var killed: bool = herd.wound(c, damage, push)
	if killed:
		game.team.gain(int(herd.kind(c).get("exp", 0)))
	if game.show_damage():
		if spell != "":
			game.say(_text("spell_hit") % [spell, c.title, damage], SAID)
		elif killed:
			game.say(_text("kill") % [name, damage, c.title], SAID)
		else:
			game.say(_text("hit") % [name, c.title, damage], SAID)


## The damage kind an attack's or a spell's Type ("Phys", "Fire", ...) names, as in RESIST;
## "" for Energy.
static func _damage_kind(type: String) -> String:
	var t := type.strip_edges().to_lower()
	for start in ["ph", "el", "p", "f", "c", "m"]:      # the game's order of tests: "ph" before "p", "el" before "e"
		if t.begins_with(start):
			return RESIST[start]
	return ""


## A creature's resistance to an attack's Type: its kind's column.
static func resistance(kind: Dictionary, type: String) -> int:
	return int(kind.get("resist", {}).get(_damage_kind(type), 0))


## What a creature's resistance leaves of the damage (0x421dc0): none from IMMUNE up; else
## it is halved (_halved).
func resisted(damage: int, res: int) -> int:
	return 0 if res >= IMMUNE else _halved(damage, res)


## What member `n` takes of `damage` of an attack's or a spell's Type (0x47f670): all of it
## if it is physical; else it is halved (_halved) by the member's resistance to its kind,
## none to Energy, and its Luck bonus together.  Nothing makes a member immune.
func on_member(n: int, damage: int, type: String) -> int:
	var by := _damage_kind(type)
	if by == RESIST.ph:
		return damage
	var m: Dictionary = game.team.members[n - 1]
	var r: Dictionary = game.team.rules
	return _halved(damage, Member.resistance(m, r, by) + Member.bonus(r, Member.stat(m, r, Member.LUCK)))


## The damage halved up to four times, each time a roll below `res` + 30 reaches 30.
func _halved(damage: int, res: int) -> int:
	for k in 4:
		if rng.randi() % (res + 30) < 30:
			break
		damage >>= 1
	return damage


func roll(count: int, sides: int) -> int:
	var s := 0
	for k in count:
		s += rng.randi() % maxi(sides, 1) + 1
	return s


## A line of global.txt by what it is for, with the game's %lu as Godot's %d.
func _text(key: String) -> String:
	return String(game.world.get("combat_texts", {}).get(key, "")).replace("%lu", "%d")


# ---- the creatures attack ---------------------------------------------------------------------

## The dice of a creature's attack `index` (0, or 1 for its second) (0x446c20): that
## attack's dice, plus the add of the first attack whichever it is.
func creature_damage(kind: Dictionary, index: int) -> int:
	var attacks: Array = kind.get("attacks", [])
	if attacks.is_empty():
		return 0
	var a: Array = attacks[mini(index, attacks.size() - 1)].dice
	return roll(int(a[0]), int(a[1])) + int(attacks[0].dice[2])


## The end of creature `c`'s swing (0x401f8d, 0x430b50): its attack is chosen again, and
## lands if the party is still within BLOW_REACH and in sight, on the member its Pref
## column names, if the roll to hit succeeds (0x431be0).  The member is stunned.
func creature_blow(c: RefCounted) -> void:
	var herd := _herd()
	var party: Vector3 = game.player.global_position
	if c.place.distance_to(party) > BLOW_REACH or not game.level.sees(herd.eye(c), party + Vector3(0.0, PARTY_HEIGHT * 0.5, 0.0)):
		return
	var index: int = herd.choose_attack(c)
	_strike_party(c, index)


## A blow of creature `c` with its attack `index` reaches the party, or its missile, object
## `missile`.  Only blows, arrows and laser bolts roll to hit; anything else always hits
## (0x431e5e), and one who is cursed fails half of those before the roll (0x431c3e, 0x431f0a).
## The arrow or laser bolt that hits a member with Shield does half its damage (0x431f3e), and
## what a shrunk creature does is then divided by how many times it is shrunk (0x431d6c,
## 0x431ff0), before the member's resistance.
func _strike_party(c: RefCounted, index: int, missile := 0) -> void:
	var team: RefCounted = game.team
	var shot := missile in SHOTS
	var rolls := shot or missile == 0
	var kind: Dictionary = _herd().kind(c)
	var n: int = team.target(String(kind.get("prefers", "0")), rng)
	if n == 0:
		return
	var m: Dictionary = team.members[n - 1]
	if rolls and c.states.has(ActiveSpells.OnCreature.CURSED) and rng.randi() % 100 < CURSE:
		return
	if rolls and rng.randi() % (int(m.ac) + 2 * int(kind.get("level", 1)) + 10) + 1 <= int(m.ac) + 5:
		return     # missed (0x421d50)
	var attacks: Array = kind.get("attacks", [])
	var type := "" if attacks.is_empty() else String(attacks[mini(index, attacks.size() - 1)].type)
	var damage := creature_damage(kind, index)
	if shot and m.active.has(ActiveSpells.OnMember.SHIELD):
		damage = damage >> 1
	damage /= c.shrunk()
	team.hurt(n, on_member(n, damage, type), game.time)
	if rolls:
		team.stun(n)
	var struck: Array = m.get("struck", [108])
	game.sound(int(struck[rng.randi() % struck.size()]))
	if team.lost():
		party_down()


## The end of creature `c`'s shot (0x404ed0): a missile of its Miss column flies from
## three quarters of its height at the party as it is now.
func creature_shot(c: RefCounted, index: int) -> void:
	var herd := _herd()
	var a: Dictionary = herd.kind(c).get("attacks", [])[index]
	var from: Vector3 = c.place + Vector3(0.0, float(c.rec.height) * MISSILE_START, 0.0)
	var to: Vector3 = game.player.global_position + Vector3(0.0, PARTY_HEIGHT * 0.5, 0.0)
	launch(int(a.object), from, to, {creature = c, index = index})


## Member `n`'s bow sends an arrow towards `to`, from a third of the party's height.
func shoot(n: int, to: Vector3) -> void:
	launch(ARROW, party_shoots_from(), to, {member = n})


## Object `object` flies from `from` towards `to`.  `what` it is: {member}, or {member, spell,
## skill, mastery} for a spell, {creature, index} for a creature's attack, or {harmless} for a
## rock of Armageddon, that nobody threw.  It flies at the object list's speed, or at `speed`
## metres a second.
func launch(object: int, from: Vector3, to: Vector3, what: Dictionary, speed := 0.0) -> void:
	var listed := _object(object)
	if listed.is_empty():
		return
	var node := _show(listed, from)
	what.node = node
	what.object = object
	what.at = from
	what.start = from
	if speed == 0.0:
		speed = float(listed.get("speed", 6000)) / 100.0      # units a second (0x4626b2)
	what.velocity = (to - from).normalized() * speed
	what.left = float(listed.get("lifetime", 768)) * TICK
	what.falls = bool(listed.get("gravity", false))
	what.bounces = bool(listed.get("bounces", false))
	what.roams = Spells.does(what.get("spell", 0), "roams") or what.has("harmless")
	missiles.append(what)


## The missile or explosion `listed`, an entry of world.json "missiles", put into the world at `at`.
func _show(listed: Dictionary, at: Vector3) -> Missile:
	var node := Missile.new()
	node.setup(listed, game.level)
	node.position = at
	game.level.add_child(node)
	return node


## Object `object`'s entry of world.json "missiles", or {}.
func _object(object: int) -> Dictionary:
	return game.world.get("missiles", {}).get(str(object), {})


func _process(delta: float) -> void:
	if game == null or game.level == null or game.inside_building():
		return
	game.team.tick(delta)
	if game.team.lost():        # a script may have left nobody who can act (0x4880a0)
		party_down()
	delta = minf(delta, 0.1)
	armageddon.tick(delta)
	if missiles.is_empty() and bursts.is_empty():
		return
	for mi in missiles.duplicate():
		if mi.has("gone") or not is_instance_valid(mi.node):
			continue
		mi.left -= delta
		if mi.falls and mi.velocity != Vector3.ZERO and not _rolls(mi, delta):
			mi.velocity.y -= GRAVITY * delta
		var from: Vector3 = mi.at
		mi.at = from + mi.velocity * delta
		if mi.falls and mi.roams:       # the ground outdoors holds it up (0x4624ff)
			var ground: Dictionary = game.level.ground_over(mi.at)
			if not ground.is_empty():
				mi.at.y = ground.position.y + FLOOR_OFF
				mi.velocity.y = maxf(mi.velocity.y, 0.0)
		if mi.left <= 0.0:
			_run_out(mi, from)
		if mi.left <= 0.0 or _arrive(mi, from, mi.at):
			mi.node.queue_free()
			mi.gone = true
			continue
		mi.node.position = mi.at
		mi.node.turn(mi.velocity, delta)
	# On the way some may have joined them (shards), or a burst have ended them all (the
	# party down: clear()).
	missiles = missiles.filter(func(mi: Dictionary) -> bool: return is_instance_valid(mi.node) and not mi.has("gone"))
	var showing: Array = []
	for b in bursts:
		if not is_instance_valid(b.node):
			continue
		b.left -= delta
		if b.left <= 0.0:
			b.node.queue_free()
			continue
		b.node.turn(Vector3.FORWARD, delta, true)
		showing.append(b)
	bursts = showing


## A missile moves from `a` to `b`.  True if it met something on the way: a party's
## missile flies through the party and a creature's through creatures (0x45c670), nobody's
## through neither, and meteors and stars fall through creatures too (0x45c984).  Where it
## stops it turns into its explosion, unless it had flown further than RANGE (0x45c754) and
## is not Death Blossom's.  One that roams turns where it meets a wall (_bounce); the ground
## outdoors lets Toxic Cloud's through and those that fall roll on it (_rolls); where it lies
## still it meets nobody any more (0x46315b).  Not the game's: the ground outdoors stops the
## others too, where MM6.exe only stops those that fall (0x4624d0).
func _arrive(mi: Dictionary, a: Vector3, b: Vector3) -> bool:
	if mi.velocity == Vector3.ZERO:
		return false
	var wall: Dictionary = game.level.ray(a, b, mi.roams)
	var end: Vector3 = b if wall.is_empty() else wall.position
	var hit := false
	var c = null
	if not mi.has("creature") and not Spells.does(mi.get("spell", 0), "through"):
		c = _herd().aimed(a, end)
		hit = c != null and _herd().alive(c)
	if not mi.has("member") and not hit:
		var p: Vector3 = game.player.global_position
		hit = _passes(a, end, p, p + Vector3(0.0, PARTY_HEIGHT, 0.0), PARTY_BODY)
	if not hit and wall.is_empty():
		return false
	if hit and c != null:       # where it meets the creature
		end = a.lerp(end, maxf(_herd().enters(c, a, end), 0.0))
	if mi.start.distance_to(end) >= RANGE and not Spells.does(mi.get("spell", 0), "far"):
		return true
	if mi.roams and not hit:
		_bounce(mi, wall)
		return false
	if mi.has("spell"):
		if Spells.does(mi.spell, "bursts"):
			if hit and Spells.does(mi.spell, "contains"):
				creature_states.contain(c)
			_burst(mi, end)
		elif not Spells.shard(mi.spell) in [0, int(mi.object)]:     # it breaks, and is not a shard itself
			_shatter(mi, end if hit else end - mi.velocity.normalized() * MISSILE_BODY)
		elif Spells.changes(mi.spell):
			creature_states.lands(mi, end, c if hit else null)
		else:
			_spell_lands(mi, end, c if hit else null)
		return true
	explode(int(mi.object), end)
	if hit and not mi.has("harmless"):
		if mi.has("member"):
			_arrow_lands(mi, c)
		else:
			_strike_party(mi.creature, mi.index, int(mi.object))
	return true


## A missile that falls and that only a creature stops (Sparks', Rock Blast's) has landed on
## the ground or on a level floor: it no longer falls, but rolls on, slower every frame of the
## game, until it lies still (0x4624d8, 0x463005).  False if it is in the air.  Not the
## game's: on a steep square of the ground (0x462522) the game's keeps some of a fall's
## speed while the ground holds it up, which shows where it then rolls off into the air.
func _rolls(mi: Dictionary, delta: float) -> bool:
	if not mi.roams or mi.velocity.y != 0.0:
		return false
	var down := Vector3(0.0, ON_FLOOR, 0.0)
	if game.level.ground_over(mi.at - down).is_empty():
		var under: Dictionary = game.level.ray(mi.at + down, mi.at - down, true)
		if under.is_empty() or under.normal.y <= FLAT:
			return false
	mi.velocity *= pow(BOUNCE_KEEPS, delta * _herd().FRAMES)
	if mi.velocity.length() < LIES:
		mi.velocity = Vector3.ZERO
	return true


## A missile that roams meets `wall` (level.gd, ray()), which throws it back as steeply as
## it came (0x4629b4, 0x463491).  A level floor does not: one that falls lands on it, to roll
## on (_rolls), or leaps up again at LEAPS its speed if it is one that bounces (0x46293d,
## 0x462fe7); Toxic Cloud's slides on along it outdoors, on a model (0x46296e), and indoors
## keeps the way it came, so it meets the floor again and again (0x46344a) until it lies
## still.  Each time it goes slower.
func _bounce(mi: Dictionary, wall: Dictionary) -> void:
	var way: Vector3 = mi.velocity
	var off := MISSILE_BODY
	if wall.normal.y > FLAT:
		off = FLOOR_OFF
		if mi.falls:
			var up := -way.y * LEAPS
			way.y = up if mi.bounces and up >= LEAP_LEAST else 0.0
		elif not game.level.inside:
			way.y = 0.0
		if Vector2(way.x, way.z).length() < LIES:
			way = Vector3.ZERO
	else:
		way += 2.0 * maxf(absf(way.dot(wall.normal)), way.length() * BOUNCE_LEAST) * wall.normal
	mi.velocity = way * BOUNCE_KEEPS
	mi.at = wall.position + wall.normal * off


## A missile's time is over at `at` (0x46394c).  Only one that roams can then still be within
## RANGE of its start: Rock Blast's bursts there (0x45cc3f), though one of Armageddon's rocks
## hurts nobody; Toxic Cloud's and Sparks' show their explosion and hurt nobody (0x45d01f).
func _run_out(mi: Dictionary, at: Vector3) -> void:
	if not mi.roams or mi.start.distance_to(at) >= RANGE:
		return
	if Spells.does(mi.get("spell", 0), "bursts"):
		_burst(mi, at)
		return
	explode(int(mi.object), at)
	if game.sounds != null and not mi.has("harmless"):      # (the sound of spell 0, + 1, is none)
		game.sounds.play_at(Sounds.EXPLOSION, at)


## Show the explosion object `object` turns into where it stops, if it has one (the next
## object of the game's list, 0x45c88a; a shard's is the one before it, 0x45cb71): its
## pictures play once, for their time.
func explode(object: int, at: Vector3) -> void:
	var listed := _object(object)
	if not listed.has("explosion"):
		return
	var node := _show(_object(int(listed.explosion)), at)
	bursts.append({node = node, left = maxf(node.lasts(), TICK)})
	node.turn(Vector3.FORWARD, 0.0, true)


## The party's arrow reaches creature `c`: the roll to hit, by range class from where it
## was shot, then the bow's dice without the Might bonus (0x47ead0), half if the member who
## shot it is Weak.
func _arrow_lands(mi: Dictionary, c: RefCounted) -> void:
	var n: int = mi.member
	var m: Dictionary = game.team.members[n - 1]
	if m.get("ranged") == null:
		return
	var shot: float = mi.start.distance_to(c.place)
	var range_class := 1 if shot < CLOSE_SHOT else (2 if shot < MID_SHOT else 3)
	if not _hits(int(m.ranged.attack), int(_herd().kind(c).get("ac", 0)), range_class):
		return
	_wound(n, c, _weapon_damage(n, m.ranged.dice), "Phys")


## True if the segment a-b comes within `r` of the segment p-q.
static func _passes(a: Vector3, b: Vector3, p: Vector3, q: Vector3, r: float) -> bool:
	var pts := Geometry3D.get_closest_points_between_segments(a, b, p, q)
	return pts[0].distance_to(pts[1]) <= r


# ---- spells ---------------------------------------------------------------------------------

## A spell's missile that is for one creature stops at `at`, on creature `c` or, with null,
## on the ground or a wall: it turns into its explosion if it has one, with the spell's next
## sound (0x45d91b, 0x45cd5d).  A hit does the spell's damage less what the creature's
## resistance to it takes away, and pushes the creature along the missile's flight.  A spell
## that "rolls" (spells.gd, BUILT) must first roll to hit, with the member's attack for a
## shot whether it has a bow or not (0x47e810), and SKILL_ROLL more for each point of skill
## (0x431867); from afar it is no harder (docs/FORMATS.md, "the missile of Spirit Arrow").
## A miss does nothing.
func _spell_lands(mi: Dictionary, at: Vector3, c: RefCounted) -> void:
	explode(int(mi.object), at)
	play_stop(mi, at)
	if c == null or not Spells.concerns(mi.spell, _herd().kind(c)):
		return
	if Spells.does(mi.spell, "rolls"):
		var attack: int = Member.shot_attack(game.team.members[int(mi.member) - 1], game.team.rules)
		if not _hits(attack, int(_herd().kind(c).get("ac", 0)), 1, SKILL_ROLL * int(mi.skill)):
			return
	_spell_hurts(mi, c, mi.velocity.normalized())


## Ice Blast's missile breaks at `at` (0x45caa6), with the spell's next sound: from there a
## shard leaves in each of SHARD_WAYS directions but its own, level, and falls.  Each does
## the spell's damage to whom it stops on (0x45cb71), as any missile for one creature.
func _shatter(mi: Dictionary, at: Vector3) -> void:
	play_stop(mi, at)
	var ahead := Vector3(mi.velocity.x, 0.0, mi.velocity.z)
	if ahead.is_zero_approx():      # it flew straight up or down: the way the party looks, the viewer's own
		ahead = -game.player.global_transform.basis.z
	for k in range(1, SHARD_WAYS):
		launch(Spells.shard(mi.spell), at, at + ahead.rotated(Vector3.UP, k * TAU / SHARD_WAYS),
			{member = mi.member, spell = mi.spell, skill = mi.skill, mastery = mi.mastery}, SHARD_SPEED)


## A spell strikes `creatures` at once, without a missile (0x42398e, 0x424142): the explosion
## of its `object` shows at each, STRUCK_HIGH of its height up, and the spell does it its
## damage, but does not push it.  `what` is the caster and the spell, as for launch().
func strike(creatures: Array, object: int, what: Dictionary) -> void:
	for c in creatures:
		show_struck(c, object)
		_spell_hurts(what, c, Vector3.ZERO)


## Moon Ray takes `points` hit points from each of `creatures` as they are (0x429938): nobody
## resists it, no line says so and a kill brings no experience.
func drain(creatures: Array, object: int, points: int) -> void:
	for c in creatures:
		show_struck(c, object)
		_herd().wound(c, points)


## The explosion object `object` turns into shows on creature `c`, whom a spell reaches at once.
func show_struck(c: RefCounted, object: int) -> void:
	explode(object, c.place + Vector3(0.0, float(c.rec.height) * STRUCK_HIGH, 0.0))


## The sound of a spell's missile where it stops: the next one after the spell's own (0x45d99c).
func play_stop(mi: Dictionary, at: Vector3) -> void:
	if game.sounds != null:
		game.sounds.play_at(int(game.spells.entry(int(mi.spell)).sound) + 1, at)


## The spell of `what`, a missile or a caster (launch()), does its damage to creature `c`,
## half if the caster is Weak (0x4318d4), less what the creature's resistance to it takes
## away (nothing of Destroy Undead's, 0x4318f3), and pushes it the way `along` (0x431989):
## KNOCK x the damage / its full hit points, at most KNOCK_MOST, times KNOCK_SPEED metres a
## second.
func _spell_hurts(what: Dictionary, c: RefCounted, along: Vector3) -> void:
	var spell: Dictionary = game.spells.entry(int(what.spell))
	var kind: Dictionary = _herd().kind(c)
	var damage: int = game.team.weakened(int(what.member), game.spells.damage(int(what.spell), int(what.skill), int(c.hp)))
	if not Spells.does(what.spell, "undead"):
		damage = resisted(damage, resistance(kind, String(spell.resistance)))
	if damage > 0 and not _is_stone(c):
		var knock := mini(KNOCK * damage / maxi(int(kind.get("hp", 1)), 1), KNOCK_MOST)
		_hurt(int(what.member), c, damage, along * float(knock) * KNOCK_SPEED, String(spell.name))


## A missile of a spell that bursts (BUILT) does so at `at` (0x45d4dd, 0x45c996): its explosion
## shows, with the spell's next sound, and everyone within reach is hurt at once (the attack
## list, 0x430b50).  Each creature that can be hurt, whose middle is within BLAST plus its own
## radius and that sees the place, is hurt by the spell and pushed straight away from the
## place (_spell_hurts).  Every member not Dead, Stoned or Eradicated takes the whole damage
## too, Weak caster or not, less what its own resistance takes away (on_member), if the
## party is within BLAST + BLAST_PARTY and sees it.
func _burst(mi: Dictionary, at: Vector3) -> void:
	explode(int(mi.object), at)
	play_stop(mi, at)
	var herd := _herd()
	for c in herd.all.duplicate():
		if not herd.hittable(c):
			continue
		var mid: Vector3 = herd.middle(c)
		if mid.distance_to(at) >= BLAST + float(c.radius) or not _sees_burst(c.place + Vector3(0.0, BLAST_SIGHT, 0.0), at):
			continue
		var away := mid - at
		_spell_hurts(mi, c, away.normalized() if away.length_squared() > 1e-6 else Vector3.UP)
	var team: RefCounted = game.team
	var middle: Vector3 = game.player.global_position + Vector3(0.0, PARTY_HEIGHT * 0.5, 0.0)
	if middle.distance_to(at) >= BLAST + BLAST_PARTY or not _sees_burst(middle, at):
		return
	var struck := false
	for n in range(1, team.members.size() + 1):
		var m: Dictionary = team.members[n - 1]
		if team.beyond_rest(n):
			continue
		var damage: int = game.spells.damage(int(mi.spell), int(mi.skill), int(m.hp))
		team.hurt(n, on_member(n, damage, String(game.spells.entry(int(mi.spell)).resistance)), game.time)
		if not struck:
			struck = true
			var sounds: Array = m.get("struck", [108])
			game.sound(int(sounds[rng.randi() % sounds.size()]))
	if team.lost():
		party_down()


## True if no wall stands between `eye` and a burst at `at`.  The ground shields nobody, as
## in the game (level.gd, sees()).  `at` lies on what the missile burst on, so the look ends
## BURST_OFF before it.
func _sees_burst(eye: Vector3, at: Vector3) -> bool:
	return game.level.sees(eye, at.move_toward(eye, BURST_OFF), true)


# ---- the dead, and a party that is all down ------------------------------------------------

## Search the body of creature `c` (0x421670): the gold of its Treasure column, rolled now, and
## the item it carries, if the map gave it one.  The body is gone afterwards.  The item that the
## Treasure column may give by chance is not rolled here.  One that Reanimate had raised has no gold
## left (0x42926f), but still the item.
func search(c: RefCounted) -> void:
	var herd := _herd()
	var gold := 0 if c.kept.has("raised") else treasure_gold(String(herd.kind(c).get("treasure", "")))
	var carries: Dictionary = c.rec.get("carries", {})
	herd.remove(c)
	if gold == 0 and carries.is_empty():
		return
	game.sound(Sounds.GOLD)     # for gold (0x41f066) and for an item that is put away (0x47d7de)
	game.party.Gold = int(game.party.get("Gold", 0)) + gold
	if carries.is_empty():
		game.say(_text("gold") % gold)
		return
	_put_away(carries)
	game.say(_text("gold_and_item") % [gold, carries.unidentified] if gold > 0 else _text("item") % carries.unidentified)


## Pick up `thing`, a thing on the ground (0x4207fc).
func pick_up(thing: RefCounted) -> void:
	game.level.take(thing)
	game.sound(Sounds.GOLD)
	_put_away(thing.item)
	game.say(_text("item") % thing.item.unidentified, SAID)


## An item that is found goes to the party, and the seer's quest bit with it if it has one.
func _put_away(item: Dictionary) -> void:
	var number := int(item.id)
	game.items[number] = item.name
	if SEER_BITS.has(number):
		game.qbits[SEER_BITS[number]] = ""


## Whether a body or a thing on the ground at `place` is near enough for the party to have.
func in_reach(place: Vector3) -> bool:
	return place.distance_to(game.player.global_position) < SEARCH


## What the status bar says of a thing on the ground (0x41f589): from near that the party can get
## it, from further off what it is.
func words_for(thing: RefCounted) -> String:
	var name: String = thing.item.unidentified
	return _text("get") % name if in_reach(thing.place) else name


## The gold dice of a Treasure entry ("[P%][NdS][+LkKIND]", 0x446fbe), rolled.
func treasure_gold(text: String) -> int:
	var hit := RegEx.create_from_string("(\\d+)\\s*[dD]\\s*(\\d+)").search(text)
	return roll(int(hit.get_string(1)), int(hit.get_string(2))) if hit != null else 0


## Everyone is down (0x488b1b, then 0x453ce3): a week passes (0x453d87), the gold is lost, or
## half of it with a Guardian Angel (0x453dcd), every member wakes with 1 hit point, or more
## with the angel, and no condition (party.gd, revive()), and the party stands in New
## Sorpigal again, with the game's line about it.  If it fell there, the map is not loaded
## again (0x453efd): its creatures go back to where they started (0x454095), and nothing
## refills.  (The game first plays its "losegame" video; the viewer does not.)
func party_down() -> void:
	clear()
	var left: float = game.time     # the map is left as the party falls, before the week (0x453d42)
	game.pass_time(WEEK * game.DAY)
	game.level.herd.send_back()
	game.party.Gold = int(game.party.get("Gold", 0)) / 2 if game.team.active.has(ActiveSpells.OnParty.GUARDIAN_ANGEL) else 0
	game.team.revive()
	game.go(REVIVE.merged({left = left}), Callable(), true)
	game.say(_text("revived"), 4.0)
