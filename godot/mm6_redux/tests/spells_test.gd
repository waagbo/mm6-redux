extends SceneTree
## Casts the viewer's spells in New Sorpigal and checks what the game makes of them
## (combat.gd, "spells"; docs/FORMATS.md, "Spells"): Shift+X sends a Fireball that bursts
## on the creature it is cast at, hurts it and pushes it away, and hurts the party too when
## it bursts near it; an explosion that kills a model creature throws it down as a ragdoll
## that comes to rest on the ground and can be searched; Shift+Z drops 16 meteors that fall
## through creatures and burst on the ground, and indoors only says the game's line; a
## creature's fire bolt that hits the ground turns into its explosion.  And the spells cast
## from the Spellbook (spells.gd): Roderick's Spirit Arrow, what it does, and what stops it.
##
##   Godot --headless --fixed-fps 60 --path godot/mm6_redux -s tests/spells_test.gd [-- --pictures <dir>] [--only <parts>]
##
## `--only` runs some of its parts, by the names in PARTS with commas between, for a first
## look or to run the parts side by side; each starts from the same random seed.
## With a window instead of --headless and `--pictures <dir>` it also saves pictures of the
## fireball, the explosion, the ragdoll and the meteors.  Exits non-zero if a check fails.

const Level := preload("res://level.gd")
const Creatures := preload("res://creatures.gd")
const PARTS := ["fireball", "weak_caster", "ragdoll", "blast", "meteors", "bolt", "spirit_arrow", "refusals", "indoors"]
const RODERICK := 1         # the member who starts with Spirit Arrow, and with 7 spell points
const SPIRIT_ARROW_AT := Vector2(245.0, 57.0)      # the middle of its picture on the Spirit page (195, 27, 100 x 60; MM6.exe 0x4bc75c)
const POINT := 128.0 / 60.0 / 128.0     # seconds of recovery for each point of a delay (0x4b9318)

var g: Node
var herd: Node
var cb: Node
var failed := 0
var passed := 0
var shots := ""
var parts: Array = PARTS


func _initialize() -> void:
	Creatures.calm = true       # nobody walks off or comes for the party; hit, they still stagger, die and are pushed
	var args := OS.get_cmdline_user_args()
	var k := args.find("--pictures")
	if k >= 0 and k + 1 < args.size():
		shots = args[k + 1]
		DirAccess.make_dir_recursive_absolute(shots)
	k = args.find("--only")
	if k >= 0 and k + 1 < args.size():
		parts = Array(args[k + 1].split(","))
	seed(11)
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	_run()


