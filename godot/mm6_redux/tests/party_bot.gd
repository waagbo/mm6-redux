extends RefCounted
## Plays the viewer the way a player would, for the gameplay tests: walks the party with
## the real player controller, points the crosshair at things and uses them, goes into
## buildings and talks to the people there.  Nothing is reached by flying or teleporting.
##
## Where to walk comes from a navigation mesh baked from the current map's own collision
## (the solid layer, doors where they stand now) for a body of the party's size that
## climbs what the player climbs.  When the goal is out of reach, the bot uses the doors
## and switches it can reach, one at a time, and looks again, until the goal can be
## reached or there is nothing left to try.  Every step is written to `steps`, so a
## failure says how far the party got.

const REACH := 4.8          # a little inside the game's 5 m, so a use is never on the edge
const RADIUS := 0.4         # the capsule is 0.32 m; the margin keeps the walk off corners
const CELL_INSIDE := 0.08
const CELL_OUTSIDE := 0.2    # both cells divide RADIUS: the baker rounds it up to whole cells
const CELL_HEIGHT := 0.05
const DETAIL_INSIDE := 60.0 # indoors the detail mesh samples every 60 cells, 4.8 m (see bake())
const AREA_MARGINS := [60.0, 120.0, 240.0] # outdoors only the box around the party and the goal is baked, this
                            # much larger; the next size where no way is found in it (_look_further())
const CHUNK := 51.2         # ... in squares of ten map squares, each its own region (see bake())
const CHUNK_BORDER := 1.6   # baked beyond each square and cut off again, so neighbours meet edge to edge
const EDGE_KEEP := 0.48     # nothing is baked nearer the map's edge than this: there the game asks to leave
                            # (what is left is a whole number of cells, so the squares still meet edge to edge)
const MAP_FLOOR := -100.0   # what is baked outdoors lies between this height
const MAP_HEIGHT := 400.0   # ... and so many metres above it
const SHIFTS := [0.0, 0.5, 0.25, 0.75]     # where the squares start, in squares: tried in turn (see _look_further())
const PROGRESS := 5.0       # metres nearer the goal a walk towards it has to bring the party
const JUMP := 3.0           # metres in one step: the party was moved, not walked
const WALK_LIMIT := 120.0   # game seconds for one walk before it counts as stuck
const RUN_FROM := 3.0       # the party runs (Shift) while its path goes on straight for longer than this
const RUN_TURN := 0.94      # ... straight: turning by less than 20 degrees (cosine) ...
const RUN_DROP := 1.0       # ... and not dropping or climbing more than this from point to point
const DROP_STEP := 1.0      # indoors, a drop off a ledge is looked for every metre of it (_drops())
const DROP_OUT := 1.0       # ... this far out from the mesh's edge
const DROP_MAX := 8.0       # ... and taken down to this many metres
const DROP_COST := 20.0     # ... costing this many metres of walking more
const HOLD_STEP := 0.05     # over a gap in the floor (carries()) the party's body is put down every so many metres
const HOLD_LIFT := 0.25     # ... from this far above the mesh, which lies up to 0.1 m over the floor
const HOLD_SINK := 0.2      # ... and has to come to rest no further than this below it,
const HOLD_ASIDE := 0.15    # ... also this far beside the line, for it does not walk to the centimetre
const EDGE_INSIDE := 400.0  # game units inside a map's edge the walk over it starts (cross_edge())
const WAIT_DAYS := 7        # after so many days for a building to open or a route to leave, no other wait (wait_for())
const RESTS := 5            # Rest & Heal this many times at most, each broken by an encounter (rest_up())
const WAIT_FRAMES := 600    # drawn frames a wait on the Rest screen may take: a day takes 240 (rest.gd STEP)
const OPEN_MARGIN := 10.0   # metres beyond a creature's reach the party walks to before it waits (_into_the_open())
const OPEN_STEP := 6.0      # ... or back from the door, where no creature is near
const OPEN_TURNS := [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0]      # ways tried, in degrees from straight away
const COUNTRY_STEP := 5.0   # metres from one ring of places in open country to the next, round the party (_to_open_country()),
const COUNTRY_WAYS := 16    # how many are tried on each ring,
const COUNTRY_FAR := 150.0  # the last ring,
const COUNTRY_MARGIN := 300.0       # and game units more than an encounter needs between a place and what is built

const BLOW_FROM := 4.0      # metres from a creature's rim, just inside a blow's reach (combat.gd MELEE)
const BODY_HIGH := 0.2      # metres above the ground at which the bot looks at a body
const FIGHT_LIMIT := 600.0  # game minutes a fight may take before it counts as lost: 20 minutes for the player

enum Look { AGAIN, FAILED, NOTHING }        # what _look_further() found to do


## How far one search for a way outdoors has looked (_look_further()).
class Search:
	var size := 0           # which of AREA_MARGINS it bakes with
	var shifted := 0        # how often it has laid the squares elsewhere since it last walked

	func margin() -> float:
		return AREA_MARGINS[size]


var g: Node                 # the game: res://main.gd
var tree: SceneTree
var steps: Array[String] = []
var failure := ""           # why the last action failed; "" if it did not

var _region: NavigationRegion3D     # indoors: the map's mesh
var _squares := {}          # outdoors: Vector2i(square) -> the region of each square baked
var _shift := 0             # index into SHIFTS of the squares baked next
var _squares_shift := 0     # ... and of the squares there are
var _baked := ""            # _world_state() of the mesh there is
var _links: Array[RID] = [] # indoors: the drops off ledges and the ways over gaps laid last (_join())
var _nav: RID
var _level: Node            # the level the mesh was baked for
var _cell := CELL_INSIDE
var walked := 0.0           # metres walked along paths, for the report
var waits: Array[String] = []       # the date each wait on the Rest screen ended at (wait_for())
var watched := 0            # creatures checked for staying where they were put, for the report

var _posts := {}            # creature -> [place, heading] when the party came into the map
var _posts_level: Node      # the level those are for


func _init(game: Node) -> void:
	g = game
	tree = game.get_tree()


## Before a quest: nothing failed, walked or watched yet, and the squares of the outdoor
## mesh laid as at the start, so a quest plays the same alone as after the others.
func begin() -> void:
	failure = ""
	walked = 0.0
	waits.clear()
	watched = 0
	_shift = 0


func note(line: String) -> void:
	steps.append(line)
	print("      ", line)


func fail(why: String) -> bool:
	failure = why
	note("FAILED: " + why)
	return false


func frames(count: int) -> void:
	for i in count:
		await tree.physics_frame


# ---- the navigation mesh ----------------------------------------------------------------

