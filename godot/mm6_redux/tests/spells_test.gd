extends SceneTree
## Casts the spells that are built from the Spellbook, as a player does, in New Sorpigal and
## in Goblinwatch, and checks what the game makes of them (spells.gd; combat.gd, "spells";
## docs/FORMATS.md, "Spells").  First what Shift+K teaches the members.  Then, with Zoltan a
## Master of Fire at 10: a Fireball bursts on the creature it is cast at, hurts it and pushes
## it away, and hurts the party too when it bursts near it; an explosion that kills a model
## creature throws it down as a ragdoll that comes to rest on the ground and can be
## searched; a Meteor Shower drops 16 meteors that fall through creatures and burst on the
## ground; what each of Fire's eight attack spells costs at each mastery, what flies, whom
## it hurts and how much, and where the game refuses it.  And Roderick's own Spirit Arrow,
## what it does, and what stops it; the same as his quick spell, set in the Spellbook, which
## F casts until his points are gone and Ctrl+click casts at a creature; and a creature's
## fire bolt that hits the ground.
##
##   Godot --headless --fixed-fps 60 --path godot/mm6_redux -s tests/spells_test.gd [-- --pictures <dir>] [--only <parts>]
##
## `--only` runs some of its parts, by the names in PARTS with commas between, for a first
## look or to run the parts side by side; each starts from the same random seed.
## With a window instead of --headless and `--pictures <dir>` it also saves pictures of the
## fireball, the explosion, the ragdoll and the meteors.  Exits non-zero if a check fails.

const Level := preload("res://level.gd")
const Creatures := preload("res://creatures.gd")
const PARTS := ["learning", "fireball", "weak_caster", "ragdoll", "blast", "meteors", "bolt", "spirit_arrow", "refusals",
	"costs", "flame_arrow", "one_target", "ring", "fire_blast", "quick_spell", "ctrl_click",
	"indoors"]
const ZOLTAN := 4           # the Sorcerer: Fire at 1, Normal, and Torch Light, until Shift+K
const RODERICK := 1         # the member who starts with Spirit Arrow, and with 7 spell points
const ALEXIS := 2           # the Archer: Wizard Eye, and a bow
const SPIRIT_ARROW_AT := Vector2(245.0, 57.0)      # the middle of its picture on the Spirit page (195, 27, 100 x 60; MM6.exe 0x4bc75c)
const QUICK_TAB := Vector2(328.0, 340.0)    # the middle of the Set Quick Spell tab (301, 332, 55 x 17; MM6.exe 0x40ce30)
const WIZARD_EYE_AT := Vector2(248.0, 62.0)    # the middle of its picture on the Air page (0x4bc75c, 0x4bc90c)
const BLESS_AT := Vector2(378.0, 62.0)      # the middle of its picture on the Spirit page (0x4bc75c, 0x4bc90c)
const TORCH_LIGHT_AT := Vector2(248.0, 62.0)   # and of Torch Light's on the Fire page
const EMBLEM := Vector2(111.0, 59.0)        # the middle of the Spirit page's emblem (48, 18, 126 x 82; 0x40ce30)
const MASTERIES := ["Normal", "Expert", "Master"]
const FIRE_TAB := Vector2(435.0, 30.0)      # the middle of the first tab (410, 13, 50 x 34)
# The middle of each spell's picture on the Fire page (100 x 60; MM6.exe 0x4bc75c, 0x4bc90c).
const FIRE_AT := {2: Vector2(363.0, 62.0), 4: Vector2(233.0, 137.0), 6: Vector2(118.0, 212.0), 7: Vector2(248.0, 212.0),
	8: Vector2(362.0, 212.0), 9: Vector2(106.0, 284.0), 10: Vector2(248.0, 287.0), 11: Vector2(378.0, 287.0)}
const FIRE_NAMES := {2: "Flame Arrow", 4: "Fire Bolt", 6: "Fireball", 7: "Ring of Fire", 8: "Fire Blast", 9: "Meteor Shower",
	10: "Inferno", 11: "Incinerate"}
# What each costs, [spell points, recovery] at Normal, Expert and Master (MM6.exe 0x4bdd6e),
const FIRE_COSTS := {2: [[2, 100], [1, 90], [0, 80]], 4: [[4, 110], [4, 100], [4, 90]], 6: [[8, 110], [8, 100], [8, 90]],
	7: [[10, 110], [10, 100], [10, 90]], 8: [[15, 110], [15, 90], [15, 70]], 9: [[20, 120], [20, 110], [20, 100]],
	10: [[25, 140], [25, 120], [25, 100]], 11: [[30, 150], [30, 130], [30, 110]]}
# and how many missiles it sends at each.
const FIRE_MISSILES := {2: [1, 1, 1], 4: [1, 1, 1], 6: [1, 1, 1], 7: [0, 0, 0], 8: [3, 5, 7], 9: [8, 12, 16], 10: [0, 0, 0], 11: [1, 1, 1]}
const FLIGHT := 480       # frames: longer than any missile flies, 768 ticks or 6 seconds, and its explosion lasts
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
	g.daylight_held = true       # its pictures show the world at every hour
	g.set_music(false)
	if g.sounds != null:
		g.sounds.silent = true
	create_timer(900.0).timeout.connect(func() -> void:
		print("SPELLS timed out")
		quit(2))
	var waited := 0
	while (g.level == null or not g.level.populated) and waited < 600:
		await physics_frame
		waited += 1
	herd = g.level.herd
	cb = g.combat
	var does := {learning = _learning, fireball = _fireball, weak_caster = _weak_caster, ragdoll = _ragdoll, blast = _party_in_blast,
		meteors = _meteors, bolt = _creature_missile, spirit_arrow = _spirit_arrow, refusals = _refusals,
		costs = _costs, flame_arrow = _flame_arrow, one_target = _one_target, ring = _ring, fire_blast = _fire_blast,
		quick_spell = _quick_spell, ctrl_click = _ctrl_click, indoors = _indoors}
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


