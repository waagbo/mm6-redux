extends Control
## The game's own screen frame, in the game's 640x480 layout and scaled to fit the window:
## the marble border, the four portraits with their health and spell point bars, food and
## gold, the status bar, the compass strip and the small map.  The world is seen through
## the frame's opening.  In a window wider than 4:3 the frame is as wide as the window:
## the panel on the right stays at the right, the opening grows, and the plate with the
## status bar and the portraits stays in the middle under it, between two blank plates.  The pictures and both fonts are in res://assets/ui, made from the
## game's files by tools/build_godot.py; the positions below are measured from that art.
##
## Over the frame lie what the game calls overlays (docs/FORMATS.md, "Active spells"): the
## stars a spell that lasts shows on the faces it is cast on (show_on_faces()), and the icons
## of the active spells, beside the faces and over the party's panel (icons()).  The stars are
## drawn anew in high resolution, or are the game's pictures, as Shift+T has it.

const Sounds := preload("res://sounds.gd")
const Daylight := preload("res://daylight.gd")
const Level := preload("res://level.gd")
const ActiveSpells := preload("res://active_spells.gd")
const OnMember := ActiveSpells.OnMember
const OnParty := ActiveSpells.OnParty
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)         # the opening the world is seen through
const PLATE := Rect2(8.0, 352.0, 458.0, 128.0)      # the status bar and the portraits: one plate between two pillars
const PILLAR := 14.0        # width of the pillar that stands between two plates on a wide screen
const WIDE_MIN := 116.0     # the least a wide screen adds: two pillars and room for a blank plate on each side
const MAP := Rect2(484.0, 27.0, 147.0, 112.0)       # the box around the opening of the arch
const ARCH := Rect2(468.0, 0.0, 172.0, 142.0)       # the arch, with the hour's sky; its pictures have
const ARCH_ROUND := 4.0     # this much of the frame more on the left and below, for the smoothing at the edge
const MAP_BACK := Vector2(482.0, 24.0)              # corner of the small map's indoor background
const COMPASS := Rect2(538.0, 10.0, 38.0, 9.0)      # the slot above the arch
const COMPASS_EAST := 269.0     # x on the strip of the "E" that shows when facing east
const COMPASS_TURN := 240.0     # strip pixels for a full turn
const PORTRAITS := [Vector2(22.0, 383.0), Vector2(135.0, 383.0), Vector2(248.0, 383.0), Vector2(360.0, 383.0)]
const GEM := Vector2(56.0, -5.0)        # from a portrait's corner: the socket of its "ready" gem,
const SELECTED := Vector2(-5.0, -6.0)   # and the corner of the gold frame round the selected face (MM6.exe 0x4353f0)
const FACE_BUTTONS := [Vector2(52.0, 422.0), Vector2(165.0, 422.0), Vector2(280.0, 422.0), Vector2(390.0, 422.0)]
const FACE_REACH := 35.0    # the faces' buttons: round, this far from their middle (0x41fd0b; the shape is not confirmed)
const FRAME_TICK := 1.0 / 16.0  # seconds each of the gold frame's six pictures is shown (its DSFT time, 1)
const HEALTH := Vector2(72.0, 1.0)      # and the two bars in the niche beside it
const SPELL := Vector2(80.0, 1.0)
const BAR := 78.0           # the height of a full bar; the yellow piece is 40 high, the red one 19 (0x417c10)
const FOOD := Rect2(512.0, 356.0, 35.0, 14.0)
const GOLD := Rect2(550.0, 356.0, 62.0, 14.0)
const STATUS := Rect2(11.0, 355.0, 452.0, 17.0)
const ZOOM_OUT := Rect2(502.0, 41.0, 14.0, 14.0)    # the "-" and "+" cut into the arch
const ZOOM_IN := Rect2(597.0, 41.0, 14.0, 14.0)
const TENT := Rect2(525.0, 399.0, 30.0, 61.0)       # the Rest button, a tent (BUTTCAMP; 0x418cd1)
const CAST := Rect2(491.0, 399.0, 30.0, 61.0)       # the Cast Spell button (BUTTCAST; 0x418c78)
const SPINE := Rect2(588.0, 263.0, 30.0, 87.0)      # the Calendar book's spine (BUTTBK4; 0x418a0d)
const ZOOMS := [512, 1024, 2048]    # the game's steps: 65536 game units are this many screen pixels
const FACINGS := ["E", "NE", "N", "NW", "W", "SW", "S", "SE"]
# The overlays (world.json "overlays"): where the stars' middle is on each face (0x4358f0), and
# the icons of the active spells: [overlay, the middle's x on each face, y] of a member's, and
# [overlay, the middle's x and the lowest row's y] of the party's (0x4354e0).
const STARS_AT := [Vector2(51.0, 422.0), Vector2(163.0, 422.0), Vector2(276.0, 422.0), Vector2(388.0, 422.0)]
const MEMBER_ICONS := {OnMember.BLESS: [10000, [19.0, 132.0, 245.0, 357.0], 456.0], OnMember.HEROISM: [10001, [31.0, 144.0, 257.0, 369.0], 468.0],
	OnMember.HASTE: [10002, [50.0, 163.0, 276.0, 388.0], 472.0], OnMember.SHIELD: [10003, [69.0, 182.0, 295.0, 407.0], 468.0],
	OnMember.STONE_SKIN: [10004, [82.0, 195.0, 308.0, 420.0], 469.0]}
