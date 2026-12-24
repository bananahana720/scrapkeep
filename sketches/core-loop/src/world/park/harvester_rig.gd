extends Node3D

# Gently turns the wind harvester's three linen sailwheels around the Crown crosswind axis.
# Each period is well above 4 seconds so distant blades never flicker against the sun.
const WIND_AXIS := Vector3(0.12, 0.0, -1.0)
# The names never end in "wheel": the engine's importer takes that ending for a car's wheel and renames the part.
const WHEEL_PERIODS := {
	"harvester_sails_0": 8.8,
	"harvester_sails_1": 6.7,
	"harvester_sails_2": 10.4,
}

var _wheels: Array[Dictionary] = []
var _axis := WIND_AXIS.normalized()


static func attach(node: Node3D) -> Node:
	var found: Array[Dictionary] = []
	for wheel_name: String in WHEEL_PERIODS:
		var view := node.get_node_or_null(wheel_name)
		if view is Node3D:
			found.append({"node": view, "speed": TAU / float(WHEEL_PERIODS[wheel_name])})
	if found.is_empty():
		return null
	var rig: Node3D = load("res://src/world/park/harvester_rig.gd").new()
	rig.name = "HarvesterRig"
	rig._wheels = found
	node.add_child(rig)
	return rig


func _process(delta: float) -> void:
	for entry: Dictionary in _wheels:
		var wheel := entry["node"] as Node3D
		if wheel != null:
			wheel.rotate_object_local(_axis, float(entry["speed"]) * delta)
