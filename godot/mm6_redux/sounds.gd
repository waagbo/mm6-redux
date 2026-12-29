extends Node
## The game's sound effects.  The sounds are the game's own files, rewritten as plain WAV
## by tools/build_godot.py (res://assets/sounds/<number>.wav, numbered as in the game's
## sound table), and they are played for the actions the game plays them for: which
## sound goes with which action was read from MM6.exe (docs/FORMATS.md).
##
## How loud they are follows the Controls page: "Sound Volume" sets the level of
## everything here, and "Walksound" switches the footsteps on and off.
## How far a sound in the world carries is the viewer's own choice.

const DIR := "res://assets/sounds/"
const BUS := "Sound"

# numbers in the game's sound table
const ENTER := 6            # walking into a building
const DOOR_CLOSE := 7       # leaving one; and leaving the game
const EXPLOSION := 8        # Toxic Cloud's and Sparks' missiles, at the end of their time
const ERROR := 27           # a rest that is refused on the Rest screen
const CLICK := 75           # a button of the screen frame, and of the Rest screen
const GOLD := 200           # the party finds gold
const FIZZLE := 203         # a member's quick spell is cleared, or there is none to set
const PAGE_TURNS := [204, 205]      # a page of the Spellbook turns, one of the two
const CHEST := 208          # a chest opens
const SPELL_FAILS := 209    # a spell the game does not let be cast here
const HARP := 217           # sample for the music volume
const CHURCH := 218         # sample for the sound volume
const ENCOUNTER := 227      # an encounter breaks a rest
const BOOK_OPEN := 230      # a book opens: the Town Portal's
const BOOK_CLOSE := 231     # and it closes
const TELEPORT := 232       # a script moves the party within the map
const VOICE := 5044         # sample for the voice volume
const QUEST := 20001        # a question in the menu; a quest, an award, experience, food

const WALK_FIRST := 88      # the Walk sounds are 88-104 ...
const WALK_DIRT := 92       # ... ground without a kind sounds of dirt ...
const WALK_WOOD := 103      # ... floors indoors and everything built outdoors of wood
const RUN_LESS := 39        # the Run sound of a ground is this much lower than its Walk sound

const STEP_PAUSE := 0.5     # the game's 64 ticks: how long it waits before it listens for steps again
const MOVING := 1.0         # metres a second that count as walking
const CARRY := 45.0         # metres a sound in the world is heard over
const NEAR := 4.0           # metres within which it is at full strength

var game: Node
var silent := false         # the self-test: everything is noted, nothing reaches the speakers
var walking := true         # the Controls page's "Walksound"
var heard: Array[int] = []  # the sounds started, newest last
var step := 0               # the footstep sound that is sounding, 0 = none
var names := {}             # number -> the sound's name in the game's table

var _streams := {}
var _idle: Array[AudioStreamPlayer] = []
var _steps: AudioStreamPlayer
var _step_wait := 0.0


static func available() -> bool:
	return FileAccess.file_exists(DIR + "names.json")


func setup(g: Node) -> void:
	game = g
	var listed = JSON.parse_string(FileAccess.get_file_as_string(DIR + "names.json"))
	if listed is Dictionary:
		for id in listed:
			names[int(id)] = listed[id]
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	_steps = AudioStreamPlayer.new()
	_steps.name = "Steps"
	_steps.bus = BUS
	add_child(_steps)


## The Controls page's Sound Volume, 0-9, as a share of full strength.
func set_volume(share: float) -> void:
	var bus := AudioServer.get_bus_index(BUS)
	AudioServer.set_bus_mute(bus, share <= 0.0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(share, 0.0001)))


func has(id: int) -> bool:
	return names.has(id) and FileAccess.file_exists("%s%d.wav" % [DIR, id])


## The sound as Godot plays it, or null.  `around` = going round until it is stopped.
func stream(id: int, around := false) -> AudioStreamWAV:
	var key := id * 2 + int(around)
	if not _streams.has(key):
		var s: AudioStreamWAV = AudioStreamWAV.load_from_file("%s%d.wav" % [DIR, id]) if has(id) else null
		if s != null and around:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = s.data.size() / (4 if s.stereo else 2)       # 16 bits a sample
		_streams[key] = s
	return _streams[key]


