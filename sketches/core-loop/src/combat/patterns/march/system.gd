extends "res://src/combat/patterns/pattern_system.gd"

# Trial 3, the marching crowd: no shots at all. The small machines of a horde stand in figures and step on the beat, each
# with a blade before it, and what the player picks is the way through (march_host.gd, march_crowd.gd).

const MarchHost := preload("res://src/combat/patterns/march/march_host.gd")

var host := MarchHost.new()


func begin(field: Node3D) -> void:
	field.add_child(host)
	host.hurt = field.get(&"hurt")
	host.setup(field.get_parent().get(&"ctx"))


func step(delta: float) -> void:
	host.step(delta)


func clear() -> void:
	host.send_home()


func dangers(within_s: float) -> Array[Danger]:
	return host.dangers(within_s)
