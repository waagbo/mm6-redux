extends SceneTree
## Proves that the first quests a new party meets can be solved, by playing each one from
## New Game the way a player would (tests/party_bot.gd): walk to whoever gives the
## quest, take it, walk or travel to where the thing it asks for is, get it, come back
## and hand it in.  Each step checks what the game's scripts promise: the quest in the
## party's list, the item carried, the award, the gold, the quest gone when it is done.
## A quest that follows another starts from a party that has solved that one (_assume()).
##
##   Godot --headless --fixed-fps 60 --path godot/mm6_redux -s tests/quests_test.gd [-- <quest> ... seed=<n>]
##   Godot --headless --path godot/mm6_redux -s tests/quests_test.gd -- list
##
## `--fixed-fps 60` lets the walks run as fast as the computer can go (a minute of
## walking takes a few seconds) with the same physics steps as in play.  Name quest
## numbers after `--` to play only those.  Exits non-zero if any quest cannot be solved.
## `make quests` runs this through tools/quests.py, which shares the quests out among
## several of these processes and picks them by the maps they go through (`list` tells it
## the quests; each result is followed by a QUEST_RECORD line for it).
##
## Every quest given in New Sorpigal, Castle Ironfist, Mist and Bootleg Bay has a scenario,
## and so have some given further on; `_table()` lists them all.
## Those that cannot be solved yet are in BLOCKED: they are played as far as they go,
## and have to stop at the thing TODO.md says is missing.

const Bot := preload("res://tests/party_bot.gd")
const Level := preload("res://level.gd")

## Quests that cannot be solved yet, and what is in the way (TODO.md): a map or a feature
## the viewer lacks, a dungeon puzzle the bot cannot find its way through yet, or earlier
## quests that have no scenario yet.  The scenario has to stop there, with a failure that
## names it.  One that stops anywhere else is not solved (a step before the missing thing
## has broken); one that gets through fails the run too, so that it is taken off this list
## (and TODO.md moves it to the proven quests).
const BLOCKED := {
	88: "cannot be reached in d07",     # the bot: the outpost's stairs, whose steps come out as one climbs
	89: "cannot be reached in d07",     # it starts with 88; then the Mire of the Damned (outc3) and Longfang's lair
	112: "moved the party",     # the bot: Corlagon's Estate's teleport pads (events 69, 70) lie on its way
	96: "Oracle has no topic 77",       # she sends the party to Nicolai only after quests of her own (162 to 166)
}

## The food a party sets out with on every quest.
const FOOD := 1000

## A quest whose scenario plays another one first (`await _quest_88()`).  When that one
## was blocked in the same run, this one stops at the same place: it is reported blocked
## without being played again.
const AFTER := {89: 88}

## The building of the High Council, in Free Haven, and the quests that open its door to the Oracle.
const COUNCIL := 165
const COUNCIL_QUESTS := [86, 98, 110, 113, 116, 120, 200, 201]

var main: Node
var bot: RefCounted
var failed_checks := 0
var solved: Array = []
var unsolved: Array = []
var blocked: Array = []
var _outcome := {}      # quest -> [result, why, record] of those played in this process
var _maps := {}         # where the quest being played has been, for its QUEST_RECORD
var _houses := {}
var dice := 0                   # the seed of the run
var _unrested := 0              # the most days without a rest the party came to, in the quest being played
var _rest_closed: Array = []    # the date the Rest screen showed as it closed, each time, in the quest being played


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("list"):
		print("QUEST_LIST " + JSON.stringify({
			quests = _table().map(func(q): return {quest = q[0], name = q[1]}),
			after = AFTER, blocked = BLOCKED.keys()}))
		quit(0)
		return
	# Creatures stand where they were put and leave the party alone, so a quest fails only
	# for what the quest needs.  The bot checks that they do (party_bot.gd creatures_stayed).
	Level.Creatures.calm = true
	# Which creatures a map rolls is chance; one seed for the whole run, printed, so a
	# failure can be played again exactly: `-- seed=<n>`.
	dice = randi() % 1000000 + 1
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
	main.daylight_held = true          # its pictures show the world at every hour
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
	physics_frame.connect(_note_where)
	if main.rest != null:
		main.rest.visibility_changed.connect(func() -> void:
			if not main.rest.visible:
				_rest_closed.append(main.date()))
	for q in _table():
		if not only.is_empty() and not only.has(q[0]):
			continue
		print("\nquest %d: %s" % [q[0], q[1]])
		if await _behind_blocked(q[0]):
			continue
		main.house.close(false)     # a quest that failed in a building leaves its panel open
		if main.rest_open():        # ... or on the Rest screen
			main.rest.close()
		main.new_game()
		# Set-up, not a tactic: the party sets out with food enough that a rest never runs
		# short, rather than buying it on the way.
		main.party.Food = FOOD
		# The dice of an encounter and of the days without a rest, thrown again by the same seed.
		main.team.rng.seed = hash([dice, q[0]])
		if main.rest != null:
			main.rest.rng.seed = hash([dice, q[0]])
		await bot.frames(30)
		bot.begin()
		_maps.clear()
		_houses.clear()
		_rest_closed.clear()
		_unrested = 0
		var started := Time.get_ticks_msec()
		var before := failed_checks
		var done: bool = await q[2].call()
		_waited_on_rest_screen()
		_check("the party never went two days without a rest (%d)" % _unrested, _unrested < 2)
		var why: String = bot.failure
		var result := ""
		if done and failed_checks == before:
			if BLOCKED.has(q[0]):
				result = "UNBLOCKED"
				unsolved.append(q[0])
				print("UNBLOCKED quest %d: it can be solved now; take it off BLOCKED in tests/quests_test.gd and move it to the proven quests in TODO.md" % q[0])
			else:
				result = "SOLVED"
				solved.append(q[0])
				print("SOLVED quest %d (%.0f m on foot, %d creatures stayed where they were put)" % [
					q[0], bot.walked, bot.watched])
		elif BLOCKED.has(q[0]) and why.contains(BLOCKED[q[0]]) and failed_checks == before:
			result = "BLOCKED"
			blocked.append(q[0])
			print("BLOCKED quest %d, as TODO.md says: %s" % [q[0], why])
		else:
			result = "NOT SOLVED"
			unsolved.append(q[0])
			print("NOT SOLVED quest %d%s%s" % [q[0], (": " + why) if why != "" else "",
				(" (expected to stop at: %s)" % BLOCKED[q[0]]) if BLOCKED.has(q[0]) else ""])
		var record := {quest = q[0], result = result, ms = Time.get_ticks_msec() - started,
			maps = _sorted(_maps.keys()), houses = _sorted(_houses.keys())}
		_outcome[q[0]] = [result, why, record]
		print("QUEST_RECORD " + JSON.stringify(record))
	physics_frame.disconnect(_note_where)
	var numbers := func(list: Array) -> String: return ", ".join(list.map(func(n): return str(n)))
	print("\nQUESTS %d of %d solvable%s; %d blocked as TODO.md says%s" % [
		solved.size(), solved.size() + unsolved.size(),
		(", not: %s" % numbers.call(unsolved)) if not unsolved.is_empty() else "",
		blocked.size(), (" (%s)" % numbers.call(blocked)) if not blocked.is_empty() else ""])
	bot.release()
	quit(1 if not unsolved.is_empty() else 0)


