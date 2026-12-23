extends "res://book_page.gd"
## The game's Spellbook (docs/FORMATS.md, "The Spellbook"): the selected member's spells,
## opened by C and by the frame's Cast Spell button (message 0x69; main.gd,
## open_spellbook), drawn where MM6.exe draws it (0x40ddc0) in the frame's opening, over a
## world and a clock that stand still.  A tab for each school of magic the member has turns
## to its page, which shows the school's emblem and the spells the member knows.  A click
## on a spell selects it, and its name turns red; a click on the selected one closes the
## book and casts it (spells.gd).  The Set Quick Spell tab makes the selected spell the
## member's quick spell, whose name is blue, and a click on the emblem clears it.  The right
## button held on a spell shows what it does.  Tab turns to the next page.  Opening, closing,
## the Exit tab and the layout are the book's (book_page.gd).  The pictures, the words, the
## fonts and the places are the game's own (res://assets/ui/spellbook, with the Town Portal's
## book in res://assets/ui/book, made by tools/build_godot.py).

const Member := preload("res://member.gd")
const Parchment := preload("res://parchment.gd")
const DIR := "res://assets/ui/spellbook/"
const QUICK := Rect2(301.0, 332.0, 55.0, 17.0)      # the Set Quick Spell tab beside it, its picture and its box (0x40ce30)
const SPELL_BOX := Vector2(100.0, 60.0)             # a spell's box, from its picture's corner (0x40ce7e)
const EMBLEM_BOX := Vector2(126.0, 82.0)            # the school's emblem's, from its picture's corner (0x40ce30)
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
const INK_SELECTED := Color8(255, 15, 15)       # the selected one's, the member's quick spell's,
const INK_QUICK := Color8(15, 15, 255)          # and one's that is both
const INK_BOTH := Color8(235, 15, 255)
# The box with a spell's description (0x40c580), on the book's screen; the places of what is
# in it are from its corner.
const ABOUT_X := 90.0
const ABOUT_WIDE := 460.0
const ABOUT_BELOW := 30.0       # it opens this far below the mouse,
const ABOUT_LOW := 250.0        # or with the mouse lower than this
const ABOUT_TOP := 30.0         # this far from the top of the screen;
const ABOUT_MORE := 68.0        # this much higher than its text is,
const ABOUT_LEAST := 150.0      # and at least so high
const ABOUT_PICTURE := Vector2(17.0, 17.0)
const ABOUT_NAME_Y := 12.0      # the name, in the middle of the text's width
const ABOUT_TEXT := Rect2(120.0, 44.0, 328.0, 0.0)      # the text's corner and how wide it may be
const ABOUT_COLON := 3.0        # from the widest of Normal, Expert and Master to the colon after it,
const ABOUT_ADDS := 10.0        # and to what the spell gains there
const ABOUT_SIDE := Rect2(12.0, 75.0, 96.0, 0.0)        # the school's name, in the middle of this width,
const ABOUT_COST := 28.0        # and what the spell costs: its first line ends this far above the box's foot
const ABOUT_INK := Color8(255, 255, 155)        # the name's colour; the rest is white

var member := 0             # whose book is open, 1-4
var school := 0             # the open page: 0 Fire ... 8 Dark
var selected := 0           # the selected spell, by the game's number; 0: none
var schools: Array = []     # {name, pic (the first part of its pictures' names), places: of its emblem and its eleven spells, {name, picture}}
var asking := false         # the right button is held: the spell the mouse is on shows its description
var _font: RefCounted
var _about := {}            # spell -> {texts: description, Normal, Expert, Master; points at each} (spells.txt)
var _box: RefCounted        # what the description lies on (parchment.gd),
var _small: RefCounted      # and its fonts: the text's, the spell's name's, and the school's and the cost's
var _arrus: RefCounted
var _comic: RefCounted


## False for assets built before the Spellbook was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(DIR + "spellbook.json") and ResourceLoader.exists(DIR + "pagemask.png") \
		and ResourceLoader.exists(BOOK_DIR + "book.png") and Parchment.available() \
		and ["spell", "smallnum", "arrus", "comic"].all(func(n: String) -> bool: return GameFont.available(n))


func setup(g: Node) -> void:
	super(g)
	if not available():
		return
	_font = GameFont.new("spell", _k)
	_small = GameFont.new("smallnum", _k)
	_arrus = GameFont.new("arrus", _k)
	_comic = GameFont.new("comic", _k)
	_box = Parchment.new()
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "spellbook.json"))
	texts = src.texts
	_about = src.about
	for k in src.schools:
		schools.append({name = k.name, pic = k.pic, places = k.places.map(func(at: Array) -> Dictionary:
			return {name = Vector2(at[0], at[1]), picture = Vector2(at[2], at[3])})})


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
	asking = false
	open_book()


