extends SceneTree
## Walks the project's player up flights of stairs of different step heights and treads, up
## slopes laid as the game lays its outdoor ground (squares of 5.12 m, two triangles each),
## up ramps along a wall, and over gaps in a floor.  `-- fast` does all of it at running speed.
## At the gaps it also asks the bot of the quest tests which of them it would send the party over.

const Bot := preload("res://tests/party_bot.gd")

const HEIGHTS := [0.04, 0.08, 0.12, 0.16, 0.2, 0.24, 0.28, 0.32, 0.4, 0.5, 0.55, 0.7]
const TREADS := [0.3, 0.6]
const STEPS := 6
const WIDTH := 2.0

const SQUARE := 5.12
## How much each square of a slope rises, in game units as the maps have them: 45.0 degrees,
## 48.4, then 49.9 with 43.2 between, all within what the party climbs (player.gd
## floor_max_angle); 51.3, which is not, from level ground and beyond a square of 43.2.
const SLOPES := [[512, 512, 384], [576, 576, 448], [608, 480, 608], [640, 640, 480], [480, 640, 640]]
const SLOPE_SQUARES := 10       # how wide a slope is
const SLOPE_WALKERS := 21       # side by side, so that they cross the triangles in different places
const SLOPE_TURNS := [0.0, 20.0, -20.0]     # straight up, and degrees aside
const SLOPE_SECONDS := 9.0      # walking; long enough to get up, too short to walk off the far end

const RAMPS := [15.0, 30.0]     # degrees
const RAMP_LENGTH := 48.0
const RAMP_WIDTH := 4.0
const WALL_TURNS := [3.0, 15.0, 30.0]       # degrees into the wall beside the ramp

## Gaps in a floor: [their width, how much higher the floor is on the far side, whether the party gets
## over them however slowly it goes, whether the bot's rule allows them].  0.16 is the one at each end of the
## bridge in Gharik's Forge (d18).  The rule is the stricter of the two: it refuses a floor 0.2 m higher or
## lower over there.  None is between 0.5 m and the party's own width, 0.64 m: there it sinks in by more than
## 0.1 m but cannot fall through.
const GAPS := [[0.04, 0.0, true, true], [0.16, 0.0, true, true], [0.3, 0.0, true, true], [0.45, 0.0, true, true],
	[0.7, 0.0, false, false], [0.9, 0.0, false, false], [1.2, 0.0, false, false],
	[0.16, 0.1, true, true], [0.16, -0.1, true, true], [0.16, 0.2, true, false], [0.16, -0.2, true, false],
	[0.9, 0.1, false, false], [0.9, -0.1, false, false], [GAP_WALLED, 0.0, false, false]]
const GAP_WALLED := 0.17        # this one has a low wall on its far side
const GAP_RIM := 0.2            # so far outside a floor's edge the party still finds a hold, and 15 cm further out not
const GAP_PACES := [0.1, 1.0, 2.2]      # creeping, walking, running (player.gd RUN)
const GAP_DEPTH := 8.0
const GAP_MESH := 0.4           # metres from each side of the gap at which the bot's mesh ends

var world: Node3D
var walkers: Array = []
var climbers: Array = []        # [player, index into SLOPES, turn, height of the slope's top]
var brushers: Array = []        # [player, the ramp's angle, turn into the wall]
var crossers: Array = []        # [player, its gap out of GAPS, pace]


