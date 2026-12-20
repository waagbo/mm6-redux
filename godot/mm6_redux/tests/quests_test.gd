extends SceneTree
## Proves that the first quests a new party meets can be solved, by playing each one from
## New Game the way a player would (tests/party_bot.gd): walk to whoever gives the
## quest, take it, walk or travel to where the thing it asks for is, get it, come back
## and hand it in.  Each step checks what the game's scripts promise: the quest in the
## party's list, the item carried, the award, the gold, the quest gone when it is done.
##
##   Godot --headless --fixed-fps 60 --path godot/mm6_redux -s tests/quests_test.gd [-- <quest> ... seed=<n>]
##
## `--fixed-fps 60` lets the walks run as fast as the computer can go (a minute of
## walking takes a second or so) with the same physics steps as in play.  Name quest
## numbers after `--` to play only those.  Exits non-zero if any quest cannot be solved.

const Bot := preload("res://tests/party_bot.gd")
const Level := preload("res://level.gd")

var main: Node
var bot: RefCounted
var failed_checks := 0
var solved: Array = []
var unsolved: Array = []


func _initialize() -> void:
	# Creatures stand where they were put and leave the party alone, so a quest fails only
	# for what the quest needs.  The bot checks that they do (party_bot.gd creatures_stayed).
	Level.Creatures.calm = true
	# Which creatures a map rolls is chance; one seed for the whole run, printed, so a
	# failure can be played again exactly: `-- seed=<n>`.
	var dice := randi() % 1000000 + 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed=") and a.trim_prefix("seed=").is_valid_int():
			dice = int(a.trim_prefix("seed="))
	Level.dice = dice
	seed(dice)
	print("QUESTS seed %d (play this run again with: -- seed=%d)" % [dice, dice])
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()


func _run() -> void:
	await process_frame
	main.testing = true             # leaves the mouse alone
	# The test's navigation mesh is coarse beside the map's fine geometry, and Godot warns
	# about the edges it merges; the paths are only a guide, the walking itself is the test.
	ProjectSettings.set_setting("navigation/3d/warnings/navmesh_edge_merge_errors", false)
	main.set_music(false)
	if main.sounds != null:
		main.sounds.silent = true
	bot = Bot.new(main)
	create_timer(3600.0).timeout.connect(func() -> void:
		print("QUESTS timed out")
		quit(2))
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			only.append(int(a))
	var quests := [
		[81, "Show Sulman's letter to Andover Potbello", _quest_81],
		[82, "Bring Sulman's letter to Wilbur Humphrey", _quest_82],
		[83, "Find the Goblinwatch combination", _quest_83],
		[126, "Retrieve the candelabra from the Abandoned Temple", _quest_126],
		[139, "Rescue Angela from the Abandoned Temple", _quest_139],
	]
	for q in quests:
		if not only.is_empty() and not only.has(q[0]):
			continue
		print("\nquest %d: %s" % [q[0], q[1]])
		main.new_game()
		await bot.frames(30)
		bot.failure = ""
		bot.walked = 0.0
		bot.watched = 0
		var before := failed_checks
		var done: bool = await q[2].call()
		if done and failed_checks == before:
			solved.append(q[0])
			print("SOLVED quest %d (%.0f m on foot, %d creatures stayed where they were put)" % [
				q[0], bot.walked, bot.watched])
		else:
			unsolved.append(q[0])
			print("NOT SOLVED quest %d%s" % [q[0], (": " + bot.failure) if bot.failure != "" else ""])
	print("\nQUESTS %d of %d solvable%s" % [solved.size(), solved.size() + unsolved.size(),
		(", not: %s" % ", ".join(unsolved.map(func(n): return str(n)))) if not unsolved.is_empty() else ""])
	quit(1 if not unsolved.is_empty() else 0)


## One check.  Returns `ok` so a scenario can stop at the first step that fails.
func _check(what: String, ok: bool) -> bool:
	print("  ok    " if ok else "  FAIL  ", what)
	if not ok:
		failed_checks += 1
	return ok


func _quest(bit: int) -> bool:
	return main.qbits.has(bit)


func _gold() -> int:
	return int(main.party.get("Gold", 0))


# ---- steps more than one quest takes ------------------------------------------------------

## Walk into the building where `npc` is now (scripts move people) in the current map.
func _visit(npc: int) -> bool:
	var house := int(main.npc_house.get(npc, int(main.world.npcs[str(npc)].house)))
	return await bot.enter_house(house)


## Go into `npc`'s building, choose `topic`, come out again.
func _ask(npc: int, topic: int) -> bool:
	if not await _visit(npc):
		return false
	var ok: bool = bot.ask(npc, topic)
	await bot.leave_house()
	return ok


## The events of the current map that open the chest holding item `item`.
func _chest_with(item: int) -> Array:
	var chest := -1
	for k in main.level.info.chests.size():
		for it in main.level.info.chests[k]:
			if int(it.id) == item:
				chest = k
	var out: Array = []
	for id in main.level.info.events:
		for o in main.level.info.events[id].ops:
			if o.op == "OpenChest" and int(o.chest) == chest:
				out.append(int(id))
	return out


