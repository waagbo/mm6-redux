extends Control
## The room of a building: the game's small looping video (460 x 344), shown in the
## opening of the screen frame while the party is inside.  tools/build_godot.py stores
## each video as one sheet of its frames in res://assets/rooms, with its sound beside it;
## the folder is hidden from Godot's importer and read as it is.
##
## Not the game's: where res://houses_hd has a wide, high resolution still of the room
## (tools/hd_houses.py) and `hd` is on, the still fills the opening, also a wide one,
## and the video only adds what moves in it (room.gdshader).

const DIR := "res://assets/rooms/"
const HD_DIR := "res://houses_hd/"
const SIZE := Vector2(460.0, 344.0)
const HD_WIDE := 804.0      # how wide a still is, in pixels of the game's screen
const Blend := preload("res://room.gdshader")

var video := ""             # the one that is playing, "" for none
var frames := 0
var cols := 1
var fps := 10.0
var frame := 0
var hd := true              # show the wide still where there is one
var wide := 0.0             # how much wider than the video the opening is, in pixels of the game's screen

var _sheet: ImageTexture
var _still: ImageTexture
var _blend: ShaderMaterial
var _time := 0.0
var _voice: AudioStreamPlayer

static var _listing = null      # rooms.json: video -> {frames, cols, fps, sound}


static func listing() -> Dictionary:
	if _listing == null:
		var read = JSON.parse_string(FileAccess.get_file_as_string(DIR + "rooms.json")) \
			if FileAccess.file_exists(DIR + "rooms.json") else null
		_listing = read if read is Dictionary else {}
	return _listing


static func has(name: String) -> bool:
	return listing().has(name) and FileAccess.file_exists(DIR + name + ".webp")


## True if the room has a wide, high resolution still.
static func has_still(name: String) -> bool:
	return FileAccess.file_exists(HD_DIR + name + ".webp")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	clip_contents = true
	visible = false
	_voice = AudioStreamPlayer.new()
	add_child(_voice)


## Show a room.  `heard`: also play the video's own sound, on bus `bus`.  False if the
## build has no such video.
func play(name: String, heard: bool, bus := "Master") -> bool:
	stop()
	if not has(name):
		return false
	var picture := Image.new()
	if picture.load_webp_from_buffer(FileAccess.get_file_as_bytes(DIR + name + ".webp")) != OK:
		return false
	var meta: Dictionary = listing()[name]
	_sheet = ImageTexture.create_from_image(picture)
	_still = null
	if hd and has_still(name):
		var still := Image.new()
		if still.load_webp_from_buffer(FileAccess.get_file_as_bytes(HD_DIR + name + ".webp")) == OK:
			still.generate_mipmaps()
			_still = ImageTexture.create_from_image(still)
	video = name
	frames = int(meta.frames)
	cols = int(meta.cols)
	fps = float(meta.fps)
	restart()
	visible = true
	if heard and meta.get("sound", false) and FileAccess.file_exists(DIR + name + ".wav"):
		var s := AudioStreamWAV.load_from_file(DIR + name + ".wav")
		if s != null:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = s.data.size() / (4 if s.stereo else 2)
			_voice.stream = s
			_voice.bus = bus
			_voice.play()
	return true


func stop() -> void:
	_voice.stop()
	_voice.stream = null
	_sheet = null
	_still = null
	material = null
	video = ""
	frames = 0
	visible = false


## Back to the first frame, as the game does after every click inside a building.
func restart() -> void:
	frame = 0
	_time = 0.0
	queue_redraw()


func playing_sound() -> bool:
	return _voice.playing


## True while the wide still shows, with the video's motion on it.
func shows_still() -> bool:
	return _still != null and _sheet != null


func _process(delta: float) -> void:
	if _sheet == null or frames < 2:
		return
	_time += delta
	var now := int(_time * fps) % frames
	if now != frame:
		frame = now
		queue_redraw()


func _draw() -> void:
	if shows_still():
		if _blend == null:
			_blend = ShaderMaterial.new()
			_blend.shader = Blend
		var rows := ceili(float(frames) / cols)
		_blend.set_shader_parameter("sheet", _sheet)
		_blend.set_shader_parameter("still", _still)
		_blend.set_shader_parameter("cell", Vector2(1.0 / cols, 1.0 / rows))
		_blend.set_shader_parameter("now", Vector2(float(frame % cols) / cols, float(frame / cols) / rows))
		_blend.set_shader_parameter("texel", Vector2.ONE / SIZE)
		_blend.set_shader_parameter("room", SIZE.x + wide)
		_blend.set_shader_parameter("video", SIZE.x)
		_blend.set_shader_parameter("picture", HD_WIDE)
		material = _blend
		draw_texture_rect(_still, Rect2(Vector2.ZERO, size), false)
		return
	material = null
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if _sheet == null:
		return
	# The video keeps its shape, as tall as the opening and in the middle of it.
	var wide := size.y * SIZE.x / SIZE.y
	draw_texture_rect_region(_sheet, Rect2((size.x - wide) / 2.0, 0.0, wide, size.y),
		Rect2(Vector2(frame % cols, frame / cols) * SIZE, SIZE))
