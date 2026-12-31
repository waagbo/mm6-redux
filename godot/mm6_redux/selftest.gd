extends RefCounted
## `-- --shots <dir>`: plays through a fixed route without input, checks what happened,
## saves screenshots to <dir>, prints one line per check, and quits (exit code 1 on failure).

const Sounds := preload("res://sounds.gd")
const Creatures := preload("res://creatures.gd")
const Missile := preload("res://missile.gd")

## Where New Sorpigal is seen from at each hour of the light, and towards what; y above the ground.
const LIGHT_VIEW := [Vector3(-60.0, 1.7, 100.0), Vector3(-160.0, 12.0, 104.0)]

const ANGELA_JOINS := 330       # the topic with which Angela Dawson (195) joins the party
const FIX_PRICES := 79          # the topic with which Lady Fleise gives the quest to fix the stable prices (116),
const FLEISE_PAYS := 80         # and the one that takes it back and pays
const STABLES := [48, 49, 50, 51, 52, 53, 54, 55, 56]
const SHIPS := [57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67]
const COUNCIL := 165            # the High Council in Free Haven, whose way on leads to the Oracle,
const ORACLE := 170             # and the Oracle's room, whose way on leads to the Control Center
const SEWER_HOUSES := [286, 290, 316, 323, 331, 528]    # over the Free Haven Sewer, each with a ladder down
const SLICKER := 304            # Slicker Silvertongue, the traitor on the council
const SHIELD := 499         # Lord Kilburn's Shield,
const HOURGLASS := 433      # and the Hourglass of Time, which two of the council quests ask for
## The topics that end the council quests: those of Wilbur Humphrey, Anthony Stone, Albert Newton, Osric Temper,
## Loretta Fleise and Erik Von Stromgard, and Slicker's own, once the party has the letter.
const COUNCIL_REWARDS := [11, 33, 52, 62, 80, 89, 380]

## Every creature of the game that carries an item: its map, its name, the item's number.
const CARRIERS := ["cd2 Lich King 159", "d02 Queen Spider 481", "d04 Fallen Defender 559", "d05 Snergle 498",
	"d12 Warlock 448", "d14 Ethric 464", "d17 Werewolf Leader 458", "pyramid Sentinel of Varn 575",
	"t7 Priest of Baa 492", "t7 Priest of Baa 567", "t8 Q 435", "zddb01 Longfang Witherhide 455", "zdwj02 Devil of Baa 506"]
const LAIR := "zddb01"  # the Dragon's Lair, where Longfang Witherhide lives
const NEXT_LAIR := "zddb02"     # an empty one
const CLAW := 455       # the Dragon Claw he carries
const CLAW_BIT := 185   # the quest bit that goes with it, "for the seer"
const OUTPOST := "zdwj02"       # the Devil's Outpost, where nobody lives but devils
const PLANS := 506      # the Devil Plans that the Devil of Baa carries
const PLANS_BIT := 184  # and their quest bit
## The seven kinds of creature that leave no body, by the numbers of their rows in the game's monster
## table: two of devils, Air, Fire and Water Elementals, Patrol Units and Sea Serpents.
const BODILESS := [25, 26, 27, 28, 29, 30, 49, 50, 51, 55, 56, 57, 58, 59, 60, 148, 149, 150, 151, 152, 153]
const POPPYSNAPS := 160 # one of New Sorpigal's 42 things on the ground, called "Herb",
const HERB := Vector2(-71.28, 179.52)   # and where it lies

const ALEXIS := 2           # members, by their number
const SERENA := 3
const PERCEPTION := 26      # the skill, by its place in the member record
const TEMPLE := "t7"        # the Superior Temple of Baa
const LETTER := 502         # the Letter from Zenofex in it

const BODY_HIGH := 0.2      # metres above the ground at which a body is looked at

const THURSDAY := 3.0 * 1440.0 + 9.0 * 60.0     # Thursday 4 January 1165, 9:00 am, as the clock has it

var g: Node
var dir: String
var failed := 0
var passed := 0
var stale := 0           # screenshots skipped because the window was not drawing
var forced := 0          # screenshots of a frame drawn on demand, the window being covered


func run(game: Node, out_dir: String) -> void:
	g = game
	dir = out_dir
	DirAccess.make_dir_recursive_absolute(dir)
	g.set_interface_visible(false)
	g.get_tree().create_timer(420.0).timeout.connect(func() -> void:
		print("SELFTEST timed out after %d passed, %d failed" % [passed, failed])
		g.get_tree().quit(2))
	Creatures.truce = true      # hostile creatures leave the party alone, but in the fighting checks
	await _frames(90)
	_check("stands on the ground at the start marker", g.player.is_on_floor())
	await _screen_frame()
	await _menus()
	await _sounds()
	await _snap("00_start")
	_odds()
	_population("oute3")
	var kinds := _kinds()
	_check("spawn points with a set strength give that strength (%d goblin C, %d mage C)" % [
		int(kinds.get("goblinc", 0)), int(kinds.get("peasantm2c", 0))],
		int(kinds.get("goblinc", 0)) >= 8 and int(kinds.get("peasantm2c", 0)) >= 8)
	var town: Array = g.level.population.duplicate()
	await _crowd("00_crowd")
	await _wandering()
	var from: Vector3 = g.player.global_position
	await _walk(3.0)
	_check("walks forward (%.1f m in 3 s)" % from.distance_to(g.player.global_position),
		from.distance_to(g.player.global_position) > 10.0)
	await _spell_looks()

	# ---- Goblinwatch is locked until the town hall clerk hands over the key
	await _aim_at_event(101, 3.0)
	_check("crosshair finds the Goblinwatch entrance", g.target() == 101)
	await _free_pointer()
	g.use()
	await _frames(30)
	_check("without the key the entrance stays shut", g.level.map == "oute3" and g.last_message != "")
	var hall := _event_entering(89)
	await _aim_at_event(hall, 3.0)
	_check("crosshair finds the town hall door", hall != 0 and g.target() == hall)
	await _opening_hours(hall)
	g.use()
	_check("using it opens the building panel", g.house.visible and g.house.house_id == 89)
	_check("the clerk is listed inside", g.house.residents().has(291))
	await _house_screen()
	g.house.talk(291)
	g.house.ask(0)
	_check("her first topic hands over the key and says something", g.items.has(489) and g.house.text() != "")
	var said: Dictionary = g.house.strip()
	_check("what she says is on the leather strip, inside the room (%d lines, %d high)" % [said.get("rows", []).size(), said.get("tall", 0)],
		not g.house.available() or (not said.is_empty() and said.rows.size() > 1 and said.tall <= g.house.VIEW.size.y))
	_check("the topic also starts a quest", g.qbits.has(83))
	g.set_interface_visible(true)
	await _snap("01_town_hall")
	g.set_interface_visible(false)
	if g.house.available():
		g.house.press(g.house.EXIT.get_center())        # the Exit button: first back to the room
		_check("Exit ends the conversation, the room stays", g.house.visible and g.house.chosen == -1 and g.house.text() == "")
		g.house.press(g.house.EXIT.get_center())
	else:
		g.house.close()
	_check("the panel closes", not g.house.visible and not g.player.frozen and g._view.visible and not g.framed)
	await _aim_at_event(101, 3.0)
	g.use()
	if g.house.available():
		var asked: bool = g.house.asking() and g.house.house_id == 171 and g.level.map == "oute3"
		_check("with the key the game asks before going in: the dungeon's own room, name and description (%s)" % g.house.hint(),
			asked and g.house.room.video == "d01" and g.house.hint() == "Enter Goblinwatch" and g.house._question().length() > 40
			and g.house.thing_at(g.house.YES.get_center()) == "yes" and g.house.thing_at(g.house.NO.get_center()) == "no")
		g.set_interface_visible(true)
		await _snap("01_goblinwatch_door")
		g.set_interface_visible(false)
		g.house.answer(false)
		await _frames(10)
		_check("Cancel leaves the party outside", not g.house.visible and g.level.map == "oute3")
		g.use()
		g.house.press(g.house.YES.get_center())
	await _frames(30)
	_check("with the key the entrance loads d01", g.level.map == "d01" and not g.items.has(489) and not g.house.visible)
	await _frames(60)
	_check("stands on the dungeon floor", g.player.is_on_floor())
	await _snap("02_d01_start")
	if g.overlay != null:
		_check("indoors the small map has the map's wall lines (%d)" % g.overlay.wall_count(),
			g.overlay.wall_count() > 500 and not g.overlay.has_chart())
		g.set_frame(true)
		await _snap("02_d01_frame")
		g.set_frame(false)
	_check("creatures with a model are 3D (%d models, %d sprites)" % [g.level.creatures.size(), g.level.sprite_count],
		g.models.is_empty() or g.level.creatures.size() > 0)
	_population("d01")
	await _crowd("02_d01_crowd")
	await _encounter_inside()

	# ---- first door: point, use, wait, walk through
	var key := _face_with_event(1, g.player.global_position)
	var c: Vector3 = g.level.face_centre(key)
	var n: Vector3 = g.level.face_normal(key)
	_stand(_floor(c + n * 2.2), c)
	await _frames(20)
	_check("crosshair finds door 1", g.target() == 1)
	var blocked_at: Vector3 = g.player.global_position
	await _walk(2.0)
	_check("the closed door blocks the way", (g.player.global_position - c).dot(n) > 0.2)
	_stand(blocked_at, c)
	if g.sounds != null:
		g.sounds.heard.clear()
	g.use()
	await _until_doors_rest(12.0)
	var d: Dictionary = g.level.door(1)
	if g.sounds != null:
		var moving := int(g.level.info.door_sound)
		_check("the door is heard on its way and when it arrives (%s, then %s)" % [
			g.sounds.names.get(moving, "?"), g.sounds.names.get(moving + 1, "?")],
			g.sounds.heard == [moving, moving + 1] and g.sounds.has(moving) and g.sounds.has(moving + 1)
			and not d.has("noise"))
	_check("door 1 slid its full distance (%.0f of %.0f)" % [d.dist, d.length], d.length > 0.0 and d.dist == d.length)
	await _walk(2.0)
	_check("the open door lets the player through", (g.player.global_position - c).dot(n) < -0.3)
	g.events.run(20)
	await _until_doors_rest(15.0)
	_check("switch event 20 moved doors 55 and 56",
		g.level.door(55).dist == g.level.door(55).length and g.level.door(56).dist == g.level.door(56).length)
	_check("switch face 2011 got its pressed texture", g.level.faces["2011"].tex == "t1swdu")
	g.events.run(41)
	_check("a chest opens with the game's sound of it", g.sounds == null or g.sounds.heard.back() == Sounds.CHEST)
	_check("chest 1 gives up its named item", g.last_message.begins_with("In the chest") and g.items.size() >= 2)
	g.events.run(41)
	_check("the chest is empty the second time", g.last_message == "The chest is empty.")
	g.events.run(51)
	if g.house.available():
		_check("a way out with no building behind it asks in the frame, the world still showing (%s)" % g.house._question(),
			g.house.asking() and g.house.house_id == 0 and not g.house.room.visible and g._view.visible
			and g.house.hint() == "Leave Goblinwatch" and g.house._question() == "Do you wish to leave Goblinwatch?")
		g.house.key(_key(KEY_Y))
	await _frames(120)
	_check("the exit door leads back to the town map", g.level.map == "oute3" and g.player.is_on_floor())
	# `town` holds the records the map was left with; each creature is put down where it started,
	# not where it had walked to.
	var same: bool = g.level.population.size() == town.size() and g.level.herd.all.size() == town.size()
	var walked := 0
	for k in mini(town.size(), g.level.herd.all.size()):
		var back: RefCounted = g.level.herd.all[k]
		same = same and town[k][0].monster == back.rec.monster and town[k][2].home == back.start
		walked += int(town[k][1] != town[k][2].home)
	_check("the town keeps the creatures it rolled, each back where it started (%d, %d of them had walked)" % [town.size(), walked], same)
	g.qbits[300] = ""       # as if the key had just been used again
	_through(101)
	await _frames(40)
	_check("back in d01, door 1 is still open", g.level.map == "d01" and g.level.door(1).dist == g.level.door(1).length)
	await _frame_time("d01")
	_through(51)
	await _frames(40)

	# ---- a fruit tree: a decoration with an event
	var tree := _board_with_event(111)
	_aim(tree + Vector3(2.5, 1.5, 0.0), tree + Vector3(0, 1.2, 0))
	await _frames(5)
	_check("crosshair finds the fruit tree", g.target() == 111)
	var food := int(g.party.Food)
	g.use()
	_check("picking it adds food and changes the tree's picture",
		int(g.party.Food) == food + 1 and g.level.sprite_swaps.has(298))
	await _snap("03_tree")

	# ---- Abandoned Temple
	_through(102)
	await _frames(90)
	_check("event 102 loads d02", g.level.map == "d02" and g.player.is_on_floor())
	g.events.run(11)
	await _frames(60)
	var want: Vector3 = g.level.g2w([247, 2331, -740])
	_check("the teleporter moves the player inside the map", g.level.map == "d02"
		and Vector2(g.player.global_position.x - want.x, g.player.global_position.z - want.z).length() < 1.0)
	key = _face_with_event(14, g.player.global_position)
	g.player.set_flying(false)
	g.player.global_position = g.level.face_centre(key) + Vector3(0, 0.1, 0)
	await _frames(30)
	_check("stepping on the trigger floor runs its event", g.qbits.has(32))
	_through(50)
	await _frames(120)
	_check("the temple exit leads back to the town map", g.level.map == "oute3" and g.player.is_on_floor())

	# ---- Gharik's Forge
	_through(103)
	await _frames(90)
	_check("event 103 loads d18", g.level.map == "d18")
	_check("stands on the forge floor", g.player.is_on_floor())
	await _snap("04_d18_start")
	await _creatures("05_d18_creature", 2)
	await _sides()
	await _frame_time("d18")
	await _laboratory_lever()
	_through(_event_leading_to("oute3"))
	await _frames(120)
	_check("the forge exit leads back to the town map", g.level.map == "oute3" and g.player.is_on_floor())
	await _snap("06_outside_forge")

	# ---- by boat to the Misty Islands, into its dungeon, and home again
	var dock := _event_entering(57)
	g.events.run(dock)
	_check("the ship opens as a building with a route", g.house.visible and g.house.house_id == 57
		and g.world.houses["57"].routes.size() == 1)
	await _timetable()
	g.team.rest_and_heal()
	for k in 2:         # two days without a rest since: Weak
		g.party.Food = g.team.day_passes(g.time, int(g.party.Food))
	var worn: bool = g.team.has(1, g.team.WEAK) and g.team.days_without_rest == 2
	var stores := int(g.party.Food)
	var left: float = g.time
	if g.house.available():
		var crew: Array = g.house.people()
		_check("its captain is there with the game's portrait, and offers the passage in the game's words (%s)"
			% (g.house.lines[0].text if not g.house.lines.is_empty() else "nothing"),
			crew.size() == 1 and crew[0].kind == "keeper" and crew[0].name == "Bryan" and g.house.chosen == 0
			and ResourceLoader.exists(g.house.FACE_DIR + crew[0].face + ".png")
			and g.house.lines.size() == 1 and g.house.lines[0].text == "3 days to Mist")
		g.house.press(g.house.lines[0].box.get_center())
	else:
		g.house.take(g.world.houses["57"].routes[0])
	await _frames(120)
	_check("the boat arrives at oute2", g.level.map == "oute2" and not g.house.visible)
	_check("stands on the ground on the Misty Islands", g.player.is_on_floor())
	_check("three days later at the same hour (%s), where the game lands the party and facing its way" % g.date(),
		g.weekday() == 4 and g.time >= left + 3.0 * g.DAY and g.time < left + 3.0 * g.DAY + 30.0 and _arrived(-4225, -14604, 0))
	_check("the voyage heals a party Weak from two days without a rest: no such day is counted on the way, no food eaten (%d days, food %d to %d)" % [
		g.team.days_without_rest, stores, int(g.party.Food)], worn and g.team.days_without_rest == 0 and int(g.party.Food) == stores
		and _worst_of_each().all(func(c: int) -> bool: return c == g.team.GOOD))
	_population("oute2")
	await _snap("07_oute2_start")
	_aim(g.player.global_position + Vector3(0, 60, 0), g.player.global_position + Vector3(30, 0, -60))
	await _frames(5)
	await _snap("08_oute2_above")
	_through(90)
	await _frames(90)
	_check("event 90 loads d07", g.level.map == "d07" and g.player.is_on_floor())
	await _snap("09_d07_start")
	await _creatures("10_d07_creature", 2)
	await _frame_time("d07")
	_through(_event_leading_to("oute2"))
	await _frames(120)
	_check("the outpost exit leads back to the islands", g.level.map == "oute2" and g.player.is_on_floor())
	await _snap("11_outside_outpost")
	await _frame_time("oute2")
	var boat := 0
	for id in g.world.houses:
		if g.world.houses[id].kind == "Boats" and _event_entering(int(id)) != 0:
			boat = int(id)
	g.events.run(_event_entering(boat))
	var routes: Array = g.world.houses[str(boat)].routes
	_check("the islands' boat has the game's routes (Castle Ironfist and Silver Cove, both built, and Bootleg Bay East)",
		g.house.visible and routes.size() == 3 and routes[0].map == "outd3" and routes[1].map == "outd1"
		and routes[2].map == "outd2" and routes[0].built and routes[1].built)
	_check("on Friday it sails only to Castle Ironfist (%s)" % [_lines()], g.weekday() == 4
		and _lines() == ["2 days to Castle Ironfist"])
	g.toggle_any_day()
	var all_days := _lines()
	g.qbits[179] = ""
	g.house.refresh()
	_check("every day (Shift+C) Silver Cove still waits for its quest bit 179, \"Visited D1\" (%s, then %s)" % [all_days, _lines()],
		all_days == ["2 days to Castle Ironfist", "2 days to Bootleg Bay East"]
		and _lines() == ["2 days to Castle Ironfist", "3 days to Silver Cove", "2 days to Bootleg Bay East"])
	g.qbits.erase(179)
	g.toggle_any_day()
	g.house.close()
	# The list is laid out and measured as a player sees it: with the interface shown.
	g.set_interface_visible(true)
	var shifted := _key(KEY_M)
	shifted.shift_pressed = true
	g._unhandled_input(shifted)
	var listed: Array = g.maps.listed() if g.maps != null else []
	var buttons: Array = []
	if g.maps != null:
		for grid in g.maps._groups.get_children():
			if grid is GridContainer:
				buttons.append_array(grid.get_children())
	var here: Array = buttons.filter(func(b): return b.text.ends_with("· here"))
	_check("Shift+M opens the viewer's list of the %d built maps over a world that stands still, outdoors first, this one marked (%s)" % [
		listed.size(), ", ".join(listed)], g.maps_open() and g._world.process_mode == Node.PROCESS_MODE_DISABLED
		and listed.size() == g.world.maps.size() and buttons.size() == listed.size() and String(listed[0]).begins_with("out")
		and here.size() == 1 and here[0].get_meta("map") == g.level.map)
	await _frames(2)
	var screen := Rect2(Vector2.ZERO, g.get_viewport().get_visible_rect().size)
	var scroll: Rect2 = g.maps._scroll.get_global_rect() if g.maps != null else Rect2()
	_check("the list fits the window, Close included, and shows the map the party is in, with the focus (the maps scroll within %s of %s)" % [
		scroll.size, screen.size],
		g.maps != null and scroll.size.y > 100.0 and screen.encloses(scroll) and screen.encloses(g.maps._close.get_global_rect())
		and here.size() == 1 and here[0].has_focus() and scroll.grow(1.0).encloses(here[0].get_global_rect()))
	if not buttons.is_empty():
		buttons[-1].grab_focus()
		await _frames(3)
		var last: Rect2 = buttons[-1].get_global_rect()
		_check("the focus scrolls the list: the last map's button comes into view (%s)" % buttons[-1].get_meta("map"),
			g.maps._scroll.get_global_rect().grow(1.0).encloses(last))
		if not here.is_empty():
			here[0].grab_focus()
		await _frames(3)
	var no_start: Array = g.world.maps.keys().filter(func(m):
		var scene = JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s/scene.json" % m))
		return scene == null or scene.get("start") == null)
	_check("every built map has a place to start: the game's Party Start, or where its events bring the party in (%d maps%s)" % [
		g.world.maps.size(), "; none in " + ", ".join(no_start) if not no_start.is_empty() else ""], no_start.is_empty())
	await _snap("12_map_list")
	g.set_interface_visible(false)
	var home: Array = buttons.filter(func(b): return b.get_meta("map") == "oute3")
	if not home.is_empty():
		home[0].pressed.emit()
	await _frames(120)
	_check("its New Sorpigal button brings the party home", g.level.map == "oute3" and not g.maps_open()
		and g._world.process_mode == Node.PROCESS_MODE_INHERIT)
	await _viewer_keys()
	await _town_portal()

	# ---- by coach to Castle Ironfist and back
	var stables := _event_entering(48)
	g.events.run(stables)
	_check("New Sorpigal's stables list Castle Ironfist", stables != 0 and g.house.visible and g.house.house_id == 48
		and g.world.houses["48"].routes.size() == 1 and g.world.houses["48"].routes[0].map == "outd3")
	_check("on Friday its coach leaves (%s)" % [_lines()], g.weekday() == 4 and _lines() == ["2 days to Castle Ironfist"])
	g.team.members[0].hp = 3
	g.team.members[1].recovery = 1000.0
	_take(0)
	await _frames(120)
	_check("the coach arrives at outd3", g.level.map == "outd3" and not g.house.visible)
	_check("the ride heals the party as a rest does and ends every member's recovery (hit points %s, recovery %s)" % [
		g.team.members.map(func(m): return int(m.hp)), g.team.members.map(func(m): return snappedf(m.recovery, 0.01))],
		g.team.members.all(func(m): return int(m.hp) == int(m.full_hp) and float(m.recovery) == 0.0))
	_check("on Sunday (%s), by Castle Ironfist's stables, facing the game's way" % g.date(),
		g.weekday() == 6 and _arrived(14317, 2696, 1024))
	_check("stands on the ground at Castle Ironfist", g.player.is_on_floor())
	_population("outd3")
	await _snap("13_outd3_start")
	_aim(g.player.global_position + Vector3(0, 60, 0), g.player.global_position + Vector3(-60, 0, -30))
	await _frames(5)
	await _snap("14_outd3_above")
	await _creatures("15_outd3_creature", 3)
	if g.overlay != null:
		_check("its small map has the map's picture", g.overlay.has_chart())
		g.place(g.entry)
		g.set_frame(true)
		await _frames(20)
		await _snap("16_outd3_frame")
		g.set_frame(false)
	if g.house.available():
		g.events.run(43)        # the castle's gate
		var gate: bool = g.house.asking() and g.house.house_id == 153 and g.house.room.visible
		g.house.answer(true)
		_check("the castle's gate asks, and Yes leads on into the throne room (building %d)" % g.house.house_id,
			gate and g.house.visible and not g.house.asking() and g.house.house_id == 154 and g.level.map == "outd3")
		g.set_interface_visible(true)
		await _snap("16_throne_room")
		g.set_interface_visible(false)
		g.house.close()
	# A doorway into a dungeon that is not built: d03 left out of a copy of the map list, for one use.
	var maps: Dictionary = g.world.maps
	g.world.maps = maps.duplicate()
	g.world.maps.erase("d03")
	_through(_event_leading_to("d03"))
	await _frames(30)
	g.world.maps = maps
	_check("a dungeon that is not built says so and leaves the party where it is",
		g.level.map == "outd3" and g.last_message.contains("not part of this build"))
	await _castle_dungeons()
	_check("the Zephyr sails to New Sorpigal and to the Misty Islands", _event_entering(58) != 0
		and g.world.houses["58"].routes[0].map == "oute3" and g.world.houses["58"].routes[1].map == "oute2")
	await _frame_time("outd3")
	await _bootleg_bay()
	var coach := _event_entering(49)
	g.events.run(coach)
	_check("the Castle Ironfist stables list New Sorpigal", coach != 0 and g.house.visible and g.house.house_id == 49
		and g.world.houses["49"].routes[0].map == "oute3" and g.world.houses["49"].routes[0].built)
	_check("on Wednesday its coach goes only to New Sorpigal (Free Haven on Tuesdays and Saturdays, the Arena on Sundays) (%s)"
		% [_lines()], g.weekday() == 2 and _lines() == ["2 days to New Sorpigal"])
	_take(0)
	await _frames(120)
	_check("the coach brings the party back to New Sorpigal", g.level.map == "oute3" and g.player.is_on_floor())
	_check("on Friday (%s), by New Sorpigal's stables, facing the game's way" % g.date(),
		g.weekday() == 4 and _arrived(-10464, -9386, 0))
	await _frame_time("oute3")

	print("SELFTEST %d passed, %d failed, %d screenshots skipped (window not drawing)" % [passed, failed, stale])
	g.get_tree().quit(1 if failed > 0 else 0)


## The five dungeons whose doorways are on Castle Ironfist's map.  Run on outd3; ends there.
func _castle_dungeons() -> void:
	await _dungeons("outd3", ["d03", "d05", "d06", "d11", "t1"], "17")
	# Sharry was found on the first visit: the hideout shows the barrels its script keeps for then.
	_through(_event_leading_to("d03"))
	await _frames(90)
	var shown := true
	for index in range(52, 58):
		shown = shown and g.level._board_by_index[index].visible \
			and g.level._board_shapes[index].all(func(cs): return not cs.disabled)
	_check("back in the hideout after the rescue, its script shows the six barrels, and they stand in the way", shown)
	_through(_event_leading_to("outd3"))
	await _frames(120)


## The dungeons whose doorways are on the map `home`.  Each is entered through its doorway
## (the game asks first), its creatures are put down, one thing that is its own is tried,
## and its exit leads back out to the place on `home` the game gives.  Pictures are named
## `<shot>_<dungeon>_...`.  Run on `home`; ends there.
func _dungeons(home: String, stems: Array, shot: String) -> void:
	var place := str(g.world.maps.get(home, home))
	for stem in stems:
		var way := _event_leading_to(stem)
		_through(way)
		await _frames(90)
		var title := str(g.world.maps.get(stem, stem))
		_check("the doorway of event %d leads into %s (%s)" % [way, title, stem],
			g.level.map == stem and g.player.is_on_floor())
		_population(stem)
		await _snap("%s_%s_start" % [shot, stem])
		await _creatures("%s_%s_creature" % [shot, stem], 2)
		g.place(g.entry)
		await _frames(10)
		match stem:
			"d03":
				await _shadow_guild()
			"d05":
				_gold_vein()
			"d06":
				await _lift_lever()
			"d11":
				_crystal_chest()
			"t1":
				await _four_doors()
			"d04":
				await _fire_lord()
			"t2":
				_evil_crystal()
			"t3":
				await _sherell()
			"t4":
				_temple_of_the_sun()
		await _frame_time(stem)
		var out := _event_leading_to(home)
		var to := _move_of(out)
		_through(out)
		await _frames(120)
		var want: Vector3 = g.level.g2w([to.get("x", 0), to.get("y", 0), to.get("z", 0)])
		var off: Vector3 = g.player.global_position - want
		_check("%s's exit leads back to %s, where the game puts the party (%.1f m off)" % [
			title, place, Vector2(off.x, off.z).length()],
			g.level.map == home and g.player.is_on_floor() and Vector2(off.x, off.z).length() < 1.0)


## Bootleg Bay and the four dungeons whose doorways are on its map, by ship: the Zephyr
## from Castle Ironfist to Bootleg Bay East (after two days' wait for its Tuesday), the
## Tsunami along the coast to Bootleg Bay West on the same map, and the Valkyrie back.
## Run on outd3 on a Sunday; ends there on the Wednesday after.
func _bootleg_bay() -> void:
	var sorry: String = g.house._texts.get("another_day", "Sorry, come back another day")
	var shift_c := _key(KEY_C)
	shift_c.shift_pressed = true
	g.events.run(_event_entering(58))
	_check("on Sunday the Zephyr does not sail (%s)" % [_lines()], g.house.visible and g.weekday() == 6 and _lines() == [sorry])
	g.pass_time(2.0 * g.DAY)        # the party waits two days
	g.house.refresh()
	_check("on Tuesday it sails to New Sorpigal and to Bootleg Bay East (%s)" % [_lines()],
		_lines() == ["2 days to New Sorpigal", "3 days to Bootleg Bay East"])
	_take(1)
	await _frames(120)
	_check("the Zephyr takes the party to Bootleg Bay", g.level.map == "outd2" and g.player.is_on_floor())
	_check("on Friday (%s), at the dock of Bootleg Bay East, facing the game's way" % g.date(),
		g.weekday() == 4 and _arrived(6923, 11118, 512))
	_population("outd2")
	await _snap("18_outd2_start")
	_aim(g.player.global_position + Vector3(0, 60, 0), g.player.global_position + Vector3(30, 0, -60))
	await _frames(5)
	await _snap("18_outd2_above")
	await _creatures("18_outd2_creature", 3)
	if g.overlay != null:
		_check("Bootleg Bay's small map has the map's picture", g.overlay.has_chart())
	g.place(g.entry)
	await _frames(10)
	# The Circus stands here only in the last month of the year (DayOfYear 308 to 335).
	g.events.run(14)
	_check("out of its season the Circus has moved on (%s)" % g.last_message,
		g.last_message.contains("The Circus has moved") and not g.house.visible)
	# The Fountain of Magic, while Albert Newton's quest to drink from it (111) is open:
	# the quest is marked done (236) and Albert gets the topic that rewards it.
	var had: bool = g.qbits.has(111)
	var topics: Array = g.topics_of(5).duplicate()
	g.qbits[111] = "Drink from the Fountain of Magic"
	g.events.run(220)
	_check("drinking from the Fountain of Magic with Albert Newton's quest open marks it done and gives him his next topic",
		g.qbits.has(236) and g.topics_of(5)[1] == 58)
	g.qbits.erase(236)
	if not had:
		g.qbits.erase(111)
	for i in topics.size():
		g.set_topic(5, i, int(topics[i]))
	await _frame_time("outd2")
	# The Tsunami sails along the coast, on the map the party is in: it only moves the party.
	var bay: Node3D = g.level
	g.events.run(_event_entering(66))
	_check("the Tsunami sails to Bootleg Bay West on Mondays and Wednesdays, not on Friday (%s)" % [_lines()],
		g.house.visible and _lines() == [sorry])
	g._unhandled_input(shift_c)
	_check("with Shift+C it does (%s)" % [_lines()], g.any_day and _lines() == ["1 days to Bootleg Bay West"])
	_take(0)
	await _frames(60)
	_check("a route within the map moves the party on it, without loading it again: on Saturday (%s), at Bootleg Bay West, facing the game's way"
		% g.date(), g.level == bay and g.level.map == "outd2" and g.weekday() == 5 and _arrived(875, 3945, 1024)
		and g.player.is_on_floor() and not g.house.visible)
	g._unhandled_input(shift_c)
	_check("Shift+C outside a building: back to the timetable", not g.any_day)
	await _dungeons("outd2", ["d04", "t2", "t3", "t4"], "19")
	# Home by the Valkyrie, which sails on Tuesdays and Thursdays: on Saturday with Shift+C.
	g.events.run(_event_entering(67))
	_check("on Saturday the Valkyrie does not sail to Castle Ironfist (%s)" % [_lines()], g.house.visible and _lines() == [sorry])
	g._unhandled_input(shift_c)
	_take(0)
	await _frames(120)
	g._unhandled_input(shift_c)
	_check("with Shift+C it does: four days later, on Wednesday (%s), at Castle Ironfist's dock, facing the game's way"
		% g.date(), not g.any_day and g.level.map == "outd3" and g.player.is_on_floor() and g.weekday() == 2
		and _arrived(21141, 8191, 1024))


## Hall of the Fire Lord: its doors are warded until both wards have been broken with amber;
## and its teleporters move the party within the map.
func _fire_lord() -> void:
	g.events.run(10)
	_check("a warded door stays shut without amber (%s)" % g.last_message,
		g.last_message.contains("warded") and g.level.door(10).target == 0.0)
	var to := _move_of(28)
	g.events.run(28)
	await _frames(30)
	var want: Vector3 = g.level.g2w([to.x, to.y, to.z])
	var off: Vector3 = g.player.global_position - want
	_check("a teleporter moves the party within the map (%.1f m off)" % Vector2(off.x, off.z).length(),
		g.level.map == "d04" and Vector2(off.x, off.z).length() < 1.0)
	g.place(g.entry)
	await _frames(10)


## Temple of the Fist: the evil crystal, once destroyed, is gone and its quest bit set.
func _evil_crystal() -> void:
	var seen: bool = g.level._board_by_index[25].visible
	g.events.run(9)
	_check("the evil crystal is destroyed and gone (%s)" % g.last_message,
		seen and not g.level._board_by_index[25].visible and g.qbits.has(21))


## Temple of Tsantsa: the cell stays locked without its key; on the floor where Sherell
## Ivanaveh is held she speaks and joins the party.
func _sherell() -> void:
	g.events.run(19)
	_check("the cell is locked without its key (%s)" % g.last_message, g.last_message.contains("locked"))
	var key := _face_with_event(30, g.player.global_position)
	g.player.set_flying(false)
	g.player.global_position = g.level.face_centre(key) + Vector3(0, 0.1, 0)
	await _frames(30)
	_check("on the floor where Sherell is held she speaks and joins the party (%s)" % g.last_message,
		key != "" and g.qbits.has(6) and _who_is_along().has(155) and g.last_message.contains("Sherell"))
	g.place(g.entry)
	await _frames(10)


## Temple of the Sun: on entering, its script compares the hour with values no hour has, so
## it takes its night branch, as in the game: two lights out and the night sky in the window
## of face 79.  Its cabinet holds the Sacred Chalice.
func _temple_of_the_sun() -> void:
	var lights: Array = g.level._light_nodes
	_check("its script puts out two of its %d lights and shows the night sky" % lights.size(),
		lights.size() > 2 and not lights[0].visible and not lights[1].visible and lights[2].visible
		and str(g.level.faces.get("79", {}).get("tex", "")).to_lower() == "sky_nit1")
	g.events.run(13)
	_check("its cabinet holds the Sacred Chalice (%s)" % g.last_message.replace("\n", ", "),
		g.items.has(434) and g.qbits.has(188))


## The MoveToMap of event `event` of the current map, or {}.
func _move_of(event: int) -> Dictionary:
	for o in g.level.info.events.get(str(event), {ops = []}).ops:
		if o.op == "MoveToMap":
			return o
	return {}


## Shadow Guild Hideout: six barrels the map keeps hidden (the decoration flag 0x20) until a
## script shows them; and Sharry, who joins the party on the floor where she is held.
func _shadow_guild() -> void:
	var hidden := true
	for index in range(52, 58):
		hidden = hidden and not g.level._board_by_index[index].visible \
			and g.level._board_shapes[index].all(func(cs): return cs.disabled)
	_check("the six barrels the map keeps hidden are neither seen nor in the way", hidden)
	var key := _face_with_event(22, g.player.global_position)
	g.player.set_flying(false)
	g.player.global_position = g.level.face_centre(key) + Vector3(0, 0.1, 0)
	await _frames(30)
	_check("on the floor where Sharry is held she speaks and joins the party (%s)" % g.last_message,
		g.qbits.has(12) and _who_is_along().has(193) and g.last_message.contains("Sharry"))
	g.place(g.entry)
	await _frames(10)


## Gharik's Forge: the lever of the door to the laboratory (event 16) wants the Key to Gharik's
## Laboratory, and takes it.  Without the key neither the door (30) nor the lever itself (29) moves.
func _laboratory_lever() -> void:
	var key := 487
	g.items.erase(key)
	await _aim_at_event(16, 1.5)
	_check("the crosshair finds the lever of the laboratory (%d)" % g.target(), g.target() == 16)
	var seen: Array = []
	for carried in [false, true]:
		if carried:
			g.items[key] = "Key to Gharik's Laboratory"
		var bits: Array = g.qbits.keys()
		g.clear_message()
		g.last_message = ""
		g.use()
		await _until_doors_rest(12.0)
		seen.append([g.last_message, [29, 30].map(func(id: int) -> bool: return g.level.door(id).dist > 0.0),
			g.items.has(key), g.qbits.keys() == bits])
	_check("without its key it says that the door is locked and does nothing else, with it the door opens and the key is gone (%s)" % [seen],
		seen == [["The Door is locked", [false, false], false, true], ["You hand over: Key to Gharik's Laboratory.", [true, true], false, false]])
	g.qbits.erase(376)
	for id in [29, 30]:
		g.level.door_set(id, 0)
	await _until_doors_rest(12.0)


## Snergle's Caverns: a gold vein gives 1 to 400, 600 or 800 gold (Add GoldRandom), or
## caves in, once with 1000 gold; either way it is mined out and shows bare rock.
func _gold_vein() -> void:
	var gold := int(g.party.get("Gold", 0))
	g.events.run(10)
	var got := int(g.party.get("Gold", 0)) - gold
	var caved: bool = g.last_message.contains("Cave-in")
	_check("a gold vein gives gold or caves in (%+d gold%s), and is mined out" % [got, ", cave-in" if caved else ""],
		((got >= 1 and got <= 800 and not caved) or (caved and (got == 0 or got == 1000)))
		and int(g.level.vars.get("MapVar11", 0)) == 1 and g.level.faces["204"].tex == "t3ll6")
	gold = int(g.party.get("Gold", 0))
	g.events.run(10)
	_check("a vein is mined once", int(g.party.get("Gold", 0)) == gold)


## Dragoons' Caverns: the lift starts at the top (its door is open in the map's saved
## state); the lever sends it down, moves itself, and switches the seam above the shaft to
## let the party through (SetFacetBit 0x20000000); again, back up.
func _lift_lever() -> void:
	var lift: Dictionary = g.level.door(12)
	_check("the lift starts at the top, as the map keeps it", lift.dist == lift.length)
	g.events.run(12)
	await _until_doors_rest(15.0)
	_check("the lever sends the lift down, moves itself, and opens the seam above the shaft",
		lift.dist == 0.0 and g.level.door(13).dist == g.level.door(13).length
		and g.level.facet_bits.get("2667", {}).get(0x20000000, false))
	g.events.run(12)
	await _until_doors_rest(15.0)
	_check("pulled again, it brings the lift back up and closes the seam",
		lift.dist == lift.length and not g.level.facet_bits["2667"][0x20000000])


## Corlagon's Estate: the chest with the Crystal of Terrax, the artifact Albert Newton asks for.
func _crystal_chest() -> void:
	g.events.run(50)
	_check("the chest of event 50 holds the Crystal of Terrax (%s)" % g.last_message.replace("\n", ", "),
		g.items.has(457) and g.qbits.has(186))


## Temple of Baa: four doors that open only when used in the order of the signs' riddle
## (22, 19, 21, 20); one out of turn zaps the party and starts the order again.
func _four_doors() -> void:
	g.events.run(19)
	_check("a door of the four used out of turn zaps the party (%s)" % g.last_message, g.last_message.contains("Zap!"))
	for e in [22, 19, 21]:
		g.events.run(e)
	_check("the first three in turn only click", g.last_message.contains("clicks") and g.level.door(20).target == 0.0)
	g.events.run(20)
	await _until_doors_rest(15.0)
	var open := true
	for d in [19, 20, 21, 22]:
		open = open and g.level.door(d).dist == g.level.door(d).length
	_check("the fourth in turn opens all four", open)


