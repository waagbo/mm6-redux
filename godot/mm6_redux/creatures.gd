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
## A hostile one of those within 51.2 m of the party comes for it instead (0x402135, "Fighting"
## in docs/FORMATS.md): straight at it from close by, in zig-zags from further, at twice its
## walking speed; it strikes when it is within 3 m and its recovery has run out, and the blow
## lands when its swing ends.  One that shoots does so from wherever it sees the party, and
## goes round the party while it recovers.  A hit turns a creature and its kind round it
## hostile and makes it stagger; low on hit points it runs, and at none it dies and leaves a
## body that can be searched.  A kind without a picture of a dead one leaves none: it is gone
## once it has died, and an item it carries falls to the ground.  combat.gd does the rolls.
##
## A spell can put a creature into a state for a while (`states`; "Creature states" in
## docs/FORMATS.md).  A stone or paralysed one is held: it does nothing, its picture stands still
## and its time with it.  A charmed one is peaceful, one that is afraid runs from the party, a slow
## one walks and recovers at half its speed, and a shrunk one is drawn small and sounds high.
## What Curse and Shrinking Ray do to its attacks is combat.gd's.
##
## Reanimate has a dead one rise (`raise`): it gets up by its dying run backwards, whole and as
## hostile as its kind.
##
## Whoever is alive and not held goes back to where it started, whole and as peaceful as its kind, as the
## party comes to the map, when Exit or Esc passes more than four hours of a rest or a wait, and
## when the whole party has fallen (0x408f80, `send_back`).
##
## Not the game's:
## - A creature keeps the heading it walked in.  The game turns every creature that stands
##   or fidgets towards the party; here it turns to you only when you use it (E or a click),
##   and looks at you for a few seconds.
## - Creatures cast no spells: one whose roll picks its spell (Use%) makes its first attack.  So
##   Feeblemind, which keeps the game's from casting, changes nothing yet.
## - A turn takes a moment, and a creature that meets a wall walks along it.
## - Whoever goes back faces one of the ways the game rolls.  In the game a creature that has a
##   way of its own faces that (+ 0x6c); the viewer has no such creatures yet.
## - A flyer that fell because it was held, or dead, goes on along the ground once it is free or
##   raised.
## - A standing creature with a fidget clip plays it half the times it stops.  The game
##   only fidgets creatures that are hostile or far away.
## - A model creature with a skeleton that is killed falls as a ragdoll (`_ragdoll`) instead of
##   playing its death clip, and lies as it fell.  The push of an explosion that throws it is the
##   game's (combat.gd, `_burst`); any other death topples it away from the party.  Raised, it
##   leaves the pose it fell in for that of its death clip while that runs backwards (`_get_up`).
## - A devil with a model falls like this too, and is gone once it has died.  The game's pictures
##   show it burn up.

const ActiveSpells := preload("res://active_spells.gd")
const OnCreature := ActiveSpells.OnCreature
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
const ENGAGE := 51.2        # metres (5120 units) to its rim within which a hostile creature deals with the party (0x402135)
const STRIKE_REACH := 3.072 # metres (307.2) to its rim: near enough for a blow
const STRAIGHT := 10.24     # metres (1024): nearer, it comes straight at the party; further, in zig-zags
const KIN := 40.96          # metres (4096): a creature that is hit turns its own kind hostile this far round (0x432550)
const FLEE_AT := {wimp = 0.4, normal = 0.2, aggress = 0.1}  # share of its hit points below which it runs (0x4b9320-0x4b9330)
const REAL_TIME := 128.0 / 60.0     # ticks per point of the game's delays in real time (2.1333)
const PEASANTS := [40, 41, 44]      # kinds ((number - 1) / 3) of plain peasants, who stand together when one is hit
const LYING := 0.6          # metres: how tall a body on the ground is, for aiming at it
const AT_BAY := 256         # ticks, and up to as many more, that one that would run stands or fidgets with the party in reach (0x402dd0)
const SLOW := 0.5           # a slow creature walks at this share of its speed (0x4616ef),
const SLOW_RECOVERY := 2.0  # and takes this many times as long to recover (0x404522)
const HIGH := [1.0, 1.0, 1.5, 2.0, 2.5]     # the pitch of a creature's sounds by how many times it is shrunk (0x8133, 0xac44 and 0xd755 for 22050, 0x4036a7)
const HURRY := 2.0          # creatures that pursue or flee walk this many times faster (0x4616db),
const FASTEST := 10.0       # but not faster than this, in metres a second (1000 units)
const HOSTILE := 4          # the game's Hst for a creature that attacks the party
const FROM_FALLEN := 0.8    # the share of its getting up in which a model leaves the pose its ragdoll fell in, the viewer's own
const GRAVITY := 6.4        # metres a second, every second, that a pushed creature falls (5 units a second every tick, 0x460b23)
const DAMP := 55000.0 / 65536.0     # what a push keeps of its speed each frame of the game (0x461855) ...
const FRAMES := 30.0        # ... of which the viewer counts this many a second (the viewer's own)
const SHAKEN := 0.1         # seconds a creature staggers on after Armageddon last threw it about, the viewer's own
const STILL := 0.05         # metres a second below which a push has died away
const L_LIMP := 16          # the layer of a ragdoll's bodies: they lie on the world, and nothing looks for them
const TOPPLE := 2.0         # metres a second the top of a creature that no explosion throws falls away from the party with, its feet none
const RESTING := 0.1        # metres a second below which every body of a ragdoll has to stay ...
const REST_FOR := 0.5       # ... for this many seconds before it is left as it lies
const LIMP_MOST := 10.0     # seconds after which it is left as it lies even so
const LIMB := 0.12          # a bone at least this share of its skeleton's size long is a body of the ragdoll
const LIMB_WIDTH := 0.25    # a limb's body is this share of its length thick, the trunk's (the root's) TRUNK_WIDTH
const TRUNK_WIDTH := 0.3
const HELD := 0.1           # skin of a hand this share of the skeleton's size beyond its arm is something it holds
const HELD_STEP := 4        # every so many points of the skin are looked at for that
const SWING := 75.0         # degrees a ragdoll's limb bends from where it was at the joint, and
const TWIST := 30.0         # turns about itself

enum { STAND, WALK, FIDGET, ATTEND, PURSUE, FLEE, STRIKE, SHOOT, STUNNED, DYING, DEAD, RISING }

## Calm creatures stand exactly where they were put and never act on the party: they do
## not wander, fidget, turn to look, chase or attack.  Hit, they still stagger and die.
## For tests (the quest test, runs that compare places) and for `-- --calm` on the command
## line.
static var calm := false

## A truce: hostile creatures wander like the peaceful ones and leave the party alone, as
## they did before the viewer could fight.  For the self-test, outside its fighting checks.
static var truce := false

