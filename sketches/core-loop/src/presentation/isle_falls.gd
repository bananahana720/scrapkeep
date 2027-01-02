extends RefCounted

# The water that falls from the Hanging Isle. It falls three hundred metres through open air, so each of its three
# streams widens and thins on its way down, breaks into clumps, and is gone as spray before it gets there. It follows the
# same three arcs as the water in the isle's own model, whose tubes end in a point, and stands in for them.
# It hangs on the isle, and tilts and comes down with it.

const PictureLayers := preload("res://src/core/picture_layers.gd")

const FALLS := preload("res://assets/materials/highdraft/isle_falls.gdshader")
# No picture of it at all: every corner of a triangle in one place.
const GONE := preload("res://assets/materials/highdraft/not_drawn.gdshader")

const NAME := "IsleFalls"
const FAR := "landmark_sky_island_far"
# How far each stream starts from the middle of the pipe, and half its width there.
const STREAMS := [[-4.0, 3.6], [0.0, 4.9], [4.0, 3.6]]
const ROWS := 28
# Half as wide again and more: at its end a stream is this many times as wide as at the pipe.
const SPREAD := 3.4
# The share of the height over which a stream loses itself.
const THINS := Vector2(0.22, 1.0)


# Where the middle of a stream is after this share of the time it falls, seen from the middle of the isle.
static func place(spread: float, share: float) -> Vector3:
	var drop := 301.0 - absf(spread) * (19.0 - spread)
	return Vector3(-96.0 - (47.0 + 2.0 * spread) * share - 17.0 * share * share, 191.0 - drop * share * share,
		spread * (1.0 + 2.0 * share) - 41.0 * share * share)


static func half_width(at_pipe: float, share: float) -> float:
	return at_pipe * lerpf(1.0, SPREAD, share * share)


# How much of a stream is still water you can see.
static func body(share: float) -> float:
	return 1.0 - smoothstep(THINS.x, THINS.y, share * share)


# Each point carries: the way the water goes (normal), its side and its share of the fall (uv), half the width there and
# how much water is left (uv2), and which stream it is (red).
static func mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in STREAMS.size():
		var spread: float = STREAMS[k][0]
		for row in ROWS + 1:
			var share := row / float(ROWS)
			var way := (place(spread, share + 0.01) - place(spread, share - 0.01)).normalized()
			for side: float in [-1.0, 1.0]:
				tool.set_normal(way)
				tool.set_uv(Vector2(side, share))
				tool.set_uv2(Vector2(half_width(STREAMS[k][1], share), body(share)))
				tool.set_color(Color(k / float(STREAMS.size()), 0.0, 0.0))
				tool.add_vertex(place(spread, share))
		for row in ROWS:
			var first := (k * (ROWS + 1) + row) * 2
			for i: int in [0, 1, 2, 2, 1, 3]:
				tool.add_index(first + i)
	return tool.commit()


# Takes the tubes out of the isle's own views and gives back the streams, to be hung on the isle in this paint.
static func replace(isle: Node3D, paint: ShaderMaterial) -> MeshInstance3D:
	var gone := ShaderMaterial.new()
	gone.shader = GONE
	var far := isle.get_node_or_null(FAR) as MeshInstance3D
	if is_instance_valid(far):
		# The nearer views take over from this one. The engine wants that undone while its mesh changes.
		var after := {}
		for view: GeometryInstance3D in isle.find_children("*", "GeometryInstance3D", true, false):
			if not view.visibility_parent.is_empty() and view.get_node_or_null(view.visibility_parent) == far:
				after[view] = view.visibility_parent
				view.visibility_parent = NodePath()
		far.mesh = dry(far.mesh)
		for view: GeometryInstance3D in after:
			view.visibility_parent = after[view]
	for view: MeshInstance3D in isle.find_children("landmark_sky_island*", "MeshInstance3D", true, false):
		for s in view.mesh.get_surface_count():
			var water := view.get_active_material(s) as ShaderMaterial
			if is_instance_valid(water) and water.get_shader_parameter("falling"):
				view.set_surface_override_material(s, gone)
	# The drops at the end of the tubes would hang in the air by themselves. Their sound stays.
	for drops: GeometryInstance3D in isle.find_children("*spill_falls*", "GeometryInstance3D", true, false):
		PictureLayers.put(drops, 0)
	var falls := MeshInstance3D.new()
	falls.name = NAME
	falls.mesh = mesh()
	falls.extra_cull_margin = STREAMS[1][1] * SPREAD
	falls.material_override = paint
	falls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return falls


# In the far view the tubes are part of the rock's own mesh. Only they are painted bluer than they are red.
static func is_water(paint: Color) -> bool:
	return paint.r > 0.2 and paint.b > paint.r * 1.02


static func dry(whole: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in whole.get_surface_count():
		var arrays := whole.surface_get_arrays(s)
		var paints: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for i in range(0, corners.size(), 3):
			if not is_water(paints[corners[i]]):
				kept.append_array(corners.slice(i, i + 3))
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, whole.surface_get_material(s))
	return out
