extends Control
## The box a right click on a creature shows while the button is held, as MM6.exe draws it
## (docs/FORMATS.md, "the creature's box"): the game's parchment in its frame (0x40f710),
## the creature's own pictures seen from the front, now standing, now attacking or
## fidgeting (0x41cf21), its name, and its health bar (0x417ab0); with the Horn of Ros in
## the party, its hit points as well.  Nothing else: the game shows no level, armour,
## resistances or damage.  It is laid out in pixels of the game's 640x480 screen, at the
## frame's scale.

const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)     # the frame's opening, for a window without the frame
const BOX := Vector2(256.0, 256.0)
const TOP := 40.0               # the box's top on the screen
const BESIDE := 30.0            # how far right of the pointer it opens, left of the middle;
const OTHER_SIDE := 286.0       # how far left of it, right of the middle (0x411620)
const CORNER := 32.0            # the frame's corners, and its edges (cut to the box)
const EDGE := 10.0
const NAME_AT := 12.0           # the name's top, centred, in the comic font (0x41d0c5)
const NAME_COLOUR := Color8(255, 255, 155)
const BAR_AT := 32.0            # the health bar's top: as wide as the full hit points, within limits
const BAR_LEAST := 25.0
const BAR_MOST := 200.0
const FILL_DOWN := 2.0          # the coloured bar lies this far into its background
const CAP := 5.0
const RED := 0.34               # at or below this share of its hit points the bar is red,
const YELLOW := 0.67            # at or below this yellow, above it green (0x4b9390, 0x4b9388)
const PICTURE_AT := 50.0        # the top of the creature's picture, moved by its kind's `lower`
const INNER := Rect2(12.0, 12.0, BOX.x - 26.0, BOX.y - 26.0)    # where the picture is cut off
const TICK := 1.0 / 128.0       # the game's timer tick
const STAND := 128              # it stands for STAND + up to STAND ticks,
const ATTACKS := 30             # then attacks in this many cases in 100, else fidgets, once;
const FIRST_FIDGET := 256       # first shown, it fidgets for STAND + up to this many ticks
const HORN := 435               # the Horn of Ros: with it the box gives the hit points (0x41d271)

var game: Node
var who: RefCounted = null      # the creature shown (creatures.gd), or null
var at := Vector2.ZERO          # the box's top left corner in the window
var unit := 1.0                 # window pixels per pixel of the game's screen
var doing := "stand"            # what the picture shows: stand, attack or fidget
var rng := RandomNumberGenerator.new()

var _pic := {}
var _font := {}                 # the comic font of the name
var _small := {}                # the small font of the hit points line
var _texts := {}
var _k := 4.0                   # how much the build enlarged the pictures
var _origin := Vector2.ZERO     # where the game's screen starts in the window, and how wide it is laid out
var _width := SCREEN.x
var _left := 0.0                # seconds before the picture changes what it does
var _clock := 0.0               # seconds into what it does
var _frames := {}               # texture of each picture file
var _pointer := Vector2.ZERO    # where the pointer was when the box opened


## False for a build made before the box was part of it.
static func available() -> bool:
	return ResourceLoader.exists("res://assets/ui/info/parchment.png") and FileAccess.file_exists("res://assets/ui/comic.json")


func setup(g: Node) -> void:
	game = g
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	for n in ["parchment", "cornr_ul", "cornr_ur", "cornr_ll", "cornr_lr", "edge_top", "edge_btm", "edge_lf", "edge_rt",
			"mhp_bg", "mhp_grn", "mhp_yel", "mhp_red", "mhp_capl", "mhp_capr"]:
		_pic[n] = load("res://assets/ui/info/%s.png" % n)
	_k = _pic.parchment.get_width() / BOX.x
	_font = _load_font("comic")
	_small = _load_font("smallnum")
	_texts = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/info/texts.json"))


func _load_font(n: String) -> Dictionary:
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/%s.json" % n))
	var glyphs := {}
	for code in src.glyphs:
		glyphs[int(code)] = src.glyphs[code]
	return {tex = load("res://assets/ui/%s.png" % n), height = float(src.height), glyphs = glyphs}


