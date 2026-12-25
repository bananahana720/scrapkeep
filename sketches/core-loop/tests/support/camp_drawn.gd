extends RefCounted

# Camp's land as it is drawn: how far the surface one sees is from where the ball lies.

const RADIUS := 1.0
const REACH_M := 6.0
# From here on the ground is drawn back behind the cliffs, see camp_ground.gdshader.
const BEHIND := 225.0

var _land: Node3D
# Each drawn piece as [its mesh, from the land's metres into the mesh's].
var _views: Array = []
var _mask: Image


func _init(land: Node3D) -> void:
	_land = land
	_mask = preload("res://src/world/park/cliff_skin.gd").mask("camp").get_image()
	var ground: Node = land.get_node("Ground")
	for view: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		var to_land: Transform3D = land.global_transform.affine_inverse() * view.global_transform
		if ground.is_ancestor_of(view):
			for surface in view.mesh.get_surface_count():
				var drawn := TriangleMesh.new()
				drawn.create_from_faces(_drawn_back(view.mesh.surface_get_arrays(surface), to_land))
				_views.append([drawn, Transform3D.IDENTITY])
		else:
			_views.append([view.mesh.generate_triangle_mesh(), to_land.affine_inverse()])


# Along `normal`, from the point where a ball at `at` touches. Both in Camp's metres.
func gap(at: Vector3, normal: Vector3) -> float:
	var touch := at - normal * RADIUS
	var least := REACH_M
	for row: Array in _views:
		var to_view: Transform3D = row[1]
		var hit: Dictionary = (row[0] as TriangleMesh).intersect_ray(to_view * at, (to_view.basis * -normal).normalized())
		if not hit.is_empty():
			least = minf(least, absf((to_view.affine_inverse() * (hit.position as Vector3) - touch).dot(normal)))
	return least


# How far from `eye` the first thing drawn that way is.
func first(eye: Vector3, way: Vector3) -> float:
	var least := INF
	for row: Array in _views:
		var to_view: Transform3D = row[1]
		var hit: Dictionary = (row[0] as TriangleMesh).intersect_ray(to_view * eye, (to_view.basis * way).normalized())
		if not hit.is_empty():
			least = minf(least, (to_view.affine_inverse() * (hit.position as Vector3)).distance_to(eye))
	return least


# How far from the point where a ball at `at` touches the nearest thing drawn is, felt for in 27 directions.
func nearest(at: Vector3, normal: Vector3) -> float:
	var touch := at - normal * RADIUS
	var least := gap(at, normal)
	for k in 27:
		var way := Vector3(k % 3 - 1, k / 3 % 3 - 1, k / 9 - 1).normalized()
		if way == Vector3.ZERO:
			continue
		least = minf(least, first(touch, way))
	return least


# Whether the rock stands before the ground there, which is then drawn back behind it.
func is_hidden(at: Vector3) -> bool:
	return _covered(at) > BEHIND


# The ground's faces where camp_ground.gdshader puts them: back behind the cliffs.
func _drawn_back(arrays: Array, to_land: Transform3D) -> PackedVector3Array:
	var points: PackedVector3Array = to_land * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for p in points.size():
		var n := normals[p]
		points[p] -= n * lerpf(1.8, 2.7, smoothstep(0.8, 0.45, n.y)) * smoothstep(BEHIND, 252.0, _covered(points[p]))
	var out := PackedVector3Array()
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		out.append(points[index])
	return out


func _covered(at: Vector3) -> float:
	var u := clampf((at.x + 800.0) / 2.0, 0.0, 799.99)
	var v := clampf((at.z + 800.0) / 2.0, 0.0, 799.99)
	var i := int(u)
	var j := int(v)
	return 255.0 * lerpf(lerpf(_mask.get_pixel(i, j).r, _mask.get_pixel(i + 1, j).r, u - i),
		lerpf(_mask.get_pixel(i, j + 1).r, _mask.get_pixel(i + 1, j + 1).r, u - i), v - j)
