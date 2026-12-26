extends Control
## The game's Rest screen (docs/FORMATS.md, "Resting and waiting"), opened by R and by the
## frame's tent where the party may rest (main.gd, open_rest), and drawn where MM6.exe draws
## it (0x41d920): in the frame's opening, over a world and a clock that stand still.  It
## shows the time, the date, the landscape of the hour, the turning hourglass and the food
## a rest takes on the ground under the party.  Rest & Heal eats that food, heals the
## living at once (party.gd, rest_and_heal), puts every member to sleep and closes the
## screen eight hours later, when they wake; the three waits move the clock on without
## healing and leave the screen open.  The time
## passes six minutes a drawn frame, as in the game (0x41d330), each step through
## pass_time, so the clock on the screen runs.  Exit and Esc close it, passing what is left
## of a rest or a wait at once.  The pictures, the words, the keys and the places are the
## game's own (res://assets/ui/rest, made by tools/build_godot.py).
##
## An encounter may break a rest as it starts (_encounter): the screen closes on a group of
## the map's creatures near the party, with one member awake.
##
## Not the game's: hired people do not lower the food; indoors an encounter comes in where
## the party could see it (level.gd, _encounter_place); a refusal has no word from the
## active member (speech 13), and opening the screen does not stop the sounds (0x48fb40); a
## pressed button shows for PRESSED seconds, not for one frame.  On a wide screen the marble
## is in the middle of the opening, black beside it, as a building's room is without its
## wide picture.

const Sounds := preload("res://sounds.gd")
const GameFont := preload("res://font.gd")
const DIR := "res://assets/ui/rest/"
const CORNER_DIR := "res://assets/ui/house/"
const SCREEN := Vector2(640.0, 480.0)
const VIEW := Rect2(8.0, 8.0, 460.0, 344.0)         # "restmain" fills the frame's opening
const CORNERS := [Vector2(7.0, 8.0), Vector2(461.0, 8.0)]     # border5, border6: the opening's upper corners, drawn again
const LANDSCAPE := Vector2(16.0, 26.0)              # terra000-239, 444 x 108: the hour x 10 + the minutes / 6
const HOURGLASS := Vector2(271.0, 164.0)            # hglas000-119, a picture a drawn frame
const TENT := Vector2(525.0, 399.0)                 # the frame's tent, pressed (buttcamp), on its right-hand panel
# The buttons as 0x41d560 makes them: the box clicked, the game's key, the picture that
# shows while it is pressed, and the words written on it (rest.json).
const BUTTONS := {
	rest = {box = Rect2(27.0, 161.0, 225.0, 37.0), key = KEY_R, pic = "restb4", text = ""},
	dawn = {box = Rect2(64.0, 243.0, 154.0, 27.0), key = KEY_D, pic = "restb1", text = "dawn"},
	hour = {box = Rect2(64.0, 275.0, 154.0, 27.0), key = KEY_H, pic = "restb2", text = "hour"},
	five = {box = Rect2(64.0, 307.0, 154.0, 27.0), key = KEY_M, pic = "restb3", text = "five"},
	exit = {box = Rect2(283.0, 308.0, 154.0, 37.0), key = KEY_NONE, pic = "restexit", text = "exit"},
}
const HEAL := Rect2(27.0, 161.0, 171.0, 37.0)       # "Rest & Heal 8 Hours", in the middle of the rest button left of its food
const FOOD_END := Vector2(247.0, 170.0)             # the food it takes, ending at x 247 ("\r392": 639 - 392)
const WITHOUT := Rect2(48.0, 210.0, 185.0, 22.0)    # "Wait without healing", over the waits
const TIME_AT := Vector2(368.0, 168.0)
const DATE_AT := [Vector2(350.0, 190.0), Vector2(350.0, 222.0), Vector2(350.0, 254.0)]     # Day, Month, Year
const DATE_END := 449.0                             # where their numbers end ("\r190": 639 - 190)
enum { NONE, WAITING, RESTING }     # nothing going on; a wait: the clock runs, nobody heals; a rest:
#                                     the party was healed at its start, the screen closes at its end
const STEP := 6.0           # minutes a drawn frame (0x41d330)
const REST_MINUTES := 480.0
const HOUR_MINUTES := 60.0
const GO_BACK := 240.0      # more minutes than this at once send the map's creatures back (0x487986)
const FIVE_MINUTES := 5.0
const DAWN := 5             # the hour Wait until Dawn waits for (0x488bd0)
const HOURGLASS_FIRST := 11         # its picture when the screen opens (the byte 0x4bd148, set at 0x41d560)
const HOURGLASS_PICTURES := 120
const FOOD_ELSEWHERE := 2   # the food a rest takes indoors, and outdoors on anything but the ground (0x47c160)
const HOSTILE_INSIDE := 2560.0      # how near a hostile creature keeps the party from resting, in game
const HOSTILE_OUTSIDE := 5120.0     # units, indoors and outdoors (0x42a680)
const SAY := 2.0            # seconds the game shows a refusal or an encounter in the status bar (0x442bd0, edx 2)
const ENCOUNTER_MINUTES := 60       # an encounter comes this long after the party lay down ...
const ENCOUNTER_LATER := 6          # ... and up to one less than this many minutes later (0x42c7af)
const PRESSED := 0.1        # seconds a pressed button shows