func _initialize() -> void:
	world = Node3D.new()
	root.add_child(world)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	world.add_child(body)
	var tris := PackedVector3Array()
	var Player = load("res://player.gd")
	var lane := 0
	for tread in TREADS:
		for h in HEIGHTS:
			var x := lane * 3.0
			_quad(tris, Vector3(x, 0, 40), Vector3(x + WIDTH, 0, 40), Vector3(x + WIDTH, 0, 0), Vector3(x, 0, 0))
			for i in STEPS:
				var z0: float = -i * tread
				var z1: float = z0 - (tread if i < STEPS - 1 else 40.0)
				var y0: float = i * h
				var y1: float = y0 + h
				_quad(tris, Vector3(x, y0, z0), Vector3(x + WIDTH, y0, z0), Vector3(x + WIDTH, y1, z0), Vector3(x, y1, z0))
				_quad(tris, Vector3(x, y1, z0), Vector3(x + WIDTH, y1, z0), Vector3(x + WIDTH, y1, z1), Vector3(x, y1, z1))
			var p: CharacterBody3D = Player.new()
			world.add_child(p)
			p.position = Vector3(x + WIDTH / 2.0, 0.05, 2.0)
			walkers.append([p, h, tread])
			lane += 1
	for i in SLOPES.size():
		_slope(tris, Player, i, 100.0 + i * (SLOPE_SQUARES + 1) * SQUARE)
	for i in RAMPS.size():
		_walled_ramp(tris, Player, RAMPS[i], -10.0 - i * (RAMP_WIDTH + 2.0))
	for i in GAPS.size():
		_gap(tris, Player, GAPS[i], -40.0 - i * 10.0)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(tris)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	_run()


