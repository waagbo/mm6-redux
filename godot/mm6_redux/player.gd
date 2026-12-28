extends CharacterBody3D
## First-person walker: WASD and Up/Down to move, mouse look, Left/Right to turn, Shift to run,
## Space to jump, E to use.  Flying (Shift+F) is switched by the game (main.gd); Space is then
## up and X down.

const Daylight := preload("res://daylight.gd")
const WALK := 5.0
const RUN := 11.0
const FLY := 30.0
const JUMP := 5.5
const GRAVITY := 16.0
const STEP := 0.55          # highest ledge that is climbed without jumping
const HELD := 0.25          # a move that gets on by less than this share of the way asked is held;
                            # up the steepest ground the party climbs it gets on by 0.41
const EYE := 1.6
const TORCH_INSIDE := [16.0, 1.4, 1.3]      # how far the party's light reaches, how fast it falls off, its energy:
const TORCH_OUTSIDE := [12.0, 0.5, 1.7]     # indoors, and outdoors at night, to where the game's night is darkest (10.24 m)
const SENSITIVITY := 0.0022
const TURN := PI            # radians a second the arrow keys turn when the turn rate is "smooth"
const TURN_TICK := 1.0 / 16.0       # seconds between two steps at the stepped rates

signal used                 # E or a left click while the mouse is captured

var flying := false
var frozen := false          # a panel is open: no moving, looking or using
var mouse_look := func() -> bool: return true    # the game's Alt switch: may a click capture the mouse
var auto_walk := Vector3.ZERO     # set by the self-test instead of pressing keys
var auto_run := false       # set by the tests instead of holding Shift
var turn_step := 64         # the game's turn rate: 2048ths of a turn per step of the arrow keys
                            # (128 = "16x", 64 = "32x"), or 0 to turn smoothly
var camera: Camera3D
var torch: OmniLight3D      # the party's own light, on indoors and as night falls
var _shape: CollisionShape3D
var _eye_lag := 0.0          # how far the eye still trails the body after a step up or down
var _turn_wait := 0.0        # time until the arrow keys turn the next step


func _ready() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	_shape = CollisionShape3D.new()
	_shape.shape = capsule
	_shape.position.y = capsule.height / 2.0
	add_child(_shape)
	camera = Camera3D.new()
	camera.position.y = EYE
	camera.fov = 70.0
	camera.near = 0.08
	camera.far = 4000.0
	add_child(camera)
	camera.make_current()
	torch = OmniLight3D.new()
	torch.position.y = EYE - 0.1
	torch.light_color = Color(1.0, 0.9, 0.76)
	torch.light_specular = 0.0
	torch.shadow_enabled = true
	torch.visible = false
	add_child(torch)
	collision_layer = 4     # layer 3: what trigger areas look for
	collision_mask = 1      # layer 1: solid world
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45


## The party's own light at an hour: indoors always the same, outdoors as much of it as the
## night has (daylight.gd).
func show_hour(time: float, inside: bool) -> void:
	var night := 1.0 if inside else Daylight.night(time)
	var light: Array = TORCH_INSIDE if inside else TORCH_OUTSIDE
	torch.visible = night > 0.0
	torch.omni_range = light[0]
	torch.omni_attenuation = light[1]
	torch.light_energy = light[2] * night


## Called by the game for every input event nothing else has used.  The player lives
## inside the picture of the world, where the window's events do not arrive by themselves.
func handle_input(event: InputEvent) -> void:
	if frozen:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * SENSITIVITY
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * SENSITIVITY, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if event.button_index == MOUSE_BUTTON_LEFT:
				used.emit()
		elif mouse_look.call():       # mouse look is on but the window let the mouse go
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_E:
				used.emit()


func set_flying(on: bool) -> void:
	flying = on
	_shape.disabled = on
	velocity = Vector3.ZERO
	_eye_lag = 0.0


func _process(delta: float) -> void:
	_eye_lag = lerpf(_eye_lag, 0.0, 1.0 - exp(-14.0 * delta))
	camera.position.y = EYE + _eye_lag
	var way := 0.0 if frozen else float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT))
	turn(way, delta)