## The quests, in the order a full run plays them: number, title, scenario.
func _table() -> Array:
	return [
		[81, "Show Sulman's letter to Andover Potbello", _quest_81],
		[82, "Bring Sulman's letter to Wilbur Humphrey", _quest_82],
		[83, "Find the Goblinwatch combination", _quest_83],
		[126, "Retrieve the candelabra from the Abandoned Temple", _quest_126],
		[139, "Rescue Angela from the Abandoned Temple", _quest_139],
		[128, "Retrieve Andrew Besper's harp from the Dragoons' Caverns", _quest_128],
		[138, "Rescue Sharry from the Shadow Guild Hideout", _quest_138],
		[84, "Get the Chime of Harmony from the Temple of Baa", _quest_84],
		[130, "Kill the Queen of the Spiders in the Abandoned Temple", _quest_130],
		# given in Castle Ironfist
		[86, "Find Lord Kilburn's Shield", _quest_86],
		[88, "Rescue a damsel in distress", _quest_88],
		[89, "Slay Longfang Witherhide", _quest_89],
		[90, "Entertain Nicolai", _quest_90],
		[95, "Find and return Prince Nicolai", _quest_95],
		[96, "Find the Third Eye", _quest_96],
		[200, "Find a cure for Slicker Silvertongue", _quest_200],
		[201, "Bring the letter of Silvertongue's treason to the High Council", _quest_201],
		# given in Mist
		[110, "Find the Hourglass of Time", _quest_110],
		[111, "Drink from the Fountain of Magic", _quest_111],
		[112, "Retrieve the Crystal of Terrax", _quest_112],
		[125, "Find evidence against the Silver Helms", _quest_125],
		# given in Bootleg Bay
		[134, "Destroy the crystal in the Temple of the Fist", _quest_134],
		# given in the Frozen Highlands
		[120, "End winter for Lord Stromgard", _quest_120],
		[98, "Capture the Prince of Thieves", _quest_98],
		# given in Silver Cove
		[116, "Fix the prices of the nine stables", _quest_116],
		# given in Free Haven
		[113, "Destroy the Devil's Outpost", _quest_113],
		# no quest of the game's list: the bit that the council quests set together
		[167, "Go through the council's door to the Oracle", _council_door],
	]


## Where the party is, every physics step: the maps and buildings of the quest being played.
func _note_where() -> void:
	if main.level != null:
		_maps[main.level.map] = true
	_unrested = maxi(_unrested, main.team.days_without_rest)
	if main.house.visible and main.house.house_id > 0:
		_houses[main.house.house_id] = true


## Every wait the bot made (party_bot.gd `waits`) was a player's wait: on the game's Rest
## screen, which showed the date waited to as it closed.
func _waited_on_rest_screen() -> void:
	for to in bot.waits:
		_check("the party waited on the Rest screen to %s (it closed at: %s)" % [to,
			"; ".join(_rest_closed) if not _rest_closed.is_empty() else "it did not open"], _rest_closed.has(to))


## A quest that plays a blocked one first (AFTER) stops where that one stopped: when it
## was played in this process, report this one from it instead of playing it again.
func _behind_blocked(q: int) -> bool:
	if not AFTER.has(q) or not _outcome.has(AFTER[q]) or _outcome[AFTER[q]][0] != "BLOCKED":
		return false
	var why: String = _outcome[AFTER[q]][1]
	var record: Dictionary = _outcome[AFTER[q]][2].duplicate()
	record.quest = q
	record.ms = 0
	if BLOCKED.has(q) and why.contains(BLOCKED[q]):
		record.result = "BLOCKED"
		blocked.append(q)
		print("BLOCKED quest %d, as TODO.md says: %s (not played again: it starts with quest %d, which stopped there)" % [q, why, AFTER[q]])
	else:
		record.result = "NOT SOLVED"
		unsolved.append(q)
		print("NOT SOLVED quest %d: it starts with quest %d, which stopped at: %s%s" % [q, AFTER[q], why,
			(" (expected to stop at: %s)" % BLOCKED[q]) if BLOCKED.has(q) else ""])
	_outcome[q] = [record.result, why, record]
	print("QUEST_RECORD " + JSON.stringify(record))
	await process_frame
	return true


static func _sorted(list: Array) -> Array:
	list.sort()
	return list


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


## Whether person `npc` is with the party.
func _along(npc: int) -> bool:
	return main.with_party.has(npc)


# ---- steps more than one quest takes ------------------------------------------------------