## The page stays the member's for the next time.
func close() -> void:
	if visible:
		_record().page = school
	super()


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
		return int(game.spells.entry(s).school) == school)


## The names on the open page.
func shown() -> Array:
	return known().map(func(s: int) -> String: return String(game.spells.entry(s).name))


## Where spell `s` of the open page has its name and its picture.
func _place(s: int) -> Dictionary:
	return schools[school].places[_of_school(s)]


## Which spell of its school spell `s` is, 1-11.
func _of_school(s: int) -> int:
	return s - school * (schools[school].places.size() - 1)


# ---- the mouse and the keys ------------------------------------------------------------------

## "spell:<number>", "tab:<school>", "quick" (the Set Quick Spell tab), "clear" (the school's
## emblem), "exit" or "".  Where boxes overlap the first made has it, as in the game
## (0x41f25e): a spell's, known or not, before a tab's.
func thing_at(p: Vector2) -> String:
	var each: int = schools[school].places.size() - 1
	for s in range(school * each + 1, school * each + each + 1):
		if Rect2(_place(s).picture, SPELL_BOX).has_point(p):
			return "spell:%d" % s if known().has(s) else ""
	for k in tabs():
		if Rect2(TAB.position + Vector2(0.0, TAB_STEP * k), TAB.size).has_point(p):
			return "tab:%d" % k
	if QUICK.has_point(p):
		return "quick"
	if Rect2(schools[school].places[0].picture, EMBLEM_BOX).has_point(p):
		return "clear"
	return super(p)


## The right button, held, shows what the spell the mouse is on does (0x41185b).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		point(event.position)
		asking = event.pressed
		accept_event()
	else:
		super(event)


func press(p: Vector2) -> bool:
	var thing := thing_at(p)
	var n := int(thing.get_slice(":", 1))
	match thing.get_slice(":", 0):
		"tab":
			turn_to(n)
		"spell":
			choose(n)
		"quick":
			set_quick()
		"clear":
			clear_quick()
		_:
			return super(p)
	return true


## The tab of school `k` (0x42cbfe): its page, with nothing selected and the sound of a
## page turning, one of two; nothing if it is the open one.
func turn_to(k: int) -> void:
	if k == school:
		return
	school = k
	selected = 0
	hover = thing_at(screen_point(_mouse))      # what the mouse is on now, on the new page
	game.sound(Sounds.PAGE_TURNS[randi() % Sounds.PAGE_TURNS.size()])


## A click on spell `s` (0x42cc75): it is selected; if it was already, the book closes and
## the member casts it.
func choose(s: int) -> void:
	if s != selected:
		selected = s
		return
	close()
	game.spells.member_casts(member, s)


## The Set Quick Spell tab (0x42cac9): the selected spell is the member's quick spell from
## now on, and the book closes.  With nothing selected it stays open, with the sound of a
## click that does nothing.  (The game does not play the spell's sound here: 0x488bf0 only
## loads it.  It has the member speak, reaction 12; the viewer has no voices.)
func set_quick() -> void:
	if selected == 0:
		game.sound(Sounds.FIZZLE)
		return
	_record().quick = selected
	close()


## A click on the school's emblem (0x42ca93): the member has no quick spell any more, and
## nothing is selected.
func clear_quick() -> void:
	_record().quick = 0
	selected = 0
	game.sound(Sounds.FIZZLE)


## Tab turns to the member's next page, after the last the first (0x42cb53).  Every other
## key but Esc, C among them, does nothing.
func key(event: InputEventKey) -> bool:
	if event.physical_keycode != KEY_TAB:
		return super(event)
	var has := tabs()
	if not has.is_empty():
		turn_to(has[(has.find(school) + 1) % has.size()])
	return true


## A spell is named "Select ..." or, once selected, "Cast ..." (0x42c9d1); the Set Quick
## Spell tab says which spell it would set, or that one must be selected first, and the
## emblem that it clears the quick spell (0x42c948).
func hint() -> String:
	var n := int(hover.get_slice(":", 1))
	match hover.get_slice(":", 0):
		"tab":
			return schools[n].name
		"spell":
			return String(texts.cast if n == selected else texts.select) % game.spells.entry(n).name
		"quick":
			return String(texts.quick) % game.spells.entry(selected).name if selected != 0 else texts.quick_none
		"clear":
			return texts.clear
	return super()


# ---- drawing -----------------------------------------------------------------------------------

## The colour of spell `s`'s name (0x40df28).
func ink(s: int) -> Color:
	if s == int(_record().quick):
		return INK_BOTH if s == selected else INK_QUICK
	return INK_SELECTED if s == selected else INK


