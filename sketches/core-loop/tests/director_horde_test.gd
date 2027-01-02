extends SceneTree

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const Cards := preload("res://src/world/director_cards.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const RosterHighdraft := preload("res://src/combat/roster_highdraft.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")

var _t := T.new("director_horde_test")


class FakeDirector:
	var heft_class := 1
	var _tier := 0
	var _stage := 5
	var _eff := 0
	func run_tier() -> int:
		return _tier
	func current_stage() -> int:
		return _stage
	func effective_tier() -> int:
		return _eff


class FakeWorldNode extends Node:
	var director: FakeDirector
	func _init(d: FakeDirector) -> void:
		name = "World"
		director = d


class FakeWorldRoot extends Node:
	func _init(d: FakeDirector) -> void:
		add_child(FakeWorldNode.new(d))


class FakeHighdraftEnemy extends Node3D:
	var world_root: Node = null
	var kind := "ballast_heavy"
	var radius := 1.6
	var half_height := 1.5


func _initialize() -> void:
	EliteAffixes.reset_for_tests()
	_check_two_tier_horde_director()
	_check_continuous_scaling_and_banks()
	_check_tick_determinism()
	_check_biome_affixes_and_shape_carriers()
	_check_roster_highdraft_and_park_packs()
	EliteAffixes.reset_for_tests()
	quit(_t.verdict())


func _check_two_tier_horde_director() -> void:
	var d := Director.new(2026)
	d.use_row(ParkDefs.of(3))
	d.mode = "credit"
	d.stage_time = 240.0
	d.spike = true
	_t.eq("near_fighter_cap stays 24", d.near_fighter_cap, 24)
	_t.check("a park holds 24 at most, however many are asked for", d.total_cap() == 24 and d.cap() == 24 and d.asked_crowd() > 24,
		"total_cap=%d cap=%d asked=%d" % [d.total_cap(), d.cap(), d.asked_crowd()])
	_t.eq("held_count keeps opening slots below 24", Director.held_count(3, 12, d.total_cap()), 3)
	_t.eq("held_count tracks total horde past 24", Director.held_count(10, 48, 96), 48)
	_t.eq("held_count stops at total_cap ceiling", Director.held_count(10, d.total_cap() + 5, d.total_cap()), d.total_cap())

	var surge := Director.new(99)
	var row5 := ParkDefs.of(5).duplicate(true)
	row5["map"] = ""
	surge.use_row(row5)
	surge.authored = row5["packs"]
	surge.elite = row5["elite"]
	surge.elite_arrival = ParkDefs.ELITE_ARRIVAL
	surge.mode = "credit"
	surge.threat = 1.6
	surge.spike = true
	surge.trigger_risk_beacon(2)
	var live: Array[float] = []
	var peak := 0
	for step in 480:
		var t_now := step * 0.5
		for death in live.duplicate():
			if death <= t_now:
				live.erase(death)
		for _spawn in surge.advance(0.5, live.size()):
			live.append(t_now + 60.0)
		peak = maxi(peak, live.size())
	_t.check("the credit director fills the park and never goes past it", surge.total_cap() == 24 and peak == 24,
		"peak=%d total_cap=%d" % [peak, surge.total_cap()])


func _check_continuous_scaling_and_banks() -> void:
	var d := Director.new(44)
	d.use_row(ParkDefs.of(4))
	d.mode = "credit"
	d.stage_time = 180.0
	_t.check("time tier scales past old 90s cap", d.tier() == 4 and d.difficulty_coefficient() > 3.0,
		"tier=%d coeff=%.2f" % [d.tier(), d.difficulty_coefficient()])
	var coeff_base := d.difficulty_coefficient()
	var bonus := d.trigger_risk_beacon(1)
	_t.check("risk beacon boosts difficulty_coefficient and credits",
		bonus > 0.0 and d.risk_beacons == 1 and d.difficulty_coefficient() > coeff_base,
		"bonus=%.1f beacons=%d coeff=%.2f" % [bonus, d.risk_beacons, d.difficulty_coefficient()])
	for _i in 60:
		d.advance(0.5, 0)
	_t.check("credit conservation holds through bank releases and surges",
		absf(d.credits_accrued - d.credits_spent - d.credits) < 0.0001
		and (d.surge_releases + d.elite_releases + d.holdout_releases) > 0,
		"accrued=%.2f spent=%.2f bal=%.2f releases=%d/%d/%d" % [d.credits_accrued, d.credits_spent, d.credits, d.surge_releases, d.elite_releases, d.holdout_releases])


func _check_tick_determinism() -> void:
	var outputs := []
	for hz: int in [60, 90, 120]:
		var d := Director.new(77)
		d.use_row(ParkDefs.of(4))
		d.mode = "credit"
		d.trigger_risk_beacon(1)
		var dt := 1.0 / float(hz)
		var steps: int = hz * 20
		var spawns := 0
		for _i in steps:
			spawns += d.advance(dt, 0).size()
		outputs.append([d.tier(), snappedf(d.difficulty_coefficient(), 0.001), spawns > 0, absf(d.credits_accrued - d.credits_spent - d.credits) < 0.0001])
	_t.check("60/90/120 Hz director ticks stay aligned on tier, coeff, spawns, conservation",
		outputs[0][0] == outputs[1][0] and outputs[1][0] == outputs[2][0]
		and is_equal_approx(outputs[0][1], outputs[1][1]) and is_equal_approx(outputs[1][1], outputs[2][1])
		and outputs[0][2] and outputs[1][2] and outputs[2][2]
		and outputs[0][3] and outputs[1][3] and outputs[2][3], str(outputs))


func _check_biome_affixes_and_shape_carriers() -> void:
	var expected := {
		1: ["slag_wake", "arc_fence", "pressure_surge"],
		2: ["cave_tremor", "burrow_ambush", "rubble_shell"],
		3: ["verb_brace", "wind_shear", "line_snare"],
	}
	for w in [1, 2, 3]:
		_t.eq("world %d biome affixes match spec" % w, EliteAffixes.biome_ids(w), expected[w])
		for id in expected[w]:
			var r := EliteAffixes.row(id)
			_t.check("affix %s has valid SFX, shape_carrier, and >=15px caption" % id,
				not r.is_empty() and SfxBank.has_recipe(String(r.get("mechanic_tag", "")))
				and EliteAffixes.shape_carrier(id) != ""
				and EliteAffixes.caption_px(id) >= WordBudget.CAPTION_MIN_PX
				and EliteAffixes.crown_mesh(id).get_surface_count() > 0, str(r))

	# Verify non-brute units receive biome affixes and shape carrier nodes (no plated_brute gate, no flat plated W2 fallback).
	for w in [1, 2, 3]:
		var d := Director.new(15)
		d.world = w
		d.mode = "interval"
		d.stage_time = 60.0
		d.elite = {"id": "e_%d" % w, "kinds": ["burrower", "kite_drone"]}
		d.elite_arrival = 1
		d.authored = [d.elite]
		var placed := []
		for _step in 30:
			d.advance(0.5, 0)
			if not d.arrivals.is_empty():
				placed = d.arrivals.duplicate()
				break
		_t.check("world %d assigns biome affixes to non-brute elites without plated fallback" % w,
			placed.size() == 2 and placed.all(func(a): return String(a.get("affix", "")) in expected[w] and String(a.get("affix", "")) != EliteAffixes.PLATED),
			str(placed))

		var probe := FakeHighdraftEnemy.new()
		var affix_id := EliteAffixes.for_world(w, 0)
		_t.check("apply_to_enemy mounts ShapeCarrier and >=15px caption on %s" % affix_id,
			EliteAffixes.apply_to_enemy(probe, affix_id, w)
			and probe.get_meta("elite_affix") == affix_id
			and int(probe.get_meta("affix_caption_px", 0)) >= WordBudget.CAPTION_MIN_PX
			and probe.get_node_or_null("EliteAffixRig/ShapeCarrier") != null)
		probe.free()


func _check_roster_highdraft_and_park_packs() -> void:
	var fd := FakeDirector.new()
	var wr := FakeWorldRoot.new(fd)
	var enemy := FakeHighdraftEnemy.new()
	enemy.world_root = wr

	fd.heft_class = 5
	fd._stage = 5
	fd._tier = 0
	fd._eff = 0
	_t.check("planted: player heft_class 5 no longer triggers RosterHighdraft.grown()", not RosterHighdraft.grown(enemy))

	fd.heft_class = 1
	enemy.set_meta("elite_pack", true)
	_t.check("elite rank triggers RosterHighdraft.grown()", RosterHighdraft.grown(enemy))
	enemy.remove_meta("elite_pack")

	fd._stage = 6
	_t.check("stage 6 rank triggers RosterHighdraft.grown()", RosterHighdraft.grown(enemy))
	fd._stage = 5
	fd._tier = 1
	_t.check("run_tier >= 1 triggers RosterHighdraft.grown()", RosterHighdraft.grown(enemy))

	enemy.free()
	wr.free()

	for stage in [3, 4, 5, 6]:
		var packs: Array = ParkDefs.of(stage)["packs"]
		var world := ParkDefs.world_of(stage)
		var local := func(p: Dictionary) -> bool:
			return p["kinds"].all(func(kind): return PackMuster.lives(kind, world, stage))
		_t.check("stage %d packs hold only the park's own machines" % stage, not packs.is_empty() and packs.all(local))
		_t.check("planted: stage %d refuses a pack with a machine from no park" % stage,
			PackMuster.homeless("linker") and not local.call({"kinds": ["linker"]}))
		_t.check("stage %d prunes W1 mob bloat" % stage,
			packs.all(func(p): return not ("chaser" in p["kinds"] or "lobber" in p["kinds"] or "plated_brute" in p["kinds"] or "swatter" in p["kinds"])))
	for stage in [5, 6]:
		var packs: Array = ParkDefs.of(stage)["packs"]
		_t.check("W3 stage %d wires anchor_crew" % stage,
			packs.any(func(p): return "anchor_crew" in p["kinds"]))