var game: Node
var texts := {}             # rest.json: the words of the screen and of its refusals (global.txt)
var unit := 1.0             # window pixels per pixel of the game's screen
var origin := Vector2.ZERO  # where the screen starts in the window: the marble's place less (8, 8)
var wide := 0.0             # how much wider than 460 the opening is; the marble is in its middle
var state := NONE
var minutes_left := 0.0     # of the rest or the wait going on
var food := FOOD_ELSEWHERE  # what a rest takes here, as the screen opened
var hourglass := HOURGLASS_FIRST    # its picture now
var pressed := ""           # the button that shows pressed: one of BUTTONS, or "tent"
var rng := RandomNumberGenerator.new()      # the dice of an encounter; a check may seed them

var _pressed_time := 0.0
var _pic := {}
var _terra: Texture2D       # the landscape shown, and its number
var _terra_shown := -1
var _glass := {}            # the hourglass's pictures, loaded as they come round
var _font: RefCounted
var _k := 4.0               # how much the build enlarged the pictures
var _framed_before := false


## False for assets built before the Rest screen was part of the build.
static func available() -> bool:
	return FileAccess.file_exists(DIR + "rest.json") and ResourceLoader.exists(DIR + "restmain.png") \
		and ResourceLoader.exists(DIR + "terra/terra000.png") and GameFont.available("create")


func setup(g: Node) -> void:
	game = g
	rng.randomize()
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not available():
		return
	for n in ["restmain", "restb1", "restb2", "restb3", "restb4", "restexit", "buttcamp"]:
		_pic[n] = load(DIR + n + ".png")
	for n in ["border5", "border6"]:
		if ResourceLoader.exists(CORNER_DIR + n + ".png"):
			_pic[n] = load(CORNER_DIR + n + ".png")
	_k = _pic.restmain.get_width() / VIEW.size.x
	_font = GameFont.new("create", _k)
	texts = JSON.parse_string(FileAccess.get_file_as_string(DIR + "rest.json")).texts


# ---- opening and closing ---------------------------------------------------------------------

## Open the screen (0x41d560): the frame's tent shows pressed with its click, the hourglass
## starts at its twelfth picture, and the food a rest takes here is worked out.
func open() -> void:
	if visible or _font == null:
		return
	state = NONE
	minutes_left = 0.0
	food = food_needed()
	hourglass = HOURGLASS_FIRST
	visible = true
	game.hold_world(true)
	_framed_before = game.framed
	if not game.framed:             # the screen is drawn into the game's screen frame
		game.set_frame(true)
	game.clear_message()
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	fit()
	_press("tent")
	game.sound(Sounds.CLICK)


## Exit and Esc (0xa7, then 0x71 at 0x42bb84): what is left of a rest or a wait passes at
## once and everyone wakes, and the world goes on; if it is more than four hours, the map's
## creatures are back where they started (0x487980).  Nicolai may be gone, whether or not the
## party rested (0x42bc4b).
func close() -> void:
	if not visible:
		return
	if state != NONE:
		if minutes_left > 0.0:
			game.pass_time(minutes_left)
		if minutes_left > GO_BACK:
			game.level.herd.send_back()
		game.team.wake()
	state = NONE
	minutes_left = 0.0
	visible = false
	pressed = ""
	_terra = null
	_terra_shown = -1
	_glass.clear()
	game.nicolai_may_leave = true
	game.hold_world(false)
	game.show_world(true)
	if not _framed_before:
		game.set_frame(false)
	game.restore_mouse()


# ---- the buttons -----------------------------------------------------------------------------

## Button `name` of BUTTONS is pressed, by a click or by its key.
func choose(name: String) -> void:
	match name:
		"rest":
			rest()
		"dawn":
			wait("dawn", hours_to_dawn(game.hour()) * HOUR_MINUTES - game.minute())
		"hour":
			wait("hour", HOUR_MINUTES)
		"five":
			wait("five", FIVE_MINUTES)
		"exit":
			_press("exit")
			close()


