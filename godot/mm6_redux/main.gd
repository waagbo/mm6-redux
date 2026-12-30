extends Node3D
## Walk-through of maps converted from the user's own copy of the game.
## Holds what outlives a single map: the player, quest bits, each visited map's
## saved state, and the on-screen text.  All content comes from res://assets,
## which tools/build_godot.py fills from the extracted game files.

const Player := preload("res://player.gd")
const Level := preload("res://level.gd")
const Events := preload("res://events.gd")
const SelfTest := preload("res://selftest.gd")
const House := preload("res://house.gd")
const Overlay := preload("res://overlay.gd")
const Menu := preload("res://menu.gd")
const Book := preload("res://book.gd")
const Rest := preload("res://rest.gd")
const Calendar := preload("res://calendar.gd")
const Daylight := preload("res://daylight.gd")
const Spellbook := preload("res://spellbook.gd")
const Spells := preload("res://spells.gd")
const Maps := preload("res://maps.gd")
const Party := preload("res://party.gd")
const Combat := preload("res://combat.gd")
const Info := preload("res://info.gd")
const ActiveBox := preload("res://active_box.gd")
const Sounds := preload("res://sounds.gd")
const Red := preload("res://shaders/red.gdshader")
const REACH := 5.0          # how far the player can use things, in metres
const SEEN := 200.0         # how far a right click finds a creature: anything in view, in the game
const MUSIC_DB := -6.0      # the tracks are loud as they come
const NEW_PARTY := {Gold = 200, Food = 7}
## The game's clock (docs/FORMATS.md, "Travel by coach and ship"): a new game starts at
## 9:00 on day 0, a Monday, the first of January 1165; months have 28 days.  Time runs
## 30 times as fast as in the room: half a game minute a second.
const START_TIME := 9 * 60.0
const CLOCK_RATE := 0.5
const DAY := 1440.0
const HALF_MINUTE := 0.5     # the timers are looked at when this much has gone by (128 ticks, 0x43e8cf)
const COUNT_HOUR := 3       # the hour from which a day counts as one without a rest (0x4881c4)
const NICOLAI := 13         # Prince Nicolai, who slips away from the party (_look_for_nicolai(); his flag: 0x6af23c),
const NICOLAI_QBIT := 90    # the quest bit it has once it has sneaked him out of the castle (0x410818),
const NICOLAI_EVENT := 20   # and the event of the dialogue script that takes him from it (0x41083d)
const YEAR := 336           # days: twelve months of 28
## Travel on foot (docs/FORMATS.md, "Travel on foot"): the outdoor maps are the squares of
## a grid, columns A to E from west to east and rows 1 to 3 from north to south (outa1 ...
## oute3).  Past BORDER game units from a map's middle, east, west, north or south, the
## game asks to walk on to the map beside it (0x45c560).  That takes WALK_DAYS days
## (0x43a732; hired guides, trackers and pathfinders would shorten it) and a food a day,
## and the party arrives STRIDE units back across the line it crossed (0x42c24d).
const BORDER := 22528.0
const STRIDE := 45056.0
const WALK_DAYS := 5
const GRID_COLUMNS := "abcde"
const GRID_ROWS := "123"
const OUTSIDE := 8          # the picture of a way out into the open (WAY_PICS "outside")
const LOOK_ROUND := 0.1     # seconds between two looks round for the gems

var world: Dictionary
var level: Node3D
var player: CharacterBody3D
var events: RefCounted
var qbits := {}             # quest bit -> quest text ('' if it is only a flag)
var models := {}            # monster name (lower case) -> {scene, skin}
var party := NEW_PARTY.duplicate()      # every other script variable
var team := Party.new()     # the four members in play: hit points, who is selected, who is ready, the gems (party.gd)
var combat: Node            # fighting: the party's attacks, the creatures' blows and missiles, the dead (combat.gd)
var items := {}             # item number -> name: what the party carries
var awards := {}            # award number -> text
var with_party := {}        # NPC number -> name: the people with the party, each by a flag of their own (0x6aef30)
var npc_house := {}         # NPC number -> building, where a script has moved someone
var npc_topics := {}        # NPC number -> [event, event, event], where a script has changed them
var time := START_TIME      # game minutes since midnight before day 0
var _last_look := START_TIME    # the clock when _count_day() last looked at it
var _timers_seen := 0.0      # the clock when the timers were last looked at (0x54f048)
var nicolai_may_leave := false  # the Rest screen has closed, or a trip is over, since he was last looked for (0x4d50a4)
var daylight_held := false  # Shift+L, the viewer's switch: the light of 1 pm whatever the clock says
var starry := false         # Shift+N, the viewer's switch: sunsets and stars, which the game does not show
var any_day := false        # Shift+C, the viewer's switch: coaches and ships leave every day
var house: Control          # the panel shown inside a building
var overlay: Control        # the game's screen frame; null if the build has no res://assets/ui
var info: Control           # the box a right click on a creature shows (info.gd); null if the build has none
var active_box: Control     # the box a right click on a face or on the party's active spells shows (active_box.gd); null if the build has none
var menu: Control           # the game's Escape menu and its Controls page; null if the build has none
var book: Control           # the book of the Town Portal spell (M); null if the build has none
var rest: Control           # the game's Rest screen (R, the frame's tent); null if the build has none
var spells := Spells.new()  # what the spells do, and casting them (spells.gd)
var spellbook: Control      # the game's Spellbook (C, the frame's Cast Spell button); null if the build has none
var calendar: Control       # the game's Calendar (T, the frame's Calendar spine); null if the build has none
var maps: Control           # the viewer's list of the built maps (Shift+M)
var sounds: Node             # the game's sound effects; null if the build has no res://assets/sounds
var original_shape := false  # O: the game's 4:3 screen in a wide window instead of the wide layout
var framed := false         # the frame is on, and the world is seen through its opening
var testing := false        # the self-test is driving: leave the mouse alone
var mouse_look := true      # Alt: the mouse turns the view (captured, crosshair); off, it is the game's free pointer
var saved := {}             # map -> state it was left in
var entry := {}             # where the player came into the current map
const PASSING := 2.0            # seconds the game shows a script's line in the status bar (0x43d957)
const MESSAGE_SIZE := 22        # a message over the world: the size of its letters,
const MESSAGE_LEAST := 10       # the smallest they get to fit a long one,
const MESSAGE_LIFT := 70.0      # how far above the bottom of the picture it stands,
const MESSAGE_EDGE := 8.0       # and what a long one leaves free at the picture's edges
var last_message := ""
var music := {}             # map -> the track of the game's CD it plays
var music_track := 0        # the track that is loaded; 0 = none
var music_on := true

var _music: AudioStreamPlayer
var _view: SubViewportContainer     # where in the window the world is shown
var _world: SubViewport     # the picture of the world: the player and the map are in here
var _texts: CanvasLayer     # the viewer's own text, laid over the world
var _panels: CanvasLayer    # building panels, over everything
var _in_bar := false        # the current message is short enough for the frame's status bar
var _full_msaa := Viewport.MSAA_DISABLED    # the edge smoothing of the project: "High" graphics detail
var _hud: Label
var _cross: Label
var _hint: Label
var _message: Label
var _message_time := 0.0
var _in_passing := false    # the message is a timer's line: the next one takes its place
var _changing := false
var _look_wait := 0.0       # time to the next look round for the gems
var _selftest: RefCounted


