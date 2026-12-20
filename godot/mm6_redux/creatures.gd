extends Node3D
## The creatures of one map: what each is doing, where it walks and how it is shown.
##
## They wander the way the game makes a peaceful creature wander (`MM6.exe` 0x403b60, called
## from the loop at 0x4017a0; "Creatures that wander" in docs/FORMATS.md).  When a creature
## has finished what it was doing it either stands for a second or two (one time in four) or
## walks: towards the place it started from, give or take 22.5 degrees, for a quarter of
## the time it would need to cover its distance from there plus a random share of its range.
## So it walks to and fro through its starting place and never strays far from it.  Only
## the 30 creatures nearest the party, within 102.4 m, do this; the others stand.
##
## Not the game's:
## - A creature keeps the heading it walked in.  The game turns every creature that stands
##   or fidgets towards the party; here it turns to you only when you use it (E or a click),
##   and looks at you for a few seconds.
## - Hostile creatures wander like the peaceful ones.  The viewer has no fighting, so
##   nobody comes after the party.
## - A turn takes a moment, and a creature that meets a wall walks along it.
## - A standing creature with a fidget clip plays it half the times it stops.  The game
##   only fidgets creatures that are hostile or far away.

const ANISO := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
const L_WORLD := 1          # the level's layer of solid things
const TICK := 1.0 / 128.0   # the game's clock, in seconds
const NEAR := 102.4         # metres (10240 units) within which a creature gets to wander
const NEAR_MOST := 30       # and only this many of them, the nearest first
const ROLL_CALL := 0.25     # seconds between two looks at who is near (the game looks every tick)
const FAR_PAUSE := 2.0      # seconds a creature that is not near stands before it looks again (256 ticks)
const AROUND := 6.0         # metres within which a walking creature minds the others
const AT_HOME := 0.5        # metres: this close to where it started, a creature sets off in any direction
const TURN := TAU           # radians a second a model turns
const SET_OFF := 1.0        # radians: a model walks once it has turned this close to its heading
const STEP_UP := 0.3        # metres a walking creature steps up without help
const DROP := 0.5           # and steps down; it does not walk off anything higher
const STEEP := 0.7          # the upward part of the ground's normal below which it is too steep
const SUNK := 0.005         # metres above the sea's level up to which ground counts as under it
const WATER := 78           # "N": how the build's grid of footsteps (scene.json "steps") marks a square of water
const LOOK := 4.0           # seconds a creature looks at you after you used it
const LOOK_REACH := 8.0     # metres: further away than this it stops looking

enum { STAND, WALK, FIDGET, ATTEND }

## Calm creatures stand exactly where they were put and never act on the party: they do
## not wander, fidget or turn to look, and anything hostile added later (chasing, attacking)
## must leave them alone as well.  For tests (the quest test, runs that compare places)
## and for `-- --calm` on the command line.
static var calm := false

static var _clips = null    # monster name (lower case) -> {walking, fidget: {scene, skin}}


class Creature extends RefCounted:
	var rec: Dictionary     # the build's record of its kind
	var entry: Array        # the level's record of this one: [record, place, what is kept of it]
	var kept: Dictionary    # entry[2]: home, yaw
	var title := ""         # the name the game shows for it
	var node: Node3D        # what moves: the holder of a model's bodies, or the sprite
	var sprite: Sprite3D    # null for a model
	var views := {}         # sprite: "stand" / "walk" -> eight sides of [textures, times, frames, mirrored]
	var stand := {}         # model: {scene, skin} of the standing body
	var clips := {}         # model: "walking" / "fidget" -> {scene, skin}
	var bodies := {}        # model: "stand" / "walking" / "fidget" -> Node3D, made when first shown
	var players := {}       # model: the same -> [AnimationPlayer, clip name, length]
	var body := ""          # model: the one that is shown
	var size := 1.0         # model: the height every body is scaled to, in metres
	var lift := 0.0         # model: how far above its place the figure's feet are drawn
	var place := Vector3.ZERO
	var start := Vector3.ZERO   # where it was put down on this visit
	var home := Vector3.ZERO    # where it started; it wanders around this
	var heading := 0.0      # the way it walks or looks: a turn about y, 0 = towards +z
	var facing := 0.0       # the way it is shown, which follows the heading
	var state := STAND
	var left := 0.0         # seconds of the current state that are left
	var near := false       # one of the creatures that get to wander
	var radius := 0.0       # the game's radius of its kind, in metres
	var around: Array = []  # the creatures close enough to walk into, as of the last roll call
	var blocked := false    # its last step met something
	var side := 0           # sprite: the side it is seen from, 0 = front, 4 = back
	var shown := ""         # sprite: the animation that is showing
	var frame := -1         # sprite: its frame
	var clock := 0.0        # sprite: time into that frame