## What solving a quest leaves behind, for the quests that come after it: the dialogue
## events that give it and take it back, and in between the items the party fetches, the person
## who `joins` it, or the quest `bit` it earns.
## Only quests the run proves are here; a quest that builds on a blocked one plays it.
const SOLVED := {
	81: {give = [], fetch = [], back = [1]},            # a new party has the letter and the quest
	82: {give = [], fetch = [], back = [9]},            # 81 gives it; the party keeps the letter
	83: {give = [3], fetch = [[543, "Goblinwatch Code"]], back = [4]},
	86: {give = [10], fetch = [[499, "Lord Kilburn's Shield"]], back = [11]},
	90: {give = [18], fetch = [], back = [20]},         # 20: he slips away while the party rests
	98: {give = [32], fetch = [], joins = 17, back = [33]},     # the Prince of Thieves
	110: {give = [51], fetch = [[433, "Hourglass of Time"]], back = [52]},
	111: {give = [55], fetch = [], back = [58]},        # the fountain opens Albert's topic 58
	113: {give = [61], fetch = [[506, "Devil Plans"]], back = [62]},
	116: {give = [79], fetch = [], bit = 117, back = [80]},     # the nine keepers have agreed
	120: {give = [87, 96], fetch = [], back = [89]},    # 96: the Hermit ends the winter
	200: {give = [380, 101], fetch = [[502, "Letter from Zenofex"]], back = [102]},     # 102 gives 201; the party keeps the letter
	201: {give = [], fetch = [], back = [380]},         # Slicker leaves the council
}


## Start from a party that has solved quest `n` before: its dialogue events run as the
## people's own scripts run them, with what it fetches in the party's hands in between.
## The quest a scenario plays is walked and travelled through; the ones it builds on are
## played by their own scenarios and only taken as done here.
func _assume(n: int) -> bool:
	var given := _assume_fetched(n)
	for e in SOLVED[n].back:
		main.events.run_dialogue(e)
	main.clear_message()
	return _check("quest %d is taken as solved (its own scripts give it and take it back)" % n,
		given and not _quest(n))


## The first half of _assume(): the party has taken quest `n` and has what it asks for, but has not
## brought it back yet.  Whether the quest is in its list.
func _assume_fetched(n: int) -> bool:
	var q: Dictionary = SOLVED[n]
	for e in q.give:
		main.events.run_dialogue(e)
	for it in q.fetch:
		main.items[it[0]] = it[1]
	if q.has("joins"):
		main.with_party[q.joins] = main.world.npcs[str(q.joins)].name
	if q.has("bit"):
		main.qbits[q.bit] = ""
	main.clear_message()
	return _quest(n)


## The council quests as solved but for those in `open`, and before them the two that lead to the first.
func _assume_council(open: Array = []) -> bool:
	return ([81, 82] + COUNCIL_QUESTS).all(func(n: int) -> bool: return open.has(n) or _assume(n))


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


## Slay the creature of this map that carries `item`, and search its body, or pick the item up from
## where it fell if the creature is of a kind that leaves none (`body` false): the game's line calls
## the item `unidentified`, and names the gold the body gives if it gives any.
func _take_from_carrier(item: int, name: String, unidentified: String, body := true) -> bool:
	var who = bot.carrier(item)
	if not _check("somebody in %s carries %s" % [main.level.info.title, name], who != null):
		return false
	var gold := int(main.party.Gold)
	if not await bot.slay(who):
		return false
	if not _check("the %s leaves %s" % [who.rec.name, "its body" if body else "no body"], main.level.herd.all.has(who) == body):
		return false
	if not (await bot.search_body(who) if body else await bot.pick_up(item)):
		return false
	gold = int(main.party.Gold) - gold
	var line := "You found an item (%s)!" % unidentified if gold == 0 \
		else "You found %d gold and an item (%s)!" % [gold, unidentified]
	return _check("the party carries %s (%s)" % [name, main.last_message],
		main.items.has(item) and main.last_message == line)


## From New Sorpigal to Castle Ironfist by the coach at the stables, or back.
func _coach(to: String) -> bool:
	return await bot.enter_house(48 if to == "outd3" else 49) and await bot.sail(to)


## By a coach or a boat of the current map that has a route to `to`: walk in and go.
func _travel(to: String) -> bool:
	var houses := {}
	for id in main.level.info.events:
		for o in main.level.info.events[id].ops:
			if o.op == "EnterHouse":
				houses[int(o.house)] = true
	for h in houses:
		for r in main.world.houses.get(str(h), {}).get("routes", []):
			if str(r.get("map", "")) == to:
				return await bot.enter_house(h) and await bot.sail(to)
	return bot.fail("no coach or boat in %s goes to %s" % [main.level.map, to])


## From Castle Ironfist to Free Haven on foot, as a party first gets there: Royal Lines
## goes there only once the party has been there (quest bit 178, set when `outc2` loads,
## event 212).  The road over the bridge west of the castle leaves the map northwards, into
## Bootleg Bay; there the road west past the village leaves it over its west edge.
func _walk_to_free_haven() -> bool:
	return await bot.cross_edge("outd2", 6400.0) and await bot.cross_edge("outc2", -6000.0) \
		and _check("Free Haven is now one of the places Royal Lines goes (quest bit 178)", main.qbits.has(178))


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
	if not _assume(81):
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
	if not _check("Angela joins the party", _along(195)):
		return false
	if not await _go_to("oute3"):
		return false
	var gold := _gold()
	if not await _ask(154, 329):
		return false
	return _check("Violet pays 500 gold (%+d)" % (_gold() - gold), _gold() == gold + 500) \
		and _check("Angela goes home", not _along(195)) \
		and _check("award 49: rescued Angela", main.awards.has(49)) \
		and _check("quest 139 is done", not _quest(139))