## Bake the current map as it stands, or keep the mesh from before where nothing the mesh
## is made from has changed since (_world_state()).
##
## Indoors the whole map is one mesh, baked again whenever a door has moved, a script has
## made a face passable or a decoration has appeared.  Godot makes its polygons from
## Recast's detail mesh, the height samples inside each polygon, and at this cell size
## those took most of a bake (the Temple of Baa: 8 s, after every door).  The party is
## steered by direction, so the corners of the polygons give heights enough: sampled
## coarsely, and partitioned monotone, the temple takes under a second.
##
## Outdoors only the box around the party and `around` is baked, `margin` metres larger
## and no further than the map's edges, in squares of CHUNK metres that become regions of
## their own and are joined at their edges by the navigation server.  Baked whole, a box
## of a few hundred metres at this cell size outgrows the baker's 16-bit counts, and parts
## of the mesh go missing without a word (on Castle Ironfist the way south over the pass
## to the Temple of Baa did).  A square stays while the map is shown, so a walk bakes only
## the squares it has not been in.
## Each square also has a few edges the navigation server fails to join (it warns about
## them, see tests/quests_test.gd); where one cuts a way, the squares laid elsewhere
## (`_shift`) do not.
func bake(around: Array = [], margin: float = AREA_MARGINS[0]) -> void:
	var lvl: Node = g.level
	_cell = CELL_INSIDE if lvl.inside else CELL_OUTSIDE
	_nav = lvl.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(_nav, _cell)
	NavigationServer3D.map_set_cell_height(_nav, CELL_HEIGHT)
	# The map and its regions take what changed in one step, not each on a thread of its
	# own: else the map moves on to a new iteration while some squares, or the regions
	# under the links, are still on their old mesh, and a path found then is not there
	# a moment later.
	NavigationServer3D.map_set_use_async_iterations(_nav, false)
	var state := _world_state()
	if _level != lvl or state != _baked or (not lvl.inside and _shift != _squares_shift):
		release()
		for r in _squares.values():
			if is_instance_valid(r):
				r.queue_free()
		_squares.clear()
		if _level != lvl or not is_instance_valid(_region):
			_region = null
		_level = lvl
		_squares_shift = _shift
		_baked = ""
	if lvl.inside:
		if _baked == state:
			return
		var nm := _settings(lvl)
		nm.detail_sample_distance = DETAIL_INSIDE
		nm.sample_partition_type = NavigationMesh.SAMPLE_PARTITION_MONOTONE
		NavigationServer3D.bake_from_source_geometry_data(nm, _source(lvl, nm))
		if _region == null:
			_region = NavigationRegion3D.new()
			_region.name = "TestNavigation"
			lvl.add_child(_region)
		await _take([_region], [nm])
		var before := NavigationServer3D.map_get_iteration_id(_nav)
		_join(nm)
		if not _links.is_empty():
			await _synced(before)
	else:
		var box := AABB(g.player.global_position, Vector3.ZERO)
		for p in around:
			box = box.expand(p)
		var edge: float = g.BORDER / 100.0 - EDGE_KEEP
		var extent := AABB(Vector3(-edge, MAP_FLOOR, -edge), Vector3(edge * 2.0, MAP_HEIGHT, edge * 2.0))
		box = box.grow(margin).intersection(extent)
		var shift: float = SHIFTS[_squares_shift % SHIFTS.size()] * CHUNK
		var nm := _settings(lvl)
		var src: NavigationMeshSourceGeometryData3D = null
		var regions: Array = []
		var meshes: Array = []
		for cx in range(floori((box.position.x - shift) / CHUNK), ceili((box.end.x - shift) / CHUNK)):
			for cz in range(floori((box.position.z - shift) / CHUNK), ceili((box.end.z - shift) / CHUNK)):
				if _squares.has(Vector2i(cx, cz)):
					continue
				if src == null:
					src = _source(lvl, nm)
				var part: NavigationMesh = nm.duplicate()
				var square := AABB(Vector3(cx * CHUNK + shift, MAP_FLOOR, cz * CHUNK + shift),
					Vector3(CHUNK, MAP_HEIGHT, CHUNK)).intersection(extent)
				part.filter_baking_aabb = square.grow(CHUNK_BORDER)
				part.border_size = CHUNK_BORDER
				NavigationServer3D.bake_from_source_geometry_data(part, src)
				var r := NavigationRegion3D.new()
				r.name = "TestNavigation_%d_%d" % [cx, cz]
				lvl.add_child(r)
				_squares[Vector2i(cx, cz)] = r
				regions.append(r)
				meshes.append(part)
		if not regions.is_empty():
			await _take(regions, meshes)
	_baked = state


## The settings every mesh is baked with: a body a little wider than the party that climbs
## what the player climbs and walks what the player walks.
func _settings(lvl: Node) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = lvl.L_WORLD
	nm.agent_radius = RADIUS
	nm.agent_height = 1.75
	nm.agent_max_climb = g.player.STEP
	nm.agent_max_slope = rad_to_deg(g.player.floor_max_angle)
	nm.cell_size = _cell
	nm.cell_height = CELL_HEIGHT
	return nm


func _source(lvl: Node, nm: NavigationMesh) -> NavigationMeshSourceGeometryData3D:
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, lvl)
	return src


## Give `regions` their `meshes` and wait until the map has them.
func _take(regions: Array, meshes: Array) -> void:
	var before := NavigationServer3D.map_get_iteration_id(_nav)
	for k in regions.size():
		NavigationServer3D.region_set_use_async_iterations(regions[k].get_rid(), false)
		regions[k].navigation_mesh = meshes[k]
	await _synced(before)


## What the mesh is made from that can change while a map is shown: where its doors stand,
## which faces scripts have made passable, which solid decorations are shown.
func _world_state() -> String:
	var lvl: Node = g.level
	var out := PackedStringArray([str(lvl.get_instance_id()), str(lvl.facet_bits)])
	for d in lvl.doors:
		out.append("%.3f" % d.dist)
	for index in lvl._board_shapes:
		for cs in lvl._board_shapes[index]:
			out.append("0" if cs.disabled else "1")
	return ",".join(out)


## Let go of the links made for the last mesh: the navigation server keeps them until then.
func release() -> void:
	for rid in _links:
		NavigationServer3D.free_rid(rid)
	_links.clear()


## Wait until the navigation map has taken in what was changed since its iteration `before`.
func _synced(before: int) -> void:
	for i in 600:
		await tree.physics_frame
		if NavigationServer3D.map_get_iteration_id(_nav) > before \
				and NavigationServer3D.map_get_closest_point(_nav, g.player.global_position) != Vector3.ZERO:
			return


## Indoors: links from the open edges of mesh `nm`, where the party gets further than the mesh
## leads: down to the floor below, where it lands by walking off, and over a narrow gap to the
## mesh on its other side (_over_gap()), and back.  The baker knows only walking on a whole floor,
## but the game lets the party step off any ledge, and some ways need it (Dragoons' Caverns: down
## the shaft of a lift that is not there; Gharik's Forge: onto its bridge).  A link counts as
## DROP_COST metres more than its length, so the party walks round where that is not much longer.
func _join(nm: NavigationMesh) -> void:
	var verts := nm.get_vertices()
	var edges := {}         # Vector2i(vertex, vertex) -> polygons it borders
	var centres: Array[Vector3] = []
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var c := Vector3.ZERO
		for k in poly.size():
			c += verts[poly[k]]
			var key := Vector2i(mini(poly[k], poly[(k + 1) % poly.size()]), maxi(poly[k], poly[(k + 1) % poly.size()]))
			edges[key] = edges.get(key, []) + [i]
		centres.append(c / poly.size())
	var knee: float = g.player.STEP + 0.05
	for key in edges:
		if edges[key].size() != 1:
			continue
		var a := verts[key.x]
		var b := verts[key.y]
		var out := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized()
		if out.dot((a + b) / 2.0 - centres[edges[key][0]]) < 0.0:
			out = -out
		var n := maxi(1, int(a.distance_to(b) / DROP_STEP))
		for j in n:
			var s := a.lerp(b, (j + 0.5) / n)
			var q := s + out * DROP_OUT
			if not g.level._ray(s + Vector3(0, knee, 0), q + Vector3(0, knee, 0), g.level.L_WORLD).is_empty() \
					or not g.level._ray(s + Vector3(0, 1.5, 0), q + Vector3(0, 1.5, 0), g.level.L_WORLD).is_empty():
				continue        # a wall, not a ledge
			var hit: Dictionary = g.level._ray(q + Vector3(0, knee, 0), q - Vector3(0, DROP_MAX, 0), g.level.L_WORLD)
			if hit.is_empty() or hit.normal.y < 0.7:
				continue
			if s.y - hit.position.y >= knee:
				_link(s, hit.position, false)
				continue
			var over: Variant = _over_gap(s, hit.position)
			if over != null:
				_link(s, over, true)


func _link(from: Vector3, to: Vector3, both_ways: bool) -> void:
	var link := NavigationServer3D.link_create()
	NavigationServer3D.link_set_map(link, _nav)
	NavigationServer3D.link_set_bidirectional(link, both_ways)
	NavigationServer3D.link_set_start_position(link, from)
	NavigationServer3D.link_set_end_position(link, to)
	NavigationServer3D.link_set_enter_cost(link, DROP_COST)
	_links.append(link)


