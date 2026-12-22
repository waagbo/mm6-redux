extends Control
## The game's Spellbook (docs/FORMATS.md, "The Spellbook"): the selected member's spells,
## opened by C and by the frame's Cast Spell button (message 0x69; main.gd,
## open_spellbook), drawn where MM6.exe draws it (0x40ddc0) in the frame's opening, over a
## world and a clock that stand still.  A tab for each school of magic the member has turns
## to its page, which shows the school's emblem and the spells the member knows.  A click
## on a spell selects it, and its name turns red; a click on the selected one closes the
## book and casts it (spells.gd).  Esc and the book's Exit tab close it, Tab turns to the
## next page.  What the mouse is on is named in the status bar.  The pictures, the words,
## the font and the places are the game's own (res://assets/ui/spellbook, with the Town
## Portal's book in res://assets/ui/book, made by tools/build_godot.py).
##
## Not there yet: the Set Quick Spell tab is drawn but does nothing, as is the emblem, and
## a right click on a spell does not show its description.
##
## Not the game's: opening it does not stop the sounds that are playing; the pressed button
## of the frame shows for PRESSED seconds, not for one frame.  On a wide screen the book is
## in the middle of the opening, black beside it, as the Rest screen's marble is.

const Sounds := preload("res://sounds.gd")
const GameFont := preload("res://font.gd")
const Member := preload("res://member.gd")
const DIR := "res://assets/ui/spellbook/"
const BOOK_DIR := "res://assets/ui/book/"
const CORNER_DIR := "res://assets/ui/house/"
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)         # "book" and "pagemask" fill the frame's opening
const EXIT := Rect2(360.0, 332.0, 55.0, 17.0)       # the book's Exit tab: its picture and its box
const QUICK := Vector2(301.0, 332.0)                # the Set Quick Spell tab beside it
const CORNERS := [Vector2(7.0, 8.0), Vector2(461.0, 8.0)]     # border5, border6: the opening's upper corners, drawn again (0x417dc0)
const SPELL_BOX := Vector2(100.0, 60.0)             # a spell's box, from its picture's corner (0x40ce7e)
const TAB := Rect2(410.0, 13.0, 50.0, 34.0)         # the box of the first school's tab; the next ones are
const TAB_STEP := 35.0                              # this much lower each (0x40ceef)
const TAB_OPEN := 414.0                             # x of the open page's tab picture,
const TAB_SHUT := 421.0                             # and of the others'
const BUTTON_PRESSED := Vector2(491.0, 399.0)       # the frame's Cast Spell button, pressed (buttcast; 0x42cd0c)
const NAME_SHIFT := Vector2(6.0, -5.0)              # from a name's place to where it is written,
const NAME_ROOM := 100.0                            # in the middle of this many pixels
const LINE_LESS := 5.0      # the lines of a name are this much less apart than spell.fnt is high (0x443b40),
const LOW_LINE_LESS := 7.0  # those of the lowest row of the page this much
const LOW_ROW := 9          # which is the spells of a school from this one on
const INK := Color8(0, 0, 0)            # a spell's name,
const INK_SELECTED := Color8(255, 15, 15)       # and the selected one's
const PRESSED := 0.1        # seconds the pressed button shows

var game: Node
var member := 0             # whose book is open, 1-4
var school := 0             # the open page: 0 Fire ... 8 Dark
var selected := 0           # the selected spell, by the game's number; 0: none
var texts := {}             # spellbook.json: "Select %s", "Cast %s", and the Exit tab's name
var schools: Array = []     # {name, pic (the first part of its pictures' names), places: of its emblem and its eleven spells, [name x, name y, picture x, picture y]}
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the book's screen starts in the window
var wide := 0.0             # how much wider than 460 the opening is; the book is in its middle
var hover := ""             # what the mouse is on: "", "exit", "tab:<school>" or "spell:<number>"
var button_pressed := false # the frame's Cast Spell button shows pressed

var _pressed_time := 0.0
var _pic := {}
var _font: RefCounted
var _k := 4.0               # how much the build enlarged the pictures
var _framed_before := false