## Press Shift+K until the members have learnt their schools' spells at `mastery`, 0 Normal,
## 1 Expert or 2 Master, at skill 10; -1: until they have the record they started with.
func _learn(mastery: int) -> void:
	for press in 4:
		if g.team.learned == mastery:
			return
		g._unhandled_input(_key(KEY_K))


## Shift+K: each press teaches every member all the spells of the schools its class can
## learn, at skill 10, Normal, then Expert, then Master, with the spell points for any of
## them; the fourth brings back the record the game starts with.
func _learning() -> void:
	var own: Array = g.team.members.map(func(m: Dictionary) -> Dictionary: return m.duplicate(true))
	# Which schools (0 Fire ... 8 Dark) a Paladin, an Archer, a Cleric and a Sorcerer can learn.
	var schools := [[4, 5, 6], [0, 1, 2, 3], [4, 5, 6, 7, 8], [0, 1, 2, 3, 7, 8]]
	for press in 3:
		g._unhandled_input(_key(KEY_K))
		var word: String = MASTERIES[press]
		var right := true
		for n in 4:
			var m: Dictionary = g.team.members[n]
			for school in 9:
				var can: bool = schools[n].has(school)
				right = right and m.skills[12 + school].map(func(v) -> int: return int(v)) == ([10, press] if can else [0, 0])
				for k in range(1, 12):
					right = right and m.spells.has(school * 11 + k) == can
			right = right and int(m.full_sp) == int(own[n].full_sp) + 200 and int(m.sp) == int(m.full_sp)
			right = right and m.skills.slice(0, 12) == own[n].skills.slice(0, 12) and m.skills.slice(21) == own[n].skills.slice(21)
		_check("press %d of Shift+K: every member knows all the spells of its class's schools at %s 10, with 200 spell points more, and the status bar says so (%s)" % [
			press + 1, word, g.last_message], right and g.last_message.contains(word + " 10"))
	g._unhandled_input(_key(KEY_K))
	_check("the fourth press brings back the record they started with (%s)" % g.last_message, range(4).all(func(n: int) -> bool:
		return ["skills", "spells", "bonus", "full_sp", "sp"].all(func(k: String) -> bool: return g.team.members[n][k] == own[n][k])))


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


## Everyone lives through the spells of the checks that follow.
func _sturdy() -> void:
	for c in herd.all:
		if herd.alive(c):
			c.hp = 5000
	for m in g.team.members:
		m.hp = 5000


## Zoltan, ready and with all his spell points, casts Fire's spell `spell` as a player does: C,
## a click on the Fire page's tab, and two on the spell.
func _cast_fire(spell: int) -> void:
	var m: Dictionary = g.team.members[ZOLTAN - 1]
	m.sp = m.full_sp
	m.recovery = 0.0
	g.team.choose(ZOLTAN)
	g.sounds.heard.clear()
	g.last_message = ""
	g._unhandled_input(_key(KEY_C, false))
	_click_book(FIRE_TAB)
	_click_book(FIRE_AT[spell])
	_click_book(FIRE_AT[spell])


## Wait until the missiles of the cast are gone and their explosions shown; the objects
## of every explosion that appeared, with where.
func _until_quiet(limit: int, each := Callable()) -> Array:
	var seen := {}
	var out: Array = []
	var waited := 0
	while (not cb.missiles.is_empty() or not cb.bursts.is_empty()) and waited < limit:
		for b in cb.bursts:
			if is_instance_valid(b.node) and not seen.has(b.node):
				seen[b.node] = true
				out.append(b.node.global_position)
				if each.is_valid():
					each.call(b.node.global_position)
		await physics_frame
		waited += 1
	return out


