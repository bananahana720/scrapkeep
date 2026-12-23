extends SceneTree

# World 1 Hardening Unit P7: the earned death save is spent once, however the disk fails (ES-1, ES-2, ES-3).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunStore := preload("res://src/core/run_store.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const T := preload("res://tests/support/t.gd")

const SAVE_DIR := "user://w45_save_spend_fixes_test/"
const SAVE_PATH := SAVE_DIR + "run.json"

var _t := T.new("w45_save_spend_fixes_test")


class SpendRefusal extends RunStore:
	var refused_id := ""

	func save(doc: Dictionary) -> String:
		if not refused_id.is_empty() and doc.get("run_id") == refused_id:
			last_error = "unavailable"
			return REFUSED_WRITE
		return super(doc)


class ClearRefusal extends RunStore:
	var block_clear := false

	func clear() -> bool:
		if block_clear:
			last_error = "clear refused"
			return false
		return super.clear()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	await _test_es1_owed_death_save_spend()
	await _test_es2_refused_clear_keeps_save_spend()
	await _test_es3_refused_restart_keeps_save_spend()
	quit(_t.verdict())


# --- ES-1: Failed disk write on earned death-save stays owed and is never refunded ---

func _clean_save_dir() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var tmp := SafeStore.tmp_path(SAVE_PATH)
	if DirAccess.dir_exists_absolute(tmp):
		DirAccess.remove_absolute(tmp)
	for f in DirAccess.get_files_at(SAVE_DIR):
		DirAccess.remove_absolute(SAVE_DIR + f)


func _test_es1_owed_death_save_spend() -> void:
	_clean_save_dir()
	var tmp := SafeStore.tmp_path(SAVE_PATH)
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = SAVE_PATH
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 5:
		await process_frame
	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	await process_frame
	_t.check("ES-1 precondition: disk entrance has death_save_spent == false",
		not bool(RunStore.new(SAVE_PATH).load().get("death_save_spent", false)))

	# Block disk writes by placing a directory at SafeStore.tmp_path(SAVE_PATH).
	DirAccess.make_dir_recursive_absolute(tmp)
	game.run.damage(99999.0, "test")
	_t.check("ES-1: earned save fired while write failed sets owed flag",
		game.run.alive() and game.run.death_save_spent and game.flow.store_error != "" and game.flow._save_spend_owed)
	_t.check("ES-1: disk still shows unspent while blocked",
		not bool(RunStore.new(SAVE_PATH).load().get("death_save_spent", false)))

	# Quit to title and Continue while disk is STILL unwritable -> save must stay spent!
	game.flow.show_title()
	_t.check("ES-1: still owed when show_title flush also fails", game.flow._save_spend_owed)
	var resumed: bool = game.flow.resume_run()
	_t.check("ES-1: in-process Continue refuses to refund owed earned save",
		resumed and game.run.death_save_spent and bool(game.flow._entrance.get("death_save_spent", false)))
	game.build.recompute()
	game.run.damage(99999.0, "test")
	_t.eq("ES-1: next killing hit after Continue ends the run (no second death-save)", game.flow.state_name(), "summary")

	# Unblock disk, start a fresh run -> owed flag cleared and save is fresh.
	DirAccess.remove_absolute(tmp)
	game.flow.new_run()
	await process_frame
	_t.check("ES-1: new run clears owed flag and starts unspent",
		not game.flow._save_spend_owed and not game.run.death_save_spent)

	# Trigger failed write again, then let disk recover and verify WM_CLOSE_REQUEST flushes to disk.
	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	DirAccess.make_dir_recursive_absolute(tmp)
	game.run.damage(99999.0, "test")
	_t.check("ES-1 flush: owed set after failed write", game.flow._save_spend_owed)
	DirAccess.remove_absolute(tmp)
	game.flow.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_t.check("ES-1 flush: WM_CLOSE_REQUEST flushes owed spend and clears flag",
		not game.flow._save_spend_owed and game.flow.store_error == ""
		and bool(RunStore.new(SAVE_PATH).load().get("death_save_spent", false)))

	# Separate Game instance loading from disk sees death_save_spent == true.
	game.free()
	await process_frame
	var game2 := Game.new()
	game2.test_mode = true
	game2.run_store_path = SAVE_PATH
	root.add_child(game2)
	await process_frame
	game2.ctx.calm = true
	game2.player.source = Intent.Scripted.new()
	var resumed2: bool = game2.flow.resume_run()
	_t.check("ES-1 reload: fresh process Continue keeps flushed death_save_spent",
		resumed2 and game2.run.death_save_spent)
	game2.free()
	await process_frame
	_clean_save_dir()
	DirAccess.remove_absolute(SAVE_DIR)


