extends Control
## The game's Escape menu and its Controls page, in the game's 640x480 layout.  The
## pictures are the game's own (res://assets/ui/menu, made by tools/build_godot.py), and
## the places of the buttons and of what is drawn onto them are read from MM6.exe (see
## docs/FORMATS.md).  The settings carry the names and values the game stores them under.
## This script only keeps them: what they do to the viewer is decided in main.gd.
##
## Not the game's: with the upscaled textures on (T), the menu's pictures enlarged by a
## learned upscaler, from res://houses_hd/menu (tools/hd_houses.py).  A widened background
## (res://houses_hd/options.webp) would fill a wide opening; there is none at present.

const Sounds := preload("res://sounds.gd")
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)     # "options" fills the opening of the screen frame
const PAGE := Vector2(8.0, 132.0)               # "controlbg" covers the six buttons below the title
# The Escape menu: where the pressed picture of each button is drawn, and that picture.
const BUTTONS := {
	resume = Vector2(18.0, 160.0), controls = Vector2(242.0, 160.0),
	new_game = Vector2(18.0, 213.0), load = Vector2(242.0, 213.0),
	save = Vector2(18.0, 266.0), quit = Vector2(242.0, 266.0)}
const PRESSED := {resume = "resume1", controls = "control1", new_game = "new1", load = "load1",
	save = "save1", quit = "quit1"}
# The Controls page.  A row of three has its choices right to left: value 0 is the last one.
const CHOICE_X := [170.0, 95.0, 20.0]
const CHOICE_SIZE := Vector2(74.0, 18.0)        # the lit picture is one pixel smaller all round
const DETAIL_Y := 211.0
const DETAILS := ["con_high", "con_med", "con_low"]     # graphicsmode 0, 1, 2
const TURN_Y := 261.0
const TURNS := [0, 64, 128]                     # TurnDelta, in 2048ths of a turn: smooth, 32x, 16x
const TURN_PICS := ["con_smoo", "con_32x", "con_16x"]
const TICKS := {WalkSound = Rect2(21.0, 293.0, 224.0, 16.0), ShowDamage = Rect2(21.0, 312.0, 224.0, 16.0)}
const VOLUMES := {soundflag = 161.0, musicflag = 212.0, CharVoices = 262.0}     # y of each slider
const ARROW_DOWN_X := 262.0
const ARROW_UP_X := 438.0
const SLIDER_X := 278.0
const CELL := 16.0                              # ten steps, 0 to 9
const BACK := Rect2(261.0, 292.0, 194.0, 37.0)  # the page's "Resume Game"
# What the game starts with when nothing is stored.  (Its turn rate depends on how fast
# the computer is: 16x on a slow one, 32x otherwise.)
const DEFAULTS := {soundflag = 9, musicflag = 9, CharVoices = 9, WalkSound = 1, ShowDamage = 1,
	graphicsmode = 0, TurnDelta = 64}
const STORE := "user://options.cfg"
const HD_DIR := "res://houses_hd/"
const HD_WIDE := 804.0      # how wide the widened background is, in pixels of the game's screen
const Blend := preload("res://room.gdshader")

var game: Node
var options := DEFAULTS.duplicate()
var page := ""              # "" = closed, "main" = the Escape menu, "controls" = its Controls page
var texts := {}             # the game's own lines: quit, new_game
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the game's screen starts in the window

var hd := true              # the enlarged pictures and the wide background, where there are some

var _pic := {}
var _hd := {}               # name -> the enlarged picture
var _still: ImageTexture    # the widened background, once it has been needed
var _back: Control          # where it is drawn: the whole opening, behind the menu
var _wide := 0.0            # how much wider than 460 the opening is
var _k := 4.0               # how much the build enlarged the pictures
var _held := ""             # the control the mouse button went down on
var _asked := ""            # "quit" or "new_game": asked once, a second click does it


## False for assets built before the menus were part of the build.
static func available() -> bool:
	return ResourceLoader.exists("res://assets/ui/menu/options.png") \
		and FileAccess.file_exists("res://assets/ui/menu/texts.json")


func setup(g: Node) -> void:
	game = g
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var names: Array = ["options", "controlbg", "con_x", "con_arrl", "con_arrr"]
	names.append_array(PRESSED.values())
	names.append_array(DETAILS)
	names.append_array(TURN_PICS)
	for level in 10:
		names.append("convol%d0" % level)
	for n in names:
		_pic[n] = load("res://assets/ui/menu/%s.png" % n)
	_k = _pic.options.get_width() / VIEW.size.x
	for n in names:
		var picture := _read(HD_DIR + "menu/%s.webp" % n)
		if picture != null:
			_hd[n] = ImageTexture.create_from_image(picture)
	_back = Control.new()
	_back.name = "Back"
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.show_behind_parent = true
	_back.visible = false
	_back.material = ShaderMaterial.new()
	_back.material.shader = Blend
	_back.draw.connect(_draw_back)
	add_child(_back)
	var listed = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/menu/texts.json"))
	if listed is Dictionary:
		texts = listed