## False for assets built before the Spellbook was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(DIR + "spellbook.json") and ResourceLoader.exists(DIR + "pagemask.png") \
		and ResourceLoader.exists(BOOK_DIR + "book.png") and GameFont.available("spell")


func setup(g: Node) -> void:
	game = g
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not available():
		return
	for n in ["book", "tabexit"]:
		_pic[n] = load(BOOK_DIR + n + ".png")
	for n in ["border5", "border6"]:
		if ResourceLoader.exists(CORNER_DIR + n + ".png"):
			_pic[n] = load(CORNER_DIR + n + ".png")
	_k = _pic.book.get_width() / VIEW.size.x
	_font = GameFont.new("spell", _k)
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "spellbook.json"))
	texts = src.texts
	schools = src.schools


# ---- opening and closing ---------------------------------------------------------------------

## Open member `n`'s book, at the page it was left at, or the first time at its first
## school's (0x42cd0c): with the book's sound, and the frame's Cast Spell button pressed.
func open(n: int) -> void:
	if visible or _font == null:
		return
	member = n
	var has := tabs()
	school = int(_record().get("page", -1))
	if not has.has(school):
		school = has[0] if not has.is_empty() else 0
	selected = 0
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
	button_pressed = true
	_pressed_time = PRESSED
	game.sound(Sounds.BOOK_OPEN)


## Esc, the Exit tab (message 0x71) and a spell that is cast close the book, with its sound.
func close() -> void:
	if not visible:
		return
	_record().page = school
	visible = false
	hover = ""
	button_pressed = false
	game.sound(Sounds.BOOK_CLOSE)
	game.hold_world(false)
	game.show_world(true)
	if not _framed_before:
		game.set_frame(false)
	game.restore_mouse()


# ---- what it shows ---------------------------------------------------------------------------

func _record() -> Dictionary:
	return game.team.members[member - 1]


## The schools the member has a skill in, each with a tab.
func tabs() -> Array:
	return range(schools.size()).filter(func(k: int) -> bool: return int(_record().skills[Member.FIRE + k][0]) > 0)


func school_name() -> String:
	return String(schools[school].name)


## The numbers of the spells on the open page: those of its school the member knows.
func known() -> Array:
	return _record().spells.map(func(s) -> int: return int(s)).filter(func(s: int) -> bool:
		return int(game.spells.table(s).school) == school)


## The names on the open page.
func shown() -> Array:
	return known().map(func(s: int) -> String: return String(game.spells.table(s).name))


## Where spell `s` of the open page has its name and its picture: [name x, name y, picture x, picture y].
func _place(s: int) -> Array:
	return schools[school].places[_of_school(s)]


## Which spell of its school spell `s` is, 1-11.
func _of_school(s: int) -> int:
	return s - school * (schools[school].places.size() - 1)


# ---- the mouse and the keys ------------------------------------------------------------------

## The point of the book's screen under a window position.
func screen_point(at: Vector2) -> Vector2:
	return (at - origin) / unit


## What is at a point of the book's screen: "" or the name `hover` uses.  Where boxes
## overlap the first made has it, as in the game (0x41f25e): a spell's, known or not,
## before a tab's.  A box of w pixels from x takes x to x + w - 1, as the game's do.
func thing_at(p: Vector2) -> String:
	var each: int = schools[school].places.size() - 1
	for s in range(school * each + 1, school * each + each + 1):
		var place := _place(s)
		if Rect2(Vector2(place[2], place[3]), SPELL_BOX).has_point(p):
			return "spell:%d" % s if known().has(s) else ""
	for k in tabs():
		if Rect2(TAB.position + Vector2(0.0, TAB_STEP * k), TAB.size).has_point(p):
			return "tab:%d" % k
	return "exit" if EXIT.has_point(p) else ""


## A click at a point of the book's screen.  True if something was there.
func press(p: Vector2) -> bool:
	var thing := thing_at(p)
	var n := int(thing.get_slice(":", 1))
	match thing.get_slice(":", 0):
		"exit":
			close()
		"tab":
			turn_to(n)
		"spell":
			choose(n)
		_:
			return false
	return true


