extends SceneTree

const Hazard := preload("res://src/combat/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const DT := 1.0 / 60.0
const AFTER := 45

var _t := T.new("hazard_repaint_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var shapes := {
		"lane": func(h): h.commit_lane("repaint_lane", Threat.Type.LANE, Vector3(0.0, 0.0, 40.0), Vector3(1.0, 0.0, 0.3), 2.0, 20.0, 3.0, 2.0, 1.0, 0.5),
		"ring": func(h): h.commit_annulus("repaint_ring", Threat.Type.INSTANT, Vector3(80.0, 0.0, 40.0), Vector2(16.0, 21.0), 1.8, 1.0, 0.5),
		"sector": func(h): h.commit_sector("repaint_sector", Threat.Type.WAVE, Vector3(160.0, 0.0, 40.0), Vector2(3.0, 20.0), 0.2, 1.6, 5.0, 1.0, 0.5),
	}
	for shape in shapes:
		_check_done(shape, shapes[shape], false)
	_check_done("lane", shapes["lane"], true)
	quit(_t.verdict())


func _meshes(h: Node3D) -> Dictionary:
	var out := {}
	var layers: Dictionary = h.painter()._layers
	for layer in layers:
		var mesh: Mesh = (layers[layer] as MeshInstance3D).mesh
		out[layer] = mesh.get_instance_id() if mesh != null else 0
	return out


func _drawn(meshes: Dictionary) -> int:
	var n := 0
	for layer in meshes:
		if meshes[layer] != 0:
			n += 1
	return n


func _check_done(shape: String, commit: Callable, finished: bool) -> void:
	var label := "%s ended by finish()" % shape if finished else "%s run out" % shape
	var h = Hazard.new()
	h.ground = func(_p: Vector3) -> float: return 0.0
	commit.call(h)
	root.add_child(h)
	var guard := 0
	while not h.is_live() and guard < 600:
		h.step(DT)
		guard += 1
	var live := _meshes(h)
	h.step(DT)
	_t.check("planted: %s: a step while live repaints, so the probe sees a paint" % label, h.is_live() and _drawn(live) > 0 and _meshes(h) != live,
		"%s then %s" % [live, _meshes(h)])
	if finished:
		h.finish()
	while not h.is_done() and guard < 1200:
		h.step(DT)
		guard += 1
	_t.check("%s: done" % label, h.is_done(), "state %d at age %.2f" % [h.state, h.age])
	var done := _meshes(h)
	_t.check("%s: it keeps the marks it drew" % label, _drawn(done) > 0, str(done))
	var still := true
	var hidden := true
	for i in AFTER:
		h.step(DT)
		still = still and _meshes(h) == done
		hidden = hidden and not h.painter().visible and not h.painter().is_visible_in_tree()
	_t.check("%s: %d steps after done make no paint call" % [label, AFTER], still, "%s then %s" % [done, _meshes(h)])
	_t.check("%s: and the painter stays hidden" % label, hidden)
	h.free()