func _ready() -> void:
	if not FileAccess.file_exists("res://assets/world.json"):
		push_error("res://assets is empty - run tools/build_godot.py first")
		get_tree().quit(1)
		return
	world = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world.json"))
	_load_models()
	_load_music()
	events = Events.new(self)
	_stage()
	_load_sounds()
	player = Player.new()
	player.name = "Player"
	_world.add_child(player)
	player.used.connect(use)
	# A click captures the mouse again while mouse look is on; never in a test, which leaves
	# the mouse alone (a test's click would take the real mouse, and its moves turn the party).
	player.mouse_look = func() -> bool: return mouse_look and not testing
	combat = Combat.new()
	combat.name = "Combat"
	combat.setup(self)
	spells.setup(self)
	_world.add_child(combat)        # in the world: it stands still with it
	_start_party()
	_interface()
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	var k := args.find("--creatures")
	var t := args.find("--terrain")
	var b := args.find("--bump-shots")
	testing = i >= 0 or k >= 0 or t >= 0 or b >= 0
	music_on = not testing      # the self-test runs make no noise
	daylight_held = testing          # and see the world by day, but for the checks of the light itself
	if sounds != null:
		sounds.silent = testing
	set_frame(not testing)      # and show the bare world unless they ask for the frame
	if menu != null:
		if not testing:         # the self-test runs keep the game's own settings
			menu.restore()
		for option in menu.options:
			option_changed(option)
	# The high resolution ground and the relief on walls, floors and ground are shown
	# unless asked otherwise (keys G and B switch them while playing).
	Level.hd_terrain = not args.has("--original-terrain")
	Level.bump = not args.has("--no-bump")
	Level.hd_textures = not args.has("--original-textures")      # the upscaled textures, unless asked for the game's
	if args.has("--calm"):       # creatures stand where they were put (tests set it themselves)
		Level.Creatures.calm = true
	var m := args.find("--map")                      # start in another map of this build
	var first: String = world.start
	if m >= 0 and m + 1 < args.size():
		if world.maps.has(args[m + 1]):
			first = args[m + 1]
		else:
			push_error("--map %s: not part of this build (%s)" % [args[m + 1], ", ".join(world.maps.keys())])
	enter(first, {})
	if i >= 0 and i + 1 < args.size():
		_selftest = SelfTest.new()
		_selftest.run(self, args[i + 1])
	elif k >= 0 and k + 1 < args.size():
		_selftest = SelfTest.new()
		_selftest.creatures_only(self, args[k + 1])
	elif t >= 0 and t + 1 < args.size():
		_selftest = SelfTest.new()
		_selftest.terrain_only(self, args[t + 1])
	elif b >= 0 and b + 1 < args.size():
		_selftest = SelfTest.new()
		_selftest.bump_only(self, args[b + 1])
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## res://models/monsters.json lists which creatures have a 3D model and which texture
## each strength tier wears.  Without that file every creature stays a sprite.
func _load_models() -> void:
	var path := "res://models/monsters.json"
	if not FileAccess.file_exists(path):
		return
	var listed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not listed is Dictionary:
		return
	for stem in listed:
		var e: Dictionary = listed[stem]
		if not e.has("model"):
			continue
		for t in e.get("tiers", []):
			var skin: String = t.get("skin", "")
			models[String(t.monster).to_lower()] = {scene = "res://models/" + String(e.model),
				skin = ("res://models/" + skin) if skin != "" else ""}


# ---- music -----------------------------------------------------------------------

## res://assets/music holds the game's own MP3 files for the built maps, and tracks.json
## says which map plays which.  Without that file the viewer is silent.
func _load_music() -> void:
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.volume_db = MUSIC_DB
	add_child(_music)
	var path := "res://assets/music/tracks.json"
	if not FileAccess.file_exists(path):
		return
	var listed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if listed is Dictionary:
		music = listed


## Play a track of the game's CD, over and over; 0 = silence.  A track that is already
## loaded carries on, so going between maps that share one does not start it again.
func play_music(track: int) -> void:
	if track == music_track:
		return
	_music.stop()
	_music.stream = null
	music_track = 0
	var path := "res://assets/music/%d.mp3" % track
	if track <= 0 or not FileAccess.file_exists(path):
		return
	var stream := AudioStreamMP3.load_from_file(path)
	if stream == null:
		return
	stream.loop = true
	_music.stream = stream
	music_track = track
	if music_on:
		_music.play()


## Switching the music back on starts the map's track from its beginning.
func set_music(on: bool) -> void:
	music_on = on
	if not on:
		_music.stop()
	elif _music.stream != null and not _music.playing:
		_music.play()


# ---- sound effects ---------------------------------------------------------------

## res://assets/sounds holds the game's own sounds for what the viewer does (sounds.gd).
## Sounds of the world come from where they are: the world's picture gets ears.
func _load_sounds() -> void:
	if not Sounds.available():
		return
	sounds = Sounds.new()
	sounds.name = "Sounds"
	add_child(sounds)
	sounds.setup(self)
	_world.audio_listener_enable_3d = true


## Play one of the game's sounds, not from any place.  `share` >= 0: at that share of
## full strength instead of at the sound volume.
func sound(id: int, share := -1.0) -> void:
	if sounds != null:
		sounds.play(id, share)


# ---- maps ------------------------------------------------------------------------

## Replace the current map.  `at` = {pos: game coordinates, yaw, pitch}; without a pos, the
## map's start marker.  `at.left` is when the party left the map it was on, if not now.  The map
## the party is on already is only built again: it does not refill, and nobody on it goes back,
## unless the party has just come and its creatures were still to be put down.
func enter(map: String, at: Dictionary) -> void:
	var stays: bool = level != null and level.map == map and (level.populated or level.stays)
	if level != null:
		saved[level.map] = level.snapshot(float(at.get("left", time)))
		_world.remove_child(level)
		level.queue_free()
	if combat != null:
		combat.clear()
	if info != null:
		info.close()
	spells.stop_asking()
	level = Level.new()
	level.name = "Level"
	_world.add_child(level)
	level.setup(self, map, saved.get(map, {}), stays)
	_apply_detail()
	if overlay != null:
		overlay.set_map(level)
	if not at.has("pos"):
		var s: Dictionary = level.info.start
		at = {pos = Vector3(s.pos[0], s.pos[1], s.pos[2]), yaw = s.yaw, pitch = 0}
	entry = at.duplicate()
	entry.erase("left")
	place(at)
	if at.get("ground", false):
		_set_down()
	_shine()
	play_music(int(music.get(map, 0)))
	for start in level.load_events():
		events.run(start[0], true, start[1])
	_changing = false


func place(at: Dictionary) -> void:
	player.set_flying(false)
	player.global_position = level.on_ground(Level.g2w([at.pos.x, at.pos.y, at.pos.z])) + Vector3(0.0, 0.05, 0.0)
	player.rotation_degrees = Vector3(0.0, float(at.yaw) / 2048.0 * 360.0 - 90.0, 0.0)
	player.camera.rotation_degrees = Vector3(float(at.get("pitch", 0)) / 2048.0 * 360.0, 0.0, 0.0)
	player.reset_physics_interpolation()