## `-- --creatures <dir>`: one screenshot of each kind of creature in every built map.
func creatures_only(game: Node, out_dir: String) -> void:
	g = game
	dir = out_dir
	DirAccess.make_dir_recursive_absolute(dir)
	g.set_interface_visible(false)
	for map in g.world.maps:
		if g.level.map != map:
			g.enter(map, {})
		await _frames(30)
		print("%s: %d models, %d sprites" % [map, g.level.creatures.size(), g.level.sprite_count])
		_population(map)
		print("  ", _kinds())
		await _creatures(map, 8)
	print("%d screenshots skipped (window not drawing)" % stale)
	g.get_tree().quit()


## `-- --terrain <dir>`: the map the viewer starts in (`--map <name>` for another) with the
## game's ground and with the high resolution one: the same views of both, and checks that
## the high resolution ground can be stood on.  New Sorpigal has views chosen by hand; any
## other map is looked at from the places tools/hd_terrain.py picked for it.
func terrain_only(game: Node, out_dir: String) -> void:
	g = game
	dir = out_dir
	DirAccess.make_dir_recursive_absolute(dir)
	g.set_interface_visible(false)
	g.get_tree().create_timer(240.0).timeout.connect(func() -> void:
		print("SELFTEST timed out after %d passed, %d failed" % [passed, failed])
		g.get_tree().quit(2))
	Creatures.calm = true       # this run compares where the creatures stand on either ground
	await _frames(60)
	var map: String = g.level.map
	_check("%s has high resolution terrain" % map, g.Level.Terrain.available(map))
	if failed > 0:
		g.get_tree().quit(1)
		return
	# [name, eye x, metres above the ground, eye z, look-at x, metres above the ground, z]
	var views := [
		["town", -97.0, 14.0, 128.0, -97.0, 1.0, 72.0],
		["road", -70.0, 1.7, 104.8, -130.0, 0.3, 104.8],
		["edge", -99.5, 1.7, 114.0, -105.0, 0.0, 108.5],
		["wall", -19.0, 1.7, 103.5, -30.0, 0.6, 99.3],      # where the town wall ends on a slope
		["button", -67.0, 1.4, 94.2, -64.3, 1.1, 92.24],    # the dragon tower's button, beside a rounded corner
		["shore", 21.0, 2.2, 78.0, 32.0, 0.0, 100.0],
		["rim", 33.0, 1.7, 113.0, 26.0, 0.0, 106.0],
		["bay", 5.0, 16.0, 60.0, 60.0, 0.0, 100.0],
		["hills", -205.0, 9.0, 55.0, -300.0, 14.0, 10.0],
		["river", -168.0, 12.0, 20.0, -150.0, 0.0, 80.0],
		["island", 150.0, 30.0, 175.0, 205.0, 8.0, 200.0],
		["above", -60.0, 170.0, 260.0, -70.0, 0.0, 60.0],
	]
	if map != "oute3":
		views = g.Level.Terrain.open(map).meta.get("views", [])
	# One of each kind of building that is drawn again for this ground, as b_<kind>.
	var remade: Dictionary = g.Level.Terrain.open(map).shapes
	var kinds := {}
	for shape_name in remade:
		var node := g.level.get_node("Map").find_child(shape_name, true, false) as MeshInstance3D
		var kind: String = "b_" + shape_name.get_slice("_", 2).to_lower()
		if node == null or kinds.has(kind):
			continue
		kinds[kind] = true
		var box: AABB = node.global_transform * node.get_aabb()
		var c := box.get_center()
		var d := maxf(box.size.x, box.size.z) * 0.8 + 3.0
		var up: float = c.y - g.level.ground_height(c.x, c.z)
		views.append([kind, c.x + d, 1.7, c.z + d * 0.7, c.x, up, c.z])
	var only := OS.get_cmdline_user_args().find("--only")       # `--only <start of a view's name>`: just those views
	if only >= 0:
		var wanted: String = OS.get_cmdline_user_args()[only + 1]
		views = views.filter(func(v: Array) -> bool: return String(v[0]).begins_with(wanted))
	if g.level.ground != null:      # the viewer starts on the high resolution ground: begin from the game's
		g.switch_terrain()
		await _frames(40)
	var town: Array = g.level.population.duplicate()
	for high in [false, true]:
		if g.Level.hd_terrain != high:
			g.switch_terrain()
			await _frames(40)
		var tag := "hd" if high else "game"
		_check("%s ground is shown" % ("high resolution" if high else "the game's"),
			(g.level.ground != null) == high)
		_population("%s, %s ground" % [map, tag])
		_check("the creatures are the same ones (%d)" % town.size(), g.level.population.size() == town.size())
		if high:
			_ground_agrees()
			_buildings_remade()
		g.place(g.entry)
		await _frames(40)
		_check("stands on the ground at the start marker", g.player.is_on_floor())
		await _snap("%s_start" % tag)
		var from: Vector3 = g.player.global_position
		await _walk(3.0)
		_check("walks forward (%.1f m in 3 s)" % from.distance_to(g.player.global_position),
			from.distance_to(g.player.global_position) > 10.0)
		for v in views:
			var eye := Vector3(v[1], g.level.ground_height(v[1], v[3]) + v[2], v[3])
			var at := Vector3(v[4], g.level.ground_height(v[4], v[6]) + v[5], v[6])
			_aim(eye, at)
			await _frames(12)
			await _snap("%s_%s" % [tag, v[0]])
		if map == "oute3":
			await _aim_at_event(101, 14.0)
			await _frames(10)
			await _snap("%s_hillside" % tag)
		await _frame_time("%s, %s ground" % [map, tag])
	g.switch_terrain()
	await _frames(40)
	var back := true
	for k in mini(town.size(), g.level.population.size()):
		back = back and town[k][1].distance_to(g.level.population[k][1]) < 0.01
	_check("switching back puts every creature where it was", back and g.level.ground == null)
	print("SELFTEST %d passed, %d failed, %d screenshots skipped (window not drawing)" % [passed, failed, stale])
	g.get_tree().quit(1 if failed > 0 else 0)


## The buildings drawn again for the high resolution ground (tools/hd_buildings.py): each is
## shown in its new shape, and is walked into in the game's own.
func _buildings_remade() -> void:
	var remade: Dictionary = g.level.ground.shapes
	var models := 0
	var shown := 0
	var solid := 0
	var faces := 0
	var faces_shown := 0
	var game_map: Node = (load("res://assets/%s/map.gltf" % g.level.map) as PackedScene).instantiate()
	for shape_name in remade:
		if shape_name.begins_with("face_"):
			faces += 1
			var f: Dictionary = g.level.faces.get(shape_name.trim_prefix("face_").replace("_", "."), {})
			faces_shown += int(not f.is_empty() and f.mesh != null and f.mesh.mesh == remade[shape_name])
			continue
		models += 1
		var node := g.level.get_node("Map").find_child(shape_name, true, false) as MeshInstance3D
		if node == null:
			continue
		shown += int(node.mesh == remade[shape_name])
		var body := g.level.get_node("Solid").find_child(shape_name, true, false) as CollisionShape3D
		var own := game_map.find_child(shape_name, true, false) as MeshInstance3D
		solid += int(body != null and own != null
			and (body.shape as ConcavePolygonShape3D).get_faces().size() == own.mesh.get_faces().size())
	game_map.free()
	_check("%d buildings are drawn in the shape made for this ground" % models, models == shown)
	_check("and are walked into in the game's own shape", models == solid)
	_check("%d of their faces with an event are drawn round as well" % faces, faces == faces_shown)


## The collision shape of the high resolution ground against the heights it was made from.
func _ground_agrees() -> void:
	var t: RefCounted = g.level.ground
	var worst := 0.0
	var seen := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		var x: float = t.origin.x + rng.randf() * t.extent
		var z: float = t.origin.y + rng.randf() * t.extent
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -50.0, z), g.level.L_TERRAIN)
		var hit: Dictionary = g.level.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			continue
		seen += 1
		worst = maxf(worst, absf(hit.position.y - t.height(x, z)))
	_check("the ground's collision shape follows its heights (%d places, off by at most %.3f m)" % [seen, worst],
		seen > 350 and worst < 0.12)


# ---- helpers -------------------------------------------------------------------------

## The game's screen frame at the start of New Sorpigal: where it sits in the window and
## what it shows.  The rest of the run is without it, as before.
func _screen_frame() -> void:
	var o: Control = g.overlay
	_check("the build has the game's screen frame", o != null)
	if o == null:
		return
	g.set_frame(true)
	g.set_interface_visible(true)
	await _frames(3)
	var win: Vector2 = g.get_viewport().get_visible_rect().size
	var view: Rect2 = g.view_rect()
	_check("the frame is as tall as the window and the world fills its opening (%s in %s)" % [view, win],
		is_equal_approx(o.unit, minf(win.x / 640.0, win.y / 480.0)) and Rect2(Vector2.ZERO, win).encloses(view)
		and absf(view.size.x - (462.0 + o.wide) * o.unit) <= 1.0 and absf(view.size.y - 346.0 * o.unit) <= 1.0
		and Vector2(g.player.get_viewport().size) == view.size)
	# Other window shapes, laid out without changing the window.
	var square: Rect2 = o.fit(Vector2(1280.0, 960.0))
	var as_game: bool = o.wide == 0.0 and o.origin == Vector2.ZERO and square == Rect2(14.0, 14.0, 924.0, 692.0)
	o.fit(Vector2(1400.0, 960.0))
	_check("a 4:3 window has the game's own screen; one a little wider keeps it, with bars beside it",
		as_game and o.wide == 0.0 and o.origin == Vector2(60.0, 0.0))
	var wide: Rect2 = o.fit(Vector2(1920.0, 1080.0))
	var opening := Rect2(8.0, 8.0, 460.0 + o.wide, 344.0)
	_check("a 16:9 window is filled: the opening grows by %d, the portraits stay in its middle" % o.wide,
		o.wide == 212.0 and absf(o.origin.x) <= o.unit and absf(wide.size.x - (462.0 + o.wide) * o.unit) <= 1.0
		and absf(o.plate().get_center().x - opening.get_center().x) <= 1.0)
	o.fit(Vector2(3840.0, 1080.0))
	var filled: bool = absf(o.origin.x) <= o.unit and o.wide < o.widest()
	o.fit(Vector2(5760.0, 1080.0))
	_check("a 32:9 window is filled too, and past the widest the build allows for (%d) there are bars" % (640 + int(o.widest())),
		filled and o.wide == o.widest() and o.origin.x > 100.0)
	g.set_original_shape(true)
	o.fit(Vector2(1920.0, 1080.0))
	var kept: bool = o.wide == 0.0 and o.origin == Vector2(240.0, 0.0) and is_equal_approx(o.unit, 2.25)
	g.set_frame(false)
	var bare: Rect2 = g.view_rect()
	g.set_frame(true)
	g.set_original_shape(false)
	_check("the game's 4:3 can be kept in a wide window (O), with the frame and without it",
		kept and absf(bare.size.x / bare.size.y - 4.0 / 3.0) < 0.01 and not o.original)
	g._fit()
	var names: Array = []
	for p in g.world.party:
		names.append(p.name)
	_check("the portraits are the game's starting party (%s)" % ", ".join(names),
		names == ["Roderick", "Alexis", "Serena", "Zoltan"])
	_check("outdoors the small map has the map's picture", o.has_chart() and o.wall_count() == 0)
	_check("the party starts facing north (compass %s, arrow %d)" % [o.facing(), o.arrow(o.heading())],
		o.facing() == "N" and o.arrow(o.heading()) == 2 and is_equal_approx(o.compass_x(o.heading()), 209.0))
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	g.player.rotation.y = -PI / 2.0
	# The strip repeats after 240 pixels: a hair short of a full turn shows the same as none.
	_check("turned east, the compass and the arrow follow", o.facing() == "E" and o.arrow(o.heading()) == 8
		and absf(fposmod(o.compass_x(o.heading()) - 269.0 + 120.0, 240.0) - 120.0) < 0.01)
	await _aim_at_event(101, 3.0)
	await _drawn(3)
	var hint: String = g.level.info.events["101"].hint
	_check("the status bar names what the crosshair is on (%s)" % o.status, hint != "" and o.status == hint)
	await _snap("00_frame_entrance")
	g.say("The chest is empty.")
	await _drawn(2)
	_check("a one-line message takes the status bar", o.status == "The chest is empty.")
	g.show_party()
	await _drawn(2)
	_check("a long message stays over the world and leaves the bar to the name", o.status == hint)
	var listed: String = g.last_message
	var wanted := ["Roderick, Paladin, level 1", "Might 17, Intellect 5, Personality 15, Endurance 15, Accuracy 15, Speed 13, Luck 6",
		"Sword Normal 1, Shield Normal 1, Chain Normal 1, Spirit Normal 1", "Knows Spirit Arrow",
		"Alexis, Archer, level 1", "Axe Normal 1, Bow Normal 1, Air Normal 1, Perception Normal 1", "Knows Wizard Eye",
		"Serena, Cleric, level 1", "Mace Normal 1, Mind Normal 1, Body Normal 1, Meditation Normal 1", "Knows Meditation, Cure Weakness",
		"Zoltan, Sorcerer, level 1", "Dagger Normal 1, Fire Normal 1, Water Normal 1, Meditation Normal 1", "Knows Torch Light, Awaken"]
	var missing := wanted.filter(func(w: String) -> bool: return not listed.contains(w))
	_check("Shift+Tab lists each member's record: stats, skills with mastery, the spells it knows%s" % (
		"" if missing.is_empty() else " (missing: %s)" % "; ".join(missing)), missing.is_empty())
	await _party_list("00_party_list", 12)
	_check("once it is gone the keys' text is back", g._hud.visible and not g._message.visible)
	var was: int = o.zoom[false]
	o.step_zoom(1)
	o.step_zoom(5)
	var far: int = o.zoom[false]
	o.step_zoom(-5)
	_check("the small map zooms in the game's steps and stops at the ends", was == 512 and far == 2048 and o.zoom[false] == 512)
	g.player.set_flying(false)
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO
	await _frames(20)
	await _snap("00_frame")
	await _party_focus(o)
	await _combat(o)
	await _creature_info(o)
	await _on_foot()
	await _rest(o)
	await _encounters(o)
	await _weak_and_asleep(o)
	await _days_without_rest(o)
	await _scripts_on_members(o)
	await _calendar(o)
	await _timers(o)
	await _nicolai_slips_away()
	_several_with_the_party()
	await _price_fixing()
	await _council_door()
	await _refills()
	await _carried_items()
	await _no_body(o)
	await _superior_temple()
	await _on_the_ground(o)
	await _sky_by_day(o)
	await _light(o)
	await _spellbook(o)
	await _every_spell(o)
	_perception()
	await _active_spells(o)
	g.set_interface_visible(false)
	g.set_frame(false)
	await _frames(2)


## The selected member and the gems (party.gd): the gold frame goes round the face that
## is chosen with 1-4, Tab or a click, only a member who is ready can be chosen, and the
## gems show green, yellow or red for the hostile creatures near.  Run with the frame on.
func _party_focus(o: Control) -> void:
	var t: RefCounted = g.team
	var keep: Vector3 = g.player.global_position
	var started: int = t.selected
	g._unhandled_input(_key(KEY_2))
	var two: int = t.selected
	g._unhandled_input(_key(KEY_TAB))
	var three: int = t.selected
	g._unhandled_input(_key(KEY_TAB))
	g._unhandled_input(_key(KEY_TAB))
	var wrapped: int = t.selected
	var face: Vector2 = o.origin + (o.FACE_BUTTONS[3] + Vector2(o.wide / 2.0, 0.0)) * o.unit
	var clicked: bool = o.press(face) and t.selected == 4
	_check("a new party has the first member selected; 2, Tab and a click on the fourth face choose (%d %d %d %d)" % [
		started, two, three, wrapped], started == 1 and two == 2 and three == 3 and wrapped == 1 and clicked
		and o.face_at(face + Vector2(0.0, (o.FACE_REACH + 2.0) * o.unit)) == 0)
	t.members[1].recovery = 1.0
	var refused: bool = not t.choose(2) and t.selected == 4 and t.gem(2) == ""
	t.choose(1)
	t.cycle()
	_check("a member who is recovering cannot be chosen, Tab passes over it, and it has no gem",
		refused and t.selected == 3)
	t.members[1].recovery = 0.0
	# The gems: next to a hostile creature, at a distance from one, and beside a peaceful one.
	var herd: Node = g.level.herd
	var hostile = null
	var calm = null
	for c in herd.all:
		if herd.hostility(c) != 0 and hostile == null:
			hostile = c
		elif herd.hostility(c) == 0 and calm == null and _nearest_hostile(c.place) > t.YELLOW + 1000.0:
			calm = c
	if hostile == null or calm == null:
		_check("New Sorpigal has a hostile creature and a peaceful one far from any", false)
		return
	var rim: float = float(hostile.rec.radius)
	var away := Vector3(1.0, 0.0, 0.0)
	t.look(herd, hostile.place + away * (rim + 2.0))
	var red: int = t.danger
	var far: Vector3 = hostile.place + away * (rim + 20.0)
	var expect: int = t.CLOSE if _nearest_hostile(far) < t.RED else t.NEAR
	t.look(herd, far)
	var yellow: int = t.danger
	t.look(herd, calm.place + away * (float(calm.rec.radius) + 1.0))
	_check("the gems: red 2 m from a hostile %s, yellow 20 m off, green beside a peaceful %s far from any (%d %d %d)" % [
		hostile.title, calm.title, red, yellow, t.danger], red == t.CLOSE and yellow == expect and expect == t.NEAR
		and t.danger == t.GREEN and t.gem(1) == "gem")
	g.player.global_position = hostile.place + away * (rim + 2.0) + Vector3(0.0, 0.5, 0.0)
	g._unhandled_input(_key(KEY_2))
	await _frames(12)
	await _drawn(2)
	_check("standing by it, every ready member's gem is red", t.gem(1) == "gem_red" and t.gem(4) == "gem_red")
	await _snap("00_party_focus")
	g.player.global_position = keep
	t.choose(1)
	await _frames(12)


## Fighting (combat.gd, creatures.gd, party.gd), with the frame on: the party's numbers
## are the game's; Q makes the selected member strike the creature in front, after which
## it recovers and the frame moves on; a creature at 0 hit points dies and its body is
## searched for its gold; the archer shoots from afar; a hostile creature next to the party
## strikes it; members fall Unconscious or Dead, each kept with the time of its blow; and a
## party in which nobody can act wakes in New Sorpigal without any condition.  The New Game
## of the menu checks afterwards puts everything back.
func _combat(o: Control) -> void:
	var t: RefCounted = g.team
	var herd: Node = g.level.herd
	var cb: Node = g.combat
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var gold := int(g.party.get("Gold", 0))
	var clock: float = g.time
	cb.rng.seed = 7
	var numbers: Array = t.members.map(func(m: Dictionary) -> Array:
		return [int(m.full_hp), int(m.full_sp), int(m.ac), int(m.melee.delay)])
	var bow = t.members[1].ranged
	_check("the party's numbers, worked out in play by the game's rules: hit points, spell points, armour class and recovery %s, the bow's %s" % [
		numbers, bow.delay if bow != null else "none"],
		numbers == [[31, 7, 14, 120], [31, 7, 0, 100], [24, 22, 0, 81], [24, 22, 0, 60]] and bow != null and int(bow.delay) == 100)
	var blows: Array = t.members.map(func(m: Dictionary) -> Array: return [int(m.melee.attack), m.melee.dice.map(func(v) -> int: return int(v))])
	_check("and the blow and the shot: attack bonus and dice %s, the bow's %s" % [blows, [bow.attack, bow.dice] if bow != null else "none"],
		blows == [[2, [3, 3, 2]], [3, [4, 2, 0]], [1, [2, 4, -1]], [1, [2, 2, -1]]] and bow != null and int(bow.attack) == 3
		and bow.dice.map(func(v) -> int: return int(v)) == [4, 2, 0] and [0, 2, 3].all(func(k: int) -> bool: return t.members[k].ranged == null))
	var goblins: Array = herd.all.filter(func(c) -> bool: return c.kind.get("name", "") == "Goblin" and herd.alive(c))
	if goblins.size() < 2:
		_check("New Sorpigal has goblins to fight", false)
		return
	goblins.sort_custom(func(a, b) -> bool: return a.place.distance_to(keep) < b.place.distance_to(keep))
	var gob = goblins[0]
	var alone := func() -> void:        # no other living creature within a blow of it, or in between
		for c in herd.all:
			if c != gob and herd.alive(c) and c.place.distance_to(gob.place) < 8.0:
				c.place = g.level.floor_at(c.place.x + 16.0, c.place.z)
	# A blow: two metres from it, facing it.
	alone.call()
	_face(gob, 2.0)
	await _frames(3)
	for m in t.members:
		m.recovery = 0.0
	t.choose(1)
	if g.sounds != null:
		g.sounds.heard.clear()
	var was: int = gob.hp
	g._unhandled_input(_key(KEY_Q))
	var recovery: float = t.members[0].recovery
	_check("Q: Roderick strikes the Goblin in front with his sword's sound, recovers 2 s (120 x 2.1333 ticks), the frame moves on (%.2f s, member %d)" % [
		recovery, t.selected], absf(recovery - 120.0 * 128.0 / 60.0 / 128.0) < 0.01 and t.selected == 2
		and (g.sounds == null or g.sounds.heard.has(84)))
	var tries := 0
	while gob.hp == was and tries < 30:
		t.members[0].recovery = 0.0
		t.choose(1)
		cb.attack()
		tries += 1
	_check("a blow that hits takes the sword's 3d3+2 off its hit points (%d to %d) and says so (%s)" % [was, gob.hp, g.last_message],
		was - gob.hp >= 1 and was - gob.hp <= 11 and g.last_message.contains("Roderick"))
	gob.hp = 1
	tries = 0
	while herd.alive(gob) and tries < 30:
		t.members[0].recovery = 0.0
		t.choose(1)
		cb.attack()
		tries += 1
	var killed: String = g.last_message
	# While it falls a click on it is an attack (0x420b93), here with nobody to hit.
	t.members[0].recovery = 0.0
	t.choose(1)
	_turn(g.player.camera.global_position, gob.place + Vector3(0.0, BODY_HIGH, 0.0))
	var aimed: bool = g.creature() == gob and gob.state == herd.DYING
	g.use()
	_check("a click on it while it is still dying does not search it: Roderick attacks (%.2f s to recover)" % t.members[0].recovery,
		aimed and herd.all.has(gob) and int(g.party.get("Gold", 0)) == gold and t.members[0].recovery > 0.0)
	await _frames(90)
	_check("at no hit points it dies, the line says so, and its body stays (%s)" % killed,
		not herd.alive(gob) and gob.state == herd.DEAD and herd.all.has(gob) and killed.contains("killing"))
	alone.call()
	await _aim_at_body(gob, gob.radius + 1.2)
	g.use()
	var found := int(g.party.get("Gold", 0)) - gold
	_check("using the body searches it: the gold of its Treasure (4D4: %d) and the body is gone" % found,
		found >= 4 and found <= 16 and not herd.all.has(gob) and not g.level.population.has(gob.entry))
	g.player.camera.rotation = Vector3.ZERO
	# A shot: Alexis with her crossbow, twenty metres off.
	var far = goblins[1]
	_face(far, 20.0)
	await _frames(3)
	for m in t.members:
		m.recovery = 0.0
	t.choose(2)
	g._unhandled_input(_key(KEY_Q))
	var shot: bool = cb.missiles.size() == 1
	recovery = t.members[1].recovery
	await _frames(20)
	await _snap("00_combat_arrow")
	var flew := 0
	while not cb.missiles.is_empty() and flew < 420:
		await _frames(1)
		flew += 1
	_check("Q with Alexis twenty metres off: her crossbow shoots an arrow that flies and lands, she recovers 1.67 s (%.2f)" % recovery,
		shot and cb.missiles.is_empty() and absf(recovery - 100.0 / 60.0) < 0.01)
	# A hostile creature next to the party comes for it and strikes.
	for m in t.members:
		m.hp = m.full_hp
	far.recovery = 0.0
	far.hp = herd.full_hp(far)      # the arrow may have hit it, and a hurt Goblin runs away
	_face(far, 2.5)
	Creatures.truce = false
	var waited := 0
	var hurt := func() -> bool: return t.members.any(func(m: Dictionary) -> bool: return int(m.hp) < int(m.full_hp))
	while not hurt.call() and waited < 600:
		await _frames(1)
		waited += 1
	Creatures.truce = true
	var who: Array = t.members.filter(func(m: Dictionary) -> bool: return int(m.hp) < int(m.full_hp))
	_check("a hostile Goblin next to the party strikes it (%s, after %.1f s)" % [
		", ".join(who.map(func(m: Dictionary) -> String: return "%s %d of %d" % [m.name, m.hp, m.full_hp])), waited / 60.0],
		not who.is_empty())
	# Falling, and the whole party down (from full health: the Goblin may have struck anyone).
	for m in t.members:
		m.hp = m.full_hp
	var blow: float = g.time
	t.hurt(3, 30, blow)
	t.hurt(4, 50, blow)
	await _drawn(2)
	await _snap("00_combat_down")
	_check("below 1 hit point a member is unconscious, below minus its Endurance dead; neither can be chosen or has a gem (%s)" % [
		", ".join(range(1, 5).map(func(n: int) -> String: return "%s %d/%d %s" % [
			t.members[n - 1].name, t.members[n - 1].hp, t.members[n - 1].endurance, t.word(t.worst(n))]))],
		t.worst(3) == t.UNCONSCIOUS and t.worst(4) == t.DEAD and not t.choose(3) and not t.choose(4) and t.gem(3) == "" and t.gem(4) == "")
	_check("the blow's time is kept: Unconscious for the one knocked out, Dead alone for the one killed at once (%.2f: %.2f, %.2f)" % [
		blow, t.since(3, t.UNCONSCIOUS), t.since(4, t.DEAD)],
		t.since(3, t.UNCONSCIOUS) == blow and not t.has(3, t.DEAD) and t.since(4, t.DEAD) == blow and not t.has(4, t.UNCONSCIOUS))
	t.hurt(3, 100, blow + 60.0)
	_check("a later blow kills the Unconscious one: Dead at its own time, Unconscious kept from the first, the face the worse (%s)" % [
		t.word(t.worst(3))], t.since(3, t.DEAD) == blow + 60.0 and t.since(3, t.UNCONSCIOUS) == blow and t.worst(3) == t.DEAD)
	t.hurt(1, 100, blow)
	t.hurt(2, 100, blow)
	t.begin(1, t.WEAK, blow)
	var all_down: bool = t.all_down() and t.selected == 0
	g.party.Gold = 500
	g.with_party[17] = "the Prince of Thieves"
	var before: int = g.day()
	cb.party_down()
	await _frames(30)
	var p: Vector3 = g.player.global_position
	_check("a party in which nobody can act wakes a week later in New Sorpigal where the game puts it, 1 hit point each and every condition gone, its gold gone (%s; %d %d; day %d to %d)" % [
		g.last_message, p.x * 100.0, -p.z * 100.0, before, g.day()], all_down and g.level.map == "oute3" and g.day() == before + 7
		and absf(p.x * 100.0 + 9728.0) < 5.0 and absf(-p.z * 100.0 + 11319.0) < 5.0 and int(g.party.Gold) == 0
		and range(1, 5).all(func(n: int) -> bool: return int(t.members[n - 1].hp) == 1 and t.worst(n) == t.GOOD) and t.selected == 1
		and g.last_message.contains("cheated death"))
	_check("and the Prince of Thieves, whom a script put with the party, is still along (%s)" % [_who_is_along()],
		_who_is_along() == [17])
	_nobody_along()
	t.setup(g.world.get("party", []))
	g.party.Gold = gold
	g.set_clock(clock)
	g.clear_message()
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO
	await _frames(12)


## Stand the party `metres` from the middle of the body `c`, looking down at it, once the eye has
## come to rest.
func _aim_at_body(c, metres: float) -> void:
	await _look_down_at(c.place, metres)


## The same for what lies at `place`.
func _look_down_at(place: Vector3, metres: float) -> void:
	g.player.global_position = _clear_side(place, metres) + Vector3(0.0, 0.05, 0.0)
	g.player.reset_physics_interpolation()
	await _frames(30)
	var off: Vector3 = g.player.global_position - place
	var flat := Vector3(off.x, 0.0, off.z).normalized() * sqrt(metres * metres - off.y * off.y)
	g.player.global_position = place + flat + Vector3(0.0, off.y, 0.0)
	_turn(g.player.camera.global_position, place + Vector3(0.0, BODY_HIGH, 0.0))
	await _drawn(2)


## Where the party can stand `metres` away from `place`, about as high as it, with nothing under its
## feet but the floor and nothing in its view: on the side it is on, or else the next one round.
func _clear_side(place: Vector3, metres: float) -> Vector3:
	var to: Vector3 = g.player.global_position - place
	var side := Vector3(to.x, 0.0, to.z).normalized() if Vector2(to.x, to.z).length() > 0.1 else Vector3.RIGHT
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = SphereShape3D.new()
	room.shape.radius = 0.6
	room.collision_mask = Creatures.L_WORLD
	for k in 16:
		var at := place + side.rotated(Vector3.UP, TAU * k / 16.0) * metres
		at = g.level._settle(at, false)      # up to the ground, if it is higher there
		room.transform.origin = at + Vector3(0.0, 0.7, 0.0)
		if absf(at.y - place.y) < 0.3 and g.level.get_world_3d().direct_space_state.intersect_shape(room, 1).is_empty() \
				and g.level.sees(at + Vector3(0.0, g.player.EYE, 0.0), place + Vector3(0.0, BODY_HIGH, 0.0)):
			return at
	_check("the party can stand %.2f m from %v" % [metres, place], false)
	return place