func _run() -> void:
	await process_frame
	g.testing = true
	g.set_music(false)
	if g.sounds != null:
		g.sounds.silent = true
	create_timer(300.0).timeout.connect(func() -> void:
		print("SPELLS timed out")
		quit(2))
	var waited := 0
	while (g.level == null or not g.level.populated) and waited < 600:
		await physics_frame
		waited += 1
	herd = g.level.herd
	cb = g.combat
	var does := {fireball = _fireball, weak_caster = _weak_caster, ragdoll = _ragdoll, blast = _party_in_blast,
		meteors = _meteors, bolt = _creature_missile, spirit_arrow = _spirit_arrow, refusals = _refusals, indoors = _indoors}
	for part in parts:
		cb.rng.seed = 5
		await does[part].call()
	print("SPELLS %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(what: String, ok: bool) -> bool:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _snap(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	g.get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _key(code: Key, shift := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.shift_pressed = shift
	e.pressed = true
	return e


## Click the Spellbook at a point of the game's screen, as the window hands the click over.
func _click_book(at: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = g.spellbook.origin + at * g.spellbook.unit
	g.spellbook._gui_input(click)


## A living creature of the game's kind `kind` shown as a model with a skeleton, with a
## clear view from `metres` away towards the party's side, or null.
func _model(kind: String, metres: float, used: Array) -> RefCounted:
	var all: Array = herd.all.filter(func(c) -> bool:
		return c.kind.get("name", "") == kind and herd.alive(c) and c.sprite == null and not used.has(c))
	all.sort_custom(func(a, b) -> bool: return a.place.distance_to(g.player.global_position) < b.place.distance_to(g.player.global_position))
	for c in all:
		if not c.clips.has("flinch"):       # its standing model has no skeleton; its clips' do
			continue
		for turn in 8:
			var away := Vector3(sin(turn * TAU / 8.0), 0.0, cos(turn * TAU / 8.0))
			var spot: Vector3 = g.level.on_ground(c.place + away * (metres + c.radius))
			if absf(spot.y - c.place.y) < 1.5 and g.level.sees(spot + Vector3(0.0, 1.0, 0.0), herd.middle(c)) \
					and _alone(c, spot):
				_stand_at(spot, c)
				return c
	return null


## Nobody else near the creature, near `spot`, or in the way between them.
func _alone(c, spot: Vector3) -> bool:
	for o in herd.all:
		if o == c or not herd.alive(o):
			continue
		var line := Geometry3D.get_closest_point_to_segment(o.place, spot, c.place)
		if o.place.distance_to(c.place) < 3.0 or o.place.distance_to(spot) < 4.0 or o.place.distance_to(line) < 1.5:
			return false
	return true


func _stand_at(spot: Vector3, c) -> void:
	var to: Vector3 = c.place - spot
	g.player.global_position = spot + Vector3(0.0, 0.05, 0.0)
	g.player.rotation = Vector3(0.0, atan2(-to.x, -to.z), 0.0)
	g.player.camera.rotation = Vector3(-atan2(1.0, Vector2(to.x, to.z).length()), 0.0, 0.0)
	g.player.reset_physics_interpolation()


func _ready_party() -> void:
	for m in g.team.members:
		m.hp = m.full_hp
		m.conditions.fill(0.0)
		m.recovery = 0.0
	g.team.choose(4)


## Wait until the missiles of the cast are gone and their explosions shown; the objects
## of every explosion that appeared, with where.
func _until_quiet(limit: int) -> Array:
	var seen := {}
	var out: Array = []
	var waited := 0
	while (not cb.missiles.is_empty() or not cb.bursts.is_empty()) and waited < limit:
		for b in cb.bursts:
			if is_instance_valid(b.node) and not seen.has(b.node):
				seen[b.node] = true
				out.append(b.node.global_position)
		await physics_frame
		waited += 1
	return out


func _fireball() -> void:
	_ready_party()
	var gob = await _place_goblin(12.0, [])
	if gob == null:
		return
	gob.hp = 500        # it lives through it, to be pushed
	var was: Vector3 = gob.place
	var from: Vector3 = g.player.global_position
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_X))
	var flying: bool = cb.missiles.size() == 1 and int(cb.missiles[0].object) == 1050
	var speed: float = cb.missiles[0].velocity.length() if flying else 0.0
	await _frames(6)
	await _snap("spells_fireball")
	var booms := await _until_quiet(240)
	await _snap("spells_fireball_burst")
	_check("Shift+X casts a Fireball: object 1050 flies at 40 m/s (%.1f) with the spell's sound 10050" % speed,
		flying and absf(speed - 40.0) < 0.01 and g.sounds.heard.has(10050))
	_check("it bursts on the Goblin: explosion 1051 there, with sound 10051 (%s)" % [booms],
		booms.size() == 1 and booms[0].distance_to(herd.middle(gob)) < 1.5 and g.sounds.heard.has(10051))
	var lost: int = 500 - gob.hp
	_check("it takes 1-6 for each point of skill, 10-60 (%d), and the line says so (%s)" % [lost, g.last_message],
		lost >= 10 and lost <= 60 and g.last_message.begins_with("Fireball hits"))
	await _frames(90)
	var moved: Vector3 = gob.place - was
	var away: Vector3 = Vector3(was.x - from.x, 0.0, was.z - from.z).normalized()
	_check("the burst pushes it away from the party and the push dies away: %.2f m on, %.2f m aside, push now %.2f m/s" % [
		moved.dot(away), (moved - away * moved.dot(away)).length(), gob.push.length()],
		moved.dot(away) > 0.3 and moved.dot(away) < 2.0 and gob.push.length() < 0.1)
	_check("it stands on the ground again (%.2f m above it)" % (gob.place.y - g.level.on_ground(gob.place).y),
		absf(gob.place.y - g.level.on_ground(gob.place).y) < 0.15)