var level: Node3D
var all: Array = []         # every creature of the map
var rng := RandomNumberGenerator.new()
var _scenery: Array[RID] = []   # bodies a creature's feet do not stand on (trees and the like)
var _roll := 0.0
var _skins := {}
var _packed := {}           # scene path -> PackedScene: read when the map is set up, not when a body is first shown
var _sets := {}             # monster name -> the prepared views of its sprite
var _fits := {}             # scene path -> [scale, offset] that stands it on the ground at height 1
var _none: Array[RID] = []
var _to := Vector3.ZERO     # where the step just tried leads
var _push := Vector3.ZERO   # or, if it met something, the level direction that pushes it back


func setup(lv: Node3D, scenery: Array[RID]) -> void:
	level = lv
	_scenery = scenery
	rng.randomize()


## The creatures know each other (`around`): let go, or none of them is ever freed.
func _exit_tree() -> void:
	for c: Creature in all:
		c.around.clear()


# ---- putting one on the map ------------------------------------------------------------------

## Show the creature of a population entry [record, place] or [record, place, kept].
func add(entry: Array) -> Creature:
	var c := Creature.new()
	c.rec = entry[0]
	c.entry = entry
	if entry.size() < 3:
		entry.append({})
	c.kept = entry[2]
	c.place = entry[1]
	c.start = c.place
	if not c.kept.has("home"):
		c.kept.home = c.place
		# Any way, but the same one whenever this map is set up with this creature here.
		c.kept.yaw = fposmod(c.place.x * 12.9898 + c.place.z * 78.233, TAU)
	c.home = c.kept.home
	c.heading = c.kept.yaw
	c.facing = c.heading
	c.title = String(c.rec.get("title", c.rec.name))
	c.radius = float(c.rec.radius)
	c.left = rng.randf() * 2.0      # not all at once
	var listed = level.game.models.get(String(c.rec.monster).to_lower())
	if listed != null and _model(c, listed):
		level.creatures.append(c.node)
	else:
		_sprite(c)
		level.sprite_count += 1
	all.append(c)
	return c


## The creature of a population entry, or null.
func of(entry: Array) -> Creature:
	for c in all:
		if is_same(c.entry, entry):
			return c
	return null


func _model(c: Creature, listed: Dictionary) -> bool:
	if not ResourceLoader.exists(listed.scene):
		return false
	var frame: Dictionary = c.rec.frames[0]
	var unit: float = level.info.pixel * float(frame.scale)     # metres per sprite pixel
	c.size = float(frame.body[0]) * unit                         # the height of the sprite's drawn figure
	c.stand = listed
	c.clips = clips_of(String(c.rec.monster))
	for kind in c.clips:
		_scene(c.clips[kind].scene)
	var holder := Node3D.new()
	holder.name = c.rec.name
	c.node = holder
	if _show(c, "stand") == null:
		holder.free()
		c.node = null
		return false
	c.lift = float(frame.body[1]) * unit
	holder.position = c.place + Vector3(0.0, c.lift, 0.0)
	holder.rotation.y = c.facing
	add_child(holder)
	return true


## res://models/monsters.json: the walking and fidget clips of each creature that has them.
## A clip made on a rigged copy of the model wears that copy's texture.
static func clips_of(monster: String) -> Dictionary:
	if _clips == null:
		_clips = {}
		var path := "res://models/monsters.json"
		var listed = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if listed is Dictionary:
			for stem in listed:
				var e: Dictionary = listed[stem]
				for t in e.get("tiers", []):
					var skin: String = t.get("skin", "")
					if e.has("rigged"):
						skin = t.get("riggedSkin", skin)
					var mine := {}
					for kind in ["walking", "fidget"]:
						if e.has(kind) and ResourceLoader.exists("res://models/" + String(e[kind])):
							mine[kind] = {scene = "res://models/" + String(e[kind]),
								skin = ("res://models/" + skin) if skin != "" else ""}
					_clips[String(t.monster).to_lower()] = mine
	return _clips.get(monster.to_lower(), {})