## The box a right click on a creature shows (info.gd): where it opens, the creature's
## name and pictures, the health bar's width and colour, the Horn of Ros line, and that it
## closes when the button is let go.  Run with the frame on.
func _creature_info(_o: Control) -> void:
	var box: Control = g.info
	if box == null:
		print("SKIP  the creature's box: this build has no pictures for it")
		return
	var herd: Node = g.level.herd
	var goblins: Array = herd.all.filter(func(c) -> bool: return c.kind.get("name", "") == "Goblin" and herd.alive(c))
	if goblins.is_empty():
		_check("a Goblin to look at with the right button", false)
		return
	var c: RefCounted
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	for goblin in goblins:      # one that nobody stands before: the Goblins and Shamans of the camp keep together
		c = goblin
		_face(c, 4.0)
		await _frames(2)
		_turn(g.player.global_position + Vector3(0.0, g.player.EYE, 0.0), c.place + Vector3(0.0, 0.7, 0.0))
		await _frames(2)
		if g.creature(null, g.SEEN) == c:
			break
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = g.view_rect().get_center()
	g._unhandled_input(right)
	await _drawn(3)
	_check("a test's click leaves the real mouse alone (were it captured, its moves would turn the party)",
		Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	# Where it opens: right of the pointer (here the crosshair) on the left half of the screen.
	var at: Vector2 = (box.at - box._origin) / box.unit
	var pointer: float = (right.position.x - box._origin.x) / box.unit
	var expect: float = pointer + 30.0 if pointer <= box._width / 2.0 else pointer - 286.0
	_check("the right button on a Goblin opens its box at the game's place (%.0f %.0f for the pointer at %.0f), its name on it (%s)" % [
		at.x, at.y, pointer, ", ".join(box.lines())],
		box.visible and box.who == c and absf(at.x - clampf(expect, 0.0, box._width - 256.0)) < 1.0 and absf(at.y - 40.0) < 1.0
		and box.lines() == ["Goblin"])
	box.show_for(c, box._origin + Vector2(100.0, 200.0) * box.unit)
	var left_side: float = (box.at.x - box._origin.x) / box.unit
	box.show_for(c, box._origin + Vector2(box._width - 40.0, 200.0) * box.unit)
	var right_side: float = (box.at.x - box._origin.x) / box.unit
	box.show_for(c, right.position)
	_check("left of the middle it opens 30 to the right of the pointer, right of it 286 to the left (%.0f for 100, %.0f for %.0f)" % [
		left_side, right_side, box._width - 40.0], absf(left_side - 130.0) < 1.0 and absf(right_side - (box._width - 40.0 - 286.0)) < 1.0)
	# The health bar: as wide as its full hit points (25 to 200), green, yellow, red.
	var full := int(c.kind.hp)
	var was: int = c.hp
	var bars := []
	for hp in [full, int(full * 0.6), int(full * 0.3), 0]:
		c.hp = hp
		var b: Dictionary = box.bar()
		bars.append("%d: %d of %d %s" % [hp, b.fill, b.wide, b.colour.trim_prefix("mhp_")])
	c.hp = was
	_check("its health bar is as wide as its hit points within 25 and 200, green, yellow below 67%%, red below 34%% (%s)" % ", ".join(bars),
		bars[0] == "%d: %d of %d grn" % [full, clampi(full, 25, 200), clampi(full, 25, 200)] and bars[1].ends_with("yel")
		and bars[2].ends_with("red") and bars[3].begins_with("0: 0 of"))
	# Its pictures from the front: first it fidgets, then stands, then attacks or fidgets.
	var first: String = box.doing
	var seen := {}
	for k in 40:
		box._left = 0.0
		await _drawn(2)
		seen[box.doing] = String(box.picture().get("file", ""))
		if seen.size() == 3:
			break
	_check("its picture fidgets first, then stands and attacks or fidgets in turn, from the front (%s first; %s)" % [
		first, ", ".join(seen.keys().map(func(k): return "%s %s" % [k, seen[k].get_file()]))],
		first == "fidget" and seen.has("stand") and seen.has("attack") and seen.has("fidget")
		and seen.stand != "" and seen.stand != seen.attack)
	# With the Horn of Ros the box gives the hit points too.
	g.items[box.HORN] = "Horn of Ros"
	await _drawn(2)
	await _snap("00_creature_info")
	var said: Array = box.lines()
	g.items.erase(box.HORN)
	_check("with the Horn of Ros in the party the box says its hit points (%s)" % ", ".join(said),
		said.size() == 2 and said[1] == "Hit Points: %d" % c.hp)
	# And the states that spells have left it in, as the game names them.
	for state in range(8, 0, -1):
		c.states.begin(state, g.time + 10.0, 2, 0)
	await _drawn(2)
	await _snap("00_creature_states")
	said = box.lines()
	var named: Array = box._texts.states
	box._texts.erase("states")      # as an older build left it
	_check("a build without their names leaves them out (%s)" % ", ".join(box.lines()), box.lines() == ["Goblin"])
	box._texts.states = named
	c.states.end_all()
	_check("it names the states a creature is in (%s)" % ", ".join(said),
		said == ["Goblin", "Charmed", "Cursed", "Shrunk", "Afraid", "Stoned", "Paralyzed", "Slowed", "Feebleminded"] and box.lines() == ["Goblin"])
	right.pressed = false
	g._unhandled_input(right)
	await _drawn(2)
	var closed: bool = not box.visible
	# Nothing there: no box.
	_turn(g.player.global_position + Vector3(0.0, g.player.EYE, 0.0), g.player.global_position + Vector3(0.0, 50.0, 1.0))
	right.pressed = true
	g._unhandled_input(right)
	await _drawn(2)
	_check("let go, the box closes; on the sky the right button opens none", closed and not box.visible)
	right.pressed = false
	g._unhandled_input(right)
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO
	await _frames(4)


## Travel on foot (main.gd): past New Sorpigal's northern border the game asks to walk on
## to the Misty Islands, and no leaves the party at the border; east of it there is no
## map, so the party only stops there; west, yes takes five days and a food a day to Castle
## Ironfist, where the party stands on the ground, as far back across the line as it was
## past it, facing as it did.
func _on_foot() -> void:
	var h: Control = g.house
	if g.level.map != "oute3" or not g.world.maps.has("oute2") or not g.world.maps.has("outd3") or not h.available():
		print("SKIP  travel on foot: this build lacks the maps or the screen")
		return
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var clock: float = g.time
	var food := int(g.party.get("Food", 0))
	var home_x := keep.x * 100.0
	var home_y := -keep.z * 100.0
	# North: asked about the Misty Islands; no.
	_stand_at(home_x, 22600.0)
	await _drawn(3)      # the border is looked at once a drawn frame
	var asked: bool = h.visible and h.asking() and h.way.get("map", "") == "oute2"
	var question: String = h._question() if asked else ""
	var at_border: float = -g.player.global_position.z * 100.0
	_check("past the northern border of New Sorpigal it asks to walk on to %s (%s; %s; the party waits at %.0f)" % [
		h._way_name() if asked else "nothing", question.replace("\n", " "), h.hint() if asked else "", at_border],
		asked and h._way_name() == g.world.maps.oute2 and question.contains("5 days") and question.contains(g.world.maps.oute2)
		and question.contains("leave New Sorpigal") and h.hint().contains("New Sorpigal") and absf(at_border - 22528.0) < 2.0)
	g._unhandled_input(_key(KEY_N))
	await _frames(20)
	_check("no: the screen closes and the party stays in New Sorpigal at the border, not asked again",
		not h.visible and g.level.map == "oute3" and absf(-g.player.global_position.z * 100.0 - 22528.0) < 2.0)
	# East: no map there, the party only stops.
	_stand_at(22600.0, home_y)
	await _drawn(3)      # the border is looked at once a drawn frame
	var east: float = g.player.global_position.x * 100.0
	_check("east of New Sorpigal is the edge of the world: nothing is asked, the party stops at the border (%.0f)" % east,
		not h.visible and g.level.map == "oute3" and absf(east - 22528.0) < 2.0)
	# West: yes, to Castle Ironfist.
	_stand_at(-22600.0, home_y)
	g.player.rotation = Vector3(0.0, PI / 2.0, 0.0)       # facing west
	await _drawn(3)
	var west: bool = h.visible and h.asking() and h.way.get("map", "") == "outd3"
	await _snap("00_on_foot")
	var day: int = g.day()
	var yaw: float = g.player.rotation.y
	var stored = h.way.get("yaw")
	var t: RefCounted = g.team
	t.members[0].hp = 3
	t.members[1].recovery = 1000.0
	g._unhandled_input(_key(KEY_Y))
	var waited := 0
	while g.level.map != "outd3" and waited < 300:
		await _frames(1)
		waited += 1
	await _frames(10)
	var p: Vector3 = g.player.global_position
	var under: Vector3 = g.level.floor_at(p.x, p.z)
	_check("yes: five days later, a food a day eaten, in %s %.0f %.0f, back across the line, facing west on the ground (day %d to %d, food %d to %d, %.2f m above it; facing %.2f, then %.2f; the screen's yaw %s)" % [
		g.level.info.title, p.x * 100.0, -p.z * 100.0, day, g.day(), food, int(g.party.Food), p.y - under.y,
		yaw, g.player.rotation.y, stored],
		west and g.level.map == "outd3" and g.day() == day + 5 and int(g.party.Food) == maxi(food - 5, 0)
		and absf(p.x * 100.0 - (-22600.0 + 45056.0)) < 2.0 and absf(-p.z * 100.0 - home_y) < 2.0
		and absf(angle_difference(g.player.rotation.y, yaw)) < 0.01 and absf(p.y - under.y) < 0.3)
	var fresh := func(n: int) -> bool:
		var m: Dictionary = t.members[n - 1]
		return int(m.hp) == int(m.full_hp) and t.worst(n) == t.GOOD and float(m.recovery) == 0.0
	_check("the walk heals the party as a rest does and ends every member's recovery, as the game's trips do (hit points %s, recovery %s)" % [
		t.members.map(func(m): return int(m.hp)), t.members.map(func(m): return snappedf(m.recovery, 0.01))],
		range(1, 5).all(fresh))
	await _snap("00_on_foot_arrived")
	# East again, home to New Sorpigal, with food for three of the five days.
	g.party.Food = 3
	t.set_since(2, t.WEAK, g.time - 60.0)
	t.members[0].hp = 3
	_stand_at(22600.0, home_y)
	await _drawn(3)      # the border is looked at once a drawn frame
	var east_again: bool = h.visible and h.asking() and h.way.get("map", "") == "oute3"
	day = g.day()
	g._unhandled_input(_key(KEY_Y))
	var arrived: float = g.time
	waited = 0
	while g.level.map != "oute3" and waited < 300:
		await _frames(1)
		waited += 1
	await _frames(5)
	_check("short of food for the days, everyone is Weak from the end of the walk, Alexis from then too (%s), healed, the food gone (%d), and a day without rest counts (%d)" % [
		", ".join(range(1, 5).map(func(n: int) -> String: return t.word(t.worst(n)))), int(g.party.Food), t.days_without_rest],
		east_again and g.level.map == "oute3" and g.day() == day + 5 and int(g.party.Food) == 0 and t.days_without_rest == 1
		and range(1, 5).all(func(n: int) -> bool: return t.since(n, t.WEAK) == arrived and int(t.members[n - 1].hp) == int(t.members[n - 1].full_hp)))
	t.setup(g.world.get("party", []))
	g.set_clock(clock)
	g.party.Food = food
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()
	await _frames(5)


## The game's Rest screen (rest.gd), with the frame on, at New Sorpigal's start marker on
## Friday 5 January 1165 at 9:55 am.  R and the frame's tent open it where the game lets
## the party rest: not near a hostile creature, not in the air.  It shows the time, the
## date, the landscape of the hour and the food a rest takes on the ground there, over a
## world and a clock that stand still, as wide as the opening or in the game's 4:3.  Its
## buttons are clicked where the game has them: the waits move the clock by the game's
## minutes, six a drawn frame, without healing; the rest eats the food, heals the living,
## ends the conditions the game's rest ends (Unconscious among them) but not the dead's, puts
## everyone to sleep (the dead too: the game's faces, no gem, nobody to be chosen) and
## closes the screen eight hours later with everyone awake; a rest or a wait going on
## refuses a rest.  Exit and Esc close it, Exit passing what is left of a wait or a rest at
## once and waking everyone.  No encounter comes here (see _encounters).  After every button
## the food and every member's hit points, spell points and conditions are checked.
## Starts with a new party; ends where it began, with the clock and the food as they were.
func _rest(o: Control) -> void:
	var r: Control = g.rest
	_check("the build has the Rest screen", r != null)
	if r == null:
		return
	var t: RefCounted = g.team
	var herd: Node = g.level.herd
	var s: Node = g.sounds
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var clock: float = g.time
	var food := int(g.party.get("Food", 0))
	t.setup(g.world.get("party", []))
	var hostile: Array = herd.all.filter(func(c) -> bool: return herd.hostility(c) != 0 and herd.alive(c))
	if hostile.is_empty():
		_check("New Sorpigal has hostile creatures to keep the party from resting", false)
		return
	_face(hostile[0], 20.0)
	await _frames(3)
	g._unhandled_input(_key(KEY_R))
	_check("20 m from a hostile %s R does not open the Rest screen: \"%s\"" % [hostile[0].title, g.last_message],
		not g.rest_open() and g.last_message == "There are hostile enemies near!")
	g.player.set_flying(true)
	g.player.global_position += Vector3(0.0, 4.0, 0.0)
	await _frames(3)
	g._unhandled_input(_key(KEY_R))
	_check("in the air, near the creature or not: \"%s\"" % g.last_message,
		not g.rest_open() and g.last_message == "You can't rest here!")
	g.player.set_flying(false)
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.reset_physics_interpolation()
	await _frames(10)
	var near: Array = hostile.filter(func(c) -> bool: return g.team.distance((c.place - keep) * 100.0) < 5120.0)
	g.set_clock(4 * g.DAY + 9 * 60.0 + 55.0)        # Friday 5 January 1165, 9:55 am
	g.clear_message()
	if s != null:
		s.heard.clear()
	g._unhandled_input(_key(KEY_R))
	var first: int = r.hourglass
	await _drawn(1)         # in step with the drawn frames: the key came in after a physics step
	var turning: int = r.hourglass
	await _drawn(3)
	var shown: Dictionary = r.shown()
	_check("at the start marker, with no hostile creature within 5120 (%d), R opens it in the frame with the click of the tent, over a world that stands still" % near.size(),
		g.rest_open() and g.framed and g._world.process_mode == Node.PROCESS_MODE_DISABLED
		and (s == null or s.heard == [Sounds.CLICK]))
	_check("it writes the time and the date as the game does (%s; Day %s, Month %s, Year %s)" % [
		shown.get("time"), shown.get("day"), shown.get("month"), shown.get("year")],
		shown.get("time") == "9:55 am" and shown.get("day") == "5" and shown.get("month") == "1" and shown.get("year") == "1165")
	_check("it shows the landscape of 9:54 to 9:59 (terra%03d), and the hourglass starts at the game's picture 11 (%d) and turns a picture a drawn frame (%d to %d)" % [
		r.landscape(), first, turning, r.hourglass], r.landscape() == 99 and first == 11 and r.hourglass == (turning + 3) % 120)
	_check("on the grass there a rest takes 1 food (%s)" % shown.get("food"), shown.get("food") == "1" and r.food == 1)
	var stood: float = g.time
	await _drawn(20)
	_check("the clock stands while it is open", g.time == stood)
	_check("it is in the middle of the opening (%d wider), the world not drawn beside it, as in a building" % r.wide,
		r.wide == o.wide and r.origin.x == o.origin.x + floorf(r.wide / 2.0 * r.unit) and not g._view.visible)
	await _snap("00_rest")
	g.set_original_shape(true)
	await _drawn(2)
	_check("in the game's 4:3 it fills the opening", r.wide == 0.0 and r.origin == o.origin)
	await _snap("00_rest_original")
	g.set_original_shape(false)
	await _drawn(2)
	# The waits, clicked where the game has their buttons.
	t.hurt(1, 5, g.time)
	t.members[3].sp = int(t.members[3].full_sp) / 2
	var kept := _party_numbers()
	var before: float = g.time
	if s != null:
		s.heard.clear()
	_click_rest(r, "five")
	await _drawn(2)
	_check("Wait 5 Minutes, with its click: five minutes pass (%s), nobody is healed, the screen stays" % r.shown().get("time"),
		is_equal_approx(g.time, before + 5.0) and _party_numbers() == kept and g.rest_open() and r.state == r.NONE
		and r.shown().get("time") == "10:00 am" and (s == null or s.heard == [Sounds.CLICK]))
	before = g.time
	_click_rest(r, "hour")
	await _drawn(2)
	var running: float = g.time - before
	await _rest_screen_idle(r)
	_check("Wait 1 Hour: the clock runs on the screen, six minutes a drawn frame, to an hour later (%.0f, then %.0f minutes), without healing" % [
		running, g.time - before], running >= 6.0 and running <= 12.0 and is_equal_approx(fmod(running, 6.0), 0.0)
		and is_equal_approx(g.time - before, 60.0) and _party_numbers() == kept and g.rest_open())
	_click_rest(r, "dawn")
	await _drawn(2)
	if s != null:
		s.heard.clear()
	_click_rest(r, "rest")
	_check("while it waits, Rest is refused: \"%s\", with the game's sound" % g.last_message,
		g.last_message == "You are already resting!" and r.state == r.WAITING and (s == null or s.heard == [Sounds.ERROR]))
	await _rest_screen_idle(r)
	_check("Wait until Dawn: to 5:00 the next morning (%s), still without healing" % g.date(),
		g.day() == 5 and int(g.time) % int(g.DAY) == 5 * 60 and _party_numbers() == kept and g.rest_open())
	before = g.time
	_click_rest(r, "hour")
	await _drawn(2)
	_click_rest(r, "exit")
	_check("Exit during a wait passes what is left of it at once and closes the screen (%.0f minutes)" % (g.time - before),
		not g.rest_open() and is_equal_approx(g.time - before, 60.0) and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and _party_numbers() == kept)
	# The rest.
	g._unhandled_input(_key(KEY_R))
	g.party.Food = 0
	kept = _party_numbers()
	before = g.time
	if s != null:
		s.heard.clear()
	_click_rest(r, "rest")
	await _drawn(3)
	_check("Rest without the food it takes: \"%s\", with the game's sound, and no time passes" % g.last_message,
		g.last_message == "You don't have enough food to rest" and g.time == before and r.state == r.NONE
		and _party_numbers() == kept and (s == null or s.heard == [Sounds.ERROR]))
	g.party.Food = 10
	var blow: float = g.time - 60.0     # an hour before the rest, to tell the rest's own Asleep by its time
	t.hurt(2, int(t.members[1].hp) + 1, blow)       # below 1 hit point, not below minus its Endurance: unconscious
	t.hurt(3, 1000, blow)
	t.begin(3, t.WEAK, blow)
	t.members[3].sp = 0
	for c in [t.WEAK, t.ASLEEP, t.AFRAID, t.DRUNK, t.CURSED]:
		t.begin(4, c, blow)
	var conditions := _worst_of_each()
	var dead_hp := int(t.members[2].hp)
	var start: float = g.time
	_seed_rest(r, false)
	_click_rest(r, "rest")
	await _drawn(2)
	var healed: bool = int(t.members[0].hp) == int(t.members[0].full_hp) and int(t.members[1].hp) == int(t.members[1].full_hp) \
		and not t.has(2, t.UNCONSCIOUS) and int(t.members[2].hp) == dead_hp and int(t.members[3].sp) == int(t.members[3].full_sp)
	_check("Rest eats the food the ground takes (10 to %d) and heals the living at once: the hurt and the unconscious (%s) to full, spell points full, the dead still dead" % [
		int(g.party.Food), ", ".join(conditions.map(func(c: int) -> String: return t.word(c)))],
		int(g.party.Food) == 9 and healed and r.state == r.RESTING
		and conditions == [t.GOOD, t.UNCONSCIOUS, t.DEAD, t.ASLEEP])
	_check("Rest ends Unconscious, Weak, Asleep, Afraid and Drunk, not Cursed; the dead keep every condition with its time",
		t.since(3, t.DEAD) == blow and t.since(3, t.WEAK) == blow and t.since(4, t.CURSED) == blow
		and [t.WEAK, t.AFRAID, t.DRUNK].all(func(c: int) -> bool: return not t.has(4, c)) and t.since(4, t.ASLEEP) != blow)
	var left := _worst_of_each()
	var faces: Array = range(1, 5).map(func(n: int) -> String: return o.face(n).resource_path.get_file())
	var sleeping: Array = range(1, 5).map(func(n: int) -> String:
		return String(g.world.party[n - 1].portrait).get_file().replace("01.png", "04.png"))
	var chosen: int = t.selected
	var choosable: Array = range(1, 5).filter(func(n: int) -> bool: return n != chosen and t.choose(n))
	_check("then every member, the dead too, is Asleep from the rest's start (%s), and the living show it: the faces of expression 4 (%s), no gem, and nobody else can be chosen" % [
		", ".join(left.map(func(c: int) -> String: return t.word(c))), ", ".join(faces)],
		range(1, 5).all(func(n: int) -> bool: return t.since(n, t.ASLEEP) == start and not t.is_ready(n) and t.gem(n) == "")
		and left == [t.ASLEEP, t.ASLEEP, t.DEAD, t.ASLEEP] and choosable.is_empty() and t.selected == chosen
		and faces == [sleeping[0], sleeping[1], "dead.png", sleeping[3]])
	await _snap("00_rest_asleep")
	kept = _party_numbers()
	if s != null:
		s.heard.clear()
	_click_rest(r, "five")
	_check("while it rests, a wait is refused: \"%s\"" % g.last_message,
		g.last_message == "You are already resting!" and r.state == r.RESTING and (s == null or s.heard == [Sounds.ERROR]))
	await _rest_screen_idle(r)
	var woke := _worst_of_each()
	_check("eight hours later (%s, %.0f minutes) the screen closes by itself, everyone wakes (%s) and the world goes on; no more food is eaten" % [
		g.date(), g.time - before, ", ".join(woke.map(func(c: int) -> String: return t.word(c)))],
		not g.rest_open() and is_equal_approx(g.time - before, 480.0) and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and range(1, 5).all(func(n: int) -> bool: return not t.has(n, t.ASLEEP)) and woke == [t.GOOD, t.GOOD, t.DEAD, t.CURSED]
		and _party_numbers() == _awake(kept))
	# Exit during a rest.
	g._unhandled_input(_key(KEY_R))
	before = g.time
	_seed_rest(r, false)
	_click_rest(r, "rest")
	await _drawn(3)
	var asleep: bool = range(1, 5).all(func(n: int) -> bool: return t.has(n, t.ASLEEP))
	kept = _party_numbers()
	_click_rest(r, "exit")
	_check("Exit during a rest passes what is left of it at once (%.0f minutes), closes the screen and wakes everyone" % (g.time - before),
		asleep and not g.rest_open() and is_equal_approx(g.time - before, 480.0) and int(g.party.Food) == 8
		and range(1, 5).all(func(n: int) -> bool: return not t.has(n, t.ASLEEP)) and _party_numbers() == _awake(kept))
	kept = _party_numbers()
	# The tent, the game's keys on the screen, Esc.
	if s != null:
		s.heard.clear()
	var tent: Vector2 = o.origin + (o.TENT.get_center() + Vector2(o.wide, 0.0)) * o.unit
	before = g.time
	_check("a click on the frame's tent opens it too", o.press(tent) and g.rest_open() and (s == null or s.heard == [Sounds.CLICK])
		and g.time == before and _party_numbers() == kept)
	g._unhandled_input(_key(KEY_M))
	await _drawn(2)
	_check("on it M is the game's key for Wait 5 Minutes, not the book", not g.book_open() and is_equal_approx(g.time - before, 5.0)
		and _party_numbers() == kept)
	before = g.time
	g._unhandled_input(_key(KEY_ESCAPE))
	_check("Esc closes it, and the menu does not open", not g.rest_open() and not g.menu_open() and g.time == before
		and _party_numbers() == kept)
	g.set_clock(clock)
	g.party.Food = food
	t.setup(g.world.get("party", []))
	g.clear_message()
	await _frames(5)


## An encounter breaks a rest (docs/FORMATS.md, "Resting and waiting"), with the frame on, at
## New Sorpigal's start marker, where MapStats has it 10 times in 100: goblins half of the
## time, apprentice mages the other half, three to five of them, 512 to 1535 game units from
## the party.  One member wakes and the others sleep on, an hour and up to five minutes have
## passed, no food is eaten, nobody is healed, and the screen is closed.  No encounter comes
## where only peasants are left on the map, nor in open country, away from everything built
## (0x454bd0).  Starts with a new party; ends where it began, with the clock, the food and
## the creatures as they were.
func _encounters(o: Control) -> void:
	var r: Control = g.rest
	if r == null:
		return
	var t: RefCounted = g.team
	var herd: Node = g.level.herd
	var s: Node = g.sounds
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var clock: float = g.time
	var food := int(g.party.get("Food", 0))
	_check("New Sorpigal has the game's chances of an encounter (%s)" % g.level.info.get("rest_encounter"),
		g.level.info.get("rest_encounter") == {chance = 10.0, slots = [50.0, 50.0]})
	g.party.Food = 10
	t.setup(g.world.get("party", []))
	t.hurt(1, 5, g.time)
	t.members[3].sp = int(t.members[3].full_sp) / 2
	var kept := _party_numbers()
	var before: float = g.time
	g._unhandled_input(_key(KEY_R))
	if s != null:
		s.heard.clear()
	var lucky := _seed_rest(r, true)
	var came := _broken_rest(r)
	var minutes: float = g.time - before
	var awake := _who_is_awake()
	_check("an encounter breaks a rest: the screen closes and the world goes on, \"%s\" with the game's sound" % g.last_message,
		not g.rest_open() and r.state == r.NONE and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and g.last_message == "Encounter!" and (s == null or (s.heard == [227] and s.has(227))))
	_check("an hour and up to five minutes have passed (%.0f), no food is eaten and nobody is healed" % minutes,
		minutes >= 60.0 and minutes <= 65.0 and _awake(_party_numbers()) == kept)
	_check("one member is awake (%s), the others asleep since they lay down" % ", ".join(awake.map(str)),
		awake.size() == 1 and range(1, 5).all(func(n: int) -> bool: return n in awake or t.since(n, t.ASLEEP) == before))
	var off := 0.0
	var apart := 0.0
	if not came.is_empty():
		off = Vector2(came[0].place.x - keep.x, came[0].place.z - keep.z).length()
		for c in came:
			apart = maxf(apart, Vector2(c.place.x - came[0].place.x, c.place.z - came[0].place.z).length())
	_check("a group of the map's goblins or mages is there (%s), %.1f m from the party, %.1f m across" % [
		", ".join(came.map(func(c) -> String: return c.rec.monster)), off, apart],
		came.size() >= 3 and came.size() <= 5 and _slot_of(came) != 0 and off > 4.5 and off < 16.0 and apart < 4.0)
	var put: Array = came.map(func(c) -> Vector3: return c.place)
	await _frames(40)
	var over: Array = put.map(func(p: Vector3) -> float: return snappedf(p.y - g.level.floor_at(p.x, p.z).y, 0.01))
	_check("it was put on the ground there, not under it (%s m above it)" % ", ".join(over.map(str)),
		not over.is_empty() and over.min() > -0.05)
	_check("the sleepers sleep on, and the one awake is selected",
		_who_is_awake() == awake and [t.selected] == awake)
	await _snap("00_encounter")
	_send_away(came)
	# A dozen more: any member may wake, for any of the minutes, and both of the map's groups come.
	var woke := {}
	var lasted := {}
	var slots := {}
	var each := true
	var from := lucky + 1
	for k in 12:
		t.setup(g.world.get("party", []))
		before = g.time
		g._unhandled_input(_key(KEY_R))
		from = _seed_rest(r, true, from) + 1
		came = _broken_rest(r)
		awake = _who_is_awake()
		each = each and not g.rest_open() and awake.size() == 1 and came.size() >= 3 and came.size() <= 5
		woke[awake.front()] = true
		lasted[roundi(g.time - before)] = true
		slots[_slot_of(came)] = true
		_send_away(came)
	_check("so are a dozen more: members %s wake, after %s minutes, for groups %s" % [woke.keys(), lasted.keys(), slots.keys()],
		each and woke.size() >= 3 and lasted.size() >= 3 and lasted.keys().all(func(m: int) -> bool: return m >= 60 and m <= 65)
		and slots.size() == 2 and not slots.has(0))
	# Where the game brings nothing in, the same roll leaves the party to its rest.
	var everyone: Array = herd.all
	herd.all = everyone.filter(func(c) -> bool:
		return String(c.rec.monster).left(9) in ["PeasantF1", "PeasantF2", "PeasantM1"])
	var peasants: int = herd.all.size()
	_check("with only peasants left on the map (%d of its %d creatures) the same roll brings nothing: the party rests" % [
		peasants, everyone.size()], peasants > 0 and _undisturbed(r, lucky))
	herd.all = everyone
	_stand_at(3000.0, 17500.0)
	await _frames(10)
	_check("nor does it in open country, 75 m from anything built", _undisturbed(r, lucky))
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.reset_physics_interpolation()
	g.set_clock(clock)
	g.party.Food = food
	t.setup(g.world.get("party", []))
	g.clear_message()
	await _frames(5)


## The same in a dungeon, Goblinwatch, just inside its door: the group stands on a floor the
## party can see, 256 to 767 game units away.  The creatures that keep the party from
## resting at the door are out of the way meanwhile, as if it had killed them.
func _encounter_inside() -> void:
	var r: Control = g.rest
	if r == null:
		return
	var clock: float = g.time
	var food := int(g.party.get("Food", 0))
	var at: Vector3 = g.player.global_position
	var herd: Node = g.level.herd
	var everyone: Array = herd.all
	herd.all = everyone.filter(func(c) -> bool: return g.team.distance((c.place - at) * 100.0) > 3000.0)
	g.party.Food = 10
	g._unhandled_input(_key(KEY_R))
	var opened: bool = g.rest_open()
	_seed_rest(r, true)
	var came := _broken_rest(r)
	var off: float = 0.0 if came.is_empty() else Vector2(came[0].place.x - at.x, came[0].place.z - at.z).length()
	_check("in Goblinwatch an encounter breaks a rest too: %s, %.1f m from the party" % [
		", ".join(came.map(func(c) -> String: return c.rec.monster)), off],
		opened and not g.rest_open() and g.last_message == "Encounter!" and _slot_of(came) != 0
		and off > 2.0 and off < 8.2 and absf(came[0].place.y - at.y) <= 10.24)
	_send_away(came)
	herd.all = everyone
	g.set_clock(clock)
	g.party.Food = food
	g.team.setup(g.world.get("party", []))
	g.clear_message()
	await _frames(2)


## Weak and Asleep (party.gd, events.gd, combat.gd), with the frame on, at New Sorpigal's
## start marker.  A search that fails (the game's own Global.evt 439) makes the selected
## member Weak at the clock's time, and its face shows it.  A script's ForPlayer chooses
## the members its condition ops act on (0x43cf82): Set and Add give a condition at the
## clock's time, whether or not it was there; Subtract ends it; Compare asks whether one of
## them has it; MainCondition is all of them at once (docs/FORMATS.md, "Conditions").  A
## Weak member's blows and arrows do half their damage (its Fireball: tests/spells_test.gd).
## A blow wakes a sleeper, and when
## nobody else can act the first sleeper wakes rather than the party being lost.  Starts
## with a new party; ends where it began, with the clock as it was.
func _weak_and_asleep(o: Control) -> void:
	var t: RefCounted = g.team
	var herd: Node = g.level.herd
	var cb: Node = g.combat
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var clock: float = g.time
	t.setup(g.world.get("party", []))
	var names := func(c: int) -> String:
		return ", ".join(range(1, 5).filter(func(n: int) -> bool: return t.has(n, c)).map(
			func(n: int) -> String: return t.members[n - 1].name))
	# The game's script of a search that fails, Perception being below 5: the selected one is Weak.
	g.set_clock(clock + 17.0)
	t.choose(2)
	var searched: float = g.time
	g.events.run_dialogue(439)
	await _drawn(2)
	_check("a search that fails (Global.evt 439) makes the selected member Weak at the clock's time, nobody else (%s), with the game's line (%s)" % [
		names.call(t.WEAK), g.last_message], t.since(2, t.WEAK) == searched and names.call(t.WEAK) == "Alexis"
		and g.last_message == "Search Failed!")
	_check("its face is the game's of expression 3 (%s); Weak can still act: Alexis has a gem and can be chosen" % [
		o.face(2).resource_path.get_file()], o.face(2).resource_path.get_file() == "girld03.png"
		and t.is_ready(2) and t.gem(2) != "" and t.choose(2))
	await _snap("00_weak")
	# ForPlayer and the condition ops.
	var at: float = g.time
	_script([{"op": "ForPlayer", "who": 2}, {"op": "Set", "var": "Condition4", "value": 0}])
	_check("ForPlayer Player3, then Set Condition4: Serena alone is Drunk, at the clock's time (%s)" % names.call(t.DRUNK),
		names.call(t.DRUNK) == "Serena" and t.since(3, t.DRUNK) == at)
	g.pass_time(30.0)
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Add", "var": "Condition0", "value": 1},
		{"op": "ForPlayer", "who": 2}, {"op": "Set", "var": "Condition4", "value": 7}])
	_check("ForPlayer All, then Add Condition0: everyone is Cursed (%s); Set again gives Serena's Drunk the new time, whatever the value" % names.call(t.CURSED),
		range(1, 5).all(func(n: int) -> bool: return t.since(n, t.CURSED) == g.time) and t.since(3, t.DRUNK) == g.time)
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Subtract", "var": "Condition0", "value": 10}])
	_check("ForPlayer Player1, then Subtract Condition0: Roderick alone is no longer Cursed (%s)" % names.call(t.CURSED),
		names.call(t.CURSED) == "Alexis, Serena, Zoltan")
	# The game's table 0x4c27b4 for Insane, by hand: Might 200 in 100, Intellect 10, Endurance 150, Speed 120.
	var sane: String = t.describe(1)[1]
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Set", "var": "Condition5", "value": 0}])
	var insane: String = t.describe(1)[1]
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Subtract", "var": "Condition5", "value": 0}])
	_check("Insane changes Roderick's statistics at once, and its end gives them back (%s, then %s)" % [sane, insane],
		sane.begins_with("Might 17, Intellect 5, Personality 15, Endurance 15, Accuracy 15, Speed 13")
		and insane.begins_with("Might 34, Intellect 0, Personality 1, Endurance 22, Accuracy 15, Speed 15")
		and t.describe(1)[1] == sane)
	var asks := func(who: int, condition: String, value: int) -> bool:
		g.level.vars.erase("MapVar99")
		_script([{"op": "ForPlayer", "who": who}, {"op": "Compare", "var": condition, "value": value, "jump": 4},
			{"op": "Set", "var": "MapVar99", "value": 1}, {"op": "Exit"}, {"op": "Set", "var": "MapVar99", "value": 2}])
		return int(g.level.vars.get("MapVar99", 0)) == 2
	t.choose(1)
	_check("Compare Condition4 asks whether one of the chosen has it, whatever the value: ForPlayer All yes, Player4 no, the selected Roderick no",
		asks.call(5, "Condition4", 0) and asks.call(5, "Condition4", 9) and not asks.call(3, "Condition4", 1)
		and not asks.call(4, "Condition4", 1))
	_check("Compare MainCondition: true without a condition, else when the worst's number is at least the value (Alexis Cursed and Weak: Weak, 1; Roderick none)",
		asks.call(1, "MainCondition", 1) and not asks.call(1, "MainCondition", 2) and asks.call(0, "MainCondition", 16))
	_script([{"op": "ForPlayer", "who": 6}, {"op": "Set", "var": "Condition12", "value": 0}])
	_check("ForPlayer Random: one member, any, is Paralyzed (%s)" % names.call(t.PARALYZED),
		range(1, 5).filter(func(n: int) -> bool: return t.has(n, t.PARALYZED)).size() == 1)
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "MainCondition", "value": 0},
		{"op": "ForPlayer", "who": 1}, {"op": "Set", "var": "Condition1", "value": 0}])
	_check("ForPlayer All, then Set MainCondition: every condition of everyone is gone; Alexis is made Weak again (%s)" % [
		", ".join(range(1, 5).map(func(n: int) -> String: return t.word(t.worst(n))))],
		_worst_of_each() == [t.GOOD, t.WEAK, t.GOOD, t.GOOD])
	# Weak's blows and arrows do half (0x430f24, 0x4315ba).
	var goblins: Array = herd.all.filter(func(c) -> bool: return c.kind.get("name", "") == "Goblin" and herd.alive(c))
	goblins.sort_custom(func(a, b) -> bool: return a.place.distance_to(keep) < b.place.distance_to(keep))
	if goblins.size() < 2:
		_check("New Sorpigal has goblins to fight", false)
		return
	# Whichever creature the attack picks, the same one both times: they stand still meanwhile.
	Creatures.calm = true
	var strike := func(n: int, gob, rolls: int, metres: float) -> int:
		_face(gob, metres)
		await _frames(3)
		var was := {}
		for c in herd.all:
			if herd.alive(c):
				was[c] = c.hp
				c.hp = 1000
		cb.rng.seed = rolls
		t.members[n - 1].recovery = 0.0
		t.choose(n)
		cb.attack()
		for k in 200:
			if cb.missiles.is_empty():
				break
			await _frames(1)
		var done := 0
		for c in was:
			done += 1000 - int(c.hp)
			c.hp = was[c]
		return done
	for who in [[1, goblins[0], 2.0, "Roderick's blow"], [2, goblins[1], 12.0, "Alexis's arrow"]]:
		var n: int = who[0]
		var well := 0
		var weak := 0
		var rolls := 0
		t.end(n, t.WEAK)
		for k in 60:
			well = await strike.call(n, who[1], k, who[2])
			rolls = k
			if well >= 2:
				break
		t.begin(n, t.WEAK, g.time)
		weak = await strike.call(n, who[1], rolls, who[2])
		_check("Weak, %s does half the damage of the same roll (%d, then %d)" % [who[3], well, weak], well >= 2 and weak == well / 2)
	Creatures.calm = false
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.reset_physics_interpolation()
	await _frames(3)
	# A blow wakes a sleeper; with nobody else able to act, the first sleeper wakes (0x4880a0).
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 2}, {"op": "Set", "var": "Condition2", "value": 0}])
	var slept: bool = t.has(3, t.ASLEEP) and not t.is_ready(3) and t.gem(3) == "" and o.face(3).resource_path.get_file() == "girlb04.png"
	t.hurt(3, 1, g.time)
	_check("asleep, Serena cannot act and shows the face of expression 4; a blow wakes her", slept and not t.has(3, t.ASLEEP) and t.is_ready(3))
	var day: int = g.day()
	t.hurt(1, 1000, g.time)
	t.hurt(2, 1000, g.time)
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "Condition2", "value": 0}])
	await _drawn(10)        # the dead sleep too, and wake first: one sleeper a drawn frame
	_check("with Roderick and Alexis dead and the others asleep, the first sleeper wakes and is selected; the party is not lost (%s, member %d)" % [
		", ".join(range(1, 5).map(func(n: int) -> String: return t.word(t.worst(n)))), t.selected],
		_worst_of_each() == [t.DEAD, t.DEAD, t.GOOD, t.ASLEEP] and t.selected == 3 and g.day() == day and g.level.map == "oute3")
	t.setup(g.world.get("party", []))
	g.set_clock(clock)
	g.clear_message()
	await _frames(5)


## Days without a rest (party.gd, main.gd; docs/FORMATS.md, "Days without rest"), waited on
## the Rest screen at New Sorpigal's start marker, with the frame on.  The numbers are worked
## out by hand from the game's rules.  A day counts as the clock passes 3:00.  Starts with a
## new party; ends where it began, with the clock and the food as they were.
func _days_without_rest(o: Control) -> void:
	var r: Control = g.rest
	if r == null:
		return
	var t: RefCounted = g.team
	var clock: float = g.time
	var food := int(g.party.get("Food", 0))
	t.setup(g.world.get("party", []))
	g.party.Food = 2
	g.set_clock(THURSDAY)
	g._unhandled_input(_key(KEY_R))
	var fresh := _party_numbers()
	await _wait_until_dawn(r)
	_check("the first 3:00 without a rest changes nothing (%s)" % g.date(), g.day() == 4 and _party_numbers() == fresh)
	await _wait_until_dawn(r)
	var three: float = 5.0 * g.DAY + 3.0 * 60.0
	var faces: Array = range(1, 5).map(func(n: int) -> String: return o.face(n).resource_path.get_file())
	_check("the second makes everyone Weak at 3:00 (%s) and eats one food (2 to %d); nobody loses hit points (%s)" % [
		", ".join(faces), int(g.party.Food), _hit_points()],
		range(1, 5).all(func(n: int) -> bool: return t.since(n, t.WEAK) == three) and int(g.party.Food) == 1
		and _hit_points() == [31, 31, 24, 24] and faces == ["malea03.png", "girld03.png", "girlb03.png", "maleh03.png"])
	await _snap("00_rest_weak")
	# A rest starts the count again: the next 3:00 is a first one.
	_seed_rest(r, false)
	_click_rest(r, "rest")
	await _rest_screen_idle(r)
	var rested := _worst_of_each()
	g._unhandled_input(_key(KEY_R))
	await _wait_until_dawn(r)
	_check("a rest ends it and starts the count again: the next 3:00 changes nothing (%s)" % g.date(),
		rested == [t.GOOD, t.GOOD, t.GOOD, t.GOOD] and g.day() == 6 and _worst_of_each() == rested
		and _hit_points() == [31, 31, 24, 24])
	# Without food: 31 / 3 + 1 and 24 / 3 + 1 on the second day, then a quarter of that and 1.
	g.party.Food = 0
	await _wait_until_dawn(r)
	var second := _hit_points()
	await _wait_until_dawn(r)
	_check("without food the hit points fall as the game has it: %s on the second day, %s on the third" % [second, _hit_points()],
		second == [11, 11, 9, 9] and _hit_points() == [3, 3, 3, 3] and int(g.party.Food) == 0
		and _worst_of_each() == [t.WEAK, t.WEAK, t.WEAK, t.WEAK])
	# The fourth day: each in turn dies 20 times in 100, or else goes Insane 40 in 100 (these dice: 4).
	t.rng.seed = 4
	await _wait_until_dawn(r)
	var fourth: float = g.day() * g.DAY + 3.0 * 60.0
	var serena: Dictionary = t.members[2]
	_check("on the fourth, by these dice, Serena dies at 3:00, without hit points or spell points, and Alexis goes Insane (%s)" % [
		", ".join(_worst_of_each().map(func(c: int) -> String: return t.word(c)))],
		_worst_of_each() == [t.WEAK, t.INSANE, t.DEAD, t.WEAK] and t.since(3, t.DEAD) == fourth and t.since(2, t.INSANE) == fourth
		and int(serena.hp) == 0 and int(serena.sp) == 0 and _hit_points() == [1, 1, 0, 1])
	r.close()
	# Exit passes a wait at once: a day counts from the 5th to the 6th, none from the 28th to
	# the 1st, where the day of the month is not higher (0x4881da).
	var counted: Array = []
	for day in [4, 27]:
		t.setup(g.world.get("party", []))
		g.set_clock(day * g.DAY + 9.0 * 60.0)
		g._unhandled_input(_key(KEY_R))
		_click_rest(r, "dawn")
		_click_rest(r, "exit")
		await _drawn(2)
		counted.append([g.day(), g.hour(), t.days_without_rest])
	_check("Exit from a wait passes 3:00 at once: it counts from the 5th to the 6th, and as in the game not from the 28th to the 1st (day, hour, count: %s)" % [counted],
		counted == [[5, 5, 1], [28, 5, 0]])
	t.setup(g.world.get("party", []))
	g.set_clock(clock)
	g.party.Food = food
	g.clear_message()
	await _frames(5)


## Wait until Dawn on the open Rest screen, to its end, and a drawn frame for what it changed.
func _wait_until_dawn(r: Control) -> void:
	_click_rest(r, "dawn")
	await _rest_screen_idle(r)
	await _drawn(1)


## Every member's hit points.
func _hit_points() -> Array:
	return g.team.members.map(func(m: Dictionary) -> int: return int(m.hp))