## A Weak caster's Fireball does a creature half the damage of the same roll (0x4318d4).
func _weak_caster() -> void:
	_ready_party()
	var gob = await _place_goblin(12.0, [])
	if gob == null:
		return
	var spot: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var look: Vector3 = g.player.camera.rotation
	var done: Array = []
	for weak in [false, true]:
		if weak:
			g.team.begin(4, g.team.WEAK, g.time)
		gob.hp = 500
		g.player.global_position = spot
		g.player.rotation = turn
		g.player.camera.rotation = look
		g.player.reset_physics_interpolation()
		await _frames(3)
		cb.rng.seed = 21
		g._unhandled_input(_key(KEY_X))
		await _until_quiet(240)
		done.append(500 - int(gob.hp))
	_check("Weak, Zoltan's Fireball does the %s half the damage of the same roll (%d, then %d)" % [gob.title, done[0], done[1]],
		done[0] >= 10 and done[1] == done[0] / 2)
	_ready_party()


func _place_goblin(metres: float, used: Array) -> RefCounted:
	var gob = _model("Goblin", metres, used)
	if gob == null:
		gob = _model("Peasant", metres, used)
	if not _check("New Sorpigal has a creature shown as a model with a skeleton, alone, to cast at", gob != null):
		return null
	await _frames(3)
	return gob


## A Goblin `metres` away that the party, once it stands still, aims at and has a clear
## shot at from where its missiles start, with nobody in the way and the ground well below.
## (Others may stand beside it: the Goblins here keep together.)
func _place_target(metres: float) -> RefCounted:
	var low := Vector3(0.0, cb.PARTY_HEIGHT / 3.0, 0.0)
	for gob in herd.all.filter(func(c) -> bool: return c.kind.get("name", "") == "Goblin" and herd.alive(c)):
		for turn in 16:
			var away := Vector3(sin(turn * TAU / 16.0), 0.0, cos(turn * TAU / 16.0))
			var spot: Vector3 = g.level.on_ground(gob.place + away * metres)
			if absf(spot.y - gob.place.y) > 1.0 or not g.level.sees(spot + low, herd.middle(gob)) \
					or herd.aimed(spot + low, herd.middle(gob)) != gob \
					or not _clears_ground(spot + low, herd.middle(gob)):
				continue
			_stand_at(spot, gob)
			await _frames(30)
			if g.player.global_position.distance_to(spot) < 0.3 and cb.picked() == gob \
					and g.level.sees(cb.party_shoots_from(), herd.middle(gob)):
				_check("New Sorpigal has a Goblin in the clear to shoot at, %.1f m off" % g.player.global_position.distance_to(gob.place), true)
				return gob
	_check("New Sorpigal has a Goblin in the clear to shoot at", false)
	return null


## The ground stays 0.2 m below the line a-b, looked at from above: a level ray goes
## through a steep bank of the high-resolution ground (level.sees() does), and a missile
## then stops inside it.
func _clears_ground(a: Vector3, b: Vector3) -> bool:
	var steps := ceili(a.distance_to(b) / 0.5)
	for i in steps:
		var p := a.lerp(b, float(i) / steps)
		var under: Dictionary = g.level.ray(p + Vector3(0.0, 8.0, 0.0), p - Vector3(0.0, 8.0, 0.0))
		if not under.is_empty() and under.position.y > p.y - 0.2:
			return false
	return true