static var _clips = null    # monster name (lower case) -> {walking, fidget, attack, flinch, death: {scene, skin}}


class Creature extends RefCounted:
	var rec: Dictionary     # the build's record of its kind
	var entry: Array        # the level's record of this one: [record, place, what is kept of it]
	var kept: Dictionary    # entry[2]: home, yaw, states
	var states: ActiveSpells    # what the spells have made of it: its places OnCreature (kept.states)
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
	var kind := {}          # its row of the game's monster table (world.json "creatures")
	var hp := 0             # hit points left
	var recovery := 0.0     # seconds before it can attack again
	var aim := 0            # the attack it has chosen: 0 its first, 1 its second
	var fighting := false   # it is near the party and dealing with it
	var push := Vector3.ZERO    # metres a second an explosion pushes it with, dying away (combat.gd)
	var ragdoll: PhysicalBoneSimulator3D = null     # model: the physics that has its body, once an explosion killed it
	var trunk: PhysicalBone3D = null    # the ragdoll's root body, which `place` follows
	var trunk_was := Vector3.ZERO       # where that was a frame ago
	var limp_for := 0.0     # seconds it has been a ragdoll
	var still_for := 0.0    # seconds all of it has lain still
	var small := 1.0        # the share of its size it is drawn at: less when it is shrunk
	var was_held := false   # model: its clip stands still, because it is held
	var stone := ""         # model: the body that is shown as stone
	var wore: Array = []    # and what that wore before: [mesh, surface, material]
	var fallen := {}        # model: how it lay as it began to rise: bone -> [turn, move] from its death clip's last pose to that

	## How many times it is shrunk: 1 if it is not.
	func shrunk() -> int:
		return maxi(states.power(OnCreature.SHRUNK), 1)


var level: Node3D
var all: Array = []         # every creature of the map
var rng := RandomNumberGenerator.new()
var _scenery: Array[RID] = []   # bodies a creature's feet do not stand on (trees and the like)
var _roll := 0.0
var _skins := {}
var _stones := {}           # a sprite's picture -> the same in stone
var _packed := {}           # scene path -> PackedScene: read when the map is set up, not when a body is first shown
var _sets := {}             # monster name -> the prepared views of its sprite
var _fits := {}             # scene path -> [scale, offset] that stands it on the ground at height 1
var _hands := {}            # scene path -> what its hands hold: {bone of the arm: points round it, in the bone's frame}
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
		# Any way, but the same one whenever the map is filled with this creature here.
		c.kept.yaw = fposmod(c.place.x * 12.9898 + c.place.z * 78.233, TAU)
	if not c.kept.has("states"):
		c.kept.states = ActiveSpells.new()
	c.states = c.kept.states
	c.home = c.kept.home
	c.heading = c.kept.yaw
	c.facing = c.heading
	c.title = String(c.rec.get("title", c.rec.name))
	c.radius = float(c.rec.radius)
	c.left = rng.randf() * 2.0      # not all at once
	c.kind = level.game.world.get("creatures", {}).get(String(c.rec.get("monster", "")).to_lower(), {})
	c.hp = int(c.kept.get("hp", full_hp(c)))
	var listed = level.game.models.get(String(c.rec.monster).to_lower())
	if listed != null and _model(c, listed):
		level.creatures.append(c.node)
	else:
		_sprite(c)
		level.sprite_count += 1
	if c.kept.get("dead", false):       # a body, as it was left
		c.state = DEAD
		if c.sprite == null and not _lie(c):
			c.kept.erase("lies")
			_lie_as_clip(c)
	all.append(c)
	return c


## Every living creature is back where it started, with its full hit points, standing, and turned
## one of the 256 ways the game rolls; and every creature is as hostile as its kind is
## (0x408f80, docs/FORMATS.md, "Creatures go back").  The dead stay where they fell, and those
## that are held as they are.
func send_back() -> void:
	for c: Creature in all:
		c.kept.erase("hst")
		if not hittable(c):
			continue
		c.kept.erase("hp")
		c.hp = full_hp(c)
		c.push = Vector3.ZERO
		c.fighting = false
		_stand(c, rng.randf() * 2.0)    # not all at once, as in add()
		var way := float(256 + rng.randi() % 256) / 2048.0 * TAU
		c.heading = atan2(cos(way), -sin(way))
		c.facing = c.heading
		c.kept.yaw = c.heading
		c.place = c.home
		c.start = c.home
		c.entry[1] = c.home
		c.node.position = _drawn_at(c)
		if c.sprite == null:
			c.node.rotation.y = c.facing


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
	holder.position = _drawn_at(c)
	holder.rotation.y = c.facing
	add_child(holder)
	return true


## res://models/monsters.json: the walking, fidget, attack, flinch and death clips of each
## creature that has them.  A clip made on a rigged copy of the model wears that copy's
## texture.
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
					for kind in ["walking", "running", "fidget", "attack", "flinch", "death"]:
						if e.has(kind) and ResourceLoader.exists("res://models/" + String(e[kind])):
							mine[kind] = {scene = "res://models/" + String(e[kind]),
								skin = ("res://models/" + skin) if skin != "" else ""}
					_clips[String(t.monster).to_lower()] = mine
	return _clips.get(monster.to_lower(), {})


## Make `kind` ("stand", "walking", "fidget", "attack", "flinch", "death") the body that is
## shown, its clip from the start; null if there is none.
func _show(c: Creature, kind: String) -> Node3D:
	var want := _made(c, kind)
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


## The body `kind`, made when it is first asked for; null if there is none.
func _made(c: Creature, kind: String) -> Node3D:
	if not c.bodies.has(kind):
		var src: Dictionary = c.stand if kind == "stand" else c.clips.get(kind, {})
		c.bodies[kind] = _body(c, src, kind) if not src.is_empty() else null
	return c.bodies[kind]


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
			elif kind == "running":
				motion.loop_mode = Animation.LOOP_LINEAR
			elif kind in ["attack", "flinch", "death"]:
				motion.loop_mode = Animation.LOOP_NONE      # once, and a body keeps its last pose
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
	level.light_picture(s, first.glow)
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
## for this one, which it then keeps (`kept.hst`); and 0 while it is charmed.
func hostility(c: Creature) -> int:
	if c.states.has(OnCreature.CHARMED):
		return 0
	if c.kept.has("hst"):
		return int(c.kept.hst)
	var kinds: Dictionary = level.game.world.get("creatures", {})
	return int(kinds.get(String(c.rec.get("monster", "")).to_lower(), {}).get("hostility", 0))


