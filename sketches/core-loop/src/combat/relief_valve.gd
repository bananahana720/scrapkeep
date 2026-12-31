extends Node3D

# A valve a boss lets his pressure out by: its wheel turns slowly open while he calls, a cream target on the hub. Shoot it
# and it spins shut, and what he still meant to call does not come. The wheel looks along this node's back (+Z).

const HungLoad := preload("res://src/combat/hung_load.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const Paint := preload("res://src/core/craft_prop_meshes.gd")
const BODY := preload("res://assets/models/grapple/sluice_valve_body.glb")
const WHEEL := preload("res://assets/models/grapple/sluice_valve_wheel.glb")
const SIZE := 2.6
# Turns a second while it opens, at the shot, and how soon it has run out.
const TURN := 0.35
const SPIN := 3.5
const STOPS_S := 1.1

var wheel := Node3D.new()
# Its middle is the foot that is bolted to what it hangs from.
var body := BODY.instantiate() as Node3D
var target: Node3D
# Seconds since a shot shut it.
var spun := INF


func _init() -> void:
	add_child(body)
	body.scale = Vector3.ONE * SIZE
	# Its foot is bolted to what it hangs from.
	body.rotation.z = PI
	body.position = Vector3(0.0, SIZE, -SIZE * 0.55)
	var _body_paint := Paint.apply_paint(body)
	add_child(wheel)
	wheel.position.z = SIZE * 0.2
	var rim := WHEEL.instantiate() as Node3D
	wheel.add_child(rim)
	rim.scale = Vector3.ONE * SIZE
	var _rim_paint := Paint.apply_paint(rim)
	target = Look.view(Look.flat_target(), null, Vector3(0.0, 0.0, 0.5))
	target.visible = false
	target.add_to_group(HungLoad.TARGETS)
	wheel.add_child(target)


# The middle of the wheel.
func at() -> Vector3:
	return wheel.global_position


# Turns slowly open and shows its target. After a shot it whirls the other way and runs out.
func turn(delta: float, open: bool) -> void:
	target.visible = open
	var turns := TURN if open else 0.0
	if spun < STOPS_S:
		spun += delta
		var left := maxf(0.0, 1.0 - spun / STOPS_S)
		turns = -SPIN * left * left
	wheel.rotate_object_local(Vector3.BACK, -TAU * turns * delta)


func shut() -> void:
	spun = 0.0
	target.visible = false


# Whether a shot from one point to another shuts it.
func struck(from: Vector3, to: Vector3, weapon := "") -> bool:
	return target.visible and HungLoad.struck(at(), from, to, weapon)