func _ragdoll() -> void:
	_ready_party()
	var gob = await _place_goblin(10.0, [])
	if gob == null:
		return
	gob.hp = 1
	var gold := int(g.party.get("Gold", 0))
	g._unhandled_input(_key(KEY_X))
	await _until_quiet(240)
	var thrown: bool = gob.ragdoll != null and gob.trunk != null and not herd.alive(gob)
	var start: Vector3 = gob.trunk.global_position if thrown else Vector3.ZERO
	await _frames(20)
	await _snap("spells_ragdoll_flying")
	await _frames(220)
	await _snap("spells_ragdoll_lying")
	if not _check("the Fireball kills it, and it falls as a ragdoll, not with its death clip (body %s)" % gob.body, thrown):
		return
	var trunk: Vector3 = gob.trunk.global_position
	var ground: Vector3 = g.level.on_ground(trunk)
	_check("the ragdoll is thrown away from the burst and comes to rest on the ground: trunk %.2f m above it, %.2f m from where it was, moving %.2f m/s" % [
		trunk.y - ground.y, Vector2(trunk.x - start.x, trunk.z - start.z).length(), gob.trunk.linear_velocity.length()],
		trunk.y - ground.y < 0.6 and trunk.y - ground.y > -0.2 and gob.trunk.linear_velocity.length() < 0.5)
	_check("it is dead, and where it lies is where its trunk is (%.2f m apart)" % Vector2(gob.place.x - trunk.x, gob.place.z - trunk.z).length(),
		gob.state == herd.DEAD and Vector2(gob.place.x - trunk.x, gob.place.z - trunk.z).length() < 0.05)
	var size: Array = await _ragdoll_size(gob)
	_check("its limbs keep their length under the model's scale (thigh and shin %.3f of %.3f)" % [size[0], size[1]],
		size[1] > 0.0 and absf(size[0] - size[1]) < size[1] * 0.1)
	# Searched where it lies: the party walks up to it and clicks it, from 3 m.
	var away := Vector3(1.0, 0.0, 0.0)
	var spot: Vector3 = g.level.on_ground(gob.place + away * 3.0)
	g.player.global_position = spot + Vector3(0.0, 0.05, 0.0)
	g.player.rotation = Vector3(0.0, atan2(away.x, away.z), 0.0)
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()
	await _frames(3)
	var eye: Vector3 = g.player.camera.global_position
	var aim: Vector3 = gob.place + Vector3(0.0, 0.3, 0.0)
	g.player.camera.rotation.x = -atan2(eye.y - aim.y, Vector2(eye.x - aim.x, eye.z - aim.z).length())
	await _frames(2)
	await _snap("spells_ragdoll_close")
	g.use()
	_check("using the body where it lies searches it (%+d gold) and the body is gone" % (int(g.party.get("Gold", 0)) - gold),
		not herd.all.has(gob))


## The length of a thigh and a shin of the ragdoll's skin as drawn, and at rest in the model.
func _ragdoll_size(c) -> Array:
	var sk: Skeleton3D = c.ragdoll.get_parent()
	var up := -1
	var low := -1
	for b in sk.get_bone_count():
		if sk.get_bone_name(b).ends_with("LeftUpLeg"):
			up = b
		elif sk.get_bone_name(b).ends_with("LeftLeg"):
			low = b
	if up < 0 or low < 0:
		return [0.0, 0.0]
	var foot := -1
	for b in sk.get_bone_children(low):
		foot = b
	var drawn := [0.0]
	var measure := func() -> void:
		var a := sk.global_transform * sk.get_bone_global_pose(up).origin
		var b := sk.global_transform * sk.get_bone_global_pose(low).origin
		var f := sk.global_transform * sk.get_bone_global_pose(foot).origin
		drawn[0] = a.distance_to(b) + b.distance_to(f)
	sk.skeleton_updated.connect(measure, CONNECT_ONE_SHOT)
	await process_frame
	await process_frame
	var s := sk.global_transform.basis.get_scale().x
	var rest := (sk.get_bone_global_rest(up).origin.distance_to(sk.get_bone_global_rest(low).origin)
		+ sk.get_bone_global_rest(low).origin.distance_to(sk.get_bone_global_rest(foot).origin)) * s
	return [drawn[0], rest]


