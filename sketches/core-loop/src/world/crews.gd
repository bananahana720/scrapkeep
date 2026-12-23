extends Node3D
# The crews at work in a stage, at the places its map has for them (crew_defs.gd PLACES). They are no enemies: nobody sends them,
# nothing counts them, and they stay where they work.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const Stokers := preload("res://src/world/stokers.gd")

var crews: Array[Stokers] = []


# `works` is the stage's heat_works.gd: what they set alight burns there.
func setup(ball, works, places: Array, height: Callable, seed_value: int) -> void:
	for id: String in places:
		var place: Dictionary = CrewDefs.PLACES[id]
		var crew := Stokers.new()
		add_child(crew)
		crew.setup(ball, works, CrewDefs.crew_at(id), height, _on_ground(place.from, height), _on_ground(place.to, height), hash("%s:%d" % [id, seed_value]))
		crews.append(crew)


static func _on_ground(at: Vector2, height: Callable) -> Vector3:
	return Vector3(at.x, height.call(at.x, at.y), at.y)


func _physics_process(delta: float) -> void:
	for crew in crews:
		crew.step(delta)
