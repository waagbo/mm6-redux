extends RefCounted
## Runs the scripts decoded from the game's .evt files: a map's own script, and the
## global script behind what people say inside buildings.  Only what the viewer can
## show is acted on; everything else is skipped and listed once in the log.

const Sounds := preload("res://sounds.gd")
## Variables whose change the game marks with its chime (the switches at 0x440834 for
## Set, 0x441303 for Add and 0x44212f for Subtract in MM6.exe).
const CHIMING := ["Sex", "Class", "HP", "SP", "Award", "Experience", "QBit", "PlayerBit", "Food", "FoodRandom",
	"MainCondition"]

const TIMERS := ["OnTimer", "OnRefillTimer"]    # a script's lines that start it by the clock (level.gd, _timer())

# ForPlayer's choice (0x43cf82): 0-3 a member, or one of these.
const CURRENT := 4          # the selected member
const ALL := 5
const RANDOM := 6           # one at random, again for each op

var game: Node
var _skipped := {}
var _message := ""          # text set by SetMessage, shown by SimpleMessage
var _who := CURRENT         # the members the ops of the script running act on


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


## `who` carries ForPlayer's choice over to the rest of a script that went on after a
## journey; a script that starts afresh acts on the selected member, or on one at random
## while nobody is selected (0x43c87c).  What a timer starts says its lines in passing
## (main.gd); the viewer's own words for what it does not do, a trap or damage, would come
## every few seconds and are left out.
func _run(ops: Array, quiet: bool, from: int, who := -1) -> void:
	_who = who if who >= 0 else (CURRENT if game.team.selected > 0 else RANDOM)
	var timed: bool = from < ops.size() and ops[from].op in TIMERS
	var i := from
	for guard in 2000:
		if i >= ops.size():
			return
		var o: Dictionary = ops[i]
		var jump := -1
		match o.op:
			"Exit":
				return
			"Hint", "MazeInfo", "OnTimer", "OnLoadMap", "OnRefillTimer":
				pass
			"ForPlayer":
				_who = int(o.who)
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
					if timed:
						game.say_in_passing(o.text)
					else:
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
				game.travel(o, _run.bind(ops, quiet, i + 1, _who))
				return
			"OpenChest":
				game.show_chest(int(o.chest))
			"GiveItem":
				if not quiet:
					game.tell("You find a random item (treasure level %d)." % int(o.strength))
			"CastSpell":
				if not quiet and not timed:
					game.tell("A trap goes off: %s." % o.get("name", "a spell"))
			"DamagePlayer":
				if not quiet and not timed:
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
			"CheckSkill":           # 0x43c94f
				if _chosen().any(func(n: int) -> bool: return game.team.skilled(n, int(o.skill), int(o.mastery), int(o.level))):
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
		"NpcHired":         # that person is with the party, whoever else is (0x440041)
			return game.with_party.has(value)
		# The calendar is tested for equality (MM6.exe 0x43fe40): the hour of the day, the
		# day of the year (1-336), the weekday (0 = Monday) and the month (0 = January).
		"Hour":
			return game.hour() == value
		"DayOfYear":
			return game.day_of_year() == value
		"DayOfWeek":
			return game.weekday() == value
		"Month":
			return (game.day() / 28) % 12 == value
	if v.begins_with("MapVar"):
		return int(game.level.vars.get(v, 0)) >= value
	# The midnights since the counter was set, or since the game began if it is not (0x44036c).
	if v.begins_with("DayCounter"):
		return game.day() - game.day(game.party.get(v, 0.0)) >= value
	var team: RefCounted = game.team
	if condition(v) >= 0:
		# Whether one of the members has it, whatever the value (0x440338 reads its time).
		return _chosen().any(func(n: int) -> bool: return team.has(n, condition(v)))
	if v == "MainCondition":
		# The worst's number is at least the value, or there is none (0x440346).
		return _chosen().any(func(n: int) -> bool: return team.worst(n) == team.GOOD or team.worst(n) >= value)
	if of_member(v):
		return _chosen().any(func(n: int) -> bool: return team.passes(n, v, value))
	return int(game.party.get(v, 0)) >= value


