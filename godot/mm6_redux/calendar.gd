extends "res://book_page.gd"
## The game's Calendar (docs/FORMATS.md, "The Calendar"): a page of the book, opened by T
## and by the frame's Calendar spine (message 0xcb; main.gd, open_calendar), drawn where
## MM6.exe draws it (0x40ed20) in the frame's opening, over a world and a clock that stand
## still.  Under its title it writes the time with the part of the day, the day of the month
## with its weekday, the month with its name, the year, the phase of the moon, whose picture
## it shows, and the name of the map the party is on.  Opening, closing, the Exit tab and the
## layout are the book's (book_page.gd).  T, with the book open, does nothing, as in the
## game: its keys go to the buttons of the window on top, and none of the book's has a key
## (0x417f90); its clicks go to the window on top too (0x41f1e6), so the frame's buttons are
## not pressed.  The pictures, the words, the fonts and the places are the game's own
## (res://assets/ui/calendar, with the Town Portal's book in res://assets/ui/book, made by
## tools/build_godot.py).

const DIR := "res://assets/ui/calendar/"
const PAGE := Vector2(47.0, 22.0)                   # "time_bg", 360 x 300 (0x40ed9b)
const MOON := Vector2(282.0, 198.0)                 # the moon of the phase, 76 x 77 (0x40edc7)
const SPINE_PRESSED := Vector2(588.0, 270.0)        # the frame's Calendar spine, pressed (buttbk4; the window made at 0x42eb3d)
const TITLE_Y := 30.0                               # the title's top, 22 below the window's (0x40ee22)
const LINE := Vector2(78.0, 63.0)                   # where the first line starts: 70, 55 into the window (0x40eeae)
const COLON := 100.0        # "\t100:" and "\t110" (0x4bcdbc; 0x443745): from where a line starts, the colon
const VALUE := 110.0        # and what follows it
const INK := Color8(75, 75, 75)     # the lines' colour: 0x4b in red, green and blue (0x40ed49)
const LINES := ["time", "day", "month", "year", "moon", "location"]

var phases: Array = []      # the moon's five phases: their names, and their pictures
var moons: Array = []
var moon_days: Array = []   # the phase of each day of the month, 0-27
var hours: Array = []       # the part of the day each hour of it is in
var _font: RefCounted       # book.fnt, the lines
var _title: RefCounted      # book2.fnt, the title


## False for assets built before the Calendar was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(DIR + "calendar.json") and ResourceLoader.exists(DIR + "time_bg.png") \
		and ResourceLoader.exists(BOOK_DIR + "book.png") and GameFont.available("book") and GameFont.available("book2")


func setup(g: Node) -> void:
	super(g)
	if not available():
		return
	for n in ["time_bg", "moon_new", "moon_4", "moon_2", "moon_ful", "buttbk4"]:
		_pic[n] = load(DIR + n + ".png")
	_font = GameFont.new("book", _k)
	_title = GameFont.new("book2", _k)
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "calendar.json"))
	texts = src.texts
	phases = src.phases
	moons = src.moons
	moon_days = src.moon_days
	hours = src.hours


## Open the page (0xcb at 0x42eacf).
func open() -> void:
	if not visible and _font != null:
		open_book()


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
	var of_month: int = game.day_of_month()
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


# ---- drawing -----------------------------------------------------------------------------------

## In the game's order (0x40ebd0, then 0x40ed20): the book, its Exit tab, the frame's
## corners over it; the page, the moon, the title in book2.fnt and the six lines in
## book.fnt, each its name, a colon and what follows; then, as the game's window of a
## pressed button does, the frame's spine.
func _draw() -> void:
	if game == null or _font == null or not visible:
		return
	draw_book()
	var words := shown()
	put("time_bg", PAGE)
	put(words.picture, MOON)
	_title.draw_centred(self, PackedStringArray([words.title]), VIEW.position.x, VIEW.size.x, TITLE_Y)
	for i in LINES.size():
		var at := LINE + Vector2(0.0, i * line_step())
		_font.draw(self, words.names[i], at, INK)
		_font.draw(self, ":", at + Vector2(COLON, 0.0), INK, false)
		_font.draw(self, words[LINES[i]], at + Vector2(VALUE, 0.0), INK, false)
	draw_button("buttbk4", SPINE_PRESSED)


## How far apart the lines are: twice the height of book.fnt less 6 (55, 2h + 49, 4h + 43 ...
## from the window's top, 0x40eef7 to 0x40f023).
func line_step() -> float:
	return 2.0 * _font.height - 6.0
