extends SceneTree

const Board := preload("res://src/core/shift_board.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Profile := preload("res://src/core/profile.gd")
const Run := preload("res://src/core/run_state.gd")
const Shifts := preload("res://src/core/shift_variants.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("shift_contracts_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Shifts.clear_force()
	var file := "user://next-shift-%d.json" % OS.get_process_id()
	_check_dispatch(file)
	for path in [file, file + ".prev"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	Shifts.clear_force()
	await _check_pay()
	Shifts.clear_force()
	quit(_t.verdict())


func _fresh(profile, bot := false) -> Run:
	var run := Run.new()
	run.run_seed_override = 1900
	run.begin(ClassDef.by_id("pylon_engineer"))
	run.enter_stage(1)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	Shifts.attach_run(run, profile, Shifts.consume_debuts(profile, bot), bot)
	return run


func _check_dispatch(file: String) -> void:
	var profile := Profile.new(file)
	_t.check("A new profile can save", profile.load_profile())
	profile.camp_set(Board.NEXT_CONTRACT, {"invalid": 1})
	_t.eq("Malformed old Camp notes never grant a contract", Board.next_contract(profile), {})
	profile.camp_set(Board.NEXT_CONTRACT, "")
	var current := _fresh(profile)
	_t.check("The opening contract is available", Board.sign_contract("overtime_rush", profile).ok)
	_t.eq("Signing cannot change a run in progress", Shifts.active(current), [])
	_t.eq("Signing leaves the test and command line override alone", Shifts.forced(), null)
	_t.check("A locked storm cannot replace a signed order", not Board.sign_contract("monsoon_haul", profile).ok)
	_t.check("An invalid id is harmless", not Board.sign_contract("missing", profile).ok)
	Shifts.clear_force()
	var reloaded := Profile.new(file)
	_t.check("Reloading Camp works", reloaded.load_profile())
	_t.eq("Camp remembers one next shift", Board.next_contract(reloaded).get("id"), "overtime_rush")
	_t.eq("Another profile never inherits the signature", Shifts.active(_fresh(Profile.new())), [])
	_t.eq("Bots cannot consume player contracts", Shifts.active(_fresh(reloaded, true)), [])
	Shifts.force([Shifts.CREW_SHORT])
	_t.eq("A scripted run can still force a different shift", Shifts.active(_fresh(reloaded)), [Shifts.CREW_SHORT])
	Shifts.clear_force()
	reloaded.earn("warden_broken", 1.0)
	var run := _fresh(reloaded)
	_t.eq("The signed shift and another unlocked debut share the first run, which is the first time of both",
		[Shifts.active(run), Shifts.debut_needed(Shifts.OVERTIME, reloaded)], [[Shifts.OVERTIME, Shifts.DAM_NIGHT_SHIFT], false])
	_t.eq("The fresh run collected the signature", Board.next_contract(reloaded), {})
	_t.check("Saving a departure works", reloaded.save())
	var after := Profile.new(file)
	_t.check("Camp stays unsigned after relaunch", after.load_profile() and Board.next_contract(after).is_empty())
	_t.check("Signed Wardens wake in the outer ring", Shifts.wakes_warden(run, 40.0, 78.0))
	_t.check("The first cleared lock pays one panel", Shifts.claim_overtime_panel(run) != "")
	_t.eq("A repeated kill signal costs no second payment", Shifts.claim_overtime_panel(run), "")
	var resume := Run.new()
	var doc = JSON.parse_string(JSON.stringify(run.to_entrance_doc()))
	_t.check("A signed run survives a JSON round trip", resume.from_entrance_doc(doc))
	_t.eq("Continuing keeps the receipt for the cleared lock", Shifts.claim_overtime_panel(resume), "")
	resume.enter_stage(2)
	var panel := Shifts.claim_overtime_panel(resume)
	_t.check("A second cleared lock has its own payment", panel != "")
	Shifts.on_stage_retry(resume)
	_t.eq("Retry replays exactly the rolled panel", Shifts.claim_overtime_panel(resume), panel)
	_t.eq("The retry also pays once", Shifts.claim_overtime_panel(resume), "")
	_t.check("The next fresh run does not inherit a signature", not Shifts.has(_fresh(reloaded), Shifts.OVERTIME))
	Shifts.force([Shifts.OVERTIME])
	var regular := _fresh(reloaded)
	_t.check("Ordinary overtime still pays its one panel", Shifts.claim_overtime_panel(regular) != "")
	regular.enter_stage(2)
	_t.eq("Unsigned overtime does not get paid per lock", Shifts.claim_overtime_panel(regular), "")
	Shifts.clear_force()
	profile.earn("waking_stilled", 2.0)
	Board.sign_contract("overtime_rush", profile)
	Board.sign_contract("monsoon_haul", profile)
	_t.eq("Signing again replaces the previous shift", Board.next_contract(profile).get("id"), "monsoon_haul")
	_t.check("The player can tear up the order", Board.withdraw_contract(profile))
	var cancelled := Profile.new(file)
	_t.check("Withdrawing also survives a reload", cancelled.load_profile() and Board.next_contract(cancelled).is_empty())


func _check_pay() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.bot_driven = false
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.ctx.profile.earn("highdraft_reached", 1.0)
	_t.check("Camp can sign Highdraft Eclipse", game.sign_shift_contract("highdraft_eclipse").ok)
	_t.check("A signed run launches", game.flow.launch_from_title(ClassDef.by_id("pylon_engineer")))
	game.flow.take_start_pick(0)
	for frame in 6:
		await physics_frame
	_t.check("Eclipse is live after the real launch", Shifts.has(game.run, Shifts.HIGHDRAFT_ECLIPSE))
	await _collect(game, 1, 3)
	await _collect(game, 5, 6)
	await _collect(game, 6, 6)
	var before: int = game.run.scrap
	game.run.add_scrap(5, game.player.shown_position())
	_t.eq("Direct rewards and refunds stay at face value", game.run.scrap - before, 5)
	game.flow.new_run()
	game.flow.take_start_pick(0)
	Shifts.force([Shifts.HIGHDRAFT_ECLIPSE])
	await _collect(game, 5, 3)
	game.free()
	await process_frame


func _collect(game, stage: int, expect: int) -> void:
	game.run.enter_stage(stage)
	game.build.scrap.clear()
	var start: int = game.run.scrap
	var at: Vector3 = game.player.shown_position()
	var rng := RandomNumberGenerator.new()
	rng.seed = 405
	game.build.scrap.drop_line(at - Vector3.UP * 1.2, Vector3.FORWARD, 0.0, 3, rng)
	for i in 5:
		await physics_frame
	_t.eq("Three loose pieces pay %d in stage %d" % [expect, stage], game.run.scrap - start, expect)