## The members (1-4) an op acts on, as ForPlayer chose them (the switches at 0x43d2aa and
## 0x43d083): one, all, the selected one, or one at random (rand() & 3), also for CURRENT
## while nobody is selected.  The game's Compare is true when one of them passes.
func _chosen() -> Array:
	var count: int = game.team.members.size()
	if _who == ALL:
		return range(1, count + 1)
	if _who == CURRENT and game.team.selected > 0:
		return [game.team.selected]
	if _who >= 0 and _who < count:
		return [_who + 1]
	return [randi() % count + 1]


## The number of the condition a script variable is (Condition0-Condition16), or -1: the
## variables 0x57-0x67 write member + 0x10c8 + 8 x the variable, condition n at + 0x1380 +
## 8 x n (0x440fc4).
static func condition(v: String) -> int:
	return int(v.substr(9)) if v.begins_with("Condition") and v.substr(9).is_valid_int() else -1


## True for the numbers of the member record that scripts change: a statistic, a resistance,
## the level and the armour class, each with its Bonus, and a skill.
static func recorded(v: String) -> bool:
	return v.ends_with("Bonus") or v.ends_with("Resistance") or v.begins_with("Base") or v.begins_with("Current") \
		or (v.begins_with("Skill") and v != "SkillPoints")


## True for the variables that are a member's own numbers, which party.gd reads and changes
## (passes(), change()).
static func of_member(v: String) -> bool:
	return recorded(v) or v in ["HP", "SP", "HasFullHP", "HasFullSP", "AC", "Age", "PlayerBit"]


## True for the variables the game chimes for: the ones listed, and every statistic,
## resistance, skill and condition of a character.
static func chimes(v: String) -> bool:
	return v in CHIMING or recorded(v) or v.begins_with("Condition")


## how: 0 = set, 1 = add, -1 = subtract.
func _write(o: Dictionary, value: int, how: int, quiet: bool) -> void:
	var v: String = o.var
	# Add GoldRandom / FoodRandom: 1 to `value` gold or food, added as Add Gold and Add Food
	# add it (MM6.exe 0x441423 and 0x441446: rand() % value + 1).
	if how > 0 and v in ["GoldRandom", "FoodRandom"] and value > 0:
		v = v.trim_suffix("Random")
		value = randi() % value + 1
	var label: String = o.get("name", "")
	if v == "MainCondition" and how < 0:
		return      # Subtract does nothing with it, silently (0x442a16)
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
		# Set and Add alike put this one person with the party (0x440869, 0x441346), Subtract takes
		# them away (0x442298); everybody else stays.
		"NpcHired":
			if how < 0:
				game.with_party.erase(value)
			else:
				game.with_party[value] = label
				if not quiet and label != "":
					game.tell("%s joins you." % label)
			return
	if v.begins_with("MapVar"):
		game.level.vars[v] = value if how == 0 else int(game.level.vars.get(v, 0)) + how * value
		return
	# A day counter keeps the clock's time, whatever the value, for Compare to count from (Set
	# 0x44108e, Add 0x441ec0); Subtract forgets it (0x4429c9).
	if v.begins_with("DayCounter"):
		game.party[v] = 0.0 if how < 0 else game.time
		return
	# A condition of the members ForPlayer chose, whatever the value: Set and Add give it at
	# the clock's time (0x440fc4, 0x441dc3), Subtract ends it (0x442965); Set and Add of
	# MainCondition end every condition (0x441025, 0x441e23).
	if condition(v) >= 0 or v == "MainCondition":
		for n in _chosen():
			if v == "MainCondition":
				game.team.cure(n)
			elif how < 0:
				game.team.end(n, condition(v))
			else:
				game.team.set_since(n, condition(v), game.time)
		return
	if of_member(v):
		for n in _chosen():
			game.team.change(n, v, how, value, game.time)
		return
	var before := int(game.party.get(v, 0))
	game.party[v] = value if how == 0 else maxi(before + how * value, 0) if v in ["Gold", "Food"] else before + how * value
	if quiet:
		return
	if v in ["Gold", "Food", "Experience"] and int(game.party[v]) != before:
		game.tell("%+d %s" % [int(game.party[v]) - before, v.to_lower()])
