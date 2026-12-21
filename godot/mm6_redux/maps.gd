extends Control
## Not part of the game: the viewer's list of the maps that are built, to jump to the start
## of any of them (Shift+M).  A plain panel over a darkened, still world, in the viewer's own
## look rather than the game's, so that it is never taken for one of the game's screens.

const COLUMNS := 3
## The list's groups, in order; a map goes in the first whose test it passes.
const GROUPS := ["Outdoors", "Dungeons", "Temples", "Castles", "Other places"]

var game: Node

var _title: Label
var _sub: Label
var _scroll: ScrollContainer
var _groups: VBoxContainer
var _close: Button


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
	# Godot's own panel, nearly opaque: the list is tall enough to reach the viewer's texts.
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.15, 0.96)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	centre.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	_title = Label.new()
	_title.text = "Maps"
	column.add_child(_title)
	_sub = Label.new()
	_sub.modulate = Color(1, 1, 1, 0.7)
	column.add_child(_sub)
	column.add_child(HSeparator.new())
	# All the game's maps do not fit one screen: the groups scroll, and follow the focus
	# when the arrows move it.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_groups = VBoxContainer.new()
	_groups.add_theme_constant_override("separation", 14)
	_scroll.add_child(_groups)
	column.add_child(HSeparator.new())
	_close = Button.new()
	_close.text = "Close"
	_close.pressed.connect(close)
	column.add_child(_close)
	# Measured each time the list comes into view, opened or its layer shown again: out of
	# view, a container lays out nothing and counts its children as nothing.
	visibility_changed.connect(func(): if is_visible_in_tree(): _fit.call_deferred())


func open() -> void:
	if visible:
		return
	_fill()
	visible = true
	game.hold_world(true)
	game.player.frozen = true
	if not game.testing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var first := _here_button()
	if first == null:
		first = _first_button()
	if first != null:
		first.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	game.hold_world(false)
	game.player.frozen = false
	game.restore_mouse()


## Go to the start of `map`.
func choose(map: String) -> void:
	close()
	game.enter.call_deferred(map, {})


## Esc and Shift+M close the list; Enter and the arrows work its buttons, as Godot's do.
func key(event: InputEventKey) -> void:
	if event.physical_keycode == KEY_ESCAPE or (event.physical_keycode == KEY_M and event.shift_pressed):
		close()


## The group of GROUPS a map is listed in, by its file name: outa1..oute3 outdoors, d01..d20
## the dungeons, t1..t8 the temples, cd1..cd3 the castles, the rest other places.
static func group_of(map: String) -> int:
	if map.begins_with("out"):
		return 0
	if map.begins_with("d") and map.substr(1).is_valid_int():
		return 1
	if map.begins_with("t") and map.substr(1).is_valid_int():
		return 2
	if map.begins_with("cd") and map.substr(2).is_valid_int():
		return 3
	return 4


## The maps as the list shows them: group by group, each in the build's order (the game's
## own, MapStats, in a build of every map).
func listed() -> Array:
	var all: Array = []
	for group in GROUPS.size():
		all.append_array(game.world.maps.keys().filter(func(m): return group_of(m) == group))
	return all


func _fill() -> void:
	var tall := get_viewport().get_visible_rect().size.y
	var big := int(clampf(tall / 24.0, 22.0, 60.0))
	var small := int(clampf(tall / 42.0, 14.0, 34.0))
	_title.add_theme_font_size_override("font_size", big)
	_sub.add_theme_font_size_override("font_size", small)
	_close.add_theme_font_size_override("font_size", small)
	_sub.text = "Built: %d · a shortcut of this viewer, not of the game: go straight to the start of a map" % game.world.maps.size()
	for child in _groups.get_children():
		_groups.remove_child(child)
		child.queue_free()
	var all := listed()
	for g in GROUPS.size():
		var group := [GROUPS[g], all.filter(func(m): return group_of(m) == g)]
		if group[1].is_empty():
			continue
		var head := Label.new()
		head.text = group[0]
		head.add_theme_font_size_override("font_size", small)
		head.modulate = Color(1, 1, 1, 0.7)
		_groups.add_child(head)
		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		_groups.add_child(grid)
		for map in group[1]:
			var b := Button.new()
			var here: bool = game.level != null and game.level.map == map
			b.text = "%s  (%s)%s" % [game.world.maps[map], map, "  · here" if here else ""]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size.x = tall * 0.42
			b.add_theme_font_size_override("font_size", small)
			b.set_meta("map", map)
			b.pressed.connect(choose.bind(map))
			grid.add_child(b)


## As tall as the groups, up to what leaves the title, the line and Close on the screen.
func _fit() -> void:
	var tall := get_viewport().get_visible_rect().size.y
	_scroll.custom_minimum_size.y = minf(_groups.get_combined_minimum_size().y, tall * 0.62)


func _here_button() -> Button:
	for grid in _groups.get_children():
		if grid is GridContainer:
			for b in grid.get_children():
				if game.level != null and b.get_meta("map") == game.level.map:
					return b
	return null


func _first_button() -> Button:
	for grid in _groups.get_children():
		if grid is GridContainer and grid.get_child_count() > 0:
			return grid.get_child(0)
	return null
