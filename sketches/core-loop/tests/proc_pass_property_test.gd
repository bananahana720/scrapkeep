extends SceneTree

const T := preload("res://tests/support/t.gd")
const Triggers := preload("res://src/build/triggers.gd")
const Build := preload("res://src/build/build.gd")
const OrbitalSatellites := preload("res://src/combat/orbital_satellites.gd")
const WIDTHS := [0, 1, 2, 12, 13, 14, 15, 16, 17, 32]
const FULL_CHAIN := [[0, 1.0], [1, 0.5], [2, 0.25], [3, 0.125]]
const ROOT_COUNTS := [1, 2, 3, 12, 13]
const MAX_ROOT_CAPS := [0, 1, 2, 12]
const CLEAR_POINTS := ["root", "queued", "inline", "nested"]
const STALE_ACTIONS := ["none", "post", "claim", "empty_claim", "inline", "orbital", "restart", "multiple", "again", "post_null"]


class ClearProbeEffects:
	extends RefCounted

	var by_kind: Dictionary = {}
	var seen: Array = []
	var stale_orbital_hits: Array = []
	var clear_on_part := ""
	var _build
	var _sat

	func _init(build_ref, sat_ref) -> void:
		_build = build_ref
		_sat = sat_ref

	func has_armed_hit() -> bool:
		return false

	func is_part_ready(_part_id: String) -> bool:
		return true

	func resolve_globals(_c: Triggers.Commitment) -> void:
		pass

	func resolve_entry(entry: Dictionary, c: Triggers.Commitment, draw: float) -> void:
		resolve_entry_ready(entry, c, draw)

	func resolve_entry_ready(entry: Dictionary, c: Triggers.Commitment, _draw: float) -> void:
		var part_id: String = entry["id"]
		seen.append([part_id, c.source])
		if part_id == clear_on_part:
			clear_on_part = ""
			_build.reset_queues()
			_run_stale_after_clear()

	func _run_stale_after_clear() -> void:
		_build.post_trigger(Triggers.Kind.ON_KILL, "stale_kill", 1.0, Vector3.ZERO)
		if _sat != null:
			var ran: bool = _sat.run_bus_proc("stale_orb", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p: float) -> void:
				stale_orbital_hits.append("body")
			)
			if ran:
				stale_orbital_hits.append("returned_true")


func _initialize() -> void:
	var t := T.new("proc_pass_property_test")
	_check_duplicate_fanout_property(t)
	_check_distinct_fanout_and_budget(t)
	_check_claim_inline_and_pagination(t)
	_check_cancellation_matrix(t)
	_check_build_and_orbital_production_paths(t)
	quit(t.verdict())


func _event(kind: int, part: String, depth: int = 0) -> Triggers.Commitment:
	return Triggers.Commitment.new(kind, "test", 1.0, Vector3.ZERO, null, 0.0, depth, part)