## Make `kind` ("stand", "walking", "fidget") the body that is shown; null if there is none.
func _show(c: Creature, kind: String) -> Node3D:
	if not c.bodies.has(kind):
		var src: Dictionary = c.stand if kind == "stand" else c.clips.get(kind, {})
		c.bodies[kind] = _body(c, src, kind) if not src.is_empty() else null
	var want: Node3D = c.bodies[kind]
	if want == null:
		return null
	if c.body != kind:
		if c.body != "":
			c.bodies[c.body].visible = false
			if c.players.has(c.body):
				c.players[c.body][0].stop()
		want.visible = true
		c.body = kind
		if c.players.has(kind):
			var p: Array = c.players[kind]
			p[0].play(p[1])
	return want


## One body: the scene at the height of the sprite's drawn figure, standing on the holder's
## origin, in the texture of the creature's strength tier.
func _body(c: Creature, src: Dictionary, kind: String) -> Node3D:
	var packed := _scene(src.scene)
	if packed == null:
		return null
	var model := packed.instantiate() as Node3D
	if model == null:
		return null
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if not _fits.has(src.scene):
		var box := AABB()
		var first_box := true
		for node in meshes:
			var mi := node as MeshInstance3D
			var xf := Transform3D.IDENTITY
			var up: Node = mi
			while up != model:
				xf = (up as Node3D).transform * xf
				up = up.get_parent()
			box = xf * mi.get_aabb() if first_box else box.merge(xf * mi.get_aabb())
			first_box = false
		_fits[src.scene] = [] if first_box or box.size.y <= 0.0 else \
			[1.0 / box.size.y, Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) / box.size.y]
	var fit: Array = _fits[src.scene]
	if fit.is_empty():
		model.free()
		return null
	if src.skin != "":
		for node in meshes:
			var mi := node as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, _skin(src.skin, mi.mesh.surface_get_material(s)))
	level.add_model_relief(model, String(c.stand.scene).get_file().get_basename())
	model.scale = Vector3.ONE * (float(fit[0]) * c.size)
	model.position = fit[1] * c.size
	model.visible = false
	c.node.add_child(model)
	for node in model.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		for clip in player.get_animation_list():
			if clip == "RESET":
				continue
			var motion := player.get_animation(clip)
			if kind == "walking":
				motion.loop_mode = Animation.LOOP_LINEAR
				# The clip is made for the game's usual walking speed; a faster creature steps faster.
				player.speed_scale = clampf(float(c.rec.get("speed", 1.4)) / 1.4, 0.7, 2.0)
			c.players[kind] = [player, clip, motion.length / player.speed_scale]
			break
		if c.players.has(kind):
			break
	return model


func _scene(path: String) -> PackedScene:
	if not _packed.has(path):
		_packed[path] = load(path) as PackedScene
	return _packed[path]


func _skin(path: String, base: Material) -> Material:
	if not _skins.has(path):
		var m := base.duplicate() as BaseMaterial3D
		if m != null and ResourceLoader.exists(path):
			m.albedo_texture = load(path)
		_skins[path] = m if m != null else base
	return _skins[path]


## A creature without a model is the game's sprite.  A build that gives every side of it
## shows the side that is turned to the camera; an older one only has the front.
func _sprite(c: Creature) -> void:
	var key := String(c.rec.monster)
	if not _sets.has(key):
		var sets := {}
		var listed: Dictionary = c.rec.get("views", {})
		if listed.is_empty():
			listed = {stand = [[c.rec.frames, false]]}
		for kind in listed:
			var sides: Array = []
			for v in listed[kind]:
				var textures: Array = []
				var times: Array = []
				for fr in v[0]:
					textures.append(load("res://assets/" + fr.file))
					times.append(float(fr.time))
				sides.append([textures, times, v[0], bool(v[1])])
			sets[kind] = sides
		_sets[key] = sets
	c.views = _sets[key]
	var first: Dictionary = c.rec.frames[0]
	var s := Sprite3D.new()
	s.name = c.rec.name
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.shaded = level.inside and not first.glow
	s.modulate = Color(0.93, 0.93, 0.93)
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.alpha_scissor_threshold = 0.5
	s.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	s.texture_filter = ANISO
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.position = c.place
	c.sprite = s
	c.node = s
	add_child(s)
	_picture(c, 0.0)