## 128, "Retrieve the harp from the Dragoon's Caverns south of Castle Ironfist and return it
## to Andrew Besper in Castle Ironfist": Andrew, in his house there, gives the quest; the harp
## is in a chest of the caverns, whose doorway is on the same map.
func _quest_128() -> bool:
	if not await _coach("outd3"):
		return false
	if not await _ask(77, 303):
		return false
	if not _check("quest 128 is given", _quest(128)):
		return false
	if not await _go_to("d06"):
		return false
	if not await _open_chest_with(479, "the Harp"):
		return false
	if not await _go_to("outd3"):
		return false
	var gold := _gold()
	if not await _ask(77, 304):
		return false
	return _check("Andrew pays 5000 gold (%+d)" % (_gold() - gold), _gold() == gold + 5000) \
		and _check("he takes the harp", not main.items.has(479)) \
		and _check("award 40: retrieved Andrew's harp", main.awards.has(40)) \
		and _check("quest 128 is done", not _quest(128))


## 138, "Rescue Sharry from the Shadow Guild Hideout and return with her to Frank Fairchild in
## New Sorpigal": the mayor gives the quest at the town hall; Sharry joins the party where she
## is held in the hideout, whose doorway is on Castle Ironfist's map.
func _quest_138() -> bool:
	if not await _ask(3, 324):
		return false
	if not _check("quest 138 is given", _quest(138)):
		return false
	if not await _coach("outd3"):
		return false
	if not await _go_to("d03"):
		return false
	# She is held behind a locked door, whose key lies in a chest of the hideout.
	if not await _open_chest_with(560, "the Guild Key"):
		return false
	if not await bot.step_on(22, "the floor where Sharry is held"):
		return false
	await bot.frames(10)
	if not _check("Sharry joins the party", _along(193)):
		return false
	if not await _go_to("outd3"):
		return false
	if not await _coach("oute3"):
		return false
	var gold := _gold()
	if not await _ask(3, 325):
		return false
	return _check("Frank pays 2000 gold (%+d)" % (_gold() - gold), _gold() == gold + 2000) \
		and _check("Sharry goes home", not _along(193)) \
		and _check("award 48: rescued Sharry", main.awards.has(48)) \
		and _check("quest 138 is done", not _quest(138))


## 84, "Get the Chime of Harmony from the Temple of Baa and return to the New Sorpigal Town
## Hall": after 83 the clerk offers it; the chime is in a chest of the temple, whose doorway
## is on Castle Ironfist's map.
func _quest_84() -> bool:
	if not _assume(83):
		return false
	if not await _ask(291, 5):
		return false
	if not _check("quest 84 is given", _quest(84)):
		return false
	if not await _coach("outd3"):
		return false
	if not await _go_to("t1"):
		return false
	# The chime lies behind two locked doors, and their keys behind others: the Secret Door
	# Key at the end of the Store Room and Bathhouse keys, the statue giving the first; a
	# Treasure Room Key behind the second Bathhouse door, whose key lies in the room of four
	# doors, which open in the order of the seasons (the signs' riddle).
	if not await bot.go_and_use(32, "the statue"):
		return false
	if not _check("the statue gives the Store Room Key", main.items.has(556)):
		return false
	for k in [[561, "a Bathhouse Key"], [562, "a Store Room Key"], [558, "the Secret Door Key"]]:
		if not await _open_chest_with(k[0], k[1]):
			return false
	for e in [22, 19, 21, 20]:
		if not await bot.go_and_use(e, "door %d of the four" % e):
			return false
	await bot.doors_rest()
	if not _check("the four doors open", main.level.door(19).target > 0.0):
		return false
	for k in [[555, "a Bathhouse Key"], [563, "a Treasure Room Key"], [475, "the Chime of Harmony"]]:
		if not await _open_chest_with(k[0], k[1]):
			return false
	if not await _go_to("outd3"):
		return false
	if not await _coach("oute3"):
		return false
	var gold := _gold()
	if not await _ask(291, 6):
		return false
	return _check("the town pays 5000 gold (%+d)" % (_gold() - gold), _gold() == gold + 5000) \
		and _check("the clerk takes the chime", not main.items.has(475)) \
		and _check("award 54: returned with the Chime of Harmony", main.awards.has(54)) \
		and _check("quest 84 is done", not _quest(84))


## Use the thing or step on the floor that starts `event` in the current map.
func _use_or_step(event: int, what: String) -> bool:
	if not bot.floors_with(event).is_empty():
		return await bot.step_on(event, what)
	return await bot.go_and_use(event, what)


## 130, "Kill the Queen of the Spiders in the Abandoned Temple in New Sorpigal and return with
## her heart to Buford T. Allman": Buford gives the quest in his house; the Queen Spider in
## the temple carries the heart.
func _quest_130() -> bool:
	if not await _ask(207, 308):
		return false
	if not _check("quest 130 is given", _quest(130)):
		return false
	if not await _go_to("d02"):
		return false
	if not await _take_from_carrier(481, "the Spider Queen's Heart", "Heart"):
		return false
	if not await _go_to("oute3"):
		return false
	var gold := _gold()
	if not await _ask(207, 309):
		return false
	return _check("Buford pays 1000 gold (%+d)" % (_gold() - gold), _gold() == gold + 1000) \
		and _check("he takes the heart", not main.items.has(481)) \
		and _check("award 42: killed the Spider Queen", main.awards.has(42)) \
		and _check("quest 130 is done", not _quest(130))


# ---- given in Castle Ironfist --------------------------------------------------------------

## 86, "Find Lord Kilburn's Shield and return to Wilbur Humphrey in Castle Ironfist": the
## regent's first topic after the letter (82); the shield is in a chest of Blackshire,
## on foot to Free Haven and on by coach.
func _quest_86() -> bool:
	if not (_assume(81) and _assume(82) and await _coach("outd3")):
		return false
	if not await _ask(4, 10):
		return false
	if not _check("quest 86 is given", _quest(86)):
		return false
	if not (await _walk_to_free_haven() and await _travel("outb2")):
		return false
	if not await _open_chest_with(499, "Lord Kilburn's Shield"):
		return false
	if not (await _travel("outc2") and await _travel("outd3")):
		return false
	var gold := _gold()
	if not await _ask(4, 11):
		return false
	return _check("Wilbur pays 5000 gold (%+d)" % (_gold() - gold), _gold() == gold + 5000) \
		and _check("he takes the shield", not main.items.has(499)) \
		and _check("award 2: retrieved Lord Kilburn's Shield", main.awards.has(2)) \
		and _check("quest 86 is done", not _quest(86))


