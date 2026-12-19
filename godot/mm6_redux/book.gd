extends Control
## The book of the Town Portal spell: the game's map of the six towns a portal leads to,
## drawn where MM6.exe draws it, over the opening of the screen frame (docs/FORMATS.md,
## "Town Portal").  Pointing at a town names it in the status bar; a click takes the party
## there; Escape, the Exit tab or a town closes the book.  The pictures, the title's font,
## the click boxes, the names and the places are the game's own (res://assets/ui/book,
## made by tools/build_godot.py).
##
## Not the game's: the M key opens it, without casting the spell and without the 20 spell
## points a town costs; a town whose map is not part of the build says so and the book
## stays open; on a wide screen the book is in the middle of the opening, the world that
## stands still beside it.

const Sounds := preload("res://sounds.gd")
const GameFont := preload("res://font.gd")
const DIR := "res://assets/ui/book/"
const CORNER_DIR := "res://assets/ui/house/"
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)         # "book" and "townport" fill the frame's opening
const EXIT := Rect2(360.0, 332.0, 55.0, 17.0)       # the Exit tab: its picture and its box
const CORNERS := [Vector2(7.0, 8.0), Vector2(461.0, 8.0)]     # border5, border6: the opening's upper corners, drawn again
const TITLE_Y := 30.0                               # the title's top, 22 below the opening's

var game: Node
var towns: Array = []       # {name, box: Rect2, map, x, y, z, yaw, pitch}, in the order of the game's buttons
var texts := {}             # title, to ("Town Portal to %s"), exit
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the game's screen starts in the window
var wide := 0.0             # how much wider than 460 the opening is; the book is in its middle
var hover := ""             # what the mouse is on: "", "exit" or "town:<n>"

var _pic := {}
var _font: RefCounted
var _k := 4.0               # how much the build enlarged the pictures
var _framed_before := false


## False for assets built before the book was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(DIR + "portal.json") and ResourceLoader.exists(DIR + "townport.png") \
		and GameFont.available("book2")


func setup(g: Node) -> void:
	game = g
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not available():
		return
	for n in ["book", "townport", "tabexit"]:
		_pic[n] = load(DIR + n + ".png")
	for n in ["border5", "border6"]:
		if ResourceLoader.exists(CORNER_DIR + n + ".png"):
			_pic[n] = load(CORNER_DIR + n + ".png")
	_k = _pic.book.get_width() / VIEW.size.x
	_font = GameFont.new("book2", _k)
	var src = JSON.parse_string(FileAccess.get_file_as_string(DIR + "portal.json"))
	texts = src.texts
	for t in src.towns:
		var town: Dictionary = t.duplicate()
		town.box = Rect2(t.box[0], t.box[1], t.box[2], t.box[3])
		towns.append(town)


# ---- opening and closing ---------------------------------------------------------------------

func open() -> void:
	if visible or towns.is_empty():
		return
	hover = ""
	visible = true
	game.hold_world(true)
	_framed_before = game.framed
	if not game.framed:             # the book is drawn into the game's screen frame
		game.set_frame(true)
	game.clear_message()
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	fit()
	game.sound(Sounds.BOOK_OPEN)


func close() -> void:
	if not visible:
		return
	visible = false
	hover = ""
	game.sound(Sounds.BOOK_CLOSE)
	game.hold_world(false)
	game.show_world(true)
	if not _framed_before:
		game.set_frame(false)
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Town `n` of the book: the party goes there, to the place and facing the game has for
## it; on its own map it is only moved.
func choose(n: int) -> void:
	var t: Dictionary = towns[n]
	if not game.world.maps.has(t.map):
		game.say("%s is not part of this build." % t.name)
		return
	close()
	game.go({map = t.map, x = t.x, y = t.y, z = t.z, yaw = t.yaw, pitch = t.pitch, name = t.name}, Callable(), true)


# ---- the mouse and the keys ------------------------------------------------------------------

## The point of the book's screen under a window position.
func screen_point(at: Vector2) -> Vector2:
	return (at - origin) / unit


## What is at a point of the book's screen: "" or the name `hover` uses.  A box of w
## pixels from x takes x to x + w - 1, as the game's do.
func thing_at(p: Vector2) -> String:
	if EXIT.has_point(p):
		return "exit"
	for i in towns.size():
		if towns[i].box.has_point(p):
			return "town:%d" % i
	return ""


## A click at a point of the book's screen.  True if something was there.
func press(p: Vector2) -> bool:
	var thing := thing_at(p)
	match thing.get_slice(":", 0):
		"exit":
			close()
		"town":
			choose(int(thing.get_slice(":", 1)))
		_:
			return false
	return true


## Every click goes to the book while it is open: the frame's own buttons are not pressed.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		point(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press(screen_point(event.position))
		accept_event()


## The mouse is at a window position.
func point(at: Vector2) -> void:
	var was := hover
	hover = thing_at(screen_point(at))
	if hover != was:
		queue_redraw()


## Escape closes the book, and M, which opened it.  True if the key was used.
func key(event: InputEventKey) -> bool:
	if event.physical_keycode in [KEY_ESCAPE, KEY_M]:
		close()
		return true
	return false


## The line for the status bar: what the mouse is on, in the game's words.
func hint() -> String:
	if hover == "exit":
		return texts.get("exit", "")
	if hover.begins_with("town:"):
		return String(texts.get("to", "%s")) % towns[int(hover.get_slice(":", 1))].name
	return ""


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
	game.show_world(wide > 0.0)     # where the book covers the whole opening the world need not be drawn
	queue_redraw()


func _process(_delta: float) -> void:
	if visible:
		fit()


## In the game's order (MM6.exe 0x40ebd0): the book, its Exit tab, the frame's corners
## over it, the map of the towns, the tab again, and the title.
func _draw() -> void:
	if game == null or _font == null:
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	_put("book", VIEW.position)
	_put("tabexit", EXIT.position)
	# The corners are the opening's: at its ends, beyond the book where the opening is wider.
	draw_set_transform(origin - Vector2(wide / 2.0 * unit, 0.0).floor(), 0.0, Vector2(unit, unit))
	_put("border5", CORNERS[0])
	_put("border6", CORNERS[1] + Vector2(wide, 0.0))
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	_put("townport", VIEW.position)
	_put("tabexit", EXIT.position)
	_font.draw_centred(self, PackedStringArray([texts.get("title", "")]), VIEW.position.x, VIEW.size.x, TITLE_Y)


func _put(n: String, at: Vector2) -> void:
	var tex: Texture2D = _pic.get(n)
	if tex != null:
		draw_texture_rect(tex, Rect2(at, tex.get_size() / _k), false)