## The creature the segment from..to meets first, or null.  A creature is an upright
## cylinder for this: as tall as its figure and about as wide as its body.
func aimed(from: Vector3, to: Vector3) -> Creature:
	var best: Creature = null
	var first := 2.0
	for c: Creature in all:
		var t := enters(c, from, to)
		if t >= 0.0 and t < first:
			first = t
			best = c
	return best


## How far along the segment from..to (0 to 1) it enters creature `c`'s cylinder, or -1.  It
## enters only one whose middle is still before it, by a unit (0x45ef1e): what flies off
## from a creature's edge does not meet it.
func enters(c: Creature, from: Vector3, to: Vector3) -> float:
	var along := to - from
	var flat := Vector2(along.x, along.z)
	var r := clampf(float(c.rec.radius) * 0.6, 0.3, 0.8)
	var rel := Vector2(from.x - c.place.x, from.z - c.place.z)
	if rel.dot(flat) > -0.01 * flat.length():
		return -1.0
	var t := 0.0
	if rel.length_squared() > r * r:        # outside it: where the line enters the circle
		var a := flat.length_squared()
		var b := 2.0 * rel.dot(flat)
		var disc := b * b - 4.0 * a * (rel.length_squared() - r * r)
		if a < 1e-9 or disc < 0.0:
			return -1.0
		t = (-b - sqrt(disc)) / (2.0 * a)
		if t < 0.0 or t > 1.0:
			return -1.0
	var y := from.y + along.y * t - c.place.y
	var tall := maxf(float(c.rec.height), 0.6) if alive(c) else LYING
	return t if y >= 0.0 and y <= tall else -1.0


## You used it: it stops and looks at you for a while.
func greet(c: Creature) -> void:
	if calm or is_held(c) or c.state == RISING:
		return
	c.state = ATTEND
	c.left = LOOK


# ---- every frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if level == null or level.game.player == null or level.game.inside_building():
		return      # inside a building time stands still outside
	delta = minf(delta, 0.1)
	var party: Vector3 = level.game.player.global_position
	if not calm:
		_roll -= delta
		if _roll <= 0.0:
			_roll = ROLL_CALL
			_call_roll(party)
	for c: Creature in all.duplicate():
		if c.states.run_out(level.game.time).has(OnCreature.CHARMED):
			c.kept.erase("hst")     # it is as hostile as its kind again
		_think(c, delta, party)
	var eye: Vector3 = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() != null else party
	for c: Creature in all:
		if c.ragdoll != null:
			_limp(c, delta)
		elif c.push != Vector3.ZERO or (c.rec.fly and is_held(c)):
			_drift(c, delta)
		c.small = 1.0 / c.shrunk() if c.ragdoll == null else c.small
		if c.sprite != null:
			c.facing = c.heading
			if c.place != c.entry[1]:
				c.sprite.position = c.place
			var to := eye - c.place
			# The side the camera sees: 0 when the creature faces it, then on in steps of 45
			# degrees as the creature turns to its left (side 2 is drawn showing its right flank).
			c.side = posmod(roundi(angle_difference(atan2(to.x, to.z), c.facing) / (TAU / 8.0)), 8)
			_picture(c, delta)
		elif c.ragdoll == null and not c.kept.has("lies"):
			var off := angle_difference(c.facing, c.heading)
			if absf(off) > 0.0001:
				c.facing += clampf(off, -TURN * delta, TURN * delta)
				c.node.rotation.y = c.facing
			if c.place != c.entry[1]:
				c.node.position = _drawn_at(c)
			var want := "stand"
			if (c.state == WALK or c.state == PURSUE or c.state == FLEE) and absf(angle_difference(c.facing, c.heading)) < SET_OFF:
				want = "running" if c.state != WALK and c.clips.has("running") else "walking"
			elif c.state == FIDGET:
				want = "fidget"
			elif c.state == STRIKE or c.state == SHOOT:
				want = "attack"
			elif c.state == STUNNED:
				want = "flinch"
			elif c.state == DYING or c.state == DEAD or c.state == RISING:
				want = "death"
			if want != c.body and _show(c, want) == null and c.body != "stand":
				_show(c, "stand")
			if c.state == RISING and c.body == "death":
				_get_up(c)
		if c.sprite == null:
			_show_states(c)
		c.entry[1] = c.place
		c.kept.yaw = c.heading


## Where a model's holder stands: its lowest point is `lift` above its place.
func _drawn_at(c: Creature) -> Vector3:
	return c.place + Vector3(0.0, c.lift * c.small, 0.0)


## A model as its states make it look: small when it is shrunk (0x433d66), its clip still at its
## start when it is held (0x433be6), and grey when it is stone (0x434886).
func _show_states(c: Creature) -> void:
	if not is_equal_approx(c.node.scale.x, c.small):
		c.node.scale = Vector3.ONE * c.small
		c.node.position = c.place + c.kept.lies.from_place * c.small if c.kept.has("lies") else _drawn_at(c)
	var held := is_held(c)
	if c.players.has(c.body):
		var player: AnimationPlayer = c.players[c.body][0]
		if held and player.is_playing():
			player.seek(0.0, true)
			player.pause()
		elif c.was_held and not held and alive(c):
			player.play(c.players[c.body][1])
	c.was_held = held
	var stone := c.body if c.states.has(OnCreature.STONED) else ""
	if stone == c.stone:
		return
	for was in c.wore:
		was[0].set_surface_override_material(was[1], was[2])
	c.wore.clear()
	c.stone = stone
	if stone != "":
		for mi: MeshInstance3D in c.bodies[stone].find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				c.wore.append([mi, s, mi.get_surface_override_material(s)])
				mi.set_surface_override_material(s, _in_stone(mi.get_active_material(s) as BaseMaterial3D))


## Material `m` of a model as stone.
func _in_stone(m: BaseMaterial3D) -> ShaderMaterial:
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://shaders/stone.gdshader")
	if m != null:
		stone.set_shader_parameter("picture", m.albedo_texture)
		if m.normal_enabled:
			stone.set_shader_parameter("relief", m.normal_texture)
			stone.set_shader_parameter("relief_depth", m.normal_scale)
	return stone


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
			if dx * dx + dz * dz < AROUND * AROUND and o != c and alive(o):      # bodies are walked over
				c.around.append(o)