func _party_in_blast() -> void:
	_ready_party()
	var gob = await _place_goblin(2.0, [])
	if gob == null:
		return
	gob.hp = 500
	var t: RefCounted = g.team
	for m in t.members:
		m.hp = 200      # they live through it, so what it takes shows
	t.members[3].hp = 1     # but the fourth falls
	var cast: float = g.time
	g._unhandled_input(_key(KEY_X))
	await _until_quiet(120)
	var hurt: Array = t.members.slice(0, 3).map(func(m: Dictionary) -> int: return 200 - int(m.hp))
	_check("a Fireball that bursts 2 m from the party hurts every member too (%s)" % [hurt],
		hurt.all(func(h: int) -> bool: return h >= 10 and h <= 60))
	var fell: int = t.worst(4)
	var when: float = t.since(4, fell) if fell != t.GOOD else 0.0
	_check("the member it takes below 1 hit point falls Unconscious or Dead at the clock's time of the burst (%s at %.2f; cast at %.2f, now %.2f)" % [
		t.word(fell), when, cast, g.time], fell in [t.UNCONSCIOUS, t.DEAD] and when >= cast and when <= g.time)
	_ready_party()


func _meteors() -> void:
	_ready_party()
	var gob = await _place_goblin(30.0, [])
	if gob == null:
		return
	gob.hp = 5000
	var hp: int = gob.hp
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_Z))
	var count: int = cb.missiles.filter(func(mi) -> bool: return int(mi.object) == 1080).size()
	var high: float = cb.missiles.map(func(mi) -> float: return mi.at.y - gob.place.y).min() if count > 0 else 0.0
	var falling := false
	await _frames(30)
	await _snap("spells_meteors")
	for mi in cb.missiles:
		falling = falling or mi.velocity.y < -10.0
	var booms := await _until_quiet(600)
	await _snap("spells_meteors_burst")
	_check("Shift+Z: a Master's 16 meteors (object 1080), from at least 25 m above the target (%d, lowest %.1f m), with sound 10080" % [count, high],
		count == 16 and high >= 24.5 and g.sounds.heard.has(10080))
	_check("they fall faster on their way (gravity: more than 10 m/s down after half a second)", falling)
	var on_ground := booms.filter(func(p: Vector3) -> bool: return absf(p.y - g.level.on_ground(p).y) < 0.6)
	var near := booms.filter(func(p: Vector3) -> bool: return Vector2(p.x - gob.place.x, p.z - gob.place.z).length() < 8.0)
	_check("all 16 burst on the ground (%d), around the target (%d within 8 m), each with sound 10081" % [on_ground.size(), near.size()],
		booms.size() == 16 and on_ground.size() == 16 and near.size() == 16 and g.sounds.heard.has(10081))
	_check("the Goblin under them is hurt, 18 for each meteor that reaches it (%d)" % (hp - gob.hp),
		hp - gob.hp >= 18 and (hp - gob.hp) % 18 == 0)


func _creature_missile() -> void:
	var gob = herd.all.filter(func(c) -> bool: return herd.alive(c))[0]
	# Down onto the ground 4 m before the party, clear of its body (a bolt that meets the
	# party bursts there instead).
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var high: Vector3 = g.player.global_position + Vector3(ahead.x, 0.0, ahead.z).normalized() * 4.0 + Vector3(0.0, 2.0, 0.0)
	var wall: Dictionary = g.level.ray(high, high + Vector3(0.0, -10.0, 0.0))
	cb.launch(520, high, wall.get("position", high - Vector3(0.0, 10.0, 0.0)), {creature = gob, index = 0})
	var booms := await _until_quiet(120)
	_check("a creature's fire bolt (520) that hits the ground turns into its explosion (521) there (%s)" % [booms],
		booms.size() == 1 and booms[0].distance_to(wall.get("position", Vector3.INF)) < 0.5)


