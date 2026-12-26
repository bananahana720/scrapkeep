extends Node3D

# The light in the covered part of the ore chute. A light that is freed with its park crashes the renderer, so these
# belong to the game, stand where the chute wants them and are dark in between.

const NAME := "OreLamps"

var _for: Node
var _lights: Array[OmniLight3D] = []


static func of(root: Node) -> Node3D:
	var lamps := root.get_node_or_null(NAME)
	if lamps == null:
		lamps = (load("res://src/world/ore_lamps.gd") as Script).new()
		lamps.name = NAME
		root.add_child(lamps)
	return lamps


func shine(whose: Node, places: Array, color: Color) -> void:
	rest(_for)
	_for = whose
	for i in places.size():
		if i == _lights.size():
			var light := OmniLight3D.new()
			light.light_energy = 3.2
			light.omni_range = 19.0
			add_child(light)
			_lights.append(light)
		_lights[i].light_color = color
		_lights[i].global_position = places[i]
		_lights[i].show()


# A chute that goes after the next one stands leaves that one its light.
func rest(whose: Node) -> void:
	if whose != _for:
		return
	_for = null
	for light in _lights:
		light.hide()