## 88, "Rescue a Damsel in Distress and return with her to Wilbur Humphrey": the regent's
## second topic; Melody Silver joins the party where the ruffians hold her in the Silver
## Helm Outpost on the Misty Islands (d07 event 56), by the Zephyr from Castle Ironfist.
func _quest_88() -> bool:
	if not await _coach("outd3"):
		return false
	if not await _ask(4, 13):
		return false
	if not _check("quest 88 is given", _quest(88)):
		return false
	if not (await _travel("oute2") and await _go_to("d07")):
		return false
	if not await _use_or_step(56, "where Melody Silver is held"):
		return false
	await bot.frames(10)
	if not _check("Melody joins the party", _along(11)):
		return false
	if not (await _go_to("oute2") and await _travel("outd3")):
		return false
	var gold := _gold()
	if not await _ask(4, 14):
		return false
	return _check("Wilbur pays 5000 gold (%+d)" % (_gold() - gold), _gold() == gold + 5000) \
		and _check("Melody goes home", not _along(11)) \
		and _check("award 8 or 9: promoted to (honorary) crusader", main.awards.has(8) or main.awards.has(9)) \
		and _check("quest 88 is done", not _quest(88))


## 89, "Slay Longfang Witherhide in his cave near Castle Darkmoor and return to Wilbur
## Humphrey": the regent's second topic after 88; Longfang's lair is reached from the Mire
## of the Damned, by coach through Free Haven, and he carries the Dragon Claw.
func _quest_89() -> bool:
	if not await _quest_88():
		return false
	if not await _ask(4, 15):
		return false
	if not _check("quest 89 is given", _quest(89)):
		return false
	if not (await _travel("outc2") and await _travel("outc3") and await _go_to("zddb01")):
		return false
	if not await _take_from_carrier(455, "the Dragon Claw", "Dragon Claw"):
		return false
	if not (await _go_to("outc3") and await _travel("outc2") and await _travel("outd3")):
		return false
	if not await _ask(4, 16):
		return false
	return _check("Wilbur takes the claw", not main.items.has(455)) \
		and _check("award 10 or 11: promoted to (honorary) hero", main.awards.has(10) or main.awards.has(11)) \
		and _check("quest 89 is done", not _quest(89))


## 90, "Entertain Nicolai": the prince asks to be taken out of the castle and joins the
## party; the quest ends when he slips away while the party rests (event 20, which no
## script starts: main.gd does, as the game's own code).
func _quest_90() -> bool:
	if not await _coach("outd3"):
		return false
	if not await _ask(13, 18):
		return false
	if not (_check("quest 90 is given", _quest(90)) and _check("Nicolai joins the party", _along(13))):
		return false
	if not await bot.rest():
		return false
	return _check("Nicolai is gone", not _along(13)) \
		and _check("quest 90 is done", not _quest(90)) \
		and _check("quest 95 is given: find him", _quest(95))


## 95, "Find and return Prince Nicolai to Castle Ironfist": after 90 he is at the Circus,
## which stands in Blackshire on days 84 to 111 of the year (outb2 event 30).  The party goes
## there by way of Free Haven, on foot as a party first gets there, and waits for the Circus to
## come; he comes along again, and the castle's gate takes him home (outd3 event 43).
func _quest_95() -> bool:
	if not (_assume(90) and _check("quest 95 is given: find him", _quest(95)) and await _coach("outd3")):
		return false
	if not (await _walk_to_free_haven() and await _travel("outb2")):
		return false
	if not (await bot.wait_for_season(84, 111) and await _ask(13, 21)):
		return false
	if not _check("Nicolai joins the party again", _along(13)):
		return false
	if not (await _travel("outc2") and await _travel("outd3")):
		return false
	if not await bot.go_and_use(43, "the castle's gate"):
		return false
	await bot.frames(10)
	if main.house.visible:
		await bot.leave_house()
	return _check("Nicolai goes home", not _along(13) and int(main.npc_house.get(13, 0)) == 154) \
		and _check("quest 95 is done", not _quest(95))


## 96, "Find the Third Eye and bring it to Prince Nicolai": he offers it once the Oracle
## beneath the High Council in Free Haven has told the party to free Archibald (event 77), which she
## does after her own quests, the four memory crystals and the Control Cube.  The panel at the way in
## turns the power on, and standing at the one before her door, the party opens it.  The eye is in the
## well of Castle Ironfist (event 231) and buys Tanir's Bell.
func _quest_96() -> bool:
	if not (_assume_council() and await _coach("outd3") and await _walk_to_free_haven()):
		return false
	if not await bot.go_on_from(COUNCIL, "oracle"):
		return false
	for e in [[14, "the panel of the power"], [6, "the floor before the panel of the door"], [1, "the panel of the door"]]:
		if not await _use_or_step(e[0], e[1]):
			return false
	await bot.doors_rest()
	if not await _ask(8, 77):
		return false
	if not (await _go_to("outc2") and await _travel("outd3")):
		return false
	if not await _ask(13, 26):
		return false
	if not _check("quest 96 is given", _quest(96)):
		return false
	if not await bot.go_and_use(231, "the well"):
		return false
	if not _check("the well gives the Third Eye", main.items.has(446)):
		return false
	if not await _ask(13, 27):
		return false
	return _check("Nicolai takes the eye", not main.items.has(446)) \
		and _check("and gives Tanir's Bell", main.items.has(461)) \
		and _check("quest 96 is done", not _quest(96))


