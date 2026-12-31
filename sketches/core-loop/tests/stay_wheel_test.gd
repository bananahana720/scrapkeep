# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_company_rig.gd"
# guards: src/world/stay_place.gd is_over _move_pieces

const LockRows := preload("res://src/world/lock_rows.gd")
const SluiceWheel := preload("res://src/world/sluice_wheel.gd")

# What the wheel you hit shows (src/world/stay_place.gd): it turns over the ground while a hit counts. When none
# will count any more it stops and a pale plate with a tick closes it. The sluice of an overtime yard is the same model and turns the same way
# (src/world/sluice_wheel.gd).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_wheel_test")
	for stage in [5, 6]:
		await _wheel(stage)
	await _sluice()
	t.check("a model with no wheel turns nothing and stops nothing", SluiceWheel.take_off(null) == null)
	g.free()
	quit(t.verdict())


# The points of the turning wheel in the world: lowest and highest over the ground it stands on.
func _span(axle: Node3D, ground: float) -> Vector2:
	var view: MeshInstance3D = axle.get_child(0)
	var out := Vector2(INF, -INF)
	for surface in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(surface)
		for corner in arrays[Mesh.ARRAY_INDEX]:
			var y: float = (view.global_transform * arrays[Mesh.ARRAY_VERTEX][corner]).y - ground
			out = Vector2(minf(out.x, y), maxf(out.y, y))
	return out


func _wheel(stage: int) -> void:
	await _enter(stage, true)
	var place := _place()
	var axle := place.find_child("Axle", true, false) as Node3D
	var hit: Vector3 = place.hit_at()
	var at := _on_ground([hit.x, hit.z + 12.0]) + Vector3.UP * 1.2
	var lowest := INF
	var turns := {}
	for i in 14:
		await _hold(at, _hz(), 1.0, func(): return false)
		lowest = minf(lowest, _span(axle, hit.y).x)
		turns[snappedf(axle.rotation.z, 0.1)] = true
	t.check("stage %d: the wheel turns and never goes into the ground" % stage, lowest > 1.0 and turns.size() > 8, "%.2f m, %d places" % [lowest, turns.size()])
	place.raise()
	place.raise()
	await _hold(at, _hz(), 4.0, func(): return false)
	var plate := place.find_child("Plate", true, false) as Node3D
	t.check("stage %d: it is open while a hit still counts" % stage, place.closed() == 0.0 and not plate.visible)
	place.raise()
	await _hold(at, _hz(), 4.0, func(): return place.closed() >= 1.0)
	var stopped := axle.rotation.z
	await _hold(at, _hz(), 1.0, func(): return false)
	t.check("stage %d: after the last step the plate closes it and it stands still" % stage,
		plate.is_visible_in_tree() and plate.scale.is_equal_approx(Vector3.ONE) and axle.rotation.z == stopped, "%.2f" % place.closed())
	t.check("stage %d: and the tick is upright" % stage, plate.global_basis.y.normalized().is_equal_approx(Vector3.UP))
	await _enter(stage, true)
	t.eq("stage %d: a retry opens it again" % stage, _place().closed(), 0.0)
	g.flow.unseal()
	await _hold(at, _hz(), 1.5, func(): return false)
	t.eq("stage %d: it closes when the Warden has fallen, for no hit counts then" % stage, _place().closed(), 1.0)


# The wheel of the overtime sluice turns from the warning on. Its stand does not move.
func _sluice() -> void:
	await _enter(5, true)
	var overtime = g.flow.gate.overtime
	var hit: Vector3 = _place().hit_at()
	overtime.offer(_on_ground([hit.x - 30.0, hit.z]), 0.0, LockRows.row("park_dam")["lock"])
	var foot: Vector3 = overtime.prop_at("sluice")
	var stand := overtime.find_child("Wheel", true, false) as Node3D
	var stood := stand.global_transform
	var axle := stand.find_child("Axle", true, false) as Node3D
	t.check("the sluice opens", overtime.open_sluice())
	var lowest := INF
	var turns := {}
	for i in 12:
		await _hold(_on_ground([hit.x, hit.z + 12.0]) + Vector3.UP * 1.2, _hz(), 0.5, func(): return false)
		if axle != null:
			lowest = minf(lowest, _span(axle, foot.y).x)
			turns[snappedf(axle.rotation.z, 0.1)] = true
	t.check("its wheel turns over the ground", axle != null and lowest > 1.0 and turns.size() > 6, "%.2f m, %d places" % [lowest, turns.size()])
	t.check("and its stand does not move", stand.global_transform.is_equal_approx(stood))
	overtime.clear()
