extends Node
## Fighting, by MM6.exe's rules (docs/FORMATS.md, "Fighting"): the selected member's
## attack (Q, the game's A; or a click on a hostile creature), the blows and missiles of
## the creatures that come for the party, searching the dead, and what happens when the
## whole party is down.  Also the two spells the viewer lets the party cast with its own
## keys (Shift+X Fireball, Shift+Z Meteor Shower): their missiles, explosions and pushes
## are the game's.  What the creatures do is creatures.gd; who in the party can act,
## and their hit points, are party.gd.  This node lives in the world's viewport, so it
## stands still with the world behind the menu and the panels.

const Sounds := preload("res://sounds.gd")
const Party := preload("res://party.gd")
const TICK := 1.0 / 128.0
const MELEE := 4.072        # metres (407.2 units, 0x42a19d): this near a creature's rim the member strikes
const PICK := 51.2          # the A key's reach for a creature when none is aimed at (0x42a430(5120))
const SEARCH := 5.12        # a body is searched from this near (the pick depth 512, 0x420aef)
const CLOSE_SHOT := 10.24   # a shot from nearer than this rolls to hit as a blow does (range class 1),
const MID_SHOT := 25.6      # from nearer than this one and a half times as hard (2), further twice (3)
const RANGE := 50.2         # metres (5020) a missile flies before it is gone without effect (0x45c754)
const BLOW_REACH := 51.52   # metres (5120 + 32): a creature's blow lands at the end of its swing if the party is this near (0x430b50)
const ARROW := 500          # the object the party's bows shoot (spell 100, 0x422c9a)
const PARTY_HEIGHT := 1.75  # metres: the party's arrows start at a third of it (0x422c9a), and a missile hits within it
const PARTY_BODY := 0.5     # metres from the party's middle line a missile must come to hit it (the viewer's own)
const MISSILE_START := 0.75 # share of a creature's height its missiles start at (0x401ed3)
const ROLLS := [1.0, 1.0, 1.5, 2.0]     # the roll to hit is this many times harder by range class (0x421cb0)
# What a resistance is called by the damage kind of an attack's Type column (0x447937):
# Physical, Magic, Fire, Electricity, Cold, Poison; Energy has none.
const RESIST := {ph = "phys", m = "magic", f = "fire", el = "elec", c = "cold", p = "poison"}
const IMMUNE := 200         # a resistance this high takes all damage away (0x421dc0)
# Where a party that is all down wakes up (0x453ec1): New Sorpigal, facing north.
const REVIVE := {map = "oute3", x = -9728, y = -11319, z = 160, yaw = 512}
const WEEK := 7              # days that pass while the party is down
const SAID := 2.0           # seconds a line about a hit stays in the status bar
const FIREBALL := 6         # the spells, by the game's numbers
const METEOR_SHOWER := 9
const GRAVITY := 6.4        # metres a second, every second, that a missile falls if the object list lets it (5 units a second every tick, 0x4625b2)
const BLAST := 5.12         # metres (512 units): how far a Fireball's or a meteor's explosion reaches (0x45d584, 0x45ca3d)
const BLAST_PARTY := 0.32   # the party is hit this much further off (+32, 0x430bbe); a creature its radius further
const BLAST_SIGHT := 0.5    # a creature must see the explosion from this high to be hurt (z + 50, 0x430dc2)
const KNOCK := 20           # an explosion pushes a creature it hurts at KNOCK x the damage / its full hit points (0x431989),
const KNOCK_MOST := 10      # at most this,
const KNOCK_SPEED := 0.5    # times this many metres a second (50 units, 0x431a3e)
const METEORS := [8, 12, 16]        # meteors by the caster's mastery: Normal, Expert, Master (0x43edc6)
const METEOR_HIGH := 25.0   # metres above the target the meteors start (2500 units, 0x43ee0d), and
const METEOR_HIGHER := 10.0 # up to this much higher (rand % 1000, 0x43eec6)
const METEOR_SPREAD := 512  # units: each meteor after the first falls at a spot up to this far beside the target (0x43ef8f)
const CASTER_SKILL := 10    # the viewer's caster: Fire Magic at 10, Master (the viewer's own;
const CASTER_MASTERY := 3   # the game's Zoltan starts at 1, Normal)

var game: Node
var rng := RandomNumberGenerator.new()
var missiles: Array = []    # each {node, object, at, start, velocity, left (seconds), falls, what it is: member n (with spell, skill, mastery) or creature c, attack}
var bursts: Array = []      # explosions being shown: {node, left (seconds)}


