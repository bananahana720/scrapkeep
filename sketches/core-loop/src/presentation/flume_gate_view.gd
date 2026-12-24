extends Node3D

# The outlet's steel leaves on their sills. Each carries its own arm, and the water foams at the hinge before it lifts.
const Gate := preload("res://src/combat/flume_gate.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const FLAP := "res://assets/models/park/drum_flap_"
const LEAF := [preload(FLAP + "leaf.glb"), preload(FLAP + "leaf_lod1.glb"), preload(FLAP + "leaf_lod2.glb")]
const SILL := [preload(FLAP + "sill.glb"), preload(FLAP + "sill_lod1.glb"), preload(FLAP + "sill_lod2.glb")]
const WRECK := [preload(FLAP + "leaf_torn.glb"), preload(FLAP + "leaf_torn_lod1.glb"), preload(FLAP + "leaf_torn_lod2.glb")]
const NEAR_M := [0.0, 45.0, 110.0, 0.0]
const MARGIN_M := 3.0
# The floor under the leaves is level to a hand's breadth. They lie this much above it.
const PROUD := 0.06
# Where the arm hangs on the sill, and where it holds the leaf, in their own directions.
const FOOT := Vector3(0.0, -0.82, -2.95)
const EYE := Vector3(0.0, -0.62, -1.35)
# How long the arm is modelled: all the way out.
const ARM_M := 2.623

var _gate: Gate
var _leaves: Array[Node3D] = []
var _arms: Array[Array] = []
var _foams: Array[Node3D] = []


func dress(gate: Gate) -> void:
	name = "FlumeGateView"
	_gate = gate
	gate.add_child(self)
	position.y = PROUD
	for flap in gate.flaps:
		var sill := _place(SILL, self)
		sill.transform = Transform3D(Gate.FACING, flap.body.position)
		_arms.append(sill.find_children("Sill_hydraulic_arm*", "MeshInstance3D", true, false))
		_leaves.append(_place(LEAF, flap.body))
		_leaves[-1].position.y = PROUD
		# A ball pressed against the steel still shows, also when the lens is on the outer side with the arm.
		HordeCover.register_hull(_leaves[-1])
		HordeCover.register_hull(sill)
		var foam := Anchor.make("spill_surge_rim")
		add_child(foam)
		foam.position = flap.body.position
		foam.scale = Vector3(1.0, 0.5, Gate.WIDTH / 12.0)
		foam.set_level(0.0, true)
		_foams.append(foam)


# The near, middle and far copy of one part, each drawn at its own distance.
static func _place(copies: Array, parent: Node3D, solid := false) -> Node3D:
	var whole := Node3D.new()
	parent.add_child(whole)
	for n in copies.size():
		var part: Node3D = copies[n].instantiate()
		whole.add_child(part)
		for body in part.find_children("*", "StaticBody3D", true, false):
			body.get_parent().visible = false
			if not solid:
				body.free()
		for view: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			view.visibility_range_begin = NEAR_M[n]
			view.visibility_range_end = NEAR_M[n + 1]
			view.visibility_range_begin_margin = MARGIN_M if n > 0 else 0.0
			view.visibility_range_end_margin = MARGIN_M if n + 1 < copies.size() else 0.0
			for i in view.mesh.get_surface_count():
				var slot := String(view.mesh.surface_get_material(i).resource_name)
				if RecipeProps.is_slot_role(slot):
					view.set_surface_override_material(i, RecipeProps.slot_material(slot))
	return whole


# The leaf the water breaks through. It stands on, and the ball can leave through the hole.
func tear() -> void:
	if _gate.flaps[Gate.TORN].up <= 0.5:
		return
	_leaves[Gate.TORN].queue_free()
	_leaves[Gate.TORN] = _place(WRECK, _gate.flaps[Gate.TORN].body, true)
	_leaves[Gate.TORN].position.y = PROUD
	HordeCover.register_hull(_leaves[Gate.TORN])


func _process(_delta: float) -> void:
	for i in _gate.flaps.size():
		var flap := _gate.flaps[i]
		var lean := Gate.FACING.inverse() * flap.body.basis
		var reach := lean * EYE - FOOT
		for arm: Node3D in _arms[i]:
			arm.rotation.x = atan2(-reach.y, reach.z)
			arm.scale.z = reach.length() / ARM_M
		var foam := flap.foam()
		if foam > 0.0 or not _foams[i].paused:
			_foams[i].set_level(foam, foam <= 0.0)