## 200, "Find a cure for Slicker Silvertongue in the Superior Temple of Baa ... and return
## to Wilbur Humphrey": after the shield (86) Slicker, on the High Council in Free Haven,
## refuses the regent's order, and the regent sends the party to the temple beyond
## Kriegspire, where the Letter from Zenofex lies in a chest that
## opens for the keys of the High Cleric and the High Sorcerer.
func _quest_200() -> bool:
	# 86 taken as solved leaves Free Haven unvisited: the party walks there as in 86.
	if not (_assume(81) and _assume(82) and _assume(86) and await _coach("outd3")):
		return false
	if not (await _walk_to_free_haven() and await _ask(304, 380)):
		return false
	if not (await _travel("outd3") and await _ask(4, 101)):
		return false
	if not (_check("quest 200 is given", _quest(200)) and _check("with the Cloak of Baa", main.items.has(485))):
		return false
	if not (await _travel("outc2") and await _travel("outb1")):
		return false
	if not await _go_to("t7"):
		return false
	# All ways on from the entrance are doors that ask the selected member for Perception 4 or 8 (events
	# 1 to 5, 12 and 13).  A member has 1 at best, and in the viewer nothing but Shift+K gives more: it is
	# pressed here, and taken back on leaving, the one thing in these tests that the game does not have.
	var shut: Array = range(1, 22).filter(func(door: int) -> bool: return not bot.may_open(door))
	bot.learn()
	if not _check("the party may use only door 19 of the 21 as it is, and all of them with the Perception that Shift+K gives",
			shut == range(1, 19) + [20, 21] and range(1, 22).all(func(door: int) -> bool: return bot.may_open(door))):
		return false
	# The letter's chest (event 40) opens only for the keys that two of the priests carry.
	if not (await _take_from_carrier(567, "the High Cleric's Key", "Key")
			and await _take_from_carrier(492, "the High Sorcerer's Key", "Key")):
		return false
	if not await _open_chest_with(502, "the Letter from Zenofex"):
		return false
	if not _check("the chest takes both keys", not main.items.has(567) and not main.items.has(492)):
		return false
	if not await _go_to("outb1"):
		return false
	bot.forget()
	if not (await _travel("outc2") and await _travel("outd3")):
		return false
	if not await _ask(4, 102):
		return false
	return _check("quest 200 is done", not _quest(200)) \
		and _check("quest 201 is given: take the letter to the High Council", _quest(201))


## 201, "Bring the letter detailing Silvertongue's treason to the High Council in Free
## Haven": after 200, the letter shown to Slicker himself, who flees.
func _quest_201() -> bool:
	if not (_assume(81) and _assume(82) and _assume(86) and _assume(200)
			and _check("quest 201 is given, and the party has the letter", _quest(201) and main.items.has(502))):
		return false
	if not (await _coach("outd3") and await _walk_to_free_haven() and await _ask(304, 380)):
		return false
	if not (_check("the letter is taken", not main.items.has(502))
			and _check("award 32: exposed the traitor on the High Council", main.awards.has(32))
			and _check("quest 201 is done", not _quest(201))):
		return false
	if not await bot.enter_house(COUNCIL):
		return false
	var gone: bool = not main.house.residents().has(304)
	await bot.leave_house()
	return _check("Slicker Silvertongue is gone from the council", gone)


# ---- given in Mist ---------------------------------------------------------------------------

## 110, "Find and return the Hourglass of Time to Lord Albert Newton in Mist": one of the council
## quests.  The hourglass is in a chest of Gharik's Forge near New Sorpigal, down a lift behind the hall
## of levers and behind a door that takes the Key to Gharik's Laboratory, which is in a chest of the
## Silver Helm Outpost on the Misty Islands.
func _quest_110() -> bool:
	if not await _travel("oute2"):
		return false
	if not await _ask(5, 51):
		return false
	if not _check("quest 110 is given", _quest(110)):
		return false
	if not await _go_to("d07"):
		return false
	if not await _open_chest_with(487, "the Key to Gharik's Laboratory"):
		return false
	if not (await _go_to("oute2") and await _travel("outd3") and await _coach("oute3") and await _go_to("d18")):
		return false
	# The hall of levers, whose bridge is on the west side: down in its pit one lever moves the bridge to
	# the east for good and shuts the door at its south end, and another opens that door.  The tile there
	# leads back up, and over the bridge and through the door at its north end, open from the start, the
	# party gets to the lift.
	for e in [[8, "the lever of the bridge"], [40, "the lever of the door to the bridge"], [31, "the tile out of the pit"]]:
		if not await bot.go_and_use(e[0], e[1]):
			return false
	if not (await bot.ride(28, 15, "the lift") and await _open_chest_with(433, "the Hourglass of Time")):
		return false
	if not _check("the door to the laboratory has taken the key", not main.items.has(487) and main.level.door(30).target > 0.0):
		return false
	if not (await bot.ride(28, 15, "the lift") and await _go_to("oute3") and await _travel("oute2")):
		return false
	if not await _ask(5, 52):
		return false
	return _check("Albert takes the hourglass", not main.items.has(433)) \
		and _check("award 3: retrieved the Hourglass of Time", main.awards.has(3)) \
		and _check("quest 110 is done", not _quest(110))


## 111, "Drink from the Fountain of Magic and return to Lord Albert Newton in Mist": the
## fountain is in Bootleg Bay (outd2 event 220), where the Adventure sails from Mist; back
## by way of Castle Ironfist.
func _quest_111() -> bool:
	if not await _travel("oute2"):
		return false
	if not await _ask(5, 55):
		return false
	if not (_check("quest 111 is given", _quest(111)) and await _travel("outd2")):
		return false
	if not await bot.go_and_use(220, "the Fountain of Magic"):
		return false
	if not (await _travel("outd3") and await _travel("oute2")):
		return false
	if not await _ask(5, 58):
		return false
	return _check("award 12 or 13: promoted to (honorary) wizard", main.awards.has(12) or main.awards.has(13)) \
		and _check("quest 111 is done", not _quest(111))