## From `from` on the mesh's edge, with floor at `beyond` on the same level: the place on the mesh
## over there, when the mesh ended at a gap in the floor and the party gets over it (carries());
## else null.  The mesh keeps RADIUS away from both sides of even the narrowest gap.
func _over_gap(from: Vector3, beyond: Vector3) -> Variant:
	var to := NavigationServer3D.map_get_closest_point(_nav, beyond)
	if to.distance_to(beyond) > _cell * 3.0:
		return null
	var gap := false
	var lifted := Vector3(0, HOLD_LIFT, 0)
	for i in int(from.distance_to(to) / HOLD_STEP):
		var at := from.move_toward(to, i * HOLD_STEP)
		gap = gap or g.level._ray(at + lifted, at - lifted, g.level.L_WORLD).is_empty()
	return to if gap and carries(g.player, from, to) else null


## Whether the party `p` gets straight from `from` to `to`, both on a floor, and cannot fall in between
## however slowly it walks: nothing stands in its way, and its body, put down anywhere on the line
## or a little beside it, comes to rest at once on something it can stand on.
static func carries(p: CharacterBody3D, from: Vector3, to: Vector3) -> bool:
	var lifted := Vector3(0, HOLD_LIFT, 0)
	if p.test_move(Transform3D(Basis.IDENTITY, from + lifted), to - from):
		return false
	var hit := KinematicCollision3D.new()
	var steps := ceili(from.distance_to(to) / HOLD_STEP)
	var aside := (to - from).cross(Vector3.UP).normalized() * HOLD_ASIDE
	for i in steps + 1:
		for beside in [Vector3.ZERO, aside, -aside]:
			var at := Transform3D(Basis.IDENTITY, from.lerp(to, float(i) / steps) + lifted + beside)
			if p.test_move(at, Vector3.ZERO, null, 0.001, true):
				continue        # inside a wall: the party cannot get there
			if not p.test_move(at, Vector3.DOWN * (HOLD_LIFT + HOLD_SINK), hit) \
					or hit.get_normal().angle_to(Vector3.UP) > p.floor_max_angle:
				return false
	return true


## The way over the mesh from the party to `to`, or to the place nearest `to` it leads to.
## The search looks at every polygon it can get to: map_get_path() stops after 4096 and
## answers with the nearest place found by then, as if the way ended there.
func _path(to: Vector3) -> PackedVector3Array:
	var ask := NavigationPathQueryParameters3D.new()
	ask.map = _nav
	ask.start_position = g.player.global_position
	ask.target_position = to
	ask.path_search_max_polygons = 0
	var answer := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(ask, answer)
	return answer.path


func _reaches(to: Vector3) -> bool:
	var path := _path(to)
	return path.size() > 0 and path[path.size() - 1].distance_to(to) < _cell * 3.0


# ---- where something can be used from -------------------------------------------------------

## The clickable face keys (dungeon faces, outdoor building faces) that start `event`.
func faces_with(event: int) -> Array:
	var out: Array = []
	for key in g.level.faces:
		var rec: Dictionary = g.level.faces[key].rec
		if int(rec.get("event", 0)) == event and rec.get("click", false):
			out.append(key)
	return out


## The touch faces (floors that run their event when stepped on) that start `event`.
func floors_with(event: int) -> Array:
	var out: Array = []
	for key in g.level.faces:
		var rec: Dictionary = g.level.faces[key].rec
		if int(rec.get("event", 0)) == event and rec.get("touch", false):
			out.append(key)
	return out


## The centre of face `key` where it is now: a lever that has been pulled stands lower than before, and a
## lift has taken its floor along.  (level.gd face_centre() has the place the map's file keeps it at.)
func _centre(key: String) -> Vector3:
	var c: Vector3 = g.level.face_centre(key)
	var carried: Array = g.level.faces[key].rec.get("vdoor", [])
	for index in carried:
		if int(index) >= 0:
			var d: Dictionary = g.level.doors[int(index)]
			c += g.level.g2w(d.dir * d.dist) / carried.size()
	return c


## The spot from which the crosshair lands on face `key`.  A spot is [the place on the mesh the
## party can walk to, the point to look at from there]; this and the other functions that look
## for one give null if there is none.
func use_spot(key: String) -> Variant:
	var c: Vector3 = _centre(key)
	var n: Vector3 = g.level.face_normal(key)
	var event := int(g.level.faces[key].rec.event)
	for d in [1.0, 2.0, 0.6, 3.0, 4.0]:
		for lift in [0.0, -1.5, 1.5, -3.0]:
			var p := NavigationServer3D.map_get_closest_point(_nav, c + n * d + Vector3(0, lift, 0))
			var eye: Vector3 = p + Vector3(0, g.player.EYE, 0)
			if eye.distance_to(c) <= REACH and _reaches(p) and _uses(eye, c, event):
				return [p, c]
	return null


## Whether E uses `event` with the party's eye at `eye` and the crosshair on `at`: not while a
## creature stands before the thing, for E then strikes or greets it (main.gd use()).
func _uses(eye: Vector3, at: Vector3, event: int) -> bool:
	var to: Vector3 = eye + (at - eye).normalized() * g.REACH
	return g.level.pick(eye, to) == event and g.level.creature_at(eye, to) == null


# ---- walking ---------------------------------------------------------------------------------

## Walk to `to` along the mesh with the player's own movement.  False if the party gets
## stuck (after trying a fresh path a few times) or there is no path.
func walk_to(to: Vector3, until_moved := false) -> bool:
	var ok: bool = await _walk_to(to, until_moved)
	return creatures_stayed() and ok


## `until_moved`: the walk is onto a tile that moves the party elsewhere in the map, and
## ends there.  Otherwise such a move on the way is a failure.
func _walk_to(to: Vector3, until_moved := false) -> bool:
	var p: CharacterBody3D = g.player
	p.set_flying(false)
	var map_name: String = g.level.map
	var from := p.global_position
	await _muster()
	for attempt in 4:
		var path := _path(to)
		if path.is_empty() or path[path.size() - 1].distance_to(to) > _cell * 3.0:
			return fail("no path from %s to %s in %s" % [_v(p.global_position), _v(to), map_name])
		var i := 1
		var frames_on := 0
		var may_run := attempt < 2     # stuck twice: walk the rest, as a player would round a tight spot
		var last := p.global_position
		var still := 0
		var was := p.global_position
		while i < path.size():
			if g.level.map != map_name or g.house.visible:
				p.auto_walk = Vector3.ZERO
				p.auto_run = false
				return fail("walking to %s, something on the way took the party elsewhere" % _v(to))
			if p.global_position.distance_to(was) > JUMP:
				p.auto_walk = Vector3.ZERO
				p.auto_run = false
				await frames(10)
				if until_moved:
					walked += from.distance_to(was)
					return true
				return fail("walking to %s, something on the way moved the party to %s" % [_v(to), _v(p.global_position)])
			was = p.global_position
			var d := path[i] - p.global_position
			var flat := Vector2(d.x, d.z)
			var last_point := i == path.size() - 1
			# A point is passed once the party stands on it.  Where two squares of the mesh
			# meet, a point can lie well below the ground (the squares' heights disagree):
			# standing over it on the ground counts too, except at the end of the walk.
			if flat.length() < (0.15 if last_point else 0.35) and (absf(d.y) < 1.2
					or (not last_point and d.y < 0.0 and p.is_on_floor())):
				i += 1
				continue
			p.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
			# Run (Shift) where the way goes on straight for a while; ease off on the last
			# metre so the party stops where it was sent.
			p.auto_run = may_run and _straight(path, i, p.global_position) > RUN_FROM
			p.auto_walk = Vector3.FORWARD * (clampf(flat.length(), 0.3, 1.0) if last_point else 1.0)
			await tree.physics_frame
			frames_on += 1
			if frames_on % 60 == 0:
				if p.global_position.distance_to(last) < 0.25:
					still += 1
					if still >= 2:
						break       # stuck against something: find a fresh path from here
				else:
					still = 0
				last = p.global_position
			if frames_on > int(WALK_LIMIT * 60.0):
				break
		p.auto_walk = Vector3.ZERO
		p.auto_run = false
		await frames(10)        # come to rest
		if until_moved and p.global_position.distance_to(was) > JUMP:
			walked += from.distance_to(was)
			return true
		var off := p.global_position - to
		if Vector2(off.x, off.z).length() < 0.6 and absf(off.y) < 1.0:
			walked += from.distance_to(p.global_position) if attempt == 0 and path.size() < 3 else _length(path)
			return true
	return fail("stuck at %s on the way to %s in %s" % [_v(p.global_position), _v(to), map_name])