func _think(c: Creature, delta: float, party: Vector3) -> void:
	if is_held(c):      # the game's loop passes it over (0x401d7e): its time stands still
		return
	c.left -= delta
	c.recovery = maxf(c.recovery - delta, 0.0)
	match c.state:
		DEAD:
			return
		DYING:
			if c.left <= 0.0:
				died(c)
			return
		RISING:
			if c.left > 0.0:
				return
			_stand(c, 0.0)
		STUNNED:
			if c.left > 0.0:
				return
			_stand(c, 0.0)
		STRIKE, SHOOT:
			var to := party - c.place
			c.heading = atan2(to.x, to.z)
			if c.left > 0.0:
				return
			_strike_lands(c)
	if calm:
		return
	if c.near and c.states.has(OnCreature.AFRAID):      # before anything else it may want (0x402078)
		c.fighting = false
		_run_away(c, delta, party)
		return
	if c.near and hostility(c) == HOSTILE and not truce and _fight(c, delta, party):
		return
	c.fighting = false
	if c.state == PURSUE or c.state == FLEE:      # out of the fight: back to wandering
		_stand(c, _pause())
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


# ---- fighting ----------------------------------------------------------------------------------

## Its row of the game's monster table, or {} for a kind the build does not list.
func kind(c: Creature) -> Dictionary:
	return c.kind


func full_hp(c: Creature) -> int:
	return int(c.kind.get("hp", 1))


func alive(c: Creature) -> bool:
	return c.state != DYING and c.state != DEAD


## Stone or paralysed: it does nothing until that is over, and its time stands still.
func is_held(c: Creature) -> bool:
	return c.states.has(OnCreature.STONED) or c.states.has(OnCreature.PARALYSED)


## Can be attacked: not dying, dead or searched, and not held (0x409170).
func hittable(c: Creature) -> bool:
	return alive(c) and not is_held(c)


## A spell of a caster with `mastery` puts creature `c` into `state` until `until`, as strong as
## `power` says.  One it turns to stone or paralyses stands (0x45d82d).
func put_into(c: Creature, state: int, until: float, power: int, mastery: int) -> void:
	c.states.begin(state, until, power, mastery)
	if state in [OnCreature.STONED, OnCreature.PARALYSED]:
		c.state = STAND


## Creature `c` attacks later, by `points` of the table's recovery.
func delay(c: Creature, points: float) -> void:
	c.recovery += points * REAL_TIME * TICK


## The map has a creature that can be attacked and is not a plain peasant: without one no
## encounter comes (0x454c13).
func any_foe() -> bool:
	return all.any(func(c: Creature) -> bool: return hittable(c) and _kin(c) != -1)


func middle(c: Creature) -> Vector3:
	return c.place + Vector3(0.0, maxf(float(c.rec.height) * 0.5, 0.3), 0.0)


func eye(c: Creature) -> Vector3:
	return c.place + Vector3(0.0, maxf(float(c.rec.height) * 0.9, 0.4), 0.0)


## Damage done to `c` by the party.  True if it killed it.  An explosion (`push`, in metres
## a second, possibly none) also pushes it, as the game sets its speed (0x431a42).
func wound(c: Creature, damage: int, push: Variant = null) -> bool:
	if not alive(c):
		return false
	c.hp -= damage
	c.kept.hp = c.hp
	if push != null:
		c.push = push
	if c.hp <= 0:
		_die(c)
		return true
	_got_hit(c)
	return false


## A creature that is hit (0x403730): it is no longer charmed or afraid, it turns hostile, and
## so does its kind round it, but for those that are held (0x432550); a fleeing one no longer
## runs for its hit points; unless it is attacking it turns to the party and staggers for the
## length of its stagger, with its sound.
func _got_hit(c: Creature) -> void:
	if c.state == FLEE:
		c.kept.stand_fast = true
	c.states.end(OnCreature.CHARMED)
	c.states.end(OnCreature.AFRAID)
	c.kept.hst = HOSTILE
	var mine := _kin(c)
	for o: Creature in all:
		if o != c and hittable(o) and _kin(o) == mine and o.place.distance_to(c.place) < KIN:
			o.kept.hst = HOSTILE
	if c.state in [STRIKE, SHOOT, STUNNED]:
		return
	var to: Vector3 = level.game.player.global_position - c.place
	c.heading = atan2(to.x, to.z)
	c.state = STUNNED
	c.left = _length(c, "flinch", "stun")
	c.blocked = false
	_sound(c, 2)


## Armageddon throws `c` about while the ground shakes (0x4619ae): its speed changes by `push`,
## metres a second, it turns by `turn`, and it staggers.
func throw_about(c: Creature, push: Vector3, turn: float) -> void:
	c.push += push
	c.heading += turn
	c.state = STUNNED
	c.left = SHAKEN


## The kind for standing together: the same creature at any strength ((number - 1) / 3),
## and all plain peasants as one.
func _kin(c: Creature) -> int:
	var k := (int(c.kind.get("id", 0)) - 1) / 3
	return -1 if PEASANTS.has(k) else k


## Creature `c` dies at once, whatever hit points it has (0x403050).
func kill(c: Creature) -> void:
	c.hp = 0
	c.kept.hp = 0
	_die(c)


## Every state of creature `c` ends (0x4287fd).  One that was charmed stays peaceful until
## something makes it hostile.
func dispel(c: Creature) -> void:
	if c.states.has(OnCreature.CHARMED):
		c.kept.hst = 0
	c.states.end_all()


## It is dying for as long as its death clip or its dying pictures run, and then dead, also when
## it falls as a ragdoll instead of showing them.
func _die(c: Creature) -> void:
	c.states.end(OnCreature.STONED)     # 0x403050
	c.states.end(OnCreature.PARALYSED)
	if c.sprite == null:        # it falls as it is now: a burst can shrink and kill it at once
		c.small = 1.0 / c.shrunk()
		_show_states(c)
	c.state = DYING
	c.left = _length(c, "death", "die")
	c.kept.dead = true
	_ragdoll(c)
	_sound(c, 1)


## The dying of `c` is over.  It leaves its body, or if it has none to leave it is gone, and what it
## carries falls where it died (0x44c1ec, 0x44c204).
func died(c: Creature) -> void:
	c.state = DEAD
	if not c.kind.get("bodiless", false):
		return
	if c.ragdoll != null:
		_drop_ragdoll(c)
	if c.rec.has("carries"):
		level.lay(c.rec.carries, c.place)
	remove(c)


## The dead creature `c` rises (0x4034f0): for as long as it took to die its dying runs backwards
## (0x4441a0), with the sound of it, and then it goes on as any other, with its full hit points and
## as hostile as its kind (0x429262).  Its body will hold no gold (0x42926f; `kept.raised`), but still
## the item it carries.
func raise(c: Creature) -> void:
	if c.ragdoll != null:
		_leave_lying(c)
	var lay := _lying(c)
	for was in ["dead", "lies", "hp", "hst"]:
		c.kept.erase(was)
	c.kept.raised = true
	c.hp = full_hp(c)
	c.push = Vector3.ZERO
	c.fighting = false
	if c.sprite == null:        # the way its body lies, which is not its heading if it died as it turned
		c.facing = c.node.rotation.y
	c.heading = c.facing
	c.state = RISING
	c.left = _length(c, "death", "die")
	if c.sprite == null:
		c.node.position = _drawn_at(c)
		c.fallen.clear()
		if _show(c, "death") != null:
			_get_up(c)
			_keep_fallen(c, lay)
			_get_up(c)
	else:
		_picture(c, 0.0)
	_sound(c, 1)