func setup(g: Node) -> void:
	game = g
	rng.randomize()


## Forget the missiles in flight and the explosions: the map they were in is gone.
func clear() -> void:
	for mi in missiles + bursts:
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
	var c = game.creature(at, PICK)
	if c == null or not herd.hittable(c):
		c = nearest_in_view()
	var party: Vector3 = game.player.global_position
	if c != null and _reach(c, party) <= MELEE:
		_blow(n, c)
		team.recover(n, float(m.melee.delay))
		game.sound(int(m.melee.sound))
	elif m.get("ranged") != null:
		var cam: Camera3D = game.player.camera
		var to: Vector3 = herd.middle(c) if c != null else cam.global_position - cam.global_transform.basis.z * PICK
		shoot(n, to)
		team.recover(n, float(m.ranged.delay))
		game.sound(int(m.ranged.sound))
	else:
		# Too far, and nothing to shoot with: the member dodges and passes (0x42a1b4).
		team.recover(n, float(m.melee.delay))
		game.sound(int(m.melee.sound))


## How far creature `c`'s rim is from the party: straight, less its radius (0x42a19d).
func _reach(c: RefCounted, party: Vector3) -> float:
	return maxf(c.place.distance_to(party) - c.radius, 0.0)


## The nearest creature in view that is not dying or dead, within PICK in front of the
## eye, as the game picks one from what it has drawn (0x42a430).  Peaceful ones too.
func nearest_in_view() -> RefCounted:
	var cam: Camera3D = game.player.camera
	var eye := cam.global_position
	var herd := _herd()
	var best: RefCounted = null
	var nearest := PICK
	for c in herd.all:
		if not herd.hittable(c):
			continue
		var mid: Vector3 = herd.middle(c)
		var depth := -(cam.global_transform.affine_inverse() * mid).z
		if depth <= 0.0 or depth >= nearest or not cam.is_position_in_frustum(mid):
			continue
		if not game.level.sees(eye, mid):
			continue
		nearest = depth
		best = c
	return best


## Member `n` strikes creature `c` (0x430e50): the roll to hit, then the weapon's dice with
## the Might bonus (0x47e410), at least 1.
func _blow(n: int, c: RefCounted) -> void:
	var m: Dictionary = game.team.members[n - 1]
	if not _hits(int(m.melee.attack), int(_herd().kind(c).get("ac", 0)), 1):
		return
	var dice: Array = m.melee.dice
	_wound(n, c, maxi(1, roll(int(dice[0]), int(dice[1])) + int(dice[2])), "Phys")


## A member's roll to hit armour class `ac` with `attack` (0x421cb0): a random number
## below AC + 2 x attack + 30 must reach AC + 15, half as much again from range class 2,
## twice as much from 3.
func _hits(attack: int, ac: int, range_class: int) -> bool:
	return rng.randi() % (ac + 2 * attack + 30) >= (ac + 15) * ROLLS[range_class]


## Damage done to creature `c` by member `n`, less what its resistance takes away.
func _wound(n: int, c: RefCounted, damage: int, type: String) -> void:
	_hurt(n, c, resisted(damage, resistance(_herd().kind(c), type)))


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


## A creature's resistance to an attack's Type ("Phys", "Fire", ...): its kind's column.
static func resistance(kind: Dictionary, type: String) -> int:
	var t := type.strip_edges().to_lower()
	for start in ["ph", "el", "p", "f", "c", "m"]:      # the game's order of tests: "ph" before "p", "el" before "e"
		if t.begins_with(start):
			return int(kind.get("resist", {}).get(RESIST[start], 0))
	return 0


## What a resistance leaves of the damage (0x421dc0): none from IMMUNE up; else it is
## halved up to four times, each time a roll below resistance + 30 reaches 30.
func resisted(damage: int, res: int) -> int:
	if res >= IMMUNE:
		return 0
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
	_strike_party(c, index, true)


## A blow or missile of creature `c` with its attack `index` reaches the party.
func _strike_party(c: RefCounted, index: int, rolls: bool) -> void:
	var team: RefCounted = game.team
	var kind: Dictionary = _herd().kind(c)
	var n: int = team.target(String(kind.get("prefers", "0")), rng)
	if n == 0:
		return
	var m: Dictionary = team.members[n - 1]
	if rolls and rng.randi() % (int(m.ac) + 2 * int(kind.get("level", 1)) + 10) + 1 <= int(m.ac) + 5:
		return     # missed (0x421d50)
	# The member's own resistance (0x47f670) leaves physical damage alone; the starting
	# party has no other resistances to roll with.
	team.hurt(n, creature_damage(kind, index))
	if rolls:
		team.stun(n)
	var struck: Array = m.get("struck", [108])
	game.sound(int(struck[rng.randi() % struck.size()]))
	if team.all_down():
		party_down()


