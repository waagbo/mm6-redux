extends Control
## The boxes of the active spells, which the right button shows while it is held, as MM6.exe
## draws them (docs/FORMATS.md, "Active spells"): on a face the member's (0x41a560), with
## hit points, spell points, condition, quick spell and the spells on that member alone; on
## the place of the party's icons in the frame (0x4113c0) the party's (0x41b4a0).  Each spell
## has its name, its icon and the time it still lasts.  They lie on the creature's box's
## parchment (parchment.gd), laid out in pixels of the game's 640x480 screen, at the frame's
## scale.  The world and its clock stand still while one is open (main.gd, panel_open()).

const ActiveSpells := preload("res://active_spells.gd")
const OnMember := ActiveSpells.OnMember
const OnParty := ActiveSpells.OnParty
const GameFont := preload("res://font.gd")
const Parchment := preload("res://parchment.gd")
const DIR := "res://assets/ui/info/"
const AT := Vector2(38.0, 60.0)     # the box's corner on the screen
const WIDE := 400.0
const TICKS := 256          # of the game's clock in one of its minutes
const FACES := Rect2(0.0, 352.0, 472.0, 128.0)      # the faces' part of the screen, a member every
const FACE_STEP := 118.0                            # this many pixels
const ICONS := Rect2(489.0, 230.0, 137.0, 26.0)     # and the party's icons', x 489-625 and y 230-255
const NAME_COLOUR := Color8(255, 255, 155)
const GREEN := Color8(0, 255, 0)
const YELLOW := Color8(255, 255, 100)
const RED := Color8(255, 0, 0)
# The colours of the conditions by their number, the last for none (0x41a560).
const CONDITION_COLOURS := [GREEN, GREEN, Color8(225, 205, 35), GREEN, GREEN, GREEN, GREEN, GREEN, Color8(225, 205, 35),
	Color8(225, 205, 35), Color8(255, 35, 0), Color8(255, 35, 0), Color8(225, 205, 35), Color8(225, 205, 35),
	Color8(255, 35, 0), Color8(255, 35, 0), Color8(255, 35, 0), Color.WHITE]
# The member's box: the face in its frame, five lines beside it, the title and the spells.
const FACE_AT := Vector2(24.0, 24.0)
const MASK_AT := Vector2(22.0, 22.0)
const TEXT_AT := Vector2(120.0, 22.0)
const TITLE_AT := Vector2(14.0, 114.0)
const MEMBER_HIGH := 162.0
const MEMBER_LIST := 134.0
const MEMBER_STEP := 19.0
# The spells on a member in the order of the list: [place, or places of which it takes any,
# its word in texts.json].
const ON_MEMBER := [[[OnMember.HEROISM], "heroism"], [[OnMember.HASTE], "haste"], [[OnMember.STONE_SKIN], "stone_skin"], [[OnMember.BLESS], "bless"],
	[[OnMember.SHIELD], "shield"], [[OnMember.LUCK], "luck"], [[OnMember.INTELLECT, OnMember.PERSONALITY], "meditation"], [[OnMember.ACCURACY], "precision"],
	[[OnMember.SPEED], "speed"], [[OnMember.MIGHT, OnMember.ENDURANCE], "power"]]
# The party's box, and the spells on the party in the order of its list: [place, word, colour].
const PARTY_HIGH := 63.0
const PARTY_TITLE := 12.0
const PARTY_LIST := 40.0
const PARTY_STEP := 28.0
const ON_PARTY := [[OnParty.TORCH_LIGHT, "torch_light", Color8(255, 85, 0)], [OnParty.FLY, "fly", Color8(150, 212, 255)],
	[OnParty.WATER_WALK, "water_walk", Color8(0, 128, 255)], [OnParty.GUARDIAN_ANGEL, "guardian_angel", Color8(255, 255, 128)],
	[OnParty.WIZARD_EYE, "wizard_eye", Color8(150, 212, 255)], [OnParty.FEATHER_FALL, "feather_fall", Color8(150, 212, 255)],
	[OnParty.FIRE, "fire", Color8(255, 85, 0)], [OnParty.ELECTRICITY, "electricity", Color8(150, 212, 255)],
	[OnParty.COLD, "cold", Color8(0, 128, 255)], [OnParty.POISON, "poison", Color8(255, 128, 128)],
	[OnParty.MAGIC, "magic", Color8(150, 100, 80)]]