## How far `path` goes on straight from `from` through its points from `i` on: until it
## turns by more than RUN_TURN, drops or climbs by more than RUN_DROP, or ends.  Running
## stops before every turn and ledge, so the party comes round it at walking pace.
static func _straight(path: PackedVector3Array, i: int, from: Vector3) -> float:
	var at := from
	var way := Vector2.ZERO
	var m := 0.0
	for k in range(i, path.size()):
		var seg := Vector2(path[k].x - at.x, path[k].z - at.z)
		var l := seg.length()
		if absf(path[k].y - at.y) > maxf(RUN_DROP, l * 0.5):
			break
		if l > 0.01:
			if way != Vector2.ZERO and seg.dot(way) < l * RUN_TURN:
				break
			if way == Vector2.ZERO:
				way = seg / l
			m += l
		at = path[k]
	return m


## The first time the party walks in a map: note where every creature stands.  The tests
## run with calm creatures (creatures.gd `calm`), which must stay exactly there.
func _muster() -> void:
	if _posts_level == g.level:
		return
	for i in 300:
		if g.level.populated:
			break
		await tree.physics_frame
	_posts.clear()
	_posts_level = g.level
	for c in g.level.herd.all:
		_posts[c] = [c.place, c.heading]
	watched += _posts.size()


## False (and a failure) if a creature of this map has left its place or turned.
func creatures_stayed() -> bool:
	if _posts_level != g.level:
		return true
	var moved: Array = []
	for c in _posts:
		if c.place.distance_to(_posts[c][0]) > 0.01 or absf(angle_difference(c.heading, _posts[c][1])) > 0.01:
			moved.append("%s %s -> %s" % [c.title, _v(_posts[c][0]), _v(c.place)])
	if moved.is_empty():
		return true
	return fail("%d of %d creatures in %s did not stay where they were put: %s" % [
		moved.size(), _posts.size(), g.level.map, ", ".join(moved.slice(0, 3))])


## Turn the party (on foot) and its eye to look at `at`.
func look_at_point(at: Vector3) -> void:
	var p: CharacterBody3D = g.player
	var eye: Vector3 = p.global_position + Vector3(0, p.EYE, 0)
	var d := (at - eye).normalized()
	p.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	p.camera.rotation = Vector3(asin(clampf(d.y, -1.0, 1.0)), 0.0, 0.0)


## Wait until every door of the map has stopped.
func doors_rest(limit := 20.0) -> void:
	for i in int(limit * 60.0):
		await tree.physics_frame
		var moving := false
		for d in g.level.doors:
			moving = moving or d.dist != d.target
		if not moving:
			return


# ---- getting to things ------------------------------------------------------------------------

## What using `event` would do to the doors: 0 = nothing (or it is not a door or switch the
## bot may use on the way: a locked one the party has no key for, one that asks for a skill the
## selected member has not, one that hurts the party when it is used out of turn), 1 = only
## opens doors, 2 = also closes some.
func _door_kind(event: int) -> int:
	var e = g.level.info.events.get(str(event))
	if e == null:
		return 0
	var kind := 0
	var step := 0       # the script goes on from here: past what it does to one who lacks the skill it asks for
	for o in e.ops:
		if int(o.step) < step:
			continue
		if o.op == "CheckSkill" or (o.op == "Compare" and String(o.var).begins_with("Skill")):
			if not _has_skill(o):
				return 0
			step = int(o.jump)
		if o.op in ["MoveToMap", "EnterHouse", "OpenChest", "DamagePlayer"]:
			return 0
		if o.op == "Compare" and o.var == "Item" and not g.items.has(int(o.value)):
			return 0
		if o.op == "SetDoorState":
			kind = maxi(kind, 1 if int(o.state) == 1 else 2)
	return kind


## Whether the selected member has the skill that `o`, a CheckSkill or a Compare of a skill, asks for.
func _has_skill(o: Dictionary) -> bool:
	var n: int = g.team.selected
	if n == 0:
		return false
	return g.team.skilled(n, int(o.skill), int(o.mastery), int(o.level)) if o.op == "CheckSkill" \
		else g.team.passes(n, o.var, int(o.value))


## Whether the bot may use `event` on its way to open a door.
func may_open(event: int) -> bool:
	return _door_kind(event) > 0


## What using or stepping on `event` would do on the way: 3 = moves the party elsewhere in
## the map (a teleport tile), else as _door_kind (a door, a switch, a plate).
func _way_kind(event: int) -> int:
	var e = g.level.info.events.get(str(event))
	if e == null:
		return 0
	for o in e.ops:
		if o.op == "MoveToMap":
			var here := str(o.map) in ["", "0"]
			return 3 if here and Vector3(o.x, o.y, o.z) != Vector3.ZERO else 0
	return _door_kind(event)


## The nearest way on that has not been tried yet (`used`, by event): a door or a switch
## to use, a floor that moves doors when stepped on (a plate), a tile that moves the party
## elsewhere in the map, used or stepped on, or a decoration to use (a torch that is
## pulled).  Plain doors come before switches that also close something, and those before
## tiles.  [score, face key (for a decoration: the point to look at), event, spot to walk
## to, "face", "floor" or "thing"], or [].
func _way_on(goal: Vector3, used: Dictionary) -> Array:
	var best := []
	for key in g.level.faces:
		var rec: Dictionary = g.level.faces[key].rec
		var on_floor: bool = rec.get("touch", false) and not rec.get("click", false)
		if not (on_floor or rec.get("click", false)):
			continue
		var ev := int(rec.get("event", 0))
		var kind := _way_kind(ev)
		if kind == 0 or used.has(ev):
			continue
		var score: float = float(kind) * 10000.0 + _centre(key).distance_to(goal)
		if best.is_empty() or score < best[0]:
			var spot: Variant = _floor_spot(key) if on_floor else use_spot(key)
			if spot != null:
				best = [score, key, ev, spot[0], "floor" if on_floor else "face"]
	for cs in g.level.find_children("*", "CollisionShape3D", true, false):
		var ev := int(cs.get_meta("event", 0))
		if ev == 0 or cs.disabled or used.has(ev):
			continue
		var kind := _way_kind(ev)
		if kind == 0:
			continue
		var score: float = float(kind) * 10000.0 + cs.global_position.distance_to(goal)
		if best.is_empty() or score < best[0]:
			var spot: Variant = _thing_spot(cs, ev)
			if spot != null:
				best = [score, spot[1], ev, spot[0], "thing"]
	return best


## The spot (use_spot()) on floor face `key`.
func _floor_spot(key: String) -> Variant:
	var c: Vector3 = _centre(key)
	var p := NavigationServer3D.map_get_closest_point(_nav, c)
	return [p, c] if p.distance_to(c) < 0.6 and _reaches(p) else null


func _take_way(way: Array) -> bool:
	var what := "event %d (%s) on the way" % [way[2], _hint(way[2])]
	if way[4] == "floor":
		note("step onto " + what)
		if not await walk_to(way[3], true):
			return false
	elif way[4] == "thing":
		if not await walk_to(way[3]):
			return false
		look_at_point(way[1])
		await frames(3)
		if not _is_on(way[2]):
			return fail("the crosshair is on %s, not on %s" % [_aimed(), what])
		await _use(what)
	elif not await walk_to(way[3]) or not await use_face(way[1], what):
		return false
	await doors_rest()
	return true


