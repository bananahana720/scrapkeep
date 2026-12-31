extends SceneTree

# PLANT --plant-orphan -> [multi-cycle teardown leaves zero orphan nodes]
# PLANT --plant-dangling-signal -> [SignalLifetime disconnects listener when owner leaves tree]

const T := preload("res://tests/support/t.gd")
const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const CYCLES: int = 5

var _signal_calls: int = 0


func _on_stage_cleared(_stage: int) -> void:
	_signal_calls += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("reset_orphan_contract_test")
	var before_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var sable: Resource = ClassDef.by_id("pylon_engineer")
	var rivet: Resource = ClassDef.by_id("runner_gunner")
	var reset_ok: bool = true
	var lifetime_ok: bool = true
	var park_ok: bool = true
	var cb := Callable(self, "_on_stage_cleared")

	for cycle: int in CYCLES:
		var events := GameEvents.new()
		var run := RunState.new(events, 500 + cycle)
		run.begin(sable if (cycle % 2) == 0 else rivet)
		run.stage = 3
		run.scrap = 95 + cycle
		run.kills = 12 + cycle
		run.parts.append("hot_rivets")

		var owner := Node.new()
		owner.name = "CycleOwner_%d" % cycle
		root.add_child(owner)
		_signal_calls = 0
		if T.plant_active("--plant-dangling-signal"):
			var _connect_err: int = events.stage_cleared.connect(cb)
		else:
			SignalLifetime.listen(owner, events.stage_cleared, cb)
		events.stage_cleared.emit(1)
		var calls_while_live: int = _signal_calls
		root.remove_child(owner)
		owner.free()
		events.stage_cleared.emit(2)
		var calls_after_exit: int = _signal_calls
		if events.stage_cleared.is_connected(cb):
			events.stage_cleared.disconnect(cb)
		if calls_while_live != 1 or calls_after_exit != 1:
			lifetime_ok = false

		run.begin(rivet if (cycle % 2) == 0 else sable)
		if run.stage != 1 or run.scrap != 0 or run.kills != 0 or (not run.parts.is_empty()):
			reset_ok = false

		run = null
		events.free()

		ParkDefs.reset()
		if ParkDefs.COUNT <= 0 or ParkDefs.COUNT != ParkDefs.DEFS.size():
			park_ok = false

	var _ok: bool = t.check("multi-cycle RunState reset clears mutable state cleanly", reset_ok, "cycles=%d" % CYCLES)
	_ok = t.check("SignalLifetime disconnects listener when owner leaves tree", lifetime_ok, "cycles=%d" % CYCLES)
	_ok = t.check("ParkDefs.reset restores stage table consistently", park_ok, "count=%d" % ParkDefs.COUNT)

	var planted_orphan: Node = null
	if T.plant_active("--plant-orphan"):
		planted_orphan = Node.new()
	var after_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_ok = t.check("multi-cycle teardown leaves zero orphan nodes",
		after_orphans == before_orphans,
		"before=%d after=%d" % [before_orphans, after_orphans],
	)
	if planted_orphan != null:
		planted_orphan.free()
	quit(t.verdict())