const PARTY_ICONS := {OnParty.FEATHER_FALL: [10013, Vector2(500.0, 254.0)], OnParty.FIRE: [10009, Vector2(521.0, 254.0)],
	OnParty.ELECTRICITY: [10010, Vector2(543.0, 254.0)], OnParty.COLD: [10011, Vector2(567.0, 254.0)],
	OnParty.POISON: [10012, Vector2(588.0, 254.0)], OnParty.MAGIC: [10014, Vector2(610.0, 254.0)],
	OnParty.WIZARD_EYE: [10015, Vector2(556.0, 30.0)]}
const ANGEL := [10007, Vector2(23.0, 24.0)]     # the Guardian Angel's, and its middle: over the world, not on the panel
const STAR_SIDE := 96       # pixels of the star that is drawn in high resolution,
const STAR_REACH := 2.0     # and how much further its points go than the game's, fading out
const Party := preload("res://party.gd")
const GameFont := preload("res://font.gd")
const AT_EASE := 1          # the expression of a face without a condition (0x4849da, not traced)
const DEAD_FACE := 98       # the gravestone's
# A condition's expression (the jump table at 0x484cf0): Cursed 2, Weak 3, Asleep 4, Afraid
# 5, Drunk 6, Insane 7, a poison 8, a disease 9, Paralyzed 10, Unconscious 11, Dead 98,
# Stoned 12, Eradicated 99.  The build has the pictures of AT_EASE, Weak, Asleep and
# Unconscious; the others show the face at ease.
const EXPRESSIONS := {Party.CURSED: 2, Party.WEAK: 3, Party.ASLEEP: 4, Party.AFRAID: 5, Party.DRUNK: 6,
	Party.INSANE: 7, Party.POISONED_LIGHT: 8, Party.DISEASED_LIGHT: 9, Party.POISONED_MEDIUM: 8,
	Party.DISEASED_MEDIUM: 9, Party.POISONED_SEVERE: 8, Party.DISEASED_SEVERE: 9, Party.PARALYZED: 10,
	Party.UNCONSCIOUS: 11, Party.DEAD: DEAD_FACE, Party.STONED: 12, Party.ERADICATED: 99}

var game: Node
var status := ""            # the line in the status bar
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the game's screen starts in the window
var original := false       # keep the game's 4:3 screen in a wide window, with bars beside it
var wide := 0.0             # how much wider than the game's 640 the screen is laid out: 0, or WIDE_MIN and up
var zoom := {false: 512, true: 1024}    # of the small map: outdoors, indoors

var _pic := {}
var _fonts := {}
var _faces: Array = []      # each member's faces: expression -> picture (the build's "faces")
var _k := 4.0               # how much the build enlarged the pictures
var _chart: Texture2D       # the outdoor map's picture
var _wall_a := PackedVector2Array()     # the indoor map's wall lines, in game units
var _wall_b := PackedVector2Array()
var _wall_z := PackedFloat32Array()
var _shown: Array = []      # what the last drawing was made from
var stars: Array = []       # the stars on the faces now: {overlay, member (1-4), at (seconds since they began)}
var _overlays := {}         # overlay number -> its pictures: world.json's, with the texture of each (`tex`)
var _timer := 0.0           # seconds the icons have been moving, while the world goes on
var _star: Texture2D        # the star of the high resolution, white