func _fireball() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_goblin(12.0, [])
	if gob == null:
		return
	gob.hp = 500        # it lives through it, to be pushed
	var was: Vector3 = gob.place
	var from: Vector3 = g.player.global_position
	_cast_fire(6)
	var flying: bool = cb.missiles.size() == 1 and int(cb.missiles[0].object) == 1050
	var speed: float = cb.missiles[0].velocity.length() if flying else 0.0
	await _frames(6)
	await _snap("spells_fireball")
	var booms := await _until_quiet(FLIGHT)
	await _snap("spells_fireball_burst")
	_check("Zoltan casts a Fireball: object 1050 flies at 40 m/s (%.1f) with the spell's sound 10050" % speed,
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
	_learn(2)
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
		_cast_fire(6)
		await _until_quiet(FLIGHT)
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
	_learn(2)
	var gob = await _place_goblin(10.0, [])
	if gob == null:
		return
	gob.hp = 1
	var gold := int(g.party.get("Gold", 0))
	_cast_fire(6)
	await _until_quiet(FLIGHT)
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
	_learn(2)
	var gob = await _place_goblin(2.0, [])
	if gob == null:
		return
	gob.hp = 500
	var t: RefCounted = g.team
	for m in t.members:
		m.hp = 200      # they live through it, so what it takes shows
	t.members[3].hp = 1     # but the fourth falls
	var cast: float = g.time
	_cast_fire(6)
	await _until_quiet(FLIGHT)
	var hurt: Array = t.members.slice(0, 3).map(func(m: Dictionary) -> int: return 200 - int(m.hp))
	_check("a Fireball that bursts 2 m from the party hurts every member too (%s)" % [hurt],
		hurt.all(func(h: int) -> bool: return h >= 10 and h <= 60))
	var fell: int = t.worst(4)
	var when: float = t.since(4, fell) if fell != t.GOOD else 0.0
	_check("the member it takes below 1 hit point falls Unconscious or Dead at the clock's time of the burst (%s at %.2f; cast at %.2f, now %.2f)" % [
		t.word(fell), when, cast, g.time], fell in [t.UNCONSCIOUS, t.DEAD] and when >= cast and when <= g.time)
	# Serena resists Fire: of twenty bursts she takes a quarter, more or less (0x47f670).
	_ready_party()
	t.members[2].resistances[g.team.rules.resistances.find("Fire")] = 255
	for m in t.members:
		m.hp = 5000
	for k in 20:
		cb._burst({object = 1050, spell = 6, skill = 10, member = ZOLTAN}, gob.place)
	var lost: Array = t.members.map(func(m: Dictionary) -> int: return 5000 - int(m.hp))
	_check("with Fire resistance 255 Serena takes less than half of what each of the others does from twenty bursts (%s)" % [lost],
		lost[2] > 0 and [0, 1, 3].all(func(k: int) -> bool: return lost[k] >= 200 and lost[k] <= 1200 and lost[2] * 2 < lost[k]))
	cb.clear()
	_ready_party()


func _meteors() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_goblin(30.0, [])
	if gob == null:
		return
	gob.hp = 5000
	var hp: int = gob.hp
	_cast_fire(9)
	var count: int = cb.missiles.filter(func(mi) -> bool: return int(mi.object) == 1080).size()
	var high: float = cb.missiles.map(func(mi) -> float: return mi.at.y - gob.place.y).min() if count > 0 else 0.0
	var falling := false
	await _frames(30)
	await _snap("spells_meteors")
	for mi in cb.missiles:
		falling = falling or mi.velocity.y < -10.0
	var gaps: Array = []        # from each burst to the edge of its reach, from the Goblin then; below 0 within it
	var booms := await _until_quiet(600, func(at: Vector3) -> void:
		gaps.append(herd.middle(gob).distance_to(at) - 5.12 - float(gob.radius)))
	await _snap("spells_meteors_burst")
	_check("Meteor Shower: a Master's 16 meteors (object 1080), from at least 25 m above the target (%d, lowest %.1f m), with sound 10080" % [count, high],
		count == 16 and high >= 24.5 and g.sounds.heard.has(10080))
	_check("they fall faster on their way (gravity: more than 10 m/s down after half a second)", falling)
	var on_ground := booms.filter(func(p: Vector3) -> bool: return absf(p.y - g.level.on_ground(p).y) < 0.6)
	var near := booms.filter(func(p: Vector3) -> bool: return Vector2(p.x - gob.place.x, p.z - gob.place.z).length() < 8.0)
	_check("all 16 burst on the ground (%d), around the target (%d within 8 m), each with sound 10081" % [on_ground.size(), near.size()],
		booms.size() == 16 and on_ground.size() == 16 and near.size() == 16 and g.sounds.heard.has(10081))
	# (Each hit pushes it, so whether one at the very edge of the reach counts is not sure.)
	var inside := gaps.filter(func(gap: float) -> bool: return gap < -0.5).size()
	var edge := gaps.filter(func(gap: float) -> bool: return gap < 0.5).size()
	_check("the Goblin under them is hurt, 18 for each meteor that bursts within its reach (%d, %d within it, %d more at its edge)" % [hp - gob.hp, inside, edge - inside],
		inside > 0 and (hp - gob.hp) % 18 == 0 and hp - gob.hp >= 18 * inside and hp - gob.hp <= 18 * edge)
	# With nobody in view they fall 2048 units before the party, though it looks at the sky.
	_ready_party()
	g.player.camera.rotation.x = 1.4
	await _frames(3)
	var nobody: bool = cb.picked() == null
	_cast_fire(9)
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var first: Vector3 = cb.missiles[0].at - g.player.global_position if not cb.missiles.is_empty() else Vector3.ZERO
	_check("cast at nobody they fall 20.48 m before the party (%.2f m, %.2f m aside)" % [first.dot(ahead), (first - ahead * first.dot(ahead)).x],
		nobody and absf(first.dot(ahead) - 20.48) < 0.01 and Vector2(first.x, first.z).distance_to(Vector2(ahead.x, ahead.z) * 20.48) < 0.01)
	await _until_quiet(600)


func _creature_missile() -> void:
	var gob = herd.all.filter(func(c) -> bool: return herd.alive(c))[0]
	# Down onto the ground 4 m before the party, clear of its body (a bolt that meets the
	# party bursts there instead).
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var high: Vector3 = g.player.global_position + Vector3(ahead.x, 0.0, ahead.z).normalized() * 4.0 + Vector3(0.0, 2.0, 0.0)
	var wall: Dictionary = g.level.ray(high, high + Vector3(0.0, -10.0, 0.0))
	cb.launch(520, high, wall.get("position", high - Vector3(0.0, 10.0, 0.0)), {creature = gob, index = 0})
	var booms := await _until_quiet(FLIGHT)
	_check("a creature's fire bolt (520) that hits the ground turns into its explosion (521) there (%s)" % [booms],
		booms.size() == 1 and booms[0].distance_to(wall.get("position", Vector3.INF)) < 0.5)


## Roderick, who starts with Spirit Arrow alone, casts it as a player does: C opens the
## Spellbook at the Spirit page, a click selects the spell, the next one casts it.
func _spirit_arrow() -> void:
	_ready_party()
	_learn(-1)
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
	await _until_quiet(FLIGHT)
	# What it does to the Goblin, over many casts: AC 6, no resistance.  Roderick's Accuracy
	# 15 and Spirit Magic 1 hit it with 22 of 38 rolls from this near.
	var was: Vector3 = gob.place
	var hits: Array = []
	var misses := 0
	var said := true
	var sounded := true
	var booms := 0
	for i in 40:
		booms += (await _cast_at(gob, was)).size()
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
	_check("wherever it stops it is gone with sound 14001, and no explosion (%d)" % booms, sounded and booms == 0)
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
## which has 500 hit points and stands at `place`; wait until it has landed.  The places of
## the explosions, if any.
func _cast_at(gob: RefCounted, place: Vector3) -> Array:
	gob.place = place
	gob.push = Vector3.ZERO
	gob.hp = 500
	_cast_with(7)
	return await _until_quiet(FLIGHT)


## What stops a cast from the Spellbook, and what one costs at each mastery.
func _refusals() -> void:
	_ready_party()
	_learn(-1)
	var m: Dictionary = g.team.members[RODERICK - 1]
	# [mastery of Spirit Magic, spell points before, after, recovery]: MM6.exe's table (0x4bdd6e)
	for row in [[0, 1, 0, 90.0], [1, 7, 6, 80.0], [2, 0, 0, 80.0]]:
		m.skills[16] = [1, row[0]]
		_cast_with(row[1])
		_check("at %s it costs %d spell points and a recovery of %.0f" % [MASTERIES[row[0]], row[1] - m.sp, m.recovery / POINT],
			cb.missiles.size() == 1 and int(m.sp) == row[2] and is_equal_approx(m.recovery / POINT, row[3]))
		await _until_quiet(FLIGHT)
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


## The sound of Fire's `spell` when it is cast; the next one is its missile's where it stops.
func _sound(spell: int) -> int:
	return 10000 + 10 * (spell - 1)


## What `spell` costs Zoltan at `mastery`, and how many missiles it sends.
func _cost(spell: int, mastery: int) -> void:
	_learn(mastery)
	_cast_fire(spell)
	var m: Dictionary = g.team.members[ZOLTAN - 1]
	var costs: Array = FIRE_COSTS[spell][mastery]
	_check("%s at %s costs %d spell points and a recovery of %.0f, with %d missiles and sound %d" % [FIRE_NAMES[spell],
		MASTERIES[mastery], m.full_sp - m.sp, m.recovery / POINT, cb.missiles.size(), _sound(spell)],
		int(m.full_sp) - int(m.sp) == costs[0] and is_equal_approx(m.recovery / POINT, costs[1])
		and cb.missiles.size() == FIRE_MISSILES[spell][mastery] and g.sounds.heard.has(_sound(spell)))


## What each of Fire's attack spells costs at each mastery, and that Inferno is refused
## outdoors (its costs are _indoors()').
func _costs() -> void:
	_ready_party()
	for spell in [2, 4, 6, 7, 8, 9, 11]:
		for mastery in 3:
			_sturdy()
			_cost(spell, mastery)
			await _until_quiet(600)
	_refused(10, "Can't cast Inferno outdoors!")
	_ready_party()


## Zoltan's `spell` is refused with `line` and the sound of a failed spell, and costs nothing.
func _refused(spell: int, line: String) -> void:
	_cast_fire(spell)
	var m: Dictionary = g.team.members[ZOLTAN - 1]
	_check("%s is refused (%s) with sound 209, and costs neither spell points nor recovery" % [FIRE_NAMES[spell], g.last_message],
		g.last_message == line and g.sounds.heard.has(209) and not g.sounds.heard.has(_sound(spell))
		and cb.missiles.is_empty() and cb.bursts.is_empty() and int(m.sp) == int(m.full_sp) and m.recovery == 0.0)


## Flame Arrow must roll to hit, as Spirit Arrow does, and does 1-8 whatever the skill.
func _flame_arrow() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	_sturdy()
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	# Zoltan's Accuracy 13 adds nothing and his skill 50: 65 of 90 rolls hit armour class 60.
	kind.ac = 60
	kind.resist.fire = 0
	var was: Vector3 = gob.place
	var hits: Array = []
	var misses := 0
	var flew := true
	for i in 40:
		gob.place = was
		gob.hp = 5000
		_cast_fire(2)
		flew = flew and cb.missiles.size() == 1 and int(cb.missiles[0].object) == 1010 and absf(cb.missiles[0].velocity.length() - 35.0) < 0.01
		flew = (await _until_quiet(FLIGHT)).is_empty() and flew and g.sounds.heard.has(10011)
		if gob.hp < 5000:
			hits.append(5000 - int(gob.hp))
		else:
			misses += 1
	_check("Flame Arrow is object 1010 at 35 m/s, and is gone where it stops with sound 10011 and no explosion", flew)
	_check("of 40 at armour class 60, %d hit and %d miss (65 in 90 should hit)" % [hits.size(), misses], hits.size() >= 20 and misses >= 3)
	_check("a hit does 1-8 at skill 10 (%s)" % [hits], hits.min() >= 1 and hits.max() <= 8 and hits.max() > 4)
	kind.ac = 0
	await _spares(2, gob, was)
	kind.merge(keep, true)
	_ready_party()


## Fire's `spell` hurts `gob`, at `place`, but once it is immune to Fire the same casts do
## nothing to it.
func _spares(spell: int, gob: RefCounted, place: Vector3) -> void:
	var resist: Dictionary = herd.kind(gob).resist
	var lost: Array = []
	for fire in [0, 200, 200]:
		resist.fire = fire
		gob.place = place
		gob.hp = 5000
		_cast_fire(spell)
		await _until_quiet(600)
		lost.append(5000 - int(gob.hp))
	_check("%s does nothing to a creature immune to Fire (%d before it was, then %d and %d)" % [FIRE_NAMES[spell], lost[0], lost[1], lost[2]],
		lost[0] > 0 and lost[1] == 0 and lost[2] == 0)


## Fire Bolt and Incinerate: one missile that always hits, and hurts the one creature it
## stops on.  And neither they nor a Fireball or a meteor hurt a creature immune to Fire.
func _one_target() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var beside: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and herd.kind(c) == herd.kind(gob))[0]
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.ac = 200
	kind.resist.fire = 0
	var was: Vector3 = gob.place
	var ahead: Vector3 = -g.player.global_transform.basis.z
	# [spell, object, what it does at skill 10: least, most, on average, its explosion shows]
	for row in [[4, 1030, 10, 40, 25.0, true], [11, 1100, 25, 165, 95.0, false]]:
		var did: Array = []
		var flew := true
		var shown := true
		_sturdy()
		for i in 12:
			gob.place = was
			gob.hp = 5000
			beside.place = was + ahead * 1.5
			beside.hp = 5000
			_cast_fire(row[0])
			flew = flew and cb.missiles.size() == 1 and int(cb.missiles[0].object) == row[1] and absf(cb.missiles[0].velocity.length() - 40.0) < 0.01
			var booms := await _until_quiet(FLIGHT)
			shown = shown and booms.size() == int(row[5]) and (booms.is_empty() or booms[0].distance_to(herd.middle(gob)) < 1.5)
			did.append(5000 - int(gob.hp))
		var mean: float = did.reduce(func(a: int, b: int) -> int: return a + b, 0) / 12.0
		_check("%s is object %d at 40 m/s; where it stops it %s, with sound %d" % [FIRE_NAMES[row[0]], row[1],
			"turns into its explosion" if row[5] else "is gone without an explosion", _sound(row[0]) + 1],
			flew and shown and g.sounds.heard.has(_sound(row[0]) + 1))
		_check("it always hits, armour class 200 or not, and does %d-%d at skill 10 (%s, %.1f on average)" % [row[2], row[3], did, mean],
			did.min() >= row[2] and did.max() <= row[3] and absf(mean - row[4]) < row[4] * 0.15)
		_check("the creature behind it and the party are unhurt", beside.hp == 5000
			and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
	for spell in [4, 6, 9, 11]:
		await _spares(spell, gob, was)
	kind.merge(keep, true)
	_ready_party()


## Ring of Fire strikes everyone within 512 units of the party at Normal and 1024 from
## Expert, seen or not, for 6 + the skill, and not the party.
func _ring() -> void:
	_ready_party()
	var near = await _place_target(8.0)
	if near == null:
		return
	var kind: Dictionary = herd.kind(near)
	var keep := kind.duplicate(true)
	kind.resist.fire = 0
	var others: Array = herd.all.filter(func(c) -> bool: return c != near and herd.alive(c) and herd.kind(c) == kind)
	var behind: RefCounted = others[0]
	var far: RefCounted = others[1]
	var party: Vector3 = g.player.global_position
	var ahead: Vector3 = -g.player.global_transform.basis.z
	for mastery in 3:
		_learn(mastery)
		_sturdy()
		behind.place = g.level.on_ground(party - ahead * 3.5)
		near.place = g.level.on_ground(party + ahead * 7.0)
		far.place = g.level.on_ground(party + ahead * 13.0)
		_cast_fire(7)
		var lost := [behind, near, far].map(func(c) -> int: return 5000 - int(c.hp))
		var hurt: Array = herd.all.filter(func(c) -> bool: return herd.alive(c) and c.hp < 5000)
		var at: Array = cb.bursts.map(func(b) -> Vector3: return b.node.position)
		_check("Ring of Fire at %s does 16 to the one 3.5 m behind the party and %s to the one 7 m ahead, not to the one 13 m ahead (%s)" % [
			MASTERIES[mastery], "16" if mastery > 0 else "nothing", lost], lost == [16, 16 if mastery > 0 else 0, 0])
		_check("an explosion shows at each of the %d it strikes, 0.8 of its height up, and the party is unhurt" % hurt.size(),
			at.size() == hurt.size() and hurt.all(func(c) -> bool: return at.any(func(p: Vector3) -> bool:
				return p.distance_to(c.place + Vector3(0.0, 0.8 * float(c.rec.height), 0.0)) < 0.01))
			and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
		await _snap("spells_ring_of_fire")
		await _until_quiet(FLIGHT)
	await _spares(7, near, near.place)
	kind.merge(keep, true)
	_ready_party()


## Fire Blast: 3, 5 or 7 missiles by mastery, evenly over 60 degrees about the way the party
## looks, whoever else is in view; each 4 and 1-3 for each point of skill.
func _fire_blast() -> void:
	_ready_party()
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.resist.fire = 0
	var was: Vector3 = gob.place
	var to: Vector3 = herd.middle(gob) - cb.party_shoots_from()
	var level_with := atan2(to.y, Vector2(to.x, to.z).length())       # the missiles fly at its middle
	var turn: float = g.player.rotation.y
	for mastery in 3:
		_learn(mastery)
		_sturdy()
		g.player.rotation.y = turn + deg_to_rad(4.0)        # the Goblin is in view, but not where the party looks
		g.player.camera.rotation.x = level_with
		_cast_fire(8)
		var fan: Array = []
		var flew := true
		for mi in cb.missiles:
			fan.append(snappedf(rad_to_deg(angle_difference(g.player.rotation.y, atan2(-mi.velocity.x, -mi.velocity.z))), 0.1))
			flew = flew and int(mi.object) == 1070 and absf(mi.velocity.length() - 40.0) < 0.01 \
				and absf(asin(mi.velocity.normalized().y) - level_with) < 0.001
		fan.sort()
		var even: Array = [[-30.0, 0.0, 30.0], [-30.0, -15.0, 0.0, 15.0, 30.0], [-30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 30.0]][mastery]
		_check("Fire Blast at %s sends %d missiles, object 1070 at 40 m/s, evenly over 60 degrees about where the party looks (%s)" % [
			MASTERIES[mastery], fan.size(), fan],
			flew and fan.size() == even.size() and range(fan.size()).all(func(k: int) -> bool: return absf(fan[k] - even[k]) < 1.0))
		await _frames(6)
		await _snap("spells_fire_blast")
		await _until_quiet(FLIGHT)
	g.player.rotation.y = turn
	var did: Array = []
	for i in 12:
		gob.place = was
		gob.hp = 5000
		_cast_fire(8)
		await _until_quiet(FLIGHT)
		did.append(5000 - int(gob.hp))
	var mean: float = did.reduce(func(a: int, b: int) -> int: return a + b, 0) / 12.0
	_check("the middle one does the Goblin 14-34 at skill 10 (%s, %.1f on average)" % [did, mean],
		did.min() >= 14 and did.max() <= 34 and absf(mean - 24.0) < 3.0)
	# Cast at the ground, so that none of them flies its 50 m past everything and is gone.
	g.player.camera.rotation.x = deg_to_rad(-30.0)
	_cast_fire(8)
	var booms := await _until_quiet(FLIGHT)
	g.player.camera.rotation.x = level_with
	_check("each turns into its explosion where it stops, with sound 10071 (%d)" % booms.size(), booms.size() == 7 and g.sounds.heard.has(10071))
	await _spares(8, gob, was)
	kind.merge(keep, true)
	_ready_party()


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


## Member `n`, ready and with `points` spell points, presses F, or `key`; what was heard and
## said before is forgotten.
func _press_f(n: int, points: int, key := KEY_F) -> void:
	var m: Dictionary = g.team.members[n - 1]
	m.sp = points
	m.recovery = 0.0
	g.team.choose(n)
	g.sounds.heard.clear()
	g.last_message = ""
	g._unhandled_input(_key(key, false))


## Member `n` opens the Spellbook, at the page of the school's `tab` if one is named, selects
## the spell at `at` on it and clicks the Set Quick Spell tab.
func _set_quick(n: int, at: Vector2, tab := Vector2.ZERO) -> void:
	g.team.members[n - 1].recovery = 0.0
	g.team.choose(n)
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_C, false))
	if tab != Vector2.ZERO:
		_click_book(tab)
	_click_book(at)
	_click_book(QUICK_TAB)


