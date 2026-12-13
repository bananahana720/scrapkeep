extends SceneTree

const T := preload("res://tests/support/t.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")
const RunState := preload("res://src/core/run_state.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Orders := preload("res://src/core/work_orders.gd")
const ORDER := "so_w1_moss_gamble"
const STAMPS := "license.shift.moss"
const REWARD_ROW := "replay_guard_row"
const REWARD_PAINT := "paint_replay_guard"
const REWARD_ROWS := {
	REWARD_ROW: {"name": "Replay", "on": "beacon_unsealed", "count": 1, "reward": {"cosmetic": REWARD_PAINT}},
}
const TOTALS := {"stages_cleared": 0, "time": 0.0, "kills": 1, "deaths": 0, "wardens_seen": 0}
var _t := T.new("replay_guard_test")
var _dir := ""
var _completed := 0
var _done := false


func _initialize() -> void:
	_dir = "user://replay_guard_%d_%d" % [OS.get_process_id(), get_instance_id()]
	if not _t.check("isolated test directory", DirAccess.make_dir_absolute(_dir) == OK):
		_done = true
		quit(_t.verdict())
		return
	for terminal in [false, true]:
		_stale_writer(terminal)
	_shift_replay()
	_failed_write_retains_retries()
	_restored_paid_shifts_and_legacy_saves()
	_concurrent_distinct_and_same_run_stamps()
	_stale_conflicts_and_lock_refusal()
	_bogus_meta_and_closed_tally_bound()
	_mid_session_permanent_stops_polling()


func _physics_process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_horde_tick_zero_io()
	_retry_during_play()
	_first_failure_backoff()
	_t.eq("all replay cases ran", _completed, 12)
	_clean_dir(_dir)
	quit(_t.verdict())
	return true


func _clean_dir(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(sub))
	for file in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(file))
	DirAccess.remove_absolute(dir_path)


func _ctx(profile: Profile, seed_id: int, rows := {}) -> Dictionary:
	var events := GameEvents.new()
	var run := RunState.new(events, seed_id)
	var progress := Progress.new()
	progress.rows = rows
	progress.setup(events, run, profile, func(): return 1000.0)
	return {"events": events, "run": run, "progress": progress}


func _start_run(ctx: Dictionary, pilot: Resource) -> void:
	(ctx["run"] as RunState).begin(pilot)
	(ctx["events"] as GameEvents).run_started.emit(pilot.id)


func _restore_run(ctx: Dictionary, pilot: Resource, entrance: Dictionary) -> bool:
	_start_run(ctx, pilot)
	var ok := (ctx["run"] as RunState).from_entrance_doc(entrance.duplicate(true))
	(ctx["progress"] as Progress).reconcile_settled()
	return ok


func _free_ctx(ctx: Dictionary) -> void:
	var progress: Node = ctx["progress"]
	if progress.get_parent() != null:
		progress.get_parent().remove_child(progress)
	progress.free()
	(ctx["events"] as Node).free()


func _make_entrance(pilot: Resource, seed_id: int, profile: Profile, strip_optional: bool) -> Dictionary:
	var ctx := _ctx(profile, seed_id)
	_start_run(ctx, pilot)
	var run: RunState = ctx["run"]
	run.world = 1
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var doc: Dictionary = JSON.parse_string(JSON.stringify(run.to_entrance_doc()))
	if strip_optional:
		for key in ["settled", "work_orders", "run_tallies"]:
			doc.erase(key)
	_free_ctx(ctx)
	return doc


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


