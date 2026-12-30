extends Node3D
## One map, built from res://assets/<map>/ (written by tools/build_godot.py).
##
## Most of the map is one static mesh.  Faces that can change - parts of doors,
## switches whose texture is swapped, faces that start an event - are separate
## pieces, each with its own mesh and collision shape, so they can be moved,
## retextured and recognised when the player points at them.
##
## Not the game's, in the things on the ground (docs/FORMATS.md, "Things on the ground"):
## - An item lies at once on what is under it.  In the game it falls there.
## - It lies on water too.  In the game it is gone with a splash.

const Terrain := preload("res://terrain_hd.gd")
const Creatures := preload("res://creatures.gd")
const Daylight := preload("res://daylight.gd")
const ANISO := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
const S := 0.01             # game units -> metres
const L_WORLD := 1          # solid geometry
const L_GHOST := 2          # invisible faces that can only be pointed at
const L_PLAYER := 4
const L_TERRAIN := 8        # the outdoor ground alone, to ask how high it is
const F_INVISIBLE := 0x2000         # face attribute bits a script may switch (SetFacetBit)
const F_UNTOUCHABLE := 0x20000000

# Filling spawn points, as the game's own routine does it (MM6.exe 0x455910).
const TIER_ODDS := [[0, 0], [90, 8], [70, 20], [50, 30], [30, 40]]   # by strength setting: % A, % B; the rest is C
const MAX_CREATURES := 500  # a group that would reach this is left out
const SPREAD_INSIDE := 0.64 # metres from the spawn point to the 2nd, 3rd... creature of its group
const SPREAD_OUTSIDE := 1.28
const FLOOR_REACH := 10.24  # indoors a place counts only if its floor is this close in height
# Where an encounter that breaks a rest appears (0x454bd0), in game units.
const ENCOUNTER_INSIDE := [256, 512]    # its distance from the party: the least, and how many it is rolled over
const ENCOUNTER_OUTSIDE := [512, 1024]
const ENCOUNTER_BUILT := 256    # outdoors, no further than this outside the circle round one of the map's models
const ENCOUNTER_TRIES := 99     # places it tries; the game counts to 100 and gives the last one up unseen
const STEP := 0.3           # a floor this far above a creature's feet still counts as below it
const SEA := -0.03

# The light outdoors.  OPEN_GROUND is the energy that lies on open ground at 13:00, the sky's
# light and the sun's together; SHADED the most of it that reaches what the sun does not.
const OPEN_GROUND := 1.1
const SHADED := 0.7
const SKY_LIGHT := Color(0.86, 0.9, 1.0)
const SUN_HIGH := Color(1.0, 0.96, 0.88)
const SUN_LOW := Color(1.0, 0.64, 0.36)
const HAZE := {day = 0.45, sunset = 0.15, stars = 0.0}      # how much white is in a sky's haze, over its picture's colour
const PICTURE := 0.93       # how light a sprite's picture is made: at 13:00 outdoors it is shown so
const LIT_A_FRAME := 80     # pictures that get the hour's light in one frame, all of them in turn
const SUN_WARM := 0.6       # the sun is as white as it gets from this height, the sine of its angle

var game: Node
var map: String
var info: Dictionary
var inside := false
var air: Environment        # the light from everywhere, the haze and the sky
var sun: DirectionalLight3D # null indoors, as the sky is
var sky: ShaderMaterial
var sky_name := ""          # the picture over an outdoor map, res://assets/sky/<name>.png
static var sky_dice := RandomNumberGenerator.new()      # its own, to leave the creatures' alone; a check may seed them
var _skies := {}            # "day", "sunset", "stars" -> [its picture, its haze], once shown
var _lit: Array = []        # the pictures outdoors that the hour's light is put on, [Sprite3D ...]
var _next_lit := 0
var _unlit: Array = []      # those of them that have come since and have had none yet
var vars := {}              # this map's script variables
var doors: Array = []
var faces := {}             # face id -> {rec, tex, mesh, shape, area}
var swapped := {}           # face id -> texture set by a script
var animated: Array = []    # [sprite, [textures], [durations], frame, time left]
var timers: Array = []      # what the timer lines of the map's scripts ask for (_timer())
var creatures: Array = []   # creatures shown as 3D models
var population: Array = []  # every creature on the map: [record, where it is, what is kept of it (creatures.gd)]
var things: Array[Thing] = []   # the things on the ground, which the party can pick up (lay())
var herd: Node3D            # the creatures themselves: what they do and how they are shown (creatures.gd)
var populated := false      # false for the first moments on a map, until the creatures are put down
var rng := RandomNumberGenerator.new()
## Not 0: every map rolls its creatures from this seed and its name, so a run can be
## repeated exactly (the quest test prints the seed it used).
static var dice := 0
var sprite_swaps := {}       # decoration index -> [visible, sprite name] set by a script
var facet_bits := {}        # face id -> {bit: on} set by a script (SetFacetBit)
var light_swaps := {}       # light index -> on, set by a script (SetLight)
var _light_nodes: Array = []    # the map's lights in the order of its file, which SetLight counts in
var _board_by_index := {}   # decoration index -> Sprite3D
var _board_shapes := {}     # decoration index -> its collision shapes, off while it is hidden
var sprite_count := 0       # creatures still shown as sprites

## Show the upscaled textures of res://textures_hd (tools/hd_textures.py) where there is
## one, instead of the enlarged originals of res://assets/textures; the rooms (room.gd) and the
## spells (missile.gd) follow it.  Kept from map to map.
static var hd_textures := true

## Show the high resolution ground of res://terrain_hd (tools/hd_terrain.py) on outdoor maps
## that have one, instead of the game's own squares.  Kept from map to map.
static var hd_terrain := true

## Give the textured surfaces relief: the normal maps of res://textures_bump
## (tools/bump_maps.py) on walls, floors and the game's ground, and a stronger relief of
## the high resolution ground's materials.  Kept from map to map.
static var bump := true
const BUMP := 2.0           # strength of the relief on walls and floors

var ground: RefCounted      # the high resolution ground while it is shown, else null
var _materials := {}
var _textured: Array = []   # [material, texture name, the enlarged original] of every textured surface
var _water: ShaderMaterial
var _model_relief := {}   # material of a 3D model -> its relief map, "models/<model>" (tools/model_bump.py)
var _solid: StaticBody3D
var _terrain: StaticBody3D
var _sea: StaticBody3D       # the floor of the sea, a plane under the whole map: ground, as _terrain
var _ghost: StaticBody3D
var refill_day := 0         # the day of the map's last refill; its first visit is one
var stays := false          # the party never left the map: it was only built again
var _kept = null            # the creatures this map had when the player last left it
var _kept_things: Array = []    # and its things on the ground, {item, place} each
var _kept_hd := false     # which ground they stood on then
var _waiting: Array = []    # groups a script asked for before the creatures were put down
var _boards: Node3D
var _board_solids: StaticBody3D


## A thing on the ground.
class Thing extends RefCounted:
	var item: Dictionary    # what it is, as the build lists it (scene.json "loose", a creature's "carries")
	var place: Vector3
	var picture: Sprite3D
	var shape: CollisionShape3D     # where the crosshair finds it


static func g2w(p) -> Vector3:
	return Vector3(p[0], p[2], -p[1]) * S


