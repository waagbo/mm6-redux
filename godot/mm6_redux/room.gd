extends Control
## The room of a building: the game's small looping video (460 x 344), shown in the
## opening of the screen frame while the party is inside.  tools/build_godot.py stores
## each video as one sheet of its frames in res://assets/rooms, with its sound beside it;
## the folder is hidden from Godot's importer and read as it is.

const DIR := "res://assets/rooms/"
const SIZE := Vector2(460.0, 344.0)

var video := ""             # the one that is playing, "" for none
var frames := 0
var cols := 1
var fps := 10.0
var frame := 0

var _sheet: ImageTexture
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


func _process(delta: float) -> void:
	if _sheet == null or frames < 2:
		return
	_time += delta
	var now := int(_time * fps) % frames
	if now != frame:
		frame = now
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if _sheet == null:
		return
	# The video keeps its shape, as tall as the opening and in the middle of it.
	var wide := size.y * SIZE.x / SIZE.y
	draw_texture_rect_region(_sheet, Rect2((size.x - wide) / 2.0, 0.0, wide, size.y),
		Rect2(Vector2(frame % cols, frame / cols) * SIZE, SIZE))