## False for assets built before the frame was part of the build.
static func available() -> bool:
	return ResourceLoader.exists("res://assets/ui/frame.png") and FileAccess.file_exists("res://assets/ui/lucida.json")


func setup(g: Node) -> void:
	game = g
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var names: Array = ["frame", "hp", "sp", "gem", "compass", "mapback"]
	if ResourceLoader.exists("res://assets/ui/aframe1.png"):     # a build with the gems of danger and the gold frame
		names.append_array(["gem_yel", "gem_red"])
	if ResourceLoader.exists("res://assets/ui/dead.png"):     # a build with the bars and faces of a fight
		names.append_array(["hp_half", "hp_quarter", "dead"])
		for k in range(1, 7):
			names.append("aframe%d" % k)
	if ResourceLoader.exists("res://assets/ui/pillar.png"):     # a build that has the pieces for a wide screen
		names.append_array(["plate_l", "plate_r", "plate_end", "pillar"])
	if ResourceLoader.exists("res://assets/ui/arch/tap4.png"):     # a build with the arch of every hour
		names.append_array(["arch/tap1", "arch/tap2", "arch/tap3", "arch/tap4"])
	for k in range(1, 9):
		names.append("mapdir%d" % k)
	for n in names:
		_pic[n] = load("res://assets/ui/%s.png" % n)
	_k = _pic.frame.get_width() / SCREEN.x
	for p in game.world.get("party", []):
		var faces := {AT_EASE: load("res://assets/" + p.portrait)}
		for e in p.get("faces", {}):
			if ResourceLoader.exists("res://assets/" + p.faces[e]):
				faces[int(e)] = load("res://assets/" + p.faces[e])
		_faces.append(faces)
	for n in ["lucida", "smallnum"]:
		_fonts[n] = GameFont.new(n, _k)
	_star = _drawn_star()


## Take the small map of the map that has just been entered.
func set_map(level: Node) -> void:
	_chart = load("res://assets/%s/minimap.png" % level.map) if level.info.get("minimap", false) else null
	_wall_a.clear()
	_wall_b.clear()
	_wall_z.clear()
	for o in level.info.get("outlines", []):
		_wall_a.append(Vector2(o[0], o[1]))
		_wall_b.append(Vector2(o[2], o[3]))
		_wall_z.append(o[4])
	_shown.clear()


## Fit the game's screen into a window of `size` pixels.  Returns where the world goes:
## the opening, and one pixel more under the frame's soft inner edge.
func fit(size: Vector2) -> Rect2:
	unit = minf(size.x / SCREEN.x, size.y / SCREEN.y)
	wide = 0.0
	if _pic.has("pillar") and not original:
		# Whole pixels of the game's screen, the same number on both sides of the portraits.
		var spare := floorf((size.x / unit - SCREEN.x) / 2.0) * 2.0
		if spare >= WIDE_MIN:
			wide = minf(spare, widest())
	origin = ((size - Vector2(SCREEN.x + wide, SCREEN.y) * unit) / 2.0).floor()
	_shown.clear()
	var hole := Rect2(VIEW.position, VIEW.size + Vector2(wide, 0.0)).grow(1.0)
	return Rect2((origin + hole.position * unit).floor(), (hole.size * unit).ceil())


## The most a wide screen can add: as far as the blank plates of the build reach.
func widest() -> float:
	return 2.0 * (PILLAR + _pic.plate_l.get_width() / _k) if _pic.has("pillar") else 0.0


## Where the plate with the status bar and the portraits is on the laid out screen.
func plate() -> Rect2:
	return Rect2(PLATE.position + Vector2(wide / 2.0, 0.0), PLATE.size)


## The picture of the arch that is drawn: the hour's (daylight.gd), or the day's in a build
## that has no other.
func arch() -> String:
	var hours := Daylight.arch(game.light_time())
	return hours if _pic.has("arch/" + hours) else "tap2"


func has_chart() -> bool:
	return _chart != null


func wall_count() -> int:
	return _wall_a.size()


# ---- where the party is ------------------------------------------------------------------

## The party's place in game units: x east, y north, z up.
func place() -> Vector3:
	var p: Vector3 = game.player.global_position
	return Vector3(p.x, -p.z, p.y) * 100.0