## Build the map `map_name` as it was left (`saved`, from snapshot()), or as on a first visit if
## it refills now.  `staying`: the party has been on it all along, and it is only built again.
func setup(g: Node, map_name: String, saved: Dictionary, staying := false) -> void:
	game = g
	map = map_name
	info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s/scene.json" % map))
	stays = staying
	if not stays and _refills(saved):
		saved = {}
	refill_day = int(saved.get("refill_day", game.day()))
	inside = info.kind == "indoor"
	if hd_terrain and not inside:
		ground = Terrain.open(map)
	_solid = _body("Solid", L_WORLD)
	_terrain = _body("Terrain", L_WORLD | L_TERRAIN)
	_sea = _body("Sea", L_WORLD)
	_ghost = _body("Ghost", L_GHOST)
	vars = saved.get("vars", {}).duplicate()
	swapped = saved.get("swapped", {}).duplicate()
	var bits: Dictionary = saved.get("facet_bits", {})
	var was: Dictionary = saved.get("doors", {})
	for d in info.doors:
		var length := float(d.length)
		# The map's files keep every door's faces where it is closed; some start open (the
		# steps of d07's stairs), and a map seen before has them where the party left them.
		var target := float(was.get(int(d.id), length if d.get("open", false) else 0.0))
		doors.append({id = int(d.id), dir = Vector3(d.dir[0], d.dir[1], d.dir[2]), length = length,
			open_speed = float(d.open_speed), close_speed = float(d.close_speed),
			dist = target, target = target, faces = [], silent = bool(d.get("silent", false))})
	if not inside:
		sky_name = _sky_today(saved)
	_environment()
	_static()
	_faces()
	for key in bits:
		for bit in bits[key]:
			set_facet_bit(key, bit, bits[key][bit])
	_billboards()
	if dice != 0:       # the same creatures every time this map is filled
		rng.seed = dice + hash(map)
	else:
		rng.randomize()
	_kept = saved.get("population")
	_kept_things = saved.get("things", [])
	_kept_hd = saved.get("hd", false)
	_populate()
	var kept: Dictionary = saved.get("sprites", {})
	for index in kept:
		set_sprite(index, kept[index][0], kept[index][1])
	if inside:
		_lights()
		var lit: Dictionary = saved.get("lights", {})
		for index in lit:
			set_light(index, lit[index])
	var long_ago: bool = not saved.has("left") or game.time - float(saved.left) >= game.DAY
	for at in _lines_with(game.events.TIMERS):
		timers.append(_timer(at[0], at[1], long_ago))


## Whether the map refills as the party comes to it (docs/FORMATS.md, "Refills"): it has never
## been there, or the map's Refill Days have gone by since the last time (0x48beb1, 0x46dac1).
func _refills(saved: Dictionary) -> bool:
	return not saved.has("refill_day") or game.day() - int(saved.refill_day) >= int(info.refill_days)


## [event id, op index] of every place a script wants to start when the map is entered.
func load_events() -> Array:
	return _lines_with(["OnLoadMap"])


## [event id, op index] of every line of the map's scripts that is one of `names`.
func _lines_with(names: Array) -> Array:
	var lines: Array = []
	for id in info.events:
		var ops: Array = info.events[id].ops
		for k in ops.size():
			if ops[k].op in names:
				lines.append([int(id), k])
	return lines


## What is kept of the map for a return to it, the party having left it at `left` on the clock.
func snapshot(left: float) -> Dictionary:
	var d := {}
	for door in doors:
		d[door.id] = door.target
	var state := {vars = vars, doors = d, swapped = swapped, sprites = sprite_swaps, facet_bits = facet_bits,
		lights = light_swaps, hd = ground != null, sky = sky_name, left = left, refill_day = refill_day}
	if populated:
		_land()
		state.population = population
		state.things = things.map(func(thing: Thing) -> Dictionary: return {item = thing.item, place = thing.place})
	elif _kept != null:
		state.population = _kept
		state.things = _kept_things
	return state


func _body(body_name: String, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = body_name
	b.collision_layer = layer
	b.collision_mask = 0
	# Rays find the map while the world stands still too: an encounter is put down with the
	# Rest screen open.
	b.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	add_child(b)
	return b


# ---- light and sky ---------------------------------------------------------------

## The sky the game gives an outdoor map as the party enters it (0x46df0d): the first one of
## all the first time and after a refill, the one it had if it was left on the same day of the
## month, whichever month that was, else another roll.
func _sky_today(saved: Dictionary) -> String:
	var skies: Dictionary = game.world.get("skies", {})
	if not saved.has("sky") or skies.is_empty():
		return skies.get("first", "")
	return saved.sky if game.day_of_month(saved.left) == game.day_of_month() else next_sky(skies)


## A sky off one of the game's two lists: the seldom ones `chance` times in a hundred.
static func next_sky(skies: Dictionary) -> String:
	var list: Array = skies.seldom if sky_dice.randi() % 100 < int(skies.chance) else skies.often
	return list[sky_dice.randi() % list.size()]


func _environment() -> void:
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	air = env
	if inside:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		env.ambient_light_color = Color(0.82, 0.86, 1.0)
		env.ambient_light_energy = 0.12 + 0.55 * float(info.ambient)
		return

	sky = ShaderMaterial.new()
	sky.shader = load("res://shaders/sky.gdshader")
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_color = SKY_LIGHT
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_density = 0.0007
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)


## The light of the hour outdoors (daylight.gd); indoors the clock changes nothing.  A face
## turned to the sun has the same light all day and one turned away what the game's shade of
## the hour leaves, up to SHADED, so that the sun still casts a shadow at 13:00.  At night there
## is no sun, and all but the party's own light is what the game's night leaves.
func show_hour(time: float, party: Vector3, starry: bool) -> void:
	if inside:
		return
	var night := Daylight.night(time)
	var fill := minf(Daylight.fill(time), SHADED)
	var to_sun := Daylight.sun(floorf(time))      # by whole minutes, as the game moves it: its shadows stand still between
	sun.visible = night < 1.0
	sun.basis = Basis(Vector3.FORWARD, to_sun.cross(Vector3.FORWARD), to_sun)
	sun.light_color = SUN_LOW.lerp(SUN_HIGH, smoothstep(0.0, SUN_WARM, to_sun.y))
	sun.light_energy = OPEN_GROUND * (1.0 - fill) * (1.0 - night)
	sky.set_shader_parameter("sunshine", 1.0 - night)
	air.ambient_light_energy = OPEN_GROUND * lerpf(fill, Daylight.left_by(Daylight.NIGHT_SHADE), night)
	_show_sky(Daylight.stars_and_sunsets(time) if starry else ["day", "day", 0.0], 1.0 if starry else Daylight.sky(time))
	_light_pictures(night, fill, party)


## The sky's picture turning into another (daylight.gd's stars_and_sunsets()), and the haze with it.
func _show_sky(turn: Array, light: float) -> void:
	var from := _sky_of(turn[0])
	var to := _sky_of(turn[1])
	air.fog_light_color = from[1].lerp(to[1], turn[2])
	air.fog_light_energy = light
	sky.set_shader_parameter("clouds", from[0])
	sky.set_shader_parameter("next", to[0])
	sky.set_shader_parameter("turned", turn[2])
	sky.set_shader_parameter("horizon", air.fog_light_color)
	sky.set_shader_parameter("light", light)