## The quick spell (0x42ca8d, 0x42b167): Roderick sets Spirit Arrow in the Spellbook, and F
## casts it until his points are gone; then F is his attack.
func _quick_spell() -> void:
	_ready_party()
	_learn(-1)
	var gob = await _place_target(3.0)
	if gob == null:
		return
	gob.hp = 5000
	var m: Dictionary = g.team.members[RODERICK - 1]
	m.sp = 7
	_check("nobody starts with a quick spell", g.team.members.all(func(each: Dictionary) -> bool: return int(each.get("quick", -1)) == 0))
	_set_quick(RODERICK, SPIRIT_ARROW_AT)
	_check("the Set Quick Spell tab makes the selected Spirit Arrow Roderick's quick spell and closes the book; nothing is cast",
		int(m.get("quick", -1)) == 45 and not g.spellbook.visible and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and int(m.sp) == 7 and m.recovery == 0.0 and cb.missiles.is_empty())
	_press_f(RODERICK, 7)
	_check("F casts it: 7 spell points to %d, recovery of %.0f, and object 5000 flies" % [m.sp, m.recovery / POINT],
		int(m.sp) == 6 and is_equal_approx(m.recovery / POINT, 90.0) and cb.missiles.size() == 1
		and int(cb.missiles[0].object) == 5000 and g.sounds.heard.has(14000))
	await _until_quiet(FLIGHT)
	var was: Vector3 = gob.place
	for i in 6:
		gob.place = was
		_press_f(RODERICK, int(m.sp))
		await _until_quiet(FLIGHT)
	_check("after seven casts his 7 points are gone (%d)" % m.sp, int(m.sp) == 0 and g.sounds.heard.has(14000))
	# With too few points, as with no quick spell, F is the member's attack: what Q does.
	for who in [[RODERICK, "too few points for his quick spell", 0, 120.0, 0], [ALEXIS, "no quick spell", 7, 100.0, 1]]:
		var each: Dictionary = g.team.members[who[0] - 1]
		var did: Array = []
		if who[0] == ALEXIS:        # from too far for a blow: a shot
			gob = await _place_target(8.0)
			if gob == null:
				return
			gob.hp = 5000
			was = gob.place
		for key in [KEY_F, KEY_Q]:
			gob.place = was
			_press_f(who[0], who[2], key)
			did.append([cb.missiles.map(func(mi) -> int: return int(mi.object)), each.recovery / POINT, int(each.sp), g.sounds.heard[0]])
			await _until_quiet(FLIGHT)
		_check("with %s F is %s's attack, as Q (missiles, recovery, points, sound: %s and %s)" % [who[1], each.name, did[0], did[1]],
			did[0] == did[1] and is_equal_approx(did[0][1], who[3]) and did[0][0] == ([500] if who[4] else []) and did[0][2] == who[2])
	# The school's emblem clears it (0x42ca93), and the tab with nothing selected sets none.
	m.recovery = 0.0
	g.team.choose(RODERICK)
	g._unhandled_input(_key(KEY_C, false))
	_click_book(SPIRIT_ARROW_AT)
	g.sounds.heard.clear()
	_click_book(EMBLEM)
	var cleared: bool = int(m.quick) == 0 and g.spellbook.visible and g.spellbook.selected == 0 and g.sounds.heard == [203]
	_click_book(QUICK_TAB)
	_check("the emblem clears Roderick's quick spell and the selection, with sound 203; the tab then sets nothing, with 203 too, and the book stays (%s)" % [g.sounds.heard],
		cleared and int(m.quick) == 0 and g.spellbook.visible and g.sounds.heard == [203, 203])
	g._unhandled_input(_key(KEY_ESCAPE, false))
	# Shift+K's fourth press brings back the quick spell each had, and takes one learnt from it.
	_set_quick(RODERICK, SPIRIT_ARROW_AT)
	_learn(2)
	_set_quick(RODERICK, BLESS_AT)
	_set_quick(ZOLTAN, FIRE_AT[6], FIRE_TAB)
	var learnt: Array = g.team.members.map(func(each: Dictionary) -> int: return int(each.quick))
	_learn(-1)
	var back: Array = g.team.members.map(func(each: Dictionary) -> int: return int(each.quick))
	_check("Bless and Fireball, learnt from Shift+K, can be quick spells (%s) until its fourth press brings back Spirit Arrow and none (%s)" % [learnt, back],
		learnt == [46, 0, 0, 6] and back == [45, 0, 0, 0])
	# While the member recovers F does nothing.
	m.sp = 7
	g.team.selected = RODERICK
	m.recovery = 1.0
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_F, false))
	_check("while he recovers F does nothing", int(m.sp) == 7 and m.recovery == 1.0 and cb.missiles.is_empty() and g.sounds.heard.is_empty())
	# A spell the viewer does not have yet can be set all the same: Zoltan's Torch Light.
	_set_quick(ZOLTAN, TORCH_LIGHT_AT)
	_press_f(ZOLTAN, 22)
	var zoltan: Dictionary = g.team.members[ZOLTAN - 1]
	_check("F with a quick spell the viewer does not have yet says so and costs nothing (%s)" % g.last_message,
		int(zoltan.quick) == 1 and int(zoltan.sp) == 22 and zoltan.recovery == 0.0 and g.last_message.begins_with("Torch Light"))
	_ready_party()