## The body is searched, or there is none: it is gone.
func remove(c: Creature) -> void:
	c.kept.gone = true
	all.erase(c)
	level.population.erase(c.entry)
	level.creatures.erase(c.node)
	for o: Creature in all:
		o.around.erase(c)
	c.around.clear()
	c.node.queue_free()


## One of the creature's sounds (the game's monster list): 0 attacking, 1 dying, 2 hit, 3
## fidgeting.  A shrunk one's is higher.
func _sound(c: Creature, which: int) -> void:
	var listed: Array = c.rec.get("sounds", [])
	if which < listed.size() and int(listed[which]) > 0 and level.game.sounds != null:
		level.game.sounds.play_at(int(listed[which]), middle(c), HIGH[c.shrunk()])


## How long one of its animations runs: a model's clip, or the frames of a sprite's.
func _length(c: Creature, clip: String, view: String) -> float:
	if c.sprite == null:
		if _made(c, clip) != null and c.players.has(clip):
			return float(c.players[clip][2])
		return 0.5
	if not c.views.has(view):
		return 0.5
	var total := 0.0
	for t in c.views[view][0][1]:
		total += float(t)
	return maxf(total, TICK)


## Which attack it makes (0x421c50): its second as often as the table says, else its first.
## Spells are not cast here.
func choose_attack(c: Creature) -> int:
	var attacks: Array = c.kind.get("attacks", [])
	if attacks.size() > 1 and rng.randi() % 100 < int(attacks[1].chance):
		return 1
	return 0


func _shoots(c: Creature) -> bool:
	var attacks: Array = c.kind.get("attacks", [])
	return c.aim < attacks.size() and int(attacks[c.aim].get("object", 0)) != 0


## A hostile creature near the party (0x402135).  False when the party is too far for it to
## care: it wanders then as it would.
func _fight(c: Creature, delta: float, party: Vector3) -> bool:
	var to := party - c.place
	var d := maxf(to.length() - c.radius, 0.0)
	if d >= ENGAGE:
		c.fighting = false
		return false
	if not c.fighting:      # it has just come near: whatever it was doing ends
		c.fighting = true
		c.left = 0.0
	var toward := atan2(to.x, to.z)
	var share: float = FLEE_AT.get(String(c.kind.get("ai", "")).to_lower(), 0.0)
	if share > 0.0 and c.hp < full_hp(c) * share and not c.kept.get("stand_fast", false):
		_run_away(c, delta, party)
		return true
	# Ready and within reach, it does not finish what it was doing (0x401dfb).
	if c.left > 0.0 and c.recovery <= 0.0 and d <= STRIKE_REACH and c.state in [STAND, WALK, PURSUE, FIDGET]:
		c.left = 0.0
	if c.left > 0.0:
		if c.state in [PURSUE, WALK, FLEE]:
			_advance(c, delta, party)
			if c.blocked:
				c.left = 0.0
		elif c.state == STAND:
			c.heading = toward
		return true
	c.aim = choose_attack(c)
	if _shoots(c):
		if c.recovery <= 0.0 and level.sees(eye(c), party + Vector3(0.0, 1.0, 0.0)):
			_begin(c, SHOOT, toward)
		elif d < STRIKE_REACH:
			_stand(c, maxf(c.recovery, _pause()))
			c.heading = toward
		else:
			# Waiting to shoot again it goes round the party at its distance (0x4026e0).
			var side := 16.0 if c.node.get_instance_id() % 2 == 0 else -16.0
			var round := atan2(-to.x, -to.z) + side / 2048.0 * TAU
			var spot := party + Vector3(sin(round), 0.0, cos(round)) * to.length()
			_pursue(c, atan2(spot.x - c.place.x, spot.z - c.place.z), c.recovery if c.recovery > 0.0 else 128.0 * TICK)
		return true
	if d < STRIKE_REACH:
		if c.recovery <= 0.0:
			_begin(c, STRIKE, toward)
		else:
			_stand(c, c.recovery)
			c.heading = toward
	elif d < STRAIGHT:
		# Straight at the party, for at most a quarter of a second (0x402960).
		_pursue(c, toward, minf(d / maxf(float(c.rec.speed), 0.1), 32.0 * TICK))
	else:
		# At 45 degrees to either side, for at most a second; with its second attack in mind
		# for two to four seconds (0x402b30).
		var long := float(256 + rng.randi() % 256) * TICK if c.aim == 1 else minf(d / maxf(float(c.rec.speed), 0.1), 128.0 * TICK)
		_pursue(c, toward + (0.125 if rng.randi() % 2 == 0 else -0.125) * TAU, long)
	return true


## A creature that is afraid, or low on hit points, runs from the party once it has done what it
## was doing (0x402dd0).  With the party in reach it is at bay instead: it fidgets, or stands
## and faces the party.
func _run_away(c: Creature, delta: float, party: Vector3) -> void:
	if c.left <= 0.0 or c.blocked or c.state == ATTEND:
		var to := party - c.place
		var toward := atan2(to.x, to.z)
		if to.length() - c.radius < STRIKE_REACH:
			if rng.randi() % 2 == 0 or not fidget(c):
				_stand(c, float(AT_BAY + rng.randi() % AT_BAY) * TICK)
				c.heading = toward
		else:
			c.state = FLEE
			c.left = _pause()
			c.blocked = false
			c.heading = toward + PI + float(rng.randi() % 512 - 256) / 2048.0 * TAU
	if c.state in [FLEE, WALK, PURSUE]:
		_advance(c, delta, party)


func _pursue(c: Creature, heading: float, seconds: float) -> void:
	c.state = PURSUE
	c.heading = heading
	c.left = seconds
	c.blocked = false


## Walk a step in its heading; a model turns first.
func _advance(c: Creature, delta: float, party: Vector3) -> void:
	if c.sprite != null or absf(angle_difference(c.facing, c.heading)) < SET_OFF:
		_walk(c, delta, party)


## Creature `c` begins an attack, STRIKE or SHOOT, and its recovery with it: Rec x 2.1333 ticks,
## twice as long if it is slow (0x404505 to 0x404550), which run while it swings too (0x401db3).
func _begin(c: Creature, state: int, toward: float) -> void:
	c.state = state
	c.recovery = float(c.kind.get("recovery", 100)) * REAL_TIME * TICK * (SLOW_RECOVERY if c.states.has(OnCreature.SLOWED) else 1.0)
	c.heading = toward
	c.left = _length(c, "attack", "attack")
	c.blocked = false
	_sound(c, 0)