## The picture and the haze of a part of the sky's day, loaded when it is first shown.
func _sky_of(part: String) -> Array:
	if not _skies.has(part):
		var name_of: String = sky_name if part == "day" else game.world.get("skies", {}).get(part, "")
		# A build made before the skies were shared by all maps has each map's own.
		var picture: Texture2D = load("res://assets/sky/%s.png" % name_of if name_of != "" else "res://assets/%s/sky.png" % map)
		var mean := picture.get_image()
		mean.resize(1, 1, Image.INTERPOLATE_LANCZOS)
		_skies[part] = [picture, mean.get_pixel(0, 0).lerp(Color.WHITE, HAZE[part])]
	return _skies[part]


## Pictures take no light from the sun: they are given the hour's, half in the sun and half
## out of it, and at night the game's shade of their distance from the party, which its light
## does not reach.  New ones get it at once, the others in turn.
func _light_pictures(night: float, fill: float, party: Vector3) -> void:
	var by_day := _on_picture(fill, sun.light_color) / _on_picture(SHADED, SUN_HIGH) * (1.0 - night)
	var turn := _unlit
	_unlit = []
	for k in mini(LIT_A_FRAME, _lit.size()):
		_next_lit = (_next_lit + 1) % _lit.size()
		turn.append(_lit[_next_lit])
	for s: Sprite3D in turn:
		var at_night := Daylight.left_at(s.global_position.distance_to(party)) * night
		var light := Color(by_day.x + at_night, by_day.y + at_night, by_day.z + at_night).linear_to_srgb() * PICTURE
		light = Color(snappedf(light.r, 0.01), snappedf(light.g, 0.01), snappedf(light.b, 0.01))
		if s.modulate != light:     # setting it makes the sprite draw itself anew
			s.modulate = light


static func _on_picture(fill: float, sunlight: Color) -> Vector3:
	var a := SKY_LIGHT.srgb_to_linear() * fill + sunlight.srgb_to_linear() * (0.5 * (1.0 - fill))
	return Vector3(a.r, a.g, a.b)


## A sprite of the map or of a creature: lit like the walls indoors, by the hour outdoors.
## One that burns stays bright in the dark.
func light_picture(s: Sprite3D, burns: bool) -> void:
	s.modulate = Color(PICTURE, PICTURE, PICTURE)
	s.shaded = inside and not burns
	if not inside and not burns:
		_lit.append(s)
		_unlit.append(s)
		s.tree_exiting.connect(func() -> void:
			_lit.erase(s)
			_unlit.erase(s))


func _lights() -> void:
	var holder := Node3D.new()
	holder.name = "Lights"
	add_child(holder)
	for l in info.lights:
		var o := OmniLight3D.new()
		o.position = g2w(l.pos)
		o.omni_range = 2.5 + 0.35 * sqrt(float(l.strength))     # the unit of the stored value is not known
		o.omni_attenuation = 1.2
		o.light_color = Color(1.0, 0.84, 0.62)
		o.light_energy = 0.9
		o.light_specular = 0.0
		holder.add_child(o)
		_light_nodes.append(o)


## SetLight: a script switches one of the map's lights on or off (MM6.exe 0x43d666: an
## index into the dungeon's list of lights; outdoors it does nothing).
func set_light(index: int, on: bool) -> void:
	light_swaps[index] = on
	if index >= 0 and index < _light_nodes.size():
		_light_nodes[index].visible = on


# ---- static mesh -------------------------------------------------------------------

func _static() -> void:
	var water: ShaderMaterial = null
	if not inside:
		water = ShaderMaterial.new()
		water.shader = load("res://shaders/water.gdshader")
		water.set_shader_parameter("tile", _picture("wtrtyl", load("res://assets/textures/wtrtyl.png")))
		_water = water
	var scene: Node3D = (load("res://assets/%s/map.gltf" % map) as PackedScene).instantiate()
	scene.name = "Map"
	add_child(scene)
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var terrain := mi.name == "terrain"
		if ground != null and (terrain or mi.name == "shore_water"):
			mi.visible = false      # the high resolution ground and its water take their place
			continue
		# A building that is round, or stood in the air, is drawn in the shape made for the
		# high resolution ground.  What one walks into stays the game's own.
		var solid: Mesh = mi.mesh
		if ground != null and ground.shapes.has(String(mi.name)):
			mi.mesh = ground.shapes[String(mi.name)]
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null:
				continue
			if water != null and mat.resource_name == "wtrtyl":
				mi.set_surface_override_material(s, water)
				continue
			# The imported material is shared by every visit of the map and may be showing
			# the other texture set: remember the picture it came with.
			var tex := mat.resource_name
			var plain: Texture2D = mat.get_meta("plain", mat.albedo_texture)
			mat.set_meta("plain", plain)
			if terrain:     # each terrain tile shows its texture exactly once: no wrap-around bleed
				mat = mat.duplicate()
				mat.texture_repeat = false
				mi.set_surface_override_material(s, mat)
			mat.texture_filter = ANISO
			mat.metallic_specular = 0.0
			if plain != null:
				_textured.append([mat, tex, plain])
				mat.albedo_texture = _picture(tex, plain)
				_relief(mat, tex)
		if mi.name == "shore_water":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		# Bake the node transform into the shape so the static body stays unscaled.
		var tris := solid.get_faces()
		var xf := mi.global_transform
		for k in tris.size():
			tris[k] = xf * tris[k]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(tris)
		var cs := CollisionShape3D.new()
		cs.name = mi.name
		cs.shape = shape
		(_terrain if terrain else _solid).add_child(cs)
	if inside:
		return
	if ground != null:
		ground.build(self, _terrain)
		ground.set_bump(bump)

	var plane := PlaneMesh.new()
	plane.size = Vector2(9000.0, 9000.0)
	var sea := MeshInstance3D.new()
	sea.name = "Ocean"
	sea.mesh = plane
	sea.material_override = ground.water if ground != null else water
	sea.position.y = -0.03
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	var bed := WorldBoundaryShape3D.new()
	bed.plane = Plane(Vector3.UP, -0.03)
	var cs2 := CollisionShape3D.new()
	cs2.name = "OceanFloor"
	cs2.shape = bed
	_sea.add_child(cs2)


# ---- faces that can change ------------------------------------------------------------

static func key_of(id) -> String:
	return str(int(id)) if (id is float or id is int) else str(id)


func _faces() -> void:
	var holder := Node3D.new()
	holder.name = "Faces"
	add_child(holder)
	for rec in info.faces:
		var key := key_of(rec.id)
		var f := {rec = rec, tex = swapped.get(key, rec.tex), mesh = null, shape = null, area = null}
		var clickable: bool = rec.get("click", false)
		if rec.shown:
			var mi := MeshInstance3D.new()
			mi.name = "face_" + key
			mi.mesh = ArrayMesh.new()
			holder.add_child(mi)
			f.mesh = mi
		if rec.shown or clickable:
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = not rec.shown
			var cs := CollisionShape3D.new()
			cs.shape = shape
			if clickable:
				cs.set_meta("event", int(rec.event))
			(_solid if rec.shown else _ghost).add_child(cs)
			f.shape = cs
		if rec.get("touch", false):
			var area := Area3D.new()
			area.collision_layer = 0
			area.collision_mask = L_PLAYER
			var hull := CollisionShape3D.new()
			area.body_entered.connect(_touched.bind(int(rec.event)))
			hull.set_meta("area", area)
			f.area = hull
		if rec.has("vdoor"):
			var mine := {int(rec.mdoor): true}
			for v in rec.vdoor:
				if int(v) >= 0:
					mine[int(v)] = true
			for d in mine:
				doors[d].faces.append(key)
		faces[key] = f
		_update_face(f)
		if rec.get("untouchable", false):
			_pass_through(f, true)
		if f.area != null:      # attached only now, when the hull has its points
			var owner_area: Area3D = f.area.get_meta("area")
			owner_area.add_child(f.area)
			holder.add_child(owner_area)