## MoveToMap from a script: another map, or another spot in this one.  Where the script
## names the building whose doorway it is, or a picture of the way, the game asks first
## on its transition screen.  `then` is the rest of the script.
func travel(o: Dictionary, then := Callable()) -> void:
	if (int(o.get("house", 0)) != 0 or int(o.get("icon", 0)) != 0) and House.available():
		house.ask_way(o, then)
	else:
		go(o, then)


## Go where a MoveToMap leads.  A script goes on only where its map is still there; one
## that names no map and no place (a castle's doorway) only asked.  `quiet`: a move within
## the map without the sound a script's move makes (the Town Portal makes none).
func go(o: Dictionary, then := Callable(), quiet := false) -> void:
	var target := str(o.map)
	var at := {pos = Vector3(o.x, o.y, o.z), yaw = o.yaw, pitch = o.get("pitch", 0), ground = o.get("ground", false),
		left = o.get("left", time)}
	if target in ["", "0", level.map]:
		if at.pos != Vector3.ZERO or int(at.yaw) != 0:
			place(at)
			if not quiet:
				sound(Sounds.TELEPORT)
		if then.is_valid():
			then.call()
	elif world.maps.has(target):
		if not _changing:
			_changing = true
			enter.call_deferred(target, {left = at.left} if at.pos == Vector3.ZERO else at)
	else:
		say("%s is not part of this build." % (o.get("name", "") if o.get("name", "") != "" else target))


# ---- the clock and travel -------------------------------------------------------

## Days since the game began (day 0, a Monday), and the hour of the day.
func day(at := time) -> int:
	return int(at / DAY)


func hour(at := time) -> int:
	return int(at / 60.0) % 24


func minute(at := time) -> int:
	return int(at) % 60


## 0 to 27, the 1st to the 28th.
func day_of_month(at := time) -> int:
	return day(at) % 28


## 0 = Monday ... 6 = Sunday: months have 28 days, so every month starts on a Monday.
func weekday() -> int:
	return day() % 7


## 0 = January ... 11 = December: twelve months of 28 days.
func month() -> int:
	return (day() / 28) % 12


func year() -> int:
	return 1165 + day() / YEAR


## 1 to 336, as the scripts count it (0x43ff39).
func day_of_year() -> int:
	return day() % YEAR + 1


## "9:00 am": the game's twelve hours, midnight and noon 12, and its halves of the day.
func time_of_day() -> String:
	var h := hour()
	return "%d:%02d %s" % [(h + 11) % 12 + 1, minute(), halves()[0 if h < 12 else 1]]


## The game's words for the halves of the day: "am" and "pm" (world.json's calendar).
func halves() -> Array:
	return world.get("calendar", {}).get("halves", ["am", "pm"])