## Take the scale of the game's screen: the frame's, or without it one that fits the window.
func fit(size: Vector2, frame: Control) -> void:
	if frame != null:
		unit = frame.unit
		_origin = frame.origin
		_width = SCREEN.x + frame.wide
	else:
		unit = minf(size.x / SCREEN.x, size.y / SCREEN.y)
		_origin = (size / 2.0 - VIEW.get_center() * unit).floor()
		_width = SCREEN.x
	if who != null:
		show_for(who, _pointer)


## Open the box on creature `c`, for the pointer at `pointer` (a window position): to its
## right on the left half of the screen, else to its left, and kept on the screen.
func show_for(c: RefCounted, pointer: Vector2) -> void:
	if c == null:
		close()
		return
	_pointer = pointer
	var x := (pointer.x - _origin.x) / unit
	x = x + BESIDE if x <= _width / 2.0 else x - OTHER_SIDE
	x = clampf(x, 0.0, _width - BOX.x)
	at = (_origin + Vector2(x, TOP) * unit).floor()
	if c != who:
		who = c
		# First shown, it fidgets a while (0x41cf21).
		doing = "fidget"
		_clock = 0.0
		_left = (STAND + rng.randi() % FIRST_FIDGET) * TICK
	visible = true
	queue_redraw()


func close() -> void:
	who = null
	visible = false


## The box's place and size in the window.
func rect() -> Rect2:
	return Rect2(at, BOX * unit)


## The health bar: its width, how much of it is filled, and its colour.
func bar() -> Dictionary:
	var full := float(who.kind.get("hp", 0)) if who != null else 0.0
	var hp := float(who.hp) if who != null else 0.0
	var wide := clampf(full, BAR_LEAST, BAR_MOST)
	var share := hp / full if full > 0.0 else 1.0
	var colour := "mhp_grn"
	if share <= RED:
		colour = "mhp_red"
	elif share <= YELLOW:
		colour = "mhp_yel"
	return {wide = wide, fill = roundf(wide * clampf(share, 0.0, 1.0)), colour = colour}


## The lines the box writes: the name, and the hit points if the party has the Horn of Ros.
func lines() -> Array:
	if who == null:
		return []
	var out := [String(who.title)]
	if game.items.has(HORN):
		out.append("%s: %d" % [_texts.get("hit_points", "Hit Points"), who.hp])
	return out


func _process(delta: float) -> void:
	if who == null:
		return
	# Gone (searched), or a building, the menu, the book or the list of maps is in front.
	if not game.level.herd.all.has(who) or game.house.visible or game.menu_open() or game.book_open() or game.maps_open():
		close()
		return
	_clock += delta
	_left -= delta
	if _left <= 0.0:
		# Stand a while, then attack or fidget once, then stand again.
		if doing == "stand":
			doing = "attack" if rng.randi() % 100 < ATTACKS else "fidget"
			_left = _length(doing)
		else:
			doing = "stand"
			_left = (STAND + rng.randi() % STAND) * TICK
		_clock = 0.0
	queue_redraw()


## The pictures of what it does now, from the front: standing is the record's own frames.
func _shown(what: String) -> Array:
	if what == "stand":
		return who.rec.get("frames", [])
	var front: Array = who.rec.get("front", {}).get(what, [])
	return front if not front.is_empty() else who.rec.get("frames", [])


func _length(what: String) -> float:
	var t := 0.0
	for f in _shown(what):
		t += float(f.time)
	return maxf(t, TICK)


## The picture showing now: the frames in turn, round again while what it does lasts.
func picture() -> Dictionary:
	var frames := _shown(doing)
	if frames.is_empty():
		return {}
	var t := fmod(_clock, _length(doing))
	for f in frames:
		t -= float(f.time)
		if t < 0.0:
			return f
	return frames[-1]