## The end of creature `c`'s shot (0x404ed0): a missile of its Miss column flies from
## three quarters of its height at the party as it is now.
func creature_shot(c: RefCounted, index: int) -> void:
	var herd := _herd()
	var a: Dictionary = herd.kind(c).get("attacks", [])[index]
	var from: Vector3 = c.place + Vector3(0.0, float(c.rec.height) * MISSILE_START, 0.0)
	var to: Vector3 = game.player.global_position + Vector3(0.0, PARTY_HEIGHT * 0.5, 0.0)
	_launch(int(a.object), from, to, {creature = c, index = index})


## Member `n`'s bow sends an arrow towards `to`, from a third of the party's height.
func shoot(n: int, to: Vector3) -> void:
	var from: Vector3 = game.player.global_position + Vector3(0.0, PARTY_HEIGHT / 3.0, 0.0)
	_launch(ARROW, from, to, {member = n})


func _launch(object: int, from: Vector3, to: Vector3, what: Dictionary) -> void:
	var listed := _object(object)
	var node: Node3D = _herd().missile(listed)
	node.position = from
	game.level.add_child(node)
	what.node = node
	what.object = object
	what.at = from
	what.start = from
	what.velocity = (to - from).normalized() * float(listed.get("speed", 6000)) / 100.0      # units a second (0x4626b2)
	what.left = float(listed.get("lifetime", 768)) * TICK
	what.falls = bool(listed.get("gravity", false))
	missiles.append(what)


## Object `object`'s entry of world.json "missiles", or {}.
func _object(object: int) -> Dictionary:
	return game.world.get("missiles", {}).get(str(object), {})


func _process(delta: float) -> void:
	if game == null or game.level == null or game.inside_building():
		return
	game.team.tick(delta)
	if missiles.is_empty() and bursts.is_empty():
		return
	delta = minf(delta, 0.1)
	var keep: Array = []
	for mi in missiles.duplicate():
		if not is_instance_valid(mi.node):
			continue
		mi.left -= delta
		if mi.falls:
			mi.velocity.y -= GRAVITY * delta
		var to: Vector3 = mi.at + mi.velocity * delta
		if mi.left <= 0.0 or _arrive(mi, mi.at, to):
			mi.node.queue_free()
			continue
		mi.at = to
		mi.node.position = to
		_herd().turn_missile(mi.node, mi.velocity, delta)
		keep.append(mi)
	# A missile's burst may have ended the map's missiles (the party down: clear()).
	missiles = keep if not missiles.is_empty() else []
	var showing: Array = []
	for b in bursts:
		if not is_instance_valid(b.node):
			continue
		b.left -= delta
		if b.left <= 0.0:
			b.node.queue_free()
			continue
		_herd().turn_missile(b.node, Vector3.FORWARD, delta, true)
		showing.append(b)
	bursts = showing


## A missile moves from `a` to `b`.  True if it met something on the way: a party's
## missile flies through the party and a creature's through creatures (0x45c670), and a
## meteor falls through creatures too (0x45c984).  Where it stops it turns into its
## explosion, unless it had flown further than RANGE (0x45c754).
func _arrive(mi: Dictionary, a: Vector3, b: Vector3) -> bool:
	var wall: Dictionary = game.level.ray(a, b)
	var end: Vector3 = b if wall.is_empty() else wall.position
	var hit := false
	var c = null
	if mi.has("member"):
		if mi.get("spell", 0) != METEOR_SHOWER:
			c = _herd().aimed(a, end)
			hit = c != null and _herd().hittable(c)
	else:
		var p: Vector3 = game.player.global_position
		hit = _passes(a, end, p, p + Vector3(0.0, PARTY_HEIGHT, 0.0), PARTY_BODY)
	if not hit and wall.is_empty():
		return false
	if hit and c != null:       # where it meets the creature
		end = a.lerp(end, maxf(_herd().enters(c, a, end), 0.0))
	if mi.start.distance_to(end) >= RANGE:
		return true
	if mi.has("spell"):
		_burst(mi, end)
		return true
	_explode(int(mi.object), end)
	if hit:
		if mi.has("member"):
			_arrow_lands(mi, c)
		else:
			# Only arrows and laser bolts roll to hit; anything else always hits (0x431e5e).
			_strike_party(mi.creature, mi.index, mi.object in [500, 590])
	return true


