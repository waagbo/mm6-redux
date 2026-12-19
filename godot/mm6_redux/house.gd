extends Control
## What you see after walking into a building: who is there, what they will talk about,
## and - at docks and stables - where you can travel.  The names, the topics and every
## line of speech come from the game's tables and its dialogue script.

const Sounds := preload("res://sounds.gd")
const NO_SERVICE := {
	"Weapon Shop": "Buying and selling", "Armor Shop": "Buying and selling", "Magic Shop": "Buying and selling",
	"General Store": "Buying and selling", "Temple": "Healing and donating", "Training": "Training",
	"Tavern": "Renting a room and buying food", "Bank": "Banking", "Town Hall": "Paying fines and bounties",
}

var game: Node
var house_id := 0
var npc_id := 0

var _title: Label
var _sub: Label
var _text: Label
var _buttons: VBoxContainer


func setup(g: Node) -> void:
	game = g
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 560)
	centre.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	column.add_child(_title)
	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 17)
	_sub.modulate = Color(1, 1, 1, 0.7)
	column.add_child(_sub)
	column.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(row)
	_buttons = VBoxContainer.new()
	_buttons.custom_minimum_size = Vector2(300, 0)
	_buttons.add_theme_constant_override("separation", 8)
	row.add_child(_buttons)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("font_size", 19)
	row.add_child(_text)


func open(id: int) -> void:
	if not game.world.houses.has(str(id)):
		return
	house_id = id
	npc_id = 0
	_text.text = ""
	visible = true
	game.clear_message()
	game.player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.sound(Sounds.ENTER)
	_refresh()


## Not part of the game: a list of the maps that are built, to jump between them.
func open_maps() -> void:
	house_id = -1
	npc_id = 0
	_text.text = "A shortcut of this viewer, not of the game: go straight to the start of any map that has been built."
	visible = true
	game.player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()


## `by_door`: out the way one came in, with the game's sound of the door falling shut.
func close(by_door := true) -> void:
	if not visible:
		return
	if by_door and house_id >= 0:
		game.sound(Sounds.DOOR_CLOSE)
	visible = false
	game.player.frozen = false
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## NPC numbers of the people in the open building, after any moves made by the script.
func residents() -> Array:
	var out: Array = []
	if house_id < 0:
		return out
	for id in game.world.npcs:
		if game.npc_house.get(int(id), int(game.world.npcs[id].house)) == house_id:
			out.append(int(id))
	out.sort()
	return out


func talk(npc: int) -> void:
	npc_id = npc
	_text.text = ""
	_refresh()


## Choose the topic in slot `index` (0-2) of the person being talked to.
func ask(index: int) -> void:
	var event: int = game.topics_of(npc_id)[index]
	_text.text = ""
	game.events.run_dialogue(event)
	if visible:
		_refresh()


func sail(map: String) -> void:
	close(false)
	game.enter.call_deferred(map, {})


func say(line: String) -> void:
	_text.text = line if _text.text == "" else _text.text + "\n\n" + line


func text() -> String:
	return _text.text


func _refresh() -> void:
	for b in _buttons.get_children():
		_buttons.remove_child(b)
		b.queue_free()
	if house_id < 0:
		_title.text = "Maps"
		_sub.text = "Built: %d" % game.world.maps.size()
		for map in game.world.maps:
			_button(game.world.maps[map], sail.bind(map))
		_button("Close", close)
		return
	var h: Dictionary = game.world.houses[str(house_id)]
	_title.text = h.name if h.name != "" else h.kind
	if npc_id != 0:
		_sub.text = game.world.npcs[str(npc_id)].name
		var topics: Array = game.topics_of(npc_id)
		for i in topics.size():
			if topics[i] > 0:
				_button(game.world.topics.get(str(topics[i]), "Topic %d" % topics[i]), ask.bind(i))
		_button("Back", talk.bind(0))
		return
	var owner_line: String = h.owner + (", " + h.title if h.title != "" else "") if h.owner != "" else ""
	_sub.text = " · ".join([h.kind, owner_line].filter(func(s: String) -> bool: return s != ""))
	var people := residents()
	for npc in people:
		_button(game.world.npcs[str(npc)].name, talk.bind(npc))
	for r in h.routes:
		var place: String = game.world.maps.get(r.map, r.map)
		if r.built:
			_button("Travel to " + place, sail.bind(r.map))
		else:
			_button("Travel to %s (not built)" % place, Callable()).disabled = true
	_button("Leave", close)
	if _text.text == "":
		var lines: Array = []
		if NO_SERVICE.has(h.kind):
			lines.append("%s is not implemented yet." % NO_SERVICE[h.kind])
		elif h.kind.contains("Guild"):
			lines.append("Joining, learning skills and buying spells is not implemented yet.")
		if people.is_empty() and h.routes.is_empty():
			lines.append("Nobody here has anything to say.")
		_text.text = "\n\n".join(lines)


func _button(label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 19)
	if action.is_valid():
		b.pressed.connect(action)
	_buttons.add_child(b)
	return b