## Turn with the keys, the game's way: `way` is +1 to the left, -1 to the right, 0 for
## neither.  At a stepped rate the first step comes at once and the next ones in time.
func turn(way: float, delta: float) -> void:
	if way == 0.0:
		_turn_wait = 0.0
	elif turn_step == 0:
		rotation.y += way * TURN * delta
	else:
		_turn_wait -= delta
		if _turn_wait <= 0.0:
			_turn_wait = TURN_TICK
			rotation.y += way * TAU * turn_step / 2048.0


func _wish() -> Vector3:
	if frozen:
		return Vector3.ZERO
	if auto_walk != Vector3.ZERO:
		return auto_walk
	var x := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var z := float(_down(KEY_S, KEY_DOWN)) - float(_down(KEY_W, KEY_UP))
	return Vector3(x, 0.0, z).limit_length(1.0)


func _down(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)


func _physics_process(delta: float) -> void:
	var wish := _wish()
	var fast := auto_run or Input.is_physical_key_pressed(KEY_SHIFT)
	if flying:
		var dir := camera.global_transform.basis * wish
		dir.y += float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_X))
		global_position += dir * FLY * (3.0 if fast else 1.0) * delta
		return

	var dir := global_transform.basis * wish
	var speed := RUN if fast else WALK
	var grip := 12.0 if is_on_floor() else 2.5
	velocity.x = lerpf(velocity.x, dir.x * speed, clampf(grip * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, dir.z * speed, clampf(grip * delta, 0.0, 1.0))
	if is_on_floor():
		velocity.y = JUMP if Input.is_physical_key_pressed(KEY_SPACE) else 0.0
	else:
		velocity.y -= GRAVITY * delta

	var grounded := is_on_floor()
	var from := global_position
	var flat := Vector3(velocity.x, 0.0, velocity.z) * delta
	if not (grounded and velocity.y <= 0.0 and _climb(flat)):
		var going := velocity
		move_and_slide()
		# Going up a slope of 48 degrees or more the foot also touches the seam to the next
		# triangle, a few degrees steeper than either, and the move stops dead there as at a
		# wall.  The seam is then climbed as a low ledge.  Only a party that is held does so: a
		# wall it walks along is steep as well, and must not make it hop.
		if grounded and going.y <= 0.0 and dir != Vector3.ZERO \
				and (global_position - from).dot(flat) < HELD * flat.length_squared():
			var stopped := global_position
			global_position = from
			if _climb(flat, true):
				velocity = going
			else:
				global_position = stopped
	# A step moves the body all at once.  Whatever a walkable slope cannot explain is taken
	# as a step, up or down, and the eye covers it over a moment instead of jumping.
	var rise := global_position.y - from.y
	if grounded and is_on_floor() and absf(rise) > flat.length() * tan(floor_max_angle) + 0.02:
		_eye_lag = clampf(_eye_lag - rise, -STEP, STEP)


## Walk up a ledge of at most STEP: lift, move forward, drop back onto a walkable surface.
## False when there is nothing to climb; the ordinary move then deals with slopes and walls.
## `held`: that move has been tried and got nowhere, so a walkable contact is no reason to
## leave it to that.
func _climb(motion: Vector3, held := false) -> bool:
	if motion.length_squared() < 1e-8:
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit):
		return false
	# The capsule's round foot meets a low edge at a slant.  A contact the ordinary move
	# counts as floor it walks up by itself; anything steeper it stops at as a wall, and
	# that is where a step may be.  (Judging "wall" by a nearly level push alone left
	# steps of ordinary stair height, about 0.12-0.2 m, counted as neither.)
	if not held and hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return false
	var lift := STEP
	if test_move(global_transform, Vector3.UP * STEP, hit):      # low ceiling: lift as far as it allows
		lift = hit.get_travel().y
		if lift < 0.05:
			return false
	var raised := global_transform.translated(Vector3.UP * lift)
	# Far enough forward for the foot to come down on the step and not on its edge.
	for reach in [maxf(motion.length(), 0.12), 0.3]:
		var there := raised.translated(motion.normalized() * reach)
		if test_move(raised, motion.normalized() * reach, hit):
			if hit.get_travel().length() < 0.02:
				continue
			there = raised.translated(hit.get_travel())
		if not test_move(there, Vector3.DOWN * lift, hit):
			continue      # the ground ahead is no higher than here: not a step
		if hit.get_normal().angle_to(Vector3.UP) > floor_max_angle:
			continue
		global_position = there.origin + hit.get_travel()
		return true
	return false
