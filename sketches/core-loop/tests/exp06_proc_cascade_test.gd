## EXP-06 (C3) + C4 + Graduation verification test.
## Prototypes A/B chain depth (2 vs 3) during 20-enemy chain detonation, plants an
## infinite-loop proc cycle to prove bounded cascade guarantees, checks graduated
## src/build/*.gd + 14 .tres parts, and validates unified ElementField slag/wind +
## status_marks query contract across clean resets.
extends SceneTree

const T := preload("res://tests/support/t.gd")
const Triggers := preload("res://src/build/triggers.gd")
const PartResource := preload("res://src/build/part_resource.gd")
const Parts := preload("res://src/build/parts.gd")
const ElementField := preload("res://src/build/element_field.gd")
const Elements := preload("res://src/build/elements.gd")
const EnvTags := preload("res://src/build/env_tags.gd")
const JuryRigSynergies := preload("res://src/build/jury_rig_synergies.gd")
const LiveRunBridge := preload("res://src/build/live_run_bridge.gd")
const CinderHeat := preload("res://src/world/cinder_heat.gd")
const DustSquall := preload("res://src/world/dust_squall.gd")
const OrbitalSatellites := preload("res://src/combat/orbital_satellites.gd")

var _t := T.new("exp06_proc_cascade_test")


func _initialize() -> void:
	_run()
	quit(_t.verdict())


func _run() -> void:
	_test_bus_constants_and_decay()
	_test_ab_20_enemy_detonation()
	_test_planted_infinite_loop_fault()
	_test_duplicate_part_trigger_guard_and_budget()
	_test_graduation_and_tres()
	_test_orbital_and_jury_rig_bounds()
	_test_c4_unified_chemistry_and_reset()


func _test_bus_constants_and_decay() -> void:
	_t.check("MAX_CHAIN_DEPTH == 3", Triggers.MAX_CHAIN_DEPTH == 3, "got %d" % Triggers.MAX_CHAIN_DEPTH)
	_t.check("MAX_EVENTS_PER_PASS == 16", Triggers.MAX_EVENTS_PER_PASS == 16, "got %d" % Triggers.MAX_EVENTS_PER_PASS)
	_t.near("strike_proc synergy == 0.5", Triggers.strike_proc("synergy"), 0.5)
	_t.near("strike_proc fusion == 0.5", Triggers.strike_proc("fusion"), 0.5)
	_t.near("proc_decay(0) == 1.0", Triggers.Commitment.proc_decay(0), 1.0)
	_t.near("proc_decay(1) == 0.5", Triggers.Commitment.proc_decay(1), 0.5)
	_t.near("proc_decay(2) == 0.25", Triggers.Commitment.proc_decay(2), 0.25)
	_t.near("proc_decay(3) == 0.125", Triggers.Commitment.proc_decay(3), 0.125)
	_t.check("ON_ELEMENT_REACT distinct", Triggers.Kind.ON_ELEMENT_REACT >= 12)
	_t.check("ON_FUSION distinct", Triggers.Kind.ON_FUSION > Triggers.Kind.ON_ELEMENT_REACT)
	_t.check("ON_GRAPPLE_RELEASE distinct", Triggers.Kind.ON_GRAPPLE_RELEASE > Triggers.Kind.ON_FUSION)