func _touched(_body: Node3D, event: int) -> void:
	game.touched(event)


func _material(tex: String) -> StandardMaterial3D:
	if not _materials.has(tex):
		var m := StandardMaterial3D.new()
		var plain: Texture2D = load("res://assets/textures/%s.png" % tex)
		m.albedo_texture = _picture(tex, plain)
		_textured.append([m, tex, plain])
		_relief(m, tex)
		m.texture_filter = ANISO
		m.metallic_specular = 0.0
		m.roughness = 1.0
		if info.textures.get(tex, [64, 64, false])[2]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
		_materials[tex] = m
	return _materials[tex]


## The picture to show for a texture: its high resolution version when those are switched
## on and it has one, else `plain`, the enlarged original.
func _picture(tex: String, plain: Texture2D) -> Texture2D:
	var hd := "res://textures_hd/%s.png" % tex
	return load(hd) if hd_textures and ResourceLoader.exists(hd) else plain


## Switch every textured surface of the map between the two texture sets.
func set_hd_textures(on: bool) -> void:
	hd_textures = on
	for t in _textured:
		t[0].albedo_texture = _picture(t[1], t[2])
	if _water != null:
		_water.set_shader_parameter("tile", _picture("wtrtyl", load("res://assets/textures/wtrtyl.png")))


## Lay a texture's normal map over a material while relief is switched on, and take it off
## again otherwise (the imported materials are shared by every visit of a map).
func _relief(m: BaseMaterial3D, tex: String) -> void:
	var path := "res://textures_bump/%s.png" % tex
	m.normal_enabled = bump and ResourceLoader.exists(path)
	m.ao_enabled = m.normal_enabled
	if m.normal_enabled:
		m.normal_texture = load(path)       # red, green: the lie of the surface
		m.normal_scale = BUMP
		m.ao_texture = m.normal_texture     # blue: shade in joints and cracks
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.ao_light_affect = 0.65


## Switch the relief of every textured surface of the map, and of the high resolution ground.
func set_bump(on: bool) -> void:
	bump = on
	for t in _textured:
		_relief(t[0], t[1])
	for m in _model_relief:
		_relief(m, _model_relief[m])
	if ground != null:
		ground.set_bump(on)


## Corner `k` of the face `rec`, in game units, where the door that carries it stands now.
func _corner(rec: Dictionary, k: int) -> Vector3:
	var p := Vector3(rec.pos[k][0], rec.pos[k][1], rec.pos[k][2])
	if rec.has("vdoor") and int(rec.vdoor[k]) >= 0:
		var d: Dictionary = doors[int(rec.vdoor[k])]
		p += d.dir * d.dist
	return p


## Rebuild one face for the current door positions and texture.  Door faces get their
## texture coordinates the way the game computes them: projected from the vertex
## positions, re-anchored to the face's edge (align flags) or carried along with the door.
func _update_face(f: Dictionary) -> void:
	var rec: Dictionary = f.rec
	var n: int = rec.pos.size()
	var size_info: Array = info.textures.get(f.tex, [64, 64, false])
	var size := Vector2(size_info[0], size_info[1])
	var pts := PackedVector3Array()
	pts.resize(n)
	var uvs := PackedVector2Array()
	uvs.resize(n)
	var moving: bool = rec.has("vdoor")
	for k in n:
		pts[k] = _corner(rec, k)
	if moving:
		var ua := Vector3(rec.ua[0], rec.ua[1], rec.ua[2])
		var va := Vector3(rec.va[0], rec.va[1], rec.va[2])
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for k in n:
			var t := Vector2(pts[k].dot(ua), pts[k].dot(va))
			uvs[k] = t
			lo = lo.min(t)
			hi = hi.max(t)
		var off := Vector2.ZERO
		var align: String = rec.align
		if align.contains("M"):
			var md: Dictionary = doors[int(rec.mdoor)]
			off = -Vector2(md.dir.dot(ua), md.dir.dot(va)) * md.dist
		else:
			if align.contains("L"):
				off.x = -lo.x
			elif align.contains("R"):
				off.x = -hi.x
			if align.contains("D"):
				off.y = -lo.y
			elif align.contains("B"):
				off.y = -hi.y
		for k in n:
			uvs[k] = (uvs[k] + off + Vector2(rec.cu[k], rec.cv[k])) / size
	else:
		for k in n:
			uvs[k] = Vector2(rec.uv[k][0], rec.uv[k][1]) / size

	var nw := g2w(rec.n) / S
	var wv := PackedVector3Array()
	wv.resize(n)
	var normals := PackedVector3Array()
	normals.resize(n)
	for k in n:
		wv[k] = Vector3(pts[k].x, pts[k].z, -pts[k].y) * S
		normals[k] = nw
	var index := PackedInt32Array()
	var soup := PackedVector3Array()
	for t in rec.tris:      # stored counter-clockwise; Godot's front faces are clockwise
		index.append_array([int(t[0]), int(t[2]), int(t[1])])
		soup.append_array([wv[int(t[0])], wv[int(t[2])], wv[int(t[1])]])
	var rounded: Mesh = ground.shapes.get("face_" + key_of(rec.id).replace(".", "_")) if ground != null else null
	if f.mesh != null and rounded != null:      # part of a round wall: drawn in the shape made for it
		f.mesh.mesh = rounded
		f.mesh.transform = ground.shape_place
		f.mesh.set_surface_override_material(0, _material(f.tex))
	elif f.mesh != null:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = wv
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = _tangents(wv, uvs, nw)
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = index
		var am: ArrayMesh = f.mesh.mesh
		am.clear_surfaces()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(0, _material(f.tex))
	if f.shape != null:
		(f.shape.shape as ConcavePolygonShape3D).set_faces(soup)
	if f.area != null:
		var reach := 0.45 if rec.shown else 0.3
		var hull := PackedVector3Array()
		for p in wv:
			hull.append(p + nw * reach)
			hull.append(p - nw * (0.05 if rec.shown else reach))
		var prism := ConvexPolygonShape3D.new()
		prism.points = hull
		f.area.shape = prism