## The end of its attack animation: the blow lands or the missile flies.
func _strike_lands(c: Creature) -> void:
	var combat: Node = level.game.combat
	if c.state == STRIKE:
		combat.creature_blow(c)
	else:
		combat.creature_shot(c, c.aim)
	_stand(c, 0.0)


## Which of a sprite's animations its state shows.
func _view_of(c: Creature) -> String:
	var want := "stand"
	match c.state:
		WALK, PURSUE, FLEE:
			want = "walk"
		STRIKE:
			want = "attack"
		SHOOT:
			want = "shoot" if c.views.has("shoot") else "attack"
		STUNNED:
			want = "stun"
		DYING, RISING:
			want = "die"
		DEAD:
			want = "dead" if c.views.has("dead") else "die"
	return want if c.views.has(want) else "stand"


# ---- pushed and thrown ----------------------------------------------------------------------------

## A creature an explosion pushed moves with its push (0x461855 and on): along the ground,
## stopped by walls, falling where nothing holds it (a flyer keeps its height, unless it is
## held, 0x46162b), and the push dies away by the game's factor every frame.
func _drift(c: Creature, delta: float) -> void:
	var flies: bool = c.rec.fly and not is_held(c)
	var v := c.push
	var p := c.place
	var flat := Vector3(v.x, 0.0, v.z) * delta
	if flat.length_squared() > 1e-10:
		var chest := Vector3(0.0, clampf(float(c.rec.height) * 0.5, 0.3, 1.0), 0.0)
		var r := clampf(float(c.rec.radius) * 0.5, 0.2, 0.6)
		if _cast(p + chest, p + chest + flat + flat.normalized() * r, _none).is_empty():
			p += flat
		else:
			v.x = 0.0
			v.z = 0.0
	var under := _cast(p + Vector3(0.0, STEP_UP + maxf(v.y * delta, 0.0), 0.0), p - Vector3(0.0, 50.0, 0.0), _scenery)
	var ground: float = under.position.y if not under.is_empty() else p.y
	var y := p.y + v.y * delta
	var resting := false
	if flies:
		y = maxf(y, ground)
		v.y *= pow(DAMP, delta * FRAMES)
	elif y <= ground:
		y = ground
		v.y = 0.0
		resting = true
	else:
		v.y -= GRAVITY * delta
	var keep := pow(DAMP, delta * FRAMES)
	v.x *= keep
	v.z *= keep
	c.place = Vector3(p.x, y, p.z)
	c.push = Vector3.ZERO if (resting or flies) and v.length() < STILL else v


## The body of model creature `c` falls as a ragdoll: its bones are given to the physics
## engine, each long one a capsule joined to the next, and thrown with its push, or without one
## toppled away from the party.  They lie on the world and are in nobody's way until they lie
## still (`_leave_lying`).  The body shown, if it has a skeleton; a standing
## model has none, so then its flinch clip's (or death clip's) body, from the start of the
## clip.  False if the model has no skeleton at all.
func _ragdoll(c: Creature) -> bool:
	if c.sprite != null:
		return false
	var sk := _skeleton(c, c.body)
	for kind in ["flinch", "death"]:
		if sk == null and c.clips.has(kind) and _show(c, kind) != null:
			sk = _skeleton(c, kind)
			if sk != null and c.players.has(kind):
				c.players[kind][0].seek(0.0, true)
	if sk == null:
		if c.body != "stand":
			_show(c, "stand")
		return false
	if c.players.has(c.body):
		c.players[c.body][0].pause()     # the bones the ragdoll leaves alone keep the pose they had
	var sim := PhysicalBoneSimulator3D.new()
	sk.add_child(sim)
	var grown := sk.global_transform.basis.get_scale().x
	var limbs := _limbs(sk)
	var held := _held(c, sk, limbs)
	for limb in limbs:
		var bone: int = limb[0]
		var to: Vector3 = limb[1]       # from the bone to the end of its body, in the bone's own frame
		var length := to.length() * grown
		var width := length * (TRUNK_WIDTH if limb[2] else LIMB_WIDTH)
		var shape := CapsuleShape3D.new()
		shape.radius = width
		shape.height = maxf(length + width, width * 2.0 + 0.01)
		var hold := CollisionShape3D.new()
		hold.shape = shape
		hold.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO)    # the capsule along -z
		var pb := PhysicalBone3D.new()
		pb.name = sk.get_bone_name(bone)
		pb.bone_name = sk.get_bone_name(bone)
		pb.add_child(hold)
		# The body lies along the bone, half way; its frame is unscaled, as the physics engine
		# keeps it, so the offset undoes the model's scale.
		var up := Vector3.UP if absf(to.normalized().dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
		var along := Basis.looking_at(to, up)
		pb.body_offset = Transform3D(along.scaled_local(Vector3.ONE / grown), to * 0.5)
		if held.has(bone):      # what the hand holds lies on the ground too, and not in it
			var hull := ConvexPolygonShape3D.new()
			hull.points = pb.body_offset.affine_inverse() * (held[bone] as PackedVector3Array)
			var grip := CollisionShape3D.new()
			grip.shape = hull
			pb.add_child(grip)
		# The joint where the bone starts, its axis along the bone.
		pb.joint_offset = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0.0, 0.0, length * 0.5))
		if limb[2]:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
			c.trunk = pb
		else:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.set("joint_constraints/swing_span", SWING)
			pb.set("joint_constraints/twist_span", TWIST)
		pb.collision_layer = L_LIMP
		pb.collision_mask = L_WORLD
		pb.angular_damp = 2.0
		sim.add_child(pb)
	if c.trunk == null:
		sim.free()
		return false
	sim.physical_bones_start_simulation()
	var away: Vector3 = c.place - level.game.player.global_position
	away = Vector3(away.x, 0.0, away.z).normalized() * TOPPLE
	for pb: PhysicalBone3D in sim.get_children():
		var at := sk.global_transform * sk.get_bone_global_pose(pb.get_bone_id()).origin
		var high := clampf((at.y - c.node.position.y) / c.size, 0.0, 1.0)
		pb.linear_velocity = c.push if c.push != Vector3.ZERO else away * high
	c.push = Vector3.ZERO
	c.ragdoll = sim
	c.trunk_was = sk.global_transform * sk.get_bone_global_pose(c.trunk.get_bone_id()) * c.trunk.body_offset.origin
	c.limp_for = 0.0      # it may have fallen before
	c.still_for = 0.0
	return true