## Which way the party faces, in the game's 2048ths of a turn, anticlockwise from east.
func heading() -> float:
	return fposmod((game.player.rotation.y + PI / 2.0) / TAU * 2048.0, 2048.0)


func facing() -> String:
	return FACINGS[roundi(heading() / 256.0) % 8]


## x on the compass strip that belongs in the middle of the slot.
static func compass_x(turn: float) -> float:
	return COMPASS_EAST - turn * COMPASS_TURN / 2048.0


## Which of the eight arrows marks the party on the small map: 1 = north-east, then on
## anticlockwise to 8 = east.
static func arrow(turn: float) -> int:
	var eighth := roundi(turn / 256.0) % 8
	return 8 if eighth == 0 else eighth


# ---- the frame's buttons: the small map's zoom, Cast Spell, the tent, the Calendar's spine ----

## A click at a window position while the mouse is free.  True if the frame used it.
func press(at: Vector2) -> bool:
	var face := face_at(at)
	if face > 0:
		# The game opens the character screen for the one already selected; the viewer has none.
		game.team.choose(face)
		return true
	var p := (at - origin) / unit - Vector2(wide, 0.0)      # the arch is on the right-hand panel
	if ZOOM_IN.has_point(p) or ZOOM_OUT.has_point(p):
		step_zoom(1 if ZOOM_IN.has_point(p) else -1)
		game.sound(Sounds.CLICK)        # the game's sound of a button of the frame going in
		return true
	if TENT.has_point(p):
		game.open_rest()        # which shows the tent pressed, with its click, if the screen opens
		return true
	if CAST.has_point(p):
		game.open_spellbook()   # which shows the button pressed, with the book's sound, if it opens
		return true
	if SPINE.has_point(p):
		game.open_calendar()    # which shows the spine pressed, with the book's sound
		return true
	return false


## The member (1-4) whose face's button is at a window position, or 0.
func face_at(at: Vector2) -> int:
	var p := (at - origin) / unit - Vector2(wide / 2.0, 0.0)      # the portraits' plate is in the middle
	for k in FACE_BUTTONS.size():
		if p.distance_to(FACE_BUTTONS[k]) <= FACE_REACH:
			return k + 1
	return 0


## Which of the gold frame's six pictures is shown now: 1-6.
func frame_picture() -> int:
	return int(Time.get_ticks_msec() / 1000.0 / FRAME_TICK) % 6 + 1


func step_zoom(by: int) -> void:
	var inside: bool = game.level.inside
	zoom[inside] = ZOOMS[clampi(ZOOMS.find(zoom[inside]) + by, 0, ZOOMS.size() - 1)]


# ---- text in the game's fonts ---------------------------------------------------------------


## True if `s` is one line that the status bar has room for.
func fits(s: String) -> bool:
	return not s.contains("\n") and _fonts.lucida.width(s) <= STATUS.size.x


## `s` cut short, if need be, to what the status bar has room for.
func trimmed(s: String) -> String:
	s = s.replace("\n", " ")
	if fits(s):
		return s
	while s.length() > 1 and not fits(s + "..."):
		s = s.left(-1)
	return s.strip_edges() + "..."


## `s` in the middle of `box`.
func _centred(font: RefCounted, s: String, box: Rect2) -> void:
	font.draw_centred(self, PackedStringArray([s]), box.position.x, box.size.x, box.position.y)


# ---- drawing ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not game.panel_open():       # what lies over the frame stands still with the world
		_timer += delta
		for s in stars:
			s.at += delta
		stars = stars.filter(func(s: Dictionary) -> bool: return s.at < _length(_pictures(s.overlay)))
	if not visible or game.level == null:
		return
	var at := place()
	var inside: bool = game.level.inside
	var per_unit: float = zoom[inside] / 65536.0
	# Draw again only when something would land on other pixels.
	var now := [game.level.map, arch(), zoom[inside], (Vector2(at.x, at.y) * per_unit * unit * 2.0).round(),
		roundi(at.z / 32.0) if inside else 0, roundi(compass_x(heading()) * unit * 2.0), arrow(heading()),
		int(game.party.get("Gold", 0)), int(game.party.get("Food", 0)), status,
		game.team.selected, frame_picture() if game.team.selected > 0 else 0,
		range(1, _faces.size() + 1).map(func(n): return game.team.gem(n)),
		game.team.members.map(func(m): return [int(m.hp), int(m.sp)]),
		range(1, _faces.size() + 1).map(func(n): return game.team.worst(n)),
		icons(), stars.map(func(s): return [s.member, s.at]), Level.hd_textures]
	if now != _shown:
		_shown = now
		queue_redraw()