## Scripts reading and changing the members' own numbers (events.gd; docs/FORMATS.md, "What
## scripts read and change of a member"), by scripts of its own for the members ForPlayer
## chooses, and by one of New Sorpigal's.  The numbers are worked out by hand from the game's
## rules for the Quick Start party: Roderick, Alexis, Serena and Zoltan with 31, 31, 24, 24
## hit points and 7, 7, 22, 22 spell points.  Starts with a new party and ends with one, with
## the clock and the food as they were.
func _scripts_on_members(_o: Control) -> void:
	var t: RefCounted = g.team
	var clock: float = g.time
	var food := int(g.party.get("Food", 0))
	# Whom ForPlayer chooses: one, All, the selected one (Alexis), one at random.
	for gift in [["Add", "SP", 5], ["Set", "MightBonus", 10], ["Add", "FireResistance", 7]]:
		var what := "%s %s %d" % gift
		var got: Array = [3, 5, 4].map(func(who: int) -> Array: return _gets(who, gift))
		_check("%s for Player4, for All and for the selected Alexis: they have it and nobody else (%s)" % [what, got],
			got == [[4], [1, 2, 3, 4], [2]])
		var lucky := {}
		for k in 60:
			lucky[_gets(6, gift)] = true
		_check("%s for Random: one member at a time, and in sixty times each of them (%s)" % [what, lucky.keys()],
			lucky.size() == 4 and [1, 2, 3, 4].all(func(n: int) -> bool: return lucky.has([n])))
	t.setup(g.world.get("party", []))
	_check("Compare SP is true when one of the chosen has the points: 22 for Player4 and for All, not for Player1",
		_asks(3, "SP", 22) and not _asks(3, "SP", 23) and _asks(5, "SP", 22) and not _asks(5, "SP", 23) and not _asks(0, "SP", 22))
	var of_selected: Array = [1, 2, 3, 4].map(func(n: int) -> bool: return t.choose(n) and _asks(4, "SP", 22))
	var of_random: Array = range(60).map(func(_k: int) -> bool: return _asks(6, "SP", 22))
	_check("for the selected one it asks the one selected: 22 points for Serena and Zoltan, not for Roderick and Alexis (%s); for Random it is true of some and false of others" % [of_selected],
		of_selected == [false, false, true, true] and of_random.has(true) and of_random.has(false))
	# Spell points: up to the full ones, down to 0.
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "SP", "value": 3}])
	var points: Array = [_spell_points()]
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Add", "var": "SP", "value": 10}])
	points.append(_spell_points())
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Subtract", "var": "SP", "value": 12}])
	points.append(_spell_points())
	_check("Set SP 3, Add SP 10 up to the full ones, Subtract SP 12 down to 0 (%s)" % [points],
		points == [[3, 3, 3, 3], [7, 7, 13, 13], [0, 0, 1, 1]])
	# Hit points: Subtract is a blow (0x47fee0).
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Subtract", "var": "HP", "value": 5},
		{"op": "ForPlayer", "who": 1}, {"op": "Subtract", "var": "HP", "value": 31},
		{"op": "ForPlayer", "who": 2}, {"op": "Subtract", "var": "HP", "value": 100}])
	_check("Subtract HP hurts as a blow does: 5 leaves Roderick 26, 31 leave Alexis Unconscious, 100 leave Serena Dead (%s; %s)" % [
		_hit_points(), ", ".join(_worst_of_each().map(func(c: int) -> String: return t.word(c)))],
		_hit_points() == [26, 0, -76, 24] and _worst_of_each() == [t.GOOD, t.UNCONSCIOUS, t.DEAD, t.GOOD])
	_check("Compare HP asks for the hit points, HasFullHP whether they are full, whatever the value: Roderick has 26 and not all of them, Zoltan all",
		_asks(0, "HP", 26) and not _asks(0, "HP", 27) and not _asks(0, "HasFullHP", 0) and _asks(3, "HasFullHP", 99) and _asks(5, "HasFullHP", 0))
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "HP", "value": 20}])
	var health: Array = [_hit_points()]
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Add", "var": "HP", "value": 6}])
	health.append(_hit_points())
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Add", "var": "HasFullHP", "value": 0}])
	health.append(_hit_points())
	_script([{"op": "ForPlayer", "who": 1}, {"op": "Set", "var": "HasFullHP", "value": 0},
		{"op": "ForPlayer", "who": 0}, {"op": "Subtract", "var": "HasFullHP", "value": 5}])
	health.append(_hit_points())
	_check("Set HP 20, Add HP 6 up to the full ones, Add and Set HasFullHP fill them, Subtract HasFullHP does nothing (%s)" % [health],
		health == [[20, 20, 20, 20], [26, 26, 24, 24], [31, 26, 24, 24], [31, 31, 24, 24]])
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "SP", "value": 0}])
	var drained: bool = _asks(5, "HasFullSP", 0)
	_script([{"op": "ForPlayer", "who": 2}, {"op": "Add", "var": "HasFullSP", "value": 0}])
	_check("Add HasFullSP fills Serena's spell points (%s), and Compare HasFullSP is true for her alone" % [_spell_points()],
		_spell_points() == [0, 0, 22, 0] and not drained and _asks(2, "HasFullSP", 0) and not _asks(0, "HasFullSP", 0))
	# Statistics: the base, the bonus, and both as worked out.
	t.setup(g.world.get("party", []))
	var blows: Array = _blows()
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Set", "var": "MightBonus", "value": 10}])
	_check("Set MightBonus 10 for Roderick: his blow adds 5 instead of 2, nobody else's changes (dice %s, then %s)" % [blows, _blows()],
		blows == [[3, 3, 2], [4, 2, 0], [2, 4, -1], [2, 2, -1]] and _blows() == [[3, 3, 5], [4, 2, 0], [2, 4, -1], [2, 2, -1]])
	g.show_party()
	_check("and the party's list says Might 27", g.last_message.contains("Might 27, Intellect 5, Personality 15, Endurance 15, Accuracy 15, Speed 13, Luck 6"))
	g.clear_message()
	_check("Compare MightBonus asks for the bonus (10), BaseMight for the base (17), CurrentMight for the two together (27)",
		_is(0, "MightBonus", 10) and _is(0, "BaseMight", 17) and _is(0, "CurrentMight", 27) and _asks(5, "CurrentMight", 27) and not _asks(1, "CurrentMight", 27))
	var bonuses: Array = []
	for change in [["Set", 266], ["Add", 300], ["Subtract", 270]]:
		_script([{"op": "ForPlayer", "who": 0}, {"op": change[0], "var": "CurrentMight", "value": change[1]}])
		bonuses.append(int(t.members[0].bonus.stats[0]))
	_check("Set, Add and Subtract CurrentMight change the bonus: Set 266 keeps the low byte, 10; Add 300 stops at 255; Subtract 270 leaves -15 (%s) and Might 2" % [bonuses],
		bonuses == [10, 255, -15] and _is(0, "CurrentMight", 2) and _is(0, "BaseMight", 17))
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Set", "var": "BaseMight", "value": 21}, {"op": "Set", "var": "BaseIntellect", "value": 22},
		{"op": "Set", "var": "BasePersonality", "value": 23}, {"op": "Set", "var": "BaseEndurance", "value": 24}, {"op": "Set", "var": "BaseSpeed", "value": 25},
		{"op": "Set", "var": "BaseAccuracy", "value": 26}, {"op": "Set", "var": "BaseLuck", "value": 27}])
	_check("each statistic by its name (%s)" % t.describe(1)[1], t.describe(1)[1] == "Might 21, Intellect 22, Personality 23, Endurance 24, Accuracy 26, Speed 25, Luck 27")
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 5}] + ["Might", "Intellect", "Personality", "Endurance", "Speed", "Accuracy", "Luck"].map(
		func(name: String) -> Dictionary: return {"op": "Add", "var": "Base" + name, "value": 20}))
	var full: Array = t.members.map(func(m: Dictionary) -> Array: return [int(m.full_hp), int(m.full_sp), int(m.ac)])
	_check("+20 to every statistic of everyone lifts the full hit points, the full spell points and the armour class (%s), not the points they have (%s, %s)" % [
		full, _hit_points(), _spell_points()], full == [[49, 13, 20], [49, 13, 6], [36, 37, 6], [36, 37, 6]]
		and _hit_points() == [31, 31, 24, 24] and _spell_points() == [7, 7, 22, 22])
	# New Sorpigal's fountain of Might (event 150): once for a member until its bonus is gone.
	t.setup(g.world.get("party", []))
	t.choose(2)
	g.events.run(150)
	var drunk: Array = [g.last_message]
	g.clear_message()
	g.events.run(150)
	drunk.append(g.last_message)
	_check("the selected Alexis drinks from New Sorpigal's fountain of Might (oute3 event 150) once: Might 24, nobody else's changes (%s)" % [drunk],
		drunk == ["+10 Might temporary.", "Refreshing!"] and _is(1, "CurrentMight", 24) and [0, 2, 3].all(func(who: int) -> bool: return _is(who, "MightBonus", 0)))
	g.clear_message()
	# Resistances, level, armour class and age.
	t.setup(g.world.get("party", []))
	var kinds := ["Fire", "Electricity", "Cold", "Poison", "Magic"]
	var hardens: Array = [{"op": "ForPlayer", "who": 2}]
	for k in 5:
		hardens.append({"op": "Add", "var": kinds[k] + "Resistance", "value": k + 1})
		hardens.append({"op": "Set", "var": kinds[k] + "ResistanceBonus", "value": k + 11})
	_script(hardens)
	var serena: Dictionary = t.members[2]
	_check("each resistance and its bonus by its name, Serena's alone (%s, %s)" % [serena.resistances, serena.bonus.resistances],
		str(serena.resistances) == "[1, 2, 3, 4, 5]" and str(serena.bonus.resistances) == "[11, 12, 13, 14, 15]" and range(5).all(func(k: int) -> bool:
			return _is(2, kinds[k] + "Resistance", k + 1) and _is(2, kinds[k] + "ResistanceBonus", k + 11) and _is(0, kinds[k] + "Resistance", 0)))
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Set", "var": "BaseLevel", "value": 5}, {"op": "Set", "var": "LevelBonus", "value": 10},
		{"op": "Set", "var": "ACBonus", "value": 40}, {"op": "Set", "var": "AC", "value": 3}])
	var roderick: Dictionary = t.members[0]
	_check("level 5 and 10 more give Roderick 73 full hit points and 21 full spell points, armour class 40 more 54 (%d, %d, %d); AC itself cannot be set" % [
		roderick.full_hp, roderick.full_sp, roderick.ac], int(roderick.full_hp) == 73 and int(roderick.full_sp) == 21 and int(roderick.ac) == 54
		and _is(0, "BaseLevel", 5) and _is(0, "LevelBonus", 10) and _is(0, "ACBonus", 40) and _is(0, "AC", 54))
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Subtract", "var": "BaseLevel", "value": 257}, {"op": "Subtract", "var": "LevelBonus", "value": 258},
		{"op": "Subtract", "var": "ACBonus", "value": 259}])
	_check("Subtract takes the low byte of the value from a level and an armour class: 257, 258 and 259 take 1, 2 and 3",
		_is(0, "BaseLevel", 4) and _is(0, "LevelBonus", 8) and _is(0, "ACBonus", 37))
	t.setup(g.world.get("party", []))
	var young: bool = _asks(0, "Age", 21) and not _asks(0, "Age", 27)       # born 1139-1144, the year is 1165
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Add", "var": "Age", "value": 50}, {"op": "Subtract", "var": "Age", "value": 10}])
	var old: String = t.describe(1)[1]
	_check("40 years older, Roderick's statistics are those of the band from 50 to 99 (%s): 25 full hit points and 10 full spell points (%d, %d)" % [
		old, t.members[0].full_hp, t.members[0].full_sp], young and _asks(0, "Age", 61) and not _asks(0, "Age", 67)
		and old == "Might 12, Intellect 7, Personality 22, Endurance 11, Accuracy 15, Speed 13, Luck 6"
		and int(t.members[0].full_hp) == 25 and int(t.members[0].full_sp) == 10)
	_script([{"op": "ForPlayer", "who": 0}, {"op": "Set", "var": "Age", "value": 0}])
	_check("Set Age 0 makes him as old as he is", not _asks(0, "Age", 27) and int(t.members[0].full_hp) == 31)
	if g.sounds != null:
		g.sounds.heard.clear()
		_script([{"op": "ForPlayer", "who": 0}, {"op": "Add", "var": "Age", "value": 0}, {"op": "Add", "var": "HasFullHP", "value": 0}, {"op": "Set", "var": "AC", "value": 1}])
		var silent: bool = g.sounds.heard.is_empty()
		_script([{"op": "ForPlayer", "who": 0}, {"op": "Add", "var": "HP", "value": 1}, {"op": "Add", "var": "SP", "value": 1}, {"op": "Set", "var": "LuckBonus", "value": 1},
			{"op": "Add", "var": "BaseLevel", "value": 1}, {"op": "Add", "var": "ColdResistance", "value": 1}])
		_check("each of them chimes, but age, armour class and the full points do not", silent and g.sounds.heard == [Sounds.QUEST, Sounds.QUEST, Sounds.QUEST, Sounds.QUEST, Sounds.QUEST])
	# Skills: the whole byte, the level with 64 more for Expert and 128 for Master.
	t.setup(g.world.get("party", []))
	_check("Compare Skill26 asks for Perception: Alexis has it at 1, Roderick not at all", _is(1, "Skill26", 1) and _is(0, "Skill26", 0) and _asks(5, "Skill26", 1))
	var fire: Array = []
	for mastery in 3:       # Zoltan's Fire at 10, Normal, Expert and Master
		t.learn(mastery, 10, 0)
		fire.append([10, 74, 138].map(func(value: int) -> bool: return _is(3, "Skill12", value)))
	_check("Expert counts 64 more and Master 128: 10, 74 and 138 for Fire at 10", fire == [[true, false, false], [false, true, false], [false, false, true]])
	# CheckSkill, by hand from 0x43c94f, of the same three: Normal, Expert and Master asked for at 10,
	# then no mastery at 11.
	var checked: Array = []
	for mastery in 3:
		t.learn(mastery, 10, 0)
		checked.append([[0, 10], [1, 10], [2, 10], [0, 11]].map(func(asked: Array) -> bool: return _checks(3, 12, asked[0], asked[1])))
	_check("CheckSkill counts the level without the mastery, and passes for any mastery where it asks for none, else for the one it asks for alone (%s)" % [checked],
		checked == [[true, false, false, false], [true, true, false, false], [true, false, true, false]])
	_script([{"op": "ForPlayer", "who": 3}, {"op": "Subtract", "var": "Skill12", "value": 4}])
	_check("Subtract Skill12 4 leaves Zoltan Fire at 6, Master still (%s)" % t.describe(4)[2],
		_is(3, "Skill12", 134) and t.describe(4)[2].contains("Fire Master 6") and _is(1, "Skill12", 138))
	t.forget()
	g.clear_message()
	# Set and Add of a skill, by hand from 0x440fa1 and 0x441d89: Alexis's Perception, 1 at first.
	t.setup(g.world.get("party", []))
	var perception: Array = []
	for change in [["Set", 4], ["Set", 70], ["Set", 1], ["Set", 138]]:
		perception.append(_skill_after(change))
	_check("Set Skill26 4 joins the level's bits and 1, 5; 70 is Expert 6; 1 joins its 6 and takes the mastery, 7; 138 is Master 10 (%s)" % [perception],
		perception == ["Normal 5", "Expert 6", "Normal 7", "Master 10"] and _is(0, "Skill26", 0))
	t.setup(g.world.get("party", []))
	perception.clear()
	for change in [["Add", 1], ["Add", 64], ["Set", 70], ["Add", 64], ["Add", 2]]:
		perception.append(_skill_after(change))
	_check("Add Skill26 1 to 1 leaves 1, for it joins the bits; 64 makes it 60; of Expert 6 64 makes Expert 60, then 2 joins its 60 and takes the mastery, 62 (%s)" % [perception],
		perception == ["Normal 1", "Normal 60", "Expert 6", "Expert 60", "Normal 62"])
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "Skill7", "value": 1}])
	_check("Set Skill7 1 for All, as in the sci-fi map's event 61, gives everyone the Blaster at 1",
		range(4).all(func(who: int) -> bool: return _is(who, "Skill7", 1)))
	_numbers_in_a_fight()
	# What the game notes of one member, such as a fountain it has drunk from for good (0x44016e).
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 1}, {"op": "Set", "var": "PlayerBit", "value": 10}, {"op": "Add", "var": "PlayerBit", "value": 12}])
	var noted: Array = [_asks(1, "PlayerBit", 10), _asks(1, "PlayerBit", 12), _asks(1, "PlayerBit", 3), _asks(0, "PlayerBit", 10)]
	_script([{"op": "ForPlayer", "who": 1}, {"op": "Subtract", "var": "PlayerBit", "value": 10}])
	noted.append(_asks(1, "PlayerBit", 10))
	_check("PlayerBit 10 and 12 are noted of Alexis, not 3, and nothing of Roderick; Subtract forgets 10 (%s)" % [noted],
		noted == [true, true, false, false, false])
	# What ends the bonuses (0x484520): a rest as it begins ...
	var r: Control = g.rest
	if r == null:
		return
	g.party.Food = 20
	t.setup(g.world.get("party", []))
	var ages := _ages()
	_script(_blessed())
	var high := _hit_points()
	g._unhandled_input(_key(KEY_R))
	_seed_rest(r, false)
	_click_rest(r, "rest")
	_check("a rest as it begins takes the bonuses away, but not the age's, and leaves the base: Roderick's BaseMight 19 (full hit points %s before)" % [high],
		r.state == r.RESTING and high == [46, 46, 34, 34] and _unblessed() and _is(0, "BaseMight", 19)
		and _hit_points() == [31, 31, 24, 24] and _ages() == ages.map(func(years: int) -> int: return years + 5))
	await _rest_screen_idle(r)
	# ... and each day from the fourth without one.
	t.setup(g.world.get("party", []))
	g.set_clock(THURSDAY)
	ages = _ages()
	_script(_blessed())
	g._unhandled_input(_key(KEY_R))
	for day in 3:
		await _wait_until_dawn(r)
	var third: bool = range(4).all(func(who: int) -> bool: return _is(who, "MightBonus", 10))
	t.rng.seed = 4
	await _wait_until_dawn(r)
	r.close()
	_check("the third day without a rest leaves the bonuses, the fourth ends them, but not the age's (%d days)" % t.days_without_rest,
		third and t.days_without_rest == 4 and _unblessed() and _ages() == ages.map(func(years: int) -> int: return years + 5))
	# Shift+K's 2000 spell points and 50 of every statistic stay until its fourth press.  Of the
	# full points the statistics give 8 (Roderick, Alexis) and 21 (Serena, Zoltan); 2 of
	# Roderick's Might are _blessed()'s, for good.
	t.setup(g.world.get("party", []))
	g._unhandled_input(_viewer_key(KEY_K))
	_script(_blessed())
	t.rest_and_heal()
	var learnt := _spell_points()
	var strong: String = t.describe(1)[1]
	for press in 3:
		g._unhandled_input(_viewer_key(KEY_K))
	_check("Shift+K's 2000 spell points and 50 of every statistic outlast a rest (%s; %s) and go with its fourth press" % [learnt, strong],
		learnt == [2015, 2015, 2043, 2043] and strong == "Might 69, Intellect 55, Personality 65, Endurance 65, Accuracy 65, Speed 63, Luck 56"
		and t.describe(1)[1] == "Might 19, Intellect 5, Personality 15, Endurance 15, Accuracy 15, Speed 13, Luck 6" and t.members.map(func(m: Dictionary) -> int: return int(m.full_sp)) == [7, 7, 22, 22])
	t.setup(g.world.get("party", []))
	g.set_clock(clock)
	g.party.Food = food
	g.clear_message()
	await _frames(5)


## The members (1-4) who have `gift`, [op, variable, value], after a script gave it to the ones
## ForPlayer `who` chooses in a new party without spell points, Alexis being selected.
func _gets(who: int, gift: Array) -> Array:
	g.team.setup(g.world.get("party", []))
	for m in g.team.members:
		m.sp = 0
	g.team.choose(2)
	_script([{"op": "ForPlayer", "who": who}, {"op": gift[0], "var": gift[1], "value": gift[2]}])
	return range(1, 5).filter(func(n: int) -> bool: return _asks(n - 1, gift[1], gift[2]))


## What scripts give counts in a fight: a resistance and the Luck bonus against attacks of a
## kind (0x47f670), and the Speed bonus for who acts next (0x487895).  A creature of the map
## strikes for 160, so that each halving shows.
func _numbers_in_a_fight() -> void:
	var t: RefCounted = g.team
	var c: RefCounted = g.level.herd.all[0]
	var kind: Dictionary = c.kind
	var losses := func(type: String) -> Array:
		c.kind = kind.merged({"prefers": "0", "attacks": [{"type": type, "dice": [1, 1, 159], "chance": 100}]}, true)
		var out: Array = [[], [], [], []]
		for k in 120:
			for m in t.members:
				m.hp = 1000
			g.combat._strike_party(c, 0, 520)       # a missile that always hits
			for n in 4:
				if int(t.members[n].hp) < 1000:
					out[n].append(1000 - int(t.members[n].hp))
		c.kind = kind
		return out
	var whole := func(lost: Array) -> bool: return not lost.is_empty() and lost.all(func(d: int) -> bool: return d == 160)
	var softened := func(lost: Array) -> bool:
		return lost.all(func(d: int) -> bool: return d in [160, 80, 40, 20, 10]) and lost.count(10) * 3 > lost.size()
	g.combat.rng.seed = 6
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 2}, {"op": "Set", "var": "FireResistance", "value": 200}, {"op": "Set", "var": "FireResistanceBonus", "value": 55}])
	var fire: Array = losses.call("Fire")
	var cold: Array = losses.call("Cold")
	_check("Fire resistance 200 and 55 more: a Fire attack of 160 is halved up to four times for Serena, mostly to 10 (%s), and for nobody else; a Cold one for nobody" % [fire[2]],
		softened.call(fire[2]) and [fire[0], fire[1], fire[3]].all(whole) and cold.all(whole))
	t.setup(g.world.get("party", []))
	_script([{"op": "ForPlayer", "who": 1}, {"op": "Set", "var": "LuckBonus", "value": 255}])     # Luck 261: a bonus of 17, so 17 in 47 halve it
	var energy: Array = losses.call("Ener")
	var plain: Array = losses.call("Phys")
	_check("Luck helps Alexis against Energy, which nothing resists (%s), and against no blow" % [energy[1]],
		energy[1].has(160) and energy[1].has(80) and [energy[0], energy[2], energy[3]].all(whole) and plain.all(whole))
	# Who acts next once everyone who is ready has had a turn.
	var nexts: Array = []
	for quick in [[], [4], [3, 4]]:
		t.setup(g.world.get("party", []))
		for n in quick:
			_script([{"op": "ForPlayer", "who": n - 1}, {"op": "Set", "var": "SpeedBonus", "value": 10}])
		for n in [1, 2, 3, 4]:
			t.recover(n, 1000.0)
		for m in t.members.slice(1):
			m.recovery = 0.0
		t.tick(0.0)
		nexts.append(t.selected)
	_check("of those who have acted the first is selected again, Alexis; with a Speed bonus Zoltan; with the same one Serena, before him (%s)" % [nexts], nexts == [2, 4, 3])


## A script's Compare of `variable` with `value` for the members ForPlayer `who` chooses.
func _asks(who: int, variable: String, value: int) -> bool:
	g.level.vars.erase("MapVar99")
	_script([{"op": "ForPlayer", "who": who}, {"op": "Compare", "var": variable, "value": value, "jump": 3},
		{"op": "Exit"}, {"op": "Set", "var": "MapVar99", "value": 1}])
	return int(g.level.vars.get("MapVar99", 0)) == 1


## A script's CheckSkill of skill `k` at `mastery` and `level` for the members ForPlayer `who` chooses.
func _checks(who: int, k: int, mastery: int, level: int) -> bool:
	g.level.vars.erase("MapVar99")
	_script([{"op": "ForPlayer", "who": who}, {"op": "CheckSkill", "skill": k, "mastery": mastery, "level": level, "jump": 3},
		{"op": "Exit"}, {"op": "Set", "var": "MapVar99", "value": 1}])
	return int(g.level.vars.get("MapVar99", 0)) == 1


## Alexis's Perception after a script's `change` of it, [op, value].
func _skill_after(change: Array) -> String:
	_script([{"op": "ForPlayer", "who": 1}, {"op": change[0], "var": "Skill26", "value": change[1]}])
	var s: Array = g.team.members[1].skills[26]
	return "%s %d" % [["Normal", "Expert", "Master"][s[1]], s[0]]


## Every member's spell points.
func _spell_points() -> Array:
	return g.team.members.map(func(m: Dictionary) -> int: return int(m.sp))


## `variable` is `value` for a script: Compare is true with it and false with one more.
func _is(who: int, variable: String, value: int) -> bool:
	return _asks(who, variable, value) and not _asks(who, variable, value + 1)


## The dice of every member's blow, [count, sides, add].
func _blows() -> Array:
	return g.team.members.map(func(m: Dictionary) -> Array: return m.melee.dice.map(func(v) -> int: return int(v)))


## A script that gives everyone bonuses, 5 years, 2 Might for good and all their hit points.
func _blessed() -> Array:
	return [{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "MightBonus", "value": 10}, {"op": "Set", "var": "LevelBonus", "value": 5},
		{"op": "Set", "var": "ACBonus", "value": 20}, {"op": "Set", "var": "MagicResistanceBonus", "value": 15}, {"op": "Add", "var": "Age", "value": 5},
		{"op": "Add", "var": "BaseMight", "value": 2}, {"op": "Add", "var": "HP", "value": 100}]


## The bonuses of _blessed() are gone from everyone.
func _unblessed() -> bool:
	return range(4).all(func(who: int) -> bool: return ["MightBonus", "LevelBonus", "ACBonus", "MagicResistanceBonus"].all(
		func(v: String) -> bool: return _is(who, v, 0)))


## Every member's age, as a script's Compare finds it.
func _ages() -> Array:
	return range(4).map(func(who: int) -> int:
		return range(10, 120).filter(func(years: int) -> bool: return _asks(who, "Age", years)).max())


## Run `ops` (dictionaries without their steps) as a map's script, each op its own step.
func _script(ops: Array) -> void:
	var steps: Array = []
	for k in ops.size():
		steps.append(ops[k].merged({"step": k}))
	g.events._run(steps, false, 0)


## The game's Calendar (calendar.gd), with the frame on, at New Sorpigal's start marker.
## T and a click on the frame's Calendar spine open it, with the book's sound and the
## spine pressed, over a world and a clock that stand still, as wide as the opening or in
## the game's 4:3.  At three times it writes what was worked out by hand from the game's
## rules (docs/FORMATS.md, "The Calendar"): Monday 1 January 1165, 9:00 am, a new moon;
## Tuesday 16 May 1165, 12:05 pm, a full moon; Friday 12 October 1166, 8:15 pm, dusk and a
## three quarter moon, which the game shows with the half moon's picture.  On it T and R
## do nothing and a click on the page does nothing, as in the game; the Exit tab is named
## in the status bar.  The Exit tab and Esc close it, with the book's sound.  Ends with the
## clock as it was.
func _calendar(o: Control) -> void:
	var c: Control = g.calendar
	_check("the build has the Calendar", c != null)
	if c == null:
		return
	var s: Node = g.sounds
	var clock: float = g.time
	g.set_clock(9 * 60.0)           # Monday 1 January 1165, 9:00 am
	g.clear_message()
	if s != null:
		s.heard.clear()
	g._unhandled_input(_key(KEY_T))
	var spine_pressed: bool = c.button_pressed
	await _drawn(3)
	_check("T opens it in the frame, with the book's sound and the frame's spine pressed, over a world that stands still",
		g.calendar_open() and g.framed and spine_pressed and g._world.process_mode == Node.PROCESS_MODE_DISABLED
		and (s == null or s.heard == [Sounds.BOOK_OPEN]))
	var shown: Dictionary = c.shown()
	_check("its title and the names of its lines are the game's (%s: %s)" % [shown.title, ", ".join(shown.names)],
		shown.title == "Time in Enroth" and shown.names == ["Time", "Day", "Month", "Year", "Moon", "Location"])
	_check("on Monday 1 January 1165 at 9:00 am it writes the game's lines (%s; %s; %s; %s; %s moon, %s; %s)" % [
		shown.time, shown.day, shown.month, shown.year, shown.moon, shown.picture, shown.location],
		shown.time == "9:00 am - Day" and shown.day == "1 - Monday" and shown.month == "1 - January"
		and shown.year == "1165" and shown.moon == "New" and shown.picture == "moon_new" and shown.location == "New Sorpigal")
	var stood: float = g.time
	await _drawn(20)
	_check("the clock stands while it is open", g.time == stood)
	_check("it is in the middle of the opening (%d wider), the world not drawn beside it, as the Rest screen" % c.wide,
		c.wide == o.wide and c.origin.x == o.origin.x + floorf(c.wide / 2.0 * c.unit) and not g._view.visible)
	await _snap("00_calendar")
	g.set_original_shape(true)
	await _drawn(2)
	_check("in the game's 4:3 the book fills the opening", c.wide == 0.0 and c.origin == o.origin)
	await _snap("00_calendar_original")
	g.set_original_shape(false)
	await _drawn(2)
	stood = (4 * 28 + 15) * g.DAY + 12 * 60.0 + 5.0       # Tuesday 16 May 1165, 12:05 pm
	g.set_clock(stood)
	await _drawn(5)
	shown = c.shown()
	_check("on Tuesday 16 May 1165 at 12:05 pm: %s; %s; %s; %s; %s moon, %s; %s; the clock stands" % [
		shown.time, shown.day, shown.month, shown.year, shown.moon, shown.picture, shown.location],
		shown.time == "12:05 pm - Day" and shown.day == "16 - Tuesday" and shown.month == "5 - May"
		and shown.year == "1165" and shown.moon == "Full" and shown.picture == "moon_ful"
		and shown.location == "New Sorpigal" and g.time == stood)
	stood = (336 + 9 * 28 + 11) * g.DAY + 20 * 60.0 + 15.0     # Friday 12 October 1166, 8:15 pm
	g.set_clock(stood)
	await _drawn(5)
	shown = c.shown()
	_check("on Friday 12 October 1166 at 8:15 pm: %s; %s; %s; %s; %s moon, %s; %s; the clock stands" % [
		shown.time, shown.day, shown.month, shown.year, shown.moon, shown.picture, shown.location],
		shown.time == "8:15 pm - Dusk" and shown.day == "12 - Friday" and shown.month == "10 - October"
		and shown.year == "1166" and shown.moon == "Three Quarter" and shown.picture == "moon_2"
		and shown.location == "New Sorpigal" and g.time == stood)
	await _snap("00_calendar_1166")
	# What does nothing on it, as in the game.
	if s != null:
		s.heard.clear()
	g._unhandled_input(_key(KEY_T))
	g._unhandled_input(_key(KEY_R))
	_click_page(c, c.MOON + Vector2(30.0, 30.0))
	await _drawn(2)
	_check("on it T, R and a click on the page do nothing: it stays open, the Rest screen does not open",
		g.calendar_open() and not g.rest_open() and (s == null or s.heard.is_empty()))
	var tab: Vector2 = c.origin + c.EXIT.get_center() * c.unit
	c.point(tab)
	await _drawn(2)
	_check("over the Exit tab the status bar says \"%s\"" % o.status, o.status == "Exit")
	_click_page(c, c.EXIT.get_center())
	_check("the Exit tab closes it with the book's sound, and the world goes on",
		not g.calendar_open() and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and (s == null or s.heard == [Sounds.BOOK_CLOSE]))
	await _drawn(2)
	if s != null:
		s.heard.clear()
	var spine: Vector2 = o.origin + (o.SPINE.get_center() + Vector2(o.wide, 0.0)) * o.unit
	_check("a click on the frame's Calendar spine opens it too", o.press(spine) and g.calendar_open()
		and c.button_pressed and (s == null or s.heard == [Sounds.BOOK_OPEN]))
	await _drawn(2)
	g._unhandled_input(_key(KEY_ESCAPE))
	_check("Esc closes it, and the menu does not open", not g.calendar_open() and not g.menu_open()
		and (s == null or s.heard == [Sounds.BOOK_OPEN, Sounds.BOOK_CLOSE]))
	g.set_clock(clock)
	g.clear_message()
	await _frames(5)


## Timers (docs/FORMATS.md, "Timers"), by the scripts of the maps that have them, from Thursday
## 4 January 1165 on.  Ends at New Sorpigal's start marker, with the clock as it was; what the
## scripts of the maps had noted is forgotten.
func _timers(_o: Control) -> void:
	var clock: float = g.time
	var food := int(g.party.get("Food", 0))
	await _timer_with_an_interval()
	await _timer_by_the_day()
	await _timer_at_noon()
	await _timer_by_the_week()
	await _refill_timer()
	await _trap_on_a_timer()
	g.set_clock(clock)
	g.party.Food = food
	g.team.setup(g.world.get("party", []))
	g.clear_message()
	for map in ["d01", "d04", "d10", "outd2", "oute3"]:
		g.saved.erase(map)
	await _frames(20)


## Dragoons' Keep (event 41, every 15 half minutes once MapVar2 is 1): it counts the time the
## Rest screen passed when the screen has closed, says its line in the status bar, and fires once
## for a rest of eight hours, not 64 times.  Its lines give way to each other and to what the
## party does, but not the viewer's longer texts to them.
func _timer_with_an_interval() -> void:
	var r: Control = g.rest
	if r == null:
		return
	g.set_clock(THURSDAY)
	g.enter("d10", {})
	r.open()            # at once, whoever is near: the clock stands from the party's coming on
	g.level.vars.MapVar2 = 1
	g.clear_message()
	g.last_message = ""
	var seen: Array = []
	for button in ["five", "five", "rest"]:
		if not g.rest_open():
			r.open()
		if button == "rest":
			g.party.Food = 10
			_seed_rest(r, false)
		_click_rest(r, button)
		await _rest_screen_idle(r)
		if g.rest_open():
			await _drawn(2)
			seen.append(int(g.level.vars.MapVar2))
			_click_rest(r, "exit")
		await _drawn(2)
		seen.append(int(g.level.vars.MapVar2))
		seen.append(g.last_message)
	_check("a timer of 7 and a half minutes has not fired after 5, fires after 10 once the Rest screen has closed, with its line, and once for a rest of 8 hours (%s)" % [seen],
		seen == [1, 1, "", 1, 2, "Rats!", 3, "Rats!"] and not g.level.vars.has("MapVar4") and g.time >= 3.0 * g.DAY + 17.0 * 60.0 + 10.0)
	g.pass_time(6.5)
	await _drawn(2)
	var early: String = g.last_message
	g.pass_time(1.0)
	await _drawn(2)
	_check("it fires again after 7 and a half minutes, not after 6 and a half, its line in place of the one before (%s, %s)" % [
		early, g.last_message.replace("\n", " / ")], early == "Rats!" and g.last_message == "Are those footsteps?")
	_script([{"op": "StatusText", "str": 0, "text": "Refreshing!"}])
	_check("what the party does next is said in its place too (%s)" % g.last_message.replace("\n", " / "), g.last_message == "Refreshing!")
	g.show_party()
	var list: String = g.last_message
	g.level.vars.MapVar4 = 0
	g.pass_time(8.0)
	await _drawn(2)
	_check("but the party's list stays when it fires", int(g.level.vars.MapVar4) == 1 and g.last_message == list)


## Goblinwatch (event 65, each day at 0:00:01, puts MapVar13 back to 0).
func _timer_by_the_day() -> void:
	var r: Control = g.rest
	if r == null:
		return
	g.set_clock(THURSDAY)
	g.enter("d01", {})
	g.level.vars.MapVar13 = 1
	var seen: Array = []
	for at in [[3, "23:59"], [4, "0:01"]]:
		await _until(at[0], at[1])
		seen.append(int(g.level.vars.MapVar13))
	_check("a timer of each day has not fired at 23:59 on the day the party came, and has at 0:01 (%s)" % [seen], seen == [1, 0])
	await _until(4, "9:00")
	g.level.vars.MapVar13 = 1
	r.open()
	await _wait_until_dawn(r)
	seen = [g.day(), int(g.level.vars.MapVar13)]
	_click_rest(r, "exit")
	await _drawn(2)
	seen.append(int(g.level.vars.MapVar13))
	g.level.vars.MapVar13 = 1
	await _until(5, "9:00")
	seen.append(int(g.level.vars.MapVar13))
	_check("a wait until dawn passes over it: it fires when the Rest screen has closed, not before, and once (%s)" % [seen], seen == [5, 1, 0, 1])


## Hall of the Fire Lord (event 56, each day at 12:00, lets event 50 refresh the party again).
## Its refill timer (57) does the same and is due at once on a first visit, so the party comes
## back from one, within the day: then that is due at the same time.
func _timer_at_noon() -> void:
	g.set_clock(3.0 * g.DAY + 8.0 * 60.0)
	g.enter("d04", {})
	await _until(3, "8:30")
	g.enter("d01", {})
	g.enter("d04", {})
	var refreshes := func() -> bool: return _says(50).ends_with("Magically Refreshing!")
	var seen: Array = [refreshes.call(), refreshes.call()]
	for at in [[3, "11:59"], [3, "12:30"], [4, "11:59"], [4, "12:00"]]:
		await _until(at[0], at[1])
		seen.append(refreshes.call())
	_check("a timer of 12:00 on a map entered at 8:30 fires at 12:00 the next day, not on the same day (%s)" % [seen],
		seen == [true, false, false, false, false, true])


## Bootleg Bay (event 219, each week, puts MapVar9 back to 0).  Shift+G, which builds the map
## again with its other ground, does not start the week anew.
func _timer_by_the_week() -> void:
	g.set_clock(THURSDAY)
	g.enter("outd2", {})
	g.level.vars.MapVar9 = 1
	var seen: Array = []
	for at in [[9, "10:00"], [10, "8:59"], [10, "9:01"]]:
		await _until(at[0], at[1])
		if seen.is_empty():
			g.switch_terrain()
			g.switch_terrain()
		seen.append(int(g.level.vars.MapVar9))
	_check("a timer of each week has not fired six days after the party came, nor a minute before seven, and then has, the ground switched in between (%s)" % [seen], seen == [1, 1, 0])


## New Sorpigal's well of Luck (event 110): its eight drinks come from a refill timer.  Ends in
## New Sorpigal, entered anew.
func _refill_timer() -> void:
	g.set_clock(THURSDAY)
	_first_visit()
	await _until(3, "9:01")
	var drinks := [_says(110)]
	g.level.vars.MapVar70 = 0       # as if it had been drunk dry
	drinks.append(_says(110))
	for hours in [23, 24]:
		g.enter("d01", {})
		g.pass_time(hours * 60.0)
		g.enter("oute3", {})
		g.pass_time(1.0)
		await _drawn(2)
		drinks.append(_says(110))
	_check("the well of Luck is full on a first visit, and once drunk dry not after 23 hours away but after 24 (%s)" % [drinks],
		drinks == ["+2 Luck permanent", "Refreshing!", "Refreshing!", "+2 Luck permanent"])


## New Sorpigal's dragon tower (event 230, every 5 minutes) only casts a spell, which the viewer
## does not do: nothing is said of it.
func _trap_on_a_timer() -> void:
	g.clear_message()
	g.last_message = ""
	g.pass_time(6.0)
	await _drawn(2)
	_check("a trap on a timer says nothing of itself (%s)" % g.last_message, g.last_message == "")


## Nicolai slips away (main.gd, docs/FORMATS.md, "Nicolai slips away"), at New Sorpigal's start
## marker with the frame on: once the Rest screen has closed or a trip is over, event 20 of the
## dialogue script takes him from the party that sneaked him out of the castle, and no other.
## Ends in New Sorpigal with nobody along and the clock as it was.
func _nicolai_slips_away() -> void:
	var r: Control = g.rest
	if r == null:
		return
	const LINE := "It seems that Prince Nicolai disappeared while you were resting."
	const HERE := {along = [13], quests = [90], building = 154, topic = 19}
	const GONE := {along = [], quests = [95], building = 166, topic = 21}
	var clock: float = g.time
	_nicolai_joins()
	await _drawn(3)
	var seen: Array = [_nicolai()]
	g._unhandled_input(_key(KEY_R))
	var opened: bool = g.rest_open()
	var before: float = g.time
	_click_rest(r, "exit")
	g._unhandled_input(_key(KEY_R))         # opened again before the world has been drawn
	await _drawn(3)
	seen.append(_nicolai())
	opened = opened and g.rest_open()
	_click_rest(r, "exit")
	var passed_by: float = g.time - before
	await _drawn(2)
	seen.append(_nicolai())
	_check("Nicolai stays with the party in the world and while the Rest screen is open, closed or not before that, and is gone once the world shows after it, though no time has passed (%s; \"%s\")" % [
		seen, g.last_message.replace("\n", " / ")],
		opened and passed_by == 0.0 and seen == [HERE, HERE, GONE] and g.last_message.ends_with(LINE)
		and not g.last_message.contains("joins you"))
	_nicolai_joins()
	g.ride(g.world.houses["48"].routes.filter(func(route: Dictionary) -> bool: return route.map == "outd3")[0])
	await _drawn(5)
	_check("a trip by coach does the same, and it is said on arrival (%s, %s; \"%s\")" % [
		g.level.map, _nicolai(), g.last_message.replace("\n", " / ")],
		g.level.map == "outd3" and _nicolai() == GONE and g._message_time > 0.0 and g.last_message.contains(LINE))
	g.enter("oute3", {})
	g.saved.erase("outd3")
	await _frames(10)
	# With Angela (195) along too, whoever came first, he is gone all the same and she stays.
	seen = []
	for angela_first in [true, false]:
		_nicolai_joins()
		if angela_first:
			_nobody_along()
			g.events.run_dialogue(ANGELA_JOINS)
			g.events.run_dialogue(18)
		else:
			g.events.run_dialogue(ANGELA_JOINS)
		var both := _who_is_along()
		g._unhandled_input(_key(KEY_R))
		opened = opened and g.rest_open()
		_click_rest(r, "exit")
		await _drawn(2)
		seen.append([both, _who_is_along(), g.last_message.ends_with(LINE)])
	_check("Nicolai slips away after a rest with Angela along as well, whichever of them joined first, and she stays (%s)" % [seen],
		opened and seen == [[[13, 195], [195], true], [[13, 195], [195], true]])
	# With Angela along instead of him, and with him but without his quest; then he joins
	# after such a rest.
	seen = []
	for angela in [true, false]:
		_nicolai_joins()
		if angela:
			_nobody_along()
			g.events.run_dialogue(ANGELA_JOINS)
			g.clear_message()
			g.last_message = ""
		else:
			g.qbits.erase(90)
		var was := _nicolai()
		g._unhandled_input(_key(KEY_R))
		opened = opened and g.rest_open()
		_click_rest(r, "exit")
		await _drawn(2)
		seen.append(_nicolai() == was and g.last_message == "")
	_nicolai_joins()
	await _drawn(3)
	seen.append(_nicolai() == HERE)
	_check("a rest changes nothing with quest 90 and only somebody else along, nor with him and without the quest, and is forgotten when he joins after it (%s)" % [seen],
		opened and seen == [true, true, true])
	var hostile: Array = g.level.herd.all.filter(func(c) -> bool: return g.level.herd.hostility(c) != 0 and g.level.herd.alive(c))
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	if not hostile.is_empty():
		_face(hostile[0], 20.0)
	await _frames(3)
	g._unhandled_input(_key(KEY_R))
	var refused: bool = not g.rest_open() and g.last_message == r.texts.hostile
	await _drawn(3)
	_check("where the game refuses R, near a hostile creature, he stays (%s)" % [_nicolai()], refused and _nicolai() == HERE)
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.reset_physics_interpolation()
	_forget_nicolai()
	g.set_clock(clock)
	g.team.setup(g.world.get("party", []))
	await _frames(5)


