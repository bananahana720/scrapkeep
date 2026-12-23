# a ball that rolls over the plate is weighed once, and the tall arm stands out further for a heavier one
extends SceneTree

const Hut := preload("res://src/presentation/weigh_hut.gd")
const T := preload("res://tests/support/t.gd")

const PLATE := Vector3(0, 0, -10)
# The hut looks up the road, so its plate lies turned in it.
const TURN := deg_to_rad(20.0)

var _t := T.new("weigh_hut_test")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_t.eq("weighed once at 35 m/s, %d Hz" % hz, _passes(hz, 35.0, 0.0), 1)
		_t.eq("once also when it is faster than a plate a frame, %d Hz" % hz, _passes(hz, 900.0, 0.0), 1)
		_t.eq("not when it rolls by beside it, %d Hz" % hz, _passes(hz, 35.0, 2.6), 0)
	var hut := _hut()
	_t.eq("weighed again when it comes back", _roll(hut, 60, 35.0, 0.0) + _roll(hut, 60, 35.0, 0.0), 2)
	hut.free()
	var before := -INF
	for heft in [1.0, 1.5, 2.2, 3.4]:
		var tip := _tip_after(heft)
		_t.check("heft %.1f lifts the arm's tip" % heft, tip > before + 0.15, "%.2f m after %.2f" % [tip, before])
		before = tip
	_nothing_solid()
	quit(_t.verdict())


func _hut() -> Hut:
	var model := Node3D.new()
	for part in ["Arm", "PlateMiddle", "SlateNow", "SlateLast", "Stand", "Lamp"]:
		var node := Node3D.new()
		node.name = part
		model.add_child(node)
		node.owner = model
	for part in ["LampFlame", "LampGlass"]:
		var lit := MeshInstance3D.new()
		lit.name = part
		model.add_child(lit)
		lit.owner = model
	model.get_node("PlateMiddle").position = PLATE
	model.get_node("PlateMiddle").rotation.y = TURN
	var scene := PackedScene.new()
	scene.pack(model)
	model.free()
	var hut := Hut.new()
	root.add_child(hut)
	hut.build(scene, {"c": null, "n": null, "m": null})
	return hut


func _passes(hz: int, speed: float, beside: float) -> int:
	var hut := _hut()
	var times := _roll(hut, hz, speed, beside)
	hut.free()
	return times


# The road runs along the plate's own x, past the hut's door.
func _roll(hut: Hut, hz: int, speed: float, beside: float) -> int:
	var times := 0
	var x := -31.3
	while x < 40.0:
		if hut.step(1.0 / hz, PLATE + Vector3(x, 0, beside).rotated(Vector3.UP, TURN)):
			times += 1
		x += speed / hz
	return times


func _tip_after(heft: float) -> float:
	var hut := _hut()
	hut.weigh(heft, 1.0)
	for i in 180:
		hut.step(1.0 / 60.0, Vector3(500, 0, 0))
	var arm: Node3D = hut.find_child("Arm", true, false)
	var tip := (arm.basis * Vector3(0, 0, -2.15)).y
	hut.free()
	return tip


func _nothing_solid() -> void:
	if not ResourceLoader.exists(Hut.MODEL):
		return
	var model: Node = load(Hut.MODEL).instantiate()
	_t.eq("nothing in the hut or on the plate is solid", model.find_children("*", "CollisionObject3D", true, false).size(), 0)
	model.free()