# ---- what the crosshair is on ----------------------------------------------------------------

## How hostile creature `c` is, as the game's Hst: 0 never by itself, 4 hostile.  Its
## kind's value from the game's table (world.json "creatures"), until something changes it
## for this one, which it then keeps (`kept.hst`).
func hostility(c: Creature) -> int:
	if c.kept.has("hst"):
		return int(c.kept.hst)
	var kinds: Dictionary = level.game.world.get("creatures", {})
	return int(kinds.get(String(c.rec.get("monster", "")).to_lower(), {}).get("hostility", 0))


## The creature the segment from..to meets first, or null.  A creature is an upright
## cylinder for this: as tall as its figure and about as wide as its body.
func aimed(from: Vector3, to: Vector3) -> Creature:
	var along := to - from
	var flat := Vector2(along.x, along.z)
	var best: Creature = null
	var first := 2.0
	for c: Creature in all:
		var r := clampf(float(c.rec.radius) * 0.6, 0.3, 0.8)
		var rel := Vector2(from.x - c.place.x, from.z - c.place.z)
		var t := 0.0
		if rel.length_squared() > r * r:        # outside it: where the line enters the circle
			var a := flat.length_squared()
			var b := 2.0 * rel.dot(flat)
			var disc := b * b - 4.0 * a * (rel.length_squared() - r * r)
			if a < 1e-9 or disc < 0.0:
				continue
			t = (-b - sqrt(disc)) / (2.0 * a)
			if t < 0.0 or t > 1.0:
				continue
		var y := from.y + along.y * t - c.place.y
		if y < 0.0 or y > maxf(float(c.rec.height), 0.6) or t >= first:
			continue
		first = t
		best = c
	return best


## You used it: it stops and looks at you for a while.
func greet(c: Creature) -> void:
	if calm:
		return
	c.state = ATTEND
	c.left = LOOK


# ---- every frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if level == null or level.game.player == null:
		return
	delta = minf(delta, 0.1)
	var party: Vector3 = level.game.player.global_position
	if not calm:
		_roll -= delta
		if _roll <= 0.0:
			_roll = ROLL_CALL
			_call_roll(party)
		for c: Creature in all:
			_think(c, delta, party)
	var eye: Vector3 = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() != null else party
	for c: Creature in all:
		if c.sprite != null:
			c.facing = c.heading
			if c.place != c.entry[1]:
				c.sprite.position = c.place
			var to := eye - c.place
			# The side the camera sees: 0 when the creature faces it, then on in steps of 45
			# degrees as the creature turns to its left (side 2 is drawn showing its right flank).
			c.side = posmod(roundi(angle_difference(atan2(to.x, to.z), c.facing) / (TAU / 8.0)), 8)
			_picture(c, delta)
		else:
			var off := angle_difference(c.facing, c.heading)
			if absf(off) > 0.0001:
				c.facing += clampf(off, -TURN * delta, TURN * delta)
				c.node.rotation.y = c.facing
			if c.place != c.entry[1]:
				c.node.position = c.place + Vector3(0.0, c.lift, 0.0)
			var want := "stand"
			if c.state == WALK and absf(angle_difference(c.facing, c.heading)) < SET_OFF:
				want = "walking"
			elif c.state == FIDGET:
				want = "fidget"
			if want != c.body and _show(c, want) == null and c.body != "stand":
				_show(c, "stand")
		c.entry[1] = c.place
		c.kept.yaw = c.heading


