extends SceneTree

const T := preload("res://tests/support/t.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")
const RunState := preload("res://src/core/run_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Orders := preload("res://src/core/work_orders.gd")
const ORDER := "so_w1_moss_gamble"
const STAMPS := "license.shift.moss"
const TOTALS := {"stages_cleared": 0, "time": 0.0, "kills": 1, "deaths": 0, "wardens_seen": 0}
var _t := T.new("replay_guard_test")
var _dir := ""
var _completed := 0


func _initialize() -> void:
	_dir = "user://replay_guard_%d_%d" % [OS.get_process_id(), get_instance_id()]
	if not _t.check("isolated test directory", DirAccess.make_dir_absolute(_dir) == OK):
		quit(_t.verdict())
		return
	for terminal in [false, true]:
		_stale_writer(terminal)
	_shift_replay()
	_t.eq("all replay cases ran", _completed, 3)
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	DirAccess.remove_absolute(_dir)
	quit(_t.verdict())


func _stale_writer(terminal: bool) -> void:
	var path := _dir.path_join("tallies_%s.json" % terminal)
	var first := Profile.new(path)
	var stale := Profile.new(path)
	_t.check("both games load before the first kill", first.load_profile() and stale.load_profile())
	_t.check("first game closes its run", first.record_run_tallies("same", TOTALS)
		and first.settle_run_tallies("same") and first.save())
	_t.check("stale game records the same kill", stale.record_run_tallies("same", TOTALS))
	if terminal:
		_t.check("stale game also ends the run", stale.settle_run_tallies("same"))
	_t.check("stale game saves", stale.save(), stale.last_error)
	var disk := Profile.new(path)
	_t.check("run remains closed", disk.load_profile() and disk.tallies_closed("same"))
	_t.eq("one kill across both writers", disk.stat("kills"), 1.0)
	_t.eq("closed contribution stays folded", disk.run_tallies("same").kills, 0.0)
	_t.check("distinct run still adds", disk.record_run_tallies("other", TOTALS) and disk.save())
	_t.eq("two distinct runs count twice", disk.stat("kills"), 2.0)
	_completed += 1


func _shift_replay() -> void:
	var profile := Profile.new(_dir.path_join("shift.json"))
	_t.check("pin a repeatable single-trade shift", profile.load_profile() and Orders.pin(profile, ORDER) and profile.save())
	var events := GameEvents.new()
	var run := RunState.new(events, 345)
	var progress := Progress.new()
	progress.rows = {}
	progress.setup(events, run, profile, func(): return 1000.0)
	var notices: Array = []
	progress.work_order_changed.connect(func(id, _phase, _summary): notices.append(id))
	var pilot: Resource = ClassDef.by_id("runner_gunner")
	run.begin(pilot)
	events.run_started.emit(pilot.id)
	run.world = 1
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var entrance: Dictionary = run.to_entrance_doc().duplicate(true)
	for attempt in 3:
		if attempt > 0:
			_t.check("read the newer profile", profile.load_profile())
			run.begin(pilot)
			events.run_started.emit(pilot.id)
			_t.check("restore the pre-trade entrance", run.from_entrance_doc(entrance.duplicate(true)))
			progress.reconcile_settled()
			_t.check("Continue keeps shift receipts out of the entrance", run.settled.all(func(id): return not String(id).begins_with(Progress.SHIFT_RECEIPT)))
		events.trade_taken.emit("trade_risk", Vector3.ZERO)
		_t.eq("one stamp for the same run on attempt %d" % attempt, profile.stat(STAMPS), 1.0)
		_t.eq("one completion for the same run", notices.count(ORDER), 1)
	run.begin(pilot)
	_t.check("new run has a new identity", run.run_id != entrance.run_id)
	events.run_started.emit(pilot.id)
	events.trade_taken.emit("trade_risk", Vector3.ZERO)
	_t.eq("new run still pays", profile.stat(STAMPS), 2.0)
	_t.eq("new run still announces", notices.count(ORDER), 2)
	_t.check("swap back to the first run", profile.load_profile() and run.from_entrance_doc(entrance.duplicate(true)))
	progress.reconcile_settled()
	events.trade_taken.emit("trade_risk", Vector3.ZERO)
	_t.eq("restoring an older slot cannot pay it again", profile.stat(STAMPS), 2.0)
	_t.eq("restored slot has no second announcement", notices.count(ORDER), 2)
	progress.free()
	events.free()
	_completed += 1
