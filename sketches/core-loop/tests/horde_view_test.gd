extends SceneTree

const T := preload("res://tests/support/t.gd")
const Pool := preload("res://src/combat/horde_pool.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")

var _t := T.new("horde_view_test")


class Hull extends Node3D:
	var proxy_slot := -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.set_orthogonal(10.0, 0.1, 120.0)
	cam.current = true
	var pool := Pool.new()
	pool.setup(stage)
	var model := Node3D.new()
	var hull := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.0
	hull.mesh = box
	model.add_child(hull)
	pool.cache_dressing("chaser", model)
	model.free()
	var units: Array[Hull] = []
	var batch: InstanceBuffer
	for z in [10.0, 16.0, -8.0, -25.0, 20.0, -32.0]:
		var body := Hull.new()
		stage.add_child(body)
		body.position.z = z
		units.append(body)
		batch = pool.attach_proxy("chaser", body)
	pool.present_proxies(true)
	_t.eq("Only the three hulls facing the camera are submitted", batch.multimesh.visible_instance_count, 3)
	_t.check("Entering the draw keeps hidden and visible slots distinct", _aligned(batch, units))
	var runner := units[0]
	runner.position = Vector3(0.0, 8.8, -7.0)
	batch.follow_slot(runner.proxy_slot, runner.global_transform)
	pool.present_proxies(true)
	_t.eq("A hidden runner waits outside the edge", batch.multimesh.visible_instance_count, 3)
	runner.position.y = 5.5
	batch.follow_slot(runner.proxy_slot, runner.global_transform)
	pool.present_proxies(true)
	_t.eq("A shoulder draws before its pivot crosses the edge", batch.multimesh.visible_instance_count, 4)
	runner.position.y = 8.8
	batch.follow_slot(runner.proxy_slot, runner.global_transform)
	pool.present_proxies(true)
	_t.eq("A departing shoulder has room to turn back", batch.multimesh.visible_instance_count, 4)
	cam.rotation.y = PI
	pool.present_proxies(true)
	_t.check("A camera reversal brings back both approaching hulls immediately",
		batch.multimesh.visible_instance_count == 2 and units[1].proxy_slot < 2 and units[4].proxy_slot < 2)
	var fallen := units.pop_at(1) as Hull
	batch.detach(fallen)
	_t.eq("A retired hull frees its slot", fallen.proxy_slot, -1)
	fallen.free()
	pool.present_proxies(true)
	_t.check("Retiring the front hull keeps its successor at the right pose",
		batch.multimesh.visible_instance_count == 1 and _aligned(batch, units))
	cam.position.z = 80.0
	pool.present_proxies(true)
	_t.eq("A whole pack behind the camera costs no draw", pool.far_proxy_draw_count(), 0)
	pool.present_proxies(false)
	_t.check("Leaving the horde restores every survivor without respawning it",
		batch.multimesh.visible_instance_count == units.size() and _aligned(batch, units))
	pool.detach()
	stage.free()
	quit(_t.verdict())


func _aligned(batch: InstanceBuffer, units: Array[Hull]) -> bool:
	var seen := {}
	for unit in units:
		var slot := unit.proxy_slot
		if slot < 0 or slot >= units.size() or seen.has(slot) or batch.pose(slot) != unit.global_transform:
			return false
		seen[slot] = true
	return true