## Roderick, who starts with Spirit Arrow alone, casts it as a player does: C opens the
## Spellbook at the Spirit page, a click selects the spell, the next one casts it.
func _spirit_arrow() -> void:
	_ready_party()
	var gob = await _place_target(8.0)
	if gob == null or not _check("the build has the Spellbook", g.get("spellbook") != null):
		return
	gob.hp = 500
	var m: Dictionary = g.team.members[RODERICK - 1]
	m.sp = 7
	g.team.choose(RODERICK)
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_C, false))
	_check("C opens the Spellbook at %s's %s page, which shows %s; the world stands still" % [
		m.name, g.spellbook.school_name(), g.spellbook.shown()],
		g.spellbook.visible and g.spellbook.school_name() == "Spirit" and g.spellbook.shown() == ["Spirit Arrow"]
		and g._world.process_mode == Node.PROCESS_MODE_DISABLED)
	_click_book(SPIRIT_ARROW_AT)
	_check("a click on Spirit Arrow selects it: the book stays open and nothing is cast",
		g.spellbook.visible and g.spellbook.selected == 45 and cb.missiles.is_empty() and int(m.sp) == 7)
	_click_book(SPIRIT_ARROW_AT)
	_check("a second click closes the book and casts it: 7 spell points to %d, recovery of %.0f" % [m.sp, m.recovery / POINT],
		not g.spellbook.visible and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and int(m.sp) == 6 and is_equal_approx(m.recovery / POINT, 90.0))
	_check("object 5000 flies, at 40 m/s, with the spell's sound 14000 (%s)" % [g.sounds.heard],
		cb.missiles.size() == 1 and int(cb.missiles[0].object) == 5000
		and absf(cb.missiles[0].velocity.length() - 40.0) < 0.01 and g.sounds.heard.has(14000))
	await _until_quiet(120)
	# What it does to the Goblin, over many casts: AC 6, no resistance.  Roderick's Accuracy
	# 15 and Spirit Magic 1 hit it with 22 of 38 rolls from this near.
	var was: Vector3 = gob.place
	var hits: Array = []
	var misses := 0
	var said := true
	var sounded := true
	for i in 40:
		await _cast_at(gob, was)
		var lost: int = 500 - gob.hp
		sounded = sounded and g.sounds.heard.has(14001)
		if lost > 0:
			hits.append(lost)
			said = said and g.last_message == "Spirit Arrow hits Goblin for %d points" % lost
		else:
			misses += 1
			said = said and g.last_message == ""
	_check("of 40, %d hit and %d miss (22 in 38 should hit)" % [hits.size(), misses], hits.size() >= 13 and hits.size() <= 33)
	_check("a hit does 1-6 (%s), and the status bar says so in the game's words; a miss does and says nothing" % [hits],
		hits.min() == 1 and hits.max() == 6 and said)
	_check("wherever it stops it is gone with sound 14001, and no explosion", sounded and cb.bursts.is_empty())
	var resist: Dictionary = herd.kind(gob).resist
	resist.magic = 200
	var hurt := 0
	for i in 12:
		await _cast_at(gob, was)
		hurt += 500 - gob.hp
	_check("a creature immune to Magic takes nothing (%d in 12 casts)" % hurt, hurt == 0 and g.last_message == "")
	resist.magic = 100
	hurt = 0
	for i in 24:
		await _cast_at(gob, was)
		hurt += 500 - gob.hp
	# Each hit is halved up to four times, each time with 100 rolls in 130: 16 on average, where 49 is without.
	_check("a resistance of 100 takes most of it away (%d in 24 casts)" % hurt, hurt > 0 and hurt < 35)
	resist.magic = 0
	# From afar it hits as often: the game's range classes are not for the party's spells.
	gob = await _place_target(30.0)
	if gob == null:
		return
	was = gob.place
	var far := 0
	for i in 16:
		await _cast_at(gob, was)
		far += int(gob.hp < 500)
	_check("from 30 m it hits as often as from 8 m (%d of 16)" % far, far >= 4 and far <= 14)


## Roderick, ready and with his 7 points, casts Spirit Arrow from the Spellbook at `gob`,
## which has 500 hit points and stands at `place`; wait until it has landed.
func _cast_at(gob: RefCounted, place: Vector3) -> void:
	gob.place = place
	gob.push = Vector3.ZERO
	gob.hp = 500
	_cast_with(7)
	await _until_quiet(120)


