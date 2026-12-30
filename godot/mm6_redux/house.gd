extends Control
## The game's screen for the inside of a building, drawn where the game's own code draws
## it (the routines and their numbers are in docs/FORMATS.md, "Buildings"): the room's
## video in the opening of the screen frame, and over the right-hand panel a wooden or
## marble board with the building's name, the portraits of whoever is there, what the one
## being talked to has to say, and the Exit button.  What is said is written on a strip
## of leather that rises from the bottom of the room.  The same screen asks before the
## party goes through a doorway to another map.  Outside its opening hours a building does
## not let the party in: its screen stays shut and the status bar gives the hours (open_at).
## The pictures and fonts come from res://assets/ui, the names, topics and every line of
## speech from the game's tables.

const Sounds := preload("res://sounds.gd")
const GameFont := preload("res://font.gd")
const Room := preload("res://room.gd")

const DIR := "res://assets/ui/house/"
const FACE_DIR := "res://assets/ui/faces/"
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)         # the opening: the room's video
const PANEL := Vector2(481.0, 0.0)                  # the board (evpanNNN, 152 x 353)
const PANEL_PLAIN := 4                              # the board of a way that leads through no building
const NAME := Rect2(490.0, 2.0, 132.0, 0.0)         # the building's name, centred in this span
const WAY_NAME := Rect2(493.0, 2.0, 126.0, 0.0)     # the name of the map a way leads to
const FACE := Vector2(63.0, 73.0)
## Where the portraits hang, by how many there are (the table at 0x4be7e0).
const FACES := [[], [Vector2(525, 34)], [Vector2(525, 34), Vector2(525, 129)],
	[Vector2(525, 34), Vector2(525, 129), Vector2(525, 224)],
	[Vector2(525, 34), Vector2(486, 129), Vector2(564, 129), Vector2(525, 224)],
	[Vector2(525, 34), Vector2(486, 129), Vector2(564, 129), Vector2(486, 224), Vector2(564, 224)],
	[Vector2(486, 34), Vector2(564, 34), Vector2(486, 129), Vector2(564, 129), Vector2(486, 224), Vector2(564, 224)]]
const LABEL := Rect2(483.0, 108.0, 147.0, 0.0)      # the line under a portrait, where there are fewer than four,
const LABEL_STEP := 94.0                            # and how much lower the next one is
const LINES := Rect2(483.0, 138.0, 148.0, 174.0)    # the list of topics
const LINE_BOX := Vector2(480.0, 140.0)             # x and width of the box a topic is clicked in
const ASK := Rect2(483.0, 101.0, 148.0, 212.0)      # a question on the board, in the middle of this box
const EXIT := Rect2(526.0, 313.0, 75.0, 33.0)       # the click box; its picture (61 x 28) hangs from the same corner
const YES := Rect2(486.0, 313.0, 75.0, 33.0)
const NO := Rect2(566.0, 313.0, 75.0, 33.0)
const CORNERS := [Vector2(7.0, 8.0), Vector2(461.0, 8.0)]     # border5, border6: the opening's upper corners
const STRIP_TEXT := 13.0        # x of the spoken text,
const STRIP_ROOM := 445.0       # and how wide a line of it may be: to x = 458
const STRIP_RISE := 7.0         # the strip is this much taller than its text
const BLUE := Color8(21, 153, 233)      # names and titles
const GOLD := Color8(225, 205, 35)      # the line the mouse is on
const WAYS := ["", "castle", "dungeon", "idoor", "isecdoor", "istairdn", "istairup", "itrap", "outside"]
## What a keeper offers, by kind of building (0x498490): weapons, armour, magic; the general store.
const SHOP := {1: ["buy", "sell", "identify", "repair", "special"], 2: ["buy", "sell", "identify", "repair", "special"],
	3: ["buy", "sell", "identify", "repair", "special"], 4: ["buy", "sell"]}
