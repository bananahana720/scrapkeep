extends Node3D

# The land Camp stands on: the canyon floor the ball rolls on, the walls round it, the stones
# at their feet and the far country beyond. tools/camp_land.py and tools/camp_cliff_bake.gd
# make the files. Everything counts in metres from this node.

const Recipes := preload("res://src/world/park/park_recipes.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const CampRubble := preload("res://src/world/camp_rubble.gd")

const ID := "camp"
const DIR := "res://assets/park/camp/"
const MODEL := "res://assets/models/camp/camp_ground.glb"
const SIDE := 385
const SOLID_M := 192.0

# The land has a layer of its own, which the lamps leave out of their shadows: it is the most there is to draw
# in Camp, and nothing lies on the far side of it.
const LAND_LAYER := 1 << 11

var surface
var _heights := PackedFloat32Array()
var _home := Vector3.ZERO
var _last_sun := {}
var _stones: CampRubble


# `paints` is the WorldSurface that puts World 1's rock and soil on the card. The land is made in the pieces
# handed back, each short enough for one frame.
func pieces(home: Vector3, last_sun: Dictionary, paints) -> Array[Callable]:
	name = "CampLand"
	surface = paints
	_home = home
	_last_sun = last_sun
	_read_heights()
	_stones = CampRubble.new()
	add_child(_stones)
	_stones.read_ahead(ID)
	return [_make_solid, surface.load_park.bind(ID, []), _lay_ground, _hang_cliffs, _strew_stones]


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
	_stones.hang_up()
	var stone := _paint("camp_stone.gdshader")
	for view: MultiMeshInstance3D in _stones.find_children("*", "MultiMeshInstance3D", true, false):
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
	var u := clampf(x + SOLID_M, 0.0, SIDE - 1.001)
	var v := clampf(z + SOLID_M, 0.0, SIDE - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var k := j * SIDE + i
	return lerpf(lerpf(_heights[k], _heights[k + 1], u), lerpf(_heights[k + SIDE], _heights[k + SIDE + 1], u), v)


# The way up from the ground there, as wide as a thing of that size feels it.
func slope(x: float, z: float, reach := 1.0) -> Vector3:
	return Vector3(height(x - reach, z) - height(x + reach, z), 2.0 * reach, height(x, z - reach) - height(x, z + reach)).normalized()


func _read_heights() -> void:
	var file := FileAccess.open_compressed(DIR + "solid.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		push_error("camp_ground: %ssolid.bin is missing" % DIR)
		_heights.resize(SIDE * SIDE)
		return
	_heights = file.get_buffer(SIDE * SIDE * 4).to_float32_array()


func _make_solid() -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(Recipes.WORLD_LAYER, true)
	var shape := HeightMapShape3D.new()
	shape.map_width = SIDE
	shape.map_depth = SIDE
	shape.map_data = _heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


func _paint(shader: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load(DIR + shader)
	paint.set_shader_parameter("home", _home)
	for key: String in _last_sun:
		paint.set_shader_parameter(key, _last_sun[key])
	return paint