func _run_20_enemy_cascade(max_depth: int, burst_per_depth: int = 3) -> Dictionary:
	var bus := Triggers.Bus.new()
	bus.max_chain_depth = max_depth
	bus.max_events_per_pass = Triggers.MAX_EVENTS_PER_PASS
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	var stats := {"total_events": 0, "damage_total": 0.0}
	var procs_by_depth: Dictionary = {}
	var depths_hit: Dictionary = {}

	# Single root detonation cascades across enemies and triggers up to max_depth within one pass.
	bus.post(Triggers.Commitment.new(
		Triggers.Kind.ON_KILL,
		"chain",
		1.0,
		Vector3.ZERO,
		null,
		1.0,
		0,
		"kill_spark",
		{"enemy_idx": 0}
	))

	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		stats["total_events"] = int(stats["total_events"]) + 1
		var d: int = c.depth
		if not procs_by_depth.has(d):
			procs_by_depth[d] = []
		(procs_by_depth[d] as Array).append(c.base_proc)
		depths_hit[d] = int(depths_hit.get(d, 0)) + 1
		stats["damage_total"] = float(stats["damage_total"]) + 10.0 * c.base_proc

		if d == 0:
			for enemy_idx: int in range(mini(burst_per_depth, 20)):
				bus.post(Triggers.Commitment.new(
					Triggers.Kind.ON_ELEMENT_REACT,
					"synergy",
					1.0,
					Vector3(float(enemy_idx) * 2.0, 0.0, 0.0),
					c.enemy,
					c.amount,
					1,
					"react_coil_%d" % enemy_idx,
					{"enemy_idx": enemy_idx}
				))
		elif d == 1:
			var eidx := int(c.context.get("enemy_idx", 0))
			bus.post(Triggers.Commitment.new(
				Triggers.Kind.ON_FUSION,
				"fusion",
				1.0,
				c.at,
				c.enemy,
				c.amount,
				2,
				"fusion_core_%d" % eidx,
				c.context
			))
		elif d == 2:
			var eidx := int(c.context.get("enemy_idx", 0))
			bus.post(Triggers.Commitment.new(
				Triggers.Kind.ON_GRAPPLE_RELEASE,
				"synergy",
				1.0,
				c.at,
				c.enemy,
				c.amount,
				3,
				"grapple_vent_%d" % eidx,
				c.context
			))
		elif d == 3:
			var eidx := int(c.context.get("enemy_idx", 0))
			bus.post(Triggers.Commitment.new(
				Triggers.Kind.ON_SMASH,
				"synergy",
				1.0,
				c.at,
				c.enemy,
				c.amount,
				4,
				"overdepth_probe_%d" % eidx,
				c.context
			))
	, rng)

	return {
		"max_depth": max_depth,
		"total_events": int(stats["total_events"]),
		"last_pass_events": bus.last_pass_events,
		"refused": bus.refused,
		"depth_capped": bus.depth_capped,
		"budget_capped": bus.budget_capped,
		"duplicate_refused": bus.duplicate_refused,
		"max_depth_seen": bus.max_depth_seen,
		"damage_total": float(stats["damage_total"]),
		"procs_by_depth": procs_by_depth,
		"depths_hit": depths_hit,
		"leaked": bus.leaked(),
	}


func _test_ab_20_enemy_detonation() -> void:
	# 20-enemy saturation scenario (burst_per_depth = 20) + balanced 4-enemy wave (burst = 4).
	var sat_a := _run_20_enemy_cascade(2, 20)
	var sat_b := _run_20_enemy_cascade(3, 20)
	var res_a := _run_20_enemy_cascade(2, 4)
	var res_b := _run_20_enemy_cascade(3, 4)

	print("EXP-06_AB_VARIANT_A=%s" % JSON.stringify({
		"max_depth": res_a["max_depth"],
		"total_events": res_a["total_events"],
		"depth_capped": res_a["depth_capped"],
		"budget_capped": res_a["budget_capped"],
		"max_depth_seen": res_a["max_depth_seen"],
		"damage_total": res_a["damage_total"],
		"sat_20_events": sat_a["total_events"],
		"sat_20_budget_capped": sat_a["budget_capped"],
	}))
	print("EXP-06_AB_VARIANT_B=%s" % JSON.stringify({
		"max_depth": res_b["max_depth"],
		"total_events": res_b["total_events"],
		"depth_capped": res_b["depth_capped"],
		"budget_capped": res_b["budget_capped"],
		"max_depth_seen": res_b["max_depth_seen"],
		"damage_total": res_b["damage_total"],
		"sat_20_events": sat_b["total_events"],
		"sat_20_budget_capped": sat_b["budget_capped"],
	}))

	_t.check("Variant A (20-enemy) <= 16 events", int(sat_a["total_events"]) <= 16)
	_t.check("Variant B (20-enemy) <= 16 events", int(sat_b["total_events"]) <= 16)
	_t.check("Variant B (20-enemy) budget_capped > 0", int(sat_b["budget_capped"]) > 0,
		"got %d" % int(sat_b["budget_capped"]))
	_t.check("Variant A caps at depth 2", int(res_a["max_depth_seen"]) == 2,
		"got %d" % int(res_a["max_depth_seen"]))
	_t.check("Variant B reaches depth 3", int(res_b["max_depth_seen"]) == 3,
		"got %d" % int(res_b["max_depth_seen"]))
	_t.check("Variant B depth_capped >= 1", int(res_b["depth_capped"]) >= 1,
		"got %d" % int(res_b["depth_capped"]))
	_t.check("Variant B yields higher cascade damage than A at depth 3",
		float(res_b["damage_total"]) > float(res_a["damage_total"]))
	_t.check("No leaked pass on A or B", not bool(res_a["leaked"]) and not bool(res_b["leaked"]) \
		and not bool(sat_a["leaked"]) and not bool(sat_b["leaked"]))

	var p_b: Dictionary = res_b["procs_by_depth"]
	for d: int in [0, 1, 2, 3]:
		_t.check("Variant B has events at depth %d" % d, p_b.has(d))
		if p_b.has(d):
			var expected := pow(0.5, float(d))
			for v: Variant in (p_b[d] as Array):
				_t.near("Variant B exact 0.5^%d decay" % d, float(v), expected, 0.0001)


