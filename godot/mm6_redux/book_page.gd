extends Control
## What the screens in the game's book have in common: the Town Portal (book.gd), the
## Calendar (calendar.gd) and the Spellbook (spellbook.gd).  The book opens (0x40cfe0) and
## closes (0x40cdc5) with its sounds, over a world and a clock that stand still, in the
## opening of the screen frame, which is switched on for it.  Every click goes to the book:
## the frame's own buttons are not pressed.  Esc and the Exit tab, which is named in the
## status bar, close it.  The frame's button that opened it shows pressed.  Each screen adds
## what is on its page, what the mouse can be on there, and its keys.
##
## Not the game's: opening it does not stop the sounds that are playing (0x48fb40); the
## pressed button shows for PRESSED seconds, not for one frame.  On a wide screen the book is
## in the middle of the opening, black beside it, as the Rest screen's marble is.

const Sounds := preload("res://sounds.gd")
const GameFont := preload("res://font.gd")
const BOOK_DIR := "res://assets/ui/book/"
const CORNER_DIR := "res://assets/ui/house/"
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)         # "book" (0x40ebec), the window: the frame's opening
const EXIT := Rect2(360.0, 332.0, 55.0, 17.0)       # the book's Exit tab (0x40d249, drawn at 0x40ec07): its picture and its box
const CORNERS := [Vector2(7.0, 8.0), Vector2(461.0, 8.0)]     # border5, border6: the opening's upper corners, drawn again (0x417dc0)
const PRESSED := 0.1        # seconds the pressed button of the frame shows

var game: Node
var texts := {}             # the screen's words (global.txt); `exit` is the Exit tab's name
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the book's screen starts in the window
var wide := 0.0             # how much wider than 460 the opening is; the book is in its middle
var hover := ""             # what the mouse is on: "", "exit", or what the screen's thing_at() names
var button_pressed := false # the frame's button that opened the book shows pressed

var _pressed_time := 0.0
var _mouse := Vector2(-1.0, -1.0)       # where the mouse is in the window, once it has moved over the book
var _pic := {}
var _k := 4.0               # how much the build enlarged the pictures
var _framed_before := false


func setup(g: Node) -> void:
	game = g
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not ResourceLoader.exists(BOOK_DIR + "book.png"):
		return
	for n in ["book", "tabexit"]:
		_pic[n] = load(BOOK_DIR + n + ".png")
	for n in ["border5", "border6"]:
		if ResourceLoader.exists(CORNER_DIR + n + ".png"):
			_pic[n] = load(CORNER_DIR + n + ".png")
	_k = _pic.book.get_width() / VIEW.size.x


# ---- opening and closing ---------------------------------------------------------------------

## Open the book, `by_button` with the frame's button pressed.
func open_book(by_button := true) -> void:
	hover = ""
	_mouse = Vector2(-1.0, -1.0)
	visible = true
	game.hold_world(true)
	_framed_before = game.framed
	if not game.framed:             # the page is drawn into the game's screen frame
		game.set_frame(true)
	game.clear_message()
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	fit()
	button_pressed = by_button
	_pressed_time = PRESSED if by_button else 0.0
	game.sound(Sounds.BOOK_OPEN)


## Esc and the Exit tab (message 0x71): the book closes with its sound.
func close() -> void:
	if not visible:
		return
	visible = false
	hover = ""
	button_pressed = false
	game.sound(Sounds.BOOK_CLOSE)
	game.hold_world(false)
	game.show_world(true)
	if not _framed_before:
		game.set_frame(false)
	game.restore_mouse()


# ---- the mouse and the keys ------------------------------------------------------------------

## The point of the book's screen under a window position.
func screen_point(at: Vector2) -> Vector2:
	return (at - origin) / unit


## What is at a point of the book's screen: "exit" or "".  A box of w pixels from x takes
## x to x + w - 1, as the game's do.
func thing_at(p: Vector2) -> String:
	return "exit" if EXIT.has_point(p) else ""


## A click at a point of the book's screen.  True if something was there.
func press(p: Vector2) -> bool:
	if thing_at(p) != "exit":
		return false
	close()
	return true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		point(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press(screen_point(event.position))
		accept_event()


## The mouse is at a window position.
func point(at: Vector2) -> void:
	_mouse = at
	hover = thing_at(screen_point(at))


## Esc closes the book.  True if the key was used.
func key(event: InputEventKey) -> bool:
	if event.physical_keycode == KEY_ESCAPE:
		close()
		return true
	return false


## The line for the status bar: what the mouse is on, in the game's words.
func hint() -> String:
	return texts.get("exit", "") if hover == "exit" else ""


# ---- drawing -----------------------------------------------------------------------------------

## The world shows beside the book where the opening is wider.
func world_beside() -> bool:
	return false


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
	game.show_world(world_beside() and wide > 0.0)      # where the book covers the whole opening the world need not be drawn
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	fit()
	if _pressed_time > 0.0:
		_pressed_time -= delta
		if _pressed_time <= 0.0:
			button_pressed = false


## The book (0x40ebd0), what the page lays `over` it ([picture, place] each), its Exit tab,
## and the frame's corners over them.  What is drawn next goes onto the book's screen.
func draw_book(over: Array = []) -> void:
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	put("book", VIEW.position)
	for each in over:
		put(each[0], each[1])
	put("tabexit", EXIT.position)
	# The corners are the opening's: at its ends, beyond the book where the opening is wider.
	_onto_frame()
	put("border5", CORNERS[0])
	put("border6", CORNERS[1] + Vector2(wide, 0.0))
	draw_set_transform(origin, 0.0, Vector2(unit, unit))


## The frame's button that opened the book, picture `n`, where the frame has it, while it
## shows pressed: the game's window of a pressed button.
func draw_button(n: String, at: Vector2) -> void:
	if button_pressed and game.framed:
		_onto_frame()
		put(n, at + Vector2(wide, 0.0))


func _onto_frame() -> void:
	draw_set_transform(origin - Vector2(wide / 2.0 * unit, 0.0).floor(), 0.0, Vector2(unit, unit))


func put(n: String, at: Vector2) -> void:
	var tex: Texture2D = _pic.get(n)
	if tex != null:
		draw_texture_rect(tex, Rect2(at, tex.get_size() / _k), false)