func _draw() -> void:
	if game == null or game.level == null:
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	var east := Vector2(wide, 0.0)          # how far the right-hand panel has moved on a wide screen,
	var mid := Vector2(wide / 2.0, 0.0)     # and the plate with the portraits
	_draw_map()
	var slot := COMPASS.grow_individual(1.0, 0.0, 1.0, 0.0)
	slot.position += east
	draw_texture_rect_region(_pic.compass, slot,
		Rect2((compass_x(heading()) - slot.size.x / 2.0) * _k, 0.0, slot.size.x * _k, slot.size.y * _k))
	_draw_frame()
	for k in mini(_faces.size(), PORTRAITS.size()):
		var at: Vector2 = PORTRAITS[k] + mid
		var m: Dictionary = game.team.members[k] if k < game.team.members.size() else {}
		_put(face(k + 1), at)
		_bars(m, at)
		# A member who is ready has a gem, its colour the danger nearby (green, yellow, red);
		# one who is recovering or cannot act has none.
		var gem: String = game.team.gem(k + 1)
		if gem != "":
			_put(_pic.get(gem, _pic.gem), at + GEM)
		if game.team.selected == k + 1 and _pic.has("aframe1"):
			_put(_pic["aframe%d" % frame_picture()], at + SELECTED)
	for i in icons():
		_put(i.picture.tex, i.at)
	for s in stars:
		_draw_stars(s, STARS_AT[s.member - 1] + mid)
	_centred(_fonts.smallnum, str(int(game.party.get("Food", 0))), Rect2(FOOD.position + east, FOOD.size))
	_centred(_fonts.smallnum, str(int(game.party.get("Gold", 0))), Rect2(GOLD.position + east, GOLD.size))
	if status != "":
		_centred(_fonts.lucida, status, Rect2(STATUS.position + mid, STATUS.size))


## The expression of member `n`'s face (0x484980, the jump table at 0x484cf0): its worst
## condition's, or AT_EASE without one.  (The game also plays faces of the moment over the
## one at ease; the viewer shows that face still.)
func expression(n: int) -> int:
	var worst: int = game.team.worst(n) if n <= game.team.members.size() else game.team.GOOD
	return EXPRESSIONS.get(worst, AT_EASE)


## The picture of member `n`'s face: of its expression, the gravestone when it is dead
## (0x486930), or the face at ease if the build has no picture for it.
func face(n: int) -> Texture2D:
	var e := expression(n)
	if e == DEAD_FACE and _pic.has("dead"):
		return _pic.dead
	return _faces[n - 1].get(e, _faces[n - 1][AT_EASE])


# ---- what lies over the frame: the stars of a cast and the icons of the active spells ----------------

## A spell that lasts is cast on `whom` (members 1-4): overlay `number` shows its stars on
## their faces, once, over any that are still there.  A number without pictures shows nothing.
func show_on_faces(number: int, whom: Array) -> void:
	if _is_known(number):
		for n in whom:
			stars.append({overlay = number, member = n, at = 0.0})


## The icons of the active spells on the screen now: {overlay, picture, at (its left upper corner
## on the laid out screen)}.
func icons() -> Array:
	var out: Array = []
	for k in game.team.members.size():
		for place in MEMBER_ICONS:
			var icon: Array = MEMBER_ICONS[place]
			if game.team.members[k].active.has(place) and _is_known(icon[0]):
				out.append(_icon(icon[0], Vector2(icon[1][k] + wide / 2.0, icon[2]), true))
	for place in PARTY_ICONS:
		var icon: Array = PARTY_ICONS[place]
		if game.team.active.has(place) and _is_known(icon[0]):
			out.append(_icon(icon[0], icon[1] + Vector2(wide, 0.0), false))
	if game.team.active.has(OnParty.GUARDIAN_ANGEL) and _is_known(ANGEL[0]):
		out.append(_icon(ANGEL[0], ANGEL[1], true))
	return out