func _test_planted_infinite_loop_fault() -> void:
	# Planted infinite-loop recursion fault: Part A fires ON_HIT -> queues Part B ON_SMASH
	# -> queues Part A ON_HIT -> ... indefinitely unless guarded and bounded.
	var bus := Triggers.Bus.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var fired_trace: Array[String] = []
	var procs_seen: Array[float] = []

	bus.post(Triggers.Commitment.new(
		Triggers.Kind.ON_HIT, "chain", 1.0, Vector3.ZERO, null, 1.0, 0, "loop_part_a"
	))
	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		fired_trace.append("%s:%d@d%d" % [c.part_id, c.kind, c.depth])
		procs_seen.append(c.base_proc)
		if c.part_id == "loop_part_a":
			bus.post(Triggers.Commitment.new(
				Triggers.Kind.ON_SMASH, "synergy", 1.0, c.at, null, 1.0,
				c.depth + 1, "loop_part_b"
			))
		else:
			bus.post(Triggers.Commitment.new(
				Triggers.Kind.ON_HIT, "synergy", 1.0, c.at, null, 1.0,
				c.depth + 1, "loop_part_a"
			))
	, rng)

	_t.check("Planted cycle stops bounded <= 16", fired_trace.size() >= 2 and fired_trace.size() <= 16,
		"fired %d (%s)" % [fired_trace.size(), str(fired_trace)])
	_t.check("Planted cycle blocked duplicate/depth cleanly",
		bus.duplicate_refused >= 1 or bus.depth_capped >= 1,
		"dup=%d depth_cap=%d" % [bus.duplicate_refused, bus.depth_capped])
	_t.check("Planted cycle does not leak pass", not bus.leaked())
	_t.check("Planted cycle decays exact 0.5^d",
		procs_seen.size() >= 2 and is_equal_approx(procs_seen[0], 1.0) and is_equal_approx(procs_seen[1], 0.5),
		"procs=%s" % str(procs_seen))


func _test_duplicate_part_trigger_guard_and_budget() -> void:
	var bus := Triggers.Bus.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var exec_box := {"count": 0}
	bus.post(Triggers.Commitment.new(
		Triggers.Kind.ON_HIT, "chain", 1.0, Vector3.ZERO, null, 1.0, 0, "dup_root"
	))
	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		if c.part_id == "dup_root":
			for i: int in range(5):
				bus.post(Triggers.Commitment.new(
					Triggers.Kind.ON_ELEMENT_REACT, "synergy", 1.0, Vector3.ZERO, null, 1.0,
					1, "storm_coil", {"i": i}
				))
		elif c.part_id == "storm_coil":
			exec_box["count"] = int(exec_box["count"]) + 1
	, rng)
	_t.check("Per-(part, trigger) guard admits 1 of 5 duplicates", int(exec_box["count"]) == 1,
		"executed=%d" % int(exec_box["count"]))
	_t.check("duplicate_refused == 4", bus.duplicate_refused == 4,
		"duplicate_refused=%d" % bus.duplicate_refused)

	# Different parts with same trigger kind DO fire within budget (1 root + 15 = 16).
	bus.reset_stats()
	var distinct_box := {"count": 0}
	bus.post(Triggers.Commitment.new(
		Triggers.Kind.ON_HIT, "chain", 1.0, Vector3.ZERO, null, 1.0, 0, "budget_root"
	))
	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		if c.part_id == "budget_root":
			for i: int in range(20):
				bus.post(Triggers.Commitment.new(
					Triggers.Kind.ON_FUSION, "fusion", 1.0, Vector3.ZERO, null, 1.0,
					1, "part_%d" % i
				))
		else:
			distinct_box["count"] = int(distinct_box["count"]) + 1
	, rng)
	_t.check("MAX_EVENTS_PER_PASS caps pass at 16 (1 root + 15 distinct)",
		int(distinct_box["count"]) == 15 and bus.last_pass_events == 16,
		"distinct_parts=%d last_pass=%d" % [int(distinct_box["count"]), bus.last_pass_events])
	_t.check("budget_capped == 5", bus.budget_capped == 5,
		"budget_capped=%d" % bus.budget_capped)