## Look for a spot for one of `things` near `goal`, opening doors on the way to it as needed.
## `spot_for` gives a thing's spot (use_spot()) once the mesh leads there, else null.  Returns
## [place, point to look at, thing], or null (see `failure`).
func _find_spot(goal: Vector3, what: String, things: Array, spot_for: Callable) -> Variant:
	var used := {}
	var search := Search.new()
	for round in 80:
		await bake([goal], search.margin())
		for thing in things:
			var spot: Variant = spot_for.call(thing)
			if spot != null:
				return spot + [thing]
		if not g.level.inside:
			var look := await _look_further(goal, what, search)
			if look == Look.FAILED:
				return null
			if look == Look.AGAIN:
				continue
		# Out of reach: take the nearest way on that has not been tried yet.  A door may ask the
		# selected member for a skill, and just after a fight nobody may be selected.
		while g.team.selected == 0:
			await tree.physics_frame
		var way := _way_on(goal, used)
		if way.is_empty():
			fail("%s cannot be reached in %s: no door or switch left to try (used %s)" % [
				what, g.level.map, used.keys()])
			return null
		used[way[2]] = true
		if not await _take_way(way):
			return null
	fail("%s: gave up after 80 doors" % what)
	return null


## Walk to where one of `keys` (faces) can be used from, opening doors on the way as
## needed.  Returns the face key the party now faces, or "" (see `failure`).
func reach_face(keys: Array, what: String) -> String:
	if keys.is_empty():
		fail("%s: no such thing in %s" % [what, g.level.map])
		return ""
	var found: Variant = await _find_spot(_centre(keys[0]), what, keys, use_spot)
	return found[2] if await _go_to_spot(found) else ""


## Walk to a spot _find_spot() found and look at the thing from there.
func _go_to_spot(found: Variant) -> bool:
	if found == null or not await walk_to(found[0]):
		return false
	look_at_point(found[1])
	await frames(3)
	return true


## Outdoors, where the mesh there is leads to no place `goal` can be reached from: what can
## still be tried before the way counts as closed.  First bake further round (AREA_MARGINS):
## the way down from a height can start on its far side, and walking towards the goal
## without having seen it ends at the edge above it.  Then walk as near as the mesh leads,
## and last lay its squares elsewhere (bake()).  `search` keeps what has been tried.
## AGAIN: bake with its margin and look again; FAILED: the party could not walk (see
## `failure`); NOTHING: all is tried.
func _look_further(goal: Vector3, what: String, search: Search) -> Look:
	if search.size < AREA_MARGINS.size() - 1:
		search.size += 1
		return Look.AGAIN
	var path := _path(goal)
	var here: Vector3 = g.player.global_position
	if path.size() > 1 and path[path.size() - 1].distance_to(goal) < here.distance_to(goal) - PROGRESS:
		note("walk towards %s as far as the mesh leads" % what)
		search.shifted = 0
		return Look.AGAIN if await walk_to(path[path.size() - 1]) else Look.FAILED
	if search.shifted < SHIFTS.size() - 1:
		search.shifted += 1
		_shift += 1
		return Look.AGAIN
	return Look.NOTHING


## With the party standing in reach of face `key`: point at it and use it, as E does.
func use_face(key: String, what: String) -> bool:
	var event := int(g.level.faces[key].rec.event)
	for attempt in 2:
		look_at_point(_centre(key))
		await frames(3)
		if _is_on(event):
			await _use(what)
			return true
		# The party comes to rest a little off the spot it was sent to, which can leave a
		# small switch just out of reach: go to a spot again from here, once.
		var spot: Variant = use_spot(key) if attempt == 0 else null
		if spot == null or not await walk_to(spot[0]):
			break
	return fail("the crosshair is on %s, not on %s (event %d)" % [_aimed(), what, event])


## Whether E now uses `event`: the crosshair is on it, and no creature stands before it (_uses()).
func _is_on(event: int) -> bool:
	return g.target() == event and g.creature() == null


## What the crosshair is on, for a failure.
func _aimed() -> String:
	return "event %d" % g.target() if g.creature() == null else "the " + str(g.creature().rec.name)


## Use what the crosshair is on, as E does.
func _use(what: String) -> void:
	note("use %s" % what)
	g.use()
	await frames(2)
	# A doorway that names a building or a picture of the way asks first, on the game's
	# transition screen: go on, as a player who wants to go there would.
	if g.house.visible and g.house.asking():
		note("answer Enter on the way into %s" % _place(g.house))
		g.house.answer(true)
		await frames(2)


## The decorations that start `event` (the ship at a dock): the shapes the crosshair finds.
func things_with(event: int) -> Array:
	var out: Array = []
	for cs in g.level.find_children("*", "CollisionShape3D", true, false):
		if int(cs.get_meta("event", 0)) == event and not cs.disabled:
			out.append(cs)
	return out


## Walk up to a decoration that starts `event` and use it, opening the way to it as
## reach_face() does.
func use_thing(event: int, what: String) -> bool:
	var things := things_with(event)
	if things.is_empty():
		return fail("%s: no such thing in %s" % [what, g.level.map])
	if not await _go_to_spot(await _find_spot(things[0].global_position, what, things, _thing_spot.bind(event))):
		return false
	if not _is_on(event):
		return fail("the crosshair is on %s, not on %s (event %d)" % [_aimed(), what, event])
	await _use(what)
	return true


## The spot (use_spot()) round decoration shape `cs`, which starts `event`.
func _thing_spot(cs: CollisionShape3D, event: int) -> Variant:
	var c: Vector3 = cs.global_position
	var shape := cs.shape as CylinderShape3D
	var r := shape.radius if shape != null else 0.5
	var h := shape.height if shape != null else 1.0
	return _spot_round(c, [r + 0.8, r + 1.6, r + 2.4, r + 3.2], func(_p: Vector3, eye: Vector3) -> Variant:
		var aim := Vector3(c.x, clampf(eye.y, c.y - h / 2.0 + 0.1, c.y + h / 2.0 - 0.1), c.z)
		var edge := aim + (eye - aim).normalized() * r
		return aim if eye.distance_to(edge) <= REACH and _uses(eye, aim, event) else null)


## The first spot (use_spot()) on rings round `middle`, `distances` metres from it.  `aim` gets the
## party's place and its eye there, and answers with the point at which the crosshair lands on
## the thing, or null.
func _spot_round(middle: Vector3, distances: Array, aim: Callable) -> Variant:
	for d in distances:
		for k in 16:
			var p := NavigationServer3D.map_get_closest_point(_nav,
				middle + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0) * d)
			var point: Variant = aim.call(p, p + Vector3(0, g.player.EYE, 0))
			if point != null and _reaches(p):
				return [p, point]
	return null


func _place(house: Control) -> String:
	if house.house_id > 0:
		return str(house.house().get("name", house.house_id))
	var to := str(house.way.get("map", ""))
	return str(g.world.maps.get(to, house.way.get("name", to)))


## Walk to the thing that starts `event` and use it.
func go_and_use(event: int, what: String) -> bool:
	if faces_with(event).is_empty() and not things_with(event).is_empty():
		return await use_thing(event, what)     # a decoration (the evil crystal of t2)
	var key := await reach_face(faces_with(event), what)
	if key == "":
		return false
	return await use_face(key, what)


## Walk onto the floor that starts `event`.  True when the walk got there.
func step_on(event: int, what: String) -> bool:
	var keys := floors_with(event)
	if keys.is_empty():
		return fail("%s: no floor with event %d in %s" % [what, event, g.level.map])
	var found: Variant = await _find_spot(_centre(keys[0]), what, keys, _floor_spot)
	if found == null:
		return false
	note("step onto %s" % what)
	return await walk_to(found[0])


