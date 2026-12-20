extends RefCounted
## Runs the scripts decoded from the game's .evt files: a map's own script, and the
## global script behind what people say inside buildings.  Only what the viewer can
## show is acted on; everything else is skipped and listed once in the log.

const Sounds := preload("res://sounds.gd")
## Variables whose change the game marks with its chime (the switches at 0x440834 for
## Set, 0x441303 for Add and 0x44212f for Subtract in MM6.exe).
const CHIMING := ["Sex", "Class", "HP", "SP", "Award", "Experience", "QBit", "PlayerBit", "Food", "FoodRandom",
	"MainCondition"]

var game: Node
var _skipped := {}
var _message := ""          # text set by SetMessage, shown by SimpleMessage


func _init(g: Node) -> void:
	game = g


## Run event `id` of the current map, starting at op index `from`.
func run(id: int, quiet := false, from := 0) -> void:
	var ev = game.level.info.events.get(str(id))
	if ev != null:
		_run(ev.ops, quiet, from)


## Run event `id` of the dialogue script (a topic chosen inside a building).
func run_dialogue(id: int) -> void:
	var ev = game.world.dialogue.get(str(id))
	if ev != null:
		_run(ev.ops, false, 0)


func _run(ops: Array, quiet: bool, from: int) -> void:
	var i := from
	for guard in 2000:
		if i >= ops.size():
			return
		var o: Dictionary = ops[i]
		var jump := -1
		match o.op:
			"Exit":
				return
			"Hint", "MazeInfo", "ForPlayer", "OnTimer", "OnLoadMap", "OnRefillTimer":
				pass
			"FaceExpression":       # a portrait's face for a moment: the frame's portraits do not change
				pass
			"SetDoorState":
				game.level.door_set(int(o.door), int(o.state))
			"SetTexture":
				game.level.set_texture(str(int(o.facet)), o.texture)
			"SetTextureOutdoors":
				game.level.set_texture(o.face, o.texture)
			"SetFacetBit":
				game.level.set_facet_bit(str(int(o.facet)), int(o.bit), int(o.on) != 0)
			"SetSprite":
				game.level.set_sprite(int(o.decoration), int(o.visible) != 0, o.sprite)
			"SetLight":
				game.level.set_light(int(o.light), int(o.on) != 0)
			"PlaySound":
				if not quiet and game.sounds != null:
					game.sounds.script_sound(int(o.sound), int(o.x), int(o.y))
			"StatusText":
				if not quiet and o.get("text", "") != "":
					game.tell(o.text)
			"SetMessage":
				_message = o.get("text", "")
				if not quiet and game.house.visible:
					game.tell(_message)
			"SimpleMessage":
				if not quiet and _message != "":
					game.tell(_message)
			"EnterHouse":
				if not quiet:
					game.house.open(int(o.house))
			"MoveToMap":      # the rest of the script runs once the party has gone through
				game.travel(o, _run.bind(ops, quiet, i + 1))
				return
			"OpenChest":
				game.show_chest(int(o.chest))
			"GiveItem":
				if not quiet:
					game.tell("You find a random item (treasure level %d)." % int(o.strength))
			"CastSpell":
				if not quiet:
					game.tell("A trap goes off: %s." % o.get("name", "a spell"))
			"DamagePlayer":
				if not quiet:
					game.tell("You take %d damage." % int(o.amount))
			"SummonMonsters":
				game.level.summon(o)
			"SpeakNPC":
				if not quiet:
					game.tell("%s speaks to you." % o.get("name", "Someone"))
			"SetNPCTopic":
				game.set_topic(int(o.npc), int(o.index), int(o.target))
			"MoveNPC":
				game.npc_house[int(o.npc)] = int(o.house)
			"GoTo":
				jump = int(o.jump)
			"RandomGoTo":
				var choices: Array = []
				for k in ["a", "b", "c", "d", "e", "f"]:
					if int(o[k]) != 0:
						choices.append(int(o[k]))
				if not choices.is_empty():
					jump = choices.pick_random()
			"Compare":
				if _test(o):
					jump = int(o.jump)
			"Set":
				_write(o, int(o.value), 0, quiet)
			"Add":
				_write(o, int(o.value), 1, quiet)
			"Subtract":
				_write(o, int(o.value), -1, quiet)
			_:
				if not _skipped.has(o.op):
					_skipped[o.op] = true
					print("script op not acted on: ", o.op)
		if jump < 0:
			i += 1
			continue
		i = ops.size()
		for k in ops.size():
			if int(ops[k].step) >= jump:
				i = k
				break