## "Monday 1 January 1165, 9:00 am" in the game's words (world.json's calendar).
func date() -> String:
	var c: Dictionary = world.get("calendar", {})
	var days: Array = c.get("days", ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"])
	var months: Array = c.get("months", [])
	var called: String = months[month()] if months.size() == 12 else "month %d" % (month() + 1)
	return "%s %d %s %d, %s" % [days[weekday()], day_of_month() + 1, called, year(), time_of_day()]


## Time passes at once: every jump of the clock goes through here, so that what comes
## with time passing sees them all.  The clock running in the world does not, nor does
## setting it (New Game, a check that needs a date).  The game has several ways
## (docs/FORMATS.md, "The clock"): a trip by coach or ship and walking on call 0x496180,
## which adds minutes; the Rest screen passes its rest and its waits six minutes a drawn
## frame (rest.gd); when every member is unconscious or dead the game adds the week itself
## (0x453d87).  What only some of them do besides moving the clock is left to those
## callers (a trip, _trip()).
func pass_time(minutes: float) -> void:
	time += minutes


## The clock is set to `minutes` (New Game, a check that needs a date): no time passes.
func set_clock(minutes: float) -> void:
	time = minutes
	_last_look = minutes
	_timers_seen = minutes


## Once a frame, whether the clock runs in the world or a panel passed the time: a day
## without a rest counts as the clock comes past 3:00 (0x4881c4-0x4881de).  The game looks
## only at the hour and the day of the month now and at its last look, so one day counts
## however much time has passed at once, and none on from the 28th to the 1st of a month
## unless it was before 3:00.
func _count_day() -> void:
	var was := _last_look
	_last_look = time
	if hour() >= COUNT_HOUR and (hour(was) < COUNT_HOUR or day_of_month() > day_of_month(was)):
		party.Food = team.day_passes(time, int(party.get("Food", 0)))


## The map's timers are looked at once a frame, while the clock runs, when half a game minute or
## more has gone since the last look, by itself or at once: a rest or a wait is seen when its
## screen has closed, the days of a trip on the map where it ends (0x43e890).
func _look_at_timers() -> void:
	var passed := floori((time - _timers_seen) / HALF_MINUTE)
	if passed > 0:
		_timers_seen = time
		level.fire_timers(passed)


## Nicolai slips away (docs/FORMATS.md, "Nicolai slips away"): once the Rest screen has closed or
## a trip is over, the game looks for him the next time the world shows with nothing over it
## (0x410808).  If the party has him with it and has sneaked him out of the castle, he is gone;
## if not, that rest or trip is forgotten.
func _look_for_nicolai() -> void:
	if not nicolai_may_leave or _changing:
		return
	nicolai_may_leave = false
	if qbits.has(NICOLAI_QBIT) and with_party.has(NICOLAI):
		events.run_dialogue(NICOLAI_EVENT)


## The time the light, the sky and the arch are shown for: the clock's, or the lightest hour
## while Shift+L holds daylight.
func light_time() -> float:
	return Daylight.NOON if daylight_held else time


## Shift+L, a switch of the viewer's, not of the game: the light of 1 pm is held whatever the
## clock says, which goes on.
func hold_daylight(on: bool) -> void:
	daylight_held = on
	say("Daylight held at 1:00 pm (Shift+L)" if on else "The light follows the clock (Shift+L)", 3.0)


## The light of light_time() on the map and round the party: once a drawn frame, so that it
## follows every way the clock has of moving, and when a map is entered.
func _shine() -> void:
	level.show_hour(light_time(), player.global_position, starry)
	player.show_hour(light_time(), level.inside)


## Shift+N, a switch of the viewer's, not of the game: a sunset's picture and the stars in the
## sky at their hours, instead of the day's clouds in the dark.
func show_stars(on: bool) -> void:
	starry = on
	say("Sunsets and stars in the sky (Shift+N)" if on else "The game's sky (Shift+N)", 3.0)


## A coach's or ship's route leaves today: on the days of the game's timetable (any day
## with Shift+C), and only once the quest bit it names is set (MM6.exe 0x49cda0).  Routes
## of a build made before the timetable was decoded have no days and always leave.
func runs_today(r: Dictionary) -> bool:
	if int(r.get("qbit", 0)) != 0 and not qbits.has(int(r.qbit)):
		return false
	var week: Array = r.get("week", [])
	return any_day or week.size() != 7 or int(week[weekday()]) != 0


## A trip of `days` days (0x496180): they pass, the party is healed as by a rest (0x484d40),
## which starts the days without rest again, and nobody is still recovering.  The date is
## worked out on the spot, so none of the days counts as one without a rest.  Nicolai may
## have slipped away on the way.
func _trip(days: int) -> void:
	pass_time(days * DAY)
	_last_look = time
	team.rest_and_heal()
	team.after_trip()
	nicolai_may_leave = true


## Take a coach or ship (MM6.exe 0x49d6d9): the days on the way pass, the party is healed
## as by a rest and nobody is still recovering (0x496180), the hour stays, and the
## party arrives where the game puts it, facing its way; on the map it is in, it is only
## moved there.  The hired people who shorten a trip in the game are not kept here.
func ride(r: Dictionary) -> void:
	var left := time        # the game saves the map before the days pass (0x49d84d)
	_trip(maxi(int(r.get("days", 1)), 1))
	go({map = r.map, name = r.get("name", ""), x = r.get("x", 0), y = r.get("y", 0), z = r.get("z", 0),
		yaw = r.get("yaw", 0), left = left}, Callable(), true)


## Shift+C, a switch of the viewer's, not of the game: coaches and ships leave every day
## instead of on the days of their timetable.  An open board lists its routes again.
func toggle_any_day() -> void:
	any_day = not any_day
	if house.visible:
		house.refresh()
	say("Coaches and ships leave %s (Shift+C)" % ("every day" if any_day else "on their days"), 3.0)


## Switch an outdoor map between the game's own ground and the high resolution one, staying
## where one is.  The map is built again as it is: it does not refill, its creatures stay where
## they are, and its timers go on, for the party has not left it.
func switch_terrain() -> void:
	if level.inside or not Level.Terrain.available(level.map):
		say("%s has no high resolution terrain (tools/hd_terrain.py makes one)." % level.info.title)
		return
	if _changing:
		return
	var feet: Vector3 = player.global_position
	var above: float = feet.y - level.ground_height(feet.x, feet.z)
	var turn: Vector3 = player.rotation
	var tilt: Vector3 = player.camera.rotation
	var flying: bool = player.flying
	var came_in := entry
	var timers: Array = level.timers
	Level.hd_terrain = not Level.hd_terrain
	enter(level.map, came_in)
	level.timers = timers
	if absf(above) < 3.0:       # near the ground: keep the same height above the new one
		feet.y = level.ground_height(feet.x, feet.z) + maxf(above, 0.0) + 0.05
	player.set_flying(flying)
	player.global_position = feet
	player.rotation = turn
	player.camera.rotation = tilt
	player.reset_physics_interpolation()
	say("Terrain: %s" % ("high resolution" if Level.hd_terrain else "original"), 2.0)


# ---- using things -----------------------------------------------------------------

## What the party aims at, as [from, to], `reach` long: the crosshair with mouse look on;
## with it off, the free pointer at `at` (a window position; the mouse's by default), as
## the game aims.  Empty when the pointer is not over the world.
func aim(at = null, reach := REACH) -> Array:
	var cam: Camera3D = player.camera
	if mouse_look:
		return [cam.global_position, cam.global_position - cam.global_transform.basis.z * reach]
	var p: Vector2 = get_viewport().get_mouse_position() if at == null else at
	if not view_rect().has_point(p) or _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return []
	var local := (p - _view.position) / _view.size * Vector2(_world.size)
	var from := cam.project_ray_origin(local)
	return [from, from + cam.project_ray_normal(local) * reach]


## The event of the thing aimed at (a face or a decoration), or 0.
func target(at = null) -> int:
	var ray := aim(at)
	if ray.is_empty():
		return 0
	var event: int = level.pick(ray[0], ray[1])
	return event if level.info.events.has(str(event)) else 0


## The creature aimed at within `reach`, if it is nearer than anything that can be used, or null.
func creature(at = null, reach := REACH) -> RefCounted:
	var ray := aim(at, reach)
	return null if ray.is_empty() else level.creature_at(ray[0], ray[1])


## The thing on the ground that is aimed at, however far off, or null.
func thing(at = null) -> RefCounted:
	var ray := aim(at, SEEN)
	return null if ray.is_empty() else level.thing_at(ray[0], ray[1])


## The box of the creature at the pointer (`at`, a window position) or the crosshair
## (null), or none if no creature is there.
func look_at_creature(at = null) -> void:
	var who = creature(at, SEEN)
	info.show_for(who, at if at != null else view_rect().get_center())


## Alt: mouse look on (the mouse turns the view, the crosshair aims) or off (a free pointer
## that names what it is on, as in the game, for E to use and the frame's buttons to be
## clicked; a click into the world turns mouse look on again).  Not part of the game.
func set_mouse_look(on: bool) -> void:
	mouse_look = on
	restore_mouse()


## The mouse as mouse look leaves it, once no panel has it.
func restore_mouse() -> void:
	if not testing:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_look else Input.MOUSE_MODE_VISIBLE


## Use what is aimed at (`at`: a window position for the free pointer), as a click in the
## game does (0x420aef): a dead creature is searched, a peaceful one stops and looks at you,
## and at a hostile one the party attacks (combat.gd).  It attacks too when that one is still
## dying: the attack is then for the nearest other (0x42a015).  One that is held is left alone.  An
## item on the ground is picked up (0x4207fc).  Anything else runs its script.
func use(at = null) -> void:
	if _changing or house.visible or book_open() or maps_open():
		return
	var herd: Node3D = level.herd
	var who = creature(at, combat.PICK)
	if who != null and who.state == herd.DEAD:
		if combat.in_reach(who.place):
			combat.search(who)
			return
	elif who != null and herd.alive(who) and herd.is_held(who):     # stone or paralysed: nothing (0x420bd6)
		return
	elif who != null and herd.hostility(who) != 0:
		combat.attack(at)
		return
	var found := thing(at)
	if found != null and combat.in_reach(found.place):
		combat.pick_up(found)
		return
	who = creature(at)
	var event := target(at)
	if who != null:
		if herd.alive(who):
			herd.greet(who)
	elif event != 0:
		events.run(event)


func touched(event: int) -> void:
	if not _changing and not player.flying:
		events.run(event)


## A chest is emptied the first time it is opened: named items go to the party,
## random ones are only listed (the viewer does not roll them).
func show_chest(index: int) -> void:
	sound(Sounds.CHEST)
	var flag := "chest%d" % index
	var contents: Array = level.info.chests[index] if index < level.info.chests.size() else []
	if level.vars.has(flag) or contents.is_empty():
		say("The chest is empty.")
		return
	level.vars[flag] = 1
	var lines: Array = []
	for it in contents:
		lines.append(it.name)
		if int(it.id) > 0:
			items[int(it.id)] = it.name
	say("In the chest:\n" + "\n".join(lines), 7.0)


func topics_of(npc: int) -> Array:
	if npc_topics.has(npc):
		return npc_topics[npc]
	var out: Array = []
	for t in world.npcs[str(npc)].topics:
		out.append(int(t))
	return out


func set_topic(npc: int, index: int, event: int) -> void:
	if not world.npcs.has(str(npc)) or index < 0 or index > 2:
		return
	var t := topics_of(npc)
	t[index] = event
	npc_topics[npc] = t


## Text from a script: into the building panel when one is open, else onto the screen.
## Lines that arrive while a message is still showing are added below it, but take the place
## of a timer's line.
func tell(text: String) -> void:
	if house.visible:
		house.say(text)
	elif _message_time > 0.0 and _message.text != "" and not _in_passing:
		say(_message.text + "\n" + text)
	else:
		say(text)


## A line of a script that a timer runs: in place of the message that shows, for two seconds,
## as the game puts every StatusText in its status bar (0x43d855).  What takes more than a line
## is not in the bar and stays: the contents of a chest, the party's list.
func say_in_passing(text: String) -> void:
	if _message_time > 0.0 and _message.text.contains("\n"):
		return
	say(text, PASSING)
	_in_passing = true


func show_party() -> void:
	var lines: Array = [date(), "Gold %d   Food %d" % [int(party.get("Gold", 0)), int(party.get("Food", 0))], ""]
	if any_day:
		lines.insert(1, "Coaches and ships leave every day (Shift+C)")
	for n in range(1, team.members.size() + 1):
		lines.append_array(team.describe(n))
	lines.append_array(["", "Carrying:"])
	lines.append_array(items.values() if not items.is_empty() else ["nothing"])
	var quests: Array = []
	for q in qbits:
		if qbits[q] is String and qbits[q] != "":
			quests.append(qbits[q])
	lines.append_array(["", "Quests:"])
	lines.append_array(quests if not quests.is_empty() else ["none"])
	say("\n".join(lines), 10.0)


func clear_message() -> void:
	_message_time = 0.0
	_lay_message()


func say(text: String, seconds := 4.0) -> void:
	last_message = text
	_in_passing = false
	_message.text = text
	_message_time = seconds
	_lay_message()


## Where the current message shows.  With the game's frame on, a single line that fits
## goes into the status bar, as in the game; anything longer stays over the world.  There a
## message too large for the picture (the party's list, Shift+Tab) is written smaller and
## stands lower, and the keys' text makes way for one that reaches it.
func _lay_message() -> void:
	var showing := _message_time > 0.0 and _message.text != ""
	_in_bar = showing and framed and overlay.fits(_message.text)
	_message.visible = showing and not _in_bar
	_hud.visible = true
	if not _message.visible:
		return
	var room: Vector2 = _view.size - Vector2.ONE * 2.0 * MESSAGE_EDGE
	# Measured with the font, not on the label: it keeps the size of a try before the last.
	var font := _message.get_theme_font("font")
	var gaps := _message.text.count("\n") * _message.get_theme_constant("line_spacing")
	var letters := MESSAGE_SIZE + 1
	var needs := Vector2.INF
	while letters > MESSAGE_LEAST and (needs.x > room.x or needs.y > room.y):
		letters -= 1
		needs = font.get_multiline_string_size(_message.text, HORIZONTAL_ALIGNMENT_CENTER, -1, letters) + Vector2(0.0, gaps)
	_message.add_theme_font_size_override("font_size", letters)
	var lift := clampf(MESSAGE_EDGE + room.y - needs.y, MESSAGE_EDGE, MESSAGE_LIFT)
	_message.offset_bottom = -lift
	_message.offset_top = -lift - needs.y
	_hud.visible = _view.size.y - lift - needs.y >= _hud.position.y + _hud.size.y


# ---- interface -----------------------------------------------------------------------

## The window shows a black backdrop, the picture of the world and, over it, the game's
## screen frame.  The world is drawn into a picture of its own so that it can fill either
## the frame's opening or the whole window.
func _stage() -> void:
	var screen := CanvasLayer.new()
	screen.name = "Screen"
	add_child(screen)
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(backdrop)
	_view = SubViewportContainer.new()
	_view.name = "View"
	_view.stretch = true
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(_view)
	_world = SubViewport.new()
	_world.name = "World"
	var window := get_viewport()        # the project's rendering settings only reach the window itself
	_full_msaa = window.msaa_3d
	_world.msaa_3d = window.msaa_3d
	_world.screen_space_aa = window.screen_space_aa
	_world.use_taa = window.use_taa
	_world.use_debanding = window.use_debanding
	_world.mesh_lod_threshold = window.mesh_lod_threshold
	_world.positional_shadow_atlas_size = window.positional_shadow_atlas_size
	for q in 4:
		_world.set_positional_shadow_atlas_quadrant_subdiv(q, window.get_positional_shadow_atlas_quadrant_subdiv(q))
	_view.add_child(_world)
	if Overlay.available():
		overlay = Overlay.new()
		overlay.name = "Frame"
		screen.add_child(overlay)
		overlay.setup(self)
	if Info.available():
		info = Info.new()
		info.name = "Info"
		screen.add_child(info)
		info.setup(self)
	if ActiveBox.available() and overlay != null:
		active_box = ActiveBox.new()
		active_box.name = "ActiveBox"
		screen.add_child(active_box)
		active_box.setup(self)
	if Menu.available():
		menu = Menu.new()
		menu.name = "Menu"
		screen.add_child(menu)
		menu.setup(self)
	window.size_changed.connect(_fit)


## The world is shown in shades of red, or in its colours again: Armageddon shakes the ground.
func redden(on: bool) -> void:
	var red := ShaderMaterial.new()
	red.shader = Red
	_view.material = red if on else null


func is_red() -> bool:
	return _view.material != null


func _interface() -> void:
	_texts = CanvasLayer.new()
	_world.add_child(_texts)
	_hud = _label(_texts, 16, Control.PRESET_TOP_LEFT, Vector2(16.0, 12.0))
	_hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cross = _label(_texts, 20, Control.PRESET_CENTER, Vector2.ZERO)
	_cross.text = "+"
	_hint = _label(_texts, 20, Control.PRESET_CENTER, Vector2(0.0, 44.0))
	_message = _label(_texts, MESSAGE_SIZE, Control.PRESET_CENTER_BOTTOM, Vector2(0.0, -MESSAGE_LIFT))
	_message.visible = false
	_panels = CanvasLayer.new()
	_panels.layer = 2
	add_child(_panels)
	house = House.new()
	_panels.add_child(house)
	house.setup(self)
	if Book.available():
		book = Book.new()
		book.name = "Book"
		_panels.add_child(book)
		book.setup(self)
	if Rest.available():
		rest = Rest.new()
		rest.name = "Rest"
		_panels.add_child(rest)
		rest.setup(self)
	if Calendar.available():
		calendar = Calendar.new()
		calendar.name = "Calendar"
		_panels.add_child(calendar)
		calendar.setup(self)
	if Spellbook.available():
		spellbook = Spellbook.new()
		spellbook.name = "Spellbook"
		_panels.add_child(spellbook)
		spellbook.setup(self)
	maps = Maps.new()
	maps.name = "Maps"
	_panels.add_child(maps)
	maps.setup(self)


## The game's Escape menu, over a world that stands still while it is open.  A build
## without the menu's pictures has none, and Esc only frees the mouse.
func open_menu() -> void:
	if menu == null or house.visible or menu_open():
		return
	hold_world(true)
	menu.open()
	if not testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_menu() -> void:
	if not menu_open():
		return
	menu.close()
	hold_world(false)
	restore_mouse()


func menu_open() -> bool:
	return menu != null and menu.page != ""


## The book of the Town Portal spell, over a world that stands still while it is open.
## A build without the book's pictures has none.
func open_book() -> void:
	if book == null or _changing or house.visible or menu_open() or book_open():
		return
	book.open()


func book_open() -> bool:
	return book != null and book.visible


## The game's Rest screen (R and the frame's tent, message 0x68 at 0x42c5c2), over a world
## that stands still while it is open.  The game does not let the party rest in the air
## (479) nor with a hostile creature within 2560 game units indoors, 5120 outdoors (480;
## 0x42a680); it says so in the status bar.  A build without the screen's pictures has none.
func open_rest() -> void:
	if rest == null or _changing or panel_open():
		return
	if player.flying or not player.is_on_floor():
		say(rest.texts.here, Rest.SAY)
	elif level.herd != null and team.enemy_near(level.herd, player.global_position, rest.hostile_reach()) != null:
		say(rest.texts.hostile, Rest.SAY)
	else:
		rest.open()


func rest_open() -> bool:
	return rest != null and rest.visible


## The game's Calendar (T and the frame's Calendar spine, message 0xcb at 0x42eacf), a page
## of the book, over a world that stands still while it is open.  A build without its
## pictures has none.
func open_calendar() -> void:
	if calendar == null or _changing or panel_open():
		return
	calendar.open()


func calendar_open() -> bool:
	return calendar != null and calendar.visible


## The game's Spellbook (C and the frame's Cast Spell button, message 0x69 at 0x42cd0c), the
## selected member's, over a world that stands still while it is open.  It does not open
## with nobody selected or for a member who still recovers.  A build without its pictures
## has none.
func open_spellbook() -> void:
	if spellbook == null or _changing or panel_open() or not team.is_ready(team.selected):
		return
	spellbook.open(team.selected)


func spellbook_open() -> bool:
	return spellbook != null and spellbook.visible


## The box of a member or of the party's active spells is open, while the right button is held.
func active_box_open() -> bool:
	return active_box != null and active_box.visible


## A building, the menu, the book, the list of maps, the Rest screen, the Calendar, the
## Spellbook or the box of the active spells is open, or a spell waits for the member it is
## for: the world, its clock and what can be used in it wait.
func panel_open() -> bool:
	return house.visible or menu_open() or book_open() or maps_open() or rest_open() or calendar_open() \
		or spellbook_open() or active_box_open() or spells.is_asking()


## Not part of the game: the list of the built maps, to go straight to the start of one.
func open_maps() -> void:
	if _changing or house.visible or menu_open() or book_open():
		return
	maps.open()


func maps_open() -> bool:
	return maps != null and maps.visible


## A spell asks for a member: the pointer is free to click a face, whatever mouse look says,
## and looks like it, until the spell has its answer.
func point_at_faces(on: bool) -> void:
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if on else Input.CURSOR_ARROW)
	if on and not testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not on:
		restore_mouse()