## Lady Fleise's prices (docs/FORMATS.md, "Stable prices"): a stable's keeper has the topic while her
## quest is open and the keeper's own quest bit is not set, 99 + the building's number (0x4992aa).
const STABLE := 27                          # the kind of building
const PRICES_TOPIC := "99"                  # the topic's row in the game's table
const PRICES_QUEST := 116
const PRICES_AGREED := 99
const PRICES_AGREED_ALL := [147, 148, 149, 150, 151, 152, 153, 154, 155]
const PRICES_FIXED := 117                   # what her script asks for, set with the last of the nine
const SAY := 2.0            # seconds the status bar gives the hours of a building that is shut (0x43c4ec)
const NO_SERVICE := {
	"Weapon Shop": "Buying and selling", "Armor Shop": "Buying and selling", "Magic Shop": "Buying and selling",
	"General Store": "Buying and selling", "Temple": "Healing and donating", "Training": "Training",
	"Tavern": "Renting a room and buying food", "Bank": "Banking", "Town Hall": "Paying fines and bounties",
}

var game: Node
var house_id := 0           # the building; 0 on a way through no building
var npc_id := 0             # the person being talked to, if it is one of the people who live here
var chosen := -1            # which of people() is being talked to; -1: nobody yet
var way := {}               # the way to another map that is being asked about (a MoveToMap), else empty
var then := Callable()      # the rest of the script that asked
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the game's screen starts in the window
var wide := 0.0             # how much wider than 640 the screen is laid out
var room: Control           # the room's video
var lines: Array = []       # what can be chosen on the board: {text, rows, box, act, off}
var hover := ""             # what the mouse is on: "", "exit", "yes", "no", "face:<n>", "line:<n>"

var _said := ""
var _pic := {}
var _texts := {}
var _arrus: RefCounted
var _create: RefCounted
var _k := 4.0               # how much the build enlarged the pictures
var _framed_before := false
var _mouse := Vector2(-1.0, -1.0)
var _loaded := {}


## False for assets built before this screen was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(DIR + "texts.json") and ResourceLoader.exists(DIR + "leather.png") \
		and GameFont.available("arrus") and GameFont.available("create")


func setup(g: Node) -> void:
	game = g
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room = Room.new()
	room.name = "Room"
	room.show_behind_parent = true      # the strip and the corner pieces lie over it
	add_child(room)
	if not available():
		return
	for n in ["leather", "endcap", "border5", "border6", "buttesc1", "buttesc2", "buttyes1", "buttyes2"]:
		_pic[n] = load(DIR + n + ".png")
	_k = _pic.leather.get_width() / VIEW.size.x
	_texts = JSON.parse_string(FileAccess.get_file_as_string(DIR + "texts.json"))
	_arrus = GameFont.new("arrus", _k)
	_create = GameFont.new("create", _k)


# ---- coming and going ------------------------------------------------------------------------

## Into building `id`, if it lets the party in at this hour; else the status bar gives its
## hours.  Every script that leads into a building comes this way (0x43c300), a coach's or a
## ship's too.  The word of the selected member (speech 3, 0x43c546) is not heard: the viewer
## has no voices.
func open(id: int) -> void:
	if not game.world.houses.has(str(id)):
		return
	var h: Dictionary = game.world.houses[str(id)]
	if not open_at(h, game.hour()):
		game.say(hours_line(h), SAY)
		return
	_show(id, {})
	room.play(house().get("video", ""), _heard(), Sounds.BUS)
	fit()
	game.sound(Sounds.ENTER)
	_voice(1)
	if people().size() == 1:        # the game goes straight to the only one there
		choose(0)


## Ask before going through a doorway to another map: `o` is the script's MoveToMap, which
## names the building whose doorway it is (0: none) and the picture of the way.
func ask_way(o: Dictionary, after := Callable()) -> void:
	_show(int(o.get("house", 0)), o)
	then = after
	if house_id != 0:
		room.play(house().get("video", ""), _heard(), Sounds.BUS)
		fit()
		_voice(1)


## Whether building `h` (of world.json) lets the party in at `hour`, 0-23, by its opening
## hours (0x43c41b): from the first of its `hours` to the end of the one before the second,
## over midnight where that one is not later than the first.  Without hours it is always
## open: 0 and 0, or a build made before the hours were part of it.
static func open_at(h: Dictionary, hour: int) -> bool:
	var hours: Array = h.get("hours", [0, 0])
	var first := int(hours[0])
	var last := int(hours[1]) - 1
	if last > first:
		return hour >= first and hour <= last
	return hour >= first or hour <= last