func _draw() -> void:
	if who == null:
		return
	draw_set_transform(at, 0.0, Vector2(unit, unit))
	_frame()
	# The creature, at its own size, its middle on the box's, cut off inside the frame.
	var f := picture()
	if not f.is_empty():
		var tex: Texture2D = _frames.get(f.file)
		if tex == null:
			tex = load("res://assets/" + String(f.file))
			_frames[f.file] = tex
		var size := Vector2(float(f.w), float(f.h))
		var top := PICTURE_AT + float(who.kind.get("lower", 0))
		_cut(tex, Rect2(Vector2((BOX.x - size.x) / 2.0, top).round(), size), INNER)
	var said := lines()
	_centred(_font, said[0], BOX.x, NAME_AT, NAME_COLOUR)
	var b := bar()
	var left := roundf((BOX.x - b.wide) / 2.0)
	_part(_pic.mhp_bg, Rect2(0.0, 0.0, b.wide, EDGE), Vector2(left, BAR_AT))
	if b.fill > 0.0:
		_part(_pic[b.colour], Rect2(0.0, 0.0, b.fill, 6.0), Vector2(left, BAR_AT + FILL_DOWN))
	_part(_pic.mhp_capl, Rect2(0.0, 0.0, CAP, EDGE), Vector2(left - CAP, BAR_AT))
	_part(_pic.mhp_capr, Rect2(0.0, 0.0, CAP, EDGE), Vector2(left + b.wide, BAR_AT))
	if said.size() > 1:
		_centred(_small, said[1], BOX.x, BOX.y - _small.height - 12.0, Color.WHITE)


## The parchment and its frame (0x40f710): corners, then the edges between them, cut.
func _frame() -> void:
	_part(_pic.parchment, Rect2(Vector2.ZERO, BOX), Vector2.ZERO)
	var far := BOX - Vector2(CORNER, CORNER)
	_part(_pic.cornr_ul, Rect2(0.0, 0.0, CORNER, CORNER), Vector2.ZERO)
	_part(_pic.cornr_ll, Rect2(0.0, 0.0, CORNER, CORNER), Vector2(0.0, far.y))
	_part(_pic.cornr_ur, Rect2(0.0, 0.0, CORNER, CORNER), Vector2(far.x, 0.0))
	_part(_pic.cornr_lr, Rect2(0.0, 0.0, CORNER, CORNER), far)
	var along := BOX.x - 2.0 * CORNER
	_part(_pic.edge_top, Rect2(0.0, 0.0, along, EDGE), Vector2(CORNER, 0.0))
	_part(_pic.edge_btm, Rect2(0.0, 0.0, along, EDGE), Vector2(CORNER, BOX.y - EDGE))
	var down := BOX.y - 2.0 * CORNER
	_part(_pic.edge_lf, Rect2(0.0, 0.0, EDGE, down), Vector2(0.0, CORNER))
	_part(_pic.edge_rt, Rect2(0.0, 0.0, EDGE, down), Vector2(BOX.x - EDGE, CORNER))


## A part of one of the box's pictures (in the game's pixels), put at a place in the box.
func _part(tex: Texture2D, part: Rect2, to: Vector2) -> void:
	draw_texture_rect_region(tex, Rect2(to, part.size), Rect2(part.position * _k, part.size * _k))


## A picture drawn in `place`, only where it is inside `inside`.
func _cut(tex: Texture2D, place: Rect2, inside: Rect2) -> void:
	var shown := place.intersection(inside)
	if not shown.has_area():
		return
	var k := Vector2(tex.get_width(), tex.get_height()) / place.size
	draw_texture_rect_region(tex, shown, Rect2((shown.position - place.position) * k, shown.size * k))


func _text_width(font: Dictionary, s: String) -> float:
	var w := 0.0
	for i in s.length():
		var g = font.glyphs.get(s.unicode_at(i))
		if g != null:
			w += g[2] + g[3] + g[4]
	return w


func _centred(font: Dictionary, s: String, across: float, y: float, colour: Color) -> void:
	var x := roundf((across - _text_width(font, s)) / 2.0)
	var h: float = font.height
	var k := _k
	for i in s.length():
		var g = font.glyphs.get(s.unicode_at(i))
		if g == null:
			continue
		x += g[3]
		# one pixel more on every side: the enlarged letter's soft edge
		draw_texture_rect_region(font.tex, Rect2(x - 1.0, y - 1.0, g[2] + 2.0, h + 2.0),
			Rect2((g[0] - 1.0) * k, (g[1] - 1.0) * k, (g[2] + 2.0) * k, (h + 2.0) * k), colour)
		x += g[2] + g[4]
