extends Sprite3D
## What flies or explodes: a missile of the game's object list, or the explosion it turns into,
## as the game's pictures show it or in high resolution, whichever Shift+T shows now (level.gd,
## hd_textures).  The game's is a sprite that shows the side it is seen from and plays its frames.
## In high resolution
## - what has a shape (an arrow, a rock, a swirl) has a redrawn picture for each of the
##   game's, in res://spells_hd (tools/hd_spells.py);
## - fire, ice, lightning, smoke, poison and stars are drawn by a shader (shaders/spell.gdshader), as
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
enum {BALL, CLOUD, FLAME, RAYS, SPLASH, STARS}      # the shader's shapes

# What the shader draws in place of each animation, by the name of its pictures without the
# letter that numbers them (with "_p" and the palette, where the game gave them another one):
# `last`, the last of its letters, at which it is over (the game plays some of
# them in another order, or only a part); `shape`; `colours` from the coldest to the hottest,
# after those of the pictures; and the shader's other settings where they are not its own.
# `drawn`, by letter: the height of what is drawn in a picture and the gap below it, where the
# build measured (world.json, "body") a speck far off with it.
const EFFECTS := {
	"proj03": {last = "f", shape = BALL, tongue = 0.35, wide = 1.15, colours = ["3a0f03", "a83206", "ee5a02", "fa8a08", "fcc22c", "fff6c0"]},      # Fireball
	"proj02": {last = "f", shape = BALL, tongue = 0.75, wide = 0.85, colours = ["7a2408", "d5560f", "f18513", "f8b018", "fbdc3c", "fffbc8"]},      # Fire Blast
	"effec14": {last = "f", shape = BALL, tongue = 0.35, rise = 0.5, wide = 1.4, colours = ["5a0805", "b12509", "de4303", "f67401", "fbc83c", "fffab8"]},     # Fire Bolt
	"proj04": {last = "f", shape = BALL, tongue = 0.5, rise = 0.5, colours = ["3a0605", "a01c08", "dc2c05", "ee5201", "f69a08", "ffe07a"]},       # Meteor Shower
	"proj07": {last = "f", shape = BALL, tongue = 0.5, rise = 0.5, colours = ["1c2c3a", "395882", "4783a0", "56a3b4", "8fd0c8", "e8fff6"]},       # Starburst
	"proj10": {last = "f", shape = BALL, tongue = 0.35, colours = ["0a0846", "1220a0", "0350f8", "0684fa", "18c8fa", "d0faff"]},      # Cold Beam
	"proj23": {last = "f", shape = BALL, tongue = 0.25, colours = ["4d5c70", "8fa8bc", "bccad4", "d8e6ec", "f0f8fc", "ffffff"]},      # Ice Bolt and Ice Blast
	"proj18": {last = "f", shape = BALL, tongue = 0.12, colours = ["020008", "1c0a80", "5612d0", "8c24f4", "d894ff", "ffffff"]},      # Slow and Paralyze
	"proj19": {last = "f", shape = BALL, tongue = 0.12, colours = ["000000", "060505", "1c1a1a", "5c5856", "ccc8c4", "ffffff"]},      # Finger of Death and Dark Containment
	"proj13": {last = "f", shape = BALL, tongue = 0.12, arcs = 1.0, colours = ["0c0a07", "1c160f", "2c2218", "4a3a26", "d8c060", "fffce0"]},      # Lightning Bolt and Implosion
	"explo01": {last = "f", shape = CLOUD, smoke = 0.95, hot = 1.0, colours = ["140302", "4a120a", "a2331a", "ef6c29", "fbcc48", "fffdf0"]},      # bursts: Fire Blast's, Meteor Shower's; Incinerate
	"explo02": {last = "f", shape = CLOUD, wide = 1.2, smoke = 0.95, colours = ["300402", "7c1404", "b83208", "ec660e", "fbb02a", "fffbb0"]},      # bursts: Fireball's, Inferno's, Sun Ray's; Dragon Breath
	"explo06": {last = "f", shape = CLOUD, smoke = 0.8, hot = 0.9, wide = 1.15, colours = ["01407c", "0a70d8", "2c98f8", "6cc0fb", "b8e4fb", "ffffff"]},      # bursts: Cold Beam's, Ice Bolt's, Ice Blast's
	"explo13": {last = "f", shape = CLOUD, smoke = 0.85, arcs = 1.0, wide = 1.15, colours = ["484446", "6a5e58", "7c7571", "998b79", "c4c298", "fcfce4"]},      # Lightning Bolt's burst
	"explo12": {last = "f", shape = CLOUD, ring = 1.0, wide = 1.1, colours = ["180f54", "6f2293", "d8486a", "ee7a62", "f6be8c", "fffcf4"]},      # Death Blossom's burst
	"splat03": {last = "c", shape = BALL, tongue = 0.3, hollow = 0.75, wide = 0.95, arcs = 1.0, smoke = 0.7, colours = ["1c0400", "6a1004", "c03008", "f07808", "f8d828", "fffff0"]},      # Finger of Death's burst
	"explo05": {last = "e", drawn = {c = [101, 32]}, shape = CLOUD, smoke = 0.95, hot = 0.62, specks = 0.6, colours = ["1a2805", "35490a", "507709", "869f34", "c8cc3a", "f6f8c0"]},      # Toxic Cloud and its burst, Acid Burst's burst
	"splat06": {last = "e", shape = CLOUD, smoke = 0.95, hot = 0.55, specks = 0.5, speck = "fff27a", colours = ["10153b", "2c4070", "4d6397", "7c8cb4", "c0cce0", "fbfcff"]},      # Moon Ray
	"effec10": {last = "f", shape = FLAME, specks = 0.25, speck = "fac83a", colours = ["7a1c02", "d84604", "ee6a0a", "f49a0c", "fac83a", "fff0a0"]},      # bursts: Fire Bolt's, Ring of Fire's
	"explo03": {last = "f", shape = RAYS, least = 0.75, smoke = 0.6, kindle = 0.28, colours = ["5a1002", "c43607", "f6920f", "f7de34", "fbf8a8", "ffffff"]},      # Ring of Fire, Mind Blast, Psychic Shock; bursts: Static Charge's, Sparks', Starburst's
	"explo03_p003": {last = "f", shape = RAYS, smoke = 0.9, colours = ["16202c", "2e414f", "477c80", "65b290", "8cecb8", "f4fbc8"]},      # the end of Acid Burst's burst
	"proj05": {last = "f", shape = RAYS, rays = 19, bend = 0.8, wide = 1.7, least = 0.75, thick = 1.6, smoke = 0.9, colours = ["10143f", "2a3c78", "5468a8", "8a9cd8", "c8d4f8", "ffffff"]},      # Static Charge and Sparks
	"effec08_p001": {last = "d", drawn = {b = [60, 71]}, shape = RAYS, rays = 8, bend = 0.0, least = 0.85, smoke = 0.6, colours = ["4a1408", "a81a14", "d83828", "ee7434", "fac890", "fffaf0"]},      # Sun Ray
	"effec08": {last = "d", drawn = {a = [36, 86], b = [60, 71]}, shape = RAYS, rays = 8, bend = 0.0, least = 0.85, core = 0.45, smoke = 0.6, colours = ["500838", "c01888", "f040a0", "fbd030", "fff8a0", "ffffff"]},      # Stun, Turn to Stone and their bursts
	"effec06": {last = "d", shape = STARS, rays = 20, globe = 0.27, gather = 0.7, wide = 0.8, smoke = 0.9, colours = ["2a18a0", "6a30e0", "c848b0", "f49a48", "fce068", "ffffff"]},      # Turn Undead's, Charm's, Mass Fear's and Feeblemind's bursts
	"spark01": {last = "f", shape = STARS, rays = 24, star = 0.05, thin = 0.95, wide = 1.3, smoke = 0.5, colours = ["2a2a00", "6a6a00", "b0b000", "e4e41c", "fcfc58", "ffffe0"]},      # Slow's burst
	"spark02": {last = "f", shape = STARS, rays = 26, star = 0.065, twinkle = 0.8, wide = 0.78, smoke = 0.5, colours = ["003008", "00701a", "10b838", "58ec80", "d0fcdc", "ffffff"]},      # Dispel Magic's
	"spark03": {last = "f", shape = STARS, rays = 26, star = 0.085, twinkle = 0.7, wide = 0.78, smoke = 0.9, colours = ["500010", "900020", "c80c38", "e82850", "f84870", "ff90a8"]},      # Paralyze's, Mass Curse's, Shrinking Ray's and Reanimate's
	"explo07": {last = "f", shape = SPLASH, smoke = 1.0, colours = ["0a0f05", "15260a", "1f4a08", "3a6c10", "61a814", "b4e84c"]},      # Poison Spray and its burst, Acid Burst
}