func _quad(t: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	t.append_array([a, b, c, a, c, d])


## Slope `i` with its left edge at `x0`: a square of level ground, the squares that rise, and
## level ground beyond the top.
func _slope(tris: PackedVector3Array, Player: GDScript, i: int, x0: float) -> void:
	var heights := [0.0, 0.0]
	for rise in SLOPES[i]:
		heights.append(heights[-1] + rise / 100.0)
	var top: float = heights[-1]
	for k in 12:
		heights.append(top)
	for row in heights.size() - 1:
		for c in SLOPE_SQUARES:
			var a := Vector3(x0 + c * SQUARE, heights[row], (1 - row) * SQUARE)
			var b := a + Vector3(SQUARE, 0, 0)
			var d := Vector3(a.x, heights[row + 1], a.z - SQUARE)
			var e := d + Vector3(SQUARE, 0, 0)
			tris.append_array([a, b, e, a, e, d] if (c + row) % 2 == 0 else [a, b, d, b, e, d])
	for turn in SLOPE_TURNS:
		for k in SLOPE_WALKERS:
			var p: CharacterBody3D = Player.new()
			world.add_child(p)
			p.position = Vector3(x0 + (3.5 + 3.0 * k / (SLOPE_WALKERS - 1)) * SQUARE, 0.05, 1.5 + 0.07 * k)
			p.rotation.y = deg_to_rad(turn)
			climbers.append([p, i, turn, top])


## A ramp of `angle` degrees with its left edge at `x0` and a wall along its right edge.
func _walled_ramp(tris: PackedVector3Array, Player: GDScript, angle: float, x0: float) -> void:
	var x1 := x0 + RAMP_WIDTH
	var top := RAMP_LENGTH * tan(deg_to_rad(angle))
	_quad(tris, Vector3(x0, 0, 5), Vector3(x1, 0, 5), Vector3(x1, 0, 0), Vector3(x0, 0, 0))
	_quad(tris, Vector3(x0, 0, 0), Vector3(x1, 0, 0), Vector3(x1, top, -RAMP_LENGTH), Vector3(x0, top, -RAMP_LENGTH))
	_quad(tris, Vector3(x1, 0, 5), Vector3(x1, 0, -RAMP_LENGTH), Vector3(x1, top + 4, -RAMP_LENGTH), Vector3(x1, top + 4, 5))
	for turn in WALL_TURNS:
		var p: CharacterBody3D = Player.new()
		world.add_child(p)
		p.position = Vector3(x1 - 0.35, 0.05, 2.0)
		p.rotation.y = -deg_to_rad(turn)
		brushers.append([p, angle, turn])


## A floor with gap `gap` out of GAPS across it, a deep pit below, its left edge at `x0`.
func _gap(tris: PackedVector3Array, Player: GDScript, gap: Array, x0: float) -> void:
	var width: float = gap[0]
	var x1 := x0 + 6.0
	var down := Vector3(0, -GAP_DEPTH, 0)
	for z in [[8.0, 0.0, 0.0], [-width, -width - 30.0, gap[1]]]:
		_quad(tris, Vector3(x0, z[2], z[0]), Vector3(x1, z[2], z[0]), Vector3(x1, z[2], z[1]), Vector3(x0, z[2], z[1]))
	for z in [[0.0, 0.0], [-width, gap[1]]]:
		_quad(tris, Vector3(x0, z[1], z[0]), Vector3(x1, z[1], z[0]), Vector3(x1, 0, z[0]) + down, Vector3(x0, 0, z[0]) + down)
	_quad(tris, Vector3(x0, 0, 1) + down, Vector3(x1, 0, 1) + down, Vector3(x1, 0, -3) + down, Vector3(x0, 0, -3) + down)
	if width == GAP_WALLED:
		_quad(tris, Vector3(x0, 0, -width), Vector3(x1, 0, -width), Vector3(x1, 0.8, -width), Vector3(x0, 0.8, -width))
	for k in GAP_PACES.size():
		var p: CharacterBody3D = Player.new()
		world.add_child(p)
		p.position = Vector3(x0 + 1.0 + 2.0 * k, 0.05, 0.6)
		crossers.append([p, gap, GAP_PACES[k]])


func _run() -> void:
	for k in 30:
		await physics_frame
	for w in walkers:
		w[0].auto_walk = Vector3.FORWARD * _pace()
	var jolt := {}
	var last := {}
	for k in (90 if OS.get_cmdline_user_args().has("fast") else 180):
		await physics_frame
		for w in walkers:
			var eye: float = w[0].camera.global_position.y
			if last.has(w[0]):
				jolt[w[0]] = maxf(jolt.get(w[0], 0.0), absf(eye - last[w[0]]))
			last[w[0]] = eye
	var bad := 0
	for w in walkers:
		var p: CharacterBody3D = w[0]
		var top: float = STEPS * w[1]
		var up: bool = absf(p.global_position.y - top) < 0.05 and p.global_position.z < -STEPS * w[2]
		var should: bool = w[1] <= p.STEP + 0.001
		bad += 0 if up == should else 1
		print("%s  step %.2f m, tread %.1f m: reached %.2f of %.2f m, z %.1f, biggest eye jump in a frame %.3f m" % [
			"ok  " if up == should else "FAIL", w[1], w[2], p.global_position.y, top, p.global_position.z, jolt.get(p, 0.0)])
	# and back down again
	for w in walkers:
		w[0].auto_walk = Vector3(0, 0, 1)
	for k in 220:
		await physics_frame
	for w in walkers:
		var p: CharacterBody3D = w[0]
		if absf(p.global_position.y - STEPS * w[1]) < 0.05:
			continue      # never went up
		var down: bool = absf(p.global_position.y) < 0.05 and p.global_position.z > 0.0
		bad += 0 if down else 1
		if not down:
			print("FAIL  step %.2f m, tread %.1f m: did not come back down (y %.2f, z %.1f)" % [w[1], w[2], p.global_position.y, p.global_position.z])
	bad += await _climb_slopes()
	bad += await _follow_walls()
	bad += await _cross_gaps()
	print("STAIRS %d wrong" % bad)
	quit(1 if bad > 0 else 0)


func _pace() -> float:
	return 2.2 if OS.get_cmdline_user_args().has("fast") else 1.0


## Everyone up the slopes at once.  Returns how many slopes were not climbed by all who tried
## though they should be, or let somebody get up on ground that is too steep.
func _climb_slopes() -> int:
	var limit := rad_to_deg(climbers[0][0].floor_max_angle)
	for w in climbers:
		w[0].auto_walk = Vector3.FORWARD * _pace()
	for k in int(SLOPE_SECONDS / _pace() * 60.0):
		await physics_frame
	var bad := 0
	for i in SLOPES.size():
		var steepest := 0.0
		var walkable := 0.0         # how high the ground goes before it is too steep
		for rise in SLOPES[i]:
			steepest = maxf(steepest, rad_to_deg(atan(rise / (SQUARE * 100.0))))
			if steepest <= limit:
				walkable += rise / 100.0
		for turn in SLOPE_TURNS:
			var tried := climbers.filter(func(c): return c[1] == i and c[2] == turn)
			var up := tried.filter(func(c): return absf(c[0].global_position.y - c[3]) < 0.05).size()
			var heights := tried.map(func(c): return c[0].global_position.y)
			var ok: bool = up == SLOPE_WALKERS if steepest <= limit else heights.min() > -0.1 and heights.max() < walkable + 0.1
			bad += 0 if ok else 1
			print("%s  slope of %.1f degrees, %.0f aside: %d of %d got up, they stand at %.2f to %.2f m, walkable to %.2f m" % [
				"ok  " if ok else "FAIL", steepest, turn, up, SLOPE_WALKERS, heights.min(), heights.max(), walkable])
	return bad


## Up the ramps, brushing the wall.  The wall takes only what goes into it: they get on as
## fast as the ramp lets them, and evenly.  Returns how many did not.
func _follow_walls() -> int:
	for w in brushers:
		w[0].auto_walk = Vector3.FORWARD * _pace()
	for k in 60:
		await physics_frame
	var last := {}
	var longest := {}
	for w in brushers:
		last[w[0]] = w[0].global_position.z
	var from := last.duplicate()
	for k in 120:
		await physics_frame
		for w in brushers:
			longest[w[0]] = maxf(longest.get(w[0], 0.0), last[w[0]] - w[0].global_position.z)
			last[w[0]] = w[0].global_position.z
	var bad := 0
	for w in brushers:
		var fair: float = w[0].WALK * _pace() * pow(cos(deg_to_rad(w[1])), 2.0) * cos(deg_to_rad(w[2]))
		var speed: float = (from[w[0]] - last[w[0]]) / 2.0
		var ok: bool = absf(speed - fair) < 0.05 * fair and longest[w[0]] < 1.1 * fair / 60.0
		bad += 0 if ok else 1
		print("%s  ramp of %.0f degrees, %.0f into the wall: %.2f m/s of %.2f, longest frame %.3f m of %.3f" % [
			"ok  " if ok else "FAIL", w[1], w[2], speed, fair, longest[w[0]], fair / 60.0])
	return bad


## Over the gaps at every pace, and before anybody sets out what the rule of the bot (carries()) says of
## each.  Returns how many are not as GAPS has them: a gap counts as crossed when even the party that
## creeps gets over it.
func _cross_gaps() -> int:
	var says := {}
	for w in crossers:
		var x: float = w[0].global_position.x
		says[w[1]] = Bot.carries(w[0], Vector3(x, 0.1, GAP_MESH), Vector3(x, 0.1 + w[1][1], -w[1][0] - GAP_MESH))
	var outside: float = crossers[0][0].global_position.x - 1.0 - GAP_RIM       # beside the first floor (_gap())
	var on_the_rim: bool = Bot.carries(crossers[0][0], Vector3(outside, 0.1, 6.0), Vector3(outside, 0.1, 2.0))
	for w in crossers:
		w[0].auto_walk = Vector3.FORWARD * w[2]
	var lowest := {}
	for k in 420:
		await physics_frame
		for w in crossers:
			lowest[w[0]] = minf(lowest.get(w[0], 0.0), w[0].global_position.y)
			if w[0].global_position.z < -w[1][0] - 1.0:
				w[0].auto_walk = Vector3.ZERO
	var bad := 1 if on_the_rim else 0
	print("%s  along the edge of a floor, %.1f m outside it: the bot's rule %s" % [
		"FAIL" if on_the_rim else "ok  ", GAP_RIM, "allows it" if on_the_rim else "does not"])
	for gap in GAPS:
		var tried := crossers.filter(func(w): return w[1] == gap)
		var over := tried.map(func(w): return w[0].global_position.z < -gap[0] - 0.5 and lowest[w[0]] > minf(gap[1], 0.0) - 0.3)
		var ok: bool = says[gap] == gap[3] and (not over.has(false) if gap[2] else not over[0])
		bad += 0 if ok else 1
		print("%s  gap of %.2f m, %+.1f m up%s: creeping, walking, running over it %s, lowest %s; the bot's rule %s" % [
			"ok  " if ok else "FAIL", gap[0], gap[1], " and a wall" if gap[0] == GAP_WALLED else "", over,
			tried.map(func(w): return "%.2f" % lowest[w[0]]), "allows it" if says[gap] else "does not"])
	return bad