## Who gets to wander: the nearest NEAR_MOST of those within NEAR of the party, measured to
## the creature's rim (MM6.exe 0x401290).
func _call_roll(party: Vector3) -> void:
	var close: Array = []
	for c: Creature in all:
		c.near = false
		var d := maxf(c.place.distance_to(party) - float(c.rec.radius), 0.0)
		if d < NEAR:
			close.append([d, c])
	close.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in mini(close.size(), NEAR_MOST):
		var c: Creature = close[k][1]
		c.near = true
		c.around.clear()
		for o: Creature in all:
			var dx := o.place.x - c.place.x
			var dz := o.place.z - c.place.z
			if dx * dx + dz * dz < AROUND * AROUND and o != c:
				c.around.append(o)


func _think(c: Creature, delta: float, party: Vector3) -> void:
	c.left -= delta
	if c.state == ATTEND:
		var to := party - c.place
		if Vector2(to.x, to.z).length_squared() > 0.04:
			c.heading = atan2(to.x, to.z)
		if c.left <= 0.0 or to.length() > LOOK_REACH:
			_stand(c, _pause())
		return
	if c.state == WALK:
		# A model turns first and then walks; the time for the walk runs meanwhile.
		if c.sprite != null or absf(angle_difference(c.facing, c.heading)) < SET_OFF:
			_walk(c, delta, party)
			if c.blocked:
				_stand(c, _pause())
				return
	if c.left > 0.0:
		return
	if c.near:
		_choose(c)
	else:
		_stand(c, FAR_PAUSE)


## One second to just under two (128 to 255 ticks).
func _pause() -> float:
	return float(128 + rng.randi() % 128) * TICK


func _stand(c: Creature, seconds: float) -> void:
	c.state = STAND
	c.left = seconds
	c.blocked = false


## Play the creature's fidget clip once, where it stands.  False if it has none.
func fidget(c: Creature) -> bool:
	if c.sprite != null or _show(c, "fidget") == null or not c.players.has("fidget"):
		return false
	c.state = FIDGET
	c.left = c.players["fidget"][2]
	c.blocked = false
	return true


## What a creature near the party does next (MM6.exe 0x403b60).
func _choose(c: Creature) -> void:
	var roam := float(c.rec.get("roam", 0.0))
	var speed := float(c.rec.get("speed", 0.0))
	var back := c.home - c.place
	var ax := absf(back.x)
	var az := absf(back.z)
	var away := maxf(ax, az) + minf(ax, az) / 2.0       # the game's quick measure of distance
	var reach := away + float(rng.randi() % 16) / 16.0 * roam
	if rng.randi() % 4 == 0 or roam <= 0.0 or speed <= 0.0:
		_stand(c, _pause())
		if c.clips.has("fidget") and rng.randi() % 2 == 0:
			fidget(c)
		return
	var way := atan2(back.x, back.z) if away > AT_HOME else rng.randf() * TAU
	c.heading = way + float(rng.randi() % 256 - 128) / 2048.0 * TAU
	c.left = reach * 32.0 / speed * TICK
	c.state = WALK
	c.blocked = false


# ---- walking ----------------------------------------------------------------------------------

func _walk(c: Creature, delta: float, party: Vector3) -> void:
	var motion := Vector3(sin(c.heading), 0.0, cos(c.heading)) * float(c.rec.speed) * delta
	if not _step(c, motion, party):
		# Met something: go along it, if that leads anywhere, and look where it goes.
		var beside := motion - _push * motion.dot(_push)
		if _push == Vector3.ZERO or beside.length() < motion.length() * 0.25:
			c.blocked = true
			return
		beside = beside.normalized() * motion.length()
		if not _step(c, beside, party):
			c.blocked = true
			return
		c.heading = atan2(beside.x, beside.z)
	c.place = _to