## One frame of the animation of one side.
class Frame:
	var picture := ""       # the name of the game's picture
	var animation := ""     # what it is a moment of, as EFFECTS names it
	var letter := 0         # and which, by the letter that numbers it
	var seconds := 0.0      # how long it is shown
	var size := Vector2.ZERO    # of the game's picture, in metres, as are
	var radius := 0.0       # half the height of what is drawn in it, and
	var middle := 0.0       # how far the middle of that is above the picture's

	var _path := ""
	var _game: Texture2D

	# The redrawn pictures asked for so far.  Loading one takes some 10 ms: each is loaded when
	# it is first due, and kept, so that a cast does not hold up the game.
	static var _kept := {}

	## `entry`: a frame of an object's "views" in world.json, which has a picture; `pixel`: metres to a pixel at scale 1.
	func _init(entry: Dictionary, pixel: float) -> void:
		picture = String(entry.file).get_file().get_basename()
		var name := picture.get_slice("_p", 0)      # without the palette, where the game gave it another
		animation = name.left(-1) + picture.substr(name.length())
		letter = name.unicode_at(name.length() - 1)
		seconds = maxf(float(entry.get("time", 0.0625)), TICK)
		_path = "res://assets/" + String(entry.file)
		var unit := pixel * float(entry.get("scale", 1.0))
		var drawn: Array = EFFECTS.get(animation, {}).get("drawn", {}).get(name.right(1), entry.body)
		size = Vector2(entry.w, entry.h) * unit
		radius = float(drawn[0]) / 2.0 * unit
		middle = float(drawn[1]) * unit + radius - size.y / 2.0

	## The game's picture.
	func game() -> Texture2D:
		if _game == null:
			_game = load(_path)
		return _game

	## The redrawn one, or null if there is none.
	func redrawn() -> Texture2D:
		if not _kept.has(picture):
			var path := DIR + picture + ".png"
			_kept[picture] = load(path) if ResourceLoader.exists(path) else null
		return _kept[picture]


