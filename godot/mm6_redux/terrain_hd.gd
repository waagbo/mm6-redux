extends RefCounted
## The high resolution ground of an outdoor map, from res://terrain_hd/<map>/
## and the materials all maps share in res://terrain_hd/materials/ (tools/hd_terrain.py).  It stands in for the "terrain" and "shore_water"
## meshes of the converted map: a finer height grid with a sea bed, drawn by a shader that
## mixes four ground materials by a map of what lies where.
##
## The object holds the numbers (heights of both versions of the ground); build() adds the
## visible ground and its collision shape to a level.

const DIR := "res://terrain_hd/%s/"
const SHARED := "res://terrain_hd/materials/"       # ground materials and patterns, the same for every map

const RELIEF_BUMP := 4.0   # the shader's `relief` while the level's relief switch is on
## The layers of a map whose terrain.json names none (made before maps had their own).
const LAYERS := [{name = "dirt", grows = false}, {name = "grass", grows = true},
	{name = "rock", grows = false}, {name = "cobble", grows = false}]

static var _open := {}      # map -> this object, kept for the session

var map: String
var meta: Dictionary
var size: int               # heights along a side
var cell: float             # metres between two heights
var square: float           # metres per map square of the game
var origin: Vector2         # world x, z of the first height
var extent: float           # metres along a side
var sea: float
var heights: PackedFloat32Array
var base: PackedFloat32Array       # the game's own 128 x 128 heights, in metres
var ground: ShaderMaterial
var water: ShaderMaterial
var shapes := {}            # node name -> the mesh drawn in its place: buildings that are round or stood in the air
var shape_place := Transform3D.IDENTITY      # those meshes hold game units: this takes them to the world


static func available(map_name: String) -> bool:
	return FileAccess.file_exists(DIR % map_name + "terrain.json") and FileAccess.file_exists(SHARED + "materials.json")


## The data of a map's high resolution ground, or null if it has not been made.
static func open(map_name: String) -> RefCounted:
	if _open.has(map_name):
		return _open[map_name]
	if not available(map_name):
		return null
	var t: RefCounted = new()
	t._read(map_name)
	_open[map_name] = t
	return t


func _read(map_name: String) -> void:
	map = map_name
	var dir := DIR % map
	meta = JSON.parse_string(FileAccess.get_file_as_string(dir + "terrain.json"))
	size = int(meta.size)
	square = float(meta.square)
	cell = square / float(meta.mesh)
	extent = square * float(meta.squares)
	origin = Vector2(-64.0 * square, -64.0 * square)
	sea = float(meta.sea)
	heights = FileAccess.get_file_as_bytes(dir + "height.f32").to_float32_array()
	base = FileAccess.get_file_as_bytes(dir + "base.f32").to_float32_array()
	# Buildings drawn again for this ground (tools/hd_buildings.py), under the names they
	# have in the map's own mesh; a face the level builds itself is "face_<model>_<face>".
	if ResourceLoader.exists(dir + "buildings.gltf"):
		var scene: Node = (load(dir + "buildings.gltf") as PackedScene).instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			shapes[String(node.name)] = (node as MeshInstance3D).mesh
			shape_place = (node.get_parent() as Node3D).transform
		scene.free()


# ---- heights ---------------------------------------------------------------------------

## Height of the high resolution ground at a place (below sea level where the sea bed is).
func height(x: float, z: float) -> float:
	var u := clampf((x - origin.x) / cell, 0.0, size - 1.001)
	var v := clampf((z - origin.y) / cell, 0.0, size - 1.001)
	var c := int(u)
	var r := int(v)
	var fx := u - c
	var fz := v - r
	var i := r * size + c
	# Two triangles per cell, split the way the drawn grid and the height field shape
	# both split it: along the diagonal from the north-east corner to the south-west one.
	if fx + fz <= 1.0:
		return heights[i] + (heights[i + 1] - heights[i]) * fx + (heights[i + size] - heights[i]) * fz
	var far := heights[i + size + 1]
	return far + (heights[i + size] - far) * (1.0 - fx) + (heights[i + 1] - far) * (1.0 - fz)