func _test_orbital_and_jury_rig_bounds() -> void:
	# Challenger 1 #2 regression: OrbitalSatellites._run_bus_proc inside an active Triggers.Bus pass
	# cannot exceed max_chain_depth (3) or max_events_per_pass (16), and applies 0.5^depth decay.
	var sat := OrbitalSatellites.new()
	var bus := Triggers.Bus.new()
	sat.bind_bus(bus)
	var rng := RandomNumberGenerator.new()
	rng.seed = 313

	# Depth 0 -> depth 1 -> depth 2 orbital inline proc (0.5^2 == 0.25), then depth 3 -> depth 4 refused.
	var fired_decay := []
	var overdepth_ok := [true]
	bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "chain", 1.0, Vector3.ZERO, null, 1.0, 0, "orb_root"))
	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		if c.part_id == "orb_root":
			bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "synergy", 1.0, Vector3.ZERO, null, 1.0, 1, "orb_mid"))
		elif c.part_id == "orb_mid":
			var ok_valid := sat.run_bus_proc("storm_orbit", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(proc: float) -> void:
				fired_decay.append(proc)
			)
			_t.check("Orbital run_bus_proc fires at depth 2 inside active pass", ok_valid, "ok=%s" % str(ok_valid))
			bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "synergy", 1.0, Vector3.ZERO, null, 1.0, Triggers.MAX_CHAIN_DEPTH, "orb_deep"))
		elif c.part_id == "orb_deep":
			overdepth_ok[0] = sat.run_bus_proc("depth_probe", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(proc: float) -> void:
				fired_decay.append(proc)
			)
	, rng)
	_t.check("Orbital proc at depth 2 receives 0.5^2 == 0.25 decay",
		fired_decay.size() == 1 and is_equal_approx(float(fired_decay[0]), 0.25),
		"decay=%s" % str(fired_decay))
	_t.check("Orbital run_bus_proc refuses depth > MAX_CHAIN_DEPTH",
		not bool(overdepth_ok[0]) and bus.depth_capped >= 1 and bus.refused >= 1,
		"overdepth_ok=%s depth_capped=%d" % [str(overdepth_ok[0]), bus.depth_capped])

	# Budget cap check: 1 root + 15 orbital procs = 16; 16th orbital (17th event) must be refused.
	bus.reset_stats()
	var budget_box := {"fired": 0, "refused": 0}
	bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "chain", 1.0, Vector3.ZERO, null, 1.0, 0, "orb_budget_root"))
	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		if c.part_id == "orb_budget_root":
			for i: int in range(20):
				var ran := sat.run_bus_proc("orb_part_%d" % i, Triggers.Kind.ON_HIT, Vector3.ZERO, null, 10.0, func(_p: float) -> void:
					budget_box["fired"] = int(budget_box["fired"]) + 1
				)
				if not ran:
					budget_box["refused"] = int(budget_box["refused"]) + 1
	, rng)
	_t.check("Orbital run_bus_proc respects MAX_EVENTS_PER_PASS (16)",
		int(budget_box["fired"]) == 15 and int(budget_box["refused"]) == 5 and bus.last_pass_events == 16 and bus.budget_capped == 5,
		"fired=%d refused=%d last=%d cap=%d" % [int(budget_box["fired"]), int(budget_box["refused"]), bus.last_pass_events, bus.budget_capped])
	bus.reset_stats()
	var nested: Array[float] = []
	var add_deeper := func(proc: float) -> void:
		nested.append(proc)
		bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "queued", 1.0, Vector3.ZERO, null, 0.0, 0, "zap"))
	var forward := func(proc: float) -> void:
		nested.append(proc)
		sat.run_bus_proc("second", Triggers.Kind.ON_HIT, Vector3.ZERO, null, 1.0, add_deeper)
	bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "root"))
	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		if c.source == "root":
			sat.run_bus_proc("first", c.kind, Vector3.ZERO, null, 1.0, forward)
			bus.post(Triggers.Commitment.new(Triggers.Kind.ON_KILL, "sibling"))
		else:
			nested.append(c.base_proc)
	, rng)
	_t.eq("Nested orbitals carry depth into queued hits and restore the parent's depth", nested, [0.5, 0.25, 0.125, 0.5])
	_t.eq("Each inline and queued event uses one place", bus.last_pass_events, 5)
	sat.free()

	# Track C #7 regression: JuryRigSynergies defines MAX_CHAIN_DEPTH == 3 and 0.5^depth proc decay.
	_t.check("JuryRigSynergies.MAX_CHAIN_DEPTH == 3", JuryRigSynergies.MAX_CHAIN_DEPTH == 3,
		"got %d" % JuryRigSynergies.MAX_CHAIN_DEPTH)
	_t.check("Jury chains share the 16-event limit", JuryRigSynergies.MAX_EVENTS_PER_PASS == 16)

	var rig := JuryRigSynergies.new()
	var part_arc := JuryRigSynergies.load_part(&"arc_welder_dash")
	var part_react := PartResource.new()
	part_react.id = &"test_chain_shunt"
	part_react.display_name = "Test Chain Shunt"
	part_react.maker = &"mind_glass"
	part_react.slot = PartResource.Slot.CORE_HUSK
	part_react.rarity = &"fleet_grade"
	part_react.trigger = PartResource.TRIG_ON_TAG_REACTION
	part_react.effect_id = &"capacitor_shunt_discharge"
	part_react.params = {"shunt_radius_m": 6.0, "shunt_damage": 20.0, "base_hops": 2, "ttl_s": 3.0}
	part_react.summary = "Discharges chain shunt on tag reaction."
	part_react.trade_off = "Adds minor heat on reaction discharge."
	part_react.visual_tell = "Arc ring pulses."
	part_react.audio_tell = "Relay snap."
	rig.equip(part_arc)
	rig.equip(part_react)
	rig.env_tags.apply_tag(EnvTags.make_payload(EnvTags.TAG_COOLANT_BRITTLE, Vector3.ZERO, 6.0, "seed_cool", 1.0, 5.0))
	var rec := rig.dispatch(PartResource.TRIG_ON_DASH, {
		"origin": Vector3.ZERO,
		"dir": Vector3.FORWARD,
		"ball_speed_mps": 16.0,
		"targets": [{"id": "t1", "pos": Vector3(0.0, 0.0, -3.0)}],
	})
	_t.check("JuryRigSynergies records chained reaction depth <= 3",
		int(rec.get("max_depth_seen", 0)) >= 1 and int(rec.get("max_depth_seen", 0)) <= JuryRigSynergies.MAX_CHAIN_DEPTH,
		"max_depth=%s" % str(rec.get("max_depth_seen", -1)))
	var react_outcomes: Array = (rec["fired"] as Array).filter(func(x): return String(x["part_id"]) == "test_chain_shunt")
	_t.check("JuryRigSynergies depth 1 proc decays by 0.5^1",
		not react_outcomes.is_empty() and is_equal_approx(float(react_outcomes[0].get("proc_decay", 0.0)), 0.5),
		"react=%s" % str(react_outcomes))
	JuryRigSynergies.reset()


