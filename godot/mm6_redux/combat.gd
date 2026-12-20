extends Node
## Fighting, by MM6.exe's rules (docs/FORMATS.md, "Fighting"): the selected member's
## attack (Q, the game's A; or a click on a hostile creature), the blows and missiles of
## the creatures that come for the party, searching the dead, and what happens when the
## whole party is down.  What the creatures do is creatures.gd; who in the party can act,
## and their hit points, are party.gd.  This node lives in the world's viewport, so it
## stands still with the world behind the menu and the panels.

const Sounds := preload("res://sounds.gd")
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

var game: Node
var rng := RandomNumberGenerator.new()
var missiles: Array = []    # each {node, at, start, velocity, left (seconds), what it is: member n or creature c, attack}


func setup(g: Node) -> void:
	game = g
	rng.randomize()


## Forget the missiles in flight: the map they flew in is gone.
func clear() -> void:
	for mi in missiles:
		if is_instance_valid(mi.node):
			mi.node.queue_free()
	missiles.clear()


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
		team.rest(n, float(m.melee.delay))
		game.sound(int(m.melee.sound))
	elif m.get("ranged") != null:
		var cam: Camera3D = game.player.camera
		var to: Vector3 = herd.middle(c) if c != null else cam.global_position - cam.global_transform.basis.z * PICK
		shoot(n, to)
		team.rest(n, float(m.ranged.delay))
		game.sound(int(m.ranged.sound))
	else:
		# Too far, and nothing to shoot with: the member dodges and passes (0x42a1b4).
		team.rest(n, float(m.melee.delay))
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


## Damage done to creature `c` by member `n`, less what its resistance takes away; the
## status bar says so (global.txt 164 and 175) if Show Damage is on, and a kill brings
## experience.
func _wound(n: int, c: RefCounted, damage: int, type: String) -> void:
	var herd := _herd()
	damage = resisted(damage, resistance(herd.kind(c), type))
	var name: String = game.team.members[n - 1].name
	var killed: bool = herd.wound(c, damage)
	if killed:
		game.team.gain(int(herd.kind(c).get("exp", 0)))
	if game.show_damage():
		if killed:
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
	var listed: Dictionary = game.world.get("missiles", {}).get(str(object), {})
	var node: Node3D = _herd().missile(listed)
	node.position = from
	game.level.add_child(node)
	what.node = node
	what.object = object
	what.at = from
	what.start = from
	what.velocity = (to - from).normalized() * float(listed.get("speed", 6000)) / 100.0      # units a second (0x4626b2)
	what.left = float(listed.get("lifetime", 768)) * TICK
	missiles.append(what)


func _process(delta: float) -> void:
	if game == null or game.level == null or game.inside_building():
		return
	game.team.tick(delta)
	if missiles.is_empty():
		return
	delta = minf(delta, 0.1)
	var keep: Array = []
	for mi in missiles:
		if not is_instance_valid(mi.node):
			continue
		mi.left -= delta
		var to: Vector3 = mi.at + mi.velocity * delta
		if mi.left <= 0.0 or _arrive(mi, mi.at, to):
			mi.node.queue_free()
			continue
		mi.at = to
		mi.node.position = to
		_herd().turn_missile(mi.node, mi.velocity)
		keep.append(mi)
	missiles = keep


## A missile moves from `a` to `b`.  True if it met something on the way: a party's
## missile flies through the party and a creature's through creatures (0x45c670).
func _arrive(mi: Dictionary, a: Vector3, b: Vector3) -> bool:
	var wall: Dictionary = game.level.ray(a, b)
	var end: Vector3 = b if wall.is_empty() else wall.position
	var hit := false
	var c = null
	if mi.has("member"):
		c = _herd().aimed(a, end)
		hit = c != null and _herd().hittable(c)
	else:
		var p: Vector3 = game.player.global_position
		hit = _passes(a, end, p, p + Vector3(0.0, PARTY_HEIGHT, 0.0), PARTY_BODY)
	if not hit:
		return not wall.is_empty()
	if mi.start.distance_to(end) < RANGE:
		if mi.has("member"):
			_arrow_lands(mi, c)
		else:
			# Only arrows and laser bolts roll to hit; anything else always hits (0x431e5e).
			_strike_party(mi.creature, mi.index, mi.object in [500, 590])
	return true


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
	game.time += WEEK * game.DAY
	game.party.Gold = 0
	game.team.revive()
	game.go(REVIVE, Callable(), true)
	game.say(_text("revived"), 4.0)