## Play a sound as the interface does: not from any place.  `share` >= 0 plays it at that
## share of full strength instead of at the sound volume (the samples of the other volumes).
func play(id: int, share := -1.0) -> void:
	_note(id)
	var s := stream(id) if not silent else null
	if s == null:
		return
	var p: AudioStreamPlayer
	if _idle.is_empty():
		p = AudioStreamPlayer.new()
		add_child(p)
		p.finished.connect(func() -> void: _idle.append(p))
	else:
		p = _idle.pop_back()
	p.stream = s
	p.bus = BUS if share < 0.0 else &"Master"
	p.volume_db = 0.0 if share < 0.0 else linear_to_db(maxf(share, 0.0001))
	p.play()


## Play a sound once at a place of the current map, at `pitch` times its own.
func play_at(id: int, at: Vector3, pitch := 1.0) -> void:
	_note(id)
	var p := _in_world(id, false, game.level)
	if p != null:
		p.position = at
		p.pitch_scale = pitch
		p.finished.connect(p.queue_free)
		p.play()


## PlaySound of a script: from a place when it names one (game coordinates), else plain.
func script_sound(id: int, x: int, y: int) -> void:
	if x == 0 and y == 0:
		play(id)
	else:
		var at: Vector3 = game.level.g2w([x, y, 0])
		play_at(id, Vector3(at.x, game.player.global_position.y + 1.0, at.z))


## What a decoration sounds of, for as long as it stands there (a fountain, a campfire).
func ambient(id: int, on: Node3D) -> void:
	on.set_meta("sound", id)
	var p := _in_world(id, true, on)
	if p != null:
		p.position.y = 1.0
		p.play()


## A door that moved this tick.  While it is on its way its sound goes round; when it
## arrives the game plays the sound numbered one higher (the latch, the thud).
func door(level: Node, d: Dictionary, moving: bool) -> void:
	if d.get("silent", false) or d.faces.is_empty():
		return
	var id := int(level.info.get("door_sound", 300))
	var at: Vector3 = level.face_centre(d.faces[0])
	if moving:
		if not d.has("noise"):
			_note(id)
			d.noise = _in_world(id, true, level)
			if d.noise != null:
				d.noise.position = at
				d.noise.play()
		return
	if d.has("noise"):
		if d.noise != null and is_instance_valid(d.noise):
			d.noise.queue_free()
		d.erase("noise")
	play_at(id + 1, at)


func _in_world(id: int, around: bool, parent: Node) -> AudioStreamPlayer3D:
	var s := stream(id, around) if not silent else null
	if s == null or parent == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = BUS
	p.unit_size = NEAR
	p.max_distance = CARRY
	parent.add_child(p)
	return p


func _note(id: int) -> void:
	heard.append(id)
	if heard.size() > 64:
		heard.pop_front()


# ---- footsteps ------------------------------------------------------------------------------

## The game's rule (0x464c74 indoors, 0x466624 outdoors): every tick that its half-second
## wait has run out it looks whether the party is walking on something.  If it is, the
## ground's sound is kept going; if not, the sound is cut and the wait starts again.
func _physics_process(delta: float) -> void:
	if game == null or game.level == null or game.player == null:
		return
	_step_wait = maxf(_step_wait - delta, 0.0)
	if _step_wait > 0.0:
		return
	var id := step_now()
	if id == 0:
		step = 0
		_steps.stop()
		_step_wait = STEP_PAUSE
	elif step == 0 or not (silent or _steps.playing):
		step = id
		_note(id)
		if not silent:
			_steps.stream = stream(id)
			_steps.play()


## The footstep sound for what the party is doing now, 0 for none.
func step_now() -> int:
	var p: CharacterBody3D = game.player
	if not walking or p.frozen or p.flying or game.menu_open() or not p.is_on_floor():
		return 0
	if Vector2(p.velocity.x, p.velocity.z).length() < MOVING:
		return 0
	return ground_sound(p.global_position, Input.is_physical_key_pressed(KEY_SHIFT))


## The footstep sound of a place.  Outdoors the ground's own, by the map square (the
## routine at 0x46e380); on anything built, and everywhere indoors, that of wood.
func ground_sound(at: Vector3, running: bool) -> int:
	var level: Node = game.level
	var walk := WALK_WOOD
	if not level.inside and level.info.has("steps") and level.on_terrain(at):
		var square: int = level.square(at)
		walk = WALK_DIRT if square < 0 else WALK_FIRST + level.info.steps.unicode_at(square) - 65
	return walk - RUN_LESS if running else walk

