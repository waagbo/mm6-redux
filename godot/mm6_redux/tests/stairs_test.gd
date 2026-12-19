extends SceneTree
## Walks the project's player up flights of stairs of different step heights and treads.

const HEIGHTS := [0.04, 0.08, 0.12, 0.16, 0.2, 0.24, 0.28, 0.32, 0.4, 0.5, 0.55, 0.7]
const TREADS := [0.3, 0.6]
const STEPS := 6
const WIDTH := 2.0

var world: Node3D
var walkers: Array = []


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
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(tris)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	_run()


func _quad(t: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	t.append_array([a, b, c, a, c, d])


func _run() -> void:
	for k in 30:
		await physics_frame
	for w in walkers:
		w[0].auto_walk = Vector3(0, 0, -2.2 if OS.get_cmdline_user_args().has("fast") else -1.0)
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
	print("STAIRS %d wrong" % bad)
	quit(1 if bad > 0 else 0)