## What stops a cast from the Spellbook, and what one costs at each mastery.
func _refusals() -> void:
	_ready_party()
	var m: Dictionary = g.team.members[RODERICK - 1]
	# [mastery of Spirit Magic, spell points before, after, recovery]: MM6.exe's table (0x4bdd6e)
	for row in [[0, 1, 0, 90.0], [1, 7, 6, 80.0], [2, 0, 0, 80.0]]:
		m.skills[16] = [1, row[0]]
		_cast_with(row[1])
		_check("at %s it costs %d spell points and a recovery of %.0f" % [["Normal", "Expert", "Master"][row[0]], row[1] - m.sp, m.recovery / POINT],
			cb.missiles.size() == 1 and int(m.sp) == row[2] and is_equal_approx(m.recovery / POINT, row[3]))
		await _until_quiet(240)
	m.skills[16] = [1, 0]
	_cast_with(0)
	_check("with no spell points nothing is cast and nothing spent, and the status bar says \"%s\" (%d points, recovery %.0f)" % [
		g.last_message, m.sp, m.recovery / POINT],
		not g.spellbook.visible and cb.missiles.is_empty() and int(m.sp) == 0 and m.recovery == 0.0
		and g.team.selected == RODERICK and g.last_message == "Not enough spell points" and not g.sounds.heard.has(14000))
	m.sp = 7
	for who in [["recovering", -1, 1.0], ["asleep", g.team.ASLEEP, 0.0], ["unconscious", g.team.UNCONSCIOUS, 0.0],
			["dead", g.team.DEAD, 0.0]]:
		g.team.cure(RODERICK)
		if who[1] >= 0:
			g.team.begin(RODERICK, who[1], g.time)
		m.recovery = who[2]
		g.team.selected = RODERICK
		g._unhandled_input(_key(KEY_C, false))
		_check("a member who is %s cannot cast: the Spellbook stays shut" % who[0],
			not g.spellbook.visible and not g.spells.member_casts(RODERICK, 45) and cb.missiles.is_empty() and int(m.sp) == 7)
	_ready_party()
	# Zoltan's Torch Light, the first spell of the Fire page (198, 32), is not built yet.
	var zoltan: Dictionary = g.team.members[3]
	zoltan.sp = 22
	g.team.choose(4)
	g._unhandled_input(_key(KEY_C, false))
	_click_book(Vector2(248.0, 62.0))
	_click_book(Vector2(248.0, 62.0))
	_check("a spell the viewer does not have yet costs nothing and says so (%s)" % g.last_message,
		not g.spellbook.visible and int(zoltan.sp) == 22 and zoltan.recovery == 0.0 and g.last_message.begins_with("Torch Light"))


## Roderick, ready and with `points` spell points, chooses Spirit Arrow in the Spellbook.
func _cast_with(points: int) -> void:
	var m: Dictionary = g.team.members[RODERICK - 1]
	m.sp = points
	m.recovery = 0.0
	g.team.choose(RODERICK)
	g.sounds.heard.clear()
	g.last_message = ""
	g._unhandled_input(_key(KEY_C, false))
	_click_book(SPIRIT_ARROW_AT)
	_click_book(SPIRIT_ARROW_AT)


func _indoors() -> void:
	g.enter("d01", {})
	var waited := 0
	while (g.level == null or not g.level.inside or not g.level.populated) and waited < 600:
		await physics_frame
		waited += 1
	herd = g.level.herd
	_ready_party()
	g._unhandled_input(_key(KEY_Z))
	_check("indoors (Goblinwatch) Shift+Z casts nothing and says the game's line (%s)" % g.last_message,
		cb.missiles.is_empty() and g.last_message == "Can't cast Meteor Shower indoors!")
	g._unhandled_input(_key(KEY_X))
	_check("indoors a Fireball still flies", cb.missiles.size() == 1)
	await _until_quiet(240)