## Show the explosion object `object` turns into where it stops, if it has one (the next
## object of the game's list, 0x45c88a): its pictures play once, for their time.
func _explode(object: int, at: Vector3) -> void:
	var listed := _object(object)
	if not listed.has("explosion"):
		return
	var node: Sprite3D = _herd().missile(_object(int(listed.explosion)))
	node.position = at
	game.level.add_child(node)
	bursts.append({node = node, left = maxf(_herd().missile_time(node), TICK)})
	_herd().turn_missile(node, Vector3.FORWARD, 0.0, true)


## The party's arrow reaches creature `c`: the roll to hit, by range class from where it
## was shot, then the bow's dice without the Might bonus (0x47ead0).
func _arrow_lands(mi: Dictionary, c: RefCounted) -> void:
	var n: int = mi.member
	var m: Dictionary = game.team.members[n - 1]
	if m.get("ranged") == null:
		return
	var shot: float = mi.start.distance_to(c.place)
	var range_class := 1 if shot < CLOSE_SHOT else (2 if shot < MID_SHOT else 3)
	if not _hits(int(m.ranged.attack), int(_herd().kind(c).get("ac", 0)), range_class):
		return
	var dice: Array = m.ranged.dice
	_wound(n, c, maxi(1, roll(int(dice[0]), int(dice[1])) + int(dice[2])), "Phys")


## True if the segment a-b comes within `r` of the segment p-q.
static func _passes(a: Vector3, b: Vector3, p: Vector3, q: Vector3, r: float) -> bool:
	var pts := Geometry3D.get_closest_points_between_segments(a, b, p, q)
	return pts[0].distance_to(pts[1]) <= r


# ---- spells ---------------------------------------------------------------------------------

## The viewer's own keys Shift+X and Shift+Z: the selected member (or else the first who can
## act) casts `spell`, Fireball or Meteor Shower, as a Master of Fire Magic at skill
## CASTER_SKILL, whatever its own skills, spell points and recovery.  The target is the
## creature aimed at, or else the nearest one in view, as for an attack.  Everything after
## the cast is the game's: the missile, its burst, and what the burst does (_burst).
func cast(spell: int) -> void:
	var team: RefCounted = game.team
	var herd := _herd()
	var n: int = team.selected
	for k in team.members.size():
		if n == 0 and team.able(k + 1):
			n = k + 1
	var listed: Dictionary = game.world.get("spells", {}).get(str(spell), {})
	if n == 0 or herd == null or listed.is_empty() or _object(int(listed.object)).is_empty():
		return
	if spell == METEOR_SHOWER and game.level.inside:
		game.say(_text("no_meteors"), SAID)     # the game's line; it does not cast (0x43ede4)
		return
	var c = game.creature(null, PICK)
	if c == null or not herd.hittable(c):
		c = nearest_in_view()
	var what := {member = n, spell = spell, skill = CASTER_SKILL, mastery = CASTER_MASTERY}
	if spell == METEOR_SHOWER:
		_meteors(int(listed.object), c.place if c != null else _aimed_at(), what)
	else:
		var cam: Camera3D = game.player.camera
		var to: Vector3 = herd.middle(c) if c != null else cam.global_position - cam.global_transform.basis.z * PICK
		_launch(int(listed.object), game.player.global_position + Vector3(0.0, PARTY_HEIGHT / 3.0, 0.0), to, what)
	game.sound(int(listed.sound))


## Where the crosshair (or the free pointer) meets the world, within PICK; or that far ahead.
func _aimed_at() -> Vector3:
	var ray: Array = game.aim(null, PICK)
	if ray.is_empty():
		var cam: Camera3D = game.player.camera
		ray = [cam.global_position, cam.global_position - cam.global_transform.basis.z * PICK]
	var hit: Dictionary = game.level.ray(ray[0], ray[1])
	return ray[1] if hit.is_empty() else hit.position


## Meteor Shower (0x43edc6): by the caster's mastery 8, 12 or 16 meteors, all from 25 to
## 35 m straight above the target, the first falling at the target and each of the others
## at a spot up to 5.12 m beside it.  The meteors fall on their way (they have no
## no-gravity flag) and burst where they land.
func _meteors(object: int, target: Vector3, what: Dictionary) -> void:
	var count: int = METEORS[clampi(int(what.mastery), 1, METEORS.size()) - 1]
	var beside := Vector3.ZERO
	for k in count:
		var from := target + Vector3(0.0, METEOR_HIGH + float(rng.randi() % 1000) / 100.0, 0.0)
		_launch(object, from, target + beside, what.duplicate())
		beside = Vector3(float(rng.randi() % (2 * METEOR_SPREAD) - METEOR_SPREAD), 0.0,
			float(rng.randi() % (2 * METEOR_SPREAD) - METEOR_SPREAD)) / 100.0


