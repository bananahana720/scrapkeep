extends SceneTree
# guards: src/presentation/cave_vault.gd _sheet _plan
# guards: src/presentation/dig_fx.gd _notification

# Rule: a park that goes away while its cave roof is still being planned ends the plan at once and without an
# error, and a park that is only taken out of the tree and put back gets the whole roof.
# Fixture: the Sinkhole's park built ahead with its steps held, so the roof is planned behind them. The test
# counts the plan's looks at the ground: by them it picks when to leave and how much the plan still did.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")

const TABLE := {"DEFS": [{"stage": 1, "world": 2, "map": "park_sinkhole"}]}
# The most the plan may still do once leaving has begun, as a share of all its looks at the ground. It runs on
# while the park's other nodes are freed, so this has slack; a leave that waits the plan out does far more.
const LATE_SHARE := 0.25
# Where in the plan the park is left, as shares of its looks at the ground.
const LEAVE_AT: Array[float] = [0.02, 0.5]
# More than the longest single step takes, on a slow machine too.
const HOLD_TURNS := 20_000_000

var t := T.new("cave_vault_leave_test")
var _errors := Errors.new()
var _looks := Looks.new()
# [whether the plan's threads stand still, the turns they may still spend standing]. They stand so that how fast the
# machine is does not say whether the plan still runs. Every step of the pass gives the turns anew, however long the pass
# takes: only a step that waits for the plan lets them run out, and then the test fails instead of hanging. The second
# is read and written under a lock.
var _hold := [false, 0]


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


# Plans on more than one thread look at the ground at once. Unlocked, one of them can find the number half written.
class Looks extends RefCounted:
	var _lock := Mutex.new()
	var _count := 0

	func add() -> void:
		_lock.lock()
		_count += 1
		_lock.unlock()

	func zero() -> void:
		_lock.lock()
		_count = 0
		_lock.unlock()

	func seen() -> int:
		_lock.lock()
		var out := _count
		_lock.unlock()
		return out


class Held extends RefCounted:
	var open := false

	func can_prepare_stage() -> bool:
		return open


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
	var real: Callable = terrain.ground_callable(1)
	var looks := _looks
	var hold := _hold
	var gate := Mutex.new()
	var ground := func(x: float, z: float, above: float) -> Vector3:
		# The plan's thread only: the park's own looks on the main thread are not the plan's.
		if OS.get_thread_caller_id() != OS.get_main_thread_id():
			looks.add()
			while hold[0]:
				gate.lock()
				hold[1] -= 1
				var turns: int = hold[1]
				gate.unlock()
				if turns <= 0:
					break
		return real.call(x, z, above)

	var whole := _park(holder, map, ground)
	var vault: RefCounted = whole.get_node("DigFx").vault
	while vault.planning():
		await process_frame
	var all: int = _looks.seen()
	whole.get_node("ParkBuild").finish()
	var roof := _roof(whole)
	t.check("the whole park has a roof", roof.size() > 20, "%d pieces after %d looks at the ground" % [roof.size(), all])

	for share: float in LEAVE_AT:
		_looks.zero()
		var leaving := _park(holder, map, ground)
		vault = leaving.get_node("DigFx").vault
		while vault.planning() and _looks.seen() < int(all * share):
			await process_frame
		t.check("left at %.0f %%: the plan still runs" % (share * 100.0), vault.planning(), "%d looks" % _looks.seen())
		var before: int = _looks.seen()
		leaving.get_parent().free()
		t.check("left at %.0f %%: the plan has ended" % (share * 100.0), not vault.planning())
		# A plan nobody ended runs on: let it, so what it prints is counted and the vault outlives it.
		while vault.planning():
			await process_frame
		var late: int = _looks.seen() - before
		t.check("left at %.0f %%: the wait is short" % (share * 100.0), late < int(all * LATE_SHARE), "%d of %d looks after leaving" % [late, all])

	_looks.zero()
	var back := _park(holder, map, ground)
	vault = back.get_node("DigFx").vault
	var kept := back.get_parent()
	holder.remove_child(kept)
	await process_frame
	t.check("taken out of the tree: the plan goes on", vault.planning() or _looks.seen() >= all)
	holder.add_child(kept)
	back.get_node("ParkBuild").finish()
	t.check("a park taken out and put back mid-plan gets the same roof", _roof(back) == roof)

	# The pass of a park built ahead goes on while the player drives: no step of it may wait the plan out.
	var flow := Held.new()
	flow.open = true
	var stage_root := Node3D.new()
	holder.add_child(stage_root)
	stage_root.visible = false
	_hold[0] = true
	_hold[1] = HOLD_TURNS
	var driven := DigScenery.build_ahead(stage_root, map, ground, 1, flow)
	var step := driven.get_node("ParkBuild")
	step.set_process(false)
	vault = driven.get_node("DigFx").vault
	while not step.builder.at_roof():
		_give_turns(gate)
		step._process(0.0)
		await process_frame
	t.check("the pass comes to the roof while its plan still runs", vault.planning())
	_give_turns(gate)
	step._process(0.0)
	t.check("a step taken then does not wait for the plan", vault.planning() and step.builder.at_roof())
	_hold[0] = false

	var seen := _errors.seen()
	t.check("no script error", seen[0] == 0, "%d, first %s" % seen)
	# The game closes on a park still planning: the tree frees it.
	_park(holder, map, ground)
	quit(t.verdict())


func _give_turns(gate: Mutex) -> void:
	gate.lock()
	_hold[1] = HOLD_TURNS
	gate.unlock()


# A park built ahead, its steps held, as while a fight goes on.
func _park(holder: Node3D, map, ground: Callable) -> Node3D:
	var stage_root := Node3D.new()
	holder.add_child(stage_root)
	return DigScenery.build_ahead(stage_root, map, ground, 1, Held.new())


# The vault's pieces by name, with their points.
func _roof(scenery: Node3D) -> Dictionary:
	var out := {}
	for view in scenery.get_children():
		var kind := String(view.name)
		if view is MeshInstance3D and ["Vault", "Land", "Lid", "Throat", "Skylight"].any(func(head: String) -> bool: return kind.begins_with(head)):
			out[kind] = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	return out