## Walk onto lift `what`, the floor that door `door` moves, use its lever (event `event`) from there and
## ride to the other end.
func ride(door: int, event: int, what: String) -> bool:
	var floors: Array = g.level.door(door).faces.filter(func(key: String) -> bool: return g.level.face_normal(key).y > 0.7)
	if floors.is_empty():
		return fail("%s: door %d of %s moves no floor" % [what, door, g.level.map])
	if not await _go_to_spot(await _find_spot(_centre(floors[0]), what, floors, _lift_spot.bind(event))):
		return false
	if not _is_on(event):
		return fail("the crosshair is on %s, not on the lever of %s (event %d)" % [_aimed(), what, event])
	var from := _centre(floors[0]).y
	await _use("the lever of %s" % what)
	await doors_rest()
	var to := _centre(floors[0]).y
	note("ride %s from %.1f m to %.1f m" % [what, from, to])
	return to != from and absf(g.player.global_position.y - to) < 0.2 \
		or fail("%s has gone from %.1f m to %.1f m, and the party is at %s" % [what, from, to, _v(g.player.global_position)])


## The spot (use_spot()) on lift floor `key` from which the crosshair lands on its lever, event `event`:
## in the middle of the floor, or towards its corners where a creature stands in the way.
func _lift_spot(key: String, event: int) -> Variant:
	var middle := _centre(key)
	var corners: Array = g.level.faces[key].rec.pos.map(func(p: Array) -> Vector3:
		return Vector3(g.level.g2w(p).x, middle.y, g.level.g2w(p).z))
	for out in [0.0, 0.3, 0.6]:
		for corner in corners:
			var p := NavigationServer3D.map_get_closest_point(_nav, middle.lerp(corner, out))
			var eye: Vector3 = p + Vector3(0, g.player.EYE, 0)
			for lever in faces_with(event):
				var c := _centre(lever)
				if eye.distance_to(c) <= REACH and _uses(eye, c, event) and p.distance_to(middle.lerp(corner, out)) < 0.3 and _reaches(p):
					return [p, c]
	return null


# ---- creatures -----------------------------------------------------------------------------------

## The creature of this map that carries item `item`, alive or a body, or null.
func carrier(item: int) -> Variant:
	for c in g.level.herd.all:
		if int(c.rec.get("carries", {}).get("id", 0)) == item:
			return c
	return null


## Walk up to creature `c` and strike it with plain blows until it dies: Q each time the selected
## member can act, as a player does.  True once its body lies still, or it is gone without one.
func slay(c: RefCounted) -> bool:
	if not await _walk_up_to(c, c.radius + BLOW_FROM):
		return false
	_posts.erase(c)     # only who is struck turns to the party (creatures_stayed())
	var herd: Node = g.level.herd
	var from: float = g.time
	var blows := 0
	note("strike the %s, %d hit points" % [c.rec.name, c.hp])
	while herd.alive(c):
		if g.time - from > FIGHT_LIMIT:
			return fail("the %s still has %d hit points after %d blows" % [c.rec.name, c.hp, blows])
		if g.team.is_ready(g.team.selected):
			if g.combat.picked() != c:
				return fail("the crosshair is not on the %s" % c.rec.name)
			_press(KEY_Q)
			blows += 1
		await tree.physics_frame
	note("the %s falls after %d blows, in %d minutes" % [c.rec.name, blows, g.time - from])
	while herd.all.has(c) and (c.state != herd.DEAD or c.ragdoll != null):
		await tree.physics_frame
	return true


## Walk up to the body of creature `c` and search it, with E.
func search_body(c: RefCounted) -> bool:
	if not await _walk_up_to(c, g.combat.SEARCH):
		return false
	await _use("the body of the %s" % c.rec.name)
	return not g.level.herd.all.has(c) or fail("the body of the %s is still there" % c.rec.name)


## Walk up to item `item`, which lies on the ground of this map, and pick it up, with E.
func pick_up(item: int) -> bool:
	var there: Array = g.level.things.filter(func(thing: RefCounted) -> bool: return int(thing.item.id) == item)
	if there.is_empty():
		return fail("item %d does not lie on the ground of %s" % [item, g.level.map])
	var what := "the %s on the ground" % there[0].item.name
	if not await _go_to_spot(await _find_spot(there[0].place, what, there, _ground_spot)):
		return false
	var thing: RefCounted = g.thing()
	if not there.has(thing):
		return fail("the crosshair is not on %s" % what)
	await _use(what)
	return not g.level.things.has(thing) or fail("%s is still there" % what)


## Walk to where the crosshair can be put on creature `c` from within `reach` metres of its place,
## opening the way to it as reach_face() does, and put it there.
func _walk_up_to(c: RefCounted, reach: float) -> bool:
	var what := "the %s" % c.rec.name
	if not await _go_to_spot(await _find_spot(c.place, what, [c], _creature_spot.bind(reach))):
		return false
	return g.creature() == c or fail("the crosshair is not on %s" % what)


## The spot (use_spot()) round creature `c`, `reach` metres from it at most.
func _creature_spot(c: RefCounted, reach: float) -> Variant:
	var herd: Node = g.level.herd
	var at: Vector3 = herd.middle(c) if herd.alive(c) else c.place + Vector3(0, BODY_HIGH, 0)
	return _spot_within(c.place, reach, at, func(eye: Vector3, to: Vector3) -> bool:
		return g.level.creature_at(eye, to) == c)


## The spot (use_spot()) from which `thing`, a thing on the ground, can be picked up.
func _ground_spot(thing: RefCounted) -> Variant:
	return _spot_within(thing.place, g.combat.SEARCH, thing.shape.global_position, func(eye: Vector3, to: Vector3) -> bool:
		return g.level.thing_at(eye, to) == thing)


## The spot (use_spot()) round `place`, `reach` metres from it at most, where a look at `at` meets
## the thing: `meets` gets the look's two ends.
func _spot_within(place: Vector3, reach: float, at: Vector3, meets: Callable) -> Variant:
	var rings := [reach * 0.5, reach * 0.3, reach * 0.7, reach * 0.9]
	return _spot_round(place, rings, func(p: Vector3, eye: Vector3) -> Variant:
		var lands: bool = p.distance_to(place) < reach * 0.95 and meets.call(eye, eye + (at - eye).normalized() * g.REACH)
		return at if lands else null)


# ---- buildings, people, travel ------------------------------------------------------------------

## Walk to building `house` of this map and go in.  Where the game says at the door that the
## building is shut, the party waits as a player would until it opens (wait_for()), and uses
## the door again, once.
func enter_house(house: int) -> bool:
	var h: Dictionary = g.world.houses.get(str(house), {})
	var name := str(h.get("name", house))
	var keys: Array = []
	var things: Array = []      # a ship at its dock is a decoration, not a face
	for id in g.level.info.events:
		for o in g.level.info.events[id].ops:
			if o.op == "EnterHouse" and int(o.house) == house:
				keys.append_array(faces_with(int(id)))
				if not things_with(int(id)).is_empty():
					things.append(int(id))
	for attempt in 2:
		g.last_message = ""
		if keys.is_empty() and not things.is_empty():
			if not await use_thing(things[0], "the door of %s" % name):
				return false
		else:
			var key := await reach_face(keys, "the door of %s" % name)
			if key == "" or not await use_face(key, "the door of %s" % name):
				return false
		if g.house.visible and g.house.house_id == house:
			return true
		if attempt > 0 or g.last_message != g.house.hours_line(h):
			break
		note("%s is shut at %s: \"%s\"" % [name, g.time_of_day(), g.last_message])
		if not await wait_for(house):
			return false
	return fail("using the door of %s did not open it at %s%s" % [name, g.time_of_day(),
		": \"%s\"" % g.last_message if g.last_message != "" else ""])