const NAME_X := 52.0            # where a spell's name starts,
const ICON_X := 32.0            # the middle of its icon,
const TIME_END := WIDE - 20.0   # and where its time ends
const MEMBER_ICON_FOOT := 13.0  # how far below the line's top the icon's lowest row is,
const PARTY_ICON_FOOT := 14.0
const GROUND := Vector2(17.0, -11.0)    # and where what lies under a party's icon starts

enum {NOBODY, PARTY = 5}

var game: Node
var whose := NOBODY         # 1-4 the member, or PARTY
var texts := {}

var _box: RefCounted
var _font: RefCounted
var _pic := {}


## False for a build made before the boxes were part of it.
static func available() -> bool:
	return Parchment.available() and ResourceLoader.exists(DIR + "facemask.png") and GameFont.available("arrus")


func setup(g: Node) -> void:
	game = g
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box = Parchment.new()
	_font = GameFont.new("arrus", _box.k)
	texts = JSON.parse_string(FileAccess.get_file_as_string(DIR + "texts.json"))
	for n in ["ibground", "facemask"]:
		_pic[n] = load(DIR + n + ".png")


## The right button goes down at a window position: the box of the face or of the party's icons
## there opens.  False if neither is there.
func show_for(pointer: Vector2) -> bool:
	var frame: Control = game.overlay
	var p: Vector2 = (pointer - frame.origin) / frame.unit
	var on_plate := p - Vector2(frame.wide / 2.0, 0.0)      # the faces' plate is in the middle,
	var on_panel := p - Vector2(frame.wide, 0.0)            # the icons' panel on the right
	if FACES.has_point(on_plate):
		whose = int(on_plate.x / FACE_STEP) + 1
	elif ICONS.has_point(on_panel):
		whose = PARTY
	else:
		return false
	visible = true
	game.hold_world(true)
	queue_redraw()
	return true


func close() -> void:
	whose = NOBODY
	visible = false
	game.hold_world(false)


# ---- what it says ------------------------------------------------------------------------------

## The spells the open box lists: {places, name, time, colour}.
func spells() -> Array:
	var out: Array = []
	if whose == PARTY:
		for row in ON_PARTY:
			if game.team.active.has(row[0]):
				out.append({places = [row[0]], name = texts[row[1]], colour = row[2],
					time = _in_words(game.team.active.left(row[0], game.time))})
	elif whose != NOBODY:
		var active: RefCounted = game.team.members[whose - 1].active
		for row in ON_MEMBER:
			if row[0].any(func(place: int) -> bool: return active.has(place)):
				out.append({places = row[0], name = texts[row[1]], colour = Color.WHITE,
					time = _in_words(row[0].map(func(place: int) -> float: return active.left(place, game.time)).max())})
	return out


## What stands beside the face and over the list, a line each, in pieces of [text, colour].
func about() -> Array:
	if whose == PARTY:
		return [[[texts.active_party, Color.WHITE]]]
	var m: Dictionary = game.team.members[whose - 1]
	var worst: int = game.team.worst(whose)
	var quick := int(m.quick)
	return [[[texts.the % [m.name, m.cls], NAME_COLOUR]],
		_points(texts.hit_points, int(m.hp), int(m.full_hp)), _points(texts.spell_points, int(m.sp), int(m.full_sp)),
		[["%s: " % texts.condition, Color.WHITE], [texts.conditions[worst], CONDITION_COLOURS[worst]]],
		[["%s: %s" % [texts.quick_spell, game.spells.entry(quick).short if quick != 0 else texts.none], Color.WHITE]],
		[[texts.active % ("" if not spells().is_empty() else texts.none), Color.WHITE]]]


## The box in plain lines, for checks and logs: what it says, then each spell with its time.
func lines() -> Array:
	if whose == NOBODY:
		return []
	var said: Array = about().map(func(line: Array) -> String: return "".join(line.map(func(part: Array) -> String: return part[0])))
	var listed: Array = spells().map(func(s: Dictionary) -> String: return "%s, %s" % [s.name, s.time.strip_edges()])
	return said + (listed if not listed.is_empty() or whose != PARTY else [texts.none])