## Which way a flat face's texture runs, for its normal map: per corner the direction in
## which the picture's u grows, and +1 or -1 for whether the picture's upward direction
## lies to the left of that seen along the normal (what Godot expects of a tangent).
static func _tangents(wv: PackedVector3Array, uvs: PackedVector2Array, nw: Vector3) -> PackedFloat32Array:
	var along := Vector3.ZERO
	var up := Vector3.ZERO
	for k in range(1, wv.size() - 1):       # the first three corners that span an area of the picture
		var e1 := wv[k] - wv[0]
		var e2 := wv[k + 1] - wv[0]
		var d1 := uvs[k] - uvs[0]
		var d2 := uvs[k + 1] - uvs[0]
		var det := d1.x * d2.y - d2.x * d1.y
		if absf(det) > 1e-9 and e1.cross(e2).length_squared() > 1e-12:
			along = (e1 * d2.y - e2 * d1.y) / det
			up = -(e2 * d1.x - e1 * d2.x) / det
			break
	along = along - nw * nw.dot(along)
	if along.length_squared() < 1e-12:      # no picture direction to be had: any direction in the face
		along = nw.cross(Vector3.UP) if absf(nw.y) < 0.99 else Vector3.RIGHT
	along = along.normalized()
	var side := 1.0 if nw.cross(along).dot(up) >= 0.0 else -1.0
	var out := PackedFloat32Array()
	out.resize(wv.size() * 4)
	for k in wv.size():
		out[k * 4] = along.x
		out[k * 4 + 1] = along.y
		out[k * 4 + 2] = along.z
		out[k * 4 + 3] = side
	return out


## The middle of face `key` where the map's file has it.
func face_centre(key: String) -> Vector3:
	var rec: Dictionary = faces[key].rec
	var c := Vector3.ZERO
	for p in rec.pos:
		c += g2w(p)
	return c / rec.pos.size()


## The middle of face `key` where it stands now: a lever that has been pulled stands lower than
## before, and a lift has taken its floor along.
func face_now(key: String) -> Vector3:
	var rec: Dictionary = faces[key].rec
	var c := Vector3.ZERO
	for k in rec.pos.size():
		c += g2w(_corner(rec, k))
	return c / rec.pos.size()


func face_normal(key: String) -> Vector3:
	return g2w(faces[key].rec.n) / S


## The event started by what the segment from..to reaches first: a clickable face or
## a decoration with an event.  0 if that is plain scenery.
func pick(from: Vector3, to: Vector3) -> int:
	var met := _met(from, to)
	return 0 if met == null else int(met.get_meta("event", 0))


## The thing on the ground that the segment from..to reaches before anything else, or null.
func thing_at(from: Vector3, to: Vector3) -> Thing:
	var met := _met(from, to)
	if met == null or not met.has_meta("thing") or creature_at(from, to) != null:
		return null
	return met.get_meta("thing")


## The shape of the map that the segment from..to reaches first, or null.
func _met(from: Vector3, to: Vector3) -> Node:
	var q := PhysicsRayQueryParameters3D.create(from, to, L_WORLD | L_GHOST)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit.collider is StaticBody3D or hit.collider.get_parent() != self:
		return null
	var body: StaticBody3D = hit.collider
	return body.shape_owner_get_owner(body.shape_find_owner(hit.shape))


## The creature the segment from..to reaches before anything else, or null.
func creature_at(from: Vector3, to: Vector3) -> RefCounted:
	var q := PhysicsRayQueryParameters3D.create(from, to, L_WORLD | L_GHOST)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return herd.aimed(from, to if hit.is_empty() else hit.position)


# ---- doors, textures, timers ----------------------------------------------------------

## state: 0 = back to the stored position, 1 = to the far position, anything else = toggle.
func door_set(id: int, state: int) -> void:
	for d in doors:
		if d.id == id:
			if state == 0:
				d.target = 0.0
			elif state == 1:
				d.target = d.length
			else:
				d.target = 0.0 if d.target > 0.0 else d.length


func door(id: int) -> Dictionary:
	for d in doors:
		if d.id == id:
			return d
	return {}


func set_texture(key: String, tex: String) -> void:
	if faces.has(key) and info.textures.has(tex):
		faces[key].tex = tex
		swapped[key] = tex
		_update_face(faces[key])


## SetFacetBit: switch one of a face's attribute bits.  Two of them change what is seen
## and walked into: 0x2000 hides the face, 0x20000000 lets everyone pass through it (the
## game's stair risers have it from the start).  The others have nothing to act on here.
func set_facet_bit(key: String, bit: int, on: bool) -> void:
	if not faces.has(key):
		return
	var f: Dictionary = faces[key]
	var mine: Dictionary = facet_bits.get(key, {})
	mine[bit] = on
	facet_bits[key] = mine
	if bit == F_INVISIBLE and f.mesh != null:
		f.mesh.visible = not on
	elif bit == F_UNTOUCHABLE:
		_pass_through(f, on)


## Let everyone walk through a shown face, or not.  One that starts an event can still be
## pointed at: its shape moves to the layer that is only pointed at.
func _pass_through(f: Dictionary, on: bool) -> void:
	if f.shape == null or not f.rec.shown:
		return
	if not f.rec.get("click", false):
		f.shape.disabled = on
		return
	var body: StaticBody3D = _ghost if on else _solid
	if f.shape.get_parent() != body:
		f.shape.reparent(body, false)


## The timer that line `line` of event `event` asks for as the map is entered (0x439940).
## With an `interval` it fires every so many half minutes of the game, `left` of them still to
## go.  Without one it fires when the clock comes to `due`, and then every `period` minutes: a
## year, a month or a week from now, or else at its time of the day from tomorrow on.  A
## refill timer of a map that the party has never left since it refilled, or that it left a day
## ago or more (`long_ago`), is due at once.
func _timer(event: int, line: int, long_ago: bool) -> Dictionary:
	var o: Dictionary = info.events[str(event)].ops[line]
	var interval := int(o.halfMinutes)
	var days := 336 if int(o.yearly) != 0 else 28 if int(o.monthly) != 0 else 7 if int(o.weekly) != 0 else 1
	var due: float = game.time + days * game.DAY
	if days == 1:
		due = (game.day() + 1) * game.DAY + int(o.hour) * 60.0 + int(o.minute) + int(o.second) / 60.0
	if o.op == "OnRefillTimer" and long_ago:
		due = 0.0
	return {event = event, line = line, interval = interval, left = interval, due = due, period = days * game.DAY}


## Fire the timers whose time has come, `passed` half minutes after the last look at them
## (0x43e890; main.gd, _look_at_timers()).  Each fires at most once, however much time has
## passed: one with an interval starts it again, one that is due far back is due again at the
## next look, until its time has caught up with the clock.
func fire_timers(passed: int) -> void:
	for t in timers:
		if t.interval > 0:
			t.left -= passed
			if t.left > 0:
				continue
			t.left = t.interval
		elif t.due > game.time:
			continue
		else:
			t.due += t.period
		game.events.run(t.event, false, t.line)


func _physics_process(delta: float) -> void:
	var dirty := {}
	for d in doors:
		if d.dist != d.target:
			var speed: float = d.open_speed if d.target > d.dist else d.close_speed
			d.dist = move_toward(d.dist, d.target, maxf(speed, 1.0) * delta)
			for k in d.faces:
				dirty[k] = true
			if game.sounds != null:
				game.sounds.door(self, d, d.dist != d.target)
	for k in dirty:
		_update_face(faces[k])


func _process(delta: float) -> void:
	for a in animated:
		a[4] -= delta
		if a[4] <= 0.0:
			a[3] = (a[3] + 1) % a[1].size()
			a[4] += a[2][a[3]]
			a[0].texture = a[1][a[3]]


# ---- sprites ------------------------------------------------------------------------------

func _billboards() -> void:
	_boards = Node3D.new()
	_boards.name = "Billboards"
	add_child(_boards)
	_board_solids = _body("BillboardSolids", L_WORLD)
	for b in info.billboards:
		add_billboard(b, on_ground(Vector3(b.pos[0], b.pos[1], b.pos[2])))
	herd = Creatures.new()
	herd.name = "Creatures"
	add_child(herd)
	herd.setup(self, [_board_solids.get_rid()] as Array[RID])