## Nicolai asks to be taken out of the castle and joins (his topic, event 18), as if the party
## had never met him before.
func _nicolai_joins() -> void:
	_forget_nicolai()
	g.events.run_dialogue(18)
	g.clear_message()
	g.last_message = ""


func _forget_nicolai() -> void:
	_nobody_along()
	for bit in [90, 95]:
		g.qbits.erase(bit)
	g.npc_house.erase(13)
	g.npc_topics.erase(13)
	g.clear_message()


## Who is with the party, which of quests 90 and 95 the party has, the building Nicolai is in and his
## first topic.
func _nicolai() -> Dictionary:
	return {along = _who_is_along(), quests = [90, 95].filter(func(q: int) -> bool: return g.qbits.has(q)),
		building = int(g.npc_house.get(13, int(g.world.npcs["13"].house))), topic = int(g.topics_of(13)[0])}


## The people with the party (docs/FORMATS.md, "People with the party"), in the sewer of Free Haven,
## where the Prince of Thieves (17) is: he and Sharry (193) join and are handed over by the game's own
## scripts.  Event 8 of the map puts him with the party, her own topic 327 her; Lord Stone's topic 33
## asks for him and pays 10,000 gold, Frank Fairchild's 325 for her and pays 2,000.  Ends in New
## Sorpigal with everything as it was.
func _several_with_the_party() -> void:
	var before := _keep_party()
	g.enter("sewer", {})
	var seen: Array = []
	for hand_over in [33, 325]:
		_only_along([17])
		seen.append(_who_is_along())
		g.events.run_dialogue(327)
		seen.append(_who_is_along())
		g.events.run_dialogue(hand_over)
		seen.append(_who_is_along())
	_check("with the Prince of Thieves along Sharry joins too, and handing over one of them leaves the other with the party (%s)" % [seen],
		seen == [[17], [17, 193], [193], [17], [17, 193], [17]])
	var paid: Array = []
	for along in [[], [193], [17], [17, 193]]:
		var gold: Array = []
		for topic in [33, 325]:
			_only_along(along)
			var had := int(g.party.Gold)
			g.events.run_dialogue(topic)
			gold.append(int(g.party.Gold) - had)
		paid.append(gold)
	_check("a script that asks for one person hears of that one alone: Lord Stone and Frank Fairchild pay with nobody, Sharry, the Prince and both along %s" % [paid],
		paid == [[0, 0], [0, 2000], [10000, 0], [10000, 2000]])
	_restore_party(before)
	g.enter("oute3", {})
	g.saved.erase("sewer")
	g.clear_message()


## What scripts change of the party, copied before a check that runs some, for _restore_party().
func _keep_party() -> Dictionary:
	var kept := {}
	for what in ["party", "qbits", "items", "awards", "npc_topics", "npc_house", "with_party"]:
		kept[what] = g.get(what).duplicate(true)
	return kept


## The party as _keep_party() found it, and its members as they were at the start.
func _restore_party(kept: Dictionary) -> void:
	for what in kept:
		g.set(what, kept[what])
	g.team.setup(g.world.get("party", []))


## `people` join the party by their own scripts, and nobody else is with it (_several_with_the_party()).
func _only_along(people: Array) -> void:
	_nobody_along()
	if people.has(17):
		g.qbits[98] = "the Prince of Thieves"
		g.qbits.erase(170)      # he has not been caught yet
		g.events.run(8)
	if people.has(193):
		g.events.run_dialogue(327)


## The people with the party, by number.
func _who_is_along() -> Array:
	var out: Array = g.with_party.keys()
	out.sort()
	return out


func _nobody_along() -> void:
	g.with_party.clear()


## Stable prices (docs/FORMATS.md, "Stable prices"): while Lady Fleise's quest to fix them (116) is
## open, each stable's keeper has one more topic below the coaches, until this keeper has agreed.
## The last of the nine to agree does it for her (bit 117), and she pays by the days it took.  She
## gives the quest and takes it back by the game's own scripts; the keepers are turned to and
## answered on their boards.  Run in New Sorpigal with the frame on; ends with everything as it was.
func _price_fixing() -> void:
	var h: Control = g.house
	var before := _keep_party()
	var clock: float = g.time
	const TOPIC := "Price Fixing"
	const SORRY := "Sorry, come back another day"
	var morning := _clock("9:00")
	# The stables are opened a hundred times: without the wide picture of the room, which takes the longest.
	var wide_rooms: bool = g.Level.hd_textures
	g.Level.hd_textures = false
	_forget_prices()
	# The Royal Lines on Monday, when a coach leaves, and on Thursday, when none does.
	var seen: Array = []
	for quest in [false, true]:
		if quest:
			g.events.run_dialogue(FIX_PRICES)
		for day in [0, 3]:
			g.set_clock(day * g.DAY + morning)
			h.open(49)
			seen.append(_lines())
	_check("a stable's keeper has the topic only while Lady Fleise's quest is open, below the coaches, and alone on a day when none leaves (%s)" % [seen],
		seen == [["2 days to New Sorpigal"], [SORRY], ["2 days to New Sorpigal", TOPIC], [TOPIC]])
	# Every keeper, on every day of the week: only the topic comes, and only the topic goes.
	var wrong: Array = []
	for id in STABLES:
		h.open(id)
		for day in 7:
			g.set_clock(day * g.DAY + morning)
			_forget_prices()
			h.refresh()
			var coaches := _lines()
			g.events.run_dialogue(FIX_PRICES)
			h.refresh()
			var asked := _lines()
			var done := _agree()
			if asked != coaches.filter(func(l: String) -> bool: return l != SORRY) + [TOPIC] or not done or _lines() != coaches:
				wrong.append([id, day, coaches, asked, _lines()])
	_check("each of the nine keepers has it on every day of the week, and no longer once this one has agreed: the coaches stay as they were (%d wrong%s)" % [
		wrong.size(), ", first %s" % [wrong[0]] if not wrong.is_empty() else ""], wrong.is_empty())
	_forget_prices()
	g.events.run_dialogue(FIX_PRICES)
	g.set_clock(morning)
	h.open(48)
	var agreed := _agree()
	h.open(49)
	var next := _lines()
	var strip: String = h.text()
	var captains := SHIPS.filter(func(id: int) -> bool:
		h.open(id)
		return not _lines().is_empty() and not _lines().has(TOPIC))
	_check("the first keeper's word is not the next one's, who still has it and has not said a thing yet (%s, \"%s\"); no ship's captain has it (%s)" % [next, strip, captains],
		agreed and next == ["2 days to New Sorpigal", TOPIC] and strip == "" and captains == SHIPS)
	# Each keeper the last of nine once, the others before in one direction or the other.
	seen = []
	for last in STABLES:
		_forget_prices()
		g.events.run_dialogue(FIX_PRICES)
		var order := STABLES.filter(func(id: int) -> bool: return id != last)
		if last % 2 == 1:
			order.reverse()
		var all := true
		for id in order:
			h.open(id)
			all = _agree() and all
		var eight := _price_bits()
		h.open(last)
		all = _agree() and all
		if not all or eight != range(147, 156).filter(func(b: int) -> bool: return b != 99 + last) or _price_bits() != [117] + range(147, 156):
			seen.append([last, eight, _price_bits()])
	_check("eight keepers who agreed leave Lady Fleise's bit 117 unset and the ninth sets it, whichever of them is the last (wrong: %s)" % [seen],
		seen.is_empty())
	g.Level.hd_textures = wide_rooms
	# The longest list each keeper has, every coach with Shift+C, in both shapes of the screen; Free
	# Haven's two are the longest of all, three names of two lines each.
	_forget_prices()
	g.events.run_dialogue(FIX_PRICES)
	g.qbits[178] = ""       # the party has been in Free Haven
	g.any_day = true
	wrong = []
	for original in [false, true]:
		g.set_original_shape(original)
		for id in STABLES:
			h.open(id)
			var stand: Array = h.lines.map(func(l: Dictionary) -> Rect2: return l.box)
			var last := stand.size() - 1
			if _lines().size() != (4 if id in [49, 50, 51] else 2) or _lines()[-1] != TOPIC \
					or stand[0].position.y < h.LINES.position.y or stand[last].end.y > h.LINES.end.y \
					or not range(last).all(func(i: int) -> bool: return stand[i].end.y <= stand[i + 1].position.y) \
					or not range(last + 1).all(func(i: int) -> bool: return h.thing_at(stand[i].get_center()) == "line:%d" % i):
				wrong.append([id, original, _lines()])
	g.set_original_shape(false)
	h.open(51)
	_check("with Shift+C the topic stands below all the coaches of each keeper, every line in the list's box, clear of the next and clicked where it stands, in both shapes (Free Haven: %s; wrong: %s)" % [_lines(), wrong],
		wrong.is_empty() and _lines() == ["4 days to Silver Cove", "4 days to Castle Ironfist", "5 days to Darkmoor", TOPIC])
	await _both_shapes("00_stable_coaches")
	g.any_day = false
	g.set_clock(3.0 * g.DAY + morning)
	h.open(49)
	await _both_shapes("00_stable_no_coach")
	_agree()
	await _both_shapes("00_stable_agreed")
	h.close(false)
	# No midnight; 30 of them, in almost 31 times 24 hours and in 30 times; 31, in two minutes more
	# than 30 times 24 hours; and 87.
	seen = []
	for trip in [["3 23:59", "3 23:59"], ["3 0:01", "33 23:59"], ["3 23:59", "33 23:59"], ["3 23:59", "34 0:01"], ["3 9:00", "90 9:00"]]:
		seen.append(_fleise_pays(trip[0], trip[1]))
	_check("30 midnights after she gave the quest Lady Fleise pays 25000 gold, however many hours they took, and 31 midnights after it 5000 (%s)" % [seen],
		seen == [25000, 25000, 25000, 5000, 5000])
	# No script adds to a counter or takes from it, but the game has a rule for both.
	seen = []
	g.party.erase("DayCounter2")
	g.set_clock(3.0 * g.DAY + _clock("23:59"))
	_script([{"op": "Add", "var": "DayCounter2", "value": 7}])
	seen.append(_days_counted())
	g.set_clock(5.0 * g.DAY + _clock("0:01"))
	seen.append(_days_counted())
	_script([{"op": "Subtract", "var": "DayCounter2", "value": 1}])
	seen.append(_days_counted())
	_check("Add starts a day counter at the clock's time as Set does, and Subtract makes it count from day 0 again, whatever the value (%s midnights)" % [seen],
		seen == [0, 2, 5])
	_restore_party(before)
	g.set_clock(clock)
	g.clear_message()


## A picture of the screen across the wide window, and one of it in the game's own 4:3.
func _both_shapes(name: String) -> void:
	for original in [false, true]:
		g.set_original_shape(original)
		await _drawn(3)
		await _snap(name + ("_original" if original else ""))
	g.set_original_shape(false)


## In an open stable: choose the keeper's topic of the prices, where there is one, with a click.
## Whether the keeper agreed: said so, had this keeper's bit set, and stayed on the board.
func _agree() -> bool:
	var line := _lines().find("Price Fixing")
	if line < 0:
		return false
	_take(line)
	return g.house.visible and g.house.chosen == 0 and g.qbits.has(99 + g.house.house_id) \
		and g.house.text().contains("Loretta's got a new scheme")


## Nobody has heard of the stable prices, Lady Fleise included.
func _forget_prices() -> void:
	for bit in [116, 117] + range(147, 156):
		g.qbits.erase(bit)
	g.awards.erase(6)
	g.npc_topics.erase(14)


## Which of the bits of the stable prices are set, Lady Fleise's 117 first.
func _price_bits() -> Array:
	return ([117] + range(147, 156)).filter(func(b: int) -> bool: return g.qbits.has(b))


## What Lady Fleise pays for the quest given at one time and handed in at another, all nine
## keepers having agreed ("3 23:59": a minute to midnight on day 3); 0 if it does not end there.
func _fleise_pays(given: String, back: String) -> int:
	_forget_prices()
	g.set_clock(int(given.get_slice(" ", 0)) * g.DAY + _clock(given.get_slice(" ", 1)))
	g.events.run_dialogue(FIX_PRICES)
	g.qbits[117] = ""
	g.pass_time(int(back.get_slice(" ", 0)) * g.DAY + _clock(back.get_slice(" ", 1)) - g.time)
	var gold := int(g.party.get("Gold", 0))
	g.events.run_dialogue(FLEISE_PAYS)
	return int(g.party.Gold) - gold if g.awards.has(6) and not g.qbits.has(116) else 0


## The midnights DayCounter2 has counted, by the most of them (up to 9) that a script's Compare finds passed.
func _days_counted() -> int:
	return range(1, 10).filter(func(days: int) -> bool: return _asks(0, "DayCounter2", days)).size()


## The way on from inside a building (docs/FORMATS.md, "The screen inside a building"): the board leaves it
## out while the quest bit that guards it is not set.  The High Council's, to the Oracle, has bit 167, which
## the last of the council quests sets, whichever it is; the one behind the Oracle has 169, and the houses
## over the Free Haven Sewer have none.  Run with the frame on; ends with everything as it was.
func _council_door() -> void:
	var h: Control = g.house
	var before := _keep_party()
	var wide_rooms: bool = g.Level.hd_textures
	g.Level.hd_textures = false     # without the wide pictures of the rooms, as in _price_fixing()
	var seen := [_ways_on(COUNCIL, 0)]
	g.npc_house[SLICKER] = 0
	for bit in [0, 169, 167]:
		seen.append(_ways_on(COUNCIL, bit))
	_check("the High Council shows no way on, also when Slicker Silvertongue has left, until quest bit 167 is set (%s)" % [seen],
		seen == [[], [], [], ["Oracle of Enroth"]])
	var sixth: Vector2 = h.FACES[6][5] + h.FACE / 2.0
	var hangs: bool = h.people().size() == 6 and h.thing_at(sixth) == "face:5" and not h.asking()
	await _both_shapes("00_council_door")
	h.press(sixth)
	_check("it hangs as the sixth picture, beside the five councillors who are left, and a click on it asks (%s)" % h.hint(),
		hangs and h.asking() and h.hint() == "Enter Oracle of Enroth")
	seen = []
	for bit in [0, 167, 169]:
		seen.append([_ways_on(ORACLE, bit), h.chosen])
	_check("the Oracle shows the way to the Control Center only with quest bit 169; without it she is alone there and turned to at once (%s)" % [seen],
		seen == [[[], 0], [[], 0], [["Control Center"], -1]])
	seen = SEWER_HOUSES.map(func(id: int) -> Array: return _ways_on(id, 0))
	_check("the six houses over the Free Haven Sewer show their way down without any quest bit (%s)" % [seen],
		seen.size() == 6 and seen.all(func(ways: Array) -> bool: return ways == ["Free Haven Sewer"]))
	seen = []
	for last in COUNCIL_REWARDS:
		h.close(false)
		_council_quests_open()
		var others := COUNCIL_REWARDS.filter(func(topic: int) -> bool: return topic != last)
		if COUNCIL_REWARDS.find(last) % 2 == 1:
			others.reverse()
		for topic in others:
			g.events.run_dialogue(topic)
		h.open(COUNCIL)
		var awards: int = g.awards.size()
		var early := _ways_shown()
		h.close(false)
		g.events.run_dialogue(last)
		h.open(COUNCIL)
		if awards != 6 or g.awards.size() != 7 or not early.is_empty() or _ways_shown() != ["Oracle of Enroth"]:
			seen.append([last, awards, early, g.awards.size(), _ways_shown()])
	_check("whichever of the council quests is the last, the way to the Oracle is not there before its reward and is there after it (wrong: %s)" % [seen],
		seen.is_empty())
	g.Level.hd_textures = wide_rooms
	h.close(false)
	_restore_party(before)
	g.clear_message()


## The names of the ways on that building `id` shows on its board, with quest bit `bit` set and neither
## of the two that guard a way else (0: none).
func _ways_on(id: int, bit: int) -> Array:
	g.qbits.erase(167)
	g.qbits.erase(169)
	if bit != 0:
		g.qbits[bit] = ""
	g.house.open(id)
	return _ways_shown()


## The names of the ways on that the open board shows.
func _ways_shown() -> Array:
	return g.house.people().filter(func(p: Dictionary) -> bool: return p.kind == "way").map(func(p: Dictionary) -> String: return p.name)


## The party has what each of COUNCIL_REWARDS asks for, and none of them has been given yet: the shield,
## the Prince of Thieves, the hourglass, the plans, the stables' word and the letter (Stromgard asks for
## nothing: he has this topic only once the Hermit has been asked).
func _council_quests_open() -> void:
	g.awards.clear()
	g.qbits.erase(167)
	g.qbits[117] = ""
	g.npc_house.erase(SLICKER)
	g.with_party[17] = "the Prince of Thieves"
	for item in [SHIELD, HOURGLASS, PLANS, LETTER]:
		g.items[item] = ""


## Refills (docs/FORMATS.md, "Refills"), on New Sorpigal, which refills when 168 days have gone by
## since its last refill, and the creatures that go back to where they started (0x408f80).  The
## party first comes on Thursday 4 January, day 3, so the map is due on day 171 and, refilled
## then, on day 339.  Ends in New Sorpigal as on a first visit, with the clock as it was.
func _refills() -> void:
	if g.rest == null:
		return
	const MARKED := {dead = true, hurt = true, away = true, angry = true, crate = true, apple = true, herb = true, things = 41}
	const BACK := {dead = true, hurt = false, away = false, angry = false, crate = true, apple = true, herb = true, things = 41}
	const NEW := {dead = false, hurt = false, away = false, angry = false, crate = false, apple = false, herb = false, things = 42}
	var clock: float = g.time
	var gold := int(g.party.Gold)
	var food := int(g.party.get("Food", 0))
	g.set_clock(THURSDAY)
	_first_visit()
	await _creatures_down()
	var seen: Array = [_marks()]
	await _leave_marks()
	seen.append(_marks())
	seen.append(await _return_on(170, "20:00"))
	_check("back on the last day before a refill, the dead are dead, the chest is empty and the herb is gone, but who was hurt, led away and angry is at its place, whole and peaceful (%s)" % [seen],
		seen == [NEW, MARKED, BACK])
	for i in 10:        # the well's timer catches up with the clock
		g.pass_time(1.0)
		await _drawn(1)
	g.level.vars.MapVar70 = 0       # the well of Luck is drunk dry
	var drinks := [_says(110)]
	seen = [await _return_on(171, "0:01"), g.level.sky_name]
	g.pass_time(1.0)
	await _drawn(2)
	drinks.append(_says(110))
	_check("just after midnight, 168 days after the first visit and four hours after the last, the map is as on a first visit: its herb back on the ground, its sky the first one, its well of Luck full (%s, %s)" % [
		seen, drinks], seen == [NEW, "sky01"] and drinks == ["Refreshing!", "+2 Luck permanent"])
	await _leave_marks()
	seen = [await _return_on(338, "23:00")]
	await _until(339, "12:00")
	await _leave_marks()
	g.switch_terrain()
	g.switch_terrain()
	await _creatures_down()
	seen.append(_marks())
	seen.append(await _return_on(339, "12:01"))
	_check("it refills 168 days after the refill, not before, and Shift+G on that day neither refills it nor sends anyone back (%s)" % [seen],
		seen == [BACK, MARKED, NEW])
	await _who_goes_back(MARKED, BACK)
	await _back_on_the_other_ground(BACK)
	await _refill_indoors()
	await _home_again(clock, gold, food, ["d01"])


## After checks that let days pass: New Sorpigal as on a first visit, with the clock, the gold and
## the food there were and a rested party, and the maps `been` forgotten.
func _home_again(clock: float, gold: int, food: int, been: Array) -> void:
	g.party.Gold = gold
	g.party.Food = food
	g.team.setup(g.world.get("party", []))
	g.set_clock(clock)
	_first_visit()
	for map in been:
		g.saved.erase(map)
	g.clear_message()
	await _frames(20)


## Which of the ways to pass the time or to be moved send the creatures of the map back that the
## party is on, New Sorpigal.
func _who_goes_back(marked: Dictionary, back: Dictionary) -> void:
	var r: Control = g.rest
	await _leave_marks()
	var seen := []
	g.party.Food = 20
	for way in [["rest", 0], ["hour", 2], ["rest", 10]]:      # frames until Exit, 0: to its end
		r.open()
		_seed_rest(r, false)
		_click_rest(r, way[0])
		if way[1] == 0:
			await _rest_screen_idle(r)      # it closes the screen
		else:
			await _drawn(way[1])
			_click_rest(r, "exit")
		seen.append(_marks())
	_check("a rest to its end sends nobody back, nor does Exit early in a wait of an hour, but Exit an hour into a rest does (%s)" % [seen],
		seen == [marked, marked, back])
	await _leave_marks()
	g.book.open()
	g.book.choose(0)
	seen = [_marks()]
	g.ride({map = "oute3", days = 3, x = -9728, y = -11319, z = 160, yaw = 512})
	seen.append(_marks())
	g.combat.party_down()
	seen.append(_marks())
	_check("a Town Portal and a ship within the map move only the party; when the whole party falls there, the creatures go back and nothing refills (%s)" % [seen],
		g.level.map == "oute3" and seen == [marked, marked, back])


## Shift+G as the party comes to New Sorpigal, before its creatures and things have been put down,
## does not keep the creatures from going back, nor lose a thing; and where the creatures started,
## and the things, move with the ground.
func _back_on_the_other_ground(back: Dictionary) -> void:
	if not g.Level.Terrain.available("oute3"):
		return
	await _leave_marks()
	var homes := func() -> Array: return g.level.herd.all.map(func(c) -> Vector3: return c.home)
	var things := func() -> Array: return g.level.things.map(func(thing) -> Vector3: return thing.place)
	var above := func(at: Vector3) -> float: return absf(at.y - g.level.ground_height(at.x, at.z))
	# Of the places `before` that were on the ground, those that are at another height `now`, and those
	# that are off the ground now: [how many there were, those, these].
	var on_ground := func(at: Vector3) -> bool: return above.call(at) < 0.02
	var compared := func(before: Array, grounded: Array, now: Array) -> Array:
		var seen := [0, 0, 0]
		for k in before.size():
			if grounded[k]:
				seen[0] += 1
				seen[1] += int(absf(now[k].y - before[k].y) > 0.1)
				seen[2] += int(above.call(now[k]) > 0.05)
		return seen
	var were := [homes.call(), things.call()]
	var grounded := [were[0].map(on_ground), were[1].map(on_ground)]
	g.enter("d01", {})
	g.enter("oute3", {})
	g.switch_terrain()
	await _creatures_down()
	var seen := _marks()
	var of: Array = compared.call(were[0], grounded[0], homes.call())
	_check("Shift+G just as the party comes keeps nobody from going back, to a place on the ground that is shown (%s; of %d places on the ground %d are higher or lower than before, %d off the ground)" % [
		seen, of[0], of[1], of[2]], seen == back and of[0] > 50 and of[1] > 0 and of[2] == 0)
	of = compared.call(were[1], grounded[1], things.call()) if seen.things == back.things else [0, 0, 0]
	_check("and the things but the herb still lie there, on the ground that is shown (%d of them; of %d that lay on the ground %d are higher or lower than before, %d off the ground)" % [
		seen.things, of[0], of[1], of[2]], of[0] > 30 and of[1] > 0 and of[2] == 0)
	g.switch_terrain()
	await _creatures_down()


## Goblinwatch refills after 672 days: its first door stays open until then.
func _refill_indoors() -> void:
	g.saved.erase("d01")
	g.enter("d01", {})
	var due: int = g.day() + 672
	g.events.run(1)
	var seen := []
	for day in [due - 1, due]:
		g.enter("oute3", {})
		await _until(day, "9:00")
		g.enter("d01", {})
		seen.append(g.level.door(1).target > 0.0)
	_check("indoors a door stays open until the map refills (%s)" % [seen], seen == [true, false])


## What creatures carry (docs/FORMATS.md, "What a body gives"): thirteen creatures of the game's
## maps have an item with them, and the search of the body gives it.
func _carried_items() -> void:
	var listed := []
	for map in g.world.maps:
		for a in JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s/scene.json" % map)).actors:
			if a.has("carries"):
				listed.append("%s %s %d" % [map, a.name, a.carries.id])
	listed.sort()
	_check("thirteen creatures carry an item, and no other does (%s)" % [", ".join(listed)], listed == CARRIERS)
	# The Dragon's Lair, where nobody lives but Longfang Witherhide with the Dragon Claw.  It refills
	# 672 days after the first visit, and again 672 days after that.  Three times the clock moves on by
	# days: a rested party stands that, the fourth time could kill it (party.gd day_passes).
	var clock: float = g.time
	var purse := int(g.party.Gold)
	var food := int(g.party.get("Food", 0))
	g.team.setup(g.world.get("party", []))
	g.saved.erase(LAIR)
	g.enter(LAIR, {})
	await _creatures_down()
	g.items.erase(CLAW)
	g.qbits.erase(CLAW_BIT)
	await _fell(_carrier())
	var first: int = g.day()
	var seen := [await _carrier_on(first + 671)]
	await _aim_at_body(_carrier(), 5.13)
	var found := _found()
	_check("a body 513 units away is out of reach of the search (%s)" % [found],
		g.creature(null, 10.0) == _carrier() and _carrier() != null and found == {gold = 0, line = ""} and not g.items.has(CLAW))
	await _aim_at_body(_carrier(), 5.11)
	found = _found()
	_check("Longfang's body, left unsearched for 671 days, gives the gold of his Treasure (250D10) and the Dragon Claw, with the quest bit for the seer, from 511 units away, and is gone (%s, %s)" % [seen, found],
		seen == ["dead"] and found.gold >= 250 and found.gold <= 2500 and g.items.get(CLAW, "") == "Dragon Claw"
		and found.line == "You found %d gold and an item (Dragon Claw)!" % found.gold and g.qbits.has(CLAW_BIT) and _carrier() == null)
	g.items.erase(CLAW)
	found = _found()
	_check("where the body lay there is nothing more to find (%s)" % [found], found == {gold = 0, line = ""} and not g.items.has(CLAW))
	seen = [await _carrier_on(first + 671), await _carrier_on(first + 672)]
	await _fell(_carrier())
	seen.append(await _carrier_on(first + 1344))
	_check("the refill brings Longfang and his claw back, his body searched or not, and nothing else does (%s)" % [seen],
		seen == ["gone", "alive", "alive"])
	var longfang = _carrier()
	g.level.herd.remove(longfang)
	g.level.spawn_group(longfang.place, 4, 0)
	var other = g.level.herd.all.back()
	await _fell(other)
	await _aim_at_body(other, other.radius + 1.2)
	found = _found()
	_check("the body of another %s, Longfang's kind, gives gold alone, and is gone (%s)" % [other.kind.get("name", ""), found],
		other.kind.get("name", "") == "Red Dragon" and longfang.kind == other.kind and not other.rec.has("carries")
		and found.gold >= 250 and found.gold <= 2500 and found.line == "You found %d gold!" % found.gold
		and not g.items.has(CLAW) and not g.level.herd.all.has(other))
	g.qbits.erase(CLAW_BIT)
	await _home_again(clock, purse, food, [LAIR, NEXT_LAIR])


## The kinds that leave no body (docs/FORMATS.md, "What a body gives"): they are gone once they have
## died, and what one carries falls where it died.  In the Devil's Outpost, which refills 672 days
## after the first visit.  Run with the frame on.
func _no_body(o: Control) -> void:
	var rows: Array = g.world.creatures.values().filter(func(row) -> bool: return row.get("bodiless", false))
	var numbers: Array = rows.map(func(row) -> int: return int(row.id))
	numbers.sort()
	_check("the creatures that leave no body are the 21 of the seven kinds without a picture of a dead one (%s)" % [numbers], numbers == BODILESS)
	var clock: float = g.time
	var purse := int(g.party.Gold)
	var food := int(g.party.get("Food", 0))
	g.team.setup(g.world.get("party", []))
	g.saved.erase(OUTPOST)
	g.enter(OUTPOST, {})
	await _creatures_down()
	g.items.erase(PLANS)
	g.qbits.erase(PLANS_BIT)
	var first: int = g.day()
	var herd: Node3D = g.level.herd
	var devil = _carrier()
	var others: Array = herd.all.filter(func(c) -> bool: return c != devil)
	herd.wound(devil, 10000)
	await _drawn(2)
	var dying: bool = herd.all.has(devil) and not herd.alive(devil) and g.level.things.is_empty()
	await _fell(devil)
	var plans: Array = g.level.things.duplicate()
	_check("the Devil of Baa is gone once it has died, not while it dies, and its plans lie on the ground where it died (%s)" % [_lying()],
		dying and not herd.all.has(devil) and not g.level.population.has(devil.entry) and _lying() == ["Devil Plans"]
		and plans[0].place.distance_to(devil.place) < 0.05)
	for c in others:
		herd.wound(c, 10000)
	for c in others:
		await _fell(c)
	_check("the %d other devils carry nothing: they are gone and leave nothing (%d there, %s)" % [others.size(), herd.all.size(), _lying()],
		others.size() >= 6 and herd.all.is_empty() and _lying() == ["Devil Plans"])
	var seen := [await _carrier_on(first + 671, OUTPOST)]
	await _look_down_at(devil.place, 5.13)
	var far := _found()
	var called := [o.status]
	await _look_down_at(devil.place, 5.11)
	called.append(o.status)
	await _snap("00_devil_plans")
	var found := _found()
	_check("the plans, left for 671 days, still lie there; the party picks them up from 511 units away and not from 513, with the game's line and the quest bit for the seer (%s, %s, then %s)" % [seen, far, found],
		seen == ["gone"] and far == {gold = 0, line = ""} and found == {gold = 0, line = "You found an item (Message Scroll)!"}
		and g.items.get(PLANS, "") == "Devil Plans" and g.qbits.has(PLANS_BIT) and _lying().is_empty())
	_check("the status bar names them from there, and says that the party can get them from here (%s)" % [called],
		called == ["Message Scroll", "Get Message Scroll"])
	g.items.erase(PLANS)
	g.clear_message()
	await _drawn(2)
	found = _found()
	_check("where they lay there is nothing more to find (%s, status bar \"%s\")" % [found, o.status],
		found == {gold = 0, line = ""} and not g.items.has(PLANS) and o.status == "")
	seen = [await _carrier_on(first + 671, OUTPOST), _lying(), await _carrier_on(first + 672, OUTPOST), _lying()]
	g.level.herd.wound(_carrier(), 10000)
	seen.append_array([await _carrier_on(first + 672, OUTPOST), _lying()])
	_check("after the refill, not before, the devil lives and has them again; left while it dies, it is gone and they lie there on the return (%s)" % [seen],
		seen == ["gone", [], "alive", [], "gone", ["Devil Plans"]])
	g.qbits.erase(PLANS_BIT)
	await _home_again(clock, purse, food, [OUTPOST, NEXT_LAIR])


## The Superior Temple of Baa, as on a first visit: its doors and the chest with the letter.
func _superior_temple() -> void:
	g.saved.erase(TEMPLE)
	g.enter(TEMPLE, {})
	await _creatures_down()
	for c in g.level.herd.all.duplicate():      # nobody walks in between the party and a door
		g.level.herd.remove(c)
	await _temple_doors()
	await _letters_chest()
	g.saved.erase(TEMPLE)
	_first_visit()
	g.clear_message()
	await _frames(20)


## The doors of the temple ask the selected member for Perception (docs/FORMATS.md, "What scripts
## read and change of a member"): that of event 1 for the level 8 (CheckSkill), the others for 4 (Compare).
func _temple_doors() -> void:
	var t: RefCounted = g.team
	t.setup(g.world.get("party", []))
	var skills := {}
	for door in [1, 2]:
		await _aim_at_event(door, 2.5)
		_check("the crosshair finds door %d of the temple" % door, g.target() == door)
		skills[door] = await _tries(door, ALEXIS, [1, 0])
	_check("with Alexis selected as the game starts her, Perception 1, neither opens, and the script says what it does (%s); her hit points stay (%s)" % [skills, _hit_points()],
		skills.values().all(func(got: Array) -> bool: return got == [false, "You take 50 damage."]) and _hit_points() == [31, 31, 24, 24])
	# [level, mastery] of the selected member's Perception -> whether the door opens.
	for row in [[1, [[7, 0], [8, 0], [7, 1], [7, 2], [8, 2]], [false, true, false, false, true]],
			[2, [[3, 0], [4, 0], [3, 1]], [false, true, true]]]:
		await _aim_at_event(row[0], 2.5)
		var opens: Array = []
		for perception in row[1]:
			opens.append((await _tries(row[0], SERENA, perception))[0])
		_check("door %d for Serena with Perception, level and mastery, %s: %s" % [row[0], row[1], opens], opens == row[2])
	for row in [[1, 7], [2, 3]]:
		await _aim_at_event(row[0], 2.5)
		t.members[SERENA - 1].skills[PERCEPTION] = [15, 0]
		var others := await _tries(row[0], ALEXIS, [row[1], 0])
		var hers := await _tries(row[0], SERENA, [15, 0])
		_check("the selected member counts, not the best of the four: with Serena's 15 door %d stays shut for Alexis's %d and opens for Serena (%s, %s)" % [row[0], row[1], others, hers],
			others == [false, "You take 50 damage."] and hers == [true, ""])
	t.setup(g.world.get("party", []))


## Member `who`, selected, has `perception`, [level, mastery], and uses door `door` in the
## crosshair: whether it opens, and the line.  It is shut again before it has got far.
func _tries(door: int, who: int, perception: Array) -> Array:
	g.team.members[who - 1].skills[PERCEPTION] = perception
	g.team.choose(who)
	g.clear_message()
	g.last_message = ""
	g.use()
	var got := [g.level.door(door).target > 0.0, g.last_message]
	g.level.door_set(door, 0)
	await _until_doors_rest(12.0)
	return got


## The chest with the letter in the temple (event 40): it opens for the High Cleric's Key and
## the High Sorcerer's Key together, and takes them.  Without, it says that it is locked, and the first
## time calls four creatures in.
func _letters_chest() -> void:
	var keys := [567, 492]
	var carried_before: Dictionary = g.items.duplicate()
	for item in keys + [LETTER]:
		g.items.erase(item)
	for bit in [8, 190]:
		g.qbits.erase(bit)
	await _aim_at_event(40, 1.5)
	var before: int = g.level.herd.all.size()
	var seen: Array = []
	for carried in [[], [567], [492]]:
		for item in keys:
			g.items.erase(item)
		for item in carried:
			g.items[item] = "Key"
		var found := _found()
		seen.append([found.line, g.items.keys().filter(func(item: int) -> bool: return item in keys + [LETTER]), g.level.herd.all.size() - before])
	_check("the letter's chest stays shut without the two keys and with either alone, takes neither, and calls four creatures in the first time (%s)" % [seen],
		g.target() == 40 and seen == [["Chest Is locked.", [], 4], ["Chest Is locked.", [567], 4], ["Chest Is locked.", [492], 4]])
	for item in keys:
		g.items[item] = "Key"
	var found := _found()
	_check("with both it gives the Letter from Zenofex and takes them (%s)" % found.line.replace("\n", " / "),
		g.items.get(LETTER, "") == "Letter from Zenofex" and not keys.any(func(item: int) -> bool: return g.items.has(item)))
	found = _found()
	_check("after that it is empty (%s)" % found.line, found.line == "The chest is empty.")
	g.items.clear()     # the letter, and the Temple Gong that lies with it
	g.items.merge(carried_before)
	for bit in [8, 190]:
		g.qbits.erase(bit)


## What the map's file puts on the ground (docs/FORMATS.md, "Things on the ground"), in New Sorpigal;
## that it is gone until the refill is looked at with the refills.  Run with the frame on.
func _on_the_ground(o: Control) -> void:
	await _creatures_down()
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	g.items.erase(POPPYSNAPS)
	var there := _lying().size()
	var herb := _herb()
	Creatures.calm = true       # nobody walks into the way
	for c in g.level.herd.all:
		if c.place.distance_to(herb.place) < 12.0:
			c.place = g.level.floor_at(c.place.x + 24.0, c.place.z)
	await _look_down_at(herb.place, 12.0)
	var called := [o.status]
	await _look_down_at(herb.place, 5.13)
	called.append(o.status)
	var far := _found()
	await _look_down_at(herb.place, 5.11)
	called.append(o.status)
	await _snap("00_herb")
	var who = g.level.herd.all.filter(func(c) -> bool: return g.level.herd.hostility(c) == 0 and g.level.herd.alive(c))[0]
	var at_home: Vector3 = who.place
	who.place = herb.place.move_toward(g.player.global_position, 1.5)
	await _drawn(2)
	Creatures.calm = false      # so that it can look up when it is used
	var found := _found()
	Creatures.calm = true
	_check("a click on a creature that stands in front of it is for the creature: it looks at the party, and the herb stays (%s; status bar \"%s\")" % [found, o.status],
		found == {gold = 0, line = ""} and who.state == Creatures.ATTEND and o.status == who.title and _herb() == herb)
	who.place = at_home
	await _drawn(2)
	found = _found()
	g.clear_message()
	await _drawn(2)
	called.append(o.status)
	_check("a herb that the map's file put on the ground is picked up from 511 units away and not from 513, and is gone (%s, then %s; %d of %d things left)" % [far, found, _lying().size(), there],
		there == 42 and far == {gold = 0, line = ""} and found == {gold = 0, line = "You found an item (Herb)!"}
		and g.items.get(POPPYSNAPS, "") == "Poppysnaps" and _lying().size() == 41 and _herb() == null)
	_check("the status bar names it from afar, and says that the party can get it from near (%s)" % [called],
		called == ["Herb", "Herb", "Get Herb", ""])
	g.items.erase(POPPYSNAPS)
	g.level.lay(herb.item, herb.place)
	Creatures.calm = false
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO


## The herb that lies at HERB (level.gd, Thing), or null.
func _herb() -> RefCounted:
	for thing in g.level.things:
		if Vector2(thing.place.x, thing.place.z).distance_to(HERB) < 0.1:
			return thing
	return null


## The names of the things on the ground of this map.
func _lying() -> Array:
	return g.level.things.map(func(thing) -> String: return thing.item.name)


## The creature on the map that carries an item, or its body, or null.
func _carrier():
	var there: Array = g.level.herd.all.filter(func(c) -> bool: return c.rec.has("carries"))
	return there[0] if not there.is_empty() else null


## The party leaves for an empty map and comes back to `map` at noon of day `day`: how the one who
## carries an item is then.
func _carrier_on(day: int, map := LAIR) -> String:
	g.enter(NEXT_LAIR, {})
	await _until(day, "12:00")
	g.enter(map, {})
	await _creatures_down()
	var c = _carrier()
	return "gone" if c == null else "alive" if g.level.herd.alive(c) else "dead"