## "Hit Points : 12 / 47", what is left green above the full ones, white at them, red at a
## quarter and less, yellow between.
func _points(word: String, now: int, full: int) -> Array:
	var colour := GREEN if now > full else Color.WHITE if now == full else RED if now * 4 <= full else YELLOW
	return [["%s : " % word, Color.WHITE], [str(now), colour], [" / %d" % full, Color.WHITE]]


## Time that is left, as the game puts it (0x41a2f0): days and hours; without days, minutes too;
## without hours, seconds too, also after days.  Each with a space after it.
func _in_words(minutes: float) -> String:
	var seconds := roundi(minutes * TICKS) * 60 / TICKS
	var days := seconds / 86400
	var hours := seconds / 3600 % 24
	var out := ""
	if days > 0:
		out += _count(days, "day")
	if hours > 0:
		out += _count(hours, "hour")
	if seconds / 60 % 60 > 0 and days == 0:
		out += _count(seconds / 60 % 60, "minute")
	if seconds % 60 > 0 and hours == 0:
		out += _count(seconds % 60, "second")
	return out


func _count(n: int, unit: String) -> String:
	return "%d %s " % [n, texts[unit if n == 1 else unit + "s"]]


# ---- drawing -----------------------------------------------------------------------------------

## The open box on the laid out screen: on a wide one in the middle, as far from the faces under
## it as in the game.
func box() -> Rect2:
	var high := PARTY_HIGH + PARTY_STEP * spells().size() if whose == PARTY else MEMBER_HIGH + MEMBER_STEP * spells().size()
	return Rect2(AT + Vector2(game.overlay.wide / 2.0, 0.0), Vector2(WIDE, high))


func _draw() -> void:
	if whose == NOBODY:
		return
	var frame: Control = game.overlay
	var place := box()
	draw_set_transform(frame.origin + place.position * frame.unit, 0.0, Vector2(frame.unit, frame.unit))
	_box.draw(self, Rect2(Vector2.ZERO, place.size))
	if whose == PARTY:
		_draw_party()
	else:
		_draw_member()


func _draw_member() -> void:
	var listed := spells()
	var face: Texture2D = game.overlay.face(whose)
	draw_texture_rect(face, Rect2(FACE_AT, face.get_size() / _box.k), false)
	draw_texture_rect(_pic.facemask, Rect2(MASK_AT, _pic.facemask.get_size() / _box.k), false)
	var said := about()
	for i in said.size():
		_say(said[i], TITLE_AT if i == said.size() - 1 else TEXT_AT + Vector2(0.0, i * _font.step()))
	for i in listed.size():
		var y := MEMBER_LIST + i * MEMBER_STEP
		_spell(listed[i], y)
		game.overlay.draw_icon(self, listed[i].places[0], false, Vector2(ICON_X, y + MEMBER_ICON_FOOT))


func _draw_party() -> void:
	var listed := spells()
	_font.draw_centred(self, PackedStringArray([texts.active_party]), 0.0, WIDE, PARTY_TITLE)
	if listed.is_empty():
		_font.draw_centred(self, PackedStringArray([texts.none]), 0.0, WIDE, PARTY_LIST)
	for i in listed.size():
		var y := PARTY_LIST + i * PARTY_STEP
		if game.overlay.has_icon(listed[i].places[0]):
			draw_texture_rect(_pic.ibground, Rect2(Vector2(0.0, y) + GROUND, _pic.ibground.get_size() / _box.k), false)
			game.overlay.draw_icon(self, listed[i].places[0], true, Vector2(ICON_X, y + PARTY_ICON_FOOT))
		_spell(listed[i], y)


## A spell's name, and its time at the right.
func _spell(s: Dictionary, y: float) -> void:
	_font.draw(self, s.name, Vector2(NAME_X, y), s.colour)
	_font.draw(self, s.time, Vector2(TIME_END - _font.width(s.time), y))


## Pieces of a line, one after the other, each in its colour.
func _say(parts: Array, at: Vector2) -> void:
	for i in parts.size():
		_font.draw(self, parts[i][0], at, parts[i][1], i == 0)
		at.x += _font.width(parts[i][0], i == 0)
