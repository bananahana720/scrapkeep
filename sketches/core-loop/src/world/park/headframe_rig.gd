extends Node

# Turns the two rope wheels at the top of a headframe, one skip going up while the other comes down.
# A wheel is a part of the landmark's model called sheave_l or sheave_r, with its origin on the axle.

const WHEELS := {"sheave_l": 1.0, "sheave_r": -1.0}
const TURN_SECONDS := 6.0
const CALM_TURN_SECONDS := 24.0

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

var _views: Array[MeshInstance3D] = []
var _rests: Array[Basis] = []
var _axles: Array[Vector3] = []
var _turn := 0.0
var _creak := Callable()


# Nothing to turn, no rig.
static func attach(landmark: Node3D, creak := Callable()) -> Node:
	var rig = load("res://src/world/park/headframe_rig.gd").new()
	for view in landmark.get_children():
		for wheel: String in WHEELS:
			if view is MeshInstance3D and String(view.name).begins_with(wheel):
				rig._views.append(view)
				rig._rests.append(view.transform.basis)
				rig._axles.append(_axle(view.mesh) * WHEELS[wheel])
	if rig._views.is_empty():
		rig.free()
		return null
	rig._creak = creak
	rig.name = "HeadframeRig"
	landmark.add_child(rig)
	return rig


# A wheel is thinnest along its axle.
static func _axle(mesh: Mesh) -> Vector3:
	var out := Vector3.ZERO
	out[mesh.get_aabb().size.min_axis_index()] = 1.0
	return out


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var was := _turn
	_turn = fposmod(_turn + delta * TAU / (CALM_TURN_SECONDS if MotionPrefs.reduced_motion else TURN_SECONDS), TAU)
	for i in _views.size():
		_views[i].transform.basis = _rests[i] * Basis(_axles[i], _turn)
	# The bearing gives once a turn, where the wheel comes round.
	if _turn < was and _creak.is_valid() and _views[0].is_visible_in_tree():
		_creak.call(_views[0].global_position)