## Try a step of `motion`.  True: `_to` is where it leads.  False: something is in the way,
## and `_push` is the level direction that pushes the creature back (zero if there is none).
func _step(c: Creature, motion: Vector3, party: Vector3) -> bool:
	var p := c.place
	var r := clampf(float(c.rec.radius) * 0.5, 0.2, 0.6)
	var chest := Vector3(0.0, clampf(float(c.rec.height) * 0.5, 0.3, 1.0), 0.0)
	var ahead := motion.normalized()
	var wall := _cast(p + chest, p + chest + motion + ahead * r, _none)
	if not wall.is_empty():
		_push = Vector3(wall.normal.x, 0.0, wall.normal.z).normalized()
		return false
	var q := p + motion
	# Nobody walks into anybody: not closer to another creature, or to the party, than it is.
	_push = _crowded(c, q, party)
	if _push != Vector3.ZERO:
		return false
	_push = -ahead
	if c.rec.fly:       # over anything, and up with the ground where it rises
		var below := _cast(q + chest, q - Vector3(0.0, 400.0, 0.0), _scenery)
		if below.is_empty():
			return false
		_to = Vector3(q.x, maxf(q.y, below.position.y), q.z)
		return true
	# What is under the next step, looked for from chest height so that nothing low is missed:
	# no ledge, no drop, nothing steep, and outdoors no water.
	var under := _cast(q + chest, q - Vector3(0.0, DROP, 0.0), _scenery)
	if under.is_empty() or under.position.y - p.y > STEP_UP or under.normal.y < STEEP:
		return false
	# Outdoors nobody walks into water: onto the ground of a square of it (the game's coast
	# is level with its sea), or onto ground the sea covers.  One that was put down in
	# water may wade about and out.
	if not level.inside:
		var sunk: bool = under.position.y <= level.SEA + SUNK and p.y > level.SEA + SUNK
		var pool: bool = under.collider == level._terrain and _wet(q) and not _wet(p)
		if sunk or pool:
			return false
	_to = under.position
	return true


## True in a map square of water (the squares are 5.12 m; the grid is the one sounds.gd reads).
func _wet(at: Vector3) -> bool:
	if not level.info.has("steps"):
		return false
	var col := floori(at.x * 100.0 / 512.0) + 64
	var row := 63 - floori(-at.z * 100.0 / 512.0)
	return col >= 0 and col < 128 and row >= 0 and row < 128 and level.info.steps.unicode_at(row * 128 + col) == WATER


## The direction away from whoever a step to `q` would walk into, or zero.
func _crowded(c: Creature, q: Vector3, party: Vector3) -> Vector3:
	for o: Creature in c.around:
		if absf(o.place.y - q.y) > 1.5:
			continue
		var push := _gap(c.place, q, o.place, (c.radius + o.radius) * 0.5)
		if push != Vector3.ZERO:
			return push
	if absf(party.y - q.y) < 2.0:
		return _gap(c.place, q, party, c.radius * 0.5 + 0.4)
	return Vector3.ZERO


func _gap(from: Vector3, to: Vector3, other: Vector3, want: float) -> Vector3:
	var now := Vector2(to.x - other.x, to.z - other.z)
	if now.length_squared() >= want * want:
		return Vector3.ZERO
	var was := Vector2(from.x - other.x, from.z - other.z)
	if now.length_squared() >= was.length_squared():     # already inside, and getting out
		return Vector3.ZERO
	var out := was.normalized() if was.length_squared() > 1e-6 else Vector2.RIGHT
	return Vector3(out.x, 0.0, out.y)


func _cast(from: Vector3, to: Vector3, without: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, L_WORLD)
	q.exclude = without
	return get_world_3d().direct_space_state.intersect_ray(q)


# ---- a sprite's picture -------------------------------------------------------------------------

func _picture(c: Creature, delta: float) -> void:
	var kind := "walk" if c.state == WALK and c.views.has("walk") else "stand"
	var sides: Array = c.views[kind]
	var view: Array = sides[c.side if c.side < sides.size() else 0]
	var count: int = view[0].size()
	if count == 0:
		return
	if kind != c.shown:
		c.shown = kind
		c.frame = 0
		c.clock = 0.0
	else:
		c.clock += delta
		c.frame = c.frame % count
		while c.clock >= view[1][c.frame]:
			c.clock -= view[1][c.frame]
			c.frame = (c.frame + 1) % count
	var fr: Dictionary = view[2][c.frame]
	var s := c.sprite
	s.texture = view[0][c.frame]
	s.flip_h = view[3]
	s.pixel_size = level.info.pixel / level.info.factor * float(fr.scale)
	s.offset = Vector2(0.0, fr.h * level.info.factor / 2.0)     # stand on the bottom edge