## 112, "Retrieve the Crystal of Terrax and return to Lord Albert Newton in Mist": Albert's
## topic after 111; the crystal is in a chest of Corlagon's Estate, whose doorway is on
## Castle Ironfist's map.
func _quest_112() -> bool:
	if not (_assume(111) and await _travel("oute2")):
		return false
	if not await _ask(5, 59):
		return false
	if not _check("quest 112 is given", _quest(112)):
		return false
	if not (await _travel("outd3") and await _go_to("d11")):
		return false
	if not await _open_chest_with(457, "the Crystal of Terrax"):
		return false
	if not (await _go_to("outd3") and await _travel("oute2")):
		return false
	if not await _ask(5, 60):
		return false
	return _check("Albert takes the crystal", not main.items.has(457)) \
		and _check("award 14 or 15: promoted to (honorary) archmage", main.awards.has(14) or main.awards.has(15)) \
		and _check("quest 112 is done", not _quest(112))


## 125, "Storm the Silver Helm Outpost near Mist and return with evidence of their
## corruption to the Constable of Mist": Charles D'Sorpigal at the town hall; the Enemies
## List is in a chest of the outpost.
func _quest_125() -> bool:
	if not await _travel("oute2"):
		return false
	if not await _ask(37, 292):
		return false
	if not _check("quest 125 is given", _quest(125)):
		return false
	if not await _go_to("d07"):
		return false
	if not await _open_chest_with(503, "the Enemies List"):
		return false
	if not await _go_to("oute2"):
		return false
	var gold := _gold()
	if not await _ask(37, 293):
		return false
	return _check("Charles pays 3000 gold (%+d)" % (_gold() - gold), _gold() == gold + 3000) \
		and _check("he takes the list", not main.items.has(503)) \
		and _check("award 38: saved the Mayor of Mist", main.awards.has(38)) \
		and _check("quest 125 is done", not _quest(125))


# ---- given in Bootleg Bay --------------------------------------------------------------------

## 134, "Destroy the crystal in the Temple of the Fist and return to Winston Schezar in
## Bootleg Bay": Winston gives the quest in his house; the crystal is in the temple, whose
## doorway is on Bootleg Bay's map (t2 event 9).  The Zephyr sails there from Castle Ironfist.
func _quest_134() -> bool:
	if not (await _coach("outd3") and await _travel("outd2")):
		return false
	if not await _ask(290, 315):
		return false
	if not _check("quest 134 is given", _quest(134)):
		return false
	if not (await _go_to("t2") and await bot.go_and_use(9, "the evil crystal")):
		return false
	if not _check("the crystal is destroyed", _quest(21)):
		return false
	if not await _go_to("outd2"):
		return false
	var gold := _gold()
	if not await _ask(290, 316):
		return false
	return _check("Winston pays 3000 gold (%+d)" % (_gold() - gold), _gold() == gold + 3000) \
		and _check("award 45: destroyed the wicked crystal", main.awards.has(45)) \
		and _check("quest 134 is done", not _quest(134))


# ---- given in the Frozen Highlands -----------------------------------------------------------

## 120, "End winter for Lord Stromgard at Castle Stromgard, and return to him with the good
## news": one of the council quests.  By way of Free Haven, on foot as a party first gets
## there, and by coach to White Cap; Stromgard, in his castle east of the town, sends the
## party to a hermit on a mountaintop west of his lands.  The road west out of White Cap
## goes on over the edge into Kriegspire, where the hut stands on the ridge south of it, up a
## slope the party can climb.  The Hermit ends the winter, and the party walks back the way
## it came.
func _quest_120() -> bool:
	if not (await _coach("outd3") and await _walk_to_free_haven() and await _travel("outc1")):
		return false
	if not await _ask(15, 87):
		return false
	if not _check("quest 120 is given", _quest(120)):
		return false
	var topics: Array = main.topics_of(15).duplicate()
	if not await _ask(15, 88):
		return false
	if not _check("Stromgard has nothing new to say before the Hermit has been asked",
			main.topics_of(15) == topics and _quest(120) and not main.awards.has(7)):
		return false
	if not (await bot.cross_edge("outb1", 18900.0) and await _ask(19, 96)):
		return false
	if not (await bot.cross_edge("outc1", 18900.0) and await _ask(15, 89)):
		return false
	return _check("award 7: ended winter", main.awards.has(7)) \
		and _check("quest 120 is done", not _quest(120))


## 98, "Capture the Prince of Thieves and bring him to Lord Anthony Stone at Castle Stone": one
## of the council quests.  By way of Free Haven, on foot as a party first gets there, and by
## coach to White Cap; Stone, in his castle there, sends the party after the Prince, who lies in
## bed in the far west of the Free Haven Sewer.  A house in the south of the town leads down into
## it; he joins the party at his bed, and the coach takes them both back to Stone.
func _quest_98() -> bool:
	if not (await _coach("outd3") and await _walk_to_free_haven() and await _travel("outc1")):
		return false
	if not await _ask(16, 32):
		return false
	if not _check("quest 98 is given", _quest(98)):
		return false
	var gold := _gold()
	if not await _ask(16, 33):
		return false
	if not _check("Stone pays nothing before the Prince is caught", _gold() == gold and _quest(98) and not main.awards.has(5)):
		return false
	if not (await _travel("outc2") and await bot.go_on_from(290, "sewer")):
		return false
	if not await bot.go_and_use(8, "the bed of the Prince of Thieves"):
		return false
	if not _check("the Prince of Thieves joins the party", _along(17)):
		return false
	if not (await _go_to("outc2") and await _travel("outc1")):
		return false
	gold = _gold()
	if not await _ask(16, 33):
		return false
	return _check("Stone pays 10000 gold (%+d)" % (_gold() - gold), _gold() == gold + 10000) \
		and _check("he keeps the Prince", not _along(17)) \
		and _check("award 5: captured the Prince of Thieves", main.awards.has(5)) \
		and _check("quest 98 is done", not _quest(98))