## The skeleton of creature `c`'s body `kind`, if that body is made and has one.
func _skeleton(c: Creature, kind: String) -> Skeleton3D:
	var body = c.bodies.get(kind)
	if body == null:
		return null
	var found: Array = (body as Node3D).find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() and (found[0] as Skeleton3D).get_bone_count() >= 2 else null


## The bones of skeleton `sk` that become bodies of a ragdoll: [bone, the end of its body
## in the bone's frame, whether it is the root].  The root, and every bone with a child at
## least LIMB of the skeleton's size away.  A body reaches to the farthest of the bones
## below it that are no bodies themselves, or that start the next body: so the root's is the
## trunk, up to the head.
static func _limbs(sk: Skeleton3D) -> Array:
	var count := sk.get_bone_count()
	var rest: Array[Transform3D] = []
	for b in count:
		rest.append(sk.get_bone_global_rest(b))
	var box := AABB(rest[0].origin, Vector3.ZERO)
	for t in rest:
		box = box.expand(t.origin)
	var size := box.get_longest_axis_size()
	var chosen := {}
	for b in count:
		if sk.get_bone_parent(b) == -1:
			chosen[b] = true
			continue
		for ch in sk.get_bone_children(b):
			if rest[ch].origin.distance_to(rest[b].origin) >= size * LIMB:
				chosen[b] = true
				break
	var out: Array = []
	for b: int in chosen:
		var tip := rest[b].origin
		var far := 0.0
		var todo := Array(sk.get_bone_children(b))
		while not todo.is_empty():
			var k: int = todo.pop_back()
			var d := rest[k].origin.distance_to(rest[b].origin)
			if d > far:
				far = d
				tip = rest[k].origin
			if not chosen.has(k):
				todo.append_array(Array(sk.get_bone_children(k)))
		if far > 0.0:
			out.append([b, rest[b].affine_inverse() * tip, sk.get_bone_parent(b) == -1])
	return out


## What the hands of the shown body of creature `c` hold, a weapon, a shield, a staff or a bow, for
## its skeleton `sk` and the bodies `limbs` of its ragdoll: {the bone of the body the hand
## belongs to: the outermost points of it, in that bone's frame}.  It has no bone of its own: it is
## the skin of a hand that is too far from the arm to be the hand itself.
func _held(c: Creature, sk: Skeleton3D, limbs: Array) -> Dictionary:
	var path: String = (c.stand if c.body == "stand" else c.clips[c.body]).scene
	if _hands.has(path):
		return _hands[path]
	var reach := {}     # bone of a body -> the end of its body
	var box := AABB(sk.get_bone_global_rest(0).origin, Vector3.ZERO)
	for limb in limbs:
		reach[limb[0]] = limb[1]
	for b in sk.get_bone_count():
		box = box.expand(sk.get_bone_global_rest(b).origin)
	var points := {}
	for mi: MeshInstance3D in c.bodies[c.body].find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null:
			continue
		var arm := {}       # the skin's joint -> [the bone of the body its hand belongs to, from the skin into that bone's frame]
		for j in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(j)
			if b < 0:
				b = sk.find_bone(mi.skin.get_bind_name(j))
			var of := b
			var hand := false
			while of >= 0 and not reach.has(of):
				hand = hand or sk.get_bone_name(of).containsn("hand")
				of = sk.get_bone_parent(of)
			if hand and of >= 0:
				arm[j] = [of, sk.get_bone_global_rest(of).affine_inverse() * sk.get_bone_global_rest(b) * mi.skin.get_bind_pose(j)]
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			@warning_ignore("integer_division")
			var each := joints.size() / maxi(at.size(), 1)      # 4 or 8 joints a vertex
			for v in range(0, at.size(), HELD_STEP):
				var most := v * each
				for k in range(most + 1, (v + 1) * each):
					if weights[k] > weights[most]:
						most = k
				if not arm.has(joints[most]):
					continue
				var bone: int = arm[joints[most]][0]
				var p: Vector3 = arm[joints[most]][1] * at[v]
				var tip: Vector3 = reach[bone]
				var off := p.distance_to(Geometry3D.get_closest_point_to_segment(p, Vector3.ZERO, tip))
				if off > tip.length() * LIMB_WIDTH + HELD * box.get_longest_axis_size():
					if not points.has(bone):
						points[bone] = PackedVector3Array()
					points[bone].append(p)
	var out := {}
	for bone: int in points:
		var outermost := {}
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					var best: Vector3 = points[bone][0]
					for p: Vector3 in points[bone]:
						if p.dot(Vector3(x, y, z)) > best.dot(Vector3(x, y, z)):
							best = p
					outermost[best] = true
		if outermost.size() >= 4:
			out[bone] = PackedVector3Array(outermost.keys())
	_hands[path] = out
	return out


## A ragdoll's creature lies where its trunk is: on what is under it.  Once all of it lies still
## it is left so.  One whose trunk got through a wall or the ground could not be searched, so
## that lies where it last was, as its death clip ends.
func _limp(c: Creature, delta: float) -> void:
	if not is_instance_valid(c.trunk):
		return
	var at := c.trunk.global_position
	if not _cast(c.trunk_was, at, _scenery).is_empty():
		_drop_ragdoll(c)
		c.node.position = _drawn_at(c)
		_lie_as_clip(c)
		return
	c.trunk_was = at
	var under := _cast(at + Vector3(0.0, 0.3, 0.0), at - Vector3(0.0, 3.0, 0.0), _scenery)
	c.place = under.position if not under.is_empty() else at
	c.limp_for += delta
	c.still_for += delta
	for pb: PhysicalBone3D in c.ragdoll.get_children():
		if pb.linear_velocity.length() > RESTING:
			c.still_for = 0.0
			break
	if not under.is_empty() and (c.still_for >= REST_FOR or c.limp_for >= LIMP_MOST):
		_leave_lying(c)


## The ragdoll of creature `c` has come to rest: its pose is kept (`kept.lies`, also for a return
## to the map) and the physics lets go of it.
func _leave_lying(c: Creature) -> void:
	var sk := c.ragdoll.get_parent() as Skeleton3D
	var to_sk := sk.global_transform.affine_inverse()
	var fell := {}      # bone -> where its body has it, in the skeleton
	for pb: PhysicalBone3D in c.ragdoll.get_children():
		fell[pb.get_bone_id()] = to_sk * pb.global_transform * pb.body_offset.affine_inverse()
	var poses := {}     # bone -> its pose
	var todo: Array = [[-1, Transform3D.IDENTITY]]      # [bone, where it is]
	while not todo.is_empty():
		var above: Array = todo.pop_back()
		for b in (sk.get_parentless_bones() if above[0] == -1 else sk.get_bone_children(above[0])):
			var is_at: Transform3D = fell.get(b, above[1] * sk.get_bone_pose(b))
			poses[b] = above[1].affine_inverse() * is_at
			todo.append([b, is_at])
	c.kept.lies = {body = c.body, clip_at = c.players[c.body][0].current_animation_position if c.players.has(c.body) else 0.0,
		from_place = (c.node.position - c.place) / c.small, facing = c.node.rotation.y, poses = poses}
	_drop_ragdoll(c)
	_lie(c)