## "This place is open from 10am to 2pm": what the game says at the door of building `h`
## when it is shut (0x43c476).  Only an hour past 12 counts as pm.
func hours_line(h: Dictionary) -> String:
	var words: Array = []
	for hour in h.get("hours", [0, 0]):
		var late := int(hour) > 12
		words.append_array([int(hour) - 12 if late else int(hour), game.halves()[1 if late else 0]])
	return String(_texts.get("hours", "This place is open from %d%s to %d%s")) % words


func _show(id: int, to: Dictionary) -> void:
	if visible:
		_shut()
	house_id = id
	way = to
	then = Callable()
	room.hd = game.hd_rooms()
	npc_id = 0
	chosen = -1
	hover = ""
	_said = ""
	visible = true
	_framed_before = game.framed
	if not game.framed:             # the screen is part of the game's frame
		game.set_frame(true)
	game.clear_message()
	game.player.frozen = true
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lay()
	fit()


## `by_door`: out the way one came in, with the game's sound of the door falling shut.
func close(by_door := true) -> void:
	if not visible:
		return
	if by_door and house_id > 0 and way.is_empty():
		_voice_leaving()
		game.sound(Sounds.DOOR_CLOSE)
	_shut()


func _shut() -> void:
	visible = false
	room.stop()
	game.show_world(true)
	if not _framed_before:
		game.set_frame(false)
	game.player.frozen = false
	game.restore_mouse()


## Escape and the Exit button: from someone's topics back to the room, or out.
func back() -> void:
	if not visible:
		return
	game.sound(Sounds.CLICK)
	if way.is_empty() and chosen >= 0 and people().size() > 1:
		chosen = -1
		npc_id = 0
		_said = ""
		room.restart()
		_lay()
	else:
		close()


## The answer to "Enter ...?": through the doorway, or stay.
func answer(yes: bool) -> void:
	if not asking():
		return
	if not yes:
		back()
		return
	game.sound(Sounds.CLICK)
	var o := way
	if o.is_empty():                # the way on from inside a building
		var target: String = house().get("way", "")
		_shut()
		if game.world.maps.has(target):
			game.enter.call_deferred(target, {})
		else:
			game.say("%s is not part of this build." % target)
		return
	var after := then
	_shut()
	if o.has("travel"):             # on foot to the map beside
		game.walk_on(o)
		return
	game.go(o, after)


## True while the board shows a question with Yes and Cancel.
func asking() -> bool:
	if not visible:
		return false
	return not way.is_empty() or (chosen >= 0 and people()[chosen].kind == "way")


# ---- who is there ----------------------------------------------------------------------------

func house() -> Dictionary:
	return game.world.houses.get(str(house_id), {})


## NPC numbers of the people in the open building, after any moves made by the script.
func residents() -> Array:
	var out: Array = []
	if house_id <= 0:
		return out
	for id in game.world.npcs:
		if game.npc_house.get(int(id), int(game.world.npcs[id].house)) == house_id:
			out.append(int(id))
	out.sort()
	return out


## Whoever has a portrait on the board, in the game's order: the keeper, the people who
## live here, and the way on if the building has one and the quest bit that guards it is set
## (0x43c17d; a number below 0 is no bit but a place).  At most six.
func people() -> Array:
	var out: Array = []
	if house_id <= 0 or not way.is_empty():
		return out
	var h := house()
	if int(h.get("keeper", 0)) != 0:
		out.append({kind = "keeper", npc = 0, name = h.owner, label = h.title, face = "npc%03d" % int(h.keeper)})
	for npc in residents():
		var n: Dictionary = game.world.npcs[str(npc)]
		out.append({kind = "npc", npc = npc, name = n.name, label = n.name, face = "npc%03d" % int(n.get("pic", 0))})
	var bit := int(h.get("way_bit", 0))
	if int(h.get("way_pic", 0)) != 0 and (bit <= 0 or game.qbits.has(bit)):
		var to: String = game.world.maps.get(h.way, h.way)
		out.append({kind = "way", npc = 0, name = to, label = to, face = WAYS[int(h.way_pic)]})
	return out.slice(0, 6)


