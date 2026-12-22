extends SceneTree

const Flora := preload("res://src/world/flora.gd")
const T := preload("res://tests/support/t.gd")

# A ball rolling through the plants: a shrub breaks once, only under a fast ball
# that reaches it; a tree and grass never do.

var _t := T.new("flora_roll_test")


func _initialize() -> void:
	(func() -> void:
		var stood := Transform3D(Basis.IDENTITY, Vector3(10.0, 0.0, 0.0))
		var holder := Node3D.new()
		root.add_child(holder)
		var plants := Flora.perch(holder, {"sagebrush": [stood], "juniper": [Transform3D.IDENTITY],
				"bunchgrass": [Transform3D(Basis.IDENTITY, Vector3(20.0, 0.0, 0.0))]})
		var fast := Vector3(12.0, 0.0, 0.0)
		var on_it := stood.origin + Vector3.UP
		_t.eq("a ball passing wide breaks nothing", plants.roll_through(on_it + Vector3(0, 0, 3.0), 1.0, fast).size(), 0)
		_t.eq("a ball flying over breaks nothing", plants.roll_through(on_it + Vector3.UP * 4.0, 1.0, fast).size(), 0)
		_t.eq("a slow ball only leans on a shrub", plants.roll_through(on_it, 1.0, Vector3(2.0, 0.0, 0.0)).size(), 0)
		_t.eq("a fast ball breaks it where it stood", plants.roll_through(on_it, 1.0, fast), [stood.origin] as Array[Vector3])
		_t.eq("a broken shrub does not break again", plants.roll_through(on_it, 1.0, fast).size(), 0)
		_t.eq("a tree does not break", plants.roll_through(Vector3.UP, 1.0, fast).size(), 0)
		_t.eq("grass does not break", plants.roll_through(Vector3(20.0, 1.0, 0.0), 1.0, fast).size(), 0)
		holder.free()
		quit(_t.verdict())).call_deferred()
