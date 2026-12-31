extends SceneTree

const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("run_state_reset_contract_test")


func _initialize() -> void:
	var events := GameEvents.new()
	var run := RunState.new(events, 1337)
	var sable := ClassDef.by_id("pylon_engineer")
	var rivet := ClassDef.by_id("runner_gunner")

	run.begin(sable)
	run.enter_stage(1)
	run.stage = 3
	run.world = 2
	run.hp = 12.0
	run.scrap = 150
	run.mass = 240.0
	run.bonus_cores = 2
	run.carried_core = 1
	run.core_seat = "left"
	run.arrived_core = 1
	run.brew = 2
	run.brew_stage = 2
	run.cogs = 9
	run.cleared = true
	run.pick_opened = true
	run.landed = true
	run.consumable_slots = RunState.CONSUMABLE_SLOTS_MAX
	run.grant_consumable_grace(4.0)
	run.escape_window_left = 1.5
	run.death_save_spent = true
	run.sails_out = true
	run.parts.append("spring_hull")
	run.panels.append("hull")
	run.consumables.append("patch")
	run.relics["slot"] = "test_relic"
	run.kills = 17
	run.events_won.append("ev1")
	run.run_time = 42.5
	run.stage_time = 11.0
	run.win_back.took(30.0)
	run.retries = 2
	run.over = true
	run.anomalies.append({"kind": "drift"})
	run.companion = {"id": "bot"}
	run.companion_salvage["a"] = 1
	run.consumable_state["b"] = 1
	run.scrap_ingots["1"] = 3
	run.loop_tally["k"] = 2
	run.pocket_draw_cache["1"] = ["x"]
	run.trade_memory["seen"].append({"stage": 1})
	run.trade_contracts = {"stage": 3, "overtime_signed": true, "overtime_settled": false, "auction_spent": true, "auctions_won": 1}
	run.settled.append("s1")
	run.retries_spent[1] = 2
	run.extra["next_run_modifier"] = "overtime"
	run.extra["overrides"] = ["hull_half"]
	run.set_meta("w50_trade_contracts", ["c1"])
	run.tree_picks.append("n1")
	run.tree_allowed = 3
	run.tree_late_skipped = true
	run.class_rewarded = 4
	run.lab_run_tier(2)
	run.event_core_grants = 3
	run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(4.0, 5.0, 6.0), 1.2)
	events.enemy_killed.emit("grunt", Vector3.ZERO, 1)
	events.warden_engaged.emit(1)
	events.stage_cleared.emit(1)
	events.player_died.emit()

	run.begin(rivet)
	_t.eq("class_id switches to new run pilot", run.class_id(), rivet.id)
	_t.eq("stage resets to 1", run.stage, 1)
	_t.eq("world resets to 0", run.world, 0)
	_t.near("hp resets to max_hp", run.hp, run.max_hp)
	_t.eq("scrap resets to 0", run.scrap, 0)
	_t.near("mass resets to 0.0", run.mass, 0.0)
	_t.eq("bonus_cores resets to 0", run.bonus_cores, 0)
	_t.eq("carried_core resets to 0", run.carried_core, 0)
	_t.eq("core_seat resets to empty", run.core_seat, "")
	_t.eq("arrived_core resets to 0", run.arrived_core, 0)
	_t.eq("brew resets to 0", run.brew, 0)
	_t.eq("brew_stage resets to 0", run.brew_stage, 0)
	_t.eq("cogs resets to 0", run.cogs, 0)
	_t.check("cleared resets to false", not run.cleared)
	_t.check("pick_opened resets to false", not run.pick_opened)
	_t.check("landed resets to false", not run.landed)
	_t.eq("consumable_slots resets to default", run.consumable_slots, RunState.CONSUMABLE_SLOTS_DEFAULT)
	_t.near("consumable_grace_left resets to 0.0", run.consumable_grace_left, 0.0)
	_t.near("escape_window_left resets to 0.0", run.escape_window_left, 0.0)
	_t.check("death_save_spent resets to false", not run.death_save_spent)
	_t.check("sails_out resets to false", not run.sails_out)
	_t.check("parts resets empty", run.parts.is_empty())
	_t.check("panels resets empty", run.panels.is_empty())
	_t.check("consumables resets empty", run.consumables.is_empty())
	_t.check("relics resets empty", run.relics.is_empty())
	_t.eq("kills resets to 0", run.kills, 0)
	_t.check("events_won resets empty", run.events_won.is_empty())
	_t.near("run_time resets to 0.0", run.run_time, 0.0)
	_t.near("stage_time resets to 0.0", run.stage_time, 0.0)
	_t.near("nothing is left to win back", run.win_back.loose, 0.0)
	_t.eq("retries resets to 0", run.retries, 0)
	_t.check("over resets to false", not run.over)
	_t.check("anomalies resets empty", run.anomalies.is_empty())
	_t.check("companion resets empty", run.companion.is_empty())
	_t.check("companion_salvage resets empty", run.companion_salvage.is_empty())
	_t.check("consumable_state resets empty", run.consumable_state.is_empty())
	_t.check("scrap_ingots resets empty", run.scrap_ingots.is_empty())
	_t.check("loop_tally resets empty", run.loop_tally.is_empty())
	_t.check("pocket_draw_cache resets empty", run.pocket_draw_cache.is_empty())
	_t.eq("trade_memory resets fresh", run.trade_memory, TradePockets.memory())
	_t.check("trade_contracts resets empty", run.trade_contracts.is_empty())
	_t.check("settled resets empty", run.settled.is_empty())
	_t.check("retries_spent resets empty", run.retries_spent.is_empty())
	_t.check("extra resets empty", run.extra.is_empty())
	_t.check("active_overrides resets empty", run.active_overrides().is_empty())
	_t.check("w50_trade_contracts meta cleared", not run.has_meta("w50_trade_contracts"))
	_t.check("tree_picks resets empty", run.tree_picks.is_empty())
	_t.eq("tree_allowed resets to 0", run.tree_allowed, 0)
	_t.check("tree_late_skipped resets to false", not run.tree_late_skipped)
	_t.eq("class_rewarded resets to 1", run.class_rewarded, 1)
	_t.eq("run_tier resets to 0", run.selected_run_tier(), 0)
	_t.eq("event_core_grants resets to 0", run.event_core_grants, 0)
	_t.check("snapshot cleared", not run.has_snapshot())
	_t.check("stage_starts cleared", not run.has_stage_start(1) and not run.has_stage_start(3))
	var tallies := run.tallies()
	for key in tallies:
		_t.near("tally %s resets to 0" % key, float(tallies[key]), 0.0)

	run.extra["next_run_modifier"] = "crew_short"
	run.lab_run_tier(1)
	run.begin(sable)
	_t.check("consecutive run clears next_run_modifier", not run.extra.has("next_run_modifier"))
	_t.eq("consecutive run resets run_tier", run.selected_run_tier(), 0)
	_t.eq("consecutive run switches pilot", run.class_id(), sable.id)

	events.free()
	quit(_t.verdict())