## Stop the world, or let it go on: it stands still behind the menu, the book,
## the Rest screen, the Calendar, the Spellbook and the box of the active spells, and while a
## spell asks for a member.
func hold_world(on: bool) -> void:
	_world.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


## A setting of the Controls page has changed, or is being applied at the start.  Voice
## volume has nothing to act on yet: the viewer has no voices.  "Show damage" is asked for
## when there is damage to show (show_damage()).
func option_changed(option: String) -> void:
	match option:
		"musicflag":
			_music.volume_db = MUSIC_DB + linear_to_db(maxf(Menu.loudness(menu.options.musicflag), 0.0001))
		"soundflag":
			if sounds != null:
				sounds.set_volume(Menu.loudness(menu.options.soundflag))
		"WalkSound":
			if sounds != null:
				sounds.walking = menu.options.WalkSound != 0
		"TurnDelta":
			player.turn_step = menu.options.TurnDelta
		"graphicsmode":
			_apply_detail()


## Graphics Detail.  The game's three steps are laid onto what costs the viewer most.
## High is the viewer as the map and the project set it up.  Medium halves the smoothing
## of edges and the reach of the sun's shadows and drops the shading of corners.  Low has
## no smoothing and no shadows.
func _apply_detail() -> void:
	if menu == null or level == null:
		return
	var step: int = menu.options.graphicsmode
	_world.msaa_3d = [_full_msaa, mini(_full_msaa, Viewport.MSAA_2X), Viewport.MSAA_DISABLED][step]
	player.torch.shadow_enabled = step < 2
	for node in level.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = node.environment
		if not env.has_meta("full"):       # what the map itself asked for
			env.set_meta("full", env.ssao_enabled)
		env.ssao_enabled = env.get_meta("full") and step == 0
	for sun in level.find_children("*", "DirectionalLight3D", true, false):
		if not sun.has_meta("full"):
			sun.set_meta("full", [sun.shadow_enabled, sun.directional_shadow_mode, sun.directional_shadow_max_distance])
		var full: Array = sun.get_meta("full")
		sun.shadow_enabled = full[0] and step < 2
		sun.directional_shadow_mode = full[1] if step == 0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = full[2] * (1.0 if step == 0 else 0.5)