## Kill creature `c`, and wait until its body lies still, or until it is gone if it leaves none.
func _fell(c) -> void:
	g.level.herd.wound(c, 10000)
	while g.level.herd.all.has(c) and (c.state != Creatures.DEAD or c.ragdoll != null):
		await _drawn(1)


## What a click gives where the crosshair is: the gold, and the line.
func _found() -> Dictionary:
	var gold := int(g.party.Gold)
	g.clear_message()
	g.last_message = ""
	g.use()
	return {gold = int(g.party.Gold) - gold, line = g.last_message}


## The party goes to Goblinwatch and comes back to New Sorpigal at `at` of day `day`: what there
## is of _leave_marks() then.
func _return_on(day: int, at: String) -> Dictionary:
	g.enter("d01", {})
	await _until(day, at)
	g.enter("oute3", {})
	await _creatures_down()
	return _marks()


func _creatures_down() -> void:
	while not g.level.populated:
		await _frames(1)


## What the party can leave behind in New Sorpigal: a hostile creature dead, a peaceful one hurt,
## angry and 8 m from its place, the crate of event 75 empty, the apple of event 111 and a herb picked.
## What the map keeps of its creatures is brought up to date once a frame.
func _leave_marks() -> void:
	var herd: Node3D = g.level.herd
	var foes: Array = herd.all.filter(func(c) -> bool:
		return herd.alive(c) and herd.kind(c).get("hostility", 0) == Creatures.HOSTILE)
	var calm: Array = herd.all.filter(func(c) -> bool:
		return herd.alive(c) and herd.kind(c).get("hostility", 0) == 0 and herd.full_hp(c) > 1)
	herd.wound(foes[0], 10000)
	herd.wound(calm[0], 1)
	calm[0].place = g.level.floor_at(calm[0].home.x + 8.0, calm[0].home.z)
	g.events.run(75)
	g.events.run(111)
	if _herb() != null:
		g.combat.pick_up(_herb())
		g.items.erase(POPPYSNAPS)
	await _drawn(2)
	g.clear_message()


## What there is of that on the map, and how many things lie on its ground.
func _marks() -> Dictionary:
	var herd: Node3D = g.level.herd
	var living: Array = herd.all.filter(func(c) -> bool: return herd.alive(c))
	return {dead = living.size() < herd.all.size(),
		hurt = living.any(func(c) -> bool: return c.hp < herd.full_hp(c)),
		away = living.any(func(c) -> bool: return Vector2(c.place.x - c.home.x, c.place.z - c.home.z).length() > 1.0),
		angry = living.any(func(c) -> bool: return herd.hostility(c) != int(herd.kind(c).get("hostility", 0))),
		crate = g.level.vars.has("chest1"),
		apple = int(g.level.vars.get("MapVar9", 0)) == 1 and g.level.sprite_swaps.has(298),
		herb = _herb() == null, things = g.level.things.size()}


## Let time pass to `at` ("9:01") of day `day` of the game, and the game look at it.
func _until(day: int, at: String) -> void:
	g.pass_time(day * g.DAY + _clock(at) - g.time)
	await _drawn(2)


## What event `event` of the map says to a new party, Alexis being selected, or "".
func _says(event: int) -> String:
	g.team.setup(g.world.get("party", []))
	g.team.choose(2)
	g.clear_message()
	g.last_message = ""
	g.events.run(event)
	return g.last_message


## The light of the hour (daylight.gd), with the frame on, at New Sorpigal's start marker.  The
## night's share, the sun and the arch at hours worked out by hand from the game's rules
## (docs/FORMATS.md, "Light by the hour"); Shift+L; then the world itself: its sun, the light
## from everywhere, haze and sky, the party's light and the pictures; and a wait until dawn on
## the Rest screen, which the light follows.  Saves New Sorpigal at dawn, 13:00, dusk and
## midnight.  Ends with the clock and the held daylight as they were.
func _light(o: Control) -> void:
	var held: bool = g.daylight_held
	g.daylight_held = false
	var shares := {}
	for at in ["0:00", "4:59", "5:00", "5:30", "6:00", "13:00", "19:59", "20:00", "20:30", "21:00", "23:59"]:
		shares[at] = snappedf(g.Daylight.night(3.0 * g.DAY + _clock(at)), 0.001)
	_check("the night's share is the game's: all of it to 5:00, none from 6:00 to 20:00, all again from 21:00 (%s)" % shares,
		shares == {"0:00": 1.0, "4:59": 1.0, "5:00": 1.0, "5:30": 0.5, "6:00": 0.0, "13:00": 0.0, "19:59": 0.0,
			"20:00": 0.0, "20:30": 0.5, "21:00": 1.0, "23:59": 1.0})
	var suns := ["5:00", "9:00", "13:00", "21:00"].map(func(at: String) -> Vector3: return g.Daylight.sun(_clock(at)))
	_check("the sun is in the east at 5:00, halfway up at 9:00, overhead at 13:00 and in the west at 21:00 (%s)" % [suns],
		suns[0].distance_to(Vector3.RIGHT) < 0.001 and suns[1].distance_to(Vector3(0.7071, 0.7071, 0.0)) < 0.001
		and suns[2].distance_to(Vector3.UP) < 0.001 and suns[3].distance_to(Vector3.LEFT) < 0.001)
	var clock: float = g.time
	# The arch of the small map: a night sky, the dawn's, the day's, the dusk's.
	for shape in [false, true]:
		g.set_original_shape(shape)
		var arches := {}
		for at in ["4:59", "5:00", "5:59", "6:00", "19:59", "20:00", "20:59", "21:00"]:
			g.set_clock(_clock(at))
			await _drawn(2)
			arches[at] = o.arch()
		_check("%s, the arch has the hour's sky (%s)" % ["in 4:3" if shape else "on the wide screen", arches],
			arches == {"4:59": "tap4", "5:00": "tap3", "5:59": "tap3", "6:00": "tap2", "19:59": "tap2",
				"20:00": "tap1", "20:59": "tap1", "21:00": "tap4"})
	g.set_original_shape(false)
	# Shift+L, the viewer's: daylight whatever the clock says.
	g.set_clock(0.0)
	var hold := _key(KEY_L)
	g._unhandled_input(hold)
	var alone: bool = not g.daylight_held
	hold.shift_pressed = true
	g._unhandled_input(hold)
	await _drawn(2)
	_check("Shift+L, not L, holds the light of 13:00 at midnight, the arch's too, and says so (%s); the clock is left alone (%s)" % [
		o.status, g.time_of_day()], alone and g.daylight_held and g.light_time() == 13 * 60.0 and o.arch() == "tap2"
		and o.status == "Daylight held at 1:00 pm (Shift+L)" and g.time_of_day() == "12:00 am")
	g._unhandled_input(hold)
	await _drawn(2)
	_check("Shift+L again gives the light back to the clock (%s)" % o.status, not g.daylight_held and g.light_time() == g.time
		and o.arch() == "tap4" and o.status == "The light follows the clock (Shift+L)")
	g.clear_message()
	# The light in the world itself.
	var seen := {}
	for at in ["0:00", "6:00", "9:00", "13:00", "20:30"]:
		seen[at] = await _light_at(at)
	var noon: Dictionary = seen["13:00"]
	_check("the sun shines from where the clock has it (at 9:00 %s, at 13:00 %s, at 20:30 %s)" % [seen["9:00"].from, noon.from, seen["20:30"].from],
		seen["9:00"].from.distance_to(Vector3(0.7071, 0.7071, 0.0)) < 0.01 and noon.from.distance_to(Vector3.UP) < 0.01
		and seen["20:30"].from.x < -0.99 and seen["20:30"].from.y > 0.0)
	_check("low in the sky it is warmer than at 13:00 (blue to red %.2f at 6:00, %.2f at 13:00, %.2f at 20:30)" % [
		seen["6:00"].warmth, noon.warmth, seen["20:30"].warmth],
		seen["6:00"].warmth < noon.warmth - 0.2 and seen["20:30"].warmth < noon.warmth - 0.2)
	_check("at midnight there is no sun, the ground beyond the party's light has 13 %% of the noon's brightness, haze and sky with it (%.2f, %.2f, %.2f), and the party has a light, which it has not at noon" % [
		seen["0:00"].ground, seen["0:00"].haze, seen["0:00"].sky], not seen["0:00"].sun and absf(seen["0:00"].ground - 0.13) < 0.02
		and absf(seen["0:00"].haze - 0.13) < 0.02 and absf(seen["0:00"].sky - 0.13) < 0.02
		and seen["0:00"].torch > 0.0 and noon.sun and noon.torch == 0.0)
	_check("half way into the night it is between them (sun %.2f of its noon's, sky %.2f, light of the party %.2f of midnight's)" % [
		seen["20:30"].energy / noon.energy, seen["20:30"].sky, seen["20:30"].torch / seen["0:00"].torch],
		seen["20:30"].sun and seen["20:30"].sky > 0.3 and seen["20:30"].sky < 0.8
		and absf(seen["20:30"].torch / seen["0:00"].torch - 0.5) < 0.02)
	# Trees and other pictures, which no light falls on: the hour's is put on them.
	var keep: Vector3 = g.player.global_position
	var turned: Vector3 = g.player.rotation
	var tree := _board_with_event(111)
	_aim(tree + Vector3(2.0, 1.6, 0.0), tree + Vector3(0.0, 1.2, 0.0))
	var noon_light := await _picture_light("13:00")
	var night_light := await _picture_light("0:00")
	_check("at 13:00 every picture is as light as it was made (%s)" % noon_light,
		noon_light.near == 0.93 and noon_light.far == 0.93 and noon_light.fire == 0.93)
	_check("at midnight a tree 2 m away can be seen, one beyond the party's light is almost dark, a fire burns as by day (%s)" % night_light,
		night_light.near > 0.7 and night_light.near < 0.85 and absf(night_light.far - 0.12) < 0.02 and night_light.fire == 0.93)
	await _snaps_of_the_light(["dawn 5:50", "noon 13:00", "dusk 20:10", "night 0:00"])
	g.player.set_flying(false)
	g.player.global_position = keep
	g.player.rotation = turned
	g.player.camera.rotation = Vector3.ZERO
	await _frames(20)
	# The light follows the clock on the Rest screen too.
	g.set_clock(_clock("2:00"))
	var unrested: int = g.team.days_without_rest
	g.team.days_without_rest = 0        # the wait passes 3:00, and a second day would make them Weak
	g._unhandled_input(_key(KEY_R))
	var opened: bool = g.rest_open()
	await _wait_until_dawn(g.rest)
	_check("a wait until dawn on the Rest screen ends in the light of 5:00: the sun in the east, the dawn's arch (%s, %s, %s)" % [
		g.time_of_day(), g.level.sun.basis.z, o.arch()], opened and g.time_of_day() == "5:00 am"
		and g.level.sun.basis.z.distance_to(Vector3.RIGHT) < 0.01 and o.arch() == "tap3")
	if g.rest_open():
		g._unhandled_input(_key(KEY_ESCAPE))
	g.team.days_without_rest = unrested
	g.set_clock(clock)
	g.daylight_held = held
	g.clear_message()
	await _frames(5)


## The sky over an outdoor map (docs/FORMATS.md, "The sky"): the game's first one until the map
## is entered on another day of the month than it was left on, then one of its two lists, one
## time in five the list of the seldom ones.  Shift+N has a sunset and stars instead of its
## dark clouds.  Ends in New Sorpigal under the first sky, with the clock as it was.
func _sky_by_day(_o: Control) -> void:
	var skies: Dictionary = g.world.get("skies", {})
	var often := ["sky01", "sky03", "sky06", "sky07", "sky08", "sky09", "sky12", "sky14", "sky15"]
	var seldom := ["sky02", "sky05", "sky10", "sky13", "sky16", "sky18", "sky19"]
	_check("the build has the game's two lists of skies and the pictures of all (%d and %d, %d in a hundred of the second)" % [
		skies.get("often", []).size(), skies.get("seldom", []).size(), int(skies.get("chance", 0))],
		skies.get("often") == often and skies.get("seldom") == seldom and int(skies.get("chance", 0)) == 20
		and (often + seldom).all(func(n: String) -> bool: return ResourceLoader.exists("res://assets/sky/%s.png" % n)))
	var clock: float = g.time
	var held: bool = g.daylight_held
	g.daylight_held = false
	var here: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var gold := int(g.party.Gold)
	g.set_clock(3.0 * g.DAY)        # midnight
	_first_visit()
	var bright: Array = g.level._lit.filter(func(s: Sprite3D) -> bool:
		return s.modulate.get_luminance() > 0.2 and s.global_position.distance_to(g.player.global_position) > 11.0)
	_check("on a map entered at night no far tree or creature is bright, not even at first (%d of %d)" % [bright.size(), g.level._lit.size()],
		bright.is_empty() and g.level._lit.size() > 300)
	_check("New Sorpigal has the game's first sky when the party first comes to it (%s)" % g.level.sky_name, g.level.sky_name == "sky01"
		and g.level.sky.get_shader_parameter("clouds").resource_path == "res://assets/sky/sky01.png")
	var set_out: float = g.time
	var unrested: int = g.team.days_without_rest
	g.ride({map = "oute2", days = 3, x = -4225, y = -14604, z = 100, yaw = 0})
	await _drawn(2)
	_check("a map left by ship is left on the day it sails, not on the day it lands (%.1f days later)" % ((g.time - set_out) / g.DAY),
		g.level.map == "oute2" and absf(g.saved.oute3.left - set_out) < 5.0 and g.time - set_out >= 3.0 * g.DAY)
	var fell: float = g.time
	g.combat.party_down()
	await _drawn(2)
	_check("a map where the whole party falls is left on that day, not a week later (%.1f days later)" % ((g.time - fell) / g.DAY),
		g.level.map == "oute3" and absf(g.saved.oute2.left - fell) < 5.0 and g.time - fell >= 7.0 * g.DAY)
	g.party.Gold = gold
	g.team.rest_and_heal()
	g.set_clock(set_out)
	_first_visit()
	var rolls := ["", ""]       # what a seed's first two rolls give: one is taken that gives two others than sky01
	var from := 0
	while rolls[0] == rolls[1] or rolls.has("sky01"):
		from += 1
		g.Level.sky_dice.seed = from
		rolls = [g.Level.next_sky(skies), g.Level.next_sky(skies)]
	g.Level.sky_dice.seed = from
	var seen := []
	for days in [0, 1, 1, 28]:       # days away; 28 of them end on the same day of the month
		g.enter("d01", {})
		g.set_clock(g.time + days * g.DAY)
		g.enter("oute3", {})
		seen.append(g.level.sky_name)
	_check("back on the day it was left, or on the same day of another month, the sky is the same; on another day it is chosen again (%s)" % ", ".join(seen),
		seen == ["sky01", rolls[0], rolls[1], rolls[1]]
		and g.level.sky.get_shader_parameter("clouds").resource_path == "res://assets/sky/%s.png" % seen[3])
	var count := {}
	for n in 2000:
		var next: String = g.Level.next_sky(skies)
		count[next] = int(count.get(next, 0)) + 1
	var rare := 0
	for n in seldom:
		rare += int(count.get(n, 0))
	_check("of 2000 skies %d are seldom ones, and all sixteen come (%d)" % [rare, count.size()], rare > 340 and rare < 460 and count.size() == 16)
	# Shift+N, the viewer's: a sunset and stars, which the game has pictures of and never shows.
	g.set_clock(0.0)
	await _drawn(2)
	var game_night := _sky_shown()
	var dark: float = g.level.air.ambient_light_energy
	var stars_key := _key(KEY_N)
	g._unhandled_input(stars_key)
	var alone: bool = not g.starry
	stars_key.shift_pressed = true
	g._unhandled_input(stars_key)
	await _drawn(2)
	var stars := _sky_shown()
	var said: String = g.last_message
	_check("at midnight the game's sky is the day's clouds in the dark (%s); Shift+N, not N, shows the stars instead (%s, \"%s\") and changes nothing of the light on the ground" % [
		game_night, stars, said], alone and g.starry and game_night == [seen[3], seen[3], 0.0, 0.13] and stars == ["sky_nit1", "sky_nit1", 0.0, 1.0]
		and said == "Sunsets and stars in the sky (Shift+N)" and is_equal_approx(g.level.air.ambient_light_energy, dark))
	var turns := {}
	for at in ["5:30", "6:30", "13:00", "19:30", "20:30"]:
		g.set_clock(_clock(at))
		await _drawn(2)
		turns[at] = _sky_shown()
	_check("with it the sky goes from stars over a sunset's picture to the day's, and back in the evening (%s)" % turns,
		turns == {"5:30": ["sky_nit1", "sky_sns1", 0.5, 1.0], "6:30": ["sky_sns1", seen[3], 0.5, 1.0], "13:00": [seen[3], seen[3], 0.0, 1.0],
			"19:30": [seen[3], "sky_sns1", 0.5, 1.0], "20:30": ["sky_sns1", "sky_nit1", 0.5, 1.0]})
	await _snaps_of_the_light(["sunset 20:01", "stars 0:00"])
	g.player.set_flying(false)
	g.set_clock(0.0)
	g._unhandled_input(stars_key)
	await _drawn(2)
	_check("Shift+N again brings the game's sky back (\"%s\")" % g.last_message, not g.starry and _sky_shown().slice(0, 3) == [seen[3], seen[3], 0.0]
		and g.last_message == "The game's sky (Shift+N)")
	g.clear_message()
	g.set_clock(clock)
	_first_visit()
	for map in ["d01", "oute2", "oute3"]:       # as if none of these visits had been
		g.saved.erase(map)
	g.team.days_without_rest = unrested
	g.daylight_held = held
	g.player.global_position = here
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()
	await _frames(20)


## New Sorpigal as the party first comes to it: what has happened there is forgotten.
func _first_visit() -> void:
	g.enter("d01", {})
	g.saved.erase("oute3")
	g.enter("oute3", {})


## A view of New Sorpigal at each of `hours` ("night 0:00"), saved as 00_light_<name>.png.
func _snaps_of_the_light(hours: Array) -> void:
	_aim(g.level.floor_at(LIGHT_VIEW[0].x, LIGHT_VIEW[0].z) + Vector3(0.0, LIGHT_VIEW[0].y, 0.0),
		g.level.floor_at(LIGHT_VIEW[1].x, LIGHT_VIEW[1].z) + Vector3(0.0, LIGHT_VIEW[1].y, 0.0))
	var texts: bool = g._hud.visible
	g._hud.visible = false
	for h in hours:
		g.set_clock(_clock(h.get_slice(" ", 1)))
		await _drawn(20)
		await _snap("00_light_" + h.get_slice(" ", 0))
	g._hud.visible = texts


## The sky that is drawn: its picture, the one it turns into, how far, and how bright it is.
func _sky_shown() -> Array:
	var sky: ShaderMaterial = g.level.sky
	return [sky.get_shader_parameter("clouds").resource_path.get_file().get_basename(),
		sky.get_shader_parameter("next").resource_path.get_file().get_basename(),
		snappedf(sky.get_shader_parameter("turned"), 0.01), snappedf(_shown(sky.get_shader_parameter("light")), 0.01)]


## What lights the world at an hour: the direction the sun shines from and whether it does,
## its energy, its blue to its red, how bright (as the eye sees it, 1 at 13:00) open ground
## out of the party's own light, the haze and the sky are, and the energy of that light.
func _light_at(at: String) -> Dictionary:
	g.set_clock(_clock(at))
	await _drawn(2)
	var l: Node3D = g.level
	var up: float = maxf(l.sun.global_basis.z.y, 0.0) * l.sun.light_energy if l.sun.visible else 0.0
	return {from = l.sun.global_basis.z, sun = l.sun.visible, energy = l.sun.light_energy,
		warmth = l.sun.light_color.b / l.sun.light_color.r, ground = _shown((l.air.ambient_light_energy + up) / l.OPEN_GROUND),
		haze = _shown(l.air.fog_light_energy), sky = _shown(l.sky.get_shader_parameter("light")),
		torch = g.player.torch.light_energy if g.player.torch.visible else 0.0}


## How bright an amount of light is on the screen.
func _shown(light: float) -> float:
	return Color(light, light, light).linear_to_srgb().r


## How light the picture nearest the party, the farthest one and a fire are at an hour.
func _picture_light(at: String) -> Dictionary:
	g.set_clock(_clock(at))
	await _drawn(30)
	var by := {near = INF, far = 0.0, fire = 0.0}
	var light := {near = 0.0, far = 0.0, fire = 0.0}
	for k in g.level.info.billboards.size():
		var s: Sprite3D = g.level._boards.get_child(k)
		var d: float = s.global_position.distance_to(g.player.global_position)
		var kind: String = "fire" if g.level.info.billboards[k].frames[0].glow else ("near" if d < by.near else "far")
		if s.texture != null and (kind == "near" or d > by[kind]):
			by[kind] = d
			light[kind] = snappedf(s.modulate.get_luminance(), 0.01)
	return light


## "5:30" as game minutes since midnight.
func _clock(at: String) -> float:
	return int(at.get_slice(":", 0)) * 60.0 + int(at.get_slice(":", 1))


