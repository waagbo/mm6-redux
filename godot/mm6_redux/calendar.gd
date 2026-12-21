extends Control
## The game's Calendar (docs/FORMATS.md, "The Calendar"): a page of the book, opened by T
## and by the frame's Calendar spine (message 0xcb; main.gd, open_calendar), drawn where
## MM6.exe draws it (0x40ed20) in the frame's opening, over a world and a clock that stand
## still.  Under its title it writes the time with the part of the day, the day of the month
## with its weekday, the month with its name, the year, the phase of the moon, whose picture
## it shows, and the name of the map the party is on.  Esc and the book's Exit tab close
## it.  T, with the book open, does nothing, as in the game: its keys go to the buttons of
## the window on top, and none of the book's has a key (0x417f90); its clicks go to the
## window on top too (0x41f1e6), so the frame's buttons are not pressed.  The pictures, the
## words, the fonts and the places are the game's own (res://assets/ui/calendar, with the
## Town Portal's book in res://assets/ui/book, made by tools/build_godot.py).
##
## Not the game's: opening it does not stop the sounds that are playing (0x48fb40); the
## pressed spine shows for PRESSED seconds, not for one frame.  On a wide screen the book is
## in the middle of the opening, black beside it, as the Rest screen's marble is.

const Sounds := preload("res://sounds.gd")
const GameFont := preload("res://font.gd")
const DIR := "res://assets/ui/calendar/"
const BOOK_DIR := "res://assets/ui/book/"
const CORNER_DIR := "res://assets/ui/house/"
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)         # "book" (0x40ebec), the window: the frame's opening
const EXIT := Rect2(360.0, 332.0, 55.0, 17.0)       # the book's Exit tab (0x40d249, drawn at 0x40ec07): its picture and its box
const CORNERS := [Vector2(7.0, 8.0), Vector2(461.0, 8.0)]     # border5, border6: the opening's upper corners, drawn again (0x417dc0)
const PAGE := Vector2(47.0, 22.0)                   # "time_bg", 360 x 300 (0x40ed9b)
const MOON := Vector2(282.0, 198.0)                 # the moon of the phase, 76 x 77 (0x40edc7)
const SPINE_PRESSED := Vector2(588.0, 270.0)        # the frame's Calendar spine, pressed (buttbk4; the window made at 0x42eb3d)
const TITLE_Y := 30.0                               # the title's top, 22 below the window's (0x40ee22)
const LINE := Vector2(78.0, 63.0)                   # where the first line starts: 70, 55 into the window (0x40eeae)
const COLON := 100.0        # "\t100:" and "\t110" (0x4bcdbc; 0x443745): from where a line starts, the colon
const VALUE := 110.0        # and what follows it
const INK := Color8(75, 75, 75)     # the lines' colour: 0x4b in red, green and blue (0x40ed49)
const LINES := ["time", "day", "month", "year", "moon", "location"]
const PRESSED := 0.1        # seconds the pressed spine shows

var game: Node
var texts := {}             # calendar.json: the title, the lines' names and the Exit tab's (global.txt)
var phases: Array = []      # the moon's five phases: their names, and their pictures
var moons: Array = []
var moon_days: Array = []   # the phase of each day of the month, 0-27
var hours: Array = []       # the part of the day each hour of it is in
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the book's screen starts in the window
var wide := 0.0             # how much wider than 460 the opening is; the book is in its middle
var hover := ""             # what the mouse is on: "" or "exit"
var spine_pressed := false  # the frame's spine shows pressed

var _pressed_time := 0.0
var _pic := {}
var _font: RefCounted       # book.fnt, the lines
var _title: RefCounted      # book2.fnt, the title
var _k := 4.0               # how much the build enlarged the pictures
var _framed_before := false


## False for assets built before the Calendar was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(DIR + "calendar.json") and ResourceLoader.exists(DIR + "time_bg.png") \
		and ResourceLoader.exists(BOOK_DIR + "book.png") and GameFont.available("book") and GameFont.available("book2")


func setup(g: Node) -> void:
	game = g
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not available():
		return
	for n in ["book", "tabexit"]:
		_pic[n] = load(BOOK_DIR + n + ".png")
	for n in ["time_bg", "moon_new", "moon_4", "moon_2", "moon_ful", "buttbk4"]:
		_pic[n] = load(DIR + n + ".png")
	for n in ["border5", "border6"]:
		if ResourceLoader.exists(CORNER_DIR + n + ".png"):
			_pic[n] = load(CORNER_DIR + n + ".png")
	_k = _pic.book.get_width() / VIEW.size.x
	_font = GameFont.new("book", _k)
	_title = GameFont.new("book2", _k)
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "calendar.json"))
	texts = src.texts
	phases = src.phases
	moons = src.moons
	moon_days = src.moon_days
	hours = src.hours


# ---- opening and closing ---------------------------------------------------------------------

## Open the page (0xcb at 0x42eacf): the book opens with its sound (0x40cfe0), and the frame's
## spine shows pressed.
func open() -> void:
	if visible or _font == null:
		return
	hover = ""
	visible = true
	game.hold_world(true)
	_framed_before = game.framed
	if not game.framed:             # the page is drawn into the game's screen frame
		game.set_frame(true)
	game.clear_message()
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	fit()
	spine_pressed = true
	_pressed_time = PRESSED
	game.sound(Sounds.BOOK_OPEN)


## Esc and the Exit tab (message 0x71): the book closes with its sound.
func close() -> void:
	if not visible:
		return
	visible = false
	hover = ""
	spine_pressed = false
	game.sound(Sounds.BOOK_CLOSE)
	game.hold_world(false)
	game.show_world(true)
	if not _framed_before:
		game.set_frame(false)
	game.restore_mouse()


