extends RefCounted

# A cloth of a place to stay (stay_place.gd): sail canvas with seams and a hem, hung by loops from a yard, with one broad
# painted bar for each step, so the steps are counted by shape as well as by how many cloths are up. It is the sheet of
# the high decks (sailcloth.gdshader): one belly, and the wind moves it most in the middle and at its free foot.

const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const SAILCLOTH := preload("res://assets/materials/highdraft/sailcloth.gdshader")
const WEAVE := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"

const CANVAS := Color("ead9b4")
const HEM := Color("8f7a55")
const PAINT := Color("a8341f")
const ROPE := Color("4a3b2e")
const STRIP_M := 2.4
const CELL_M := 0.8
const BELLY := 0.1
const HEM_M := 0.35
# The bars lie in this part of the height, and are this share of the width and of their own place in it.
const BARS_FROM := 0.14
const BARS_TO := 0.9
const BAR_WIDE := 0.72
const BAR_THICK := 0.56
const BAR_MAX_M := 2.6
# Paint and hem lie this far over the canvas, on both sides of it.
const OVER_M := 0.04
const YARD_R := 0.2
const YARD_OUT_M := 0.7
const LOOP_R := Vector2(0.3, 0.42)
const LOOP_EVERY_M := 1.3


# The yard is at the origin and the cloth hangs from it: the child "Cloth" is the part that is furled. It bellies to +z.
static func build(size: Vector2, bars: int) -> Node3D:
	var sail := Node3D.new()
	var cloth := MeshInstance3D.new()
	cloth.name = "Cloth"
	cloth.mesh = ArrayMesh.new()
	cloth.position.y = -LOOP_R.y
	cloth.extra_cull_margin = 1.0
	sail.add_child(cloth)
	_patch(cloth, size, Rect2(0.0, 0.0, 1.0, 1.0), [0.0], CANVAS)
	var hem := Vector2(HEM_M, HEM_M) / size
	for band in [Rect2(0.0, 0.0, 1.0, hem.y), Rect2(0.0, 1.0 - hem.y, 1.0, hem.y), Rect2(0.0, 0.0, hem.x, 1.0), Rect2(1.0 - hem.x, 0.0, hem.x, 1.0)]:
		_patch(cloth, size, band, [-OVER_M, OVER_M], HEM)
	var place := (BARS_TO - BARS_FROM) / bars
	var thick := minf(place * BAR_THICK, BAR_MAX_M / size.y)
	for i in bars:
		var middle := BARS_FROM + (i + 0.5) * place
		_patch(cloth, size, Rect2(0.5 - BAR_WIDE * 0.5, middle - thick * 0.5, BAR_WIDE, thick), [-OVER_M, OVER_M], PAINT)
	sail.add_child(_yard(size.x))
	return sail


# A piece of the sheet, given in shares of its width and height from the upper corner. Every piece is cut from the same
# surface, so the wind moves them together.
static func _patch(cloth: MeshInstance3D, size: Vector2, part: Rect2, lifts: Array, colour: Color) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := Vector2i((part.size * size / CELL_M).ceil())
	var first := 0
	for lift: float in lifts:
		for j in cells.y + 1:
			for i in cells.x + 1:
				var at := part.position + part.size * Vector2(i, j) / Vector2(cells)
				var out := _normal(size, at)
				tool.set_uv(Vector2(at.x, -at.y) * size)
				tool.set_color(Color(_loose(at), 0.0, 0.0))
				tool.set_normal(out)
				tool.add_vertex(_point(size, at) + out * lift)
		for j in cells.y:
			for i in cells.x:
				var a := first + j * (cells.x + 1) + i
				for index in [a, a + 1, a + cells.x + 1, a + 1, a + cells.x + 2, a + cells.x + 1]:
					tool.add_index(index)
		first += (cells.x + 1) * (cells.y + 1)
	var mesh := cloth.mesh as ArrayMesh
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _canvas(colour, size))


static func _point(size: Vector2, at: Vector2) -> Vector3:
	var out := BELLY * size.y * sin(PI * pow(at.y, 0.8)) * (1.0 - pow(2.0 * at.x - 1.0, 4.0) * 0.6)
	return Vector3((at.x - 0.5) * size.x, -at.y * size.y, out)


static func _normal(size: Vector2, at: Vector2) -> Vector3:
	var right := _point(size, Vector2(minf(at.x + 0.01, 1.0), at.y)) - _point(size, Vector2(maxf(at.x - 0.01, 0.0), at.y))
	var down := _point(size, Vector2(at.x, minf(at.y + 0.01, 1.0))) - _point(size, Vector2(at.x, maxf(at.y - 0.01, 0.0)))
	return down.cross(right).normalized()


static func _loose(at: Vector2) -> float:
	return 0.45 * sin(PI * at.y) + 0.4 * at.y


static func _canvas(colour: Color, size: Vector2) -> ShaderMaterial:
	var canvas := ShaderMaterial.new()
	canvas.shader = SAILCLOTH
	canvas.set_shader_parameter("weave", load(WEAVE))
	canvas.set_shader_parameter("canvas", colour)
	if colour != CANVAS:
		# The shader sews in strips of ochre. Paint and hem are one colour.
		canvas.set_shader_parameter("ochre", colour)
	canvas.set_shader_parameter("strip_m", size.x / maxf(1.0, roundf(size.x / STRIP_M)))
	canvas.set_shader_parameter("dent", Vector4(0.0, 900.0, 1.0, 1.0))
	canvas.set_shader_parameter("across", Vector3.RIGHT)
	canvas.set_shader_parameter("along", Vector3.UP)
	return canvas


# The yard and the loops round it, in one mesh.
static func _yard(wide: float) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bar := CylinderMesh.new()
	bar.top_radius = YARD_R
	bar.bottom_radius = YARD_R
	bar.height = wide + 2.0 * YARD_OUT_M
	bar.radial_segments = 10
	bar.rings = 1
	tool.append_from(bar, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO))
	var view := MeshInstance3D.new()
	view.name = "Yard"
	view.mesh = tool.commit()
	(view.mesh as ArrayMesh).surface_set_material(0, CraftMeshes.weathered_material(Palette.RUST, 0.9, 0.0, 0.0, "stay_yard", false))
	tool.clear()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := TorusMesh.new()
	ring.inner_radius = LOOP_R.x
	ring.outer_radius = LOOP_R.y
	ring.rings = 14
	ring.ring_segments = 6
	var loops := maxi(2, roundi((wide - HEM_M) / LOOP_EVERY_M) + 1)
	for i in loops:
		var x := lerpf(-0.5, 0.5, float(i) / (loops - 1)) * (wide - HEM_M)
		tool.append_from(ring, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, -YARD_R * 0.6, 0.0)))
	tool.commit(view.mesh)
	(view.mesh as ArrayMesh).surface_set_material(1, CraftMeshes.weathered_material(ROPE, 0.95, 0.0, 0.0, "stay_rope", false))
	return view