func _icon(number: int, at: Vector2, centred: bool) -> Dictionary:
	var picture := _picture_at(_pictures(number), fmod(_timer, _length(_pictures(number))))
	return {overlay = number, picture = picture, at = _corner(picture, at, centred)}


## True if the active spell in `place` of the party has an icon on its panel.
func has_icon(place: int) -> bool:
	return PARTY_ICONS.has(place) and _is_known(PARTY_ICONS[place][0])


## The icon of the active spell in `place` of the party (`of_party`) or of a member, drawn on
## `on`, its middle and its lowest row at `foot`; nothing for one without.
func draw_icon(on: CanvasItem, place: int, of_party: bool, foot: Vector2) -> void:
	var known: Dictionary = PARTY_ICONS if of_party else MEMBER_ICONS
	if known.has(place) and _is_known(known[place][0]):
		var i := _icon(known[place][0], foot, false)
		on.draw_texture_rect(i.picture.tex, Rect2(i.at, i.picture.tex.get_size() / _k), false)


## The pictures of overlay `number`, each {tex, w, h, time, glints}; [] for one the build does
## not have.
func _pictures(number: int) -> Array:
	if not _overlays.has(number):
		var listed: Array = game.world.get("overlays", {}).get(str(number), [])
		if listed.any(func(p: Dictionary) -> bool: return not ResourceLoader.exists("res://assets/" + String(p.file))):
			listed = []
		for p in listed:
			p.tex = load("res://assets/" + String(p.file))
		_overlays[number] = listed
	return _overlays[number]


## True if the build has the pictures of overlay `number`.
func _is_known(number: int) -> bool:
	return not _pictures(number).is_empty()


static func _length(pictures: Array) -> float:
	return pictures.reduce(func(sum: float, p: Dictionary) -> float: return sum + float(p.time), 0.0)


static func _picture_at(pictures: Array, t: float) -> Dictionary:
	for p in pictures:
		t -= float(p.time)
		if t < 0.0:
			return p
	return pictures[-1]


## The left upper corner of a picture whose middle is at `at`, or with `centred` false whose
## lowest row is (0x4918e0, 0x4361a0).
static func _corner(p: Dictionary, at: Vector2, centred: bool) -> Vector2:
	var low := at.y + (floorf(float(p.h) / 2.0) if centred else 0.0)
	return Vector2(at.x - floorf(float(p.w) / 2.0) + 1.0, low - float(p.h) + 1.0)


## The stars of a cast around `at`.  In high resolution each star of a picture swells up while
## the one before fades and fades in its turn, so that they twinkle where the game changes
## pictures; it is drawn twice, in the colour of its points and smaller in that of its middle.
func _draw_stars(s: Dictionary, at: Vector2) -> void:
	var pictures := _pictures(s.overlay)
	if not Level.hd_textures:
		var now := _picture_at(pictures, s.at)
		_put(now.tex, _corner(now, at, true))
		return
	var began := 0.0
	for p in pictures:
		var lasts := float(p.time)
		var there := 1.0 - absf(s.at - began - lasts / 2.0) / lasts      # 1 in the middle of its time, 0 in its neighbours' middles
		began += lasts
		if there <= 0.0:
			continue
		var corner := _corner(p, at, true) + Vector2(0.5, 0.5)
		for g in p.get("glints", []):
			var reach := (float(g[2]) + 0.5) * STAR_REACH * lerpf(0.6, 1.0, there)
			var middle := Color(String(g[3]))
			for layer in [[reach, Color(String(g[4])).lerp(middle, 0.6)], [reach * 0.6, middle.lightened(0.35)]]:
				layer[1].a = sqrt(there)
				var half := Vector2(layer[0], layer[0])
				draw_texture_rect(_star, Rect2(corner + Vector2(g[0], g[1]) - half, half * 2.0), false, layer[1])


## A star with four fine points and a soft middle, white, as large as its texture.
static func _drawn_star() -> Texture2D:
	var image := Image.create_empty(STAR_SIDE, STAR_SIDE, false, Image.FORMAT_RGBA8)
	for y in STAR_SIDE:
		for x in STAR_SIDE:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / STAR_SIDE * 2.0 - Vector2.ONE
			var a := absf(p.x)
			var b := absf(p.y)
			var light := maxf((1.0 - a) * exp(-pow(b / (0.02 + 0.13 * (1.0 - a)), 2.0)), (1.0 - b) * exp(-pow(a / (0.02 + 0.13 * (1.0 - b)), 2.0)))
			light += exp(-p.length_squared() / 0.05)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, minf(light, 1.0)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A member's health and spell point bars, as tall as what is left of them (0x417c10): the
