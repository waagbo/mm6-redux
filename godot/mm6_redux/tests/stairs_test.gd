extends SceneTree
## Walks the project's player up flights of stairs of different step heights and treads, up
## slopes laid as the game lays its outdoor ground (squares of 5.12 m, two triangles each),
## and up ramps along a wall.  `-- fast` does all of it at running speed.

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

var world: Node3D
var walkers: Array = []
var climbers: Array = []        # [player, index into SLOPES, turn, height of the slope's top]
var brushers: Array = []        # [player, the ramp's angle, turn into the wall]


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