func _test_graduation_and_tres() -> void:
	Parts.reset_for_tests()
	var cat := Parts.graduated_catalogue()
	_t.check("14 graduated .tres parts loaded", cat.size() == 14, "got %d" % cat.size())
	var errs := JuryRigSynergies.validate_all_catalogues()
	_t.check("JuryRigSynergies catalogue validates clean", errs.is_empty(), "errs=%s" % str(errs))

	var bridge := LiveRunBridge.new()
	var cfg := bridge.configure_stage(1, 1234, 1.0, null, {"start_ambience": false})
	_t.check("LiveRunBridge in src/build configures stage", int(cfg.get("stage_index", 0)) == 1,
		"got %s" % str(cfg))
	bridge.teardown()
	bridge.free()


func _test_c4_unified_chemistry_and_reset() -> void:
	var field := ElementField.new()
	root.add_child(field)

	# Check Elements slag & wind table coverage.
	var mats := Elements.all_materials()
	_t.check("Elements has slag material", mats.has("slag"))
	_t.check("Elements has wind material", mats.has("wind"))
	_t.check("arc:slag row exists", not Elements.resolve("arc", "slag").is_empty())
	_t.check("heat:wind row exists", not Elements.resolve("heat", "wind").is_empty())
	_t.check("Elements all_problems() empty", Elements.all_problems().is_empty(),
		str(Elements.all_problems()))

	# CinderHeat registers slag material via ElementField + clears cleanly.
	var cinder := CinderHeat.new()
	cinder.bind_field(field)
	var cinder_pos := Vector3(12.0, 0.0, 0.0)
	cinder.step_at(1.6, true, 120.0, cinder_pos, field)
	var cinder_mat := String(field.material_at(cinder_pos).get("material", ""))
	_t.check("CinderHeat registers slag material in ElementField", cinder_mat == "slag",
		"mat=%s" % cinder_mat)

	# DustSquall registers wind material via ElementField.
	var squall := DustSquall.new(Vector2(1.0, 0.0))
	squall.begin(16.0)
	squall.bind_field(field)
	var squall_pos := Vector3(40.0, 0.0, 0.0)
	squall.step_field(0.5, squall_pos, field)
	var squall_mat := String(field.material_at(squall_pos).get("material", ""))
	_t.check("DustSquall registers wind material in ElementField", squall_mat == "wind",
		"mat=%s" % squall_mat)

	# Dynamic slag provider + reaction trigger.
	field.register_dynamic_material("slag", "slag_test", func(where: Vector3) -> Dictionary:
		if where.distance_to(Vector3(-20.0, 0.0, 0.0)) <= 4.0:
			return {"material": "slag", "surface_y": 0.0}
		return {}
	)
	var dyn_slag := String(field.material_at(Vector3(-20.0, 0.0, 0.0)).get("material", ""))
	_t.check("Dynamic slag provider resolves at slag position", dyn_slag == "slag", "got %s" % dyn_slag)
	var react_info := field.apply("arc", Vector3(-20.0, 0.0, 0.0), "test")
	_t.check("arc + slag triggers reaction",
		String(react_info.get("behaviour", "")) == "slag_arc_chain",
		"reaction=%s" % str(react_info))

	# Unified StatusMarks query contract via ElementField.
	var dummy := Node3D.new()
	root.add_child(dummy)
	field.touch(dummy, "heat")
	field.register_status_source("custom_test", func(_enemy: Node3D) -> Dictionary:
		return {"arc": true}
	)
	var statuses := field.enemy_statuses(dummy, null)
	_t.check("Unified query includes ElementField heat->slag", bool(statuses.get("slag", false)),
		"got %s" % str(statuses))
	_t.check("Unified query includes registered source arc", bool(statuses.get("arc", false)),
		"got %s" % str(statuses))
	var q2 := ElementField.query_enemy_statuses(dummy, null, field)
	_t.check("Static query_enemy_statuses works", bool(q2.get("slag", false)))

	# Clean reset wipes dynamic materials and registered status sources.
	field.clear()
	_t.check("field.clear() removes dynamic slag", field.material_at(Vector3(-20.0, 0.0, 0.0)).is_empty())
	_t.check("field.clear() removes CinderHeat dynamic slag", field.material_at(cinder_pos).is_empty())
	_t.check("field.clear() removes DustSquall dynamic wind", field.material_at(squall_pos).is_empty())

	field.clear()
	field.clear_providers()
	ElementField.reset_for_tests()
	cinder.unbind_field()
	squall.unbind_field()
	CinderHeat.reset_for_tests()
	DustSquall.reset_for_tests()
	Parts.reset_for_tests()
	if dummy.get_parent() != null:
		dummy.get_parent().remove_child(dummy)
	dummy.free()
	if field.get_parent() != null:
		field.get_parent().remove_child(field)
	field.free()
