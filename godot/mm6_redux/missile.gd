extends Sprite3D
## What flies or explodes: a missile of the game's object list, or the explosion it turns into,
## as the game's pictures show it or in high resolution, whichever Shift+T shows now (level.gd,
## hd_textures).  The game's is a sprite that shows the side it is seen from and plays its frames.
## In high resolution
## - what has a shape (an arrow, a rock, a swirl) has a redrawn picture for each of the
##   game's, in res://spells_hd (tools/hd_spells.py);
## - fire, ice, lightning, smoke and poison are drawn by a shader (shaders/spell.gdshader), as
##   EFFECTS says, by the names of the game's pictures.
## Either way it is as large as the game's from frame to frame, and lasts as long.  What has
## neither, as in a checkout without the redrawn pictures, stays the game's.
##
##   var m := Missile.new()
##   m.setup(listed, level)      # an entry of world.json "missiles"
##   m.turn(velocity, delta)     # every frame

const DIR := "res://spells_hd/"
const ROOM := 1.2           # a redrawn picture shows this much more than the game's, for its glow (tools/hd_spells.py), and an effect's square too
const TICK := 1.0 / 128.0
enum Look {GAME, REDRAWN, EFFECT}
enum {BALL, CLOUD, FLAME, RAYS, SPLASH}     # the shader's shapes

# What the shader draws in place of each animation, by the name of its pictures without the
# letter that numbers them (with "_p" and the palette, where the game gave them another one):
# `last`, the last of its letters, at which it is over (the game plays some of
# them in another order, or only a part); `shape`; `colours` from the coldest to the hottest,
# after those of the pictures; and the shader's other settings where they are not its own.
const EFFECTS := {
	"proj03": {last = "f", shape = BALL, tongue = 0.35, wide = 1.15, colours = ["3a0f03", "a83206", "ee5a02", "fa8a08", "fcc22c", "fff6c0"]},      # Fireball
	"proj02": {last = "f", shape = BALL, tongue = 0.75, wide = 0.85, colours = ["7a2408", "d5560f", "f18513", "f8b018", "fbdc3c", "fffbc8"]},      # Fire Blast
	"effec14": {last = "f", shape = BALL, tongue = 0.35, rise = 0.5, wide = 1.4, colours = ["5a0805", "b12509", "de4303", "f67401", "fbc83c", "fffab8"]},     # Fire Bolt
	"proj04": {last = "f", shape = BALL, tongue = 0.5, rise = 0.5, colours = ["3a0605", "a01c08", "dc2c05", "ee5201", "f69a08", "ffe07a"]},       # Meteor Shower
	"proj07": {last = "f", shape = BALL, tongue = 0.5, rise = 0.5, colours = ["1c2c3a", "395882", "4783a0", "56a3b4", "8fd0c8", "e8fff6"]},       # Starburst
	"proj10": {last = "f", shape = BALL, tongue = 0.35, colours = ["0a0846", "1220a0", "0350f8", "0684fa", "18c8fa", "d0faff"]},      # Cold Beam
	"proj23": {last = "f", shape = BALL, tongue = 0.25, colours = ["4d5c70", "8fa8bc", "bccad4", "d8e6ec", "f0f8fc", "ffffff"]},      # Ice Bolt and Ice Blast
	"proj13": {last = "f", shape = BALL, tongue = 0.12, arcs = 1.0, colours = ["0c0a07", "1c160f", "2c2218", "4a3a26", "d8c060", "fffce0"]},      # Lightning Bolt and Implosion
	"explo01": {last = "f", shape = CLOUD, smoke = 0.95, hot = 1.0, colours = ["140302", "4a120a", "a2331a", "ef6c29", "fbcc48", "fffdf0"]},
	"explo02": {last = "f", shape = CLOUD, wide = 1.2, smoke = 0.95, colours = ["300402", "7c1404", "b83208", "ec660e", "fbb02a", "fffbb0"]},
	"explo06": {last = "f", shape = CLOUD, smoke = 0.8, hot = 0.9, wide = 1.15, colours = ["01407c", "0a70d8", "2c98f8", "6cc0fb", "b8e4fb", "ffffff"]},
	"explo13": {last = "f", shape = CLOUD, smoke = 0.85, arcs = 1.0, wide = 1.15, colours = ["484446", "6a5e58", "7c7571", "998b79", "c4c298", "fcfce4"]},
	"explo12": {last = "f", shape = CLOUD, ring = 1.0, wide = 1.1, colours = ["180f54", "6f2293", "d8486a", "ee7a62", "f6be8c", "fffcf4"]},
	"explo05": {last = "e", shape = CLOUD, smoke = 0.95, hot = 0.62, specks = 0.6, colours = ["1a2805", "35490a", "507709", "869f34", "c8cc3a", "f6f8c0"]},
	"splat06": {last = "e", shape = CLOUD, smoke = 0.95, hot = 0.55, specks = 0.5, speck = "fff27a", colours = ["10153b", "2c4070", "4d6397", "7c8cb4", "c0cce0", "fbfcff"]},
	"effec10": {last = "f", shape = FLAME, specks = 0.25, speck = "fac83a", colours = ["7a1c02", "d84604", "ee6a0a", "f49a0c", "fac83a", "fff0a0"]},
	"explo03": {last = "f", shape = RAYS, least = 0.75, smoke = 0.6, kindle = 0.28, colours = ["5a1002", "c43607", "f6920f", "f7de34", "fbf8a8", "ffffff"]},
	"explo03_p003": {last = "f", shape = RAYS, smoke = 0.9, colours = ["16202c", "2e414f", "477c80", "65b290", "8cecb8", "f4fbc8"]},
	"proj05": {last = "f", shape = RAYS, rays = 19, bend = 0.8, wide = 1.7, least = 0.75, thick = 1.6, smoke = 0.9, colours = ["10143f", "2a3c78", "5468a8", "8a9cd8", "c8d4f8", "ffffff"]},
	"effec08_p001": {last = "d", shape = RAYS, rays = 8, bend = 0.0, smoke = 0.6, colours = ["4a1408", "a81a14", "d83828", "ee7434", "fac890", "fffaf0"]},
	"explo07": {last = "f", shape = SPLASH, smoke = 1.0, colours = ["0a0f05", "15260a", "1f4a08", "3a6c10", "61a814", "b4e84c"]},
}