## A place given for the game's own ground, moved up or down to the ground that is shown.
## Only what rests on the ground moves; a place on a bridge or a roof stays.
func on_ground(p: Vector3) -> Vector3:
	return p if ground == null else p + Vector3(0.0, ground.moved(p), 0.0)


## True where the first thing under a place outdoors is the map's ground, not something
## built on it.
func on_terrain(at: Vector3) -> bool:
	var hit := _ray(at + Vector3(0.0, 0.5, 0.0), at - Vector3(0.0, 0.6, 0.0), L_WORLD)
	return not hit.is_empty() and hit.collider == _terrain


## The map's own ground outdoors at or over a place, up to `deep` metres: where it is and its
## normal, as ray() has them; {} where the place is above it.  Models are not ground.
func ground_over(at: Vector3, deep := 20.0) -> Dictionary:
	if inside:
		return {}
	var hit := _ray(at + Vector3(0.0, deep, 0.0), at, L_TERRAIN)
	if hit.is_empty():      # a ray along the edge of two triangles may meet neither: one a centimetre or two beside it does
		at += Vector3(0.01, 0.0, 0.017)
		hit = _ray(at + Vector3(0.0, deep, 0.0), at, L_TERRAIN)
	return hit


## The square of an outdoor map a place is on, as an index into the map's strings of one
## character a square (the footsteps, the food a rest takes): 128 x 128 squares of 512 game
## units, row by row from the north-west.  -1 off the map.
static func square(at: Vector3) -> int:
	var col := floori(at.x * 100.0 / 512.0) + 64
	var row := 63 - floori(-at.z * 100.0 / 512.0)
	return row * 128 + col if col >= 0 and col < 128 and row >= 0 and row < 128 else -1


## Height of what one stands on at a place, where the ground is the only thing there.
## NAN indoors and on outdoor maps without high resolution ground, which keep no heights.
func ground_height(x: float, z: float) -> float:
	var t: RefCounted = null if inside else Terrain.open(map)
	return NAN if t == null else t.surface(x, z, ground != null)


func add_billboard(b: Dictionary, at: Vector3) -> Sprite3D:
	var px: float = info.pixel / info.factor
	var textures: Array = []
	var times: Array = []
	for fr in b.frames:
		textures.append(load("res://assets/" + fr.file))
		times.append(float(fr.time))
	var first: Dictionary = b.frames[0]
	var s := Sprite3D.new()
	s.name = b.name
	s.texture = textures[0]
	s.pixel_size = px * float(first.scale)
	s.offset = Vector2(0.0, first.h * info.factor / 2.0)     # stand on the bottom edge
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	light_picture(s, first.glow)
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.alpha_scissor_threshold = 0.5
	s.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	s.texture_filter = ANISO
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.position = at
	_boards.add_child(s)
	if b.has("sound") and game.sounds != null:      # a fountain, a campfire: heard near it
		game.sounds.ambient(int(b.sound), s)
	var scenery := _scenery_model(b)
	if scenery != null:      # the model stands in for the picture; collision and events stay the sprite's
		s.texture = null
		s.add_child(scenery)
	if textures.size() > 1:
		animated.append([s, textures, times, 0, times[0]])
	if b.has("index"):
		_board_by_index[int(b.index)] = s
	var event := int(b.get("event", 0))
	var solid: bool = b.get("solid", false)
	var shapes: Array = []
	if solid or event != 0:
		var cyl := CylinderShape3D.new()
		cyl.radius = b.radius if solid else maxf(first.w * s.pixel_size * info.factor / 2.0, 0.3)
		cyl.height = b.height if solid else maxf(first.h * s.pixel_size * info.factor, 0.6)
		var cs := CollisionShape3D.new()
		cs.shape = cyl
		cs.position = at + Vector3(0.0, cyl.height / 2.0, 0.0)
		if event != 0:
			cs.set_meta("event", event)
		(_board_solids if solid else _ghost).add_child(cs)
		shapes.append(cs)
	if solid and event != 0:      # the picture is taller than what blocks the way: point at any of it
		var whole := CylinderShape3D.new()
		whole.radius = maxf(first.w * s.pixel_size * info.factor / 4.0, 0.3)
		whole.height = maxf(first.h * s.pixel_size * info.factor, 0.6)
		var pick_shape := CollisionShape3D.new()
		pick_shape.shape = whole
		pick_shape.position = at + Vector3(0.0, whole.height / 2.0, 0.0)
		pick_shape.set_meta("event", event)
		_ghost.add_child(pick_shape)
		shapes.append(pick_shape)
	if b.has("index"):
		_board_shapes[int(b.index)] = shapes
	if b.get("hidden", false):      # kept out of sight, and out of the way, until a script shows it
		s.visible = false
		for cs in shapes:
			cs.disabled = true
	return s


# ---- things on the ground ("Things on the ground" in docs/FORMATS.md) -------------------------

## `item` lies on the ground from now on, on what is under `at`, at once: in the game it falls
## there.  The crosshair finds it where its picture is.
func lay(item: Dictionary, at: Vector3) -> void:
	var thing := Thing.new()
	thing.item = item
	thing.place = _settle(at, false)
	thing.picture = add_billboard(item, thing.place)
	var first: Dictionary = item.frames[0]
	var cyl := CylinderShape3D.new()
	cyl.radius = first.w * info.pixel * float(first.scale) / 2.0
	cyl.height = first.h * info.pixel * float(first.scale)
	thing.shape = CollisionShape3D.new()
	thing.shape.shape = cyl
	thing.shape.position = thing.place + Vector3(0.0, cyl.height / 2.0, 0.0)
	thing.shape.set_meta("thing", thing)
	_ghost.add_child(thing.shape)
	things.append(thing)


## It has been picked up.
func take(thing: Thing) -> void:
	things.erase(thing)
	thing.picture.queue_free()
	thing.shape.free()


## SetSprite: show or hide a decoration, or give it another picture (a picked fruit tree).
func set_sprite(index: int, shown: bool, sprite: String) -> void:
	var s: Sprite3D = _board_by_index.get(index)
	if s == null:
		return
	sprite_swaps[index] = [shown, sprite]
	s.visible = shown
	for cs in _board_shapes.get(index, []):
		cs.disabled = not shown
	var frames: Array = info.sprites.get(sprite, [])
	if frames.is_empty():
		return
	for k in range(animated.size() - 1, -1, -1):
		if animated[k][0] == s:
			animated.remove_at(k)
	var first: Dictionary = frames[0]
	s.texture = load("res://assets/" + first.file)
	s.pixel_size = info.pixel / info.factor * float(first.scale)
	s.offset = Vector2(0.0, first.h * info.factor / 2.0)


# ---- scenery with a 3D model -----------------------------------------------------------------

static var _scenery = null      # res://models/decorations.json, by decoration name (lower case)


