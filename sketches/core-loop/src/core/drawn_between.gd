extends Node

# Has a picture moved in every frame between two steps of the game, for what is no node of its own. It asks whoever draws
# there, and decides nothing.

## Each is called with the seconds since the last frame.
var drawn: Array[Callable] = []


func _process(delta: float) -> void:
	for draw in drawn:
		draw.call(delta)