var look := Look.GAME       # how it is shown now
var picture := ""           # and the name of the game's picture that is due
var _level: Node3D
var _sides: Array = []      # the eight sides it is seen from, [[[the game's picture, seconds, its entry in "views", the redrawn one or null] ...], mirrored]
var _clock := 0.0           # seconds into its animation
var _effect := {}           # the entry of EFFECTS the square is made for
var _square: MeshInstance3D # what the shader draws on, or null

static var _quad: QuadMesh


## The object of world.json "missiles" that `listed` is, in `level`.  One with a colour in the
## game's list gives light of that colour (how far and how bright is the viewer's own).
func setup(listed: Dictionary, level: Node3D) -> void:
	_level = level
	billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	shaded = false
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for v in listed.get("views", []):
		var frames: Array = []
		for fr in v[0]:
			if fr.has("file"):
				var redrawn := DIR + String(fr.file).get_file()
				frames.append([load("res://assets/" + fr.file), maxf(float(fr.get("time", 0.0625)), TICK), fr,
					load(redrawn) if ResourceLoader.exists(redrawn) else null])
		_sides.append([frames, bool(v[1])])
	if _shows_nothing():
		texture = PlaceholderTexture2D.new()
		pixel_size = 0.01
		modulate = Color(1.0, 0.9, 0.6)
	var light: Array = listed.get("light", [])
	if light.size() == 3:
		var glow := OmniLight3D.new()
		glow.light_color = Color8(int(light[0]), int(light[1]), int(light[2]))
		glow.omni_range = 4.0 if float(listed.get("speed", 0)) > 0.0 else 6.0
		glow.light_energy = 2.0
		glow.shadow_enabled = false
		add_child(glow)


## How long one side of its animation runs, in seconds.
func lasts() -> float:
	var total := 0.0
	if not _shows_nothing():
		for fr in _sides[0][0]:
			total += float(fr[1])
	return total