## In the game's order (0x40ddc0): the book, its page, the two tabs at the foot, the
## frame's corners over them; the school's emblem, the picture and the name of each spell
## the member knows, and the schools' tabs; then, as the game's window of a pressed button
## does, the frame's Cast Spell button.
func _draw() -> void:
	if game == null or _font == null or not visible:
		return
	draw_book([["pagemask", VIEW.position], ["tabspell", QUICK.position]])
	var page: Dictionary = schools[school]
	put("%s000" % page.pic, page.places[0].picture)
	for s in known():
		var place := _place(s)
		var n := _of_school(s)
		put("%s%03d" % [page.pic, n], place.picture)
		_font.draw_centred(self, _font.wrap(String(game.spells.entry(s).name), NAME_ROOM), place.name.x + NAME_SHIFT.x, NAME_ROOM,
			place.name.y + NAME_SHIFT.y, ink(s), _font.height - (LINE_LESS if n < LOW_ROW else LOW_LINE_LESS))
	for k in tabs():
		var y: float = TAB.position.y + TAB_STEP * k
		put("tab%db" % (k + 1) if k == school else "tab%da" % (k + 1), Vector2(TAB_OPEN if k == school else TAB_SHUT, y))
	draw_button("buttcast", BUTTON_PRESSED)
	_draw_description()


## The description of the spell the mouse is on, while the right button is held (0x40c580): its
## `box` on the book's screen, the `picture`'s name and place, and the `lines` in it, each
## {font, words, at, ink, starts (as for font.gd's draw())}; {} if there is none.
func description() -> Dictionary:
	if not asking or hover.get_slice(":", 0) != "spell":
		return {}
	var s := int(hover.get_slice(":", 1))
	var says: Dictionary = _about[str(s)]
	var lines: Array = []
	var write := func(font: RefCounted, words: String, at: Vector2, tint := Color.WHITE, starts := false) -> void:
		lines.append({font = font, words = words, at = at, ink = tint, starts = starts})
	var centre := func(font: RefCounted, words: String, y: float, span: Rect2, tint := Color.WHITE) -> void:
		write.call(font, words, Vector2(span.position.x + floorf((span.size.x - font.width(words)) / 2.0), y), tint, true)
	centre.call(_arrus, String(game.spells.entry(s).name), ABOUT_NAME_Y, ABOUT_TEXT, ABOUT_INK)
	var y := ABOUT_TEXT.position.y
	for row in _small.wrap(says.texts[0], ABOUT_TEXT.size.x):
		write.call(_small, row, Vector2(ABOUT_TEXT.position.x, y), Color.WHITE, y == ABOUT_TEXT.position.y)
		y += _small.step()
	y += _small.step()
	var words := [texts.normal, texts.expert, texts.master]
	var wide: float = words.map(func(w: String) -> float: return _small.width(w)).max()
	for k in 3:
		write.call(_small, words[k], Vector2(ABOUT_TEXT.position.x, y))
		write.call(_small, ":", Vector2(ABOUT_TEXT.position.x + wide + ABOUT_COLON, y))
		for row in _small.wrap(says.texts[1 + k], ABOUT_TEXT.size.x - wide - ABOUT_ADDS, false):
			write.call(_small, row, Vector2(ABOUT_TEXT.position.x + wide + ABOUT_ADDS, y))
			y += _small.step()
	var high := maxf(y - ABOUT_TEXT.position.y + ABOUT_MORE, ABOUT_LEAST)
	centre.call(_comic, school_name(), ABOUT_SIDE.position.y, ABOUT_SIDE)
	y = high - ABOUT_COST - _comic.height
	centre.call(_comic, texts.cost, y, ABOUT_SIDE)
	centre.call(_comic, str(int(says.points[_mastery()])), y + _comic.step(), ABOUT_SIDE)
	# Where it opens; what would reach below the screen goes above the mouse (0x40fae0).
	var mouse := floorf(screen_point(_mouse).y)
	var top := ABOUT_TOP if mouse > ABOUT_LOW else mouse + ABOUT_BELOW
	if top + high > SCREEN.y:
		top = maxf(mouse - high - ABOUT_BELOW, 0.0)
	return {box = Rect2(ABOUT_X, top, ABOUT_WIDE, high), picture = "%s%03d" % [schools[school].pic, _of_school(s)],
		picture_at = ABOUT_PICTURE, lines = lines}


## How well the member has the open page's school (Member.Mastery).
func _mastery() -> int:
	return int(_record().skills[Member.FIRE + school][1])


func _draw_description() -> void:
	var d := description()
	if d.is_empty():
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	_box.draw(self, d.box)
	put(d.picture, d.box.position + d.picture_at)
	for l in d.lines:
		l.font.draw(self, l.words, d.box.position + l.at, l.ink, l.starts)


## The pictures of the pages are loaded when they are first shown.
func put(n: String, at: Vector2) -> void:
	if not _pic.has(n) and ResourceLoader.exists(DIR + n + ".png"):
		_pic[n] = load(DIR + n + ".png")
	super(n, at)