## The animation as it is seen from one side.
class View:
	var frames: Array[Frame] = []
	var mirrored := false

	func seconds() -> float:
		var total := 0.0
		for frame in frames:
			total += frame.seconds
		return total


var look := Look.GAME       # how it is shown now
var picture := ""           # and the name of the game's picture that is due
var _level: Node3D
var _sides: Array[View] = []    # the eight it is seen from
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
	for view in listed.get("views", []):
		var side := View.new()
		side.mirrored = bool(view[1])
		for entry in view[0]:
			if entry.has("file"):
				side.frames.append(Frame.new(entry, level.info.pixel))
		_sides.append(side)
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
	return 0.0 if _shows_nothing() else _sides[0].seconds()


## Show it from the side the camera sees it, flying with `velocity`, `delta` seconds on in
## its animation (round and round; `once`: it stays on its last frame).
func turn(velocity: Vector3, delta := 0.0, once := false) -> void:
	var cam := get_viewport().get_camera_3d()
	if _shows_nothing() or cam == null:
		return
	var to := cam.global_position - position
	var nth := posmod(roundi(angle_difference(atan2(to.x, to.z), atan2(velocity.x, velocity.z)) / (TAU / 8.0)), 8)
	var side: View = _sides[nth if nth < _sides.size() and not _sides[nth].frames.is_empty() else 0]
	var frames := side.frames
	var total := side.seconds()
	_clock += delta
	var t := minf(_clock, total - 0.0001) if once else fposmod(_clock, total)
	var k := 0
	while k < frames.size() - 1 and t >= frames[k].seconds:
		t -= frames[k].seconds
		k += 1
	var due := frames[k]
	picture = due.picture
	look = Look.GAME
	if _level.hd_textures and EFFECTS.has(due.animation):
		look = Look.EFFECT
	elif _level.hd_textures and due.redrawn() != null:
		look = Look.REDRAWN
	if _square != null:
		_square.visible = look == Look.EFFECT
	if look == Look.EFFECT:
		texture = null
		var share := clampf(t / due.seconds, 0.0, 1.0) - 0.5
		var other := k + (1 if share > 0.0 else -1)
		var near := due if once and (other < 0 or other == frames.size()) else frames[posmod(other, frames.size())]
		_draw_effect(due, near if near.animation == due.animation else due, absf(share))
		return
	texture = due.redrawn() if look == Look.REDRAWN else due.game()
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if look == Look.REDRAWN else SpriteBase3D.ALPHA_CUT_DISCARD     # a redrawn glow has soft edges
	flip_h = side.mirrored
	pixel_size = due.size.x * (ROOM if look == Look.REDRAWN else 1.0) / texture.get_width()


