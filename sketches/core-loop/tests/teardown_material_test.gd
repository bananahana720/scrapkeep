extends SceneTree
# guards: src/presentation/weapon_rig_fx.gd step _mesh_node

const WeaponRig := preload("res://src/presentation/weapon_rig_fx.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const T := preload("res://tests/support/t.gd")

class ErrorLog extends Logger:
	var errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors += 1

var t := T.new("teardown_material_test")
var error_log := ErrorLog.new()


func _initialize() -> void:
	OS.add_logger(error_log)
	_run.call_deferred()


func _run() -> void:
	for body in [false, true]:
		var label := "Warden" if body else "Customize preview"
		var slot := "ancient_light" if body else "pilot"
		var mesh := BoxMesh.new()
		var authored := StandardMaterial3D.new()
		authored.resource_name = slot
		mesh.material = authored
		var parent := Node3D.new()
		var view := MeshInstance3D.new()
		view.mesh = mesh
		parent.add_child(view)
		root.add_child(parent)
		var painter := HeroAssets.new()
		var rec := {"materials": {}}
		if body:
			painter._paint_body(parent, rec)
		else:
			painter.paint(parent, {"class": Color.CORAL})
		var material := view.get_surface_override_material(0)
		var lifetime: WeakRef = weakref(material)
		var rid := material.get_rid()
		var color: Color = material.albedo_color
		t.check(label + " installs its surface override", material != authored)
		material = null
		painter.free()
		rec.clear()
		t.eq(label + " keeps the same material after its owner is freed", view.get_surface_override_material(0).get_rid(), rid)
		t.eq(label + " keeps its live colour", view.get_surface_override_material(0).albedo_color, color)
		for i in 3:
			await process_frame
		var before := error_log.errors
		parent.free()
		t.eq(label + " frees with no engine error", error_log.errors, before)
		t.check(label + " releases the material after its instance", lifetime.get_ref() == null)
	for returned in [false, true]:
		var label := "Returned pod" if returned else "Falling pod"
		var pod := MeshInstance3D.new()
		pod.mesh = Dispatcher.pod_mesh()
		Dispatcher.paint_flush_pod(pod)
		root.add_child(pod)
		await process_frame
		if returned:
			Dispatcher.paint_returned_pod(pod)
			await process_frame
		var band: WeakRef = weakref(pod.get_surface_override_material(1))
		var before := error_log.errors
		pod.position += Vector3.FORWARD
		pod.queue_free()
		for i in 2:
			await process_frame
		t.eq(label + " frees with no engine error", error_log.errors, before)
		t.check(label + " releases its band", band.get_ref() == null)
	# A draft can replace the split drum before the renderer sees its first frame.
	var ring := Node3D.new()
	root.add_child(ring)
	var rig := WeaponRig.new()
	ring.add_child(rig)
	rig.set_build_mods(0, ["split"])
	var drum := rig.find_child("RotaryDrum", true, false) as MeshInstance3D
	var yoke := rig.find_child("Yoke", true, false) as MeshInstance3D
	var brass: WeakRef = weakref(drum.get_active_material(0))
	var steel: WeakRef = weakref(yoke.get_active_material(0))
	var errors_before := error_log.errors
	rig.set_build_mods(0, ["split", "kinetic", "spiral"])
	for i in 2:
		await process_frame
	t.eq("replacing the split drum in one draft retires its surfaces cleanly", error_log.errors, errors_before)
	t.check("the retired drum releases its brass and steel", brass.get_ref() == null and steel.get_ref() == null)
	ring.free()
	OS.remove_logger(error_log)
	quit(t.verdict())