## The model res://models/decorations.json lists for this decoration (the ship), at the size of
## the sprite's drawn figure and turned the way the map places it, or null.  Scenery keeps its
## heading: unlike creatures it is never turned towards the player.
func _scenery_model(b: Dictionary) -> Node3D:
	if b.get("kind", "") != "decoration":
		return null
	if _scenery == null:
		_scenery = {}
		var path := "res://models/decorations.json"
		var listing = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if listing is Dictionary:
			for key in listing:
				_scenery[String(listing[key].get("decoration", key)).to_lower()] = listing[key]
	var entry = _scenery.get(String(b.name).to_lower())
	if entry == null or not ResourceLoader.exists("res://models/" + String(entry.model)):
		return null
	var model := (load("res://models/" + String(entry.model)) as PackedScene).instantiate() as Node3D
	var box := AABB()
	var first_box := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var up: Node = mi
		while up != model:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		box = xf * mi.get_aabb() if first_box else box.merge(xf * mi.get_aabb())
		first_box = false
	if first_box or box.size.y <= 0.0:
		model.free()
		return null
	var frame: Dictionary = b.frames[0]
	var unit: float = info.pixel * float(frame.scale)             # metres per sprite pixel
	var k: float = float(frame.body[0]) * unit / box.size.y
	model.scale = Vector3.ONE * k
	model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * k
	var holder := Node3D.new()
	holder.name = "Model"
	holder.position = Vector3(0.0, float(frame.body[1]) * unit, 0.0)
	# The model's front is +Z.  The game's yaw runs from game +x (Godot +x) towards game +y
	# (Godot -z), 2048 to a turn; a builder that predates the yaw field leaves it to the listing.
	holder.rotation.y = float(_scenery_yaw(b, entry)) / 2048.0 * TAU + PI / 2.0
	add_model_relief(model, String(entry.model).get_basename())
	holder.add_child(model)
	return holder


## The decoration's yaw: from the build when it carries one, else from the placements listed with
## the model (by map and place, to the nearest metre), else 0.
func _scenery_yaw(b: Dictionary, entry: Dictionary) -> int:
	if b.has("yaw"):
		return int(b.yaw)
	for p in entry.get("placements", []):
		if String(p.map) == map and absf(float(p.pos[0]) * info.pixel - float(b.pos[0])) < 1.0 \
				and absf(-float(p.pos[1]) * info.pixel - float(b.pos[2])) < 1.0:
			return int(p.yaw)
	return 0


# ---- creatures with a 3D model ---------------------------------------------------------------

# A creature is shown, moved and turned by creatures.gd (`herd`): as the model that
# res://models/monsters.json lists for it, or else as the game's sprite.


## Give every surface of a model its relief map, res://textures_bump/models/<stem>.png, while
## relief is on (key B).  One map serves the model, its clips and its tier skins alike, which
## all share the model's texture layout.
func add_model_relief(model: Node3D, stem: String) -> void:
	if not ResourceLoader.exists("res://textures_bump/models/%s.png" % stem):
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s) as BaseMaterial3D
			if m == null:
				m = mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null and not _model_relief.has(m):
				_model_relief[m] = "models/" + stem
				_relief(m, _model_relief[m])


# ---- putting creatures on the map -------------------------------------------------------------
#
# A map's creatures are those stored with it plus what its spawn points produce.  The game
# fills the spawn points when a map refills, a first visit included, and so does this: group
# size and strength are rolled from the map's row in MapStats, so each visit to a fresh map
# differs.  Once rolled, a map keeps its creatures until it refills; whoever is alive is back
# where it started each time the party comes (0x455447, 0x469e5b).

func _populate() -> void:
	# Rays only find the map's collision shapes after the physics engine has taken a step.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if _kept != null:
		var t: RefCounted = null if inside else Terrain.open(map)
		var switched: bool = t != null and _kept_hd != (ground != null)
		for c in _kept:
			var p: Vector3 = c[1]
			var kept: Dictionary = c[2] if c.size() > 2 else {}
			if switched:
				p = _on_new_ground(t, p, c[0].fly)
				if kept.has("home"):
					kept.home = _on_new_ground(t, kept.home, c[0].fly)
			_add_creature(c[0], p, kept)
		for kept in _kept_things:
			lay(kept.item, kept.place)
		if not stays:
			herd.send_back()
	else:
		for a in info.actors:
			_add_creature(a, _settle(Vector3(a.pos[0], a.pos[1], a.pos[2]), a.fly))
		for sp in info.spawns:
			spawn_group(Vector3(sp.pos[0], sp.pos[1], sp.pos[2]), int(sp.index), 0)
		for item in info.get("loose", []):
			lay(item, Vector3(item.pos[0], item.pos[1], item.pos[2]))
	populated = true
	for o in _waiting:
		summon(o)
	_waiting.clear()


## Where a creature's place `p` is once the ground has been switched.  What stood on the old
## ground stands on the new one.  What stood on something built (a step, a quay, a bridge) is put
## down again as on arrival, and stays unless the ground now rises above it.
func _on_new_ground(t: RefCounted, p: Vector3, fly: bool) -> Vector3:
	if absf(p.y - t.surface(p.x, p.z, _kept_hd)) < 0.03:
		return Vector3(p.x, t.surface(p.x, p.z, ground != null), p.z)
	return _settle(p, fly)


func _add_creature(rec: Dictionary, at: Vector3, kept := {}) -> void:
	var entry := [rec, at, kept]
	population.append(entry)
	herd.add(entry)


## Strength tier (0-2 = A-C) for a map's strength setting (1-4).
func roll_tier(difficulty: int) -> int:
	var odds: Array = TIER_ODDS[clampi(difficulty, 1, 4)]
	var r := rng.randi() % 100
	return 0 if r < odds[0] else (1 if r < odds[0] + odds[1] else 2)


## Fill one spawn point.  Index 1-3 is one of the map's three encounter slots: a group of
## random size, each member's strength rolled.  Index 4-12 is a single creature of a set
## slot and strength (4-6 = A of slot 1-3, 7-9 = B, 10-12 = C).  `count` > 0 sets the size.
## Returns the creatures added, as [record, place].
func spawn_group(at: Vector3, index: int, count: int) -> Array:
	var added: Array = []
	if index < 1 or index > 12:
		return added
	var random_group := index <= 3
	var slot := index if random_group else (index - 4) % 3 + 1
	var enc = info.encounters.get(str(slot))
	if enc == null:
		return added
	@warning_ignore("integer_division")
	var tier := (index - 4) / 3
	var n := rng.randi_range(int(enc.low), int(enc.high)) if random_group else 1
	if count > 0:
		n = count
	if population.size() + n >= MAX_CREATURES:
		return added
	var spread := SPREAD_INSIDE if inside else SPREAD_OUTSIDE
	if inside:      # measure from the floor the spawn point belongs to; some are stored under it
		at = _settle(at, false)
	for k in n:
		if random_group:
			tier = roll_tier(int(enc.difficulty))
		var rec = enc.tiers[tier]
		if rec == null:
			continue
		# The first of a group stands on the spawn point, the others at a random angle around it.
		var place := at if k == 0 else _beside(at, spread)
		added.append([rec, _settle(place, rec.fly)])
	_step_apart(at, added)
	for c in added:
		_add_creature(c[0], c[1])
	return added


## An encounter breaks a rest (0x454bd0): a group of the map's slot `slot` (1-3) comes in
## near the party, whose feet are at `at`.  False if none can: the map has no creature but
## peasants and bodies, or `dice` finds no place for it.  True once there is a place, even
## when the slot has no creature to fill it with.
func encounter(slot: int, at: Vector3, dice: RandomNumberGenerator) -> bool:
	if not herd.any_foe():
		return false
	for k in ENCOUNTER_TRIES:
		var place = _encounter_place(at, dice)
		if place != null:
			spawn_group(place, slot, 0)
			return true
	return false


