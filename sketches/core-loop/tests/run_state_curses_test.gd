extends SceneTree

const RunState := preload("res://src/core/run_state.gd")
const Build := preload("res://src/build/build.gd")
const BuildSheet := preload("res://src/build/build_sheet.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const T := preload("res://tests/support/t.gd")


func _make_run(seed_val := 101) -> RunState:
	var run := RunState.new()
	run.run_seed_override = seed_val
	run.begin(null)
	return run


func _initialize() -> void:
	var t := T.new("run_state_curses_test")

	# 1. Fresh state starts uncursed.
	var run := _make_run(77)
	t.check("fresh run starts uncursed", not run.cursed() and run.curse_stacks() == 0 and run.curse_ids().is_empty(), str(run.curses))
	t.near("fresh run has zero curse bonuses", run.curse_damage_bonus() + run.curse_payout_bonus(), 0.0, 0.0001)

	# 2. Add, stack, clamp, query, remove, clear curses and emit signals.
	var signal_events: Array = []
	run.curses_changed.connect(func(total: int, cid: String): signal_events.append([total, cid]))
	var s1 := run.add_curse("ember_mark", 2, "blood_shrine", 2)
	var s2 := run.add_curse("ember_mark", 3, "blood_shrine", 1)
	var s3 := run.record_blood_shrine_curse(2)
	t.eq("add_curse accumulates stacks", s1, 2)
	t.eq("add_curse stacks further and keeps max tier", s2, 5)
	t.eq("record_blood_shrine_curse adds blood_shrine_pact", s3, 1)
	t.check("cursed() is true with explicit stacks", run.cursed(), str(run.curses))
	t.eq("total curse_stacks sums all entries", run.curse_stacks(), 6)
	t.eq("curse_source_stacks filters blood_shrine", run.curse_source_stacks("blood_shrine"), 6)
	t.eq("curse_ids sorted cleanly", run.curse_ids(), ["blood_shrine_pact", "ember_mark"])
	t.eq("curses_changed emitted for each change", signal_events.size(), 3)

	var invalid_add := run.add_curse("", 2, "custom", 1)
	var zero_add := run.add_curse("ignored", 0, "custom", 1)
	t.check("invalid or non-positive add_curse is ignored", invalid_add == 0 and zero_add == 0 and run.curse_stacks() == 6, str(run.curses))

	var rem := run.remove_curse("ember_mark", 2)
	t.eq("remove_curse decrements stacks", rem, 3)
	t.eq("remove_curse updates total", run.curse_stacks(), 4)
	run.add_curse("cap_test", 999, "custom", 1)
	t.eq("curse stacks clamp to CURSE_STACK_MAX", run.curse_stacks("cap_test"), RunState.CURSE_STACK_MAX)
	run.remove_curse("cap_test", 0)
	t.eq("remove_curse with <=0 erases entry", run.curse_stacks("cap_test"), 0)

	# 3. Burden & Load Dividend synergy interaction.
	run.clear_curses()
	t.check("clear_curses resets cursed()", not run.cursed() and run.curse_stacks() == 0, str(run.curses))
	run.add_curse("blood_shrine_pact", 2, "blood_shrine", 2)
	var base_dmg := run.curse_damage_bonus()
	var base_pay := run.curse_payout_bonus()
	t.check("curses alone grant positive damage and payout bonuses", base_dmg > 0.0 and base_pay > 0.0, "%.3f / %.3f" % [base_dmg, base_pay])

	run.parts.assign(["cracked_plating", "thin_pickings"])
	t.eq("burden_count detects HOTWIRED burdens", run.burden_count(), 2)
	var with_burdens_dmg := run.curse_damage_bonus()
	t.check("burdens scale curse damage bonus upward", with_burdens_dmg > base_dmg, "%.3f vs %.3f" % [with_burdens_dmg, base_dmg])

	run.parts.assign(["cracked_plating", "thin_pickings", "load_dividend"])
	var with_dividend_dmg := run.curse_damage_bonus()
	var with_dividend_pay := run.curse_payout_bonus()
	t.check("load_dividend boosts curse damage and payout bonuses", with_dividend_dmg >= with_burdens_dmg and with_dividend_pay > base_pay,
		"dmg %.3f->%.3f pay %.3f->%.3f" % [with_burdens_dmg, with_dividend_dmg, base_pay, with_dividend_pay])
	var summary := run.curse_summary()
	t.check("curse_summary exposes full synergy breakdown",
		bool(summary["cursed"]) and bool(summary["has_dividend"]) and int(summary["burdens"]) == 2 and int(summary["blood_shrine_stacks"]) == 2,
		str(summary))

	# 4. TradePockets integration and deduplication.
	var trade_run := _make_run(88)
	var curse_offer := {"stage": 2, "interior_id": "curse_counter", "family": "risk", "curse": true, "tier": 2}
	TradePockets.see(trade_run.trade_memory, curse_offer)
	TradePockets.decide(trade_run.trade_memory, curse_offer, true)
	t.check("trade_memory accepted curse sets cursed() and stacks", trade_run.cursed() and trade_run.curse_stacks() == 2,
		"stacks=%d" % trade_run.curse_stacks())
	trade_run.add_curse("trade_stage_2", 2, "trade_pocket", 2)
	t.eq("explicit trade_stage_N key deduplicates trade_memory offer", trade_run.curse_stacks(), 2)
	t.check("active_curses includes trade_stage_2", "trade_stage_2" in trade_run.active_curses(), str(trade_run.active_curses()))
	trade_run.sync_curses()
	t.eq("sync_curses keeps stack count deduplicated", trade_run.curse_stacks(), 2)
	var _first := t.check("lift_curse takes one stack", trade_run.lift_curse() and trade_run.curse_stacks() == 1, str(trade_run.curses))
	var _last := t.check("and the last one", trade_run.lift_curse() and trade_run.curse_stacks() == 0, str(trade_run.curses))
	trade_run.sync_curses()
	var _stays := t.check("a lifted curse does not come back out of the trade's book",
		not trade_run.cursed() and trade_run.active_curses().is_empty() and not trade_run.lift_curse(), str(trade_run.trade_memory))

	# Build.damage_mult & sync_curses wire RunState curse_damage_bonus into Tuning weapon_damage.
	var cursed_run := _make_run(303)
	var b := Build.new()
	var tuning := Tuning.new()
	b.ctx = {"run": cursed_run, "tuning": tuning}
	b.sheet = BuildSheet.from_parts([])
	b.sync_curses()
	t.near("uncursed Build.damage_mult == 1.0", b.damage_mult(), 1.0, 0.0001)
	cursed_run.add_curse("ember_mark", 3, "blood_shrine", 2)
	b.sync_curses()
	var want_mult := 1.0 + cursed_run.curse_damage_bonus()
	t.near("cursed Build.damage_mult matches RunState.curse_damage_bonus", b.damage_mult(), want_mult, 0.0001)
	t.near("Build.sync_curses scales Tuning weapon_damage", tuning.mod("weapon_damage"), want_mult, 0.0001)
	b.free()

	# 5. Snapshot / restore preserves pre-stage curses and discards transient ones.
	run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3.ZERO, 0.5)
	run.add_curse("transient_hex", 3, "custom", 1)
	t.eq("transient curse added after snapshot", run.curse_stacks(), 5)
	run.restore()
	t.eq("restore reverts curses to snapshot state", run.curse_stacks(), 2)
	t.eq("transient curse cleared on restore", run.curse_stacks("transient_hex"), 0)

	# 6. Entrance doc serialization & legacy backwards compatibility.
	var clean_run := _make_run(99)
	clean_run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var clean_doc := clean_run.to_entrance_doc()
	t.check("empty curses omitted from entrance doc", not clean_doc.has("curses"), str(clean_doc.keys()))
	t.eq("clean entrance doc validates", RunState.validate_entrance_doc(clean_doc), "")

	var legacy_doc := clean_doc.duplicate(true)
	legacy_doc.erase("curses")
	var loaded_legacy := RunState.new()
	t.check("legacy entrance doc without curses loads cleanly", loaded_legacy.from_entrance_doc(legacy_doc) and not loaded_legacy.cursed(),
		RunState.validate_entrance_doc(legacy_doc))

	var saved_doc := run.to_entrance_doc()
	t.check("active curses serialize into entrance doc", saved_doc.has("curses"), str(saved_doc.keys()))
	t.eq("saved entrance doc with curses validates", RunState.validate_entrance_doc(saved_doc), "")
	var loaded_cursed := RunState.new()
	t.check("from_entrance_doc restores curses", loaded_cursed.from_entrance_doc(saved_doc) and loaded_cursed.curse_stacks() == 2,
		"restored=%d" % loaded_cursed.curse_stacks())

	# Invalid curse docs rejected cleanly.
	var bad_neg := saved_doc.duplicate(true)
	bad_neg["curses"] = {"bad": {"stacks": -1, "source": "custom", "tier": 1}}
	t.check("validator rejects negative curse stacks", RunState.validate_entrance_doc(bad_neg) != "", RunState.validate_entrance_doc(bad_neg))

	var bad_key := saved_doc.duplicate(true)
	bad_key["curses"] = {"": 2}
	t.check("validator rejects empty curse key", RunState.validate_entrance_doc(bad_key) != "", RunState.validate_entrance_doc(bad_key))

	# 7. Tick-rate determinism (60 / 90 / 120 Hz) with curses active.
	var totals_by_hz: Array = []
	for hz in [60, 90, 120]:
		var r := _make_run(555)
		r.add_curse("ember_mark", 3, "blood_shrine", 2)
		var dt := 1.0 / float(hz)
		for _i in hz:
			r.advance(dt)
		totals_by_hz.append([r.run_time, r.curse_damage_bonus()])
	t.near("60/90/120 Hz run_time matches", float(totals_by_hz[0][0]), float(totals_by_hz[2][0]), 0.001)
	t.near("60/90/120 Hz curse bonus deterministic", float(totals_by_hz[0][1]), float(totals_by_hz[2][1]), 0.0001)

	# 8. begin() resets curse state for warm --shuffle isolation.
	run.begin(null)
	t.check("begin() resets curses cleanly", not run.cursed() and run.curse_stacks() == 0, str(run.curses))

	quit(t.verdict())
