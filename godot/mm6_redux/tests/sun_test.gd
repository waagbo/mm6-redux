extends SceneTree
## Looks at the sun in New Sorpigal's sky and on its sea: it stands where the light comes from, and a low
## one glints on the water in small pieces.  With `-- --original-terrain` the sea is the game's own water,
## which most maps have, without it the water of the high resolution ground.  It needs a window, because
## nothing is drawn with --headless, but the window may be covered.

const Daylight := preload("res://daylight.gd")
const SEEN := 0.05          # a sun that one sees changes its place in the sky by so much; it need not be brighter than a white cloud
const LONGEST := 0.10       # of the sea's height in the picture: a longer white line down it is a column
const WHITE := 0.97
const MOMENTS := 5          # the ripples drift: the sea is looked at so many times
const COAST := 362.0        # east or west of the middle of the map there is only sea from here

var main: Node
var view := SubViewport.new()
var eye := Camera3D.new()
var bad := 0


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()


func _check(what: String, ok: bool) -> void:
	print("ok    " if ok else "FAIL  ", what)
	bad += 0 if ok else 1


func _run() -> void:
	await process_frame
	main.testing = true
	main.set_music(false)
	if main.sounds != null:
		main.sounds.silent = true
	for i in 60:
		await process_frame
	main.set_process(false)     # the hour is the test's
	paused = true               # and only the sky and the water move on
	view.size = Vector2i(960, 540)
	view.world_3d = main._world.find_world_3d()
	view.msaa_3d = main._world.msaa_3d
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	eye.fov = 70.0
	eye.far = 4000.0
	view.add_child(eye)
	await _sky()
	await _sea()
	print("SUN %d wrong" % bad)
	quit(mini(bad, 1))


func _picture(frames := 4) -> Image:
	for i in frames:
		await process_frame
		RenderingServer.force_draw()      # also when the window is covered
	return view.get_texture().get_image()


## The light and the sky of an hour, as the viewer shows them.
func _at(hour: float) -> void:
	main.set_clock(hour * 60.0)
	main._shine()


# ---- in the sky --------------------------------------------------------------------

## The colour in a direction, high over the map.
func _sky_at(to: Vector3) -> Color:
	eye.global_position = Vector3(0.0, 300.0, 0.0)
	eye.look_at(eye.global_position + to, Vector3.FORWARD)
	var picture: Image = await _picture()
	return picture.get_pixelv(view.size / 2)


## The colour of the sun's place in the sky at an hour, or of a place so many degrees north of it, and how
## far it is from the same sky's without a sun.
func _sun_at(hour: float, beside := 0.0) -> Array:
	var to := Daylight.sun(hour * 60.0).rotated(Vector3.UP, deg_to_rad(beside))
	_at(hour)
	var with: Color = await _sky_at(to)
	main.level.sun.visible = false
	var without: Color = await _sky_at(to)
	return [with, _apart(with, without)]


## How far apart two colours are, in the channel that differs most.
func _apart(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))


## The sun has its whole light at the first of the hours, less at each of the next, hardly any at the last but
## one and none at the last.
func _fades(what: String, hours: Array) -> void:
	var bright := []        # the sun's place itself, and
	var over := []          # how far that is from the bare sky
	for hour in hours:
		var seen: Array = await _sun_at(hour)
		bright.append(snappedf(seen[0].get_luminance(), 0.01))
		over.append(snappedf(seen[1], 0.001))
	_check("%s (%s, from the bare sky %s)" % [what, bright, over],
		over[0] > SEEN and over[1] > SEEN and over[2] > SEEN and over[3] < 0.02
		and bright[0] > bright[1] and bright[1] > bright[2] and bright[2] < bright[0] * 0.6)