## A spell's damage (0x47f0a0): Fireball 1-6 for each point of skill (0x47f10a), a meteor 8
## plus the skill (0x47f165).
func spell_damage(spell: int, skill: int) -> int:
	match spell:
		FIREBALL:
			return roll(skill, 6)
		METEOR_SHOWER:
			return 8 + skill
	return 0


## A Fireball or a meteor bursts at `at` (0x45d4dd, 0x45c996): its explosion shows, with
## the spell's next sound, and everyone within reach is hurt at once (the attack list,
## 0x430b50).  Each creature that can be hurt, whose middle is within BLAST plus its own
## radius and that sees the place, takes the spell's damage, less its fire resistance, and
## is pushed straight away from the place (0x431989): KNOCK x the damage / its full hit
## points, at most KNOCK_MOST, times KNOCK_SPEED metres a second.  Every member of the party
## who is not dead takes the damage too if the party is within BLAST + BLAST_PARTY and sees it.
func _burst(mi: Dictionary, at: Vector3) -> void:
	_explode(int(mi.object), at)
	var listed: Dictionary = game.world.get("spells", {}).get(str(mi.spell), {})
	if game.sounds != null and listed.has("sound"):
		game.sounds.play_at(int(listed.sound) + 1, at)
	var herd := _herd()
	for c in herd.all.duplicate():
		if not herd.hittable(c):
			continue
		var mid: Vector3 = herd.middle(c)
		if mid.distance_to(at) >= BLAST + float(c.radius) or not game.level.sees(c.place + Vector3(0.0, BLAST_SIGHT, 0.0), at):
			continue
		var damage := resisted(spell_damage(int(mi.spell), int(mi.skill)), resistance(herd.kind(c), "Fire"))
		if damage <= 0:
			continue
		var away := mid - at
		away = away.normalized() if away.length_squared() > 1e-6 else Vector3.UP
		var knock := mini(KNOCK * damage / maxi(int(herd.kind(c).get("hp", 1)), 1), KNOCK_MOST)
		_hurt(int(mi.member), c, damage, away * float(knock) * KNOCK_SPEED, String(listed.get("name", "")))
	var team: RefCounted = game.team
	var middle: Vector3 = game.player.global_position + Vector3(0.0, PARTY_HEIGHT * 0.5, 0.0)
	if middle.distance_to(at) >= BLAST + BLAST_PARTY or not game.level.sees(at, middle):
		return
	var struck := false
	for n in range(1, team.members.size() + 1):
		var m: Dictionary = team.members[n - 1]
		if m.down == Party.DEAD:
			continue
		team.hurt(n, spell_damage(int(mi.spell), int(mi.skill)))
		if not struck:
			struck = true
			var sounds: Array = m.get("struck", [108])
			game.sound(int(sounds[rng.randi() % sounds.size()]))
	if team.all_down():
		party_down()


# ---- the dead, and a party that is all down ------------------------------------------------

## Search the body of creature `c` (0x421670): the gold of its Treasure column, rolled now.
## The body is gone afterwards.  The item it may carry is not rolled here.
func search(c: RefCounted) -> void:
	var herd := _herd()
	var gold := treasure_gold(String(herd.kind(c).get("treasure", "")))
	herd.remove(c)
	if gold > 0:
		game.party.Gold = int(game.party.get("Gold", 0)) + gold
		game.sound(Sounds.GOLD)
		game.say(_text("gold") % gold)


## The gold dice of a Treasure entry ("[P%][NdS][+LkKIND]", 0x446fbe), rolled.
func treasure_gold(text: String) -> int:
	var hit := RegEx.create_from_string("(\\d+)\\s*[dD]\\s*(\\d+)").search(text)
	return roll(int(hit.get_string(1)), int(hit.get_string(2))) if hit != null else 0


## Everyone is down (0x488b1b, then 0x453ce3): a week passes (0x453d87), the gold is lost,
## every member wakes with 1 hit point and no condition, and the party stands in New
## Sorpigal again, with the game's line about it.  (The game first plays its "losegame"
## video; the viewer does not.)
func party_down() -> void:
	clear()
	game.pass_time(WEEK * game.DAY)
	game.party.Gold = 0
	game.team.revive()
	game.go(REVIVE, Callable(), true)
	game.say(_text("revived"), 4.0)