# An earned save and the following death both need to survive a write outage.
func _test_es2_refused_clear_keeps_save_spend() -> void:
	for still_blocked in [false, true]:
		await _exit_after_death(still_blocked)
	_clean_save_dir()
	DirAccess.remove_absolute(SAVE_DIR)


func _exit_after_death(still_blocked: bool) -> void:
	_clean_save_dir()
	var tmp := SafeStore.tmp_path(SAVE_PATH)
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = SAVE_PATH
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	var slot := ClearRefusal.new(SAVE_PATH)
	game.flow.store = slot
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 5:
		await process_frame
	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	await process_frame

	# Block disk writes across both the earned save and the death that follows.
	DirAccess.make_dir_recursive_absolute(tmp)
	game.run.damage(99999.0, "test")
	_t.check("ES-2 precondition: spend refused sets owed while disk stays unspent",
		game.run.alive() and game.run.death_save_spent and game.flow._save_spend_owed
		and not bool(RunStore.new(SAVE_PATH).load().get("death_save_spent", false)))

	game.run.damage(99999.0, "test")
	_t.check("ES-2: death with refused tombstone keeps spend owed and disk holding the run",
		not game.run.alive() and game.flow.state_name() == "summary"
		and game.flow.store_error == "clear_failed" and game.flow._save_spend_owed
		and not RunStore.new(SAVE_PATH).load().is_empty())

	DirAccess.remove_absolute(tmp)
	slot.block_clear = still_blocked
	game.free()
	await process_frame
	var disk := RunStore.new(SAVE_PATH)
	var saved := disk.load()
	var next := Game.new()
	next.test_mode = true
	next.run_store_path = SAVE_PATH
	root.add_child(next)
	await process_frame
	next.ctx.calm = true
	next.player.source = Intent.Scripted.new()
	if still_blocked:
		_t.check("ES-2: if only the spend is writable, exit records it", bool(saved.get("death_save_spent", false)))
		var resumed: bool = next.flow.resume_run()
		next.build.recompute()
		_t.check("ES-2: Continue keeps the frame spent", resumed and next.run.death_save_spent and next.run.parts.has("spare_frame"))
		next.run.damage(99999.0, "test")
		_t.check("ES-2: the next killing hit ends the run",
			not next.run.alive() and next.flow.state_name() == "summary" and next.run.over)
	else:
		_t.check("ES-2: recovery before exit records the death", saved.is_empty() and disk.refusal == RunStore.REFUSED_ENDED)
		_t.check("ES-2: the next launch cannot Continue the ended run", not next.flow.continue_ready and not next.flow.resume_run())
	next.free()
	await process_frame


# --- ES-3: Refused spend write then refused restart keeps spend owed without poisoning the new run ---