## Rest & Heal 8 Hours (0x42c67d): everyone falls asleep, and unless an encounter breaks the
## rest the food is eaten, every member who is not dead is healed to full hit points and
## spell points, everyone is asleep again, and the screen closes eight hours later.  Refused
## while a rest or a wait is going on, and without the food.
func rest() -> void:
	_press("rest")
	if state != NONE:
		_refuse(texts.already)
	elif int(game.party.get("Food", 0)) < food:
		_refuse(texts.food)
	else:
		game.team.fall_asleep(game.time)
		if _encounter():
			return
		game.party.Food = int(game.party.Food) - food
		state = RESTING
		minutes_left = REST_MINUTES
		game.team.rest_and_heal()
		game.team.fall_asleep(game.time)


## The map's chance of an encounter is rolled (0x42c6d9), and which of its three groups
## comes.  True if it breaks the rest: the group is there, one member, any of the four,
## wakes, an hour and up to five minutes pass, and the screen closes.  Nothing is eaten and
## nobody is healed.  No rest is going on as it closes (0x42c7d4 clears the state), so the
## others sleep on, until a blow wakes them or nobody else can act.
func _encounter() -> bool:
	var odds: Dictionary = game.level.info.get("rest_encounter", {})
	if odds.is_empty() or _roll() > int(odds.chance):
		return false
	var which := _roll()
	var slot := 1 if which <= int(odds.slots[0]) else 2 if which <= int(odds.slots[0]) + int(odds.slots[1]) else 3
	if not game.level.encounter(slot, game.player.global_position, rng):
		return false
	game.team.end(rng.randi() % game.team.members.size() + 1, game.team.ASLEEP)
	game.pass_time(ENCOUNTER_MINUTES + rng.randi() % ENCOUNTER_LATER)
	close()
	game.say(texts.encounter, SAY)
	game.sound(Sounds.ENCOUNTER)
	return true


## 1-100.
func _roll() -> int:
	return rng.randi() % 100 + 1


## Wait 5 Minutes, Wait 1 Hour, Wait until Dawn (0x42c507, 0x42c565, 0x42c8d2): the clock
## runs `minutes` on without healing, and the screen stays open.  A new wait takes the
## place of one going on; a rest refuses it.
func wait(button: String, minutes: float) -> void:
	if state == RESTING:
		_refuse(texts.already)
		return
	_press(button)
	game.sound(Sounds.CLICK)
	state = WAITING
	minutes_left = minutes


## Whole hours from `hour` to the next dawn at 5 (0x488bd0): from 5 itself, a day.
static func hours_to_dawn(hour: int) -> int:
	var h := hour % 24
	return DAWN - h if h < DAWN else DAWN + 24 - h


func _refuse(text: String) -> void:
	game.say(text, SAY)
	game.sound(Sounds.ERROR)


func _press(button: String) -> void:
	pressed = button
	_pressed_time = PRESSED
	queue_redraw()


# ---- the time going by -----------------------------------------------------------------------

## A drawn frame: the hourglass turns, and a rest or a wait goes on by a step.
func _process(delta: float) -> void:
	if not visible:
		return
	fit()
	hourglass = (hourglass + 1) % HOURGLASS_PICTURES
	if _pressed_time > 0.0:
		_pressed_time -= delta
		if _pressed_time <= 0.0:
			pressed = ""
	if state != NONE:
		_step()
	queue_redraw()


## A step of a rest or a wait (0x41d330): six minutes pass, or what is left of them; once
## nothing is left it is over, everyone wakes, and a rest closes the screen.
func _step() -> void:
	if minutes_left >= STEP:
		minutes_left -= STEP
		game.pass_time(STEP)
		return
	game.team.wake()
	if minutes_left > 0.0:
		game.pass_time(minutes_left)
		minutes_left = 0.0
	var was := state
	state = NONE
	if was == RESTING:
		close()


# ---- what it shows ---------------------------------------------------------------------------

## How near a hostile creature keeps the screen from opening where the party is, in game
## units (0x42a680): HOSTILE_INSIDE indoors, HOSTILE_OUTSIDE outdoors.
func hostile_reach() -> float:
	return HOSTILE_INSIDE if game.level.inside else HOSTILE_OUTSIDE


## The food a rest takes where the party stands (0x47c160): outdoors on the map's ground,
## what the kind of ground there asks (the map's "rest_food"); anywhere else 2.
func food_needed() -> int:
	var level: Node = game.level
	var at: Vector3 = game.player.global_position
	if level.inside or not level.info.has("rest_food") or not level.on_terrain(at):
		return FOOD_ELSEWHERE
	var square: int = level.square(at)
	return FOOD_ELSEWHERE if square < 0 else level.info.rest_food.unicode_at(square) - 48


## The landscape of the time of day: terra000-239, one for each six minutes.
func landscape() -> int:
	return game.hour() * 10 + game.minute() / 6