## Lay the game's screen out as the frame has it, or, without the frame, with the menu
## in the middle of a window of `size` pixels.
func fit(size: Vector2, frame: Control) -> void:
	if frame != null:
		unit = frame.unit
		origin = frame.origin + Vector2(frame.wide / 2.0 * unit, 0.0).floor()     # the middle of a wide opening
		_wide = frame.wide
		_back.position = (frame.origin + VIEW.position * unit).floor()
	else:
		unit = minf(size.x / SCREEN.x, size.y / SCREEN.y)
		origin = (size / 2.0 - VIEW.get_center() * unit).floor()
		_wide = 0.0
		_back.position = (origin + VIEW.position * unit).floor()
	_back.size = ((VIEW.size + Vector2(_wide, 0.0)) * unit).ceil()
	_back.queue_redraw()
	queue_redraw()


## True while the widened background fills the opening.
func shows_wide() -> bool:
	return visible and _back.visible


func open() -> void:
	page = "main"
	_held = ""
	_asked = ""
	visible = true
	if game != null and game.has_method("hd_rooms"):
		hd = game.hd_rooms()
	if hd and _still == null:
		var picture := _read(HD_DIR + "options.webp")
		if picture != null:
			picture.generate_mipmaps()
			_still = ImageTexture.create_from_image(picture)
	_back.visible = hd and _still != null
	_back.queue_redraw()
	queue_redraw()


func close() -> void:
	page = ""
	_held = ""
	_asked = ""
	visible = false


# ---- the settings -----------------------------------------------------------------------------

## Take the settings a run before this one left behind.  Anything missing or out of range
## keeps the game's default.
func restore() -> void:
	var file := ConfigFile.new()
	if file.load(STORE) != OK:
		return
	for n in DEFAULTS:
		var v = file.get_value("options", n, DEFAULTS[n])
		if v is int and allowed(n, v):
			options[n] = v


static func allowed(option: String, value: int) -> bool:
	match option:
		"TurnDelta":
			return value in TURNS
		"graphicsmode":
			return value >= 0 and value < DETAILS.size()
		"WalkSound", "ShowDamage":
			return value in [0, 1]
	return value >= 0 and value <= 9


## Change a setting, tell the viewer and, outside the self-test, store it.
func set_option(option: String, value: int) -> void:
	if not DEFAULTS.has(option) or not allowed(option, value) or options[option] == value:
		return
	options[option] = value
	game.option_changed(option)
	if not game.testing:
		var file := ConfigFile.new()
		for n in options:
			file.set_value("options", n, options[n])
		file.save(STORE)
	queue_redraw()


## The share of full loudness a volume step stands for: the game's own table (0x4be38c).
static func loudness(step: int) -> float:
	return 0.11 * clampi(step, 0, 9)


# ---- pointing and clicking --------------------------------------------------------------------

## Every control of the open page: [name, where it is on the game's screen].
func controls() -> Array:
	var out: Array = []
	if page == "main":
		for id in BUTTONS:
			out.append([id, Rect2(BUTTONS[id], _pic[PRESSED[id]].get_size() / _k)])
	elif page == "controls":
		for i in CHOICE_X.size():
			out.append(["graphicsmode:%d" % i, Rect2(Vector2(CHOICE_X[i], DETAIL_Y), CHOICE_SIZE)])
			out.append(["TurnDelta:%d" % TURNS[i], Rect2(Vector2(CHOICE_X[i], TURN_Y), CHOICE_SIZE)])
		for n in TICKS:
			out.append(["tick:" + n, TICKS[n]])
		for n in VOLUMES:
			var y: float = VOLUMES[n]
			out.append(["down:" + n, Rect2(ARROW_DOWN_X, y, CELL, CELL)])
			out.append(["up:" + n, Rect2(ARROW_UP_X, y, CELL, CELL)])
			out.append(["slide:" + n, Rect2(SLIDER_X, y, CELL * 10.0, CELL)])
		out.append(["back", BACK])
	return out


## The control at a point of the game's screen, or "".
func hit(p: Vector2) -> String:
	for c in controls():
		if c[1].has_point(p):
			return c[0]
	return ""


## The middle of a control of the open page; for a slider, the middle of one of its steps.
func spot(id: String, step := 0) -> Vector2:
	for c in controls():
		if c[0] == id:
			var box: Rect2 = c[1]
			if id.begins_with("slide:"):
				return box.position + Vector2(CELL * (step + 0.5), CELL / 2.0)
			return box.get_center()
	return Vector2(-1.0, -1.0)


## A whole click, press and release, at a point of the game's screen.
func click(p: Vector2) -> void:
	_held = ""
	_act(hit(p), p)
	queue_redraw()