## Click a page of the book (the Calendar, the Spellbook) at a point of the game's screen, as
## the window hands the click over.
func _click_page(c: Control, at: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = c.origin + at * c.unit
	c._gui_input(click)


## The game's Spellbook (spellbook.gd), with the frame on, at New Sorpigal's start marker;
## casting from it is tests/spells_test.gd's.  C opens it on Roderick, at his one school's
## page, with the book's sound and the frame's Cast Spell button pressed, over a world and a
## clock that stand still, as wide as the opening or in the game's 4:3.  Its tabs, spells and
## Exit tab are where MM6.exe has them (docs/FORMATS.md, "The Spellbook"), and what the
## mouse is on is named in the status bar in the game's words.  Zoltan has two schools: a
## tab, and the Tab key, turns the page.  The Exit tab and Esc close it, a click on the
## frame's button opens it too, and it does not open for a member who still recovers.
func _spellbook(o: Control) -> void:
	var b: Control = g.spellbook
	_check("the build has the Spellbook", b != null)
	if b == null:
		return
	var s: Node = g.sounds
	var heard := func(wanted: Array) -> bool: return s == null or s.heard == wanted
	var roderick: Dictionary = g.team.members[0]
	var recovery: float = roderick.recovery
	roderick.recovery = 0.0
	g.team.choose(1)
	g.clear_message()
	if s != null:
		s.heard.clear()
	g._unhandled_input(_key(KEY_C))
	var button_pressed: bool = b.button_pressed
	await _drawn(3)
	_check("C opens the Spellbook in the frame, with the book's sound and the frame's Cast Spell button pressed, over a world that stands still",
		g.spellbook_open() and g.framed and button_pressed and g._world.process_mode == Node.PROCESS_MODE_DISABLED
		and heard.call([Sounds.BOOK_OPEN]))
	_check("it is %s's, at the %s page, which shows %s" % [g.team.members[b.member - 1].name, b.school_name(), b.shown()],
		b.member == 1 and b.school_name() == "Spirit" and b.shown() == ["Spirit Arrow"])
	var stood: float = g.time
	await _drawn(20)
	_check("the clock stands while it is open", g.time == stood)
	_check("it is in the middle of the opening (%d wider), the world not drawn beside it, as the Rest screen" % b.wide,
		b.wide == o.wide and b.origin.x == o.origin.x + floorf(b.wide / 2.0 * b.unit) and not g._view.visible)
	await _snap("00_spellbook")
	g.set_original_shape(true)
	await _drawn(2)
	_check("in the game's 4:3 the book fills the opening", b.wide == 0.0 and b.origin == o.origin)
	await _snap("00_spellbook_original")
	g.set_original_shape(false)
	await _drawn(2)
	# Roderick's one tab, Spirit's, is the fifth: 50 x 34 from 410, 13 + 4 x 35.
	_check("his one tab, Spirit's, is at the game's place, and no other school has one",
		b.tabs() == [4] and b.thing_at(Vector2(441.0, 153.0)) == "tab:4" and b.thing_at(Vector2(459.0, 186.0)) == "tab:4"
		and b.thing_at(Vector2(460.0, 170.0)) == "" and b.thing_at(Vector2(450.0, 187.0)) == "" and b.thing_at(Vector2(450.0, 30.0)) == "")
	var said: Array = []
	# The Exit tab is 55 x 17 at 360, 332: its first and its last pixel, and the ones beside them.
	for at in [Vector2(195.0, 27.0), Vector2(450.0, 170.0), Vector2(360.0, 332.0), Vector2(414.0, 348.0), Vector2(359.0, 332.0),
			Vector2(415.0, 348.0), Vector2(245.0, 200.0)]:
		b.point(b.origin + at * b.unit)
		await _drawn(2)
		said.append(o.status)
	_check("the status bar names what the mouse is on, and nothing for a spell he does not know (%s)" % [said],
		said == ["Select Spirit Arrow", "Spirit", "Exit", "Exit", "", "", ""])
	if s != null:
		s.heard.clear()
	_click_page(b, Vector2(245.0, 200.0))
	_click_page(b, Vector2(450.0, 170.0))
	var nothing: bool = b.selected == 0 and g.spellbook_open() and heard.call([])
	_click_page(b, Vector2(294.0, 86.0))
	b.point(b.origin + Vector2(294.0, 86.0) * b.unit)
	await _drawn(2)
	_check("a click on a spell he does not know, or on the open page's tab, does nothing; one on Spirit Arrow selects it (\"%s\")" % o.status,
		nothing and b.selected == 45 and o.status == "Cast Spirit Arrow" and heard.call([]))
	await _snap("00_spellbook_selected")
	_click_page(b, b.EXIT.get_center())
	_check("the Exit tab closes it with the book's sound, and the world goes on",
		not g.spellbook_open() and g._world.process_mode == Node.PROCESS_MODE_INHERIT and heard.call([Sounds.BOOK_CLOSE]))
	await _drawn(2)
	await _quick_tab(o)
	await _description(o)
	# Zoltan's: Fire and Water, the first and the third tab.
	var zoltan: Dictionary = g.team.members[3]
	var his: float = zoltan.recovery
	zoltan.recovery = 0.0
	g.team.choose(4)
	if s != null:
		s.heard.clear()
	var button: Vector2 = o.origin + (Vector2(506.0, 430.0) + Vector2(o.wide, 0.0)) * o.unit
	_check("a click on the frame's Cast Spell button opens it too, on the member who is selected",
		o.press(button) and g.spellbook_open() and b.member == 4 and b.button_pressed and heard.call([Sounds.BOOK_OPEN]))
	var first := [b.school_name(), b.shown()]
	_click_page(b, Vector2(450.0, 100.0))
	var second := [b.school_name(), b.shown()]
	_check("Zoltan has two tabs, Fire and Water; it opens at the first (%s), and a click on the other turns to it (%s) with the sound of a page" % [first, second],
		b.tabs() == [0, 2] and first == ["Fire", ["Torch Light"]] and second == ["Water", ["Awaken"]]
		and (s == null or (s.heard.size() == 2 and s.heard[1] in [204, 205])))
	await _drawn(2)
	await _snap("00_spellbook_water")
	b.point(b.origin + Vector2(247.0, 61.0) * b.unit)       # the first spell of either page
	var under := [b.hint()]
	g._unhandled_input(_key(KEY_TAB))
	_check("the Tab key turns to the next page, after the last to the first", b.school_name() == "Fire")
	under.append(b.hint())
	g._unhandled_input(_key(KEY_TAB))
	_check("the status bar follows the page under a mouse that stands still (%s)" % [under], under == ["Select Awaken", "Select Torch Light"])
	if s != null:
		s.heard.clear()
	g._unhandled_input(_key(KEY_C))
	_check("on it C does nothing, as in the game", g.spellbook_open() and heard.call([]))
	g._unhandled_input(_key(KEY_ESCAPE))
	_check("Esc closes it, and the menu does not open", not g.spellbook_open() and not g.menu_open() and heard.call([Sounds.BOOK_CLOSE]))
	g._unhandled_input(_key(KEY_C))
	_check("opened again it is at the page it was left at", b.school_name() == "Water")
	g._unhandled_input(_key(KEY_ESCAPE))
	zoltan.recovery = 5.0
	if s != null:
		s.heard.clear()
	g._unhandled_input(_key(KEY_C))
	_check("it does not open for a member who still recovers", not g.spellbook_open() and heard.call([]))
	zoltan.recovery = his
	roderick.recovery = recovery
	g.team.choose(1)
	g.clear_message()
	await _frames(5)


## Setting a quick spell in the Spellbook, Roderick's Spirit Arrow: the Set Quick Spell tab and
## the school's emblem, what the status bar says over them, and the colours of the name.
func _quick_tab(o: Control) -> void:
	var b: Control = g.spellbook
	var roderick: Dictionary = g.team.members[0]
	var spell := Vector2(245.0, 57.0)
	var tab: Vector2 = b.QUICK.get_center()
	g._unhandled_input(_key(KEY_C))
	# The tab is 55 x 17 at 301, 332, the emblem of the Spirit page 126 x 82 at 48, 18: the first
	# and the last pixel of each, and the ones beside them.
	var said: Array = await _status_over(o, [Vector2(301.0, 332.0), Vector2(355.0, 348.0), Vector2(300.0, 332.0), Vector2(356.0, 348.0),
		Vector2(48.0, 18.0), Vector2(173.0, 99.0), Vector2(47.0, 18.0), Vector2(174.0, 99.0)])
	var none := "Select a spell then click here to set a QuickSpell"
	var clear := "Click here to remove your Quick Spell"
	_check("over the Set Quick Spell tab, with nothing selected, and over the school's emblem the status bar says what they do (%s)" % [said],
		said == [none, none, "", "", clear, clear, "", ""])
	var black: bool = b.ink(45) == Color8(0, 0, 0)
	_click_page(b, spell)
	var red: bool = b.ink(45) == Color8(255, 15, 15)
	said = await _status_over(o, [tab])
	_check("with Spirit Arrow selected the tab would set it (%s)" % [said], said == ["Set Spirit Arrow as the Ready Spell"])
	_click_page(b, tab)
	g._unhandled_input(_key(KEY_C))
	_check("the tab closed the book; opened again, the quick spell's name is blue (black before, red while it was selected)",
		int(roderick.quick) == 45 and b.visible and b.selected == 0 and black and red and b.ink(45) == Color8(15, 15, 255))
	await _drawn(2)
	await _snap("00_spellbook_quick")
	g.set_original_shape(true)
	await _drawn(2)
	await _snap("00_spellbook_quick_original")
	said = await _status_over(o, [Vector2(301.0, 332.0), Vector2(355.0, 348.0), Vector2(300.0, 332.0), Vector2(48.0, 18.0), Vector2(47.0, 18.0)])
	_click_page(b, Vector2(111.0, 59.0))
	var cleared: bool = int(roderick.quick) == 0 and b.ink(45) == Color8(0, 0, 0)
	_click_page(b, spell)
	_click_page(b, tab)
	g._unhandled_input(_key(KEY_C))
	_check("in 4:3 the tab and the emblem are at the same places of the game's screen and do the same (%s)" % [said],
		said == [none, none, "", clear, ""] and cleared and int(roderick.quick) == 45 and b.visible and b.ink(45) == Color8(15, 15, 255))
	g.set_original_shape(false)
	await _drawn(2)
	_click_page(b, spell)
	_check("selected as well it is (235, 15, 255)", b.ink(45) == Color8(235, 15, 255))
	await _drawn(2)
	await _snap("00_spellbook_quick_selected")
	_click_page(b, Vector2(111.0, 59.0))
	_check("a click on the emblem clears it, and nothing is selected: the name is black again",
		int(roderick.quick) == 0 and b.visible and b.ink(45) == Color8(0, 0, 0))
	g._unhandled_input(_key(KEY_ESCAPE))
	await _drawn(2)


## The box the right button shows while it is held on a spell (0x40c580), on Roderick's Spirit
## Arrow: where it opens, wide and in 4:3, and what is written where.  How high it is, where
## its lines break and where centred words start was worked out by hand from the game's fonts.
func _description(o: Control) -> void:
	var b: Control = g.spellbook
	var spell := Vector2(245.0, 57.0)
	g._unhandled_input(_key(KEY_C))
	_right_button(b, Vector2(245.0, 200.0), true)
	_check("the right button on a spell he does not know shows nothing", b.description().is_empty())
	_right_button(b, spell, true)
	await _drawn(2)
	var d: Dictionary = b.description()
	_check("held on Spirit Arrow it shows a box 460 x 167 at 90, 30 below the mouse (%s), and selects nothing" % [d.get("box")],
		d.get("box") == Rect2(90.0, 87.0, 460.0, 167.0) and b.selected == 0 and o.status == "Select Spirit Arrow")
	if d.is_empty():
		g._unhandled_input(_key(KEY_ESCAPE))
		return
	await _snap("00_spellbook_description")
	var written: Array = d.lines.map(func(l: Dictionary) -> Array: return [l.words, l.at.x, l.at.y])
	var about: Dictionary = b._about["45"]
	_check("in it the spell's picture at 17, 17 and its name, in the middle of the text's width at y 12, in arrus.fnt, (255, 255, 155)",
		d.picture == "sprt001" and d.picture_at == Vector2(17.0, 17.0) and written[0] == ["Spirit Arrow", 233.0, 12.0]
		and d.lines[0].font == b._arrus and d.lines[0].ink == Color8(255, 255, 155))
	var rows: Array = written.slice(1, 6)
	_check("its description in five lines from 120, 44, each 11 below the one before, in smallnum.fnt, with nothing left out",
		range(5).all(func(k: int) -> bool: return rows[k][1] == 120.0 and rows[k][2] == 44.0 + 11.0 * k and d.lines[1 + k].font == b._small)
		and " ".join(rows.map(func(r: Array) -> String: return r[0])) == about.texts[0] and about.texts[0].length() > 150)
	_check("after an empty line what Normal, Expert and Master add, the colons and the texts under each other (%s)" % [written.slice(6, 15)],
		written.slice(6, 15) == [["Normal", 120.0, 110.0], [":", 169.0, 110.0], [about.texts[1], 176.0, 110.0],
			["Expert", 120.0, 121.0], [":", 169.0, 121.0], [about.texts[2], 176.0, 121.0],
			["Master", 120.0, 132.0], [":", 169.0, 132.0], [about.texts[3], 176.0, 132.0]])
	_check("under the picture, in comic.fnt, the school's name at y 75 and at the foot what it costs, each in the middle of 96 pixels from 12 (%s)" % [written.slice(15)],
		written.slice(15) == [["Spirit", 39.0, 75.0], ["SP Cost", 33.0, 120.0], ["1", 57.0, 136.0]] and d.lines[15].font == b._comic)
	g.set_original_shape(true)
	await _drawn(2)
	_right_button(b, spell, true)
	await _drawn(2)
	var narrow: Dictionary = b.description()
	_check("in 4:3 it is at the same place of the game's screen, all of it in the picture, with the same words at the same places",
		narrow.box == d.box and b.origin == o.origin and Rect2(Vector2.ZERO, Vector2(640.0, 480.0)).encloses(narrow.box)
		and narrow.picture == d.picture and narrow.picture_at == d.picture_at
		and narrow.lines.map(func(l: Dictionary) -> Array: return [l.words, l.at.x, l.at.y]) == written)
	await _snap("00_spellbook_description_original")
	g.set_original_shape(false)
	await _drawn(2)
	_right_button(b, spell, false)
	_check("let go, it is gone", b.description().is_empty())
	g._unhandled_input(_key(KEY_ESCAPE))
	await _drawn(2)


## The right button goes down or up at a point of a book's screen, as the window hands it over.
func _right_button(c: Control, at: Vector2, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = down
	click.position = c.origin + at * c.unit
	c._gui_input(click)


## What the status bar says with the mouse at each of these points of the Spellbook's screen.
func _status_over(o: Control, points: Array) -> Array:
	var said: Array = []
	for at in points:
		g.spellbook.point(g.spellbook.origin + at * g.spellbook.unit)
		await _drawn(2)
		said.append(o.status)
	return said


## Shift+Tab's list of the party, on the wide screen and in 4:3: all of it is on the picture,
## in letters of at least `least`.  Saves pictures `name` and `name`_original.
func _party_list(name: String, least: int) -> void:
	var keep_shape: bool = g.original_shape
	for shape in [false, true]:
		g.set_original_shape(shape)
		g._unhandled_input(_viewer_key(KEY_TAB))
		await _drawn(3)
		var list: Rect2 = g._message.get_global_rect()
		var picture := Rect2(Vector2.ZERO, g._view.size)
		var letters: int = g._message.get_theme_font_size("font_size")
		_check("%s, the whole list is on the picture (%s in %s, letters of %d) and the keys' text makes way for it" % [
			"in 4:3" if shape else "on the wide screen", list, picture.size, letters],
			g._message.visible and picture.encloses(list) and letters >= least
			and not (g._hud.visible and list.intersects(g._hud.get_global_rect())))
		await _snap(name + "_original" if shape else name)
	g.set_original_shape(keep_shape)
	g.clear_message()


## A key of the viewer's own: `code` with Shift.
func _viewer_key(code: Key) -> InputEventKey:
	var e := _key(code)
	e.shift_pressed = true
	return e


## Shift+K, the viewer's own, for trying spells: after three presses everyone knows every
## spell of the schools their class can learn, at Master 15.  Each has a tab for each of
## those schools, Zoltan's Fire page is full, and the party's list still fits; the fourth
## press brings back the records they had.  (What each press gives is
## tests/spells_test.gd's.)
func _every_spell(o: Control) -> void:
	var b: Control = g.spellbook
	if b == null:
		return
	var keep: Array = g.team.members.map(func(m: Dictionary) -> Dictionary: return m.duplicate(true))
	for press in 3:
		g._unhandled_input(_viewer_key(KEY_K))
	await _drawn(2)
	_check("three presses of Shift+K teach everyone their schools' spells and Perception at Master, and the status bar says so (%s)" % o.status,
		o.status == "Everyone knows their spells and Perception, at Master 15")
	var tabs: Array = []
	for n in range(1, 5):
		g.team.members[n - 1].recovery = 0.0
		g.team.choose(n)
		g._unhandled_input(_key(KEY_C))
		tabs.append(b.tabs() if b.visible and b.member == n else [])
		if n < 4:
			g._unhandled_input(_key(KEY_ESCAPE))
	_check("the Paladin has a tab for Spirit, Mind and Body, the Archer for Fire to Earth, the Cleric for Spirit to Dark, the Sorcerer for Fire to Earth, Light and Dark (%s)" % [tabs],
		tabs == [[4, 5, 6], [0, 1, 2, 3], [4, 5, 6, 7, 8], [0, 1, 2, 3, 7, 8]])
	_click_page(b, Vector2(435.0, 30.0))
	await _drawn(2)
	_check("Zoltan's Fire page is full (%s)" % [b.shown()], b.shown() == ["Torch Light", "Flame Arrow", "Protection from Fire", "Fire Bolt",
		"Haste", "Fireball", "Ring of Fire", "Fire Blast", "Meteor Shower", "Inferno", "Incinerate"])
	await _snap("00_spellbook_full")
	# The description follows the mouse while the button is held (0x40c5b3, 0x40fae0).
	var boxes: Array = []
	_right_button(b, Vector2(248.0, 62.0), true)
	for at in [Vector2(248.0, 62.0), Vector2(106.0, 284.0), Vector2(106.0, 250.0), Vector2(378.0, 287.0), Vector2(20.0, 340.0)]:
		b.point(b.origin + at * b.unit)
		boxes.append(b.description().get("box", Rect2()))
	_check("held, the button shows each spell the mouse comes to, 30 below it, at y 30 with the mouse past y 250, at least 150 high, and nothing beside them (%s)" % [boxes],
		boxes == [Rect2(90.0, 92.0, 460.0, 150.0), Rect2(90.0, 30.0, 460.0, 189.0), Rect2(), Rect2(90.0, 30.0, 460.0, 178.0), Rect2()])
	b.point(b.origin + Vector2(106.0, 284.0) * b.unit)
	await _drawn(2)
	await _snap("00_spellbook_description_low")
	_right_button(b, Vector2(106.0, 284.0), false)
	g._unhandled_input(_key(KEY_ESCAPE))
	# One that would reach below the screen goes above the mouse, or to the top (Cure Disease);
	# and the points are those of spells.txt, though Static Charge takes 2 at Expert.
	g.team.choose(1)
	g._unhandled_input(_key(KEY_C))
	_click_page(b, Vector2(435.0, 240.0))
	_right_button(b, Vector2(365.0, 235.0), true)
	var high: Rect2 = b.description().get("box", Rect2())
	_right_button(b, Vector2(365.0, 235.0), false)
	g._unhandled_input(_key(KEY_ESCAPE))
	g.team.members[1].skills[13] = [10, 1]
	g.team.choose(2)
	g._unhandled_input(_key(KEY_C))
	_click_page(b, Vector2(435.0, 65.0))
	_right_button(b, Vector2(378.0, 61.0), true)
	var charge: Array = b.description().get("lines", []).map(func(l: Dictionary) -> String: return l.words)
	_right_button(b, Vector2(378.0, 61.0), false)
	g._unhandled_input(_key(KEY_ESCAPE))
	_check("a box too high for the room under the mouse opens at the top of the screen (%s), and the points are spells.txt's (%s)" % [high, charge.slice(-3)],
		high == Rect2(90.0, 0.0, 460.0, 222.0) and charge.slice(-3) == ["Air", "SP Cost", "1"])
	await _party_list("00_party_list_full", 12)
	g.show_party()
	_check("in it stands how many spells of each school each knows, not their names, and the schools of one mastery together",
		g.last_message.contains("Zoltan, Sorcerer, level 1. Knows 11 Fire, 11 Air, 11 Water, 11 Earth, 11 Light, 11 Dark spells")
		and g.last_message.contains("Dagger Normal 1, Fire/Air/Water/Earth/Light/Dark Master 15, Meditation Normal 1")
		and not g.last_message.contains("Incinerate"))
	g.clear_message()
	g._unhandled_input(_viewer_key(KEY_K))
	_check("the fourth press brings back the records they had", range(4).all(func(n: int) -> bool:
		return ["skills", "spells", "bonus", "full_sp", "sp"].all(func(k: String) -> bool: return g.team.members[n][k] == keep[n][k])))
	for n in 4:
		g.team.members[n].recovery = keep[n].recovery
		g.team.members[n].erase("page")
	g.team.choose(1)
	g.clear_message()
	await _frames(5)


## Shift+K gives Perception as well, at the skill and the mastery of the schools: by the game's table
## (0x4c2694) every class can learn it.  A class that could not would get none.
func _perception() -> void:
	var t: RefCounted = g.team
	var rows: Array = g.team.rules.can_learn
	_check("by the game's table every one of the six classes can learn Perception, and none Thievery (%s)" % [rows.map(func(row: Array) -> int: return row.size())],
		rows.size() == 6 and rows.all(func(row: Array) -> bool: return row.has(float(PERCEPTION)) and not row.has(float(PERCEPTION + 2))))
	t.setup(g.world.get("party", []))
	var own: Array = t.members.map(func(m: Dictionary) -> Array: return m.skills.duplicate(true))
	var bytes := [range(4).map(_perception_of)]
	for press in 3:
		g._unhandled_input(_viewer_key(KEY_K))
		bytes.append(range(4).map(_perception_of))
	var others := range(4).all(func(n: int) -> bool: return range(31).all(func(k: int) -> bool:
		return k == PERCEPTION or (k >= 12 and k <= 20) or t.members[n].skills[k] == own[n][k]))
	g._unhandled_input(_viewer_key(KEY_K))
	bytes.append(range(4).map(_perception_of))
	_check("Shift+K gives everyone Perception at 15, Normal, then Expert, then Master, and no other skill but the schools; the fourth press brings back Alexis's 1 and nobody else's (%s)" % [bytes],
		others and bytes == [[0, 1, 0, 0], [15, 15, 15, 15], [79, 79, 79, 79], [143, 143, 143, 143], [0, 1, 0, 0]])
	rows[1].erase(float(PERCEPTION))
	g._unhandled_input(_viewer_key(KEY_K))
	var without: Array = range(4).map(_perception_of)
	rows[1].append(float(PERCEPTION))
	t.forget()
	_check("if the table had none for a Cleric, Serena would get none (%s)" % [without], without == [15, 15, 0, 15])
	# As the Control Center's terminal does it (event 61 of sci-fi), between the first press and the second.
	g._unhandled_input(_viewer_key(KEY_K))
	_script([{"op": "ForPlayer", "who": 5}, {"op": "Set", "var": "Skill7", "value": 1}])
	var blaster: Array = []
	for press in 3:
		g._unhandled_input(_viewer_key(KEY_K))
		blaster.append(range(4).all(func(who: int) -> bool: return _is(who, "Skill7", 1)))
	_check("a skill that a script teaches while Shift+K is on stays through the presses after it, the fourth too (%s)" % [blaster],
		blaster == [true, true, true] and t.learned < 0)
	t.setup(g.world.get("party", []))
	g.clear_message()


## The byte of Perception that a script finds in the record of the member ForPlayer `who` chooses.
func _perception_of(who: int) -> int:
	return range(256).filter(func(value: int) -> bool: return _asks(who, "Skill26", value)).max()


## The boxes of the active spells (active_box.gd), which the right button shows while it is held:
## a member's on its face and the party's on the place of its icons in the frame, first with
## nothing in them, then with every spell they can list; and the icons in the frame.  What the
## spells do is tests/spells_test.gd's.
func _active_spells(o: Control) -> void:
	var b: Control = g.active_box
	_check("the build has the boxes of the active spells", b != null)
	if b == null:
		return
	g.team.setup(g.world.get("party", []))
	g.clear_message()
	await _drawn(2)
	var mid := Vector2(o.wide / 2.0, 0.0)
	var east := Vector2(o.wide, 0.0)
	var press := func(at: Vector2, down: bool) -> void:     # `at` on the laid out screen
		var right := InputEventMouseButton.new()
		right.button_index = MOUSE_BUTTON_RIGHT
		right.pressed = down
		right.position = o.origin + at * o.unit
		g._unhandled_input(right)
	press.call(Vector2(60.0, 420.0) + mid, true)
	_check("the right button on Roderick's face opens his box, without a spell (%s)" % [b.lines()], b.visible and g.team.selected == 1
		and b.lines() == ["Roderick the Paladin", "Hit Points : 31 / 31", "Spell Points : 7 / 7", "Condition: Good", "Quick Spell: None", "Active Spells: None"]
		and b.box() == Rect2(Vector2(38.0, 60.0) + mid, Vector2(400.0, 162.0)))
	var stood: float = g.time
	await _drawn(20)
	_check("the world and its clock stand still while it is held", g.time == stood and g._world.process_mode == Node.PROCESS_MODE_DISABLED)
	g._unhandled_input(_key(KEY_C))
	press.call(Vector2.ZERO, false)
	_check("let go, wherever, it closes, no key having done anything, and the world goes on",
		not b.visible and not g.spellbook_open() and g._world.process_mode == Node.PROCESS_MODE_INHERIT)
	var opens: Array = []
	for at in [[Vector2(0.0, 352.0) + mid, 1], [Vector2(117.0, 479.0) + mid, 1], [Vector2(118.0, 400.0) + mid, 2], [Vector2(471.0, 400.0) + mid, 4],
			[Vector2(472.0, 400.0) + mid, 0], [Vector2(60.0, 351.0) + mid, 0], [Vector2(489.0, 230.0) + east, 5], [Vector2(625.0, 255.0) + east, 5],
			[Vector2(488.0, 240.0) + east, 0], [Vector2(500.0, 229.0) + east, 0], [Vector2(626.0, 240.0) + east, 0], [Vector2(500.0, 256.0) + east, 0]]:
		press.call(at[0], true)
		if b.whose != at[1]:
			opens.append([at, b.whose])
		press.call(at[0], false)
	_check("faces and icons are found where the game has them (not: %s)" % [opens], opens.is_empty())
	g.house.visible = true
	press.call(Vector2(60.0, 420.0) + mid, true)
	_check("in a building neither opens", not b.visible)
	press.call(Vector2.ZERO, false)
	g.house.visible = false
	press.call(Vector2(60.0, 420.0) + mid, true)
	g.let_go()
	_check("a window that is left lets the button go too", not b.visible and g._world.process_mode == Node.PROCESS_MODE_INHERIT)
	press.call(Vector2(550.0, 240.0) + east, true)
	_check("on the icons' place the party's box says it has none (%s)" % [b.lines()],
		b.lines() == ["Active Party Spells", "None"] and b.box() == Rect2(Vector2(38.0, 60.0) + mid, Vector2(400.0, 63.0)))
	press.call(Vector2.ZERO, false)
	# Serena, a Master at 10, casts Hour of Power, Day of the Gods, Day of Protection and a
	# Guardian Angel; the times are docs/FORMATS.md's, by hand.
	for spell in [85, 83, 94, 50]:
		g.spells.cast({member = 3, skill = 10, mastery = 2}, spell, null)
	g.team.members[0].quick = 45
	g.team.begin(1, g.team.CURSED, g.time)
	press.call(Vector2(60.0, 420.0) + mid, true)
	var said: Array = b.lines()
	_check("with everything on him Roderick's box lists ten spells and the time each has left (%s)" % [said],
		said.slice(3) == ["Condition: Cursed", "Quick Spell: Spirit Arrow", "Active Spells: ", "Heroism, 11 Hours 4 Minutes", "Haste, 3 Hours 4 Minutes",
			"Stoneskin, 11 Hours 4 Minutes", "Bless, 11 Hours 4 Minutes", "Shield, 11 Hours 4 Minutes", "Lucky Day, 1 Day 16 Hours",
			"Meditation, 1 Day 16 Hours", "Precision, 1 Day 16 Hours", "Speed, 1 Day 16 Hours", "Power, 1 Day 16 Hours"]
		and b.box().size == Vector2(400.0, 352.0))
	var colours: Array = []
	for hp in [int(g.team.members[0].full_hp) + 1, int(g.team.members[0].full_hp), int(g.team.members[0].full_hp) - 1, int(g.team.members[0].full_hp) / 4]:
		g.team.members[0].hp = hp
		colours.append(b.about()[1][1][1].to_html(false))
	_check("his hit points are green above the full ones, white at them, yellow below and red from a quarter down (%s)" % [colours],
		colours == ["00ff00", "ffffff", "ffff64", "ff0000"])
	g.team.members[0].hp = 31
	colours = []
	for c in [g.team.GOOD, g.team.CURSED, g.team.ASLEEP, g.team.DEAD]:
		g.team.cure(1)
		if c != g.team.GOOD:
			g.team.begin(1, c, g.time)
		colours.append(b.about()[3][1][1].to_html(false))
	_check("his condition is white for Good, and green, amber and red as it is worse (%s)" % [colours], colours == ["ffffff", "00ff00", "e1cd23", "ff2300"])
	g.team.cure(1)
	await _drawn(2)
	await _snap("00_active_member")
	g.set_original_shape(true)
	await _drawn(2)
	_check("in 4:3 the box is where the game has it (%s)" % b.box(), b.box().position == Vector2(38.0, 60.0))
	await _snap("00_active_member_original")
	g.set_original_shape(false)
	await _drawn(2)
	press.call(Vector2.ZERO, false)
	press.call(Vector2(550.0, 240.0) + east, true)
	_check("and the party's its eight (%s)" % [b.lines()], b.lines() == ["Active Party Spells", "Guardian, 10 Hours", "Wizard Eye, 14 Hours",
		"Feather Fall, 14 Hours", "Prot Fire, 14 Hours", "Prot Elec, 14 Hours", "Prot Cold, 14 Hours", "Prot Poison, 14 Hours", "Prot Magic, 14 Hours"]
		and b.box().size == Vector2(400.0, 287.0))
	await _drawn(2)
	await _snap("00_active_party")
	press.call(Vector2.ZERO, false)
	var now: float = g.time
	g.pass_time(15.0 * 60.0 + 54.5)
	press.call(Vector2(60.0, 420.0) + mid, true)
	_check("a day and no whole hour is given with its seconds (%s)" % b.lines()[-1], b.lines()[-1] == "Power, 1 Day 30 Seconds")
	press.call(Vector2.ZERO, false)
	g.set_clock(now)
	g.pass_time(12.0 * 60.0 + 58.5)
	press.call(Vector2(550.0, 240.0) + east, true)
	var late: Array = [b.lines()[3]]
	g.pass_time(60.0)
	late.append(b.lines()[3])
	press.call(Vector2.ZERO, false)
	_check("near their end it gives minutes, and in the last hour seconds too (%s)" % [late],
		late == ["Feather Fall, 1 Hour 1 Minute", "Feather Fall, 1 Minute 30 Seconds"])
	g.set_clock(now)
	o.stars.clear()
	g.spells.cast({member = 3, skill = 10, mastery = 2}, 83, null)
	await _drawn(22)
	await _snap("00_active_icons")
	g.set_original_shape(true)
	await _drawn(2)
	await _snap("00_active_icons_original")
	g.set_original_shape(false)
	g.team.setup(g.world.get("party", []))
	await _drawn(2)


## Click the Rest screen's button `name` where the screen draws it, as the window hands the click over.
func _click_rest(r: Control, name: String) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = r.origin + r.BUTTONS[name].box.get_center() * r.unit
	r._gui_input(click)


## Give the Rest screen's dice the first seed from `from` on that breaks the next rest
## (`broken`), or does not: the first number they throw, 1-100, is at most the map's chance
## of an encounter.  Returns the seed.
func _seed_rest(r: Control, broken: bool, from := 1) -> int:
	var chance := int(g.level.info.rest_encounter.chance)
	var dice := RandomNumberGenerator.new()
	var n := from
	while true:
		dice.seed = n
		if (dice.randi() % 100 + 1 <= chance) == broken:
			break
		n += 1
	r.rng.seed = n
	return n


## The members who are not Asleep, 1-4.
func _who_is_awake() -> Array:
	return range(1, 5).filter(func(n: int) -> bool: return not g.team.has(n, g.team.ASLEEP))


## Click Rest & Heal on the open Rest screen; returns the creatures it brings.
func _broken_rest(r: Control) -> Array:
	var there: Array = g.level.herd.all.duplicate()
	_click_rest(r, "rest")
	return g.level.herd.all.filter(func(c) -> bool: return not there.has(c))


## Rest where the party stands, the dice thrown from `lucky`, and leave the screen again.
## True if the rest went on: food eaten, everyone healed, no creature come.
func _undisturbed(r: Control, lucky: int) -> bool:
	g.team.setup(g.world.get("party", []))
	g.team.hurt(1, 5, g.time)
	g.party.Food = 10
	g._unhandled_input(_key(KEY_R))
	var opened: bool = g.rest_open()
	r.rng.seed = lucky
	var came := _broken_rest(r)
	var rested: bool = r.state == r.RESTING and int(g.party.Food) == 10 - r.food \
		and int(g.team.members[0].hp) == int(g.team.members[0].full_hp)
	r.close()
	_send_away(came)
	return opened and rested and came.is_empty()


## Which of the map's three encounter groups (MapStats) all of `came` belong to, 0 for none.
func _slot_of(came: Array) -> int:
	for slot in g.level.info.encounters:
		var tiers: Array = g.level.info.encounters[slot].tiers
		if not came.is_empty() and came.all(func(c) -> bool: return tiers.has(c.rec)):
			return int(slot)
	return 0


## Take creatures off the map again.
func _send_away(came: Array) -> void:
	for c in came:
		g.level.herd.remove(c)


## The food, and every member's hit points, spell points and conditions: what a rest changes
## and a wait does not.
func _party_numbers() -> Array:
	return [int(g.party.get("Food", 0))] + g.team.members.map(func(m: Dictionary) -> Array:
		return [int(m.hp), int(m.sp), m.conditions.duplicate()])


## `numbers` of _party_numbers() as they are once everyone has woken: no member Asleep.
func _awake(numbers: Array) -> Array:
	var out: Array = numbers.duplicate(true)
	for k in range(1, out.size()):
		out[k][2][g.team.ASLEEP] = 0.0
	return out


## Every member's worst condition (party.gd's numbers; GOOD for none).
func _worst_of_each() -> Array:
	return range(1, g.team.members.size() + 1).map(func(n: int) -> int: return g.team.worst(n))


## Drawn frames until the Rest screen has nothing going on: a rest or a wait is over.
func _rest_screen_idle(r: Control) -> void:
	for i in 400:
		if r.state == r.NONE:
			return
		await _drawn(1)


## On foot at game position x, y on the outdoor map, on its ground.
func _stand_at(x: float, y: float) -> void:
	g.player.set_flying(false)
	g.player.global_position = g.level.floor_at(x / 100.0, -y / 100.0) + Vector3(0.0, 0.05, 0.0)
	g.player.reset_physics_interpolation()


## Stand the party `metres` from creature `c`'s rim, facing it.
func _face(c, metres: float) -> void:
	var away := Vector3(1.0, 0.0, 0.0)
	var to: Vector3 = g.player.global_position - c.place
	if Vector2(to.x, to.z).length() > 0.1:
		away = Vector3(to.x, 0.0, to.z).normalized()
	g.player.global_position = g.level.on_ground(c.place + away * (metres + c.radius)) + Vector3(0.0, 0.05, 0.0)
	g.player.rotation = Vector3(0.0, atan2(away.x, away.z), 0.0)
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()


## How far the nearest hostile creature's rim is from `at` (metres), in game units.
func _nearest_hostile(at: Vector3) -> float:
	var herd: Node = g.level.herd
	var best := INF
	for c in herd.all:
		if herd.hostility(c) != 0:
			best = minf(best, g.team.distance((c.place - at) * 100.0) - float(c.rec.radius) * 100.0)
	return best


## The game's Escape menu and its Controls page: every control is clicked where the game
## has it, and what it does to the viewer is checked.  The world has to stand still
## meanwhile.  Ends with "New Game", which leaves the party at the start marker again.
func _menus() -> void:
	var m: Control = g.menu
	_check("the build has the game's Escape menu", m != null)
	if m == null:
		return
	g.set_frame(true)
	var before: Vector3 = g.player.global_position
	g.open_menu()
	g.player.auto_walk = Vector3.FORWARD
	await _frames(30)
	_check("Escape opens the menu and the world stands still", g.menu_open() and m.page == "main"
		and g.player.global_position.distance_to(before) < 0.01)
	if DirAccess.dir_exists_absolute(m.HD_DIR + "menu"):
		_check("with the upscaled textures the menu's pictures are the enlarged ones (%d of %d)" % [m._hd.size(), m._pic.size()],
			m.hd and m._hd.size() == m._pic.size())
	if FileAccess.file_exists(m.HD_DIR + "options.webp"):
		_check("with the upscaled textures the menu fills the wide opening with its widened background (%d wider)" % m._wide,
			m.shows_wide() and m._wide == g.overlay.wide and m._hd.size() == m._pic.size()
			and absf(m._back.size.x - (m.VIEW.size.x + g.overlay.wide) * g.overlay.unit) <= 1.0)
	await _snap("00_menu")
	m.click(m.spot("save"))
	_check("saving says that it is not implemented", g.menu_open() and g.last_message.contains("not implemented"))
	m.click(m.spot("quit"))
	await _drawn(2)
	_check("Quit asks first, in the game's words and in the status bar (%s)" % g.last_message,
		g.menu_open() and m.texts.quit != "" and g.last_message == m.texts.quit and g.overlay.status == m.texts.quit)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = m.origin + m.spot("controls") * m.unit
	mouse.pressed = true
	g._unhandled_input(mouse)
	await _snap("00_menu_pressed")
	var held: bool = m.page == "main" and g.last_message == m.texts.quit
	mouse.pressed = false
	g._unhandled_input(mouse)
	await _drawn(2)
	_check("a button waits, pressed, for the mouse to be let go on it; the question is then withdrawn",
		held and m.page == "controls" and g.overlay.status == "")
	_check("Controls opens its page, set as the game starts out", m.page == "controls" and m.options == m.DEFAULTS)
	await _snap("00_controls")

	var smoothing: int = g._world.msaa_3d
	var suns: Array = g.level.find_children("*", "DirectionalLight3D", true, false)
	m.click(m.spot("graphicsmode:2"))
	_check("graphics detail Low: no smoothing of edges and no shadow from the sun", m.options.graphicsmode == 2
		and g._world.msaa_3d == Viewport.MSAA_DISABLED and suns.size() == 1 and not suns[0].shadow_enabled)
	var yaw: float = g.player.rotation.y
	m.click(m.spot("TurnDelta:128"))
	g.player.turn(1.0, 0.01)
	g.player.turn(1.0, 0.01)
	var stepped: float = angle_difference(yaw, g.player.rotation.y)
	g.player.turn(0.0, 0.01)
	m.click(m.spot("TurnDelta:0"))
	g.player.turn(-1.0, 0.1)
	_check("turn rate 16x turns a sixteenth of a turn at a key press, Smooth by the time the key is down",
		is_equal_approx(stepped, TAU / 16.0)
		and is_equal_approx(angle_difference(yaw, g.player.rotation.y), TAU / 16.0 - g.player.TURN * 0.1))
	g.player.rotation.y = yaw
	var loud: float = g._music.volume_db
	m.click(m.spot("down:musicflag"))
	var softer: float = g._music.volume_db
	m.click(m.spot("slide:musicflag", 3))
	_check("music volume: the arrow takes a step off, a click on the slider goes to that step (%.1f, %.1f, %.1f dB)" % [
		loud, softer, g._music.volume_db], softer < loud and m.options.musicflag == 3 and g._music.volume_db < softer - 6.0)
	m.click(m.spot("tick:WalkSound"))
	m.click(m.spot("slide:soundflag", 0))
	m.click(m.spot("up:soundflag"))
	_check("the tick and the other sliders are kept as they are set", m.options.WalkSound == 0
		and m.options.ShowDamage == 1 and m.options.soundflag == 1 and m.options.CharVoices == 9)
	await _snap("00_controls_set")
	m.click(m.spot("slide:musicflag", 0))
	_check("music volume at the bottom step is silence", g._music.volume_db <= -60.0)
	for back in ["graphicsmode:0", "TurnDelta:64", "tick:WalkSound"]:
		m.click(m.spot(back))
	m.click(m.spot("slide:musicflag", 9))
	m.click(m.spot("slide:soundflag", 9))
	_check("set back, everything is as it was", m.options == m.DEFAULTS and g._world.msaa_3d == smoothing
		and suns[0].shadow_enabled and g.player.turn_step == 64 and absf(g._music.volume_db - loud) < 0.01)
	m.click(m.spot("back"))
	await _frames(30)
	_check("the page's Resume Game goes back to a world that moves again", not g.menu_open()
		and g.player.global_position.distance_to(before) > 1.0)
	g.player.auto_walk = Vector3.ZERO
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	g._unhandled_input(esc)
	var opened: bool = g.menu_open() and m.page == "main"
	m.click(m.spot("controls"))
	g._unhandled_input(esc)
	_check("the Esc key opens the menu, and from either page goes back to the game", opened and not g.menu_open())

	g.set_frame(false)
	g.open_menu()
	await _snap("00_menu_no_frame")
	g.party.Gold = 5
	g.items[489] = "a key"
	g.qbits[9999] = "a quest"
	g.with_party[17] = "the Prince of Thieves"
	g.saved["d01"] = {}
	g.pass_time(9.0 * g.DAY)
	g.events.run_dialogue(FIX_PRICES)       # Lady Fleise's quest, which counts the days from here
	m.click(m.spot("new_game"))
	_check("New Game asks first, in the game's words", g.menu_open() and g.last_message == m.texts.new_game and g.party.Gold == 5)
	m.click(m.spot("new_game"))
	_check("clicked again it starts over: the first map, and nothing done or carried from before",
		not g.menu_open() and g.level.map == g.world.start and g.party == g.NEW_PARTY
		and g.qbits.keys() == g.world.get("start_quests", []).map(func(q): return int(q.bit))
		and g.saved.is_empty() and not g.items.has(489) and g.with_party.is_empty())
	_check("and the clock is back at 9 in the morning of the first Monday (%s), the day the first map now counts to its refill from" % g.date(),
		g.day() == 0 and g.hour() == 9 and g.date().begins_with("Monday 1 January 1165, 9:") and g.level.refill_day == 0)
	_check("as in the game a day without a rest is counted already, so the first 3:00 makes a new party Weak (%d)" %
		g.team.days_without_rest, g.team.days_without_rest == 1)
	_new_count()
	await _frames(90)
	_check("and the party stands at the start marker again", g.player.is_on_floor()
		and g.player.global_position.distance_to(before) < 0.5)


## The game before this one had Lady Fleise's quest on its day 9.  Her count of the days starts again
## with the new game: from its first day, and from the day on which she gives the quest anew.
## Straight after New Game; ends with the party as it was then.
func _new_count() -> void:
	var clock: float = g.time
	var paid: Array = []
	for night in [30, 31]:
		_forget_prices()
		g.qbits[116] = ""
		g.qbits[117] = ""
		g.set_clock(night * g.DAY)
		var gold := int(g.party.Gold)
		g.events.run_dialogue(FLEISE_PAYS)
		paid.append(int(g.party.Gold) - gold)
	var again := [_fleise_pays("3 9:00", "33 9:00"), _fleise_pays("3 9:00", "34 9:00")]
	_check("New Game starts Lady Fleise's count again: from day 0 she pays 25000 gold on day 30 and 5000 on day 31, and for a quest she gives on day 3 the same 30 and 31 days on (%s, %s)" % [paid, again],
		paid == [25000, 5000] and again == [25000, 5000])
	_forget_prices()
	g.party = g.NEW_PARTY.duplicate()
	g.set_clock(clock)
	g._start_party()
	g.clear_message()


## The game's sound effects.  A test run makes no noise: what would have sounded is
## noted, and the notes are what is checked.  Run from the start marker of the first map.
func _sounds() -> void:
	var s: Node = g.sounds
	_check("the build has the game's sound effects", s != null)
	if s == null:
		return
	var chime: AudioStreamWAV = s.stream(Sounds.QUEST)
	var lasts: float = chime.get_length() if chime != null else 0.0
	var around: AudioStreamWAV = s.stream(int(g.level.info.get("door_sound", 300)), true)
	_check("a test run is silent, yet the sounds are read from their files (the chime, %.2f s)" % lasts,
		s.silent and absf(lasts - 0.91) < 0.05 and around != null and around.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and around.loop_end > 22050)
	var missing: Array = []
	for id in [Sounds.ENTER, Sounds.DOOR_CLOSE, Sounds.CLICK, Sounds.GOLD, Sounds.CHEST, Sounds.HARP, Sounds.CHURCH,
			Sounds.TELEPORT, Sounds.VOICE, Sounds.QUEST] + range(49, 66) + range(88, 105):
		if not s.has(id):
			missing.append(id)
	_check("the build has every sound of the interface and of walking and running", missing.is_empty())

	# ---- the menu and the frame
	var m: Control = g.menu
	if m != null:
		g.set_frame(true)
		g.open_menu()
		s.heard.clear()
		m.click(m.spot("save"))
		m.click(m.spot("quit"))
		var asked: Array = s.heard.duplicate()
		m.click(m.spot("controls"))
		_check("in the menu only a question is heard: the game's chime", asked == [Sounds.QUEST] and s.heard == asked)
		s.heard.clear()
		m.click(m.spot("graphicsmode:1"))
		m.click(m.spot("graphicsmode:0"))
		m.click(m.spot("tick:ShowDamage"))
		m.click(m.spot("tick:ShowDamage"))
		var quiet: bool = s.heard.is_empty()
		m.click(m.spot("down:soundflag"))
		var bus := AudioServer.get_bus_index(Sounds.BUS)
		var softer: float = AudioServer.get_bus_volume_db(bus)
		m.click(m.spot("slide:musicflag", 4))
		m.click(m.spot("up:CharVoices"))
		_check("a click on a volume lets one hear it: bell, harp, voice - and nothing else on the page makes a sound",
			quiet and s.heard == [Sounds.CHURCH, Sounds.HARP, Sounds.VOICE])
		s.heard.clear()
		m.click(m.spot("slide:musicflag", 0))
		m.click(m.spot("slide:soundflag", 0))
		_check("sound volume: a step down is softer (%.1f dB), the bottom step is silence; no harp for silent music" % softer,
			softer < -1.0 and softer > -3.0 and AudioServer.is_bus_mute(bus) and s.heard == [Sounds.CHURCH])
		m.click(m.spot("slide:musicflag", 9))
		m.click(m.spot("slide:soundflag", 9))
		_check("back at the top step the sounds are at full strength", not AudioServer.is_bus_mute(bus)
			and absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.99)) < 0.01 and m.options == m.DEFAULTS)
		m.click(m.spot("back"))
		s.heard.clear()
		var o: Control = g.overlay
		var plus: Vector2 = o.origin + (o.ZOOM_IN.get_center() + Vector2(o.wide, 0.0)) * o.unit
		_check("a button of the frame clicks", o.press(plus) and s.heard == [Sounds.CLICK])
		o.step_zoom(-1)
		g.set_frame(false)

	# ---- footsteps
	var feet: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var walk: int = s.ground_sound(feet, false)
	var run: int = s.ground_sound(feet, true)
	_check("the ground at the start has its own footsteps (%s, running %s)" % [s.names.get(walk, "?"), s.names.get(run, "?")],
		not g.level.inside and g.level.on_terrain(feet) and str(s.names.get(walk, "")).begins_with("Walk")
		and str(s.names.get(run, "")).begins_with("Run") and walk - run == Sounds.RUN_LESS and walk != Sounds.WALK_WOOD)
	_check("a place over the ground that is not on it sounds of wood, as what is built does",
		s.ground_sound(feet + Vector3(0.0, 5.0, 0.0), false) == Sounds.WALK_WOOD)
	await _frames(40)
	s.heard.clear()
	g.player.auto_walk = Vector3.FORWARD
	await _frames(50)
	var stepping: int = s.step
	g.player.auto_walk = Vector3.ZERO
	await _frames(50)
	_check("walking is heard, at the latest half a second after setting off, and standing is not",
		stepping != 0 and s.heard == [stepping] and s.step == 0)
	s.walking = false
	g.player.auto_walk = Vector3.FORWARD
	await _frames(50)
	_check("with Walksound off the party walks without a sound", s.step == 0 and s.heard == [stepping])
	s.walking = true
	g.player.auto_walk = Vector3.ZERO
	g.player.global_position = feet
	g.player.rotation = turn
	g.player.velocity = Vector3.ZERO
	await _frames(40)

	# ---- what scripts and buildings do
	var gold: int = g.party.Gold
	s.heard.clear()
	g.events._run([{"op": "Add", "var": "Gold", "value": 5}, {"op": "Subtract", "var": "Gold", "value": 5},
		{"op": "Set", "var": "Gold", "value": gold}], false, 0)
	var jingle: Array = s.heard.duplicate()
	g.events._run([{"op": "Add", "var": "Food", "value": 1}, {"op": "Subtract", "var": "Food", "value": 1},
		{"op": "Add", "var": "MapVar3", "value": 1}, {"op": "PlaySound", "sound": Sounds.GOLD, "x": 0, "y": 0}], false, 0)
	_check("of gold only what is found jingles; food chimes coming and going; a script's own sound plays",
		jingle == [Sounds.GOLD] and s.heard == [Sounds.GOLD, Sounds.QUEST, Sounds.QUEST, Sounds.GOLD]
		and g.party.Gold == gold)
	s.heard.clear()
	g.events._run([{"op": "Add", "var": "Gold", "value": 5}, {"op": "Subtract", "var": "Gold", "value": 5}], true, 0)
	_check("what a map does while it is being entered is not heard", s.heard.is_empty() and g.party.Gold == gold)
	g.clear_message()
	var hall := _event_entering(89)
	var clock: float = g.time
	g.set_clock(_clock("10:00"))        # as the town hall opens
	g.events.run(hall)
	var entered: Array = s.heard.duplicate()
	g.house.close()
	g.set_clock(clock)
	var greeting: Array = [31301] if s.has(31301) and g.house.available() else []      # the town hall's voice is number 13
	_check("a building is entered and left with the game's two door sounds, and greets with its own voice (%s)" % str(s.heard),
		hall != 0 and entered == [Sounds.ENTER] + greeting and s.heard == [Sounds.ENTER] + greeting + [Sounds.DOOR_CLOSE]
		and not g.house.visible)
	var sounding := 0
	for b in g.level.info.billboards:
		sounding += int(b.has("sound"))
	var heard_from := 0
	for n in g.level.find_children("*", "Sprite3D", true, false):
		heard_from += int(n.has_meta("sound"))
	_check("decorations that have a sound are given it (%d of %d)" % [heard_from, sounding], heard_from == sounding)
	s.heard.clear()