## The tab of school `k` (0x42cbfe): its page, with nothing selected and the sound of a
## page turning, one of two; nothing if it is the open one.
func turn_to(k: int) -> void:
	if k == school:
		return
	school = k
	selected = 0
	game.sound(Sounds.PAGE_TURNS[randi() % Sounds.PAGE_TURNS.size()])


## A click on spell `s` (0x42cc75): it is selected; if it was already, the book closes and
## the member casts it.
func choose(s: int) -> void:
	if s != selected:
		selected = s
		return
	close()
	game.spells.member_casts(member, s)


## Every click goes to the book while it is open: the frame's own buttons are not pressed.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		point(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press(screen_point(event.position))
		accept_event()


## The mouse is at a window position.
func point(at: Vector2) -> void:
	hover = thing_at(screen_point(at))


## Esc closes the book; Tab turns to the member's next page, after the last the first
## (0x42cb53).  True if the key was used; every other key, C among them, is not.
func key(event: InputEventKey) -> bool:
	match event.physical_keycode:
		KEY_ESCAPE:
			close()
		KEY_TAB:
			var has := tabs()
			if not has.is_empty():
				turn_to(has[(has.find(school) + 1) % has.size()])
		_:
			return false
	return true


## The line for the status bar: what the mouse is on, in the game's words (0x42c9d1).
func hint() -> String:
	var n := int(hover.get_slice(":", 1))
	match hover.get_slice(":", 0):
		"exit":
			return texts.exit
		"tab":
			return schools[n].name
		"spell":
			return String(texts.cast if n == selected else texts.select) % game.spells.table(n).name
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
	game.show_world(false)          # the world is not seen beside the book
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	fit()
	if _pressed_time > 0.0:
		_pressed_time -= delta
		if _pressed_time <= 0.0:
			button_pressed = false


## In the game's order (0x40ddc0): the book, its page, the two tabs at the foot, the
## frame's corners over them; the school's emblem, the picture and the name of each spell
## the member knows, and the schools' tabs; then, as the game's window of a pressed button
## does, the frame's Cast Spell button.
func _draw() -> void:
	if game == null or _font == null or not visible:
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	_put("book", VIEW.position)
	_put("pagemask", VIEW.position)
	_put("tabspell", QUICK)
	_put("tabexit", EXIT.position)
	# The corners are the opening's: at its ends, beyond the book where the opening is wider.
	var frame := origin - Vector2(wide / 2.0 * unit, 0.0).floor()
	draw_set_transform(frame, 0.0, Vector2(unit, unit))
	_put("border5", CORNERS[0])
	_put("border6", CORNERS[1] + Vector2(wide, 0.0))
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	var page: Dictionary = schools[school]
	_put("%s000" % page.pic, Vector2(page.places[0][2], page.places[0][3]))
	for s in known():
		var place := _place(s)
		var n := _of_school(s)
		_put("%s%03d" % [page.pic, n], Vector2(place[2], place[3]))
		_font.draw_centred(self, _font.wrap(String(game.spells.table(s).name), NAME_ROOM), place[0] + NAME_SHIFT.x, NAME_ROOM,
			place[1] + NAME_SHIFT.y, INK_SELECTED if s == selected else INK, _font.height - (LINE_LESS if n < LOW_ROW else LOW_LINE_LESS))
	for k in tabs():
		var y: float = TAB.position.y + TAB_STEP * k
		_put("tab%db" % (k + 1) if k == school else "tab%da" % (k + 1), Vector2(TAB_OPEN if k == school else TAB_SHUT, y))
	if button_pressed and game.framed:
		draw_set_transform(frame, 0.0, Vector2(unit, unit))
		_put("buttcast", BUTTON_PRESSED + Vector2(wide, 0.0))


## Draw picture `n`; those of the pages are loaded when they are first shown.
func _put(n: String, at: Vector2) -> void:
	if not _pic.has(n):
		_pic[n] = load(DIR + n + ".png")
	var tex: Texture2D = _pic[n]
	draw_texture_rect(tex, Rect2(at, tex.get_size() / _k), false)