func _sky() -> void:
	main.hold_daylight(false)
	var warmth := {}
	for hour in [6.5, 10.0, 13.0, 16.0, 19.5]:
		var seen: Array = await _sun_at(hour)
		var light: Color = main.level.sun.light_color
		warmth[hour] = seen[0].b / seen[0].r
		_check("at %.1f h the sun stands in the sky where the light comes from (%.2f from the bare sky)" % [hour, seen[1]], seen[1] > SEEN)
		_check("in the light's colour (%s, %s)" % [seen[0].to_html(false), light.to_html(false)], _apart(seen[0], light) < 0.05)
	_check("it is warmer when it is low (blue to red %.2f, at noon %.2f)" % [warmth[19.5], warmth[13.0]],
		warmth[19.5] < warmth[13.0] - 0.1)
	var elsewhere: Array = await _sun_at(8.0, 60.0)
	_check("there is none anywhere else (%.2f from the bare sky)" % elsewhere[1], elsewhere[1] < SEEN)

	for stars in [false, true]:
		main.show_stars(stars)
		var where := ", in front of the sunset too" if stars else ""
		await _fades("it fades as night falls, and is gone at 21:00" + where, [19.9, 20.5, 20.8, 21.0])
		await _fades("it comes as the night ends, and is not there yet at 5:00" + where, [6.1, 5.5, 5.2, 5.0])
	main.show_stars(false)

	_at(0.0)
	var night: Color = await _sky_at(Vector3.UP)
	main.hold_daylight(true)
	_at(0.0)
	var held: Color = await _sky_at(Vector3.UP)
	main.hold_daylight(false)
	_check("at midnight there is none overhead, but with Shift+L there is (%.2f, %.2f)" % [night.get_luminance(), held.get_luminance()],
		night.get_luminance() < 0.3 and held.get_luminance() > 0.8)

	var first: String = main.level.sky_name
	var hidden := []
	var skies: Array = main.world.skies.often + main.world.skies.seldom
	for sky in skies:
		main.level.sky_name = sky
		main.level._skies.erase("day")
		if (await _sun_at(10.0))[1] <= SEEN:
			hidden.append(sky)
	main.level.sky_name = first
	main.level._skies.erase("day")
	_check("it shows in each of the game's %d skies (not in %s)" % [skies.size(), hidden], skies.size() == 16 and hidden.is_empty())


# ---- on the sea --------------------------------------------------------------------

## The longest unbroken white line down the sea in a picture, as a share of the sea's height, and all that is white.
func _white(picture: Image, horizon: int) -> Array:
	var longest := 0
	var all := 0
	for x in range(0, picture.get_width(), 2):
		var line := 0
		for y in range(horizon, picture.get_height()):
			var c := picture.get_pixel(x, y)
			line = line + 1 if minf(c.r, minf(c.g, c.b)) > WHITE else 0
			longest = maxi(longest, line)
			all += int(line > 0)
	return [float(longest) / (picture.get_height() - horizon), all]


## How bright the sea is where a flat pane would mirror the sun, from so high that the ripples even out.
func _mirrored() -> float:
	var picture: Image = await _picture(60)     # the sky that the sea mirrors is made anew over several frames
	picture = picture.get_region(Rect2i(view.size / 2 - Vector2i(20, 20), Vector2i(40, 40)))
	picture.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	return picture.get_pixel(0, 0).get_luminance()


func _sea() -> void:
	_at(7.0)        # a low sun: seen from above, water mirrors next to nothing
	var sun := Daylight.sun(420.0)
	eye.global_position = Vector3(COAST * 2.0, 100.0, 0.0)
	eye.look_at(eye.global_position + Vector3(sun.x, -sun.y, 0.0))
	main.level.sun.light_specular = 0.0     # without its glints, which are so bright that nothing else would show
	var with: float = await _mirrored()
	main.level.sky.set_shader_parameter("sunshine", 0.0)
	var without: float = await _mirrored()
	main.level.sun.light_specular = 1.0
	_check("the sea does not mirror the sun in the sky besides (%.3f, without it %.3f)" % [with, without], absf(with - without) < 0.01)

	Engine.time_scale = 100.0       # about six seconds of the ripples between two moments
	var water := "high resolution water" if main.level.ground != null else "game's water"
	for hour in [5.5, 6.0, 7.0, 9.0, 17.0, 19.0, 20.0, 20.5]:
		var side := 1.0 if hour < 13.0 else -1.0        # the sun is in the east, then in the west
		eye.global_position = Vector3(COAST * side, 1.7, 0.0)
		eye.look_at(eye.global_position + Vector3(side, -0.15, 0.0))
		_at(hour)
		var horizon := int(eye.unproject_position(eye.global_position + Vector3(side * 3000.0, 0.0, 0.0)).y) + 2
		var longest := 0.0
		var least := INF
		for moment in MOMENTS:
			var white := _white(await _picture(), horizon)
			longest = maxf(longest, white[0])
			least = minf(least, white[1])
		var by_day: bool = hour >= 6.0 and hour <= 20.0       # as night falls the glints need not be white
		_check("the sun glints in small pieces on the %s at %.1f h (the longest white line is %.1f %% of the sea's height, at least %d white pixels)" % [
			water, hour, 100.0 * longest, least], longest <= LONGEST and (least > 0.0 or not by_day))
	Engine.time_scale = 1.0