## Walk to the chest that holds `item` and open it.
func _open_chest_with(item: int, name: String) -> bool:
	var events := _chest_with(item)
	if not _check("%s lies in a chest of %s" % [name, main.level.info.title], not events.is_empty()):
		return false
	var keys: Array = []
	for e in events:
		keys.append_array(bot.faces_with(e))
	var key: String = await bot.reach_face(keys, "the chest with " + name)
	if key == "" or not await bot.use_face(key, "the chest with " + name):
		return false
	return _check("the party carries %s" % name, main.items.has(item))


## The first event of the current map that takes the party to `map`.
func _way_to(map: String) -> int:
	var ids: Array = main.level.info.events.keys()
	ids.sort_custom(func(a, b): return int(a) < int(b))
	for id in ids:
		for o in main.level.info.events[id].ops:
			if o.op == "MoveToMap" and str(o.map) == map and not bot.faces_with(int(id)).is_empty():
				return int(id)
	return 0


func _go_to(map: String) -> bool:
	var event := _way_to(map)
	if not _check("%s has a way into %s" % [main.level.info.title, main.world.maps.get(map, map)], event != 0):
		return false
	return await bot.go_through(event, map, "the way into %s" % main.world.maps.get(map, map))


# ---- the quests ------------------------------------------------------------------------------

## 81, "Show Sulman's letter to Andover Potbello in New Sorpigal": the party starts with the
## letter and the quest; Andover, at the A Lonely Knight inn, pays for seeing it.
func _quest_81() -> bool:
	if not (_check("a new party carries The Letter", main.items.has(505))
			and _check("a new party has quest 81 in its list", _quest(81))):
		return false
	var gold := _gold()
	if not await _ask(1, 1):
		return false
	return _check("Andover pays 1000 gold for seeing it (%+d)" % (_gold() - gold), _gold() == gold + 1000) \
		and _check("quest 81 is done", not _quest(81)) \
		and _check("quest 82 is given: take the letter to Wilbur Humphrey", _quest(82)) \
		and _check("the party keeps the letter", main.items.has(505))


## 82, "Bring Sulman's letter to Regent Wilbur Humphrey at Castle Ironfist": after 81, the
## coach from New Sorpigal's stables to Castle Ironfist, and the regent in his throne room.
func _quest_82() -> bool:
	if not await _quest_81():
		return false
	if not await bot.enter_house(48):
		return false
	if not await bot.sail("outd3"):
		return false
	var gold := _gold()
	if not await _ask(4, 9):
		return false
	return _check("Wilbur pays 5000 gold (%+d)" % (_gold() - gold), _gold() == gold + 5000) \
		and _check("he keeps the letter", not main.items.has(505)) \
		and _check("award 58: delivered the letter", main.awards.has(58)) \
		and _check("quest 82 is done", not _quest(82))


## 83, "Find the Combination to the vault door in Goblinwatch and return to the Town Hall":
## the clerk gives the quest and the key; the code is in a chest inside Goblinwatch.
func _quest_83() -> bool:
	if not await _ask(291, 3):
		return false
	if not (_check("quest 83 is given", _quest(83)) and _check("with the key to Goblinwatch", main.items.has(489))):
		return false
	if not await _go_to("d01"):
		return false
	if not await _open_chest_with(543, "the Goblinwatch Code"):
		return false
	if not await _go_to("oute3"):
		return false
	var gold := _gold()
	if not await _ask(291, 4):
		return false
	return _check("the town pays 2000 gold (%+d)" % (_gold() - gold), _gold() == gold + 2000) \
		and _check("award 53: solved the Goblinwatch combination", main.awards.has(53)) \
		and _check("quest 83 is done", not _quest(83))


## 126, "Retrieve the candelabra from the Abandoned Temple for Andover Potbello": Andover's
## second topic; the candelabra is in a chest in the temple.
func _quest_126() -> bool:
	if not await _ask(1, 296):
		return false
	if not _check("quest 126 is given", _quest(126)):
		return false
	if not await _go_to("d02"):
		return false
	if not await _open_chest_with(449, "the Candelabra"):
		return false
	if not await _go_to("oute3"):
		return false
	var gold := _gold()
	if not await _ask(1, 297):
		return false
	return _check("Andover pays 1000 gold (%+d)" % (_gold() - gold), _gold() == gold + 1000) \
		and _check("he takes the candelabra", not main.items.has(449)) \
		and _check("award 39: retrieved the candelabra", main.awards.has(39)) \
		and _check("quest 126 is done", not _quest(126))


## 139, "Rescue Angela from the Abandoned Temple and return her to Violet Dawson": Violet
## gives the quest; Angela joins the party when it finds her in the temple.
func _quest_139() -> bool:
	if not await _ask(154, 328):
		return false
	if not _check("quest 139 is given", _quest(139)):
		return false
	if not await _go_to("d02"):
		return false
	if not await bot.step_on(14, "the floor where Angela is"):
		return false
	await bot.frames(10)
	if not _check("Angela joins the party", int(main.party.get("NpcHired", 0)) == 195):
		return false
	if not await _go_to("oute3"):
		return false
	var gold := _gold()
	if not await _ask(154, 329):
		return false
	return _check("Violet pays 500 gold (%+d)" % (_gold() - gold), _gold() == gold + 500) \
		and _check("Angela goes home", int(main.party.get("NpcHired", 0)) != 195) \
		and _check("award 49: rescued Angela", main.awards.has(49)) \
		and _check("quest 139 is done", not _quest(139))
