extends RefCounted
## Poses the standing magnet frame (ph_magnet_frame.glb) part of the way to its folded model.
##
## Do not blend the two models' node transforms: the legs sink 0.77 m into the floor on the way. Here
## each lower leg turns about the outer edge of its foot, the upper leg is solved against the moving
## knee at its own length, and beam and magnet are eased. The scrap rides the magnet until SWAP, then
## becomes the folded model's spill.

## Distance from the middle to the outer edge of a foot (ph_magnet_frame.py leg_pose).
const FOOT_EDGE_X := 2.995
const SWAP := 0.75
const REST := &"fold_rest"


## frame and folded are instances of the two models; t runs 0 (standing) to 1 (folded). Safe to call
## with any t in any order.
static func pose(frame: Node3D, folded: Node3D, t: float) -> void:
	t = clampf(t, 0.0, 1.0)
	var rest := _rest(frame)
	for leg_name in ["LegL", "LegR"]:
		_pose_leg(frame, folded, rest, leg_name, t)
	for part_name in ["Beam", "Magnet"]:
		var part := _part(frame, part_name)
		part.transform = (rest[part_name] as Transform3D).interpolate_with(_part(folded, part_name).transform, t)
	var scrap := _part(frame, "Scrap") as MeshInstance3D
	if t >= SWAP:
		var spilt := _part(folded, "Scrap") as MeshInstance3D
		scrap.mesh = spilt.mesh
		scrap.transform = spilt.transform
	else:
		var carried := _part(frame, "Magnet").transform * (rest["Magnet"] as Transform3D).affine_inverse()
		scrap.mesh = rest["scrap_mesh"]
		scrap.transform = carried * (rest["Scrap"] as Transform3D)


static func _part(model: Node3D, part_name: String) -> Node3D:
	return model.find_child(part_name, true, false) as Node3D


## The standing transforms, read once, before the first pose changes them.
static func _rest(frame: Node3D) -> Dictionary:
	if frame.has_meta(REST):
		return frame.get_meta(REST)
	var rest := {}
	for part_name in ["LegL", "LegL_Lower", "LegR", "LegR_Lower", "Beam", "Magnet", "Scrap"]:
		rest[part_name] = _part(frame, part_name).transform
	rest["scrap_mesh"] = (_part(frame, "Scrap") as MeshInstance3D).mesh
	frame.set_meta(REST, rest)
	return rest


static func _pose_leg(frame: Node3D, folded: Node3D, rest: Dictionary, leg_name: String, t: float) -> void:
	var upper_rest := rest[leg_name] as Transform3D
	var lower_rest := rest[leg_name + "_Lower"] as Transform3D
	var hip_rest := upper_rest.origin
	var knee_rest := hip_rest + lower_rest.origin
	var side := signf(hip_rest.x)
	var pivot := Vector3(side * FOOT_EDGE_X, 0.0, 0.0)
	var upper_end := _part(folded, leg_name)
	var low := (upper_end.rotation.z + _part(folded, leg_name + "_Lower").rotation.z) * t
	var knee := pivot + Basis(Vector3.BACK, low) * (knee_rest - pivot)
	var reach := Vector2(knee_rest.x - hip_rest.x, knee_rest.y - hip_rest.y)
	var hip := hip_rest.lerp(upper_end.position, t)
	var drop := knee.y - hip.y
	hip.x = knee.x - side * sqrt(maxf(reach.length_squared() - drop * drop, 0.0))
	var up := angle_difference(reach.angle(), Vector2(knee.x - hip.x, knee.y - hip.y).angle())
	_part(frame, leg_name).transform = Transform3D(Basis(Vector3.BACK, up), hip)
	_part(frame, leg_name + "_Lower").transform = Transform3D(Basis(Vector3.BACK, low - up), lower_rest.origin)