# ---- what it shows ---------------------------------------------------------------------------

## What the page writes, as 0x40ed20 writes it: its title, the names of its lines, and
## after each name "9:00 am - Day", "1 - Monday", "1 - January", "1165", the moon's phase
## and the map's name; and the picture of the moon.  The hour is the game's twelve,
## midnight and noon 12, and from 12:00 it is pm (0x40edcc, 0x40ee5e); the part of the
## day is the hour's (0x40ee33); the weekday is the day of the month's (0x40eebb); the
## phase is the day of the month's (0x40eda0).
func shown() -> Dictionary:
	var calendar: Dictionary = game.world.get("calendar", {})
	var h: int = game.hour()
	var twelve := h - 12 if h > 12 else (12 if h == 0 else h)
	var halves: Array = calendar.get("halves", ["am", "pm"])
	var days: Array = calendar.get("days", [])
	var months: Array = calendar.get("months", [])
	var of_month: int = game.day() % 28
	var phase: int = moon_days[of_month]
	return {
		title = String(texts.get("title", "")),
		names = LINES.map(func(n: String) -> String: return String(texts.get(n, ""))),
		time = "%d:%02d %s - %s" % [twelve, int(game.time) % 60, halves[0 if h < 12 else 1], hours[h]],
		day = "%d - %s" % [of_month + 1, days[of_month % 7] if days.size() == 7 else ""],
		month = "%d - %s" % [game.month() + 1, months[game.month()] if months.size() == 12 else ""],
		year = str(game.year()),
		moon = phases[phase],
		location = String(game.level.info.title),
		picture = moons[phase],
	}


# ---- the mouse and the keys ------------------------------------------------------------------

## The point of the book's screen under a window position.
func screen_point(at: Vector2) -> Vector2:
	return (at - origin) / unit


## What is at a point of the book's screen: "exit" or "".  A box of w pixels from x takes
## x to x + w - 1, as the game's do.
func thing_at(p: Vector2) -> String:
	return "exit" if EXIT.has_point(p) else ""


## A click at a point of the book's screen.  True if the Exit tab was there.
func press(p: Vector2) -> bool:
	if thing_at(p) != "exit":
		return false
	close()
	return true


## Every click goes to the page while it is open: the frame's own buttons are not pressed.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		point(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press(screen_point(event.position))
		accept_event()


## The mouse is at a window position.
func point(at: Vector2) -> void:
	hover = thing_at(screen_point(at))


## Esc closes the page.  True if the key was used; every other key, T among them, is not.
func key(event: InputEventKey) -> bool:
	if event.physical_keycode == KEY_ESCAPE:
		close()
		return true
	return false


## The line for the status bar: the Exit tab's name while the mouse is on it.
func hint() -> String:
	return texts.get("exit", "") if hover == "exit" else ""


# ---- drawing -----------------------------------------------------------------------------------

## Take the layout of the screen frame: the book in the middle of its opening.
func fit() -> void:
	if game.overlay != null and game.framed:
		unit = game.overlay.unit
		wide = game.overlay.wide
		origin = game.overlay.origin + Vector2(wide / 2.0 * unit, 0.0).floor()
	else:
		var window := get_viewport_rect().size
		unit = minf(window.x / SCREEN.x, window.y / SCREEN.y)
		wide = 0.0
		origin = ((window - SCREEN * unit) / 2.0).floor()
	game.show_world(false)          # the world is not seen beside the book
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	fit()
	if _pressed_time > 0.0:
		_pressed_time -= delta
		if _pressed_time <= 0.0:
			spine_pressed = false


## In the game's order (0x40ebd0, then 0x40ed20): the book, its Exit tab, the frame's
## corners over it; the page, the moon, the title in book2.fnt and the six lines in
## book.fnt, each its name, a colon and what follows; then, as the game's window of a
## pressed button does, the frame's spine.
func _draw() -> void:
	if game == null or _font == null or not visible:
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	_put("book", VIEW.position)
	_put("tabexit", EXIT.position)
	# The corners are the opening's: at its ends, beyond the book where the opening is wider.
	var frame := origin - Vector2(wide / 2.0 * unit, 0.0).floor()
	draw_set_transform(frame, 0.0, Vector2(unit, unit))
	_put("border5", CORNERS[0])
	_put("border6", CORNERS[1] + Vector2(wide, 0.0))
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	var words := shown()
	_put("time_bg", PAGE)
	_put(words.picture, MOON)
	_title.draw_centred(self, PackedStringArray([words.title]), VIEW.position.x, VIEW.size.x, TITLE_Y)
	for i in LINES.size():
		var at := LINE + Vector2(0.0, i * line_step())
		_font.draw(self, words.names[i], at, INK)
		_font.draw(self, ":", at + Vector2(COLON, 0.0), INK)
		_font.draw(self, words[LINES[i]], at + Vector2(VALUE, 0.0), INK)
	if spine_pressed and game.framed:
		draw_set_transform(frame, 0.0, Vector2(unit, unit))
		_put("buttbk4", SPINE_PRESSED + Vector2(wide, 0.0))


## How far apart the lines are: twice the height of book.fnt less 6 (55, 2h + 49, 4h + 43 ...
## from the window's top, 0x40eef7 to 0x40f023).
func line_step() -> float:
	return 2.0 * _font.height - 6.0


func _put(n: String, at: Vector2) -> void:
	var tex: Texture2D = _pic.get(n)
	if tex != null:
		draw_texture_rect(tex, Rect2(at, tex.get_size() / _k), false)
