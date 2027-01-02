extends "res://src/movement/chase_camera.gd"

# The running lens that also counts every kick it gets, whoever sends it.
var sent: Array[float] = []


## Turns the game's own lens into one that counts, in the middle of play.
static func put_on(eye: Node3D) -> Node3D:
	var kept := {}
	for row in eye.get_property_list():
		if row["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			kept[row["name"]] = eye.get(row["name"])
	eye.set_script(load("res://tools/support/counting_camera.gd"))
	for name: String in kept:
		eye.set(name, kept[name])
	eye.set_process(true)
	return eye


func kick(direction: Vector3, amount: float) -> void:
	sent.append(amount)
	super(direction, amount)