## Height of the game's own ground at a place: two flat triangles per square.
func base_height(x: float, z: float) -> float:
	var u := clampf((x - origin.x) / square, 0.0, 126.999)
	var v := clampf((z - origin.y) / square, 0.0, 126.999)
	var c := int(u)
	var r := int(v)
	var fx := u - c
	var fz := v - r
	var h0 := base[r * 128 + c]
	var h1 := base[(r + 1) * 128 + c]
	var h2 := base[(r + 1) * 128 + c + 1]
	var h3 := base[r * 128 + c + 1]
	if fz >= fx:
		return h0 + (h1 - h0) * fz + (h2 - h1) * fx
	return h0 + (h3 - h0) * fx + (h2 - h3) * fz


## What one stands on: the ground, or the water where the sea bed lies under it.
func surface(x: float, z: float, hd: bool) -> float:
	return maxf(height(x, z), sea) if hd else base_height(x, z)


## How far something that rests on the game's ground at `p` has to move up or down to rest
## on the high resolution ground.  0 for things that are not on the ground (on a bridge, a roof).
func moved(p: Vector3) -> float:
	var was := base_height(p.x, p.z)
	return surface(p.x, p.z, true) - was if absf(p.y - was) < 0.6 else 0.0


# ---- what is shown -----------------------------------------------------------------------

func _materials() -> void:
	if ground != null:
		return
	var dir := DIR % map
	var height_image := Image.create_from_data(size, size, false, Image.FORMAT_RF, heights.to_byte_array())
	var height_map := ImageTexture.create_from_image(height_image)
	var fine := int(meta.fine_size)
	var slope_image := Image.create_from_data(fine, fine, false, Image.FORMAT_RGH,
		FileAccess.get_file_as_bytes(dir + "slope.rgh"))
	slope_image.generate_mipmaps()
	# The four materials this map mixes: earth, its two kinds of ground, cobbles.  The
	# pictures are shared by all maps; a map made before maps had a list of their own has
	# grass and rock.
	var colours: Array[Image] = []
	var surfaces: Array[Image] = []
	var across := PackedVector2Array()
	var grows := PackedFloat32Array()
	var shared: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHARED + "materials.json"))
	var known := {}
	for layer in shared.layers:
		known[layer.name] = layer
	for layer in meta.get("layers", LAYERS):
		colours.append(_layer(SHARED + "%s_a.png" % layer.name))
		surfaces.append(_layer(SHARED + "%s_n.png" % layer.name))
		var size_of: Array = known[layer.name].across
		across.append(Vector2(size_of[0], size_of[1]))
		grows.append(1.0 if layer.grows else 0.0)
	var colour_array := Texture2DArray.new()
	colour_array.create_from_images(colours)
	var surface_array := Texture2DArray.new()
	surface_array.create_from_images(surfaces)

	# The water line: which kind of shore square each map square is, and the outline of
	# each kind as distances, at the resolution the game drew them.
	var squares := int(meta.squares)
	var index_map := ImageTexture.create_from_image(Image.create_from_data(squares, squares, false,
		Image.FORMAT_R8, FileAccess.get_file_as_bytes(dir + "shore_index.r8")))
	# The same line every 64 cm: how far it is moved to round the coast's staircase, and
	# the distance to it for squares that have no outline.
	var wide_size := int(meta.splat_size) / 2
	var wide_map := ImageTexture.create_from_image(Image.create_from_data(wide_size, wide_size, false,
		Image.FORMAT_RG8, FileAccess.get_file_as_bytes(dir + "shore_wide.rg8")))
	var kinds := maxi(int(meta.shore_kinds), 1)
	var pixels := maxi(int(meta.shore_pixels), 1)
	var all_outlines := FileAccess.get_file_as_bytes(dir + "shore_tiles.r8")
	all_outlines.resize(kinds * pixels * pixels)      # a map without a shore still gets one blank outline
	var outlines: Array[Image] = []
	for k in kinds:
		var one := Image.create_from_data(pixels, pixels, false, Image.FORMAT_R8,
			all_outlines.slice(k * pixels * pixels, (k + 1) * pixels * pixels))
		one.generate_mipmaps()
		outlines.append(one)
	var outline_array := Texture2DArray.new()
	outline_array.create_from_images(outlines)
	var rim: Array = meta.get("rim", [0.26, 0.28, 0.28])

	ground = ShaderMaterial.new()
	ground.shader = load("res://shaders/terrain_hd.gdshader")
	ground.set_shader_parameter("height_map", height_map)
	ground.set_shader_parameter("slope_map", ImageTexture.create_from_image(slope_image))
	ground.set_shader_parameter("slope_size", float(fine))
	ground.set_shader_parameter("splat_map", load(dir + "splat.png"))
	ground.set_shader_parameter("shade_map", load(dir + "shade.png"))
	ground.set_shader_parameter("noise_map", load(SHARED + "noise.png"))
	ground.set_shader_parameter("caustics", load(SHARED + "water_tile.png"))
	ground.set_shader_parameter("ground_colour", colour_array)
	ground.set_shader_parameter("ground_surface", surface_array)
	ground.set_shader_parameter("across", across)
	ground.set_shader_parameter("grows", grows)
	ground.set_shader_parameter("origin", origin)
	ground.set_shader_parameter("extent", extent)
	ground.set_shader_parameter("cell", cell)
	ground.set_shader_parameter("sea", sea)
	ground.set_shader_parameter("shore_range", float(meta.shore_range))

	water = ShaderMaterial.new()
	water.shader = load("res://shaders/water_hd.gdshader")
	water.set_shader_parameter("height_map", height_map)
	water.set_shader_parameter("height_size", float(size))
	water.set_shader_parameter("waves", load(SHARED + "water_n.png"))
	water.set_shader_parameter("noise_map", load(SHARED + "noise.png"))
	water.set_shader_parameter("origin", origin)
	water.set_shader_parameter("extent", extent)
	water.set_shader_parameter("sea", sea)
	for m in [ground, water]:
		m.set_shader_parameter("shore_index", index_map)
		m.set_shader_parameter("shore_tiles", outline_array)
		m.set_shader_parameter("shore_kinds", float(kinds))
		m.set_shader_parameter("shore_reach", float(meta.shore_reach))
		m.set_shader_parameter("shore_wide", wide_map)
		m.set_shader_parameter("shore_shift", float(meta.shore_shift))
		m.set_shader_parameter("square", square)
	ground.set_shader_parameter("rim_colour", Color(rim[0], rim[1], rim[2]))