## A place for an encounter at a random distance and angle from the party at `at`, or null
## if it will not do.  Indoors the game asks for the party's sector and a floor within 1024
## units of its height; here the party has to see the place, and its floor is not above it
## (_open_floor).  Outdoors the game takes only a place at one of the map's models
## (0x454dcb), so nothing comes in open country.
func _encounter_place(at: Vector3, dice: RandomNumberGenerator):
	var reach: Array = ENCOUNTER_INSIDE if inside else ENCOUNTER_OUTSIDE
	var p := _any_way(at, float(dice.randi() % int(reach[1]) + int(reach[0])) * S, dice)
	if inside:
		return _open_floor(at, p)
	return _settle(p, false) if near_built(p) else null


## Outdoors: whether `p` is less than ENCOUNTER_BUILT game units, and `more`, outside the circle
## round one of the map's models.
func near_built(p: Vector3, more := 0.0) -> bool:
	return info.get("model_circles", []).any(func(c: Array) -> bool:
		var from_middle := Vector3(p.x / S - float(c[0]), -p.z / S - float(c[1]), 0.0)
		return game.team.distance(from_middle) < float(c[2]) + ENCOUNTER_BUILT + more)


## The place `away` metres from `at` at one of the game's 2048 angles, thrown with `dice`.
func _any_way(at: Vector3, away: float, dice: RandomNumberGenerator) -> Vector3:
	var angle := float(dice.randi() % 2048) / 2048.0 * TAU
	return at + Vector3(cos(angle), 0.0, -sin(angle)) * away


## A place `spread` away from the spawn point at a random angle.  Indoors it must be in the
## open with a floor near the spawn point's height, or the spawn point itself is used.
func _beside(at: Vector3, spread: float) -> Vector3:
	var p := _any_way(at, spread, rng)
	if not inside:
		return p
	var floor_at = _open_floor(at, p)
	return at if floor_at == null else floor_at


## Indoors: the floor under `p` if `p` can be seen from `at`, the spawn point or the party
## an encounter comes to, and has a floor near that height, else null.  (The game asks for "same sector as the spawn point"; the
## viewer has no sector lookup, so "nothing solid in between" stands in for it.)
func _open_floor(at: Vector3, p: Vector3):
	var chest := Vector3(0.0, 0.5, 0.0)
	if not _ray(at + chest, Vector3(p.x, at.y, p.z) + chest, L_WORLD).is_empty():
		return null
	var hit := _ray(Vector3(p.x, at.y + STEP, p.z), Vector3(p.x, at.y - FLOOR_REACH, p.z), L_WORLD)
	return null if hit.is_empty() else hit.position


## The game lets creatures overlap when they appear, and they push each other apart as soon
## as they move.  Here they only keep out of each other's way, so that happens once, now: a member of the new
## group that overlaps another creature steps straight away from it, if the step stays in
## the open.  The first member only gives way to creatures that were there before the group.
func _step_apart(at: Vector3, group: Array) -> void:
	var others: Array = []
	for c in population:
		if c[1].distance_squared_to(at) < 36.0:
			others.append(c)
	var first_own := others.size()
	others.append_array(group)
	for turn in 8:
		var moved := false
		for j in group.size():
			var me: Array = group[j]
			for i in others.size():
				if i == first_own + j or (j == 0 and i >= first_own):
					continue
				var a: Vector3 = others[i][1]
				var b: Vector3 = me[1]
				var want := (float(others[i][0].radius) + float(me[0].radius)) * 0.85
				var gap := Vector2(b.x - a.x, b.z - a.z)
				if gap.length() >= want - 0.01 or absf(a.y - b.y) > 1.0:
					continue
				var away := gap.normalized() if gap.length() > 0.01 else Vector2.from_angle(rng.randf() * TAU)
				var p := Vector3(a.x + away.x * want, b.y, a.z + away.y * want)
				if inside:
					var floor_at = _open_floor(at, p)
					if floor_at == null:
						continue
					p = floor_at
				me[1] = _settle(p, me[0].fly)
				moved = true
		if not moved:
			return


## The party leaves the map: whoever is dying has died (0x455743, 0x46e91c), and whoever a push still
## has in the air, and a body that still falls, comes to rest where it would have.
func _land() -> void:
	for c in herd.all.duplicate():
		if c.state == herd.DYING:
			herd.died(c)
		if c.ragdoll != null or (c.push != Vector3.ZERO and not c.rec.fly):
			c.entry[1] = _settle(c.place, false)


## Where a creature put at `p` comes to rest.  The game stores many spawn points below the
## ground or high above it and sorts that out when creatures first move: one below the
## ground is lifted onto it, a walking one in the air drops to what is under it, a flying
## one stays at its height.
func _settle(p: Vector3, fly: bool) -> Vector3:
	if inside:
		# The floor at or under the creature, or failing that the lowest one just above it.
		for lift in [STEP, 0.6, 1.0, 1.5, 2.0]:
			var under := _ray(p + Vector3(0.0, lift, 0.0), p - Vector3(0.0, 30.0, 0.0), L_WORLD)
			if not under.is_empty():
				return p if fly and p.y >= under.position.y else under.position
		return p
	var ground := SEA
	var t := _ray(Vector3(p.x, 600.0, p.z), Vector3(p.x, SEA, p.z), L_TERRAIN)
	if not t.is_empty():
		ground = t.position.y
	if p.y <= ground:
		return Vector3(p.x, ground, p.z)
	if fly:
		return p
	var hit := _ray(p + Vector3(0.0, STEP, 0.0), Vector3(p.x, ground - 0.5, p.z), L_WORLD)
	return Vector3(p.x, ground, p.z) if hit.is_empty() else hit.position


## The ground (or the sea) at a place outdoors.
func floor_at(x: float, z: float) -> Vector3:
	return _settle(Vector3(x, SEA - 1.0, z), false)


## A ray against the map itself; trees and other solid sprites do not count.
## What solid thing of the map (walls, ground, models; not trees and the like) the segment
## from..to meets first, or {}.  For missiles; one the ground does not stop is `past_ground`.
func ray(from: Vector3, to: Vector3, past_ground := false) -> Dictionary:
	return _ray(from, to, L_WORLD, past_ground)


## True if nothing solid of the map stands between two places: the line of sight creatures
## and the party need to shoot and to be hit.  MM6.exe's (0x4080c0) looks at the faces of a
## dungeon or of an outdoor map's models and never at the ground: `past_ground` does so too.
func sees(from: Vector3, to: Vector3, past_ground := false) -> bool:
	return _ray(from, to, L_WORLD, past_ground).is_empty()


func _ray(from: Vector3, to: Vector3, mask: int, past_ground := false) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = [_board_solids.get_rid()]
	if past_ground:
		q.exclude += [_terrain.get_rid(), _sea.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


## SummonMonsters: a script asks for `count` creatures of a slot and strength at a place.
## The game builds a spawn point for it (index = slot + 3 x strength) and fills it as usual.
func summon(o: Dictionary) -> void:
	if not populated:
		_waiting.append(o)
		return
	spawn_group(g2w([o.x, o.y, o.z]), int(o.mapMonster) + 3 * int(o.tier), int(o.count))
