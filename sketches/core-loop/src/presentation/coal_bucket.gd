extends Node3D

# Brindle's bucket of live coal and the heap he fills it from.
# Only to look at. Nothing here is solid, so nothing can slow, turn or stop the ball.

const PaintedProp := preload("res://src/presentation/painted_prop.gd")

const MODEL := "res://assets/models/coal_bucket.glb"
const ART := "res://assets/textures/props/coal_bucket_%s.webp"
const VIEW_END_M := 220.0


static func files() -> Array[String]:
	return PaintedProp.files(MODEL, ART)


func build(scene: PackedScene, art: Dictionary) -> void:
	name = "CoalBucket"
	var model := scene.instantiate() as Node3D
	add_child(model)
	PaintedProp.dress(model, art, VIEW_END_M)


# The live coals light his face from below.
func lamp() -> Node3D:
	return find_child("Lamp", true, false)


func heap() -> Node3D:
	return find_child("Heap", true, false)
