extends Node3D

# The land Camp stands on: the canyon floor the ball rolls on, the walls round it, the stones
# at their feet and the far country beyond. tools/camp_land.py and tools/camp_cliff_bake.gd
# make the files. Everything counts in metres from this node.

const Recipes := preload("res://src/world/park/park_recipes.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Rubble := preload("res://src/world/park/rubble.gd")

const ID := "camp"
const DIR := "res://assets/park/camp/"
const MODEL := "res://assets/models/camp/camp_ground.glb"
const SIDE := 385
const SOLID_M := 192.0
# Beyond that the land goes on as it is drawn, in cells of two metres, for a ball that got up over the rim.
const RIM_SIDE := 801
const RIM_STEP := 2.0
const RIM_M := 800.0
# It is made in squares, so many to a side, a row of them in a frame.
const RIM_TILES := 4

# The land has a layer of its own, which the lamps leave out of their shadows: it is the most there is to draw
# in Camp, and nothing lies on the far side of it.
const LAND_LAYER := 1 << 11

var surface
var _heights := PackedFloat32Array()
var _rim := PackedFloat32Array()
var _home := Vector3.ZERO
var _last_sun := {}


# `paints` is the WorldSurface that puts World 1's rock and soil on the card. The land is made in the pieces
# handed back, each short enough for one frame.
func pieces(home: Vector3, last_sun: Dictionary, paints) -> Array[Callable]:
	name = "CampLand"
	surface = paints
	_home = home
	_last_sun = last_sun
	_heights = _read("solid.bin", SIDE)
	return [_make_solid, _read_rim, _make_rim_solid.bind(0), _make_rim_solid.bind(1), _make_rim_solid.bind(2),
		_make_rim_solid.bind(3), _make_seam_solid, surface.load_park.bind(ID, []), _lay_ground, _hang_cliffs, _strew_stones]


# The files the land is made of, for whoever reads them in beforehand.
static func files() -> Array[String]:
	var out: Array[String] = [MODEL, DIR + "marks.png"]
	for model: String in Rubble.MODELS["w1"] + Rubble.SMALL:
		out.append(Rubble.KIT % model)
	return out


func _lay_ground() -> void:
	var ground := _paint("camp_ground.gdshader")
	ground.set_shader_parameter("marks", load(DIR + "marks.png"))
	ground.set_shader_parameter("cliff_mask", CliffSkin.mask(ID))
	var land: Node3D = (load(MODEL) as PackedScene).instantiate()
	land.name = "Ground"
	for view: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		view.material_override = ground
		view.layers = LAND_LAYER
	add_child(land)


func _hang_cliffs() -> void:
	var rock := _paint("camp_rock.gdshader")
	var cliffs := CliffSkin.new()
	add_child(cliffs)
	cliffs.start(ID, false)
	for tile: MeshInstance3D in cliffs.get_children():
		tile.material_override = rock
		tile.layers = LAND_LAYER


func _strew_stones() -> void:
	var stones := Rubble.new()
	add_child(stones)
	stones.start(ID, false)
	var stone := _paint("camp_stone.gdshader")
	for view: MultiMeshInstance3D in stones.find_children("*", "MultiMeshInstance3D", true, false):
		if view.material_override != null:
			view.material_override = stone


# Another time of day: what of the sun still falls on the land.
func shine(last_sun: Dictionary) -> void:
	for view: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		var paint := view.material_override as ShaderMaterial
		if paint != null:
			for key: String in last_sun:
				paint.set_shader_parameter(key, last_sun[key])


# The height of the solid ground, a flat step to nothing outside it.
func height(x: float, z: float) -> float:
	var out := maxf(absf(x), absf(z)) - SOLID_M
	if out > 0.0 and not _rim.is_empty():
		var far := _height_in(_rim, RIM_SIDE, (x + RIM_M) / RIM_STEP, (z + RIM_M) / RIM_STEP)
		if out >= RIM_STEP or minf(absf(x), absf(z)) > SOLID_M:
			return far
		# On the strip between the two solids: what the finer one's edge has more than the wider one's there runs out over it.
		var x_in := clampf(x, -SOLID_M, SOLID_M)
		var z_in := clampf(z, -SOLID_M, SOLID_M)
		var more := _height_in(_heights, SIDE, x_in + SOLID_M, z_in + SOLID_M) \
			- _height_in(_rim, RIM_SIDE, (x_in + RIM_M) / RIM_STEP, (z_in + RIM_M) / RIM_STEP)
		return far + more * (1.0 - out / RIM_STEP)
	return _height_in(_heights, SIDE, x + SOLID_M, z + SOLID_M)


static func _height_in(heights: PackedFloat32Array, side: int, u: float, v: float) -> float:
	u = clampf(u, 0.0, side - 1.001)
	v = clampf(v, 0.0, side - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var k := j * side + i
	return lerpf(lerpf(heights[k], heights[k + 1], u), lerpf(heights[k + side], heights[k + side + 1], u), v)


# The way up from the ground there, as wide as a thing of that size feels it.
func slope(x: float, z: float, reach := 1.0) -> Vector3:
	return Vector3(height(x - reach, z) - height(x + reach, z), 2.0 * reach, height(x, z - reach) - height(x, z + reach)).normalized()


static func _read(from: String, side: int) -> PackedFloat32Array:
	var file := FileAccess.open_compressed(DIR + from, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		push_error("camp_ground: %s%s is missing" % [DIR, from])
		var flat := PackedFloat32Array()
		flat.resize(side * side)
		return flat
	return file.get_buffer(side * side * 4).to_float32_array()


func _make_solid() -> void:
	_add_solid("Solid", _heights, SIDE, 1.0)


func _read_rim() -> void:
	_rim = _read("rim.bin", RIM_SIDE)


# One row of squares of the rock drawn outside the rim, with a hole where the finer solid and the strip round it lie.
func _make_rim_solid(row: int) -> void:
	var cells := int((RIM_SIDE - 1.0) / RIM_TILES)
	var from := int((RIM_M - SOLID_M) / RIM_STEP)
	var hole := PackedFloat32Array()
	hole.resize(RIM_SIDE - 2 * from)
	hole.fill(NAN)
	for column in RIM_TILES:
		var heights := PackedFloat32Array()
		for j in range(row * cells, (row + 1) * cells + 1):
			var line := _rim.slice(j * RIM_SIDE, (j + 1) * RIM_SIDE)
			if j >= from and j < RIM_SIDE - from:
				line = line.slice(0, from) + hole + line.slice(RIM_SIDE - from)
			heights.append_array(line.slice(column * cells, (column + 1) * cells + 1))
		var middle := (Vector2(column, row) + Vector2.ONE * 0.5) * cells * RIM_STEP - Vector2.ONE * RIM_M
		_add_solid("RimSolid%d%d" % [row, column], heights, cells + 1, RIM_STEP, Vector3(middle.x, 0.0, middle.y))


# The strip between the two solids. The finer one has a point every metre along its edge, the wider one every second metre:
# laid edge to edge they would stand apart at every point between.
func _make_seam_solid() -> void:
	var faces := PackedVector3Array()
	var near := SOLID_M
	var far := SOLID_M + RIM_STEP
	for turn in 4:
		var turned := Basis(Vector3.UP, turn * PI * 0.5)
		var at := func(out: float, along: float) -> Vector3:
			var p := (turned * Vector3(out, 0.0, along)).round()
			return Vector3(p.x, height(p.x, p.z), p.z)
		for k in int(2.0 * SOLID_M / RIM_STEP):
			var z := k * RIM_STEP - SOLID_M
			var middle: Vector3 = at.call(near, z + 1.0)
			for corners: Array in [[at.call(near, z), at.call(far, z)], [at.call(far, z), at.call(far, z + RIM_STEP)],
					[at.call(far, z + RIM_STEP), at.call(near, z + RIM_STEP)]]:
				faces.append_array([middle, corners[0], corners[1]])
		var corner: Vector3 = at.call(near, near)
		faces.append_array([corner, at.call(far, near), at.call(far, far), corner, at.call(far, far), at.call(near, far)])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_add_shape("SeamSolid", shape)


func _add_solid(id: String, heights: PackedFloat32Array, side: int, step: float, middle := Vector3.ZERO) -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = side
	shape.map_depth = side
	shape.map_data = heights
	_add_shape(id, shape, step, middle)


func _add_shape(id: String, shape: Shape3D, step := 1.0, middle := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.name = id
	body.position = middle
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(Recipes.WORLD_LAYER, true)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.scale = Vector3(step, 1.0, step)
	body.add_child(collider)
	add_child(body)


func _paint(shader: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load(DIR + shader)
	paint.set_shader_parameter("home", _home)
	for key: String in _last_sun:
		paint.set_shader_parameter(key, _last_sun[key])
	return paint
