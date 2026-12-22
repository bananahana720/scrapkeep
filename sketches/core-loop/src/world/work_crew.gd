extends Node3D

# Machines standing at their work in the ball's way, one behind the other: one crew_rows entry of a park file places them.
# Each looks along the row's yaw and neither walks nor strikes until the ball has gone by; what becomes of it is told in
# hung_machine.gd.

const HungMachine := preload("res://src/world/hung_machine.gd")

var _posts: Array[Dictionary] = []


static func rows_in(park: Dictionary) -> Array:
	return park.get("crew_rows", [])


func setup(ctx_ref, row: Dictionary, _draw: bool) -> void:
	name = "Crew_" + String(row.id)
	var facing := Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg)))
	for i in row.stand.size():
		var at: Array = row.stand[i]
		_posts.append({"foot": Vector3(at[0], ctx_ref.terrain.height(at[0], at[1]), at[1]), "facing": facing,
			"machine": HungMachine.new(ctx_ref, "%s_%d" % [row.id, i], String(row.kind))})


func machines() -> Array:
	return _posts.map(func(post: Dictionary) -> HungMachine: return post.machine)


func _physics_process(delta: float) -> void:
	for post in _posts:
		var machine: HungMachine = post.machine
		machine.hold(post.foot + Vector3.UP * machine.half_height(), post.facing, delta)