## No picture of the game's shows it, from any side.
func _shows_nothing() -> bool:
	return _sides.is_empty() or _sides[0].frames.is_empty()


## The effect, `share` of the way from the middle of `frame` to that of the one before or after
## it, `near`: how far on it is follows from the pictures' letters, and how large it is and
## where from what is drawn in them.
func _draw_effect(frame: Frame, near: Frame, share: float) -> void:
	var effect: Dictionary = EFFECTS[frame.animation]
	if effect != _effect:
		_effect = effect
		_make_square()
	var age := _age(frame)
	if absf(age - _age(near)) > 0.5:        # it begins anew
		near = frame
	var mat: ShaderMaterial = _square.material_override
	mat.set_shader_parameter("age", lerpf(age, _age(near), share))
	mat.set_shader_parameter("radius", lerpf(frame.radius, near.radius, share))
	mat.set_shader_parameter("middle", lerpf(frame.middle, near.middle, share))
	mat.set_shader_parameter("clock", _clock)
	var width := maxf(maxf(frame.size.x, frame.size.y), maxf(near.size.x, near.size.y)) * ROOM
	mat.set_shader_parameter("quad", Vector2(width, width))
	_square.extra_cull_margin = width


## How far on the effect is at `frame`, 0 to 1.
func _age(frame: Frame) -> float:
	var first := "a".unicode_at(0)
	return clampf(inverse_lerp(first, String(_effect.last).unicode_at(0), frame.letter), 0.0, 1.0)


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
	mat.set_shader_parameter("seed", float(get_instance_id() % 89))
	for setting in _effect:         # all but `last` and `drawn` are the shader's
		var value: Variant = _effect[setting]
		if setting == "colours":
			value = PackedColorArray(value.map(func(c: String) -> Color: return Color(c)))
		elif setting == "speck":
			value = Color(value)
		if setting not in ["last", "drawn"]:
			mat.set_shader_parameter(setting, value)
	_square.material_override = mat