## In an open building: talk to `npc` and choose the topic that runs dialogue event `topic`.
func ask(npc: int, topic: int) -> bool:
	var who := str(g.world.npcs[str(npc)].name)
	if not g.house.visible or not g.house.residents().has(npc):
		return fail("%s is not in the building" % who)
	var index: int = g.topics_of(npc).find(topic)
	if index < 0:
		return fail("%s has no topic %d (has %s)" % [who, topic, g.topics_of(npc)])
	g.house.talk(npc)
	g.house.ask(index)
	note("ask %s about \"%s\"" % [who, g.world.topics.get(str(topic), topic)])
	return true


## On the open board: the place of the line that says `words`, or -1.
func line_of(words: String) -> int:
	return g.house.lines.map(func(l: Dictionary) -> String: return l.text).find(words)


## On the open board: choose the line that says `words`.
func choose_line(words: String) -> bool:
	var line := line_of(words)
	if line < 0 or not g.house.lines[line].act.is_valid():
		return fail("%s has no \"%s\" to choose (has %s)" % [_place(g.house), words, g.house.lines.map(func(l: Dictionary) -> String: return l.text)])
	note("choose \"%s\"" % words)
	g.house.lines[line].act.call()
	return true


## Go into building `house` of this map and on from inside it into `map`: turn to the way on
## that the building's board shows beside its people, and answer Enter, as a player does.
func go_on_from(house: int, map: String) -> bool:
	if not await enter_house(house):
		return false
	var ways: Array = range(g.house.people().size()).filter(func(i: int) -> bool: return g.house.people()[i].kind == "way")
	if ways.is_empty() or str(g.house.house().way) != map:
		await leave_house()
		return fail("no way on into %s from %s" % [g.world.maps.get(map, map), _place(g.house)])
	g.house.choose(ways[0])
	note("answer Enter on the way on into %s" % g.world.maps.get(map, map))
	g.house.answer(true)
	return await arrive(map)


func leave_house() -> void:
	g.house.close()
	await frames(2)


## Use the thing that starts `event` and wait until it has taken the party into `map`.
func go_through(event: int, map: String, what: String) -> bool:
	if not await go_and_use(event, what):
		return false
	return await arrive(map)


## In an open dock or stable: take the route to `map` from the keeper's list.  Where it
## does not leave today, the party waits for a day it does as a player would: it goes out,
## waits on the game's Rest screen where the door left it (wait_for()), and comes back in
## through the door.
func sail(map: String) -> bool:
	var house: int = g.house.house_id
	var h: Dictionary = g.world.houses[str(house)]
	var route := {}
	for r in h.get("routes", []):
		if str(r.get("map", "")) == map:
			route = r
			break
	if route.is_empty():
		return fail("%s has no route to %s" % [h.name, map])
	if not route.get("built", g.world.maps.has(map)):     # the board greys such a route out
		await leave_house()
		return fail("the route to %s leads to a map that is not built" % map)
	var bit := int(route.get("qbit", 0))
	if bit != 0 and not g.qbits.has(bit):     # the board leaves it out on every day
		await leave_house()
		return fail("%s goes to %s only once quest bit %d is set" % [h.name, map, bit])
	if not g.runs_today(route):
		note("%s does not go to %s on %s" % [h.name, g.world.maps.get(map, map), g.date()])
		await leave_house()
		if not await wait_for(house, route) or not await enter_house(house):
			return false
	var line := -1
	for i in g.house.lines.size():
		if g.house.lines[i].act.is_valid() and g.house.lines[i].act.get_bound_arguments() == [route]:
			line = i
	if line < 0:
		await leave_house()
		return fail("%s does not offer the route to %s on %s" % [h.name, map, g.date()])
	note("travel to %s (%s)" % [g.world.maps.get(map, map), g.house.lines[line].text])
	g.house.lines[line].act.call()
	return await arrive(map)


## Wait on the game's Rest screen until building `house` lets the party in and, where one is
## given, its `route` leaves, as a player would: press R, click the waits where the game has
## them (_next_wait()), then Exit Rest.  Where the game will not open the screen (a hostile
## creature near, or not on the ground: its words in the status bar), the party walks off into
## the open and presses R again, once.  A second 3:00 without a rest makes everyone Weak and
## eats a food, so once one has gone by the party rests before a wait that passes the next
## (rest_up()): twice, when the first rest itself passes 3:00.  The date waited to goes into
## `waits`.
func wait_for(house: int, route := {}) -> bool:
	var h: Dictionary = g.world.houses[str(house)]
	return await _wait_until(
		func() -> bool: return g.house.open_at(h, g.hour()) and _leaves_today(route),
		func() -> String: return _next_wait(h, route), WAIT_DAYS,
		"%s has not opened%s" % [h.name, "" if route.is_empty() else " on a day it goes to %s" % route.map])


## The party waits where it stands until the day of the year, counted as the scripts count it
## (`DayOfYear`, 1 to 336), is one from `first` to `last`: from dawn to dawn, a rest in between
## each time, as in wait_for().  So many nights are spent in open country (_to_open_country()).
func wait_for_season(first: int, last: int) -> bool:
	return await _to_open_country() and await _wait_until(
		func() -> bool: return g.day_of_year() >= first and g.day_of_year() <= last,
		func() -> String: return "dawn", g.YEAR, "none of the days %d to %d of the year has come" % [first, last])


## R, and the waits `next` names, one after the other, until `there` holds; then Exit Rest.
## Fails after `days` days with what has `not_come`.
func _wait_until(there: Callable, next: Callable, days: int, not_come: String) -> bool:
	if not await open_rest_screen():
		return false
	var from: float = g.time
	while not there.call():
		if g.time - from > days * g.DAY:
			return fail("%s in %d days of waiting" % [not_come, days])
		var button: String = next.call()
		if g.team.days_without_rest > 0 and _passes_count_hour(button):
			if not await rest_up():
				return false
		elif not await click_rest_screen(button):
			return false
	var to: String = g.date()
	var passed: int = g.day() - g.day(from)
	var count := passed if passed > 0 else roundi((g.time - from) / 60.0)
	await click_rest_screen("exit")
	waits.append(to)
	note("wait %d %s%s, to %s" % [count, "day" if passed > 0 else "hour", "" if count == 1 else "s", to])
	return true


## Rest & Heal 8 Hours where the party stands, or in the open near it, and back to the world.
func rest() -> bool:
	return await open_rest_screen() and await rest_up() and await click_rest_screen("exit")


## The wait a player clicks next to find building `h` open on a day `route` leaves (empty: on
## any day): Wait until Dawn while the route does not leave today, or where the building
## does not open before dawn; else Wait 1 Hour.
func _next_wait(h: Dictionary, route: Dictionary) -> String:
	if _leaves_today(route):
		for ahead in range(1, g.rest.hours_to_dawn(g.hour())):
			if g.house.open_at(h, (g.hour() + ahead) % 24):
				return "hour"
	return "dawn"


## `route` leaves today; with none asked for (empty), any day will do.
func _leaves_today(route: Dictionary) -> bool:
	return route.is_empty() or g.runs_today(route)


## Whether the wait of `button` passes the hour at which the game counts a day without a rest
## (main.gd COUNT_HOUR).
func _passes_count_hour(button: String) -> bool:
	var waited: int = g.rest.hours_to_dawn(g.hour()) if button == "dawn" else 1
	return range(1, waited + 1).any(func(k: int) -> bool: return (g.hour() + k) % 24 == g.COUNT_HOUR)


## Rest & Heal 8 Hours on the open Rest screen, which closes it, and press R again.  Where
## an encounter breaks the rest, the group that came keeps the game from opening the
## screen: the party walks away from it as from any hostile creature (open_rest_screen()),
## with one member awake, and lies down again.
func rest_up() -> bool:
	for attempt in RESTS:
		g.last_message = ""
		if not await click_rest_screen("rest"):
			return false
		var broken: bool = g.last_message == g.rest.texts.encounter
		if not broken and g.rest_open():
			return fail("Rest & Heal did not rest: \"%s\"" % g.last_message)
		note("%s, %s" % ["an encounter breaks the rest" if broken else "rest eight hours", g.date()])
		if not await open_rest_screen():
			return false
		if not broken:
			return true
	return fail("%d encounters in a row broke the rest in %s" % [RESTS, g.level.map])