## What the screen writes, as the game writes it: the time of day, the day of the month,
## the month and the year, and the food a rest takes.
func shown() -> Dictionary:
	return {time = game.time_of_day(), day = str(game.day_of_month() + 1), month = str(game.month() + 1),
		year = str(game.year()), food = str(food)}


# ---- the mouse and the keys ------------------------------------------------------------------

## The point of the game's screen under a window position.
func screen_point(at: Vector2) -> Vector2:
	return (at - origin) / unit


## The window position of a point of the game's screen: the reverse of screen_point().
func window_point(p: Vector2) -> Vector2:
	return origin + p * unit


## The button at a point of the game's screen, or "".  A box of w pixels from x takes x to
## x + w - 1, as the game's do.
func thing_at(p: Vector2) -> String:
	for name in BUTTONS:
		if BUTTONS[name].box.has_point(p):
			return name
	return ""


## A click at a point of the game's screen.  True if a button was there.
func press(p: Vector2) -> bool:
	var thing := thing_at(p)
	if thing == "":
		return false
	choose(thing)
	return true


## Every click goes to the screen while it is open: the frame's own buttons are not pressed.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press(screen_point(event.position))
		accept_event()


## The buttons' keys (R, D, H, M) and Esc, which closes the screen.  True if the key was used.
func key(event: InputEventKey) -> bool:
	if event.physical_keycode == KEY_ESCAPE:
		close()
		return true
	for name in BUTTONS:
		if BUTTONS[name].key != KEY_NONE and BUTTONS[name].key == event.physical_keycode:
			choose(name)
			return true
	return false


# ---- drawing -----------------------------------------------------------------------------------

## Take the layout of the screen frame: the marble in the middle of its opening.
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
	game.show_world(false)          # the world is not seen beside the marble
	queue_redraw()


## In the game's order (0x41d920): the marble, the opening's corners, the landscape, the
## hourglass, the words; then, as the game's windows of pressed buttons do, a pressed
## button and the frame's tent.
func _draw() -> void:
	if game == null or _font == null or not visible:
		return
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	_put("restmain", VIEW.position)
	# The corners are the opening's: at its ends, beyond the marble where the opening is wider.
	var frame := origin - Vector2(wide / 2.0 * unit, 0.0).floor()
	draw_set_transform(frame, 0.0, Vector2(unit, unit))
	_put("border5", CORNERS[0])
	_put("border6", CORNERS[1] + Vector2(wide, 0.0))
	draw_set_transform(origin, 0.0, Vector2(unit, unit))
	var shown_now := landscape()
	if shown_now != _terra_shown:
		_terra_shown = shown_now
		_terra = load(DIR + "terra/terra%03d.png" % shown_now)
	if _terra != null:
		draw_texture_rect(_terra, Rect2(LANDSCAPE, _terra.get_size()), false)
	if not _glass.has(hourglass):
		_glass[hourglass] = load(DIR + "hglas/hglas%03d.png" % hourglass)
	var glass: Texture2D = _glass[hourglass]
	if glass != null:
		draw_texture_rect(glass, Rect2(HOURGLASS, glass.get_size() / _k), false)
	var words := shown()
	_centred(texts.heal, HEAL)
	_right(words.food, FOOD_END)
	for name in BUTTONS:
		if BUTTONS[name].text != "":
			_centred(texts[BUTTONS[name].text], BUTTONS[name].box)
	_centred(texts.without, WITHOUT)
	_font.draw(self, words.time, TIME_AT)
	var names := ["day", "month", "year"]
	for i in names.size():
		_font.draw(self, texts[names[i]], DATE_AT[i])
		_right(words[names[i]], Vector2(DATE_END, DATE_AT[i].y))
	if pressed in BUTTONS:
		_put(BUTTONS[pressed].pic, BUTTONS[pressed].box.position)
	elif pressed == "tent" and game.framed:
		draw_set_transform(frame, 0.0, Vector2(unit, unit))
		_put("buttcamp", TENT + Vector2(wide, 0.0))


## Words in the middle of a box, across and down, as 0x41d920 puts them.
func _centred(s: String, box: Rect2) -> void:
	_font.draw_centred(self, PackedStringArray([s]), box.position.x, box.size.x,
		box.position.y + floorf((box.size.y - _font.height) / 2.0))


## Words ending at x `end.x`, as the game's "\r" in a line puts them.
func _right(s: String, end: Vector2) -> void:
	_font.draw(self, s, Vector2(end.x - _font.width(s), end.y))


func _put(n: String, at: Vector2) -> void:
	var tex: Texture2D = _pic.get(n)
	if tex != null:
		draw_texture_rect(tex, Rect2(at, tex.get_size() / _k), false)