## The party is in a building's screen: the world outside stands still for its creatures
## and its fights.
func inside_building() -> bool:
	return house != null and house.visible


## The Controls page's Show Damage: the status bar says who hit what for how much.
func show_damage() -> bool:
	return menu == null or int(menu.options.get("ShowDamage", 1)) != 0


## The game's "New Game": what the party has done is forgotten, and it stands at the
## first map's start marker again.  (The game goes on to its party creation screen; the
## viewer has the one party.)
func new_game() -> void:
	if _changing or level == null:
		return
	for kept in [qbits, items, awards, with_party, npc_house, npc_topics, saved]:
		kept.clear()
	party = NEW_PARTY.duplicate()
	set_clock(START_TIME)
	_start_party()
	clear_message()
	_world.remove_child(level)      # dropped as it is: nothing of it is kept for a return
	level.queue_free()
	level = null
	enter(world.start, {})


## Rooms of buildings are shown with their wide, high resolution picture where there is
## one: with the upscaled textures (T), not with the game's own.
func hd_rooms() -> bool:
	return Level.hd_textures


## Draw the world or not: behind the picture of a room it is not seen.
func show_world(on: bool) -> void:
	_view.visible = on


## What a new party has besides gold and food: the letter it carries and the quest to
## show it (world.json, from the game's item and quest tables).
## The party of a new game, with one day without a rest counted: the game clears the hour it
## last saw with everything else, sets 9:00 and works out the date (0x48632f), so the clock
## seems to have come past 3:00.  It does not clear the time of its last look at the timers, and
## that reads as long ago: the first look fires each one with an interval (0x43e8af).
func _start_party() -> void:
	team.rules = world.get("party_rules", {})
	team.year = year()
	team.setup(world.get("party", []))
	team.days_without_rest = 1
	_timers_seen = 0.0
	for it in world.get("start_items", []):
		items[int(it.id)] = it.name
	for q in world.get("start_quests", []):
		qbits[int(q.bit)] = q.text