## Turn to one of the people on the board.
func choose(index: int) -> void:
	var all := people()
	if index < 0 or index >= all.size():
		return
	chosen = index
	npc_id = all[index].npc
	_said = ""
	room.restart()
	_lay()
	if all[index].kind == "keeper" and lines.is_empty():
		var h := house()
		if NO_SERVICE.has(h.kind):
			game.say("%s is not implemented yet." % NO_SERVICE[h.kind])
		elif String(h.kind).contains("Guild"):
			game.say("Joining, learning skills and buying spells is not implemented yet.")


## Turn to the person with this NPC number; 0: back to the room.
func talk(npc: int) -> void:
	var all := people()
	for i in all.size():
		if npc != 0 and all[i].npc == npc:
			choose(i)
			return
	chosen = -1
	npc_id = npc
	_said = ""
	_lay()


## Choose the topic in slot `index` (0-2) of the person being talked to.
func ask(index: int) -> void:
	var event: int = game.topics_of(npc_id)[index]
	_said = ""
	room.restart()
	game.events.run_dialogue(event)
	if visible:
		_lay()


## A coach's or ship's route: the party travels (game.ride).
func take(route: Dictionary) -> void:
	close(false)
	game.ride(route)


## The keeper of the open stable agrees to Lady Fleise's price (0x49d575), and says so: the board goes
## back to the keeper's coaches, with what was said still on the strip.  The last of the nine keepers
## to agree does it for her.
func fix_prices() -> void:
	game.qbits[PRICES_AGREED + house_id] = ""
	if PRICES_AGREED_ALL.all(func(bit: int) -> bool: return game.qbits.has(bit)):
		game.qbits[PRICES_FIXED] = ""
	_said = game.world.get("price_fixing", "")
	room.restart()
	_lay()


## Lay the board out again: the routes of a coach or ship after Shift+C.
func refresh() -> void:
	if visible:
		_lay()


func say(line: String) -> void:
	_said = line if _said == "" else _said + "\n" + line


func text() -> String:
	return _said


# ---- what can be chosen ------------------------------------------------------------------------

## Work out the lines on the board and where they stand.
func _lay() -> void:
	lines.clear()
	var top := LINES.position.y
	if way.is_empty() and chosen >= 0:
		# The one talked to has left: a topic moved them away (MoveNPC, Winston Schezar).
		var here := people()
		if chosen >= here.size() or (here[chosen].kind == "npc" and here[chosen].npc != npc_id):
			chosen = -1
	if way.is_empty() and chosen >= 0:
		var who: Dictionary = people()[chosen]
		var h := house()
		if who.kind == "npc":
			var topics: Array = game.topics_of(who.npc)
			for i in topics.size():
				if topics[i] > 0:
					lines.append({text = game.world.topics.get(str(topics[i]), "Topic %d" % topics[i]), act = ask.bind(i)})
		elif who.kind == "keeper":
			var kind := int(h.get("type", 0))
			for word in SHOP.get(kind, []):
				lines.append({text = _texts.get(word, word), act = _no_service})
			if kind == 4:
				top -= 8.0      # the general store's two lines stand a little higher (0x4a175d)
			# Only the routes that leave today (0x49d150); with none, the game's line instead (0x49d4b1).
			for r in h.routes:
				if not game.runs_today(r):
					continue
				var place: String = r.get("name", game.world.maps.get(r.map, r.map))
				var line: String = String(_texts.get("days", "%d days to %s")) % [int(r.get("days", 0)), place]
				lines.append({text = line, act = take.bind(r) if r.built else _not_built.bind(place), off = not r.built})
			# The prices stand below them, and alone where no route leaves: the topic asks for no day.
			if kind == STABLE and game.qbits.has(PRICES_QUEST) and not game.qbits.has(PRICES_AGREED + house_id):
				lines.append({text = game.world.topics.get(PRICES_TOPIC, "Price Fixing"), act = fix_prices})
			if lines.is_empty() and not h.routes.is_empty():
				lines.append({text = _texts.get("another_day", "Sorry, come back another day"), act = Callable()})
	if lines.is_empty() or _arrus == null:
		return
	# The game's spacing (0x497705): the lines share what is left of 174 rows, no more
	# than 32 apart, and the block stands in the middle.
	var tall := 0
	for l in lines:
		l.rows = _arrus.wrap(l.text, LINES.size.x)
		tall += int(l.rows.size() * _arrus.step())
	var n := lines.size()
	var gap := mini(maxi((int(LINES.size.y) - tall) / n, 0), 32)
	var y := (int(LINES.size.y) - n * gap - tall) / 2 - gap / 2 + int(top)
	for l in lines:
		y += gap
		var high := int(l.rows.size() * _arrus.step())
		l.box = Rect2(LINE_BOX.x, y, LINE_BOX.y, high)
		y += high - 1