## green bar over half the hit points, the yellow one down to a quarter, the red one below;
## none at 0 or less.  The blue spell bar is as tall as the share of spell points left.
func _bars(m: Dictionary, at: Vector2) -> void:
	var full := float(m.get("full_hp", 1))
	var hp := float(m.get("hp", full)) / maxf(full, 1.0)
	var bottom := at.y + HEALTH.y + BAR
	if hp > 0.0:
		var pic: Texture2D = _pic.hp
		var tall := 40.0 + (minf(hp, 1.0) - 0.5) * 2.0 * 38.0
		if hp <= 0.25 and _pic.has("hp_quarter"):
			pic = _pic.hp_quarter
			tall = hp * 4.0 * 19.0
		elif hp <= 0.5 and _pic.has("hp_half"):
			pic = _pic.hp_half
			tall = 19.0 + (hp - 0.25) * 4.0 * 21.0
		_bar(pic, Vector2(at.x + HEALTH.x, bottom), tall)
	var most := float(m.get("full_sp", 0))
	var sp := float(m.get("sp", most))
	if sp > 0.0 and most > 0.0:
		_bar(_pic.sp, Vector2(at.x + SPELL.x, bottom), minf(sp / most, 1.0) * BAR)


## The lower `tall` pixels of a bar's picture, standing on `foot`.
func _bar(pic: Texture2D, foot: Vector2, tall: float) -> void:
	tall = roundf(tall)
	if tall <= 0.0:
		return
	var size := pic.get_size() / _k
	tall = minf(tall, size.y)
	draw_texture_rect_region(pic, Rect2(foot.x, foot.y - tall, size.x, tall),
		Rect2(0.0, (size.y - tall) * _k, size.x * _k, tall * _k))


## The frame itself, with the hour's arch.  At the game's own width the rest is one picture.  On a wide screen its
## parts are moved apart: the pillar on the left stays, the right-hand panel goes to the
## right edge, the top edge is drawn out between them, and under the opening stand a blank
## plate, a pillar, the plate with the portraits, a pillar and another blank plate.
func _draw_frame() -> void:
	var f: Texture2D = _pic.frame
	if wide == 0.0:
		_part(f, Rect2(0.0, 0.0, ARCH.position.x, SCREEN.y), Vector2.ZERO)
		_draw_arch(ARCH.position)
		_part(f, Rect2(ARCH.position.x, ARCH.end.y, ARCH.size.x, SCREEN.y - ARCH.end.y), Vector2(ARCH.position.x, ARCH.end.y))
		return
	_part(f, Rect2(0.0, 0.0, 8.0, 480.0), Vector2.ZERO)
	_part(f, Rect2(8.0, 0.0, 16.0, 8.0), Vector2(8.0, 0.0))
	draw_texture_rect_region(f, Rect2(24.0, 0.0, 428.0 + wide, 8.0), Rect2(24.0 * _k, 0.0, 428.0 * _k, 8.0 * _k))
	_part(f, Rect2(452.0, 0.0, 16.0, 8.0), Vector2(452.0 + wide, 0.0))
	_draw_arch(ARCH.position + Vector2(wide, 0.0))
	_part(f, Rect2(ARCH.position.x, ARCH.end.y, ARCH.size.x, 352.0 - ARCH.end.y), Vector2(ARCH.position.x + wide, ARCH.end.y))
	_part(f, Rect2(PLATE.end.x, PLATE.position.y, SCREEN.x - PLATE.end.x, PLATE.size.y), Vector2(PLATE.end.x + wide, PLATE.position.y))
	var side := wide / 2.0 - PILLAR         # width of a blank plate
	var tall := PLATE.size.y
	var rim: float = _pic.plate_end.get_width() / _k
	var at := PLATE.position
	for blank in [_pic.plate_l, _pic.plate_r]:
		_part(blank, Rect2(0.0, 0.0, side, tall), at)
		_part(_pic.plate_end, Rect2(0.0, 0.0, rim, tall), at + Vector2(side - rim, 0.0))    # closes it where it was cut
		at.x += side
		if blank == _pic.plate_l:
			_part(_pic.pillar, Rect2(0.0, 0.0, PILLAR, tall), at)
			_part(f, PLATE, at + Vector2(PILLAR, 0.0))
			_part(_pic.pillar, Rect2(0.0, 0.0, PILLAR, tall), at + Vector2(PILLAR + PLATE.size.x, 0.0))
			at.x += PLATE.size.x + 2.0 * PILLAR