## The game's screen frame on or off.  Off, the world fills the window.
func set_frame(on: bool) -> void:
	framed = on and overlay != null
	_fit()


## Keep the game's 4:3 screen whatever the window's shape (bars beside it), or use the width.
func set_original_shape(on: bool) -> void:
	original_shape = on
	_fit()


## Where in the window the world is shown.
func view_rect() -> Rect2:
	return Rect2(_view.position, _view.size)


## Put the world where it belongs in the window: in the frame's opening, or all over it.
func _fit() -> void:
	var box := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	if overlay != null:
		overlay.original = original_shape
		overlay.visible = framed
		if framed:
			box = overlay.fit(box.size)
	if original_shape and not framed:       # the bare world, in the shape of the game's screen
		var shape := Vector2(minf(box.size.x, box.size.y * 4.0 / 3.0), minf(box.size.y, box.size.x * 3.0 / 4.0)).floor()
		box = Rect2(((box.size - shape) / 2.0).floor(), shape)
	_view.position = box.position
	_view.size = box.size
	if info != null:
		info.fit(get_viewport().get_visible_rect().size, overlay if framed else null)
	if menu != null:
		menu.fit(get_viewport().get_visible_rect().size, overlay if framed else null)
	_hud.custom_minimum_size.x = maxf(box.size.x - 32.0, 200.0)
	_hud.size = Vector2(_hud.custom_minimum_size.x, 0.0)
	_lay_message()