func _no_service() -> void:
	game.say("%s is not implemented yet." % NO_SERVICE.get(house().kind, "This"))


func _not_built(place: String) -> void:
	game.say("%s is not part of this build." % place)


# ---- sound ---------------------------------------------------------------------------------------

func _heard() -> bool:
	return game.sounds != null and not game.sounds.silent


## What the people of a building say: 30000 + 100 * the room's voice number + which
## (1: the greeting).  Rooms with voice number 0 are silent.
func _voice(which: int) -> void:
	var number := int(house().get("voice", 0))
	if number != 0 and game.sounds != null and game.sounds.has(30000 + 100 * number + which):
		game.sound(30000 + 100 * number + which)


## On the way out (0x496310): a shop sees a rich party off, a temple everyone.  The lines
## for customers who bought something are never due here: the viewer has no trade.
func _voice_leaving() -> void:
	var kind := int(house().get("type", 0))
	if kind == 23 or (kind in [1, 2, 4] and int(game.party.get("Gold", 0)) > 10000):
		_voice(3)


# ---- the mouse and the keys ----------------------------------------------------------------------

## Where the layout of the game's screen puts a window position: the board has moved out
## with the right-hand panel on a wide screen, and the room has grown.
func screen_point(at: Vector2) -> Vector2:
	var p := (at - origin) / unit
	if p.x >= VIEW.end.x + wide:
		p.x -= wide
	elif p.x > VIEW.end.x - 1.0:
		p.x = VIEW.end.x - 1.0
	return p


## What is at a point of the game's screen: "" or the name `hover` uses.
func thing_at(p: Vector2) -> String:
	if asking():
		if YES.has_point(p) or VIEW.has_point(p) or Rect2(FACES[1][0], FACE).has_point(p):
			return "yes"
		return "no" if NO.has_point(p) else ""
	if EXIT.has_point(p):
		return "exit"
	if house_id > 0 and chosen < 0:
		var all := people()
		for i in all.size():
			if Rect2(FACES[all.size()][i], FACE).has_point(p):
				return "face:%d" % i
	for i in lines.size():
		if lines[i].box.has_point(p) and lines[i].act.is_valid():     # a line that is only said is not chosen
			return "line:%d" % i
	return ""


## A click at a point of the game's screen.  True if something was there.
func press(p: Vector2) -> bool:
	var thing := thing_at(p)
	match thing.get_slice(":", 0):
		"yes":
			answer(true)
		"no":
			answer(false)
		"exit":
			back()
		"face":
			choose(int(thing.get_slice(":", 1)))
		"line":
			lines[int(thing.get_slice(":", 1))].act.call()
		_:
			return false
	return true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press(screen_point(event.position))
		accept_event()


## Escape, and Y and N where the board asks.  True if the key was used.
func key(event: InputEventKey) -> bool:
	match event.physical_keycode:
		KEY_ESCAPE:
			back()
		KEY_C:
			if not event.shift_pressed:
				return false
			game.toggle_any_day()
		KEY_Y, KEY_ENTER, KEY_KP_ENTER:
			if not asking():
				return false
			answer(true)
		KEY_N:
			if not asking():
				return false
			answer(false)
		_:
			return false
	return true