## Show it from the side the camera sees it, flying with `velocity`, `delta` seconds on in
## its animation (round and round; `once`: it stays on its last frame).
func turn(velocity: Vector3, delta := 0.0, once := false) -> void:
	var cam := get_viewport().get_camera_3d()
	if _shows_nothing() or cam == null:
		return
	var to := cam.global_position - position
	var side := posmod(roundi(angle_difference(atan2(to.x, to.z), atan2(velocity.x, velocity.z)) / (TAU / 8.0)), 8)
	var one: Array = _sides[side if side < _sides.size() else 0]
	if one[0].is_empty():
		one = _sides[0]
	var frames: Array = one[0]
	var total := 0.0
	for fr in frames:
		total += float(fr[1])
	_clock += delta
	var t := minf(_clock, total - 0.0001) if once else fposmod(_clock, total)
	var k := 0
	while k < frames.size() - 1 and t >= float(frames[k][1]):
		t -= float(frames[k][1])
		k += 1
	var due: Array = frames[k]
	picture = String(due[2].file).get_file().get_basename()
	look = Look.GAME
	if _level.hd_textures and EFFECTS.has(_animation(due)):
		look = Look.EFFECT
	elif _level.hd_textures and due[3] != null:
		look = Look.REDRAWN
	if _square != null:
		_square.visible = look == Look.EFFECT
	if look == Look.EFFECT:
		texture = null
		var share := clampf(t / float(due[1]), 0.0, 1.0) - 0.5
		var other := k + (1 if share > 0.0 else -1)
		var near: Array = due if once and (other < 0 or other == frames.size()) else frames[posmod(other, frames.size())]
		_draw_effect(due, near if _animation(near) == _animation(due) else due, absf(share))
		return
	texture = due[3] if look == Look.REDRAWN else due[0]
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if look == Look.REDRAWN else SpriteBase3D.ALPHA_CUT_DISCARD     # a redrawn glow has soft edges
	flip_h = one[1]
	pixel_size = _unit(due) * float(due[2].w) * (ROOM if look == Look.REDRAWN else 1.0) / texture.get_width()


## No picture of the game's shows it, from any side.
func _shows_nothing() -> bool:
	return _sides.is_empty() or _sides[0][0].is_empty()


## Metres to a pixel of the game's picture of `frame`.
func _unit(frame: Array) -> float:
	return _level.info.pixel * float(frame[2].get("scale", 1.0))


## What animation `frame` is of, as EFFECTS names it.
func _animation(frame: Array) -> String:
	var whole := String(frame[2].file).get_file().get_basename()
	return _name(frame).left(-1) + whole.substr(_name(frame).length())


func _name(frame: Array) -> String:
	return String(frame[2].file).get_file().get_basename().get_slice("_p", 0)


## The effect, `share` of the way from the middle of `frame` to that of the one before or after
## it, `near`: how far on it is follows from the pictures' letters, and how large it is and
## where from what is drawn in them.
func _draw_effect(frame: Array, near: Array, share: float) -> void:
	var effect: Dictionary = EFFECTS[_animation(frame)]
	if effect != _effect:
		_effect = effect
		_make_square()
	var from := _state(frame)
	var to := _state(near)
	if absf(from[0] - to[0]) > 0.5:     # it begins anew
		to = from
	var mat: ShaderMaterial = _square.material_override
	mat.set_shader_parameter("age", lerpf(from[0], to[0], share))
	mat.set_shader_parameter("radius", lerpf(from[1], to[1], share))
	mat.set_shader_parameter("middle", lerpf(from[2], to[2], share))
	mat.set_shader_parameter("clock", _clock)
	mat.set_shader_parameter("unit", _unit(frame))
	var width: float = maxf(maxf(frame[2].w, frame[2].h), maxf(near[2].w, near[2].h))
	mat.set_shader_parameter("quad", Vector2(width, width) * ROOM)
	_square.extra_cull_margin = width * ROOM * _unit(frame)


## [how far on it is, 0 to 1; half the height of what is drawn, and how far its middle is above
## the picture's, both in the game's pixels] of a frame.
func _state(frame: Array) -> Array:
	var high := float(frame[2].body[0])
	return [clampf(float(_name(frame).unicode_at(_name(frame).length() - 1) - "a".unicode_at(0)) / float(String(_effect.last).unicode_at(0) - "a".unicode_at(0)), 0.0, 1.0),
		high / 2.0, float(frame[2].body[1]) + high / 2.0 - float(frame[2].h) / 2.0]


## The square, with what `_effect` says.
func _make_square() -> void:
	if _square == null:
		if _quad == null:
			_quad = QuadMesh.new()
		_square = MeshInstance3D.new()
		_square.mesh = _quad
		_square.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_square)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/spell.gdshader")
	mat.set_shader_parameter("shape", _effect.shape)
	mat.set_shader_parameter("seed", float(get_instance_id() % 89))
	mat.set_shader_parameter("colours", PackedColorArray(_effect.colours.map(func(c: String) -> Color: return Color(c))))
	for key in ["wide", "least", "thick", "kindle", "hot", "tongue", "rise", "bend", "rays", "arcs", "specks", "ring", "smoke"]:
		if _effect.has(key):
			mat.set_shader_parameter(key, _effect[key])
	if _effect.has("speck"):
		mat.set_shader_parameter("speck", Color(_effect.speck))
	_square.material_override = mat