## Click the left button with Ctrl held at a window position, as the window hands it over.
func _click_with_ctrl(at: Vector2) -> void:
	g.sounds.heard.clear()
	g.last_message = ""
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.ctrl_pressed = true
	click.pressed = true
	click.position = at
	g._unhandled_input(click)


## Where in the window the middle of creature `c` is seen.
func _seen_at(c: RefCounted) -> Vector2:
	return g.view_rect().position + g.player.camera.unproject_position(herd.middle(c)) / Vector2(g._world.size) * g.view_rect().size


## Ctrl+click (0x420b2d) casts the quick spell at the creature clicked, and never attacks.
func _ctrl_click() -> void:
	_ready_party()
	_learn(-1)
	var near = await _place_target(8.0)
	if near == null:
		return
	_sturdy()
	var other: RefCounted = herd.all.filter(func(c) -> bool: return c != near and herd.alive(c) and herd.kind(c) == herd.kind(near))[0]
	var party: Vector3 = g.player.global_position
	var ahead: Vector3 = -g.player.global_transform.basis.z
	near.place = g.level.on_ground(party + ahead * 3.0)
	var m: Dictionary = g.team.members[RODERICK - 1]
	_set_quick(RODERICK, SPIRIT_ARROW_AT)
	m.sp = 7
	g.set_mouse_look(false)     # the free pointer: the click is on a creature the party does not look at
	# The other one beside it, where the missile and the mouse reach it: another Goblin of the
	# camp, a dead one, a tree or a bank may be in the way on one side.
	for side in [0.4, -0.4, 0.3, -0.3, 0.5, -0.5]:
		other.place = g.level.on_ground(party + ahead.rotated(Vector3.UP, side) * 5.0)
		if g.creature(_seen_at(other), cb.PICK) == other and _clears_ground(cb.party_shoots_from(), herd.middle(other)):
			break
	_click_with_ctrl(_seen_at(other))
	var to: Vector3 = (herd.middle(other) - cb.party_shoots_from()).normalized()
	_check("Ctrl+click casts Roderick's Spirit Arrow at the creature clicked, not at the nearest one (%d missiles, %d points, recovery %.0f)" % [
		cb.missiles.size(), m.sp, m.recovery / POINT],
		cb.missiles.size() == 1 and int(cb.missiles[0].object) == 5000 and cb.missiles[0].velocity.normalized().dot(to) > 0.9999
		and int(m.sp) == 6 and is_equal_approx(m.recovery / POINT, 90.0) and not g.mouse_look)
	await _until_quiet(FLIGHT)
	m.sp = 0
	m.recovery = 0.0
	g.team.choose(RODERICK)
	_click_with_ctrl(_seen_at(near))
	_check("with too few points it is refused (%s), and he does not attack" % g.last_message,
		g.last_message == "Not enough spell points" and m.recovery == 0.0 and cb.missiles.is_empty() and g.sounds.heard.is_empty())
	# Alexis's quick spell, Wizard Eye, is for no creature, and Serena has none.
	_set_quick(ALEXIS, WIZARD_EYE_AT)
	for who in [[ALEXIS, 12, "Wizard Eye"], [3, 0, "no quick spell"]]:
		var each: Dictionary = g.team.members[who[0] - 1]
		each.recovery = 0.0
		var had := int(each.sp)
		g.team.choose(who[0])
		_click_with_ctrl(_seen_at(near))
		_check("with %s set Ctrl+click on a creature does nothing" % who[2], int(each.quick) == who[1] and int(each.sp) == had
			and each.recovery == 0.0 and cb.missiles.is_empty() and g.last_message == "" and g.sounds.heard.is_empty() and near.hp == 5000)
	# On anything else it is an ordinary click: with the free pointer, one that turns mouse look on.
	g.player.camera.rotation.x = 1.4
	_click_with_ctrl(g.view_rect().get_center())
	_check("on the sky it is an ordinary click", g.mouse_look and cb.missiles.is_empty())
	g.set_mouse_look(true)
	_ready_party()


