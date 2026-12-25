extends RefCounted

# Camp's land as it is drawn: how far the surface one sees is from where the ball lies.

const RADIUS := 1.0
const REACH_M := 6.0
# From here on the ground is drawn back behind the cliffs, see camp_ground.gdshader.
const BEHIND := 225.0

var _land: Node3D
var _views: Array = []
var _mask: Image


func _init(land: Node3D) -> void:
	_land = land
	var ground: Node = land.get_node("Ground")
	for view: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		_views.append([view, view.mesh.generate_triangle_mesh(), ground.is_ancestor_of(view)])
	_mask = preload("res://src/world/park/cliff_skin.gd").mask("camp").get_image()


# Along `normal`, from the point where a ball at `at` touches. Both in Camp's metres.
func gap(at: Vector3, normal: Vector3) -> float:
	var touch := at - normal * RADIUS
	var least := REACH_M
	var covered := _mask.get_pixel(clampi(roundi((at.x + 800.0) / 2.0), 0, 800), clampi(roundi((at.z + 800.0) / 2.0), 0, 800)).r * 255.0 > BEHIND
	for row: Array in _views:
		if row[2] and covered:
			continue
		var to_view: Transform3D = _land.global_transform.affine_inverse() * (row[0] as Node3D).global_transform
		to_view = to_view.affine_inverse()
		var hit: Dictionary = (row[1] as TriangleMesh).intersect_ray(to_view * (touch + normal * RADIUS), (to_view.basis * -normal).normalized())
		if not hit.is_empty():
			least = minf(least, absf((to_view.affine_inverse() * (hit.position as Vector3) - touch).dot(normal)))
	return least
