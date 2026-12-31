# smoke: fixed-fps=90 timeout=60s
extends SceneTree

# The ball's belt shows which way a build leans: teeth from three ramming parts on, ports from three shooting parts on,
# both from two of each. Every part of the game's own two ways of playing counts for its own way, and for one way only.
# PLANT --plant-no-belt -> [three ramming parts: teeth]
# PLANT --plant-tilted -> [the belt stays level while the ball rolls]

const Accretion := preload("res://src/build/accretion.gd")
const BuildBelt := preload("res://src/build/build_belt.gd")
const Parts := preload("res://src/build/parts.gd")
const T := preload("res://tests/support/t.gd")

const RAM: Array[String] = ["ram_plow", "basalt_ram", "impact_driver"]
const GUN: Array[String] = ["prism_splitter", "chain_arc", "long_barrel"]
const NEITHER: Array[String] = ["tread_plating", "magnet_spool", "rivet_plating"]

var t := T.new("build_belt_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_kinds()
	_shown()
	quit(t.verdict())


func _kinds() -> void:
	t.eq("three ramming parts", Parts.ram_and_gun(RAM), Vector2i(3, 0))
	t.eq("three shooting parts", Parts.ram_and_gun(GUN), Vector2i(0, 3))
	t.eq("parts that do neither count for none", Parts.ram_and_gun(NEITHER), Vector2i.ZERO)
	t.eq("the same part twice counts once", Parts.ram_and_gun([RAM[0], RAM[0], RAM[0]]), Vector2i(1, 0))
	var twice: Array = Parts.all_rows().keys().filter(func(id: String) -> bool: return Parts.is_for_ramming(id) and Parts.is_for_shooting(id))
	t.eq("no part counts for both", twice, [])


func _shown() -> void:
	var ball := Accretion.new()
	root.add_child(ball)
	ball.setup()
	ball.show_build(0.0, RAM, [])
	var belt := ball.get_node("BuildBelt") as Node3D
	var _off := t.check("a ball without a level ring shows no belt", not belt.visible, "")
	ball.stand_on_ring(1.05, -0.165)
	t.eq("three ramming parts: teeth", _drawn(belt), Vector2i.ZERO if T.plant_active("--plant-no-belt") else Vector2i(BuildBelt.PLACES, 0))
	ball.show_build(0.0, GUN, [])
	t.eq("three shooting parts: ports", _drawn(belt), Vector2i(0, BuildBelt.PLACES))
	ball.show_build(0.0, RAM.slice(0, 2) + GUN.slice(0, 2), [])
	t.eq("two of each: teeth and ports in turn", _drawn(belt), Vector2i(BuildBelt.PLACES / 2, BuildBelt.PLACES / 2))
	var at := {}
	for turns in BuildBelt.turns_of(_drawn(belt)):
		for turn in turns:
			at[roundi(rad_to_deg(turn))] = true
	t.eq("no two of them stand in one place", at.size(), BuildBelt.PLACES)
	ball.show_build(0.0, RAM.slice(0, 2) + NEITHER, [])
	var _none := t.check("a build that leans nowhere: no belt", not belt.visible, "")
	ball.show_build(0.0, RAM, [])
	ball.rotate_x(1.0)
	if not T.plant_active("--plant-tilted"):
		ball.hold_level(Basis.IDENTITY)
	var up := belt.global_basis.y.normalized()
	var _level := t.check("the belt stays level while the ball rolls", up.is_equal_approx(Vector3.UP), str(up))
	ball.free()


static func _drawn(belt: Node3D) -> Vector2i:
	if not belt.visible:
		return Vector2i.ZERO
	return Vector2i(_count(belt.get_child(0) as MultiMeshInstance3D), _count(belt.get_child(1) as MultiMeshInstance3D))


static func _count(row: MultiMeshInstance3D) -> int:
	return row.multimesh.visible_instance_count