func _draw_arch(at: Vector2) -> void:
	if _pic.has("arch/" + arch()):
		_part(_pic["arch/" + arch()], Rect2(Vector2(ARCH_ROUND, 0.0), ARCH.size), at)
	else:
		_part(_pic.frame, ARCH, at)


## A part of a picture, given in pixels of the game's screen, put at a place on it.
func _part(tex: Texture2D, part: Rect2, at: Vector2) -> void:
	draw_texture_rect_region(tex, Rect2(at, part.size), Rect2(part.position * _k, part.size * _k))


func _put(tex: Texture2D, at: Vector2) -> void:
	draw_texture_rect(tex, Rect2(at, tex.get_size() / _k), false)


## The small map, north up, with the party in the middle.  Outdoors it is a cut from the
## map's picture; indoors the wall lines of the map file, brightest at the party's height.
## It is drawn as a plain box: the frame, drawn over it, has the arch-shaped opening.
func _draw_map() -> void:
	var at := place()
	var box := Rect2(MAP.position + Vector2(wide, 0.0), MAP.size)       # the arch is on the right-hand panel
	var mid := box.get_center()
	if _chart != null:
		draw_rect(box, Color(0.03, 0.05, 0.12))
		var mag: float = zoom[false] / 512.0        # screen pixels per pixel of the 512-wide picture,
		var k := _chart.get_width() / 512.0         # which covers 65536 game units from edge to edge
		var want := Rect2(Vector2(at.x + 32768.0, 32768.0 - at.y) / 128.0 - box.size / (2.0 * mag), box.size / mag)
		var have := want.intersection(Rect2(0.0, 0.0, 512.0, 512.0))
		if have.has_area():
			draw_texture_rect_region(_chart, Rect2(box.position + (have.position - want.position) * mag, have.size * mag),
				Rect2(have.position * k, have.size * k))
	else:
		_put(_pic.mapback, MAP_BACK + Vector2(wide, 0.0))
		var per_unit: float = zoom[true] / 65536.0
		var half := box.size / 2.0
		var reach := half / per_unit
		var lines := PackedVector2Array()
		var tints := PackedColorArray()
		for i in _wall_a.size():
			var a := _wall_a[i]
			var b := _wall_b[i]
			if maxf(a.x, b.x) < at.x - reach.x or minf(a.x, b.x) > at.x + reach.x \
					or maxf(a.y, b.y) < at.y - reach.y or minf(a.y, b.y) > at.y + reach.y:
				continue
			var cut := _clip(Vector2(a.x - at.x, at.y - a.y) * per_unit, Vector2(b.x - at.x, at.y - b.y) * per_unit, half)
			if cut.is_empty():
				continue
			lines.append(mid + cut[0])
			lines.append(mid + cut[1])
			var light := lerpf(0.4, 1.0, clampf(1.0 - absf(_wall_z[i] - at.z) / 1024.0, 0.0, 1.0))
			tints.append(Color(light, light, light))
		if not lines.is_empty():
			draw_multiline_colors(lines, tints, 1.0, true)
	_put(_pic["mapdir%d" % arrow(heading())], mid - Vector2(3.5, 3.5))


## The part of the line p-q inside the box from -half to +half, or [] if there is none.
static func _clip(p: Vector2, q: Vector2, half: Vector2) -> Array:
	var d := q - p
	var t0 := 0.0
	var t1 := 1.0
	for side in [[-d.x, p.x + half.x], [d.x, half.x - p.x], [-d.y, p.y + half.y], [d.y, half.y - p.y]]:
		var step: float = side[0]
		var room: float = side[1]
		if step == 0.0:
			if room < 0.0:
				return []
		elif step < 0.0:
			t0 = maxf(t0, room / step)
		else:
			t1 = minf(t1, room / step)
		if t0 > t1:
			return []
	return [p + d * t0, p + d * t1]