func _test(o: Dictionary) -> bool:
	var v: String = o.var
	var value := int(o.value)
	match v:
		"QBit":
			return game.qbits.has(value)
		"Item":
			return game.items.has(value)
		"Award":
			return game.awards.has(value)
		# The calendar is tested for equality (MM6.exe 0x43fe40): the hour of the day, the
		# day of the year (1-336), the weekday (0 = Monday) and the month (0 = January).
		"Hour":
			return game.hour() == value
		"DayOfYear":
			return game.day() % 336 + 1 == value
		"DayOfWeek":
			return game.weekday() == value
		"Month":
			return (game.day() / 28) % 12 == value
	if v.begins_with("MapVar"):
		return int(game.level.vars.get(v, 0)) >= value
	return int(game.party.get(v, 0)) >= value


## True for the variables the game chimes for: the ones listed, and every statistic,
## resistance, skill and condition of a character.
static func chimes(v: String) -> bool:
	return v in CHIMING or v.ends_with("Bonus") or v.ends_with("Resistance") or v.begins_with("Base") \
		or v.begins_with("Current") or v.begins_with("Condition") or (v.begins_with("Skill") and v != "SkillPoints")


## how: 0 = set, 1 = add, -1 = subtract.
func _write(o: Dictionary, value: int, how: int, quiet: bool) -> void:
	var v: String = o.var
	# Add GoldRandom / FoodRandom: 1 to `value` gold or food, added as Add Gold and Add Food
	# add it (MM6.exe 0x441423 and 0x441446: rand() % value + 1).
	if how > 0 and v in ["GoldRandom", "FoodRandom"] and value > 0:
		v = v.trim_suffix("Random")
		value = randi() % value + 1
	var label: String = o.get("name", "")
	if not quiet:
		if chimes(v):
			game.sound(Sounds.QUEST)
		elif how > 0 and v in ["Gold", "GoldRandom"]:      # only gold that is found jingles
			game.sound(Sounds.GOLD)
	match v:
		"QBit":
			if how < 0:
				game.qbits.erase(value)
			elif not game.qbits.has(value):
				game.qbits[value] = label
				if not quiet and label != "":
					game.tell("New quest: " + label)
			return
		"Item":
			if how < 0:
				if game.items.has(value) and not quiet:
					game.tell("You hand over: %s." % game.items[value])
				game.items.erase(value)
			else:
				game.items[value] = label if label != "" else "item %d" % value
				if not quiet:
					game.tell("You receive: %s." % game.items[value])
			return
		"Award":
			if how < 0:
				game.awards.erase(value)
			elif not game.awards.has(value):
				game.awards[value] = label
				if not quiet and label != "":
					game.tell("Award: " + label)
			return
	if v.begins_with("MapVar"):
		game.level.vars[v] = value if how == 0 else int(game.level.vars.get(v, 0)) + how * value
		return
	var before := int(game.party.get(v, 0))
	game.party[v] = value if how == 0 else maxi(before + how * value, 0) if v in ["Gold", "Food"] else before + how * value
	if quiet:
		return
	if v in ["Gold", "Food", "Experience"] and int(game.party[v]) != before:
		game.tell("%+d %s" % [int(game.party[v]) - before, v.to_lower()])
	elif v == "NpcHired" and label != "":
		game.tell("%s joins you." % label)