## Press R where the party stands, as a player does.  Where the game refuses, walk into the
## open (_into_the_open()) and press it again, once.  True once the Rest screen is open;
## else the failure names the game's refusal.
func open_rest_screen() -> bool:
	if g.rest == null:
		return fail("this build has no Rest screen to wait on")
	var refusal := ""
	for attempt in 2:
		await frames(2)
		g.last_message = ""
		note("press R at %s in %s" % [_v(g.player.global_position), g.level.map])
		_press(KEY_R)
		if g.rest_open():
			return true
		refusal = g.last_message if g.last_message != "" else "nothing opened"
		note("the game says: \"%s\"" % refusal)
		if attempt == 0 and not await _into_the_open():
			break
	return fail("the Rest screen will not open in %s: \"%s\"" % [g.level.map, refusal])


func _press(key: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.shift_pressed = shift
	event.pressed = true
	g._unhandled_input(event)


## Shift+K, the viewer's own, which the game does not have: Perception 15 for every member, for the
## doors that ask for more than a new party has, with all that comes with it (party.gd, learn_next()).
func learn() -> void:
	_press(KEY_K, true)
	note("press Shift+K: \"%s\"" % g.last_message)


## Shift+K until each member has its own skills, spells and statistics again.
func forget() -> void:
	while g.team.learned >= 0:
		_press(KEY_K, true)
	note("press Shift+K until it says \"%s\"" % g.last_message)


## Off the doorstep into the open, where the game opens the Rest screen: away from the
## nearest hostile creature that keeps it from opening (party.gd enemy_near(), within
## rest.gd hostile_reach()), to beyond that reach with no other hostile one within it;
## with none near, a few metres back from the door.  Straight away first, then turning
## further aside (OPEN_TURNS).  Not on the sea bed: the mesh lies there, but the party
## stands on the water above it.  True once the party stands there.
func _into_the_open() -> bool:
	var at: Vector3 = g.player.global_position
	var reach: float = g.rest.hostile_reach()
	var herd: Node = g.level.herd
	var enemy = g.team.enemy_near(herd, at, reach) if herd != null else null
	var from: Vector3 = at if enemy == null else Vector3(enemy.place.x, at.y, enemy.place.z)
	var away: Vector3 = Vector3(at.x - from.x, 0.0, at.z - from.z).normalized() if enemy != null \
		else g.player.global_transform.basis.z    # the party faces the door: behind it
	var far: float = OPEN_STEP if enemy == null else reach / 100.0 + OPEN_MARGIN
	for turn in OPEN_TURNS:
		var to: Vector3 = from + away.rotated(Vector3.UP, deg_to_rad(turn)) * far
		await bake([to])
		var spot := NavigationServer3D.map_get_closest_point(_nav, to)
		if not _may_rest_at(spot):
			continue
		note("walk into the open, away from %s" % ("the door" if enemy == null else "the %s at %s" % [
			enemy.title, _v(enemy.place)]))
		return await walk_to(spot)
	return false


## Whether the party can walk to `spot` and the game opens the Rest screen there: with no
## hostile creature near, and not on the sea bed (_into_the_open()).
func _may_rest_at(spot: Vector3) -> bool:
	var herd: Node = g.level.herd
	return _reaches(spot) and (herd == null or g.team.enemy_near(herd, spot, g.rest.hostile_reach()) == null) \
		and (g.level.inside or g.level.floor_at(spot.x, spot.z).y <= spot.y + 0.5)


## Outdoors: walk to the nearest place in open country, where no encounter breaks a rest: they
## come only near something built (level.gd, _encounter_place()).
func _to_open_country() -> bool:
	var at: Vector3 = g.player.global_position
	for ring in range(0, int(COUNTRY_FAR / COUNTRY_STEP) + 1):
		for k in COUNTRY_WAYS if ring > 0 else 1:
			var to: Vector3 = at + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / COUNTRY_WAYS) * ring * COUNTRY_STEP
			if not _in_open_country(to):
				continue
			to = g.level.floor_at(to.x, to.z)
			await bake([to])
			var spot := NavigationServer3D.map_get_closest_point(_nav, to)
			if _in_open_country(spot) and _may_rest_at(spot):
				note("walk into open country, %.0f m off" % at.distance_to(spot))
				return await walk_to(spot)
	return fail("no open country within %.0f m of %s in %s" % [COUNTRY_FAR, _v(at), g.level.map])


## Whether everything built on the map is too far from `p` for an encounter to come there.
func _in_open_country(p: Vector3) -> bool:
	var away: Array = g.level.ENCOUNTER_OUTSIDE
	return not g.level.near_built(p, float(away[0]) + float(away[1]) + COUNTRY_MARGIN)


## Click button `name` of the Rest screen where the game has it (rest.gd BUTTONS), and wait
## until the rest or the wait it starts is over.  False (and a failure) if it does not end.
func click_rest_screen(name: String) -> bool:
	var r: Control = g.rest
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = r.window_point(r.BUTTONS[name].box.get_center())
	r._gui_input(click)
	for i in WAIT_FRAMES:
		if r.state == r.NONE:
			return true
		await tree.process_frame
	return fail("%s on the Rest screen has not ended after %d drawn frames, at %s" % [name, WAIT_FRAMES, g.date()])


func arrive(map: String) -> bool:
	for i in 300:
		await tree.physics_frame
		if g.level.map == map and not g._changing:
			await frames(30)        # land on the ground
			return true
	return fail("did not arrive in %s (in %s)" % [map, g.level.map])


## Walk off this outdoor map into `map`, the one beside it, as a player goes on foot from
## one map to the next: to a point a few metres inside the edge, `along` game units along
## it, then straight on over the line, and Yes on the screen that asks to leave.  The days
## the screen names go by.
func cross_edge(map: String, along: float) -> bool:
	var here: String = g.level.map
	var out := Vector2.ZERO     # the way out, in the game's x (east) and y (north)
	for side in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, -1)]:
		if g.beside(here, side.x * (g.BORDER + 1.0), side.y * (g.BORDER + 1.0)) == map:
			out = side
	if out == Vector2.ZERO:
		return fail("%s is not beside %s" % [map, here])
	var at: Vector2 = out * (g.BORDER - EDGE_INSIDE) + Vector2(absf(out.y), absf(out.x)) * along
	var goal: Vector3 = g.level.floor_at(at.x / 100.0, -at.y / 100.0)
	var what := "the edge of %s, towards %s" % [g.level.info.title, g.world.maps.get(map, map)]
	var search := Search.new()
	while true:
		await bake([goal], search.margin())
		var near := NavigationServer3D.map_get_closest_point(_nav, goal)
		if _reaches(near):
			note("walk to " + what)
			if not await walk_to(near):
				return false
			break
		var look := await _look_further(near, what, search)
		if look == Look.FAILED:
			return false
		if look == Look.NOTHING:
			return fail("%s cannot be reached from %s" % [what, _v(g.player.global_position)])
	var p: CharacterBody3D = g.player
	p.rotation = Vector3(0.0, atan2(-out.x, out.y), 0.0)
	p.auto_walk = Vector3.FORWARD
	for i in 60 * 30:
		await tree.physics_frame
		if g.house.visible:
			break
	p.auto_walk = Vector3.ZERO
	if not (g.house.visible and g.house.asking()):
		return fail("walking over the edge of %s at %s, nothing asked to leave" % [here, _v(p.global_position)])
	note("answer Yes: walk on to %s" % _place(g.house))
	g.house.answer(true)
	return await arrive(map)


func _hint(event: int) -> String:
	var e = g.level.info.events.get(str(event))
	return str(e.get("hint", "?")) if e != null else "?"


static func _length(path: PackedVector3Array) -> float:
	var m := 0.0
	for k in range(1, path.size()):
		m += path[k].distance_to(path[k - 1])
	return m


static func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
