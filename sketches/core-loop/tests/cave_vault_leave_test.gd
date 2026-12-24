extends SceneTree

# Rule: a park that goes away while its cave roof is still being planned ends the plan at once and without an
# error, and a park that is only taken out of the tree and put back gets the whole roof.
# Fixture: the Sinkhole's park pass, held before its first step so the roof is planned behind it.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")

const TABLE := {"DEFS": [{"stage": 1, "world": 2, "map": "park_sinkhole"}]}
# The whole plan takes seconds. Leaving may cost the row it is in and no more.
const WAIT_MAX_MS := 500.0
# How long into the plan the park is left, as shares of the whole plan.
const LEAVE_AT: Array[float] = [0.02, 0.5]

var t := T.new("cave_vault_leave_test")
var _errors := Errors.new()


class Errors extends Logger:
	var _lock := Mutex.new()
	var _count := 0
	var _first := ""

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return
		_lock.lock()
		if _count == 0:
			_first = "%s:%d %s" % [file.get_file(), line, rationale if rationale != "" else code]
		_count += 1
		_lock.unlock()

	func seen() -> Array:
		_lock.lock()
		var out := [_count, _first]
		_lock.unlock()
		return out


class Held extends RefCounted:
	var calm_now := false

	func calm() -> bool:
		return calm_now


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.add_logger(_errors)
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	var terrain = Terrain.new(TABLE)
	terrain.build(holder)
	var map = terrain.map_for(1)
	var ground: Callable = terrain.ground_callable(1)

	var started := Time.get_ticks_msec()
	var whole := _park(holder, map, ground)
	var plan_ms := _finish(whole, started)
	var roof := _roof(whole.scenery)
	t.check("the whole park has a roof", roof.size() > 20, "%d pieces, planned in %.0f ms" % [roof.size(), plan_ms])

	for share: float in LEAVE_AT:
		var park := _park(holder, map, ground)
		var vault: RefCounted = park.vault
		await create_timer(plan_ms * share / 1000.0).timeout
		t.check("left at %.0f %%: the plan still runs" % (share * 100.0), _planning(vault))
		var leaving: Node3D = park.root
		park.clear()
		var from := Time.get_ticks_usec()
		leaving.free()
		var waited := (Time.get_ticks_usec() - from) / 1000.0
		t.check("left at %.0f %%: the plan has ended" % (share * 100.0), not _planning(vault))
		t.check("left at %.0f %%: the wait is short" % (share * 100.0), waited < WAIT_MAX_MS, "%.1f ms" % waited)
		# A plan nobody ended runs on: let it, so what it prints is counted and the vault outlives it.
		while _planning(vault):
			await process_frame

	var back := _park(holder, map, ground)
	await create_timer(plan_ms * 0.25 / 1000.0).timeout
	holder.remove_child(back.root)
	await process_frame
	holder.add_child(back.root)
	_finish(back, 0)
	t.check("a park taken out and put back mid-plan gets the same roof", _roof(back.scenery) == roof)

	var seen := _errors.seen()
	t.check("no script error", seen[0] == 0, "%d, first %s" % seen)
	# The game closes on a park still planning: the tree frees it.
	_park(holder, map, ground)
	quit(t.verdict())


# A park whose pass waits, as one built ahead of a stage does while a fight goes on.
func _park(holder: Node3D, map, ground: Callable) -> Dictionary:
	var stage_root := Node3D.new()
	holder.add_child(stage_root)
	var builder := DigScenery.new()
	var scenery: Node3D = builder._begin_park(stage_root, map, ground, 1)
	var step := DigScenery.ParkBuild.new()
	step.builder = builder
	step.flow = Held.new()
	scenery.add_child(step)
	return {"root": stage_root, "scenery": scenery, "step": step, "vault": builder._vault}


# Runs the rest of the pass and says how long after `started` the roof was planned.
func _finish(park: Dictionary, started: int) -> float:
	var builder = park.step.builder
	while builder._phase < 6:
		builder._park_step()
	builder._park_step()
	var planned := float(Time.get_ticks_msec() - started)
	park.step.finish()
	return planned


func _planning(vault: RefCounted) -> bool:
	var task: int = vault.get("_task")
	return task >= 0 and not WorkerThreadPool.is_task_completed(task)


# The vault's pieces by name, with their points.
func _roof(scenery: Node3D) -> Dictionary:
	var out := {}
	for view in scenery.get_children():
		var kind := String(view.name)
		if view is MeshInstance3D and ["Vault", "Land", "Lid", "Throat", "Skylight"].any(func(head: String) -> bool: return kind.begins_with(head)):
			out[kind] = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	return out