## Lay model creature `c` down as its ragdoll came to rest.  False if none did.
func _lie(c: Creature) -> bool:
	var lies: Dictionary = c.kept.get("lies", {})
	if lies.is_empty() or _show(c, lies.body) == null:
		return false
	var sk := _skeleton(c, lies.body)
	if sk == null:
		return false
	if c.players.has(c.body):
		c.players[c.body][0].seek(lies.clip_at, true)
		c.players[c.body][0].pause()
	for b: int in lies.poses:
		sk.set_bone_pose(b, lies.poses[b])
	c.node.position = c.place + lies.from_place * c.small
	c.node.rotation.y = lies.facing
	return true


## Show model creature `c` as its death clip ends.
func _lie_as_clip(c: Creature) -> void:
	if _show(c, "death") != null and c.players.has("death"):
		var p: Array = c.players["death"]
		p[0].seek(float(p[2]) * p[0].speed_scale, true)


## The pose model creature `c` lies in as its ragdoll fell, for the skeleton of its death clip, whose
## bones have the same names: {bone: [the turn of it, and of one without a parent its place in the
## world, else null]}.  {} if it does not lie so, or has no such clip.  The body it fell in no longer
## has that pose afterwards.
func _lying(c: Creature) -> Dictionary:
	if not c.kept.has("lies") or _made(c, "death") == null:
		return {}
	var lies := _skeleton(c, c.kept.lies.body)
	var sk := _skeleton(c, "death")
	var out := {}
	if lies == null or sk == null:
		return out
	for b in lies.get_bone_count():
		var to := sk.find_bone(lies.get_bone_name(b))
		if to >= 0:
			var root := lies.get_bone_parent(b) == -1
			out[to] = [lies.get_bone_pose_rotation(b), lies.global_transform * lies.get_bone_global_pose(b) if root else null]
	lies.reset_bone_poses()     # or its clip leaves those it never moves as they fell, when it is next played
	return out


## Model creature `c`, in the last pose of its death clip, keeps in `fallen` how it lay instead (`lay`,
## of _lying()).  The difference is worked out once: where it is about half a turn, the shortest way
## round would change from one frame to the next while the clip runs.
func _keep_fallen(c: Creature, lay: Dictionary) -> void:
	var sk := _skeleton(c, "death")
	for b: int in lay:
		var turn: Quaternion = lay[b][0]
		var move := Vector3.ZERO
		if lay[b][1] != null:
			var there: Transform3D = sk.global_transform.affine_inverse() * lay[b][1]
			turn = there.basis.get_rotation_quaternion()
			move = there.origin - sk.get_bone_pose_position(b)
		c.fallen[b] = [sk.get_bone_pose_rotation(b).inverse() * turn, move]


## Model creature `c` gets up: its death clip at the time it has left, and at first more or less as
## it lay.
func _get_up(c: Creature) -> void:
	if not c.players.has("death"):
		return
	var p: Array = c.players["death"]
	var sk := _skeleton(c, "death")
	if sk != null:
		sk.reset_bone_poses()       # the clip has no track for a bone that it never moves
	p[0].seek(clampf(c.left, 0.0, p[2]) * p[0].speed_scale, true)
	p[0].pause()
	var over := 1.0 - c.left / maxf(p[2], TICK)
	var lying := 1.0 - smoothstep(0.0, FROM_FALLEN, over)
	if c.fallen.is_empty() or lying <= 0.0:
		return
	for b: int in c.fallen:
		sk.set_bone_pose_position(b, sk.get_bone_pose_position(b) + c.fallen[b][1] * lying)
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion.IDENTITY.slerp(c.fallen[b][0], lying))


func _drop_ragdoll(c: Creature) -> void:
	c.ragdoll.physical_bones_stop_simulation()
	c.ragdoll.get_parent().remove_child(c.ragdoll)
	c.ragdoll.queue_free()
	c.ragdoll = null
	c.trunk = null


# ---- walking ----------------------------------------------------------------------------------

func _walk(c: Creature, delta: float, party: Vector3) -> void:
	var speed := float(c.rec.speed) * (SLOW if c.states.has(OnCreature.SLOWED) else 1.0)
	if c.state == PURSUE or c.state == FLEE:
		speed = minf(speed * HURRY, FASTEST)
	var motion := Vector3(sin(c.heading), 0.0, cos(c.heading)) * speed * delta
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

## The picture a sprite shows now: the first of its state's while it is held (0x433be6), in greys
## if it is stone, and small if it is shrunk.
func _picture(c: Creature, delta: float) -> void:
	var kind := _view_of(c)
	var sides: Array = c.views[kind]
	var view: Array = sides[c.side if c.side < sides.size() else 0]
	var count: int = view[0].size()
	if count == 0:
		return
	var once := kind in ["attack", "shoot", "stun", "die"]     # played once, ending on the last picture
	if c.state == RISING:       # its dying pictures from the last to the first (0x4441a0)
		c.shown = ""
		c.clock = 0.0
		c.frame = 0
		var before := float(view[1][0])
		while c.frame < count - 1 and before < c.left:
			c.frame += 1
			before += view[1][c.frame]
	elif kind != c.shown or is_held(c):
		c.shown = kind
		c.frame = 0
		c.clock = 0.0
	else:
		c.clock += delta
		c.frame = c.frame % count
		while c.clock >= view[1][c.frame] and not (once and c.frame == count - 1):
			c.clock -= view[1][c.frame]
			c.frame = (c.frame + 1) % count
	var fr: Dictionary = view[2][c.frame]
	var s := c.sprite
	s.texture = _greys(view[0][c.frame]) if c.states.has(OnCreature.STONED) else view[0][c.frame]
	s.flip_h = view[3]
	s.pixel_size = level.info.pixel / level.info.factor * float(fr.scale) * c.small
	s.offset = Vector2(0.0, fr.h * level.info.factor / 2.0)     # stand on the bottom edge


## A sprite's picture as stone, made when it is first wanted: nearly what shaders/stone.gdshader
## does to a model's, by a change of brightness and contrast that is the same for a grey.
func _greys(picture: Texture2D) -> Texture2D:
	if not _stones.has(picture):
		var image := picture.get_image()
		if image == null:
			return picture
		if image.is_compressed():
			image.decompress()
		image.adjust_bcs(1.1303, 0.742, 0.0)
		_stones[picture] = ImageTexture.create_from_image(image)
	return _stones[picture]
