extends SceneTree
# smoke: solo timeout=300s

# Close to the lens Terrain3D splits all its squares the same way, and drawn_squares.gd counts on that. This looks at the
# picture: a small mark lies halfway between the two ways, straight under the lens. It shows where the drawn ground passes
# below it.
# - In the Dam, which is not cut anew, the ground itself is drawn from north-east to south-west everywhere.
# - In the Flume the turned squares are drawn where the ball touches them. Left out, they are not.
# Needs a picture. Headless it only checks that there are squares to look at. On Linux:
#   xvfb-run -a godot --rendering-driver opengl3 --audio-driver Dummy --path . -s res://tests/drawn_squares_test.gd
# Planted by hand: GroundSquares.corners(false) in drawn_squares.gd -> the Flume goes red.

const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const T := preload("res://tests/support/t.gd")

const PLACES := 24
# How far apart the two ways lie at the middle of a square that is looked at.
const APART_M := 0.5
const MARK_M := 0.2
const LENS_M := 4.0
const FRAMES := 3

var _t := T.new("drawn_squares_test")
var _park := ""
var _ground
var _lens := Camera3D.new()
var _mark := MeshInstance3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(64, 64)
	_lens.near = 0.1
	_lens.far = 60.0
	_lens.fov = 20.0
	root.add_child(_lens)
	var square := PlaneMesh.new()
	square.size = Vector2.ONE * MARK_M
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color.MAGENTA
	square.material = paint
	_mark.mesh = square
	root.add_child(_mark)
	for park: String in ["park_dam", "park_flume"]:
		await _look_at(park)
	quit(_t.verdict())


func _look_at(park: String) -> void:
	_park = park
	var render := ParkTerrain.make_render(root, "Drawn", park)
	render.set_camera(_lens)
	_ground = ParkTerrain.new()
	root.add_child(_ground)
	render.visible = true
	_ground.start(park, ParkMap.new("res://src/world/park/%s.json" % park), false, render)
	var is_cut: bool = _ground.holes.has(GroundSquares.TURNED)
	var cells := _bent(is_cut)
	var odd := cells.filter(func(cell): return (cell % GroundSquares.CELLS + cell / GroundSquares.CELLS) % 2 == 1).size()
	@warning_ignore("integer_division")
	_t.check(park + ": squares to look at, odd and even places", mini(odd, cells.size() - odd) >= PLACES / 4, "%d and %d" % [odd, cells.size() - odd])
	var squares: Node3D = _ground.find_child("DrawnSquares", true, false)
	_t.eq(park + ": squares of its own are drawn only where some are turned", squares != null, is_cut)
	# Rock and stones that hang over a square would hide the mark.
	for thing: GeometryInstance3D in _ground.find_children("*", "GeometryInstance3D", true, false):
		thing.visible = thing == squares
	if DisplayServer.get_name() == "headless":
		print("drawn_squares_test: headless, the picture is not looked at")
	elif is_cut:
		_t.eq(park + ": the turned squares are drawn where the ball touches them", await _wrong(cells, true), [])
		squares.visible = false
		_ground.terrain3d.material.set_shader_param("drawn_squares", null)
		_t.eq(park + ": without squares of its own none of them is", (await _wrong(cells, true)).size(), cells.size())
	else:
		_t.eq(park + ": the ground is drawn where the ball touches it", await _wrong(cells, false), [])
	_ground.free()
	render.free()


# Open squares where the two ways lie clearly apart, spread over the park.
func _bent(is_cut: bool) -> Array:
	var covered := ParkTerrain.covered_points(_park)
	var found := []
	for cell in GroundSquares.CELLS * GroundSquares.CELLS:
		if _ground.holes[cell] != (GroundSquares.TURNED if is_cut else 0):
			continue
		var at := _corners(cell)
		if absf(_middle(at, true) - _middle(at, false)) > APART_M and _points(cell).all(func(k): return covered[k] == 0 and _is_as_solid(k)):
			found.append(cell)
	@warning_ignore("integer_division")
	return range(0, found.size(), maxi(1, found.size() / PLACES)).map(func(k): return found[k])


func _points(cell: int) -> Array:
	@warning_ignore("integer_division")
	var k := cell / GroundSquares.CELLS * GroundSquares.SIDE + cell % GroundSquares.CELLS
	return [k, k + 1, k + GroundSquares.SIDE, k + GroundSquares.SIDE + 1]


# Under a skin of its own the park lowers the drawn ground (sunk_rows).
func _is_as_solid(k: int) -> bool:
	@warning_ignore("integer_division")
	var at := Vector3(k % GroundSquares.SIDE, 0.0, k / GroundSquares.SIDE) * GroundSquares.STEP - Vector3(GroundSquares.HALF, 0.0, GroundSquares.HALF)
	return absf(_ground.terrain3d.data.get_height(at) - _ground.heights[k]) < 0.01


func _corners(cell: int) -> Array:
	return _points(cell).map(func(k): return _ground.heights[k])


func _middle(at: Array, turned: bool) -> float:
	return GroundSquares.height(at[0], at[1], at[2], at[3], 0.5, 0.5, turned)


# The squares that are not drawn split this way.
func _wrong(cells: Array, turned: bool) -> Array:
	var out := []
	for cell: int in cells:
		var at := _corners(cell)
		var half := (_middle(at, true) + _middle(at, false)) * 0.5
		var x := (cell % GroundSquares.CELLS + 0.5) * GroundSquares.STEP - GroundSquares.HALF
		@warning_ignore("integer_division")
		var z := (cell / GroundSquares.CELLS + 0.5) * GroundSquares.STEP - GroundSquares.HALF
		_mark.position = Vector3(x, half, z)
		_lens.look_at_from_position(Vector3(x, half + LENS_M, z), _mark.position, Vector3.FORWARD)
		# Terrain3D follows the lens in physics steps.
		for k in FRAMES:
			await physics_frame
			await process_frame
		var picture := root.get_texture().get_image()
		@warning_ignore("integer_division")
		var seen := picture.get_pixel(picture.get_width() / 2, picture.get_height() / 2)
		var shows := seen.r > 0.7 and seen.b > 0.7 and seen.g < 0.3
		if shows != (_middle(at, turned) < half):
			out.append(Vector2(x, z))
	return out
