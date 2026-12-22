extends "res://book_page.gd"
## The book of the Town Portal spell: the game's map of the six towns a portal leads to,
## drawn where MM6.exe draws it, over the opening of the screen frame (docs/FORMATS.md,
## "Town Portal").  Pointing at a town names it in the status bar; a click takes the party
## there; Escape, M, the Exit tab or a town closes the book (book_page.gd).  The pictures,
## the title's font, the click boxes, the names and the places are the game's own
## (res://assets/ui/book, made by tools/build_godot.py).
##
## Not the game's: the M key opens it, without casting the spell and without the 20 spell
## points a town costs; a town whose map is not part of the build says so and the book
## stays open; on a wide screen the book is in the middle of the opening, the world that
## stands still beside it.

const TITLE_Y := 30.0                               # the title's top, 22 below the opening's

var towns: Array = []       # {name, box: Rect2, map, x, y, z, yaw, pitch}, in the order of the game's buttons
var _font: RefCounted


## False for assets built before the book was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(BOOK_DIR + "portal.json") and ResourceLoader.exists(BOOK_DIR + "townport.png") \
		and GameFont.available("book2")


func setup(g: Node) -> void:
	super(g)
	if not available():
		return
	_pic.townport = load(BOOK_DIR + "townport.png")
	_font = GameFont.new("book2", _k)
	var src = JSON.parse_string(FileAccess.get_file_as_string(BOOK_DIR + "portal.json"))
	texts = src.texts
	for t in src.towns:
		var town: Dictionary = t.duplicate()
		town.box = Rect2(t.box[0], t.box[1], t.box[2], t.box[3])
		towns.append(town)


# ---- opening and closing ---------------------------------------------------------------------

func open() -> void:
	if not visible and not towns.is_empty():
		open_book(false)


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

## "exit", "town:<n>" or "".
func thing_at(p: Vector2) -> String:
	for i in towns.size():
		if towns[i].box.has_point(p):
			return "town:%d" % i
	return super(p)


func press(p: Vector2) -> bool:
	var thing := thing_at(p)
	if not thing.begins_with("town:"):
		return super(p)
	choose(int(thing.get_slice(":", 1)))
	return true


## M, which opened the book, closes it too.
func key(event: InputEventKey) -> bool:
	if event.physical_keycode == KEY_M:
		close()
		return true
	return super(event)


func hint() -> String:
	if hover.begins_with("town:"):
		return String(texts.get("to", "%s")) % towns[int(hover.get_slice(":", 1))].name
	return super()


# ---- drawing -----------------------------------------------------------------------------------

func world_beside() -> bool:
	return true


## In the game's order (MM6.exe 0x40ebd0): the book, its Exit tab, the frame's corners
## over it, the map of the towns, the tab again, and the title.
func _draw() -> void:
	if game == null or _font == null:
		return
	draw_book()
	put("townport", VIEW.position)
	put("tabexit", EXIT.position)
	_font.draw_centred(self, PackedStringArray([texts.get("title", "")]), VIEW.position.x, VIEW.size.x, TITLE_Y)
