extends Node

# Turns the two rope wheels at the top of a headframe, one skip going up while the other comes down.
# A wheel is a part of the landmark's model called sheave_l or sheave_r, with its origin on the axle.

const WHEELS := {"sheave_l": 1.0, "sheave_r": -1.0}
const TURN_SECONDS := 6.0
const CALM_TURN_SECONDS := 24.0

const GROUP := "headframe_rig"
# Stirred, its wheels run this many times faster and what is drawn of it jolts, both dying away.
const STIR_SECONDS := 1.8
const STIR_SPIN := 14.0
const STIR_JOLT := 0.45

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

var _views: Array[MeshInstance3D] = []
var _rests: Array[Basis] = []
var _axles: Array[Vector3] = []
var _turn := 0.0
var _stirred := INF
var _drawn: Array[Node3D] = []
var _stands: Array[Vector3] = []


# Nothing to turn, no rig.
static func attach(landmark: Node3D) -> Node:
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
	for view in landmark.get_children():
		if view is MeshInstance3D:
			rig._drawn.append(view)
			rig._stands.append(view.position)
	rig.name = "HeadframeRig"
	rig.add_to_group(GROUP)
	landmark.add_child(rig)
	return rig


# A wheel is thinnest along its axle.
static func _axle(mesh: Mesh) -> Vector3:
	var out := Vector3.ZERO
	out[mesh.get_aabb().size.min_axis_index()] = 1.0
	return out


func _process(delta: float) -> void:
	advance(delta)


# The Warden in it wakes or is hurt.
func stir() -> void:
	_stirred = 0.0


# 1 at the moment it was stirred, 0 at rest.
func stirring() -> float:
	return maxf(0.0, 1.0 - _stirred / STIR_SECONDS)


func advance(delta: float) -> void:
	if _stirred < STIR_SECONDS:
		_stirred += delta
		var jolt := Vector3.ZERO
		if not MotionPrefs.reduced_motion:
			jolt = Vector3(sin(_stirred * 47.0), absf(sin(_stirred * 31.0)), 0.0) * STIR_JOLT * stirring() * stirring()
		for i in _drawn.size():
			_drawn[i].position = _stands[i] + jolt
	var faster := 1.0 + STIR_SPIN * stirring()
	_turn = fposmod(_turn + faster * delta * TAU / (CALM_TURN_SECONDS if MotionPrefs.reduced_motion else TURN_SECONDS), TAU)
	for i in _views.size():
		_views[i].transform.basis = _rests[i] * Basis(_axles[i], _turn)