## `-- --bump-shots <dir>`: the map the viewer starts in (`--map <name>` for another, with
## `--original-terrain` on the game's own ground) without and with relief (tools/bump_maps.py):
## the same views of both, as flat_<view>.png and bump_<view>.png.
func bump_only(game: Node, out_dir: String) -> void:
	g = game
	dir = out_dir
	DirAccess.make_dir_recursive_absolute(dir)
	g.set_interface_visible(false)
	g.get_tree().create_timer(180.0).timeout.connect(func() -> void:
		print("SELFTEST timed out after %d passed, %d failed" % [passed, failed])
		g.get_tree().quit(2))
	await _frames(60)
	var level: Node = g.level
	level.set_hd_textures(true)
	# A few faces that start something (doors, mostly), seen from 5 m, and the ground
	# before the start marker from eye height and from close by.
	var seen := {}
	var doors: Array = []
	for key in level.faces:
		var rec: Dictionary = level.faces[key].rec
		var event := int(rec.get("event", 0))
		if rec.shown and event != 0 and not seen.has(event) and doors.size() < 4:
			seen[event] = true
			doors.append(event)
	g.place(g.entry)
	await _frames(40)
	var feet: Vector3 = g.player.global_position
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var mapped := 0
	for t in level._textured:
		mapped += int(ResourceLoader.exists("res://textures_bump/%s.png" % t[1]))
	_check("the map's textures have relief maps (%d of %d)" % [mapped, level._textured.size()],
		mapped > 0 and mapped >= level._textured.size() - 2)
	for on in [false, true]:
		level.set_bump(on)
		var tag := "bump" if on else "flat"
		var lit := 0
		for t in level._textured:
			lit += int(t[0].normal_enabled)
		_check("relief %s: %d surfaces carry a normal map" % ["on" if on else "off", lit], (lit == mapped) if on else (lit == 0))
		if level.ground != null:
			var relief: float = level.ground.ground.get_shader_parameter("relief")
			_check("relief %s: the high resolution ground's is %.1f" % ["on" if on else "off", relief], (relief > 1.0) == on)
		g.place(g.entry)
		await _frames(20)
		await _snap("%s_start" % tag)
		_aim(feet + Vector3(0, 1.7, 0), feet + ahead * 4.0)
		await _frames(10)
		await _snap("%s_ground" % tag)
		_aim(feet + Vector3(0, 0.6, 0) + ahead, feet + ahead * 3.0)
		await _frames(10)
		await _snap("%s_ground_close" % tag)
		for k in doors.size():
			await _aim_at_event(doors[k], 5.0)
			await _frames(10)
			await _snap("%s_face%d" % [tag, k])
		if level.map == "oute3":
			for v in [["road", -70.0, 1.7, 104.8, -130.0, 0.3, 104.8], ["town", -97.0, 14.0, 128.0, -97.0, 1.0, 72.0],
					["edge", -99.5, 1.7, 114.0, -105.0, 0.0, 108.5], ["wall", -74.0, 1.7, 102.5, -84.0, 1.2, 97.5]]:
				_aim(Vector3(v[1], level.ground_height(v[1], v[3]) + v[2], v[3]),
					Vector3(v[4], level.ground_height(v[4], v[6]) + v[5], v[6]))
				await _frames(12)
				await _snap("%s_%s" % [tag, v[0]])
		await _frame_time("%s, relief %s" % [level.map, "on" if on else "off"])
	print("SELFTEST %d passed, %d failed, %d screenshots skipped (window not drawing)" % [passed, failed, stale])
	g.get_tree().quit(1 if failed > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if ok:
		passed += 1
	else:
		failed += 1


func _frames(count: int) -> void:
	for i in count:
		await g.get_tree().physics_frame


## Wait for the game to have gone through `count` turns of its own per-frame work
## (several physics steps can pass without one).
func _drawn(count: int) -> void:
	for i in count:
		await g.get_tree().process_frame


## Saves what the window shows.  If the window is covered or on another desktop the engine
## stops drawing: the frame is then drawn on demand.  Without a window (--headless) there
## is nothing to save; the checks still run, and the picture is counted as skipped.
func _snap(name: String) -> void:
	var shown := await _window_picture()
	if shown == null:
		stale += 1
	else:
		shown.save_png(dir.path_join(name + ".png"))


## What the window shows, or null without one.
func _window_picture() -> Image:
	var drawn := Engine.get_frames_drawn()
	for i in 4:
		await g.get_tree().process_frame
	if Engine.get_frames_drawn() == drawn:
		if DisplayServer.get_name() == "headless":      # nothing is drawn at all: no picture
			return null
		RenderingServer.force_draw()        # the window is covered or on another desktop: draw this frame anyway
		forced += 1
	return g.get_viewport().get_texture().get_image()


## What spells show, hung before the party high in the air: in high resolution and, after
## Shift+T, as the game has it.  Both are equally large on the screen: to a third, for the
## edge of a fire is never twice the same (of the 89 fires an explosion can be, the widest is
## 1.28 times as wide as the game's).
func _spell_looks() -> void:
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.camera.rotation
	var press := _key(KEY_T)
	press.shift_pressed = true
	g.hold_world(true)
	g.player.global_position += Vector3(0.0, 40.0, 0.0)
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()
	await _drawn(2)
	# Each: the object, its picture's name, what it is, its look, and which frame of it.  Sun
	# Ray's first has a stray speck, that makes it look far higher to the build than it is.
	for what in [["1050", "fireball", "A Fireball", "EFFECT", 3], ["1051", "explosion", "Its explosion", "EFFECT", 3],
			["8090", "sun_ray", "Sun Ray's star", "EFFECT", 0], ["3010", "cold_beam", "A Cold Beam", "EFFECT", 0],
			["4070", "boulder", "Rock Blast's boulder", "REDRAWN", 3]]:
		var listed: Dictionary = g.world.missiles[what[0]]
		var node := Missile.new()
		node.setup(listed, g.level)
		node.position = g.player.camera.global_position - g.player.camera.global_transform.basis.z * 6.0
		g.level.add_child(node)
		var frames: Array = listed.views[0][0]
		var moment := float(frames[what[4]].time) / 2.0
		for frame in frames.slice(0, what[4]):
			moment += float(frame.time)
		var looks: Array = []
		var sizes: Array = []
		node.turn(Vector3.BACK, moment, true)
		for look in ["hd", "original"]:
			looks.append(Missile.Look.keys()[node.look])
			await _snap("00_spell_%s_%s" % [what[1], look])
			sizes.append(await _size_on_screen(node))
			g._unhandled_input(press)
			node.turn(Vector3.BACK, 0.0, true)
		node.free()
		_check("%s is shown in high resolution, and with Shift+T as the game's picture (%s)" % [what[2], looks], looks == [what[3], "GAME"])
		if sizes[1] == Vector2.ZERO:
			print("SKIP  how large it is drawn: no window to see it in")
			continue
		var by: Vector2 = sizes[0] / sizes[1]
		_check("which are equally large on the screen (%s and %s pixels)" % sizes,
			by.x > 0.75 and by.x < 1.33 and by.y > 0.75 and by.y < 1.33)
	g.player.global_position = keep
	g.player.camera.rotation = turn
	g.player.reset_physics_interpolation()
	g.hold_world(false)
	await _frames(3)


## The width and height, in pixels, of what `node` changes in the middle of the window: the
## columns and rows in which at least two are clearly another colour than without it.  One alone
## is a speck, which the game's pictures have; the tip of a thin ray is two wide.  Zero without
## a window.
func _size_on_screen(node: Node3D) -> Vector2:
	var pictures: Array = []
	for there in [true, false]:
		node.visible = there
		var shown := await _window_picture()
		if shown == null:
			return Vector2.ZERO
		var side := shown.get_height() / 2
		pictures.append(shown.get_region(Rect2i((shown.get_width() - side) / 2, (shown.get_height() - side) / 2, side, side)))
	node.visible = true
	var columns := {}
	var rows := {}
	for y in pictures[0].get_height():
		for x in pictures[0].get_width():
			var a: Color = pictures[0].get_pixel(x, y)
			var b: Color = pictures[1].get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.25:
				columns[x] = columns.get(x, 0) + 1
				rows[y] = rows.get(y, 0) + 1
	var size := Vector2.ZERO
	for axis in 2:
		var counts: Dictionary = [columns, rows][axis]
		var full: Array = counts.keys().filter(func(at: int) -> bool: return counts[at] >= 2)
		if not full.is_empty():
			size[axis] = full.max() - full.min() + 1
	return size


func _walk(seconds: float) -> void:
	g.player.auto_walk = Vector3.FORWARD
	await _frames(int(seconds * 60.0))
	g.player.auto_walk = Vector3.ZERO
	await _frames(2)


func _until_doors_rest(limit: float) -> void:
	for i in int(limit * 60.0):
		await g.get_tree().physics_frame
		var moving := false
		for d in g.level.doors:
			moving = moving or d.dist != d.target
		if not moving:
			return


## The timetable of coaches and ships, at New Sorpigal's dock on the first Monday with the
## Odyssey's board open: it sails to Mist on Tuesdays, Thursdays and Saturdays.  Shift+C
## lifts the days and lays them on again, the clock stands while the board is open, and
## scripts read the calendar.  Ends on Tuesday, a day later, with the passage on the board.
func _timetable() -> void:
	var h: Control = g.house
	var start: float = g.time
	_check("on Monday (%s) the Odyssey does not sail: the board says so in the game's words, and that line is not chosen" % g.date(),
		g.weekday() == 0 and _lines() == [h._texts.get("another_day", "Sorry, come back another day")]
		and not h.lines[0].act.is_valid() and (not h.available() or h.thing_at(h.lines[0].box.get_center()) == ""))
	g.set_interface_visible(true)
	await _snap("06_dock_another_day")
	g.set_interface_visible(false)
	var shift_c := _key(KEY_C)
	shift_c.shift_pressed = true
	g._unhandled_input(shift_c)
	_check("Shift+C on the board: coaches and ships leave every day, and the passage is listed at once (%s)" % [_lines()],
		g.any_day and h.visible and h.lines.size() == 1 and h.lines[0].act.is_valid())
	g._unhandled_input(shift_c)
	_check("Shift+C again: the timetable again", not g.any_day and h.lines.size() == 1 and not h.lines[0].act.is_valid())
	await _frames(30)
	_check("the clock stands while the board is open", g.time == start)
	g.set_clock(3.0 * g.DAY + 13.0 * 60.0 + 5.0)
	var ev: RefCounted = g.events
	_check("the calendar (%s): scripts compare its hour, day of the year, weekday and month for equality" % g.date(),
		g.date() == "Thursday 4 January 1165, 1:05 pm" and ev._test({"var": "Hour", "value": 13})
		and not ev._test({"var": "Hour", "value": 12}) and ev._test({"var": "DayOfYear", "value": 4})
		and not ev._test({"var": "DayOfYear", "value": 3}) and ev._test({"var": "DayOfWeek", "value": 3})
		and not ev._test({"var": "DayOfWeek", "value": 4}) and ev._test({"var": "Month", "value": 0})
		and not ev._test({"var": "Month", "value": 6}))
	g.set_clock(start)                  # the clock as it stood, and the party waits a day
	g.pass_time(g.DAY)
	h.refresh()
	_check("on Tuesday it sails (%s)" % [_lines()], g.weekday() == 1 and h.lines.size() == 1 and h.lines[0].act.is_valid())


## The lines on the open board, as text.
func _lines() -> Array:
	return g.house.lines.map(func(l): return l.text)


## Choose line `index` of the open board: with a click where the board has pictures.
func _take(index: int) -> void:
	if g.house.available():
		g.house.press(g.house.lines[index].box.get_center())
	else:
		g.house.lines[index].act.call()


## The party stands at game x, y (within a metre and a half) and faces `yaw` (0-2047).
func _arrived(x: float, y: float, yaw: int) -> bool:
	var p: Vector3 = g.player.global_position
	var facing := fposmod(g.player.rotation_degrees.y + 90.0, 360.0)
	var want := fposmod(yaw / 2048.0 * 360.0, 360.0)
	return Vector2(p.x * 100.0 - x, -p.z * 100.0 - y).length() < 150.0 \
		and absf(angle_difference(deg_to_rad(facing), deg_to_rad(want))) < 0.02


## Run an event that leads through a doorway, and say yes where the game asks first.
func _through(event: int) -> void:
	g.events.run(event)
	if g.house.asking():
		g.house.answer(true)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


## Opening hours (docs/FORMATS.md, "Opening hours"), with the crosshair on the town hall's
## door, event `hall`: a building lets the party in from its first hour to the end of the
## one before its closing hour, a tavern past midnight, a house without hours always.  A
## shut one says its hours in the status bar, and no time passes.  Shift+C, which lets coaches
## and ships leave every day, does not open their buildings.  Ends at 10:00, as the town
## hall opens, with the crosshair where it was.
func _opening_hours(hall: int) -> void:
	g.set_interface_visible(true)
	g.set_frame(true)
	g.set_clock(_clock("9:59"))
	g.last_message = ""
	if g.sounds != null:
		g.sounds.heard.clear()
	g.use()
	_check("at 9:59 the town hall is shut, and no time passes at its door (%s)" % g.time_of_day(),
		not g.house.visible and not g.player.frozen and g.time == _clock("9:59")
		and (g.sounds == null or g.sounds.heard.is_empty()))
	await _drawn(2)
	_check("the status bar gives its hours in the game's words (%s)" % g.last_message,
		g.last_message == "This place is open from 10am to 2pm"
		and (g.overlay == null or g.overlay.status == g.last_message))
	await _snap("00_shut")
	g.set_frame(false)
	g.set_interface_visible(false)
	var tavern := _event_entering(92)           # A Lonely Knight, 5 to 2
	var home := _event_entering(int(g.world.npcs["207"].house))     # Buford T. Allman's, which has no hours
	var dock := _event_entering(57)             # the Odyssey, 5 to 18
	var lets_in := {}
	for door in [["hall", hall, ["0:00", "10:00", "13:59", "14:00", "23:00"]],
			["tavern", tavern, ["1:59", "2:00", "4:59", "5:00", "12:00", "23:59", "0:00"]],
			["home", home, ["3:00", "12:00"]], ["dock", dock, ["4:59", "5:00", "17:59", "18:00"]]]:
		for at in door[2]:
			lets_in["%s %s" % [door[0], at]] = _lets_in(door[1], at)
	_check("the town hall opens at 10:00 and shuts at 14:00; a tavern is open past midnight, to 2:00; a house without hours is open at 3:00; the dock from 5:00 to 18:00 (%s)" % lets_in,
		tavern != 0 and home != 0 and dock != 0
		and lets_in == {"hall 0:00": false, "hall 10:00": true, "hall 13:59": true, "hall 14:00": false, "hall 23:00": false,
			"tavern 1:59": true, "tavern 2:00": false, "tavern 4:59": false, "tavern 5:00": true, "tavern 12:00": true,
			"tavern 23:59": true, "tavern 0:00": true, "home 3:00": true, "home 12:00": true,
			"dock 4:59": false, "dock 5:00": true, "dock 17:59": true, "dock 18:00": false})
	_lets_in(tavern, "3:00")
	_check("the tavern gives its hours over midnight (%s)" % g.last_message, g.last_message == "This place is open from 5am to 2am")
	g.any_day = true
	_check("with Shift+C the dock is shut at 18:00 all the same", not _lets_in(dock, "18:00"))
	g.any_day = false
	g.clear_message()
	g.set_clock(_clock("10:00"))


## Whether the building that event `event` leads into lets the party in at `at` ("9:59").
func _lets_in(event: int, at: String) -> bool:
	g.set_clock(_clock(at))
	g.events.run(event)
	var inside: bool = g.house.visible
	g.house.close(false)
	return inside


## The game's screen inside a building, in the town hall: the room's video in the frame's
## opening, the board over the right-hand panel, and the clerk's topics on it.
func _house_screen() -> void:
	var h: Control = g.house
	if not h.available():
		print("SKIP  the game's house screen: this build has no pictures for it")
		return
	_check("the room's video plays in the frame's opening, the world behind it is not drawn (%s, %d frames at %d a second)"
		% [h.room.video, h.room.frames, h.room.fps],
		h.room.visible and h.room.video == "citymid" and h.room.frames > 1 and not g._view.visible and g.framed
		and h.room.position.is_equal_approx((h.origin + h.VIEW.position * h.unit).floor())
		and absf(h.room.size.x - (h.VIEW.size.x + h.wide) * h.unit) <= 1.0)
	if h.room.has_still("citymid"):
		_check("with the upscaled textures the room is its wide, high resolution picture, as wide as the opening (%d + %d)"
			% [h.room.SIZE.x, h.room.wide], h.room.shows_still() and h.room.wide == h.wide)
		g.house.close(false)
		g.level.set_hd_textures(false)
		g.house.open(89)
		await _frames(3)
		var plain: bool = h.visible and not h.room.shows_still() and h.room.video == "citymid"
		g.set_interface_visible(true)
		await _snap("01_town_hall_original")
		g.set_interface_visible(false)
		g.house.close(false)
		g.level.set_hd_textures(true)
		g.house.open(89)
		await _frames(3)
		_check("with the game's own textures (T) it is the game's video alone, and back", plain and h.room.shows_still())
	else:
		print("SKIP  the wide room pictures: res://houses_hd has none for the town hall")
	var all: Array = h.people()
	_check("the two people there hang where the game hangs two portraits, nobody turned to yet (%s, %s)"
		% [all[0].name, all[-1].name],
		all.size() == 2 and all[1].npc == 291 and h.chosen == -1 and h.lines.is_empty()
		and ResourceLoader.exists(h.FACE_DIR + all[0].face + ".png") and ResourceLoader.exists(h.FACE_DIR + all[1].face + ".png")
		and h.thing_at(h.FACES[2][0] + Vector2.ONE) == "face:0" and h.thing_at(h.FACES[2][1] + h.FACE - Vector2.ONE) == "face:1"
		and h.thing_at(h.FACES[2][1] + h.FACE + Vector2.ONE) == "")
	h.press(h.FACES[2][1] + h.FACE / 2.0)
	if h.lines.size() != 2:
		_check("a click on the clerk's portrait turns to her (%d topics)" % h.lines.size(), false)
		return
	_check("a click on the clerk's portrait turns to her, and her topics stand in the game's list (%s / %s)"
		% [h.lines[0].text, h.lines[1].text],
		h.chosen == 1 and h.npc_id == 291
		and h.lines[0].box.position.y >= h.LINES.position.y and h.lines[1].box.end.y <= h.LINES.end.y
		and h.lines[1].box.position.y - h.lines[0].box.end.y <= 32.0 and h.lines[1].box.position.y > h.lines[0].box.end.y)
	# A click is taken where the board is drawn: with the right-hand panel on a wide screen.
	var at: Vector2 = h.origin + (h.EXIT.get_center() + Vector2(h.wide, 0.0)) * h.unit
	_check("the board has moved out with the right-hand panel (%d wider), and is clicked there" % h.wide,
		h.wide == g.overlay.wide and h.thing_at(h.screen_point(at)) == "exit"
		and h.thing_at(h.screen_point(h.origin + h.lines[0].box.get_center() * h.unit + Vector2(h.wide * h.unit, 0.0))) == "line:0"
		and h.thing_at(h.screen_point(h.origin + Vector2(200.0, 200.0) * h.unit)) == "")
	_check("the Exit button is named in the game's words (%s)" % h._texts.get("exit", ""), h._texts.get("exit", "") == "Exit Building")


## The book of the Town Portal spell on M: the game's map of the six towns, the town under
## the mouse named in the status bar, a click on one taking the party to the game's place
## for it.  Run in New Sorpigal; ends there, at the book's place for it.
func _town_portal() -> void:
	var b: Control = g.book
	_check("the build has the Town Portal book", b != null)
	if b == null:
		return
	var s: Node = g.sounds
	if s != null:
		s.heard.clear()
	g._unhandled_input(_key(KEY_M))
	var towns: Array = b.towns.map(func(t): return "%s %s" % [t.name, t.map])
	_check("M opens the book in the frame over a world that stands still, with the game's six towns (%s)" % ", ".join(towns),
		g.book_open() and g.framed and g._world.process_mode == Node.PROCESS_MODE_DISABLED
		and towns == ["New Sorpigal oute3", "Mist oute2", "Silver Cove outd1", "Free Haven outc2", "Blackshire outb2", "White Cap outc1"]
		and b.texts.title == "Town Portal" and (s == null or s.heard == [Sounds.BOOK_OPEN]))
	_check("the book is in the middle of the opening (%d wider), the world beside it" % b.wide,
		b.wide == g.overlay.wide and b.origin.x == g.overlay.origin.x + floorf(b.wide / 2.0 * b.unit)
		and g._view.visible == (b.wide > 0.0))
	var sorpigal: Rect2 = b.towns[0].box
	b.point(b.origin + sorpigal.get_center() * b.unit)
	await _drawn(2)
	_check("pointing at a town names it in the status bar, in the game's words (%s)" % g.overlay.status,
		g.overlay.status == "Town Portal to New Sorpigal" and b.hint() == g.overlay.status)
	_check("a town's box runs from x to x + w - 1, as the game's do (%d, %d, %d, %d)" % [
		sorpigal.position.x, sorpigal.position.y, sorpigal.size.x, sorpigal.size.y],
		sorpigal == Rect2(346, 280, 62, 31) and b.thing_at(sorpigal.position) == "town:0"
		and b.thing_at(sorpigal.end - Vector2.ONE) == "town:0" and b.thing_at(sorpigal.end) == "")
	b.point(b.origin + b.EXIT.get_center() * b.unit)
	await _drawn(2)
	_check("the Exit tab is named Exit", g.overlay.status == "Exit")
	b.point(b.origin + Vector2(60.0, 300.0) * b.unit)
	_check("nothing is named off the towns", b.hint() == "")
	g.set_interface_visible(true)
	await _snap("12_town_portal")
	g.set_interface_visible(false)
	var built := ", ".join(b.towns.filter(func(t): return g.world.maps.has(t.map)).map(func(t): return t.name))
	_check("every town in the book has its map in the build (%s)" % built,
		b.towns.all(func(t): return g.world.maps.has(t.map)))
	# Free Haven left out of a copy of the map list, for one click.
	var maps: Dictionary = g.world.maps
	g.world.maps = maps.duplicate()
	g.world.maps.erase("outc2")
	b.press(b.towns[3].box.get_center())
	g.world.maps = maps
	_check("a town whose map is not built says so, and the book stays open (%s)" % g.last_message,
		g.book_open() and g.level.map == "oute3" and g.last_message == "Free Haven is not part of this build.")
	# A click as the window hands it over, where the book is drawn.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = b.origin + b.towns[1].box.get_center() * b.unit
	if s != null:
		s.heard.clear()
	b._gui_input(click)
	var heard: Array = s.heard.duplicate() if s != null else []
	_check("a click on Mist closes the book with the game's sound", not g.book_open()
		and g._world.process_mode == Node.PROCESS_MODE_INHERIT and (s == null or heard == [Sounds.BOOK_CLOSE]))
	await _frames(120)
	var p: Vector3 = g.player.global_position
	var at := Vector2(p.x * 100.0, -p.z * 100.0)
	_check("and the party arrives in the Misty Islands at the game's place for Mist (%d, %d), facing it (%d°)" % [
		at.x, at.y, g.player.rotation_degrees.y], g.level.map == "oute2" and g.player.is_on_floor()
		and at.distance_to(Vector2(3489, -14582)) < 20.0 and absf(g.player.rotation_degrees.y + 90.0) < 0.5
		and not g.framed and g._view.visible)
	await _walk(1.0)
	g._unhandled_input(_key(KEY_M))
	if s != null:
		s.heard.clear()
	b.press(b.towns[1].box.get_center())
	heard = s.heard.duplicate() if s != null else []
	p = g.player.global_position
	_check("Mist from Mist moves the party back to the place, without a sound of its own (%s)" % str(heard),
		g.level.map == "oute2" and Vector2(p.x * 100.0, -p.z * 100.0).distance_to(Vector2(3489, -14582)) < 20.0
		and (s == null or heard == [Sounds.BOOK_CLOSE]))
	g._unhandled_input(_key(KEY_M))
	var opened: bool = g.book_open()
	g._unhandled_input(_key(KEY_ESCAPE))
	_check("Esc closes the book and the menu does not open", opened and not g.book_open() and not g.menu_open())
	g._unhandled_input(_key(KEY_M))
	b.press(b.EXIT.get_center())
	_check("so does the Exit tab", not g.book_open() and g.level.map == "oute2")
	var shifted := _key(KEY_M)
	shifted.shift_pressed = true
	g._unhandled_input(shifted)
	var listing: bool = g.maps_open() and not g.book_open()
	g._unhandled_input(shifted)
	_check("Shift+M lists the built maps instead, and closes the list again", listing and not g.maps_open())
	for n in [2, 3, 4, 5]:
		var t: Dictionary = b.towns[n]
		g._unhandled_input(_key(KEY_M))
		b.press(t.box.get_center())
		await _frames(120)
		p = g.player.global_position
		at = Vector2(p.x * 100.0, -p.z * 100.0)
		var facing := angle_difference(g.player.rotation.y, deg_to_rad(float(t.yaw) / 2048.0 * 360.0 - 90.0))
		_check("%s takes the party to %s, on the ground at the game's place for it (%d, %d), facing its way" % [
			t.name, t.map, at.x, at.y], g.level.map == t.map and g.player.is_on_floor()
			and at.distance_to(Vector2(t.x, t.y)) < 20.0 and absf(facing) < 0.01)
		await _snap("12_town_portal_%s" % t.map)
	g._unhandled_input(_key(KEY_M))
	b.press(b.towns[0].box.get_center())
	await _frames(120)
	p = g.player.global_position
	_check("New Sorpigal brings the party home, to the game's place for it",
		g.level.map == "oute3" and g.player.is_on_floor() and Vector2(p.x * 100.0, -p.z * 100.0).distance_to(Vector2(-9705, -6858)) < 20.0)


## Alt switches mouse look off: the free pointer then aims, as the game's does, and the
## crosshair goes.  Alt again, or a click into the view, switches it back on.  The key and
## the click go in through Godot's input, as a player's do, so nothing in the window may
## take them first.  Run aimed at the Goblinwatch entrance (event 101).
func _free_pointer() -> void:
	var centre: Vector2 = g.view_rect().get_center()
	var alt := _key(KEY_ALT)
	alt.keycode = KEY_ALT
	alt.alt_pressed = true
	await _tap(alt)
	var off: bool = not g.mouse_look and not g._cross.visible
	_check("Alt switches mouse look off, and the free pointer in the middle of the view finds the entrance as the crosshair did",
		off and g.target(centre) == 101 and g.target(g.view_rect().position + Vector2(4.0, 4.0)) != 101)
	_check("a pointer off the world aims at nothing", g.aim(Vector2(-10.0, -10.0)).is_empty() and g.target(Vector2(-10.0, -10.0)) == 0)
	await _tap(alt)
	_check("Alt again switches mouse look back on, with the crosshair", g.mouse_look and g._cross.visible and g.target() == 101)
	await _tap(alt)
	var map: String = g.level.map
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = centre
	click.global_position = centre
	await _tap(click)
	await _frames(10)
	_check("with mouse look off, a click into the view switches it back on, and uses nothing (the entrance under the pointer is not asked about)",
		g.mouse_look and g._cross.visible and not g.house.visible and g.level.map == map)


## Press and let go of a key or a mouse button through Godot's input, as a player does.
## Godot hands it on once a drawn frame, and several physics steps can pass without one.
func _tap(event: InputEvent) -> void:
	var down = event.duplicate()
	down.pressed = true
	Input.parse_input_event(down)
	await _frames(3)
	await _drawn(2)
	var up = event.duplicate()
	up.pressed = false
	if up is InputEventKey and up.physical_keycode == KEY_ALT:
		up.alt_pressed = false
	Input.parse_input_event(up)
	await _frames(3)
	await _drawn(2)


## The viewer's own keys need Shift; without it they leave everything as it was (but for C and
## T, which without Shift are the game's keys for the Spellbook and the Calendar, as M and R
## are the game's).
func _viewer_keys() -> void:
	var framed: bool = g.framed
	var textures: bool = g.Level.hd_textures
	var music: bool = g.music_on
	var texts: bool = g._texts.visible
	g.say("", 0.1)
	for code in [KEY_F, KEY_U, KEY_B, KEY_P, KEY_O, KEY_H, KEY_K, KEY_TAB]:
		g._unhandled_input(_key(code))
	_check("the viewer's keys without Shift do nothing", not g.player.flying and g.framed == framed and not g.any_day
		and g.Level.hd_textures == textures and g.music_on == music and not g.original_shape and g._texts.visible == texts and g.last_message == ""
		and g.team.learned < 0)
	g._unhandled_input(_viewer_key(KEY_F))
	var flew: bool = g.player.flying
	g._unhandled_input(_viewer_key(KEY_F))
	g._unhandled_input(_viewer_key(KEY_U))
	var unframed: bool = g.framed != framed
	g._unhandled_input(_viewer_key(KEY_U))
	g._unhandled_input(_viewer_key(KEY_TAB))
	_check("with Shift they work: F flies and lands, U switches the frame, Tab gives the date and the party's gold",
		flew and not g.player.flying and unframed and g.framed == framed and g.last_message.begins_with(g.date() + "\nGold"))
	g.clear_message()


## First event of the current map that walks into building `house`; 0 if there is none.
func _event_entering(house: int) -> int:
	for id in g.level.info.events:
		for o in g.level.info.events[id].ops:
			if o.op == "EnterHouse" and int(o.house) == house:
				return int(id)
	return 0


## First event of the current map that moves the party to `map`.
func _event_leading_to(map: String) -> int:
	for id in g.level.info.events:
		for o in g.level.info.events[id].ops:
			if o.op == "MoveToMap" and o.map == map:
				return int(id)
	return 0


## Free camera in front of the face that starts `event`.
func _aim_at_event(event: int, distance: float) -> void:
	var key := _face_with_event(event, g.player.global_position)
	if key == "":
		return
	# Not at the very middle: there the two triangles of a door meet, and a ray that runs along their
	# seam, within a millionth of a metre, now and then goes through between them.
	var c: Vector3 = g.level.face_now(key) + Vector3(0.02, 0.03, 0.02)
	_aim(c + g.level.face_normal(key) * distance + Vector3(0, 0.3, 0), c)
	await _frames(5)


func _board_with_event(event: int) -> Vector3:
	for b in g.level.info.billboards:
		if int(b.get("event", 0)) == event:
			return Vector3(b.pos[0], b.pos[1], b.pos[2])
	return Vector3.ZERO


## Face that starts `event` and can be clicked, preferring one turned towards `toward`.
func _face_with_event(event: int, toward: Vector3) -> String:
	var best := ""
	var best_score := -INF
	for key in g.level.faces:
		var rec: Dictionary = g.level.faces[key].rec
		if int(rec.get("event", 0)) != event:
			continue
		var to_me: Vector3 = toward - g.level.face_centre(key)
		var score: float = to_me.normalized().dot(g.level.face_normal(key)) - to_me.length() * 0.001
		if score > best_score:
			best_score = score
			best = key
	return best


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return g.level.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _floor(p: Vector3) -> Vector3:
	var hit := _ray(p + Vector3(0, 0.5, 0), p - Vector3(0, 20, 0))
	return hit.position if not hit.is_empty() else p


func _turn(eye: Vector3, at: Vector3) -> void:
	var d := (at - eye).normalized()
	g.player.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	g.player.camera.rotation = Vector3(asin(clampf(d.y, -1.0, 1.0)), 0, 0)


## Free camera at `eye`, looking at `at`.
func _aim(eye: Vector3, at: Vector3) -> void:
	g.player.set_flying(true)
	g.player.global_position = eye - Vector3(0, g.player.EYE, 0)
	_turn(eye, at)


## On foot at `feet`, looking at `at`.
func _stand(feet: Vector3, at: Vector3) -> void:
	g.player.set_flying(false)
	g.player.global_position = feet + Vector3(0, 0.05, 0)
	_turn(feet + Vector3(0, g.player.EYE, 0), at)


## Screenshots of the first few creatures, each from the most open side.
func _creatures(name: String, count: int) -> void:
	var shown := 0
	var seen := {}
	for c in g.level.population:
		var b: Dictionary = c[0]
		if seen.has(b.monster) or shown >= count:
			continue
		seen[b.monster] = true
		var p: Vector3 = c[1]
		var mid := p + Vector3(0, 0.9, 0)
		var best := Vector3.ZERO
		var room := 0.0
		for k in 8:
			var way := Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0))
			var hit := _ray(mid, mid + way * 5.0)
			var free: float = 5.0 if hit.is_empty() else mid.distance_to(hit.position)
			if free > room:
				room = free
				best = way
		_aim(mid + best * clampf(room - 0.4, 0.8, 4.0) + Vector3(0, 0.3, 0), p + Vector3(0, 0.6, 0))
		var who: RefCounted = g.level.herd.of(c)
		if who != null:
			g.level.herd.greet(who)     # as if it had been used: it stops and turns to the camera
		await _frames(70)      # time for it to turn
		await _snap("%s_%d_%s" % [name, shown, b.monster])
		shown += 1


## Creatures walk about by the game's rules and stay on the ground, they do not turn to
## the party by themselves, and one that is used stops and looks at whoever used it.
func _wandering() -> void:
	var herd: Node = g.level.herd
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	# Watch from above the biggest gathering, so that there are creatures near.
	var middle := Vector3.ZERO
	var most := 0
	for c in herd.all:
		var around := 0
		for o in herd.all:
			around += 1 if c.place.distance_squared_to(o.place) < 400.0 else 0
		if around > most:
			most = around
			middle = c.place
	_aim(middle + Vector3(0.0, 12.0, 0.0), middle + Vector3(1.0, 0.0, 0.0))
	await _drawn(30)
	var was := {}
	var far_off := {}
	for c in herd.all:
		was[c] = c.place
		# (one that was near a moment ago may still be finishing its walk)
		far_off[c] = c.place.distance_to(g.player.global_position) > herd.NEAR + 5.0 and c.state != herd.WALK
	var seen := 0
	var staring := 0
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 6000:
		await _drawn(20)
		for c in herd.all:
			var to: Vector3 = g.player.global_position - c.place
			if Vector2(to.x, to.z).length() < 30.0 and Vector2(to.x, to.z).length() > 1.0:
				seen += 1
				staring += 1 if absf(angle_difference(c.facing, atan2(to.x, to.z))) < 0.05 else 0
	var seconds := (Time.get_ticks_msec() - began) / 1000.0 + 0.5
	var moved := 0
	var near := 0
	var within := 0
	var too_fast := 0
	var far_moved := 0
	var astray := 0
	var afloat := 0
	for c in herd.all:
		var went: float = c.place.distance_to(was[c])
		moved += 1 if went > 0.3 else 0
		near += 1 if c.near else 0
		within += 1 if maxf(c.place.distance_to(g.player.global_position) - float(c.rec.radius), 0.0) < herd.NEAR else 0
		too_fast += 1 if went > float(c.rec.speed) * seconds else 0
		far_moved += 1 if went > 0.01 and far_off[c] else 0
		var from_home := Vector2(c.place.x - c.home.x, c.place.z - c.home.z).length()
		astray += 1 if from_home > float(c.rec.roam) * 1.25 + 1.0 else 0
		# In the water: on ground the sea covers, or on the ground of a square of water
		# (not on a quay or a bridge over one).
		var under := _ray(c.place + Vector3(0.0, 0.3, 0.0), c.place - Vector3(0.0, 0.5, 0.0))
		var wet: bool = c.place.y <= g.level.SEA + herd.SUNK \
			or (herd._wet(c.place) and not under.is_empty() and under.collider == g.level._terrain)
		afloat += 1 if went > 0.3 and not c.rec.fly and wet and not herd._wet(was[c]) and was[c].y > g.level.SEA + herd.SUNK else 0
	_check("creatures walk about (%d of %d moved in %.0f s)" % [moved, herd.all.size(), seconds], moved >= 5)
	_check("at any time the %d nearest within %.1f m do (%d of the %d within; %d further off set out)" % [
		herd.NEAR_MOST, herd.NEAR, near, within, far_moved], near == mini(herd.NEAR_MOST, within) and far_moved == 0)
	_check("nobody walks faster than its kind does (%d did)" % too_fast, too_fast == 0)
	_check("nobody strays beyond its range (%d did)" % astray, astray == 0)
	_check("nobody walks into the water (%d did)" % afloat, afloat == 0)
	_check("creatures do not turn to the party by themselves (%d of %d looks at creatures within 30 m met one facing it)" % [staring, seen],
		seen > 0 and staring * 4 < seen)
	_population("oute3, after they walked")
	for c in herd.all:      # one that is walking, from its side
		var side := Vector3(sin(c.facing + PI / 2.0), 0.0, cos(c.facing + PI / 2.0))
		var mid: Vector3 = c.place + Vector3(0.0, 0.8, 0.0)
		if c.state == herd.WALK and c.left > 1.0 and c.body == "walking" and _ray(mid + side * 3.5, mid).is_empty():
			_aim(mid + side * 3.5 + Vector3(0.0, 0.3, 0.0), mid)
			await _drawn(8)
			_aim(c.place + side * 3.5 + Vector3(0.0, 1.1, 0.0), c.place + Vector3(0.0, 0.8, 0.0))
			await _snap("00_creature_walking")
			break

	# The gesture a creature makes while it stands, for a model that has the clip.
	var gestures := false
	for c in herd.all:
		if c.clips.has("fidget") and c.place.distance_to(middle) < 60.0:
			gestures = true
			var began_it: bool = herd.fidget(c)
			var long: float = c.left
			await _drawn(3)
			var playing: bool = c.body == "fidget" and c.players["fidget"][0].is_playing()
			_aim(c.place + Vector3(sin(c.facing), 0.4, cos(c.facing)) * 3.0, c.place + Vector3(0.0, 0.8, 0.0))
			await _snap("00_creature_fidget")
			var until := Time.get_ticks_msec() + int(long * 1000.0) + 1500
			while c.state == herd.FIDGET and Time.get_ticks_msec() < until:
				await _drawn(5)
			await _drawn(3)
			_check("a standing creature makes its gesture (%s, %.2f s) and stands again" % [c.title, long],
				began_it and playing and long > 0.1 and c.state != herd.FIDGET and c.body != "fidget")
			break
	if not gestures:
		print("  no model here has a fidget clip, so the gesture is not checked")

	# A peaceful one is used: it is named, stops and looks; and goes back to its business.
	# (A hostile one would be attacked.)
	var who: RefCounted = null
	var eye := Vector3.ZERO
	var peaceful: Array = herd.all.filter(func(c) -> bool: return c.sprite == null and herd.hostility(c) == 0)
	peaceful.sort_custom(func(a, b) -> bool: return a.place.distance_to(middle) < b.place.distance_to(middle))
	for c in peaceful:
		# From a side (not its front, so that it has to turn), where nothing else is in the way.
		var aim: Vector3 = c.place + Vector3(0.0, 0.6, 0.0)
		for angle in [2.0, -2.0, 2.6, -2.6, 1.5, -1.5]:
			var side := Vector3(sin(c.facing + angle), 0.0, cos(c.facing + angle))
			eye = c.place + side * 2.5 + Vector3(0.0, 1.0, 0.0)
			if _ray(eye, aim).is_empty() and herd.aimed(eye, eye + (aim - eye) * 1.6) == c:
				who = c
				break
		if who != null:
			_aim(eye, aim)
			break
	_check("the crosshair finds a creature (%s)" % (who.title if who != null else "none could be looked at"),
		who != null and g.creature() == who)
	if who != null:
		g.use()
		_check("using it makes it stop for you", who.state == herd.ATTEND)
		await _drawn(60)
		var to: Vector3 = g.player.global_position - who.place
		_check("it turns to look at you, and is named as the game names it (\"%s\")" % g._hint.text,
			absf(angle_difference(who.facing, atan2(to.x, to.z))) < 0.1 and g._hint.text == "E: " + who.title)
		await _snap("00_creature_used")
		_aim(eye + Vector3(0.0, 30.0, 0.0), who.place)
		await _drawn(10)
		_check("it goes back to its own business when you leave", who.state != herd.ATTEND)
	g.player.set_flying(false)
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO
	await _frames(20)


## A creature without a model is the game's sprite, seen from the side it turns to the
## camera: the front when it faces the camera, then on in steps of 45 degrees to its back.
func _sides() -> void:
	var herd: Node = g.level.herd
	var who: RefCounted = null
	for c in herd.all:
		if c.sprite != null and (who == null or c.place.distance_to(g.player.global_position) < who.place.distance_to(g.player.global_position)):
			who = c
	if who == null:
		print("  %s: no creature is shown as a sprite, so the sides of one are not checked" % g.level.map)
		return
	_check("%s: a sprite creature has every side of it, standing and walking" % g.level.map,
		who.views.has("walk") and who.views.stand.size() == 8 and who.views.walk.size() == 8)
	Creatures.calm = true
	var ok := true
	var said := ""
	var eye: Vector3 = g.player.camera.global_position
	var to: Vector3 = eye - who.place
	for k in 8:
		who.heading = atan2(to.x, to.z) + k * TAU / 8.0
		await _drawn(3)
		ok = ok and who.side == k
		said += str(who.side)
	Creatures.calm = false
	_check("%s: it shows the side that is turned to the camera (%s, turning in eighths)" % [g.level.map, said], ok)
	_check("%s: its right and left flanks are one picture, mirrored" % g.level.map,
		who.views.stand[2][0] == who.views.stand[6][0] and who.views.stand[6][3] != who.views.stand[2][3])


## How many of each creature the current map holds.
func _kinds() -> Dictionary:
	var kinds := {}
	for c in g.level.population:
		var kind := String(c[0].monster).to_lower()
		kinds[kind] = int(kinds.get(kind, 0)) + 1
	return kinds


## The strength roll, many times over, against the table it is meant to follow.
func _odds() -> void:
	var ok := true
	for d in range(1, 5):
		var seen := [0, 0, 0]
		for k in 20000:
			seen[g.level.roll_tier(d)] += 1
		var want: Array = g.level.TIER_ODDS[d]
		ok = ok and absf(seen[0] / 200.0 - want[0]) < 1.5 and absf(seen[1] / 200.0 - want[1]) < 1.5
	_check("strength rolls follow the game's odds table", ok)


## The current map's creatures: as many as its table allows, and nobody hanging in the air.
func _population(label: String) -> void:
	var lv: Node = g.level
	_check("%s: its creatures have been put down" % label, lv.populated)
	var low: int = lv.info.actors.size()
	var high := low
	for sp in lv.info.spawns:
		var index := int(sp.index)
		var enc = lv.info.encounters.get(str(index if index <= 3 else (index - 4) % 3 + 1))
		if enc == null:
			continue
		low += int(enc.low) if index <= 3 else 1
		high += int(enc.high) if index <= 3 else 1
	var n: int = lv.population.size()
	_check("%s: %d creatures, its spawn points allow %d to %d" % [label, n, low, high], n >= low and n <= high)
	var hanging := 0
	var lost := 0
	var highest := 0.0
	for c in lv.population:
		var p: Vector3 = c[1]
		var under := _ray(p + Vector3(0, 0.35, 0), p - Vector3(0, 400, 0))
		if under.is_empty():
			lost += 1
		elif c[0].fly:
			highest = maxf(highest, p.y - under.position.y)
		elif p.y - under.position.y > 0.1:
			hanging += 1
			print("  hangs: %s at %s, %.2f m above what is under it" % [c[0].monster, p, p.y - under.position.y])
	_check("%s: every walking creature stands on something (%d hang in the air; highest flyer %.1f m up)" % [
		label, hanging, highest], hanging == 0)
	_check("%s: every creature has ground or floor under it (%d have none)" % [label, lost], lost == 0)
	var merged := 0
	for i in n:
		for j in range(i + 1, n):
			var a: Vector3 = lv.population[i][1]
			var b: Vector3 = lv.population[j][1]
			var reach := (float(lv.population[i][0].radius) + float(lv.population[j][0].radius)) * 0.5
			merged += 1 if absf(a.y - b.y) < 1.0 and Vector2(a.x - b.x, a.z - b.z).length() < reach else 0
	print("  %s: %d pairs of creatures still stand inside each other" % [label, merged])


## A screenshot of the biggest group of creatures on the map, from a little above.
func _crowd(name: String) -> void:
	var best := Vector3.ZERO
	var most := 0
	for c in g.level.population:
		var near := 0
		for o in g.level.population:
			near += 1 if c[1].distance_squared_to(o[1]) < 16.0 else 0
		if near > most:
			most = near
			best = c[1]
	var keep: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	_aim(best + Vector3(3.5, 2.6, 3.5), best + Vector3(0, 0.6, 0))
	await _frames(70)
	await _snap(name)
	g.player.set_flying(false)
	g.player.global_position = keep
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO
	await _frames(20)


func _frame_time(label: String) -> void:
	g.place(g.entry)
	await _frames(30)
	var t0 := Time.get_ticks_usec()
	for i in 240:
		await g.get_tree().process_frame
	print("frame time in %s: %.2f ms" % [label, (Time.get_ticks_usec() - t0) / 240000.0])