## The line for the status bar: what the mouse is on, in the game's words.
func hint() -> String:
	var all := people()
	match hover.get_slice(":", 0):
		"exit":
			return _texts.get("end" if chosen >= 0 and all.size() > 1 else "exit", "")
		"face":
			var who: Dictionary = all[int(hover.get_slice(":", 1))]
			return String(_texts.get("enter" if who.kind == "way" else "converse", "%s")) % who.name
		"no":
			return _texts.get("cancel", "")
	if asking():
		return _way_hint()
	return ""


## "Enter Goblinwatch", "Leave New Sorpigal": what the question is about.
func _way_hint() -> String:
	if way.is_empty():
		return String(_texts.get("enter", "%s")) % people()[chosen].name
	if house_id != 0:
		return String(_texts.get("enter", "%s")) % _way_name()
	return String(_texts.get("leave", "%s")) % game.level.info.title


func _way_name() -> String:
	return game.world.maps.get(way.get("map", ""), way.get("name", ""))


# ---- drawing ---------------------------------------------------------------------------------------

## Take the layout of the screen frame, or without one fit the game's screen into the window.
func fit() -> void:
	if game.overlay != null and game.framed:
		unit = game.overlay.unit
		origin = game.overlay.origin
		wide = game.overlay.wide
	else:
		var window := get_viewport_rect().size
		unit = minf(window.x / SCREEN.x, window.y / SCREEN.y)
		origin = ((window - SCREEN * unit) / 2.0).floor()
		wide = 0.0
	room.position = (origin + VIEW.position * unit).floor()
	room.size = ((VIEW.size + Vector2(wide, 0.0)) * unit).ceil()
	if room.wide != wide:
		room.wide = wide
		room.queue_redraw()
	game.show_world(not room.visible)       # behind a room's picture the world need not be drawn


func _process(_delta: float) -> void:
	if not visible:
		return
	fit()
	hover = thing_at(screen_point(_mouse)) if _mouse.x >= 0.0 and not game.testing else ""
	queue_redraw()


## The spoken text as the strip shows it: its lines and their font.  The game takes the
## smaller font when the larger would not leave the strip inside the opening.
func strip() -> Dictionary:
	if _said == "" or _arrus == null:
		return {}
	for font in [_arrus, _create]:
		var rows: PackedStringArray = font.wrap(_said, STRIP_ROOM + wide)
		var tall: float = rows.size() * font.step() + STRIP_RISE
		if VIEW.end.y - tall >= VIEW.position.y or font == _create:
			return {rows = rows, font = font, tall = minf(tall, VIEW.size.y)}
	return {}