## An input event while the menu is open.  True if the menu used it.
func handle(event: InputEvent) -> bool:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			game.close_menu()       # on both pages: the page's "Resume Game" sends the game the same message
			return true
		return false
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	var p: Vector2 = (event.position - origin) / unit
	if event.pressed:
		_held = hit(p)
		queue_redraw()
		return _held != "" or VIEW.has_point(p)
	var was := _held
	_held = ""
	queue_redraw()
	if was != "" and hit(p) == was:
		_act(was, p)
	return was != ""


func _act(id: String, p: Vector2) -> void:
	var asked := _asked
	_asked = ""
	if asked != "":         # the question is withdrawn by whatever is clicked next
		game.clear_message()
	var part := id.split(":")
	match part[0]:
		"resume", "back":
			game.close_menu()
		"controls":
			page = "controls"
		"quit", "new_game":
			if asked != id:         # the game asks once, in the status bar, with a chime
				_asked = id
				game.say(texts.get(id, "Are you sure?"), 6.0)
				game.sound(Sounds.QUEST)
			elif id == "quit":      # the game shuts a door behind it; the viewer waits for it
				game.sound(Sounds.DOOR_CLOSE)
				game.get_tree().create_timer(0.0 if game.testing else 0.6).timeout.connect(game.get_tree().quit)
			else:
				game.close_menu()
				game.new_game()
		"load":
			game.say("Loading a saved game is not implemented yet.")
		"save":
			game.say("Saving the game is not implemented yet.")
		"graphicsmode", "TurnDelta":
			set_option(part[0], int(part[1]))
		"tick":
			set_option(part[1], 1 - int(options[part[1]]))
		"down":
			set_option(part[1], maxi(int(options[part[1]]) - 1, 0))
			_sample(part[1])
		"up":
			set_option(part[1], mini(int(options[part[1]]) + 1, 9))
			_sample(part[1])
		"slide":
			set_option(part[1], clampi(int((p.x - SLIDER_X) / CELL), 0, 9))
			_sample(part[1])


## What the game lets one hear after every click on a volume: a church bell at the new
## sound volume, a harp at the new music volume, a voice at the new voice volume - the
## last two only when the volume is not zero.
func _sample(option: String) -> void:
	var step := int(options[option])
	match option:
		"soundflag":
			game.sound(Sounds.CHURCH)
		"musicflag":
			if step > 0:
				game.sound(Sounds.HARP, loudness(step))
		"CharVoices":
			if step > 0:
				game.sound(Sounds.VOICE, loudness(step))


# ---- drawing ----------------------------------------------------------------------------------

func _draw() -> void:
	if page == "":
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	if not _back.visible:
		_put("options", VIEW.position)
	if page == "main":
		if PRESSED.has(_held):
			_put(PRESSED[_held], BUTTONS[_held])
		return
	_put("controlbg", PAGE)
	var detail: int = options.graphicsmode
	_put(DETAILS[detail], Vector2(CHOICE_X[detail] + 1.0, DETAIL_Y + 1.0))
	var turn := TURNS.find(int(options.TurnDelta))
	_put(TURN_PICS[turn], Vector2(CHOICE_X[turn] + 1.0, TURN_Y + 1.0))
	for n in TICKS:
		if int(options[n]) != 0:
			_put("con_x", TICKS[n].position)
	for n in VOLUMES:
		# The knob is the lit column of its step: "convol10" for step 0 up to "convol00", the full one, for 9.
		var step: int = options[n]
		_put("convol%d0" % ((step + 1) % 10), Vector2(SLIDER_X + CELL * step, VOLUMES[n]))
		if _held == "down:" + n:
			_put("con_arrl", Vector2(ARROW_DOWN_X, VOLUMES[n]))
		elif _held == "up:" + n:
			_put("con_arrr", Vector2(ARROW_UP_X, VOLUMES[n]))


func _put(n: String, at: Vector2) -> void:
	var tex: Texture2D = _hd[n] if hd and _hd.has(n) else _pic[n]
	draw_texture_rect(tex, Rect2(at, _pic[n].get_size() / _k), false)


## The widened background across the opening: its middle where the opening is narrower,
## mirrored at its ends and darkening where it is wider (room.gdshader, with no video).
func _draw_back() -> void:
	if _still == null:
		return
	var m: ShaderMaterial = _back.material
	m.set_shader_parameter("sheet", _still)
	m.set_shader_parameter("still", _still)
	m.set_shader_parameter("room", VIEW.size.x + _wide)
	m.set_shader_parameter("video", 0.0)
	m.set_shader_parameter("picture", HD_WIDE)
	_back.draw_texture_rect(_still, Rect2(Vector2.ZERO, _back.size), false)


static func _read(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var picture := Image.new()
	return picture if picture.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) == OK else null