func _check_duplicate_fanout_property(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 93217
	var bus := Triggers.Bus.new()
	var mismatches: Array = []
	var cases := 0
	for kind in Triggers.NAMES.size():
		for width: int in WIDTHS:
			var seen: Array = []
			var resolve := func(c: Triggers.Commitment, _roll: float) -> void:
				seen.append([c.depth, c.base_proc])
				if c.depth == 0:
					for _i in width:
						bus.post(_event(kind, "same"))
				else:
					bus.post(_event(kind, "hop_%d" % c.depth))
			var budget_before := bus.budget_capped
			var dup_before := bus.duplicate_refused
			bus.post(_event(kind, "root"))
			bus.run(resolve, rng)
			var ok := not bus.leaked() and not bus.in_pass and bus.pending.is_empty() \
				and bus.last_pass_events >= 1 and bus.last_pass_events <= bus.max_events_per_pass
			if width == 0:
				ok = ok and seen == [[0, 1.0]]
			else:
				var min_len := FULL_CHAIN.size() if width <= 13 else 2
				ok = ok and seen.size() >= min_len and seen.size() <= FULL_CHAIN.size() \
					and seen == FULL_CHAIN.slice(0, seen.size())
				if seen.size() < FULL_CHAIN.size():
					ok = ok and bus.last_pass_events == bus.max_events_per_pass and bus.budget_capped > budget_before
				if width >= 2:
					ok = ok and (bus.duplicate_refused > dup_before or bus.budget_capped > budget_before)
			if not ok:
				mismatches.append([kind, width, seen, bus.last_pass_events, bus.budget_capped - budget_before, bus.duplicate_refused - dup_before])
			cases += 1
	t.eq("each trigger and fan-out ran", cases, Triggers.NAMES.size() * WIDTHS.size())
	t.eq("one named sibling, then halving depth-limited descendants", mismatches, [])
	t.eq("repeated roots each start a clean pass", bus.passes, cases)
	t.eq("depth reached without overflow", bus.max_depth_seen, Triggers.MAX_CHAIN_DEPTH)
	t.check("pass event cap never exceeded", bus.max_events_seen >= 4 and bus.max_events_seen <= Triggers.MAX_EVENTS_PER_PASS,
		"max_events_seen=%d" % bus.max_events_seen)
	t.check("depth and duplicate refusal paths ran", bus.depth_capped > 0 and bus.duplicate_refused > 0,
		"depth=%d dup=%d" % [bus.depth_capped, bus.duplicate_refused])


func _check_distinct_fanout_and_budget(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4189
	var bus := Triggers.Bus.new()
	var mismatches: Array = []
	for width: int in WIDTHS:
		var seen: Array = []
		var resolve := func(c: Triggers.Commitment, _roll: float) -> void:
			seen.append([c.part_id, c.index, c.depth, c.base_proc])
			if c.depth == 0:
				for i in width:
					bus.post(_event(Triggers.Kind.ON_HIT, "sib_%d" % i))
		bus.post(_event(Triggers.Kind.ON_HIT, "root"))
		bus.run(resolve, rng)
		var want_count := mini(1 + width, bus.max_events_per_pass)
		var ok := seen.size() == want_count and bus.last_pass_events == want_count \
			and not bus.leaked() and not bus.in_pass and bus.pending.is_empty()
		if ok:
			for idx in seen.size():
				var row: Array = seen[idx]
				var want_part := "root" if idx == 0 else "sib_%d" % (idx - 1)
				var want_depth := 0 if idx == 0 else 1
				var want_proc := 1.0 if idx == 0 else 0.5
				if row != [want_part, idx, want_depth, want_proc]:
					ok = false
					break
		if not ok:
			mismatches.append([width, seen.size(), want_count, bus.last_pass_events])
	t.eq("distinct fan-out reaches exact budget and preserves indices", mismatches, [])
	t.eq("budget reached without overflow", bus.max_events_seen, Triggers.MAX_EVENTS_PER_PASS)
	t.check("budget refusal path ran on distinct siblings", bus.budget_capped > 0, "budget_capped=%d" % bus.budget_capped)


func _check_claim_inline_and_pagination(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	# Direct claim takes priority over a queued sibling with the same (part, kind).
	var bus_claim := Triggers.Bus.new()
	var claim_seq: Array = []
	bus_claim.post(_event(Triggers.Kind.ON_HIT, "root"))
	bus_claim.run(func(c: Triggers.Commitment, _roll: float) -> void:
		claim_seq.append([c.part_id, c.index, c.depth])
		if c.depth == 0:
			bus_claim.post(_event(Triggers.Kind.ON_HIT, "A"))
			claim_seq.append(["claim", bus_claim.claim("A", Triggers.Kind.ON_HIT)])
			bus_claim.post(_event(Triggers.Kind.ON_HIT, "B"))
	, rng)
	t.eq("direct claim preempts queued sibling", claim_seq, [["root", 0, 0], ["claim", true], ["B", 2, 1]])
	t.eq("superseded queued sibling counted as duplicate", bus_claim.duplicate_refused, 1)

	# Inline call takes priority over a queued sibling with the same (part, kind).
	var bus_inline := Triggers.Bus.new()
	var inline_seq: Array = []
	bus_inline.post(_event(Triggers.Kind.ON_HIT, "root"))
	bus_inline.run(func(c: Triggers.Commitment, _roll: float) -> void:
		inline_seq.append([c.part_id, c.index, c.depth])
		if c.depth == 0:
			bus_inline.post(_event(Triggers.Kind.ON_HIT, "A"))
			var inline_ev := _event(Triggers.Kind.ON_HIT, "A")
			bus_inline.run_inline(inline_ev, func(proc: float) -> void:
				inline_seq.append(["inline", inline_ev.index, inline_ev.depth, proc])
			)
			bus_inline.post(_event(Triggers.Kind.ON_HIT, "B"))
	, rng)
	t.eq("inline proc preempts queued sibling", inline_seq, [["root", 0, 0], ["inline", 2, 1, 0.5], ["B", 3, 1]])
	t.eq("superseded queued sibling after inline counted as duplicate", bus_inline.duplicate_refused, 1)

	# Anonymous posts and distinct kinds on the same part all resolve within budget.
	var bus_anon := Triggers.Bus.new()
	var anon_seq: Array = []
	bus_anon.post(_event(Triggers.Kind.ON_HIT, "root"))
	bus_anon.run(func(c: Triggers.Commitment, _roll: float) -> void:
		anon_seq.append([c.part_id, c.kind, c.index])
		if c.depth == 0:
			bus_anon.post(_event(Triggers.Kind.ON_HIT, ""))
			bus_anon.post(_event(Triggers.Kind.ON_HIT, ""))
			bus_anon.post(_event(Triggers.Kind.ON_KILL, "root"))
	, rng)
	t.eq("anonymous siblings and distinct kinds on same part resolve", anon_seq,
		[["root", Triggers.Kind.ON_HIT, 0], ["", Triggers.Kind.ON_HIT, 1], ["", Triggers.Kind.ON_HIT, 2], ["root", Triggers.Kind.ON_KILL, 3]])
	t.eq("no false duplicate refusal on anonymous or distinct kinds", bus_anon.duplicate_refused, 0)

	# Healthy max_roots pagination preserves order and one RNG draw per root.
	var page_mismatches: Array = []
	for count: int in [1, 2, 3, 12, 13, 30]:
		for cap: int in MAX_ROOT_CAPS:
			var b := Triggers.Bus.new()
			for i in count:
				b.post(_event(Triggers.Kind.ON_HIT, "r%d" % i))
			var r := RandomNumberGenerator.new()
			r.seed = 77 + count * 17 + cap
			var twin := RandomNumberGenerator.new()
			twin.seed = r.seed
			var seen: Array = []
			var want: Array = []
			for i in count:
				want.append(["r%d" % i, twin.randf()])
			while not b.pending.is_empty():
				b.run(func(c: Triggers.Commitment, draw: float) -> void:
					seen.append([c.part_id, draw])
				, r, cap)
			if seen != want or b.leaked() or b.in_pass or not is_equal_approx(r.randf(), twin.randf()):
				page_mismatches.append([count, cap, seen.size(), want.size()])
	t.eq("healthy max_roots pagination drains every root in order", page_mismatches, [])


func _boundary_stops(count: int, max_roots: int) -> Array[int]:
	var limit := mini(count, max_roots) if max_roots > 0 else count
	var stops: Array[int] = [0]
	if limit >= 2:
		stops.append(1)
	if limit >= 3:
		stops.append(limit - 1)
	return stops


func _check_cancellation_matrix(t) -> void:
	var sat := OrbitalSatellites.new()
	var mismatches: Array = []
	var cases := 0
	for count: int in ROOT_COUNTS:
		for max_roots: int in MAX_ROOT_CAPS:
			for stop: int in _boundary_stops(count, max_roots):
				for point: String in CLEAR_POINTS:
					for action: String in STALE_ACTIONS:
						for do_reset: bool in [false, true]:
							var err := _run_clear_case(sat, count, max_roots, stop, point, action, do_reset, 5000 + cases)
							if err != "":
								mismatches.append([count, max_roots, stop, point, action, do_reset, err])
							cases += 1
	sat.free()
	t.eq("generated cancellation scenarios all ran", cases, 3040)
	t.eq("mid-pass clear and reset cancel stale callbacks and keep next root clean", mismatches, [])


func _run_clear_case(sat: OrbitalSatellites, count: int, max_roots: int, stop: int, point: String,
		action: String, do_reset: bool, seed_val: int) -> String:
	var bus := Triggers.Bus.new()
	sat.bind_bus(bus)
	for i in count:
		bus.post(_event(Triggers.Kind.ON_HIT, "r%d" % i))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var twin := RandomNumberGenerator.new()
	twin.seed = seed_val
	var ran_parts: Array = []
	var stale_results: Array = []
	var bad_callbacks: Array = []
	var trigger_cancel := func() -> void:
		if do_reset:
			bus.reset_stats()
		else:
			bus.clear()
		match action:
			"post":
				stale_results.append(bus.post(_event(Triggers.Kind.ON_HIT, "stale")))
			"post_null":
				stale_results.append(bus.post(null))
			"claim":
				stale_results.append(bus.claim("stale", Triggers.Kind.ON_HIT))
			"empty_claim":
				stale_results.append(bus.claim("", Triggers.Kind.ON_HIT))
			"inline":
				stale_results.append(bus.run_inline(_event(Triggers.Kind.ON_HIT, "stale"), func(_p: float) -> void:
					bad_callbacks.append("inline")
				))
			"orbital":
				stale_results.append(sat.run_bus_proc("stale", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p: float) -> void:
					bad_callbacks.append("orbital")
				))
			"restart":
				bus.run_one(_event(Triggers.Kind.ON_HIT, "stale"), func(_c: Triggers.Commitment, _d: float) -> void:
					bad_callbacks.append("run_one")
				, rng)
				bus.run(func(_c: Triggers.Commitment, _d: float) -> void:
					bad_callbacks.append("run")
				, rng)
			"multiple":
				for k in count + 1:
					stale_results.append(bus.post(_event(Triggers.Kind.ON_HIT, "new%d" % k)))
			"again":
				bus.clear()
	var callback := func(c: Triggers.Commitment, _draw: float) -> void:
		ran_parts.append(c.part_id)
		if c.part_id == "r%d" % stop:
			match point:
				"root":
					trigger_cancel.call()
				"queued":
					bus.post(_event(Triggers.Kind.ON_HIT, "child"))
					bus.post(_event(Triggers.Kind.ON_HIT, "tail"))
				"inline":
					bus.post(_event(Triggers.Kind.ON_HIT, "tail"))
					bus.run_inline(_event(Triggers.Kind.ON_HIT, "orbit"), func(_p: float) -> void:
						trigger_cancel.call()
					)
					stale_results.append(bus.post(_event(Triggers.Kind.ON_HIT, "after_inline")))
				"nested":
					bus.post(_event(Triggers.Kind.ON_HIT, "tail"))
					bus.run_inline(_event(Triggers.Kind.ON_HIT, "orbit"), func(_p: float) -> void:
						bus.run_inline(_event(Triggers.Kind.ON_HIT, "orbit2"), func(_p2: float) -> void:
							trigger_cancel.call()
						)
						stale_results.append(bus.claim("after_nested", Triggers.Kind.ON_HIT))
					)
					stale_results.append(sat.run_bus_proc("after_outer", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p: float) -> void:
						bad_callbacks.append("after_outer")
					))
		elif c.part_id == "child":
			trigger_cancel.call()
	bus.run(callback, rng, max_roots)

	var want_parts: Array = []
	for i in stop + 1:
		want_parts.append("r%d" % i)
	if point == "queued":
		want_parts.append("child")
	if ran_parts != want_parts:
		return "ran=%s want=%s" % [ran_parts, want_parts]
	if not bad_callbacks.is_empty():
		return "bad_callbacks=%s" % [bad_callbacks]
	for res in stale_results:
		if bool(res):
			return "stale_results=%s" % [stale_results]
	if bus.in_pass or bus.leaked() or not bus.pending.is_empty():
		return "post_state in_pass=%s leaked=%s pending=%d" % [bus.in_pass, bus.leaked(), bus.pending.size()]
	if bus.last_pass_events != 0:
		return "last_pass_events=%d" % bus.last_pass_events
	var want_passes := 0 if do_reset else stop + 1
	if bus.passes != want_passes:
		return "passes=%d want=%d" % [bus.passes, want_passes]
	if do_reset and (not bus.fired.is_empty() or bus.refused != 0 or bus.max_events_seen != 0 or bus.max_depth_seen != 0):
		return "reset_stats leaked counters"
	for _i in stop + 1:
		twin.randf()

	# Clean next root reusing a previously claimed (part_id, kind) must run with 1 draw and 1 event.
	if not bus.post(_event(Triggers.Kind.ON_HIT, "r0")):
		return "fresh post rejected"
	var fresh_seen: Array = []
	var fresh_draw := twin.randf()
	bus.run(func(c: Triggers.Commitment, draw: float) -> void:
		fresh_seen.append([c.part_id, c.index, c.depth, c.base_proc, draw])
	, rng)
	if fresh_seen.size() != 1:
		return "fresh_seen=%s" % [fresh_seen]
	var row: Array = fresh_seen[0]
	if row[0] != "r0" or row[1] != 0 or row[2] != 0 or not is_equal_approx(float(row[3]), 1.0) or not is_equal_approx(float(row[4]), fresh_draw):
		return "fresh_row=%s want_draw=%s" % [row, fresh_draw]
	if bus.in_pass or bus.leaked() or not bus.pending.is_empty() or bus.last_pass_events != 1:
		return "fresh post_state leaked"
	if not is_equal_approx(rng.randf(), twin.randf()):
		return "rng stream drifted"
	return ""


func _check_build_and_orbital_production_paths(t) -> void:
	var sat := OrbitalSatellites.new()

	# 1. Production Build.post_trigger -> bus.run(build.resolve_commitment) -> build.reset_queues()
	# during the first of two roots: second entry in resolve_commitment cannot claim, stale post_trigger
	# and stale OrbitalSatellites.run_bus_proc cannot start independent roots, and the second root drops.
	var build := Build.new()
	build.bus = Triggers.Bus.new()
	build.loot_rng.seed = 6101
	sat.bind_bus(build.bus)
	var probe := ClearProbeEffects.new(build, sat)
	probe.by_kind = {
		Triggers.Kind.ON_HIT: [
			{"id": "first_part", "has_every_cd": false},
			{"id": "second_part", "has_every_cd": false},
		],
		Triggers.Kind.ON_KILL: [
			{"id": "kill_part", "has_every_cd": false},
		],
	}
	probe.clear_on_part = "first_part"
	build.effects = probe
	build.post_trigger(Triggers.Kind.ON_HIT, "ram", 1.0, Vector3.ZERO)
	build.post_trigger(Triggers.Kind.ON_HIT, "slam", 1.0, Vector3.ZERO)
	t.eq("Build.post_trigger queued two independent roots", build.bus.pending.size(), 2)
	build.bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("Build.resolve_commitment stops claiming siblings after reset_queues", probe.seen, [["first_part", "ram"]])
	t.eq("stale OrbitalSatellites.run_bus_proc refused after Build.reset_queues", probe.stale_orbital_hits, [])
	t.check("Build bus clean after mid-pass reset_queues",
		not build.bus.in_pass and not build.bus.leaked() and build.bus.pending.is_empty() and build.bus.last_pass_events == 0)

	# Next fresh root through Build.post_trigger runs both parts cleanly on a new pass.
	probe.seen.clear()
	build.post_trigger(Triggers.Kind.ON_HIT, "fresh", 1.0, Vector3.ZERO)
	build.bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("next Build root resolves cleanly after cancellation", probe.seen, [["first_part", "fresh"], ["second_part", "fresh"]])
	t.check("Build bus clean after fresh pass", not build.bus.in_pass and not build.bus.leaked() and build.bus.pending.is_empty())

	# Damage reactions claim all eligible parts before resolving the first one.
	probe.seen.clear()
	probe.stale_orbital_hits.clear()
	probe.by_kind = {
		Triggers.Kind.ON_DAMAGE_TAKEN: [
			{"id": "dmg_first", "has_every_cd": false},
			{"id": "dmg_second", "has_every_cd": false},
		],
		Triggers.Kind.ON_KILL: [
			{"id": "kill_part", "has_every_cd": false},
		],
	}
	probe.clear_on_part = "dmg_first"
	build.post_trigger(Triggers.Kind.ON_DAMAGE_TAKEN, "hit_a", 1.0, Vector3.ZERO)
	build.post_trigger(Triggers.Kind.ON_DAMAGE_TAKEN, "hit_b", 1.0, Vector3.ZERO)
	build.bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("ON_DAMAGE_TAKEN cancels claimed siblings and later hits", probe.seen, [["dmg_first", "hit_a"]])
	t.eq("orbital posted during ON_DAMAGE_TAKEN cancellation refused", probe.stale_orbital_hits, [])
	t.check("ON_DAMAGE_TAKEN leaves bus empty and unleaked",
		not build.bus.in_pass and not build.bus.leaked() and build.bus.pending.is_empty())
	probe.seen.clear()
	build.post_trigger(Triggers.Kind.ON_DAMAGE_TAKEN, "hit_fresh", 1.0, Vector3.ZERO)
	build.bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("next ON_DAMAGE_TAKEN root resolves cleanly after cancellation",
		probe.seen, [["dmg_first", "hit_fresh"], ["dmg_second", "hit_fresh"]])

	# 3. Production OrbitalSatellites.run_bus_proc nested inline cancellation during first of two roots.
	var orb_bus := Triggers.Bus.new()
	sat.bind_bus(orb_bus)
	var orb_rng := RandomNumberGenerator.new()
	orb_rng.seed = 6102
	var orb_trace: Array = []
	orb_bus.post(_event(Triggers.Kind.ON_HIT, "root_a"))
	orb_bus.post(_event(Triggers.Kind.ON_HIT, "root_b"))
	orb_bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		orb_trace.append(c.part_id)
		if c.part_id == "root_a":
			orb_bus.post(_event(Triggers.Kind.ON_HIT, "queued_tail"))
			sat.run_bus_proc("orb_outer", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(p1: float) -> void:
				orb_trace.append(["outer", p1])
				sat.run_bus_proc("orb_inner", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(p2: float) -> void:
					orb_trace.append(["inner", p2])
					orb_bus.clear()
					if sat.run_bus_proc("orb_stale_in", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p3: float) -> void:
						orb_trace.append("bad_in")
					):
						orb_trace.append("bad_in_ret")
				)
				if sat.run_bus_proc("orb_stale_out", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p4: float) -> void:
					orb_trace.append("bad_out")
				):
					orb_trace.append("bad_out_ret")
			)
	, orb_rng)
	t.eq("nested OrbitalSatellites cancellation drops queued tail, stale orbitals, and second root",
		orb_trace, ["root_a", ["outer", 0.5], ["inner", 0.25]])
	t.check("orbital bus clean after nested inline clear",
		not orb_bus.in_pass and not orb_bus.leaked() and orb_bus.pending.is_empty())

	# 4. Standalone root OrbitalSatellites.run_bus_proc clearing unrelated pending roots.
	orb_bus.post(_event(Triggers.Kind.ON_HIT, "pending_a"))
	orb_bus.post(_event(Triggers.Kind.ON_HIT, "pending_b"))
	var root_orb_stale: Array = []
	var root_orb_ran := sat.run_bus_proc("orb_root", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p: float) -> void:
		orb_bus.clear()
		if orb_bus.post(_event(Triggers.Kind.ON_HIT, "stale_from_orb")):
			root_orb_stale.append("post")
		if sat.run_bus_proc("orb_nested_stale", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p2: float) -> void:
			root_orb_stale.append("nested_body")
		):
			root_orb_stale.append("nested_ret")
	)
	t.eq("standalone orbital root ran before clearing", root_orb_ran, true)
	t.eq("standalone orbital clear blocks stale post and nested orbital", root_orb_stale, [])
	t.check("standalone orbital clear wipes pending roots without leak",
		not orb_bus.in_pass and not orb_bus.leaked() and orb_bus.pending.is_empty())
	var next_orb_proc: Array = []
	var next_orb_ok := sat.run_bus_proc("orb_root", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(p: float) -> void:
		next_orb_proc.append(p)
	)
	t.check("fresh orbital root succeeds immediately after clear", next_orb_ok and next_orb_proc == [1.0] and not orb_bus.leaked())

	build.effects = null
	build.free()
	sat.free()