func _failed_write_retains_retries() -> void:
	var path := _dir.path_join("retry_keep.json")
	var profile := Profile.new(path)
	_t.check("seed retry profile", profile.load_profile() and Orders.pin(profile, ORDER) and profile.save())
	var ctx := _ctx(profile, 401)
	_start_run(ctx, ClassDef.by_id("runner_gunner"))
	var progress: Progress = ctx["progress"]
	var blocker := SafeStore.tmp_path(path)
	_t.check("block atomic temp path", DirAccess.make_dir_absolute(blocker) == OK)
	(ctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	_t.check("failed initial save arms retry", progress.warnings == 1 and progress.has_pending_io() and progress.is_processing())
	progress._process(0.1)
	_t.eq("no per-frame retry before 1.5s idle", progress.warnings, 1)
	progress.flush_pending_io()
	_t.check("failed flush keeps retry armed", progress.warnings == 2 and progress.has_pending_io() and progress.is_processing())
	progress._process(0.1)
	_t.eq("failed flush resets idle timer", progress.warnings, 2)
	_t.check("unblock temp path", DirAccess.remove_absolute(blocker) == OK)
	progress._process(1.5)
	_t.check("idle retry flushes and stops _process", progress.warnings == 2 and not progress.has_pending_io() and not progress.is_processing())
	var disk := Profile.new(path)
	_t.check("retried stamp reaches disk", disk.load_profile() and disk.stat(STAMPS) == 1.0)
	_free_ctx(ctx)
	_completed += 1


func _restored_paid_shifts_and_legacy_saves() -> void:
	var pilot: Resource = ClassDef.by_id("runner_gunner")
	var cases := 0
	for strip_optional in [false, true]:
		for mode in ["fresh", "legacy_scalar", "legacy_receipt"]:
			var path := _dir.path_join("restore_%s_%s.json" % [strip_optional, mode])
			var seed := Profile.new(path)
			seed.load_profile()
			Orders.pin(seed, ORDER)
			seed.save()
			var entrance := _make_entrance(pilot, 510 + cases * 13, seed, strip_optional)
			var start_stamps := 0.0
			if mode == "legacy_scalar":
				SafeStore.write_atomic(path, JSON.stringify({"schema": Profile.SCHEMA, "stats": {STAMPS: 2.0}, "camp": {"work_orders": {"pinned": [ORDER]}}}))
				start_stamps = 2.0
			elif mode == "legacy_receipt":
				SafeStore.write_atomic(path, JSON.stringify({
					"schema": Profile.SCHEMA, "generation": 2,
					"settled": [Progress.SHIFT_RECEIPT + ORDER + ":" + String(entrance["run_id"])],
					"stats": {STAMPS: 1.0}, "camp": {"work_orders": {"pinned": [ORDER]}},
				}))
				start_stamps = 1.0
			var profile := Profile.new(path)
			_t.check("load restore fixture (%s/%s)" % [strip_optional, mode], profile.load_profile(), profile.last_error)
			var ctx := _ctx(profile, 610 + cases * 17)
			var notices: Array = []
			(ctx["progress"] as Progress).work_order_changed.connect(func(id, _p, _s): notices.append(id))
			var expect_stamps := start_stamps if mode == "legacy_receipt" else start_stamps + 1.0
			var expect_notices := 0 if mode == "legacy_receipt" else 1
			for attempt in 2:
				profile.load_profile()
				_t.check("restore entrance %d (%s/%s)" % [attempt, strip_optional, mode], _restore_run(ctx, pilot, entrance))
				var run: RunState = ctx["run"]
				if attempt == 1 or mode == "legacy_receipt":
					var wo: Dictionary = run.extra.get(Orders.RUN_KEY, {})
					_t.check("reconcile marks paid shift settled & completed (%s/%s)" % [strip_optional, mode],
						run.settled.has(Orders.SETTLE_ORDER_PREFIX + ORDER) and (wo.get("completed", []) as Array).has(ORDER))
				_t.check("no shift receipt leaked (%s/%s)" % [strip_optional, mode],
					run.settled.all(func(id): return not String(id).begins_with(Progress.SHIFT_RECEIPT)))
				(ctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
				_t.eq("same run stamps (%s/%s/%d)" % [strip_optional, mode, attempt], profile.stat(STAMPS), expect_stamps)
				_t.eq("same run notices (%s/%s/%d)" % [strip_optional, mode, attempt], notices.count(ORDER), expect_notices)
			Orders.pin(profile, ORDER)
			_start_run(ctx, pilot)
			(ctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
			_t.eq("distinct run pays (%s/%s)" % [strip_optional, mode], profile.stat(STAMPS), expect_stamps + 1.0)
			if strip_optional:
				var unpaid_ent := _make_entrance(pilot, 790 + cases, profile, true)
				_t.check("restore unpaid stripped entrance", (ctx["run"] as RunState).from_entrance_doc(unpaid_ent))
				(ctx["progress"] as Progress).reconcile_settled()
				var unpaid_wo: Dictionary = (ctx["run"] as RunState).extra.get(Orders.RUN_KEY, {})
				_t.check("stale completion cleared on unpaid stripped entrance", not (unpaid_wo.get("completed", []) as Array).has(ORDER))
			_free_ctx(ctx)
			cases += 1
	_t.eq("all restore x legacy modes ran", cases, 6)
	_completed += 1


func _concurrent_distinct_and_same_run_stamps() -> void:
	var pilot: Resource = ClassDef.by_id("runner_gunner")
	var dist_path := _dir.path_join("two_distinct.json")
	SafeStore.write_atomic(dist_path, JSON.stringify({
		"schema": Profile.SCHEMA, "generation": 1,
		"stats": {STAMPS: 2.0}, "camp": {"work_orders": {"pinned": [ORDER]}},
	}))
	var pa := Profile.new(dist_path)
	var pb := Profile.new(dist_path)
	_t.check("distinct writers load legacy scalar", pa.load_profile() and pb.load_profile())
	var a := _ctx(pa, 811)
	var b := _ctx(pb, 822)
	_start_run(a, pilot)
	_start_run(b, pilot)
	var blocker := SafeStore.tmp_path(dist_path)
	_t.check("block writer A", DirAccess.make_dir_absolute(blocker) == OK)
	(a["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	_t.check("writer A keeps retry armed", (a["progress"] as Progress).has_pending_io())
	_t.check("unblock for writer B", DirAccess.remove_absolute(blocker) == OK)
	(b["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	(a["progress"] as Progress).flush_pending_io()
	var disk := Profile.new(dist_path)
	_t.check("distinct concurrent runs preserve legacy 2 plus both stamps", disk.load_profile() and disk.stat(STAMPS) == 4.0, "stamps=%s" % disk.stat(STAMPS))
	var raw: Dictionary = SafeStore.parse(FileAccess.get_file_as_string(dist_path), TYPE_DICTIONARY)
	var has_base: bool = (raw["stats"] as Dictionary).keys().any(func(k): return String(k).begins_with("license.shift_base."))
	var receipts: Array = (raw["settled"] as Array).filter(func(id): return String(id).begins_with(Progress.SHIFT_RECEIPT))
	var ra := Progress.SHIFT_RECEIPT + ORDER + ":" + (a["run"] as RunState).run_id
	var rb := Progress.SHIFT_RECEIPT + ORDER + ":" + (b["run"] as RunState).run_id
	_t.check("no shift_base fields and only existing receipt format written",
		not has_base and receipts.size() == 2 and receipts.has(ra) and receipts.has(rb), "stats=%s settled=%s" % [raw["stats"], raw["settled"]])
	_free_ctx(a)
	_free_ctx(b)

	var same_path := _dir.path_join("two_same.json")
	var seed := Profile.new(same_path)
	seed.load_profile()
	Orders.pin(seed, ORDER)
	seed.save()
	var ent := _make_entrance(pilot, 850, seed, false)
	var sa := Profile.new(same_path)
	var sb := Profile.new(same_path)
	sa.load_profile()
	sb.load_profile()
	var ca := _ctx(sa, 851)
	var cb := _ctx(sb, 852)
	_restore_run(ca, pilot, ent)
	_restore_run(cb, pilot, ent)
	var same_blocker := SafeStore.tmp_path(same_path)
	DirAccess.make_dir_absolute(same_blocker)
	(ca["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	DirAccess.remove_absolute(same_blocker)
	(cb["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	(ca["progress"] as Progress).flush_pending_io()
	var same_disk := Profile.new(same_path)
	_t.check("same-run concurrent failed/retry save pays once", same_disk.load_profile() and same_disk.stat(STAMPS) == 1.0, "stamps=%s" % same_disk.stat(STAMPS))
	_free_ctx(ca)
	_free_ctx(cb)
	_completed += 1


func _stale_conflicts_and_lock_refusal() -> void:
	var pilot: Resource = ClassDef.by_id("runner_gunner")
	var path := _dir.path_join("lock_stale.json")
	var seed := Profile.new(path)
	seed.load_profile()
	Orders.pin(seed, ORDER)
	seed.save()
	var ent := _make_entrance(pilot, 910, seed, false)
	var pa := Profile.new(path)
	var pb := Profile.new(path)
	pa.load_profile()
	pb.load_profile()
	var ca := _ctx(pa, 911, REWARD_ROWS)
	var cb := _ctx(pb, 912, REWARD_ROWS)
	var notices_b := [0, 0]
	(cb["progress"] as Progress).work_order_changed.connect(func(_id, _p, _s): notices_b[0] += 1)
	(cb["events"] as GameEvents).achievement_earned.connect(func(_id): notices_b[1] += 1)
	_restore_run(ca, pilot, ent)
	_restore_run(cb, pilot, ent)
	(ca["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	(ca["events"] as GameEvents).beacon_unsealed.emit(1)
	var lock := path + ".lock"
	pb.lock_stale_s = 60.0
	DirAccess.make_dir_absolute(lock)
	(cb["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	(cb["events"] as GameEvents).beacon_unsealed.emit(1)
	_t.check("lock-refused stale writer absorbs committed disk and leaves lock alone",
		notices_b == [0, 0] and DirAccess.dir_exists_absolute(lock), str(notices_b))
	DirAccess.remove_absolute(lock)
	_free_ctx(ca)
	_free_ctx(cb)

	# A busy profile keeps the payout in memory until it can be written.
	var uncom := _dir.path_join("lock_uncommitted.json")
	var pu := Profile.new(uncom)
	pu.load_profile()
	Orders.pin(pu, ORDER)
	pu.save()
	var cu := _ctx(pu, 930, REWARD_ROWS)
	_start_run(cu, pilot)
	var ulock := uncom + ".lock"
	pu.lock_stale_s = 60.0
	DirAccess.make_dir_absolute(ulock)
	(cu["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	(cu["events"] as GameEvents).beacon_unsealed.emit(1)
	_t.check("lock refusal preserves uncommitted payout in memory and arms retry",
		pu.stat(STAMPS) == 1.0 and pu.has_cosmetic(REWARD_PAINT) and DirAccess.dir_exists_absolute(ulock)
		and (cu["progress"] as Progress).has_pending_io() and pu.last_error.contains("another game"), pu.last_error)
	DirAccess.remove_absolute(ulock)
	(cu["progress"] as Progress).flush_pending_io()
	var disk_u := Profile.new(uncom)
	_t.check("retried payout persists after lock release",
		disk_u.load_profile() and disk_u.stat(STAMPS) == 1.0 and disk_u.has_cosmetic(REWARD_PAINT) and not (cu["progress"] as Progress).has_pending_io())
	_free_ctx(cu)
	_completed += 1


func _bogus_meta_and_closed_tally_bound() -> void:
	var bogus := ["-1", "1.5", "1e309", "9007199254740992", "\"two\"", "null", "true"]
	var rejected := 0
	for i in bogus.size():
		var path := _dir.path_join("bogus_gen_%d.json" % i)
		SafeStore.write_atomic(path, '{"schema": 4, "generation": %s, "stats": {"kills": 5}}' % bogus[i])
		var p := Profile.new(path)
		if not p.load_profile() and p.can_save and not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".bad"):
			rejected += 1
	_t.eq("bogus generations rejected and quarantined", rejected, bogus.size())

	var bad_schemas := ["1e309", "-1", "1.5"]
	var schema_rejected := 0
	for i in bad_schemas.size():
		var path := _dir.path_join("bogus_schema_%d.json" % i)
		SafeStore.write_atomic(path, '{"schema": %s, "generation": 1}' % bad_schemas[i])
		var p := Profile.new(path)
		if not p.load_profile() and p.can_save and FileAccess.file_exists(path + ".bad"):
			schema_rejected += 1
	_t.eq("bogus schemas quarantined rather than treated as newer", schema_rejected, bad_schemas.size())

	var max_path := _dir.path_join("max_gen.json")
	var max_text := '{"schema": 4, "generation": %d}' % Profile.MAX_GENERATION
	SafeStore.write_atomic(max_path, max_text)
	var at_max := Profile.new(max_path)
	_t.check("MAX_GENERATION loads and refuses overflow increment",
		at_max.load_profile() and at_max.generation() == Profile.MAX_GENERATION and not at_max.save()
		and FileAccess.get_file_as_string(max_path) == max_text, at_max.last_error)

	var live_path := _dir.path_join("bogus_live.json")
	var live := Profile.new(live_path)
	live.load_profile()
	live.save()
	var corrupt_text := '{"schema": 4, "generation": 1e309}'
	SafeStore.write_atomic(live_path, corrupt_text)
	live.add_stat("kills", 1.0)
	_t.check("live save refuses to overwrite bogus disk generation",
		not live.save() and FileAccess.get_file_as_string(live_path) == corrupt_text and not FileAccess.file_exists(live_path + ".bad"), live.last_error)

	var keep_path := _dir.path_join("tally_keep.json")
	var writer := Profile.new(keep_path)
	writer.load_profile()
	var stale := Profile.new(keep_path)
	for i in range(1, Profile.CLOSED_KEEP + 2):
		var rid := "run_%02d" % i
		writer.record_run_tallies(rid, TOTALS)
		writer.settle_run_tallies(rid)
		writer.save()
		if i == Profile.CLOSED_KEEP:
			stale.load_profile()
	stale.add_stat("unrelated", 1.0)
	_t.check("stale unrelated save trims closed markers to CLOSED_KEEP", stale.save(), stale.last_error)
	var parsed: Dictionary = SafeStore.parse(FileAccess.get_file_as_string(keep_path), TYPE_DICTIONARY)
	var closed_count := (parsed.get("stats", {}) as Dictionary).keys().filter(func(k): return String(k).begins_with(Profile.RUN_TALLY_CLOSED)).size()
	_t.eq("closed marker count stays bounded at CLOSED_KEEP", closed_count, Profile.CLOSED_KEEP)
	_completed += 1


func _mid_session_permanent_stops_polling() -> void:
	var pilot: Resource = ClassDef.by_id("runner_gunner")
	var cases := {
		"newer": '{"schema": %d, "generation": 9}' % (Profile.SCHEMA + 1),
		"corrupt": "{corrupt",
		"bogus_gen": '{"schema": %d, "generation": 1e309}' % Profile.SCHEMA,
		"max_gen": '{"schema": %d, "generation": %d}' % [Profile.SCHEMA, Profile.MAX_GENERATION],
	}
	for tag in cases:
		var path := _dir.path_join("perm_%s.json" % tag)
		var profile := Profile.new(path)
		_t.check("seed permanent %s" % tag, profile.load_profile() and Orders.pin(profile, ORDER) and profile.save())
		var ctx := _ctx(profile, 960)
		_start_run(ctx, pilot)
		var progress: Progress = ctx["progress"]
		SafeStore.write_atomic(path, String(cases[tag]))
		(ctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
		var first_warnings := progress.warnings
		for _i in 8:
			progress._process(1.5)
		(ctx["events"] as GameEvents).stage_cleared.emit(1)
		(ctx["events"] as GameEvents).run_ended.emit(true)
		_t.check("mid-session %s stops polling and leaves bytes untouched" % tag,
			not profile.can_save and not progress.has_pending_io() and not progress.is_processing()
			and first_warnings == 1 and progress.warnings == 1
			and FileAccess.get_file_as_string(path) == String(cases[tag])
			and not FileAccess.file_exists(path + ".bad"),
			"can_save=%s pending=%s proc=%s warnings=%d err=%s" % [
				profile.can_save, progress.has_pending_io(), progress.is_processing(), progress.warnings, profile.last_error])
		_free_ctx(ctx)

	# Old-schema file already at MAX_GENERATION refuses without writing a spurious .v3 backup.
	var v3_max_path := _dir.path_join("v3_max.json")
	var v3_max_text := '{"schema": 3, "generation": %d}' % Profile.MAX_GENERATION
	SafeStore.write_atomic(v3_max_path, v3_max_text)
	var v3_max := Profile.new(v3_max_path)
	_t.check("v3 MAX_GENERATION refuses cleanly without creating .v3 backup",
		v3_max.load_profile() and not v3_max.save() and not v3_max.can_save
		and FileAccess.get_file_as_string(v3_max_path) == v3_max_text
		and not FileAccess.file_exists(v3_max_path + ".v3"), v3_max.last_error)

	# Lock refusal stays retryable until lock releases, then permanent newer disarms polling.
	var lock_path := _dir.path_join("lock_to_newer.json")
	var lp := Profile.new(lock_path)
	lp.load_profile()
	Orders.pin(lp, ORDER)
	lp.save()
	var lctx := _ctx(lp, 970)
	_start_run(lctx, pilot)
	var lprog: Progress = lctx["progress"]
	var ldir := lock_path + ".lock"
	lp.lock_stale_s = 60.0
	DirAccess.make_dir_absolute(ldir)
	(lctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	_t.check("lock refusal remains retryable before release", lp.can_save and lprog.has_pending_io() and lprog.is_processing())
	var future_text := '{"schema": %d, "generation": 5}' % (Profile.SCHEMA + 1)
	SafeStore.write_atomic(lock_path, future_text)
	DirAccess.remove_absolute(ldir)
	lprog._process(1.5)
	var after_refusal_warnings := lprog.warnings
	for _i in 6:
		lprog._process(1.5)
	_t.check("post-lock retry disarms cleanly on mid-session newer",
		not lp.can_save and not lprog.has_pending_io() and not lprog.is_processing()
		and lprog.warnings == after_refusal_warnings and FileAccess.get_file_as_string(lock_path) == future_text)
	_free_ctx(lctx)

	# External can_save = false disarms pending retry immediately on next _process tick.
	var ext_path := _dir.path_join("ext_refuse.json")
	var ep := Profile.new(ext_path)
	ep.load_profile()
	Orders.pin(ep, ORDER)
	ep.save()
	var ectx := _ctx(ep, 975)
	_start_run(ectx, pilot)
	var eprog: Progress = ectx["progress"]
	var eblocker := SafeStore.tmp_path(ext_path)
	DirAccess.make_dir_absolute(eblocker)
	(ectx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	DirAccess.remove_absolute(eblocker)
	var ext_w := eprog.warnings
	ep.refuse_saving("external permanent guard")
	_t.check("external refusal immediately clears has_pending_io", not eprog.has_pending_io())
	eprog._process(0.016)
	_t.check("external refusal disarms _process without warning", not eprog.is_processing() and eprog.warnings == ext_w)
	_free_ctx(ectx)

	# Persistent transient failure backs off on automatic _process retries and recovers when unblocked.
	for hz in [60, 90, 120]:
		var bpath := _dir.path_join("backoff_%d.json" % hz)
		var bp := Profile.new(bpath)
		bp.load_profile()
		Orders.pin(bp, ORDER)
		bp.save()
		var bctx := _ctx(bp, 980 + hz)
		_start_run(bctx, pilot)
		var bprog: Progress = bctx["progress"]
		var bblocker := SafeStore.tmp_path(bpath)
		DirAccess.make_dir_absolute(bblocker)
		(bctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
		var dt := 1.0 / float(hz)
		for _i in int(round(1.6 * float(hz))):
			bprog._process(dt)
		var w_after_1 := bprog.warnings
		for _i in int(round(2.5 * float(hz))):
			bprog._process(dt)
		var w_mid_2 := bprog.warnings
		DirAccess.remove_absolute(bblocker)
		for _i in int(round(0.7 * float(hz))):
			bprog._process(dt)
		var bdisk := Profile.new(bpath)
		_t.check("transient auto-retry backs off 1.5s->3.0s and recovers at %d Hz" % hz,
			w_after_1 == 2 and w_mid_2 == 2 and bprog.warnings == 2
			and not bprog.has_pending_io() and not bprog.is_processing()
			and bdisk.load_profile() and bdisk.stat(STAMPS) == 1.0,
			"w1=%d w2=%d w3=%d pending=%s" % [w_after_1, w_mid_2, bprog.warnings, bprog.has_pending_io()])
		_free_ctx(bctx)
	_completed += 1


func _step_hz(progress: Progress, seconds: float, hz: int) -> void:
	var dt := 1.0 / float(hz)
	for _i in int(round(seconds * float(hz))):
		progress._process(dt)


func _retry_during_play() -> void:
	for hz in [60, 90, 120]:
		for horde in [false, true]:
			var scenario := "%d Hz, horde %s" % [hz, horde]
			var path := _dir.path_join("during_play_%d_%s.json" % [hz, horde])
			var profile := Profile.new(path)
			profile.load_profile()
			Orders.pin(profile, ORDER)
			profile.save()
			var ctx := _ctx(profile, 1200 + hz, REWARD_ROWS)
			_start_run(ctx, ClassDef.by_id("runner_gunner"))
			var progress: Progress = ctx["progress"]
			var events: GameEvents = ctx["events"]
			root.add_child(progress)
			var notices := []
			events.achievement_earned.connect(func(id: String): notices.append(id))
			var blocker := SafeStore.tmp_path(path)
			DirAccess.make_dir_absolute(blocker)
			events.trade_taken.emit("trade_risk", Vector3.ZERO)
			_step_hz(progress, 1.6, hz)
			root.set_meta("horde_active", horde)
			events.beacon_unsealed.emit(1)
			events.world_entered.emit(1)
			events.boss_defeated.emit()
			root.set_meta("horde_active", false)
			_step_hz(progress, 2.5, hz)
			_t.eq("earnings wait for the next retry at " + scenario, progress.warnings, 2)
			_step_hz(progress, 0.7, hz)
			_t.eq("retry after three seconds at " + scenario, progress.warnings, 3)
			events.stage_cleared.emit(1)
			_t.eq("leaving a stage tries immediately at " + scenario, progress.warnings, 4)
			_step_hz(progress, 5.5, hz)
			_t.eq("failed flush keeps the six-second delay at " + scenario, progress.warnings, 4)
			DirAccess.remove_absolute(blocker)
			_step_hz(progress, 0.7, hz)
			var disk := Profile.new(path)
			_t.check("one notice and both rewards saved after recovery at " + scenario,
				not progress.has_pending_io() and not progress.is_processing() and notices == [REWARD_ROW]
				and disk.load_profile() and disk.stat(STAMPS) == 1.0 and disk.earned(REWARD_ROW)
				and disk.has_cosmetic(REWARD_PAINT) and disk.is_settled("ledger.found.1"))
			_free_ctx(ctx)
	_completed += 1


func _horde_tick_zero_io() -> void:
	_t.check("horde check runs inside real physics frame", Engine.is_in_physics_frame())
	var path := _dir.path_join("horde_zero_io.json")
	var seed := Profile.new(path)
	seed.load_profile()
	Orders.pin(seed, ORDER)
	seed.save()
	var profile := Profile.new(path)
	profile.load_profile()
	var other := Profile.new(path)
	other.load_profile()
	other.unlock_cosmetic("paint_other")
	other.save()
	var ctx := _ctx(profile, 990, REWARD_ROWS)
	var progress: Progress = ctx["progress"]
	_start_run(ctx, ClassDef.by_id("runner_gunner"))
	root.add_child(progress)
	root.set_meta("horde_active", true)
	var lock := path + ".lock"
	profile.lock_stale_s = 60.0
	DirAccess.make_dir_absolute(lock)
	(ctx["events"] as GameEvents).beacon_unsealed.emit(1)
	(ctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	_t.check("horde tick touches neither lock nor disk and applies payout in memory immediately",
		profile.last_error.is_empty() and not profile.has_cosmetic("paint_other")
		and profile.earned(REWARD_ROW) and profile.has_cosmetic(REWARD_PAINT) and profile.stat(STAMPS) == 1.0
		and progress.has_pending_io() and progress.is_processing() and progress.warnings == 0, profile.last_error)
	root.set_meta("horde_active", false)
	DirAccess.remove_absolute(lock)
	(ctx["events"] as GameEvents).stage_cleared.emit(1)
	_t.check("stage_cleared flushes deferred horde payout and stops _process",
		not progress.has_pending_io() and not progress.is_processing() and progress.warnings == 0)
	var disk := Profile.new(path)
	_t.check("flushed horde payout merges cleanly with disk",
		disk.load_profile() and disk.has_cosmetic("paint_other") and disk.has_cosmetic(REWARD_PAINT) and disk.stat(STAMPS) == 1.0)
	_free_ctx(ctx)

	# Horde silence also holds when disk turned newer mid-session; flush after horde refuses once and stops.
	var hnew_path := _dir.path_join("horde_newer.json")
	var hp := Profile.new(hnew_path)
	hp.load_profile()
	Orders.pin(hp, ORDER)
	hp.save()
	var hctx := _ctx(hp, 995)
	var hprog: Progress = hctx["progress"]
	_start_run(hctx, ClassDef.by_id("runner_gunner"))
	root.add_child(hprog)
	var hfuture := '{"schema": %d, "generation": 7}' % (Profile.SCHEMA + 1)
	SafeStore.write_atomic(hnew_path, hfuture)
	root.set_meta("horde_active", true)
	(hctx["events"] as GameEvents).trade_taken.emit("trade_risk", Vector3.ZERO)
	_t.check("horde tick stays silent even when disk is newer",
		hp.can_save and hprog.warnings == 0 and hprog.has_pending_io() and FileAccess.get_file_as_string(hnew_path) == hfuture)
	root.set_meta("horde_active", false)
	(hctx["events"] as GameEvents).stage_cleared.emit(1)
	for _i in 6:
		hprog._process(1.5)
	_t.check("post-horde flush refuses newer once and disarms polling",
		not hp.can_save and hprog.warnings == 1 and not hprog.has_pending_io() and not hprog.is_processing()
		and FileAccess.get_file_as_string(hnew_path) == hfuture)
	_free_ctx(hctx)

	_completed += 1


func _first_failure_backoff() -> void:
	root.set_meta("horde_active", false)
	var pilot: Resource = ClassDef.by_id("runner_gunner")
	var burst_rows := {
		"a1": {"name": "A1", "on": "beacon_unsealed", "count": 1, "reward": {"cosmetic": "p_a1"}},
		"a2": {"name": "A2", "on": "world_entered", "count": 1, "reward": {"cosmetic": "p_a2"}},
		"a3": {"name": "A3", "on": "boss_defeated", "count": 1, "reward": {"cosmetic": "p_a3"}},
	}

	for hz in [60, 90, 120]:
		for fault in ["write", "same_run", "distinct_run"]:
			_awards_during_retry(burst_rows, pilot, hz, fault)
	for failed in [false, true]:
		_horde_first_write(burst_rows, pilot, failed)
	_retry_at_boundary(pilot)
	_completed += 1


func _awards_during_retry(rows: Dictionary, pilot: Resource, hz: int, fault: String) -> void:
	var tag := "%s_%d" % [fault, hz]
	var path := _dir.path_join(tag + ".json")
	var locked := fault != "write"
	var same_run := fault == "same_run"
	var profile := Profile.new(path)
	profile.load_profile()
	Orders.pin(profile, ORDER)
	if locked:
		profile.add_stat(STAMPS, 2.0)
	profile.save()
	var ctx := _ctx(profile, 1300 + hz, rows)
	var peer := {}
	if locked:
		var other := Profile.new(path)
		other.load_profile()
		peer = _ctx(other, 1400 + hz, rows)
		if same_run:
			var entry := _make_entrance(pilot, 1500 + hz, profile, false)
			_restore_run(ctx, pilot, entry)
			_restore_run(peer, pilot, entry)
		else:
			_start_run(peer, pilot)
		other.unlock_cosmetic("paint_other")
	if not same_run:
		_start_run(ctx, pilot)
	var progress: Progress = ctx.progress
	var events: GameEvents = ctx.events
	root.add_child(progress)
	var notices: Array = []
	var orders: Array = []
	events.achievement_earned.connect(func(id: String): notices.append(id))
	progress.work_order_changed.connect(func(id: String, _p: String, _s: Dictionary): orders.append(id))
	var blocker := path + ".lock" if locked else SafeStore.tmp_path(path)
	profile.lock_stale_s = 60.0
	DirAccess.make_dir_absolute(blocker)
	events.beacon_unsealed.emit(1)
	var failed := progress.warnings == 1 and progress.has_pending_io()
	if locked:
		failed = failed and profile.last_error.contains("another game")
		DirAccess.remove_absolute(blocker)
		peer.events.trade_taken.emit("trade_risk", Vector3.ZERO)
		DirAccess.make_dir_absolute(blocker)
		# An early transaction would now break this lock and read the other writer's paint.
		profile.lock_stale_s = -1.0
	_step_hz(progress, 0.5, hz)
	events.world_entered.emit(1)
	events.boss_defeated.emit()
	events.trade_taken.emit("trade_risk", Vector3.ZERO)
	_step_hz(progress, 0.9, hz)
	_t.check("first failure holds the whole retry window, awards arrive immediately " + tag,
		failed and progress.warnings == 1 and progress.has_pending_io() and DirAccess.dir_exists_absolute(blocker)
		and not profile.has_cosmetic("paint_other") and notices == ["a1", "a2", "a3"] and orders == [ORDER],
		"warnings=%d notices=%s orders=%s" % [progress.warnings, notices, orders])
	DirAccess.remove_absolute(blocker)
	_step_hz(progress, 0.2, hz)
	var disk := Profile.new(path)
	var stamps := 1.0 if not locked else (3.0 if same_run else 4.0)
	_t.check("first retry merges all earnings once and stops polling " + tag,
		progress.warnings == 1 and not progress.has_pending_io() and not progress.is_processing()
		and disk.load_profile() and disk.earned("a1") and disk.earned("a2") and disk.earned("a3")
		and disk.has_cosmetic("p_a1") and disk.has_cosmetic("p_a2") and disk.has_cosmetic("p_a3")
		and disk.has_cosmetic("paint_other") == locked and profile.has_cosmetic("paint_other") == locked
		and disk.is_settled("ledger.found.1") and disk.stat(STAMPS) == stamps,
		"warnings=%d pending=%s stamps=%s" % [progress.warnings, progress.has_pending_io(), disk.stat(STAMPS)])
	if locked:
		_free_ctx(peer)
	_free_ctx(ctx)


func _horde_first_write(rows: Dictionary, pilot: Resource, failed: bool) -> void:
	var path := _dir.path_join("horde_retry_%s.json" % failed)
	var profile := Profile.new(path)
	profile.load_profile()
	Orders.pin(profile, ORDER)
	profile.save()
	var ctx := _ctx(profile, 1460, rows)
	var progress: Progress = ctx.progress
	var events: GameEvents = ctx.events
	_start_run(ctx, pilot)
	root.add_child(progress)
	root.set_meta("horde_active", true)
	events.trade_taken.emit("trade_risk", Vector3.ZERO)
	var deferred := progress.has_pending_io() and progress.warnings == 0
	root.set_meta("horde_active", false)
	var blocker := SafeStore.tmp_path(path)
	if failed:
		DirAccess.make_dir_absolute(blocker)
		_step_hz(progress, 1.6, 90)
		deferred = deferred and progress.warnings == 1
	events.beacon_unsealed.emit(1)
	if failed:
		_step_hz(progress, 1.2, 90)
		DirAccess.remove_absolute(blocker)
		_step_hz(progress, 0.4, 90)
	var disk := Profile.new(path)
	_t.check("a horde deferral waits for calm, only a failed write starts a retry delay (blocked=%s)" % failed,
		deferred and progress.warnings == int(failed) and not progress.has_pending_io() and not progress.is_processing()
		and disk.load_profile() and disk.stat(STAMPS) == 1.0 and disk.has_cosmetic("p_a1"),
		"deferred=%s warnings=%d pending=%s" % [deferred, progress.warnings, progress.has_pending_io()])
	_free_ctx(ctx)


func _retry_at_boundary(pilot: Resource) -> void:
	var lpath_sc := _dir.path_join("first_lifecycle.json")
	var lsp := Profile.new(lpath_sc)
	lsp.load_profile()
	lsp.save()
	var life_rows := {
		"sc_row": {"name": "SC", "on": "stage_cleared", "count": 1, "reward": {"cosmetic": "p_sc"}},
		"re_row": {"name": "RE", "on": "run_ended", "count": 1, "reward": {"cosmetic": "p_re"}},
	}
	var lsctx := _ctx(lsp, 1470, life_rows)
	_start_run(lsctx, pilot)
	var lsprog: Progress = lsctx["progress"]
	var lsev: GameEvents = lsctx["events"]
	var lsblocker := SafeStore.tmp_path(lpath_sc)
	DirAccess.make_dir_absolute(lsblocker)
	lsev.stage_cleared.emit(1)
	var ls_w1 := lsprog.warnings
	lsev.run_ended.emit(true)
	var ls_w2 := lsprog.warnings
	DirAccess.remove_absolute(lsblocker)
	lsev.stage_cleared.emit(2)
	var lsdisk := Profile.new(lpath_sc)
	_t.check("lifecycle save points avoid same-signal double-fail yet flush pre-existing pending saves",
		ls_w1 == 1 and ls_w2 == 2 and lsprog.warnings == 2 and not lsprog.has_pending_io() and not lsprog.is_processing()
		and lsdisk.load_profile() and lsdisk.has_cosmetic("p_sc") and lsdisk.has_cosmetic("p_re") and lsdisk.stat("habit.runs_total") == 1.0,
		"w=%s pending=%s" % [[ls_w1, ls_w2, lsprog.warnings], lsprog.has_pending_io()])
	_free_ctx(lsctx)

	var ppath := _dir.path_join("first_perm_reward.json")
	var pp := Profile.new(ppath)
	pp.load_profile()
	pp.save()
	var pctx := _ctx(pp, 1480, REWARD_ROWS)
	_start_run(pctx, pilot)
	var pprog: Progress = pctx["progress"]
	var pev: GameEvents = pctx["events"]
	var pnotices: Array = []
	pev.achievement_earned.connect(func(id: String): pnotices.append(id))
	var pfuture := '{"schema": %d, "generation": 9}' % (Profile.SCHEMA + 1)
	SafeStore.write_atomic(ppath, pfuture)
	pev.beacon_unsealed.emit(1)
	_t.check("mid-session permanent refusal during rewarded earn warns once and disarms polling",
		not pp.can_save and pprog.warnings == 1 and not pprog.has_pending_io() and not pprog.is_processing()
		and pnotices == [REWARD_ROW] and FileAccess.get_file_as_string(ppath) == pfuture,
		"can_save=%s w=%d pending=%s notices=%s" % [pp.can_save, pprog.warnings, pprog.has_pending_io(), pnotices])
	_free_ctx(pctx)