func _draw() -> void:
	if game == null or _arrus == null:
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	var east := Vector2(wide, 0.0)
	var h := house()
	var all := people()
	var board := "evpan%03d" % int(h.get("panel", PANEL_PLAIN))
	_put(_picture(DIR, board if ResourceLoader.exists(DIR + board + ".png") else "evpan%03d" % PANEL_PLAIN), PANEL + east)
	# ---- the name at the top
	if not way.is_empty():
		var named := _way_name() if house_id != 0 or way.has("travel") else String(game.level.info.title)
		_create.draw_centred(self, _create.wrap(named, WAY_NAME.size.x), WAY_NAME.position.x + wide, WAY_NAME.size.x, WAY_NAME.position.y)
	elif chosen >= 0 and all[chosen].kind == "way":
		_create.draw_centred(self, _create.wrap(all[chosen].name, WAY_NAME.size.x), WAY_NAME.position.x + wide, WAY_NAME.size.x, WAY_NAME.position.y)
	else:
		var title: String = h.name if h.name != "" else h.kind
		_create.draw_centred(self, _create.wrap(title, NAME.size.x), NAME.position.x + wide, NAME.size.x, NAME.position.y)
	# ---- what is said
	var said := strip()
	if not said.is_empty():
		var top: float = VIEW.end.y - said.tall
		_run(_pic.leather, said.tall, Vector2(VIEW.position.x, top))
		_run(_pic.endcap, _pic.endcap.get_height() / _k, Vector2(VIEW.position.x, top - 5.0))
		for i in said.rows.size():
			said.font.draw(self, said.rows[i], Vector2(STRIP_TEXT, top + 2.0 + i * said.font.step()), Color.WHITE, i == 0)
	# ---- the portraits and the lines under them
	if not way.is_empty():
		var pic: String = WAYS[clampi(int(way.get("icon", 0)), 0, WAYS.size() - 1)]
		if pic != "":
			_put(_picture(DIR, pic), FACES[1][0] + east)
	elif chosen >= 0:
		var who: Dictionary = all[chosen]
		_put(_picture(DIR if who.kind == "way" else FACE_DIR, who.face), FACES[1][0] + east)
		if who.kind != "way":
			var role: String = h.title if who.kind == "keeper" else game.world.npcs[str(who.npc)].get("job", "")
			var line: String = String(_texts.get("the", "%s the %s")) % [who.name, role] if role != "" else who.name
			_create.draw_centred(self, _create.wrap(line, LABEL.size.x), LABEL.position.x + wide, LABEL.size.x, LABEL.position.y, BLUE)
	else:
		for i in all.size():
			_put(_picture(DIR if all[i].kind == "way" else FACE_DIR, all[i].face), FACES[all.size()][i] + east)
			if all.size() < 4:
				_create.draw_centred(self, _create.wrap(all[i].label, LABEL.size.x), LABEL.position.x + wide, LABEL.size.x,
					LABEL.position.y + LABEL_STEP * i, BLUE)
	# ---- topics, or the question
	for i in lines.size():
		var l: Dictionary = lines[i]
		var tint := GOLD if hover == "line:%d" % i else (Color(0.62, 0.62, 0.62) if l.get("off", false) else Color.WHITE)
		_arrus.draw_centred(self, l.rows, LINES.position.x + wide, LINES.size.x, l.box.position.y, tint)
	if asking():
		var rows: PackedStringArray = _create.wrap(_question(), ASK.size.x)
		var tall: float = rows.size() * _create.step()
		_create.draw_centred(self, rows, ASK.position.x + wide, ASK.size.x, floorf((ASK.size.y - tall) / 2.0) + ASK.position.y)
		_put(_pic.buttyes1, YES.position + east)
		_put(_pic.buttesc1, NO.position + east)
	else:
		_put(_pic.buttesc1, EXIT.position + east)
	if room.visible:
		_put(_pic.border5, CORNERS[0])
		_put(_pic.border6, CORNERS[1] + east)


## What the board asks: the game's description of the place behind a building's doorway,
## "Do you wish to leave ...?" on a way through none, "Enter ..." for the way on from a room,
## and on foot to the map beside "It will take 5 days to travel to Misty Islands." with the
## question under it (0x43a79a).
func _question() -> String:
	if way.is_empty():
		return String(_texts.get("enter", "%s")) % people()[chosen].name
	if house_id != 0:
		return house().get("text", "")
	if way.has("travel"):
		return String(_texts.get("travel", "%d %s")) % [int(way.travel), _way_name()] + "\n \n" \
			+ String(_texts.get("leave_map", "%s")) % game.level.info.title
	return String(_texts.get("leave_ask", "%s")) % game.level.info.title


func _picture(dir: String, name: String) -> Texture2D:
	var path := dir + name + ".png"
	if not _loaded.has(path):
		_loaded[path] = load(path) if ResourceLoader.exists(path) else null
	return _loaded[path]


func _put(tex: Texture2D, at: Vector2) -> void:
	if tex != null:
		draw_texture_rect(tex, Rect2(at, tex.get_size() / _k), false)


## The top `tall` rows of a 460 wide picture across the whole opening: on a wide screen
## it is laid end to end, every other piece mirrored so the joins do not show.
func _run(tex: Texture2D, tall: float, at: Vector2) -> void:
	var left := VIEW.size.x + wide
	var x := at.x
	var mirrored := false
	while left > 0.0:
		var w := minf(left, VIEW.size.x)
		if mirrored:        # a negative width draws the part the other way round
			draw_texture_rect_region(tex, Rect2(x, at.y, -w, tall), Rect2((VIEW.size.x - w) * _k, 0.0, w * _k, tall * _k))
		else:
			draw_texture_rect_region(tex, Rect2(x, at.y, w, tall), Rect2(0.0, 0.0, w * _k, tall * _k))
		x += w
		left -= w
		mirrored = not mirrored