func _layer(path: String) -> Image:
	var im: Image = (load(path) as Texture2D).get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	if not im.has_mipmaps():
		im.generate_mipmaps()
	return im


## The relief switch of the level (key B): the materials' surface detail stands out further.
func set_bump(on: bool) -> void:
	if ground != null:
		ground.set_shader_parameter("relief", RELIEF_BUMP if on else 1.0)


## Add the ground to a level: pieces of one flat grid that the shader lifts to the heights,
## and one height field shape on `body` for walking and for rays.
func build(parent: Node3D, body: StaticBody3D) -> void:
	_materials()
	var holder := Node3D.new()
	holder.name = "TerrainHD"
	parent.add_child(holder)
	var pieces := int(meta.mesh)
	var quads := int(meta.squares)
	var side := quads * cell
	var plane := PlaneMesh.new()
	plane.size = Vector2(side, side)
	plane.subdivide_width = quads - 1
	plane.subdivide_depth = quads - 1
	plane.material = ground
	var low := float(meta.low) - 0.5
	var tall := float(meta.high) - low + 1.0
	for r in pieces:
		for c in pieces:
			var piece := MeshInstance3D.new()
			piece.name = "piece_%d_%d" % [r, c]
			piece.mesh = plane
			piece.position = Vector3(origin.x + (c + 0.5) * side, 0.0, origin.y + (r + 0.5) * side)
			# The mesh itself is flat: tell the engine how tall the lifted piece is.
			piece.custom_aabb = AABB(Vector3(-side / 2.0, low, -side / 2.0), Vector3(side, tall, side))
			holder.add_child(piece)

	# A height field wants one unit between its points: store heights in cells and scale
	# the shape evenly back to metres.
	var field := HeightMapShape3D.new()
	field.map_width = size
	field.map_depth = size
	var in_cells := PackedFloat32Array()
	in_cells.resize(heights.size())
	for i in heights.size():
		in_cells[i] = heights[i] / cell
	field.map_data = in_cells
	var cs := CollisionShape3D.new()
	cs.name = "terrain_hd"
	cs.shape = field
	cs.scale = Vector3.ONE * cell
	# Half a millimetre off the grid: a ray straight down the line between two cells goes
	# through a height field, and the game puts many things on round coordinates.
	cs.position = Vector3(origin.x + extent / 2.0 + 0.00037, 0.0, origin.y + extent / 2.0 + 0.00053)
	body.add_child(cs)