func _label(layer: CanvasLayer, font_size: int, preset: Control.LayoutPreset, shift: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if preset == Control.PRESET_TOP_LEFT else HORIZONTAL_ALIGNMENT_CENTER
	l.grow_horizontal = Control.GROW_DIRECTION_END if preset == Control.PRESET_TOP_LEFT else Control.GROW_DIRECTION_BOTH
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset == Control.PRESET_CENTER_BOTTOM else Control.GROW_DIRECTION_END
	layer.add_child(l)
	l.set_anchors_and_offsets_preset(preset)
	l.position += shift
	return l


func set_interface_visible(on: bool) -> void:
	_texts.visible = on
	_panels.visible = on


func _process(delta: float) -> void:
	if level == null:
		return
	if not panel_open():      # the clock stands with the world
		time += delta * CLOCK_RATE
		_look_at_timers()
		_look_for_nicolai()
	_count_day()
	team.run_out(time)
	_shine()
	team.age_to(year())
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_lay_message()
	# What is aimed at: its name, as the game names what the mouse is on, and whether E does anything with it.
	var hint := ""
	var usable := false
	if not panel_open():
		var event := target()
		var who := creature()
		var found := thing()
		if found != null:
			hint = combat.words_for(found)
			usable = combat.in_reach(found.place)
		elif who != null:
			hint = who.title
			usable = true
		elif event != 0:
			hint = level.info.events[str(event)].hint
			usable = true
	# With the frame on, a thing's name shows where the game puts it: in the status bar.
	var named := framed and hint != ""
	_hint.text = "E: " + (hint if hint != "" else "use") if usable and not named else ""
	if framed:
		overlay.status = _message.text if _in_bar else (overlay.trimmed(hint) if named else "")
		if house.visible and not _in_bar:
			overlay.status = overlay.trimmed(house.hint())
		elif book_open() and not _in_bar:
			overlay.status = overlay.trimmed(book.hint())
		elif calendar_open() and not _in_bar:
			overlay.status = overlay.trimmed(calendar.hint())
		elif spellbook_open() and not _in_bar:
			overlay.status = overlay.trimmed(spellbook.hint())
	_cross.visible = mouse_look
	_look_wait -= delta
	if _look_wait <= 0.0 and level.herd != null:
		_look_wait = LOOK_ROUND
		team.look(level.herd, player.global_position)
	var p: Vector3 = player.global_position
	_hud.text = "%s\nWASD move · arrows turn · Alt: mouse look (%s) · E or click: use · Q attack · F quick spell · C: spells · 1-4 Tab: who acts · M: Town Portal · R: rest · T: calendar · Shift run · Space jump · + - map · F11 fullscreen · Esc %s\nViewer keys, with Shift: M maps · C coaches and ships every day (%s) · L daylight (%s) · N sunsets and stars (%s) · F fly%s · T textures (%s) · G terrain (%s) · B relief · P music (%s) · U frame · O 4:3 / wide · R restart · Tab party · H hide text · K every spell, Perception (%s)\ngame x %d  y %d  z %d" % [
		level.info.title, "on" if mouse_look else "off", "menu" if menu != null else "free mouse",
		"on" if any_day else "off", "held" if daylight_held else "by the clock", "on" if starry else "off", " (on)" if player.flying else "", "high resolution" if Level.hd_textures else "original", "high resolution" if level.ground != null else "original",
		"on" if music_on else "off", team.rules.masteries[team.learned] if team.learned >= 0 else "off",
		p.x * 100.0, -p.z * 100.0, p.y * 100.0]
	if p.y < -400.0:      # fell out of the map
		place(entry)
	_at_border()


## Outdoors on foot past the border (0x45c560): ask to walk on to the map beside, or, with
## none that way, stay at the border.  The party waits at the border while it is asked,
## where the game puts it back if the answer is no (0x42c334).
func _at_border() -> void:
	if level.inside or player.flying or _changing or panel_open():
		return
	var p: Vector3 = player.global_position
	var x := p.x * 100.0
	var y := -p.z * 100.0
	if absf(x) <= BORDER and absf(y) <= BORDER:
		return
	var edge := BORDER - 1.0        # a game unit inside, so that rounding does not ask again at once
	player.global_position = Vector3(clampf(x, -edge, edge) / 100.0, p.y, -clampf(y, -edge, edge) / 100.0)
	var next := beside(level.map, x, y)
	if next == "":
		return
	if not world.maps.has(next):
		say("%s is not part of this build." % next)
		return
	var o := {map = next, name = world.maps[next], x = x - signf(x) * STRIDE if absf(x) > BORDER else x,
		y = y - signf(y) * STRIDE if absf(y) > BORDER else y, z = 0,
		yaw = wrapi(roundi((player.rotation_degrees.y + 90.0) / 360.0 * 2048.0), 0, 2048),
		pitch = roundi(player.camera.rotation_degrees.x / 360.0 * 2048.0),
		house = 0, icon = OUTSIDE, travel = WALK_DAYS, ground = true}
	if House.available():
		house.ask_way(o)
	else:
		walk_on(o)


## The map beside outdoor map `map` that the party walks on to from game position x, y past
## the border (0x47bca0): a column east or west, a row north or south, or both at a
## corner.  "" past the edge of the world, or for a map that is not outdoors.
static func beside(map: String, x: float, y: float) -> String:
	if map.length() != 5 or not map.begins_with("out"):
		return ""
	var column := GRID_COLUMNS.find(map[3])
	var row := GRID_ROWS.find(map[4])
	if column < 0 or row < 0:
		return ""
	column += -1 if x < -BORDER else (1 if x > BORDER else 0)
	row += 1 if y < -BORDER else (-1 if y > BORDER else 0)
	if column < 0 or column >= GRID_COLUMNS.length() or row < 0 or row >= GRID_ROWS.length():
		return ""
	return "out" + GRID_COLUMNS[column] + GRID_ROWS[row]


## Walk on to the map beside (0x42c0d1): the days go by, the party is healed as by a rest
## and nobody is still recovering (0x496180), a food is eaten each day, and the party
## arrives on the ground there, facing as it did.  Short of food for the days, everyone is
## Weak as it arrives (0x42c17b, 0x42c1c4).
func walk_on(o: Dictionary) -> void:
	var days := int(o.get("travel", WALK_DAYS))
	var left := time        # as by coach or ship (0x42c13c)
	_trip(days)
	var food := int(party.get("Food", 0))
	if food < days:
		team.go_short(time)
	party.Food = maxi(food - days, 0)
	go(o.merged({left = left}))


## Set the party down on the ground under it (the game asks the map for its floor there,
## 0x472040), once the new map's ground is solid: a physics frame after it is made.
func _set_down() -> void:
	player.set_flying(true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if level != null and not level.inside:
		var p: Vector3 = player.global_position
		player.global_position = level.floor_at(p.x, p.z) + Vector3(0.0, 0.05, 0.0)
	player.set_flying(false)
	player.reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if menu_open():
		# The menu has the mouse and Esc.  A click beside it still reaches the frame's own buttons.
		if not menu.handle(event) and event is InputEventMouseButton and event.pressed and framed:
			overlay.press(event.position)
		return
	if maps_open():
		# The list's buttons take the mouse and the arrow keys themselves.
		if event is InputEventKey and event.pressed and not event.echo:
			maps.key(event)
		return
	if rest_open():
		# The Rest screen takes the mouse itself; of the keys it has its buttons' and Esc.
		if event is InputEventKey and event.pressed and not event.echo:
			rest.key(event)
		return
	if calendar_open():
		# The Calendar takes the mouse itself; of the keys it has Esc.
		if event is InputEventKey and event.pressed and not event.echo:
			calendar.key(event)
		return
	if spellbook_open():
		# The Spellbook takes the mouse itself; of the keys it has Esc and Tab.
		if event is InputEventKey and event.pressed and not event.echo:
			spellbook.key(event)
		return
	if book_open():
		# The book takes the mouse itself; of the keys it has Esc, and M that opened it.
		if event is InputEventKey and event.pressed and not event.echo:
			book.key(event)
		return
	if spells.is_asking():
		_answer(event)
		return
	if active_box_open():       # until the right button is let go, whatever else is pressed
		if _is_right_button(event) and not event.pressed:
			let_go()
		return
	var free: bool = framed and not house.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if free and _is_right_button(event) and event.pressed and active_box != null and active_box.show_for(event.position):
		return
	# A click on one of the frame's own buttons, while the mouse is free, is not a click into the world.
	if event is InputEventMouseButton and event.pressed and free and overlay.press(event.position):
		return
	if _ctrl_clicks(event) and not house.visible:
		# On a living creature it casts the quick spell and nothing else (0x420b2d); on
		# anything else it is an ordinary click, whichever button Godot says it was.
		var at = null if mouse_look else event.position
		var who = creature(at, combat.PICK)
		if who != null and level.herd.alive(who):
			spells.quick_at(at)
			return
		event = event.duplicate()
		event.button_index = MOUSE_BUTTON_LEFT
	player.handle_input(event)
	# The right button held on a creature shows its box, as in the game (0x41161b).
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and info != null:
		if event.pressed and not house.visible:
			look_at_creature(null if mouse_look else event.position)
		else:
			info.close()
	# With mouse look off, a click into the world turns it on again (as Alt does); E still
	# uses what the free pointer is on.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and not mouse_look and not house.visible and view_rect().has_point(event.position):
		set_mouse_look(true)
	if event is InputEventKey and event.pressed and not event.echo:
		if house.visible:
			house.key(event)
			return
		var typed := char(event.unicode) if event.unicode != 0 else ""
		if framed and typed in ["+", "=", "-"]:     # the small map's zoom, whatever the keyboard layout
			overlay.step_zoom(-1 if typed == "-" else 1)
		if event.shift_pressed and debug_key(event.physical_keycode):
			return
		match event.physical_keycode:
			KEY_ESCAPE:
				open_menu()
			KEY_ALT:
				set_mouse_look(not mouse_look)
			KEY_1, KEY_2, KEY_3, KEY_4:
				team.choose(event.physical_keycode - KEY_1 + 1)
			KEY_TAB:
				team.cycle()
			KEY_Q:      # the game's A, which strafes here
				combat.attack()
			KEY_F:      # the game's S, which walks back here
				spells.quick_or_attack()
			KEY_M:
				if book != null:
					open_book()
			KEY_R:
				open_rest()
			KEY_T:
				open_calendar()
			KEY_C:
				open_spellbook()
			KEY_F11:
				var full := get_window().mode == Window.MODE_FULLSCREEN
				get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN


## While a spell asks for a member only a face, its key and Esc do anything (0x42adbe).
func _answer(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and framed:
		spells.asked(overlay.face_at(event.position))
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			spells.stop_asking()
		elif event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
			spells.asked(event.physical_keycode - KEY_1 + 1)


## The window is not the one in use any more, and may never hear that the right button was let
## go: it counts as let go.  (Not in the self-test, whose window may lie behind others.)
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and not testing:
		let_go()


## The right button is up: the box it held open closes.
func let_go() -> void:
	if active_box_open():
		active_box.close()
	if info != null:
		info.close()


## The right button goes down or up, and not for a Mac's Ctrl+click (_ctrl_clicks()).
func _is_right_button(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not _ctrl_clicks(event)


## The mouse button goes down with Ctrl held.  Godot hands a Mac's Ctrl+click over as the
## right button's.
func _ctrl_clicks(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed and event.ctrl_pressed and (event.button_index == MOUSE_BUTTON_LEFT
		or (event.button_index == MOUSE_BUTTON_RIGHT and OS.get_name() == "macOS"))


## The viewer's own keys, which the game does not have, all with Shift: true if `key`
## (pressed with Shift) is one of them.
func debug_key(key: Key) -> bool:
	match key:
		KEY_M:
			open_maps()
		KEY_C:
			toggle_any_day()
		KEY_L:
			hold_daylight(not daylight_held)
		KEY_N:
			show_stars(not starry)
		KEY_F:
			player.set_flying(not player.flying)
		KEY_U:
			set_frame(not framed)
		KEY_O:
			set_original_shape(not original_shape)
			say("Screen: %s" % ("the game's 4:3" if original_shape else "as wide as the window"), 2.0)
		KEY_TAB:
			show_party()
		KEY_R:
			place(entry)
		KEY_H:
			set_interface_visible(not _texts.visible)
		KEY_T:
			level.set_hd_textures(not Level.hd_textures)
		KEY_G:
			switch_terrain()
		KEY_B:
			level.set_bump(not Level.bump)
			say("Relief: %s" % ("on" if Level.bump else "off"), 2.0)
		KEY_P:
			set_music(not music_on)
		KEY_K:
			team.learn_next()
			say("Everyone knows their spells and Perception, at %s %d" % [team.rules.masteries[team.learned], team.LEARNED_SKILL]
				if team.learned >= 0 else "Everyone has their own skills and spells again", 2.0)
		_:
			return false
	return true