# ---- given in Silver Cove --------------------------------------------------------------------

## 116, "Fix the prices of all 9 stables in the Kingdom and return to Lady Fleise in Silver Cove":
## one of the council quests.  By way of Free Haven, on foot as a party first gets there, and by
## coach to Silver Cove, where Lady Fleise sends the party to the keepers of the nine stables.
## Round by the coaches of Free Haven, most of which stop where the next keeper is; from
## Kriegspire on foot over the southern edge to Blackshire, and home from New Sorpigal with two
## ships, by way of Mist.  She pays by the days that took: 25000 gold up to 30 midnights, then 5000.
func _quest_116() -> bool:
	if not (await _coach("outd3") and await _walk_to_free_haven() and await _travel("outd1")):
		return false
	if not await _ask(14, 79):
		return false
	if not _check("quest 116 is given", _quest(116)):
		return false
	var day := floori(main.time / main.DAY)
	var gold := _gold()
	if not await _ask(14, 80):
		return false
	if not _check("Lady Fleise pays nothing before the nine keepers have agreed",
			_gold() == gold and _quest(116) and not main.awards.has(6)):
		return false
	# Silver Cove, Free Haven's two and Darkmoor, White Cap, Kriegspire.
	for stop in [[53, "outc2"], [51, "outc3"], [52, "outc2"], [50, "outc1"], [54, "outc2"]]:
		if not (await _fix_prices(stop[0]) and await bot.sail(stop[1])):
			return false
	if not (await _travel("outb1") and await _fix_prices(55)):
		return false
	await bot.leave_house()
	# Blackshire, Castle Ironfist and New Sorpigal.
	if not (await bot.cross_edge("outb2", 5600.0) and await _fix_prices(56) and await bot.sail("outc2")):
		return false
	if not (await _travel("outd3") and await _fix_prices(49) and await bot.sail("oute3") and await _fix_prices(48)):
		return false
	await bot.leave_house()
	if not (await _travel("oute2") and await _travel("outd1")):
		return false
	gold = _gold()
	if not await _ask(14, 80):
		return false
	var nights := floori(main.time / main.DAY) - day
	var due := 25000 if nights <= 30 else 5000
	return _check("Lady Fleise pays %d gold after %d midnights (%+d)" % [due, nights, _gold() - gold], _gold() == gold + due) \
		and _check("award 6: fixed the stable prices", main.awards.has(6)) \
		and _check("quest 116 is done", not _quest(116))


## Into stable `house` of this map, and choose its keeper's topic of the prices: the keeper agrees,
## no longer has the topic, and the party stays at the board with its coaches.
func _fix_prices(house: int) -> bool:
	if not (await bot.enter_house(house) and bot.choose_line(main.world.topics["99"])):
		return false
	return _check("the keeper of %s has agreed" % main.world.houses[str(house)].name,
		main.house.visible and main.house.text() != "" and bot.line_of(main.world.topics["99"]) < 0)


# ---- given in Free Haven ---------------------------------------------------------------------

## 113, "Destroy the Devil's Outpost and return to Lord Osric Temper at Castle Temper": one of the
## council quests.  By way of Free Haven, on foot as a party first gets there; Temper, in his castle
## there, sends the party to the devils' post in Kriegspire, a coach ride away.  One of the devils in
## it carries their plans, which lie on the ground once it is dead; Temper asks for nothing else.
func _quest_113() -> bool:
	if not (await _coach("outd3") and await _walk_to_free_haven()):
		return false
	if not await _ask(6, 61):
		return false
	if not _check("quest 113 is given", _quest(113)):
		return false
	if not await _ask(6, 62):
		return false
	if not _check("Temper still waits before the party has the plans", _quest(113) and not main.awards.has(4)):
		return false
	if not (await _travel("outb1") and await _go_to("zdwj02")):
		return false
	if not await _take_from_carrier(506, "the Devil Plans", "Message Scroll", false):
		return false
	if not _check("the find is noted for the seer (quest bit 184)", _quest(184)):
		return false
	if not (await _go_to("outb1") and await _travel("outc2")):
		return false
	if not await _ask(6, 62):
		return false
	return _check("Temper takes the plans", not main.items.has(506) and not _quest(184)) \
		and _check("award 4: destroyed the Devil's Post", main.awards.has(4)) \
		and _check("quest 113 is done", not _quest(113))


# ---- the council's door ----------------------------------------------------------------------

## The way to the Oracle, by quest bit 167: a door in the High Council that shows once the party has
## done the eight council quests.  Seven are taken as solved, and for the last (113) the party has the
## plans: with Slicker Silvertongue gone, only the bit still keeps the door away.  Temper, in his castle
## in the same town, takes the plans, and the way is there.
func _council_door() -> bool:
	if not (_assume_council([113]) and _check("of quest 113 only the plans are left to hand in", _assume_fetched(113))):
		return false
	if not (await _coach("outd3") and await _walk_to_free_haven() and await bot.enter_house(COUNCIL)):
		return false
	var there: Array = main.house.people().map(func(p: Dictionary) -> String: return p.kind)
	await bot.leave_house()
	if not _check("before that the High Council has five councillors and shows no way on (%s)" % [there],
			there == ["npc", "npc", "npc", "npc", "npc"] and not _quest(167)):
		return false
	if not await _ask(6, 62):
		return false
	if not _check("award 4 is the last of the seven, and sets quest bit 167",
			[2, 3, 4, 5, 6, 7, 32].all(func(award: int) -> bool: return main.awards.has(award)) and _quest(167)):
		return false
	return await bot.go_on_from(COUNCIL, "oracle") \
		and _check("the party stands in the Oracle of Enroth", main.level.map == "oracle" and main.player.is_on_floor())