func _indoors() -> void:
	g.enter("d01", {})
	var waited := 0
	while (g.level == null or not g.level.inside or not g.level.populated) and waited < 600:
		await physics_frame
		waited += 1
	herd = g.level.herd
	_ready_party()
	_learn(2)
	_refused(9, "Can't cast Meteor Shower indoors!")
	_sturdy()
	_cast_fire(6)
	_check("indoors a Fireball still flies", cb.missiles.size() == 1)
	await _until_quiet(FLIGHT)
	await _inferno()


## Inferno, indoors only: everyone in view, for 12 + the skill, and not who is behind the
## party, nor the party.
func _inferno() -> void:
	var there: RefCounted = null
	var ahead := Vector3.ZERO
	var high := Vector3(0.0, 1.0, 0.0)
	for c in herd.all.filter(func(c) -> bool: return herd.alive(c)):
		for turn in 16:
			var way := Vector3(sin(turn * TAU / 16.0), 0.0, cos(turn * TAU / 16.0))
			# Level floor from it to 5 m away, and nothing in between.
			if there == null and g.level.sees(c.place + high, c.place + high - way * 5.5) and range(1, 6).all(func(m: int) -> bool:
					var floor: Dictionary = g.level.ray(c.place + high - way * m, c.place - high - way * m)
					return not floor.is_empty() and absf(floor.position.y - c.place.y) < 0.05):
				there = c
				ahead = way
	if not _check("Goblinwatch has a creature with level floor for the party 3 m from it, and for another behind the party", there != null):
		return
	var party: Vector3 = there.place - ahead * 3.0
	g.player.global_position = party + Vector3(0.0, 0.05, 0.0)
	g.player.rotation = Vector3(0.0, atan2(-ahead.x, -ahead.z), 0.0)
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()
	await _frames(20)
	var two: Array = [there, herd.all.filter(func(c) -> bool: return herd.alive(c) and c != there)[0]]
	for c in two:
		herd.kind(c).resist.fire = 0
	for mastery in 3:
		_sturdy()
		two[0].place = party + ahead * 3.0
		two[1].place = party - ahead * 2.0
		_cost(10, mastery)
		var lost := two.map(func(c) -> int: return 5000 - int(c.hp))
		var shown: int = cb.bursts.size()
		_check("it does 22 to the creature before the party, with an explosion, and nothing to the one behind it or to the party (%s)" % [lost],
			lost == [22, 0] and shown >= 1 and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
		await _snap("spells_inferno")
		await _until_quiet(FLIGHT)
	await _spares(10, two[0], party + ahead * 3.0)
	_ready_party()