func _test_es3_refused_restart_keeps_save_spend() -> void:
	_clean_save_dir()
	var tmp := SafeStore.tmp_path(SAVE_PATH)
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = SAVE_PATH
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	var slot := SpendRefusal.new(SAVE_PATH)
	game.flow.store = slot
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 5:
		await process_frame
	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	await process_frame

	# (a) Both the spend write and the restart's writes are refused; disk recovers before title + Continue.
	DirAccess.make_dir_recursive_absolute(tmp)
	game.run.damage(99999.0, "test")
	_t.check("ES-3a precondition: spend refused sets owed while disk stays unspent",
		game.run.alive() and game.run.death_save_spent and game.flow._save_spend_owed
		and not bool(RunStore.new(SAVE_PATH).load().get("death_save_spent", false)))

	game.flow.new_run()
	await process_frame
	_t.check("ES-3a: refused restart keeps old run's spend owed and leaves new run unspent",
		game.flow.state_name() == "stage" and game.flow.store_error == "write_failed"
		and game.flow._save_spend_owed and not game.run.death_save_spent
		and not game.run.parts.has("spare_frame")
		and bool(RunStore.new(SAVE_PATH).load().get("parts", []).has("spare_frame")))

	DirAccess.remove_absolute(tmp)
	game.flow.show_title()
	await process_frame
	_t.check("ES-3a: show_title once disk returns flushes old run's death_save_spent to disk",
		not game.flow._save_spend_owed
		and bool(RunStore.new(SAVE_PATH).load().get("death_save_spent", false)))

	var resumed: bool = game.flow.resume_run()
	game.build.recompute()
	_t.check("ES-3a: Continue loads old run with death_save_spent == true",
		resumed and game.run.death_save_spent and game.run.parts.has("spare_frame"))
	game.run.damage(99999.0, "test")
	_t.check("ES-3a: killing hit after Continue ends run (no second free life)",
		not game.run.alive() and game.flow.state_name() == "summary" and game.run.over)

	# (b) Refused spend then refused restart, then disk returns and the new run writes its own entrance:
	# the new run replaces the old run on disk, clears the debt, and keeps its own earned save.
	game.flow.new_run()
	await process_frame
	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	slot.refused_id = game.run.run_id
	DirAccess.make_dir_recursive_absolute(tmp)
	game.run.damage(99999.0, "test")
	game.flow.new_run()
	await process_frame
	DirAccess.remove_absolute(tmp)
	game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	_t.check("The old spend must succeed even if the replacement itself is writable",
		game.flow.store_error == RunStore.REFUSED_WRITE and RunStore.new(SAVE_PATH).load().get("run_id") == slot.refused_id)
	var original := slot.refused_id
	slot.refused_id = ""
	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	_t.check("ES-3b: new run's landed entrance clears old debt without poisoning new run",
		not game.flow._save_spend_owed and not game.run.death_save_spent
		and not bool(RunStore.new(SAVE_PATH).load().get("death_save_spent", false)))
	var backup := RunStore.new(SAVE_PATH + ".prev").load()
	_t.check("Restoring the displaced entrance cannot refund a spent life",
		backup.get("run_id") == original and bool(backup.get("death_save_spent", false)))
	game.run.damage(99999.0, "test")
	_t.check("ES-3b: new run's own earned save still fires once",
		game.run.alive() and game.run.death_save_spent)

	# Skip a run whose very first entrance never made it to disk.
	var saved := String(game.run.run_id)
	DirAccess.make_dir_recursive_absolute(tmp)
	game.flow.new_run()
	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.run.damage(99999.0, "test")
	var spent: bool = game.run.death_save_spent
	DirAccess.remove_absolute(tmp)
	game.flow.new_run()
	_t.check("Restart keeps the last saved run when an unsaved run spent its spare frame",
		spent and RunStore.new(SAVE_PATH).load().get("run_id") == game.run.run_id
		and RunStore.new(SAVE_PATH + ".prev").load().get("run_id") == saved)

	game.run.add_part("spare_frame", "test")
	game.build.recompute()
	game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	DirAccess.make_dir_recursive_absolute(tmp)
	game.run.damage(99999.0, "test")
	game.run.damage(99999.0, "test")
	DirAccess.remove_absolute(tmp)
	var broken := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	broken.store_string("{truncated")
	broken.close()
	game.flow.show_title()
	var damaged: bool = game.run.over and not game.flow.continue_ready and game.flow.saved_run_cause == "unreadable"
	game.free()
	await process_frame
	_t.check("An exit after quarantine cannot revive a lost run to settle its spend",
		damaged and not FileAccess.file_exists(SAVE_PATH))
	_clean_save_dir()
	DirAccess.remove_absolute(SAVE_DIR)
