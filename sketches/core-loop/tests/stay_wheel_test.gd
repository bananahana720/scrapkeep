# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_company_rig.gd"

# What the wheel you hit shows (src/world/stay_place.gd): it turns over the ground while a hit counts, and lies down when
# none will count any more.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_wheel_test")
	for stage in [5, 6]:
		await _wheel(stage)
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
	t.eq("stage %d: it stands while a hit still counts" % stage, place.wheel_down(), 0.0)
	place.raise()
	await _hold(at, _hz(), 4.0, func(): return place.wheel_down() >= 1.0)
	await _hold(at, _hz(), 0.1, func(): return false)
	var flat := _span(axle, hit.y)
	t.check("stage %d: after the last step it lies flat on the ground" % stage, place.wheel_down() == 1.0 and flat.x > -0.05 and flat.y < 1.1, str(flat))
	await _enter(stage, true)
	t.eq("stage %d: a retry sets it up again" % stage, _place().wheel_down(), 0.0)
	g.flow.unseal()
	await _hold(at, _hz(), 1.5, func(): return false)
	t.eq("stage %d: it lies down when the Warden has fallen, for no hit counts then" % stage, _place().wheel_down(), 1.0)
