extends SceneTree

# Comprehensive 4-world Bash Toy centerpiece verification suite.
# Proves across ALL 4 shipped worlds (World 1 Spillway Works, World 2 The Dig,
# World 3 The Highdraft, World 4 The Embers):
# - Data-driven BashToyDefs registry & YardTable wiring (zero if-map switches)
# - BossContract.MODULE + all 40 BossTarget sub-bodies (BossContract.TARGET)
# - Manual AnimationPlayer 7-clip state choreography (Idle -> Damaged -> Core Exposed -> Jackpot Meltdown -> Rearm -> Collapse)
# - Objectives word-budget <= Objectives.MAX_WORDS, zero Light3D, FlashGuard emission clamp, HUD hysteresis
# - Under-ramp no-crush gating on both drop & rearm + flush ground_height_at ramp slope
# - Anti-stall speed hysteresis & world-specific signature mechanics (skip shortcut, cover rearrange,
#   mode-shifting vanes + Cross-Draft chemistry, Stoke & Quench Thermal Shock + kiln-stump collapse)
# - Clock-rate determinism across 3 distinct tick rates + same-tick contact sort determinism
# - Live Dev Yard showcase cycling (W1 -> W2 -> W3 -> W4) + DevConsole bash_toy commands

const Game := preload("res://src/game.gd")
const DevConsole := preload("res://src/dev/dev_console.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const BashToyDefs := preload("res://src/boss/bash_toy_defs.gd")
const Contract := preload("res://src/boss/boss_contract.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Objectives := preload("res://src/core/objectives.gd")
const T := preload("res://tests/support/t.gd")
const BossTarget := preload("res://src/boss/boss_target.gd")

const EXPECTED_CLIPS := ["idle", "damaged", "core_exposed", "core_exposed_loop", "jackpot_meltdown", "rearm", "collapse"]

var _held := false
var _t := T.new("world_bash_toys_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var base_hz := float(Engine.physics_ticks_per_second)
	var base_dt := 1.0 / base_hz

	_test_registry()
	for toy_id: String in BashToyDefs.all_ids():
		_test_universal_contract(toy_id, base_dt)
		_test_no_crush_and_hysteresis(toy_id, base_dt)
		_test_clock_and_contact_determinism(toy_id, base_hz)

	_test_world2_hoist_maw(base_dt)
	_test_world3_gale_loom(base_dt)
	_test_world4_kiln_heart(base_dt)
	await _test_live_yard_and_console()
	FlashGuard.reset_for_tests()
	quit(_t.verdict())


func _spawn_fresh(toy_id: String, spec: Dictionary = {}) -> Node3D:
	var toy := BashToyDefs.spawn(toy_id)
	root.add_child(toy)
	toy.global_position = Vector3.ZERO
	toy.call("setup", spec, null, null, null)
	return toy


func _step_seconds(toy: Node3D, seconds: float, dt: float, ball_pos: Vector3 = Vector3.INF, ball_vel: Vector3 = Vector3.ZERO) -> void:
	var steps := maxi(1, int(round(seconds / dt)))
	for _i in steps:
		toy.call("step_sim", dt, ball_pos, ball_vel)


func _find_anim(toy: Node3D) -> AnimationPlayer:
	for child: Node in toy.get_children():
		if child is AnimationPlayer:
			return child as AnimationPlayer
	return null


func _count_lights(node: Node) -> int:
	var count := 1 if node is Light3D else 0
	for child: Node in node.get_children():
		count += _count_lights(child)
	return count


func _max_emission_energy(node: Node) -> float:
	var best := 0.0
	if node is MeshInstance3D:
		var mat := (node as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.emission_enabled:
			best = maxf(best, mat.emission_energy_multiplier)
	for child: Node in node.get_children():
		best = maxf(best, _max_emission_energy(child))
	return best


func _test_registry() -> void:
	var ids := BashToyDefs.all_ids()
	_held = _t.eq("BashToyDefs defines all 4 shipped worlds", ids.size(), 4)
	_held = _t.eq("canonical world order matches W1..W4", ids, ["lockhouse", "hoist_maw", "gale_loom", "kiln_heart"])
	for w: int in [1, 2, 3, 4]:
		var r := BashToyDefs.for_world(w)
		_held = _t.check("world %d has a centerpiece row" % w, not r.is_empty(), str(r))
		_held = _t.eq("world %d row carries matching world id" % w, int(r["world"]), w)
		_held = _t.check("YardTable includes %s" % String(r["yard_row"]), YardTable.ROWS.has(String(r["yard_row"])))
		_held = _t.eq("alias w%d resolves cleanly" % w, String(BashToyDefs.row("w%d" % w).get("id", "")), String(r["id"]))
	_held = _t.eq("next_id wraps cleanly from W4 to W1", BashToyDefs.next_id("kiln_heart"), "lockhouse")
	_held = _t.check("YardTable includes bash_showcase", YardTable.ROWS.has("bash_showcase"))


func _test_universal_contract(toy_id: String, dt: float) -> void:
	var def := BashToyDefs.row(toy_id)
	var toy := _spawn_fresh(toy_id)

	_held = _t.eq("%s reports bash_toy_id" % toy_id, String(toy.call("bash_toy_id")), toy_id)
	_held = _t.eq("%s reports world_id" % toy_id, int(toy.call("world_id")), int(def["world"]))
	_held = _t.eq("%s conforms to BossContract.MODULE" % toy_id, Contract.conforms(toy, Contract.MODULE), [])

	var targets: Array = toy.call("all_targets")
	_held = _t.eq("%s registers 10 BossTarget sub-bodies" % toy_id, targets.size(), 10)
	var bad_targets := 0
	for target: BossTarget in targets:
		if not Contract.conforms(target, Contract.TARGET).is_empty():
			bad_targets += 1
	_held = _t.eq("%s: all 10 targets conform to BossContract.TARGET" % toy_id, bad_targets, 0)

	var anim := _find_anim(toy)
	_held = _t.check("%s has an AnimationPlayer in MANUAL mode" % toy_id,
		anim != null and anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL)
	var all_clips := true
	for clip_name: String in EXPECTED_CLIPS:
		if anim == null or not anim.has_animation(clip_name):
			all_clips = false
	_held = _t.check("%s has all 7 AnimationPlayer clips" % toy_id, all_clips)
	_held = _t.eq("%s spawns zero Light3D nodes" % toy_id, _count_lights(toy), 0)

	# Preview state cycle: idle -> damaged -> core_exposed -> jackpot_meltdown.
	_held = _t.eq("%s starts idle" % toy_id, String(toy.call("state_name")), "idle")
	_held = _t.eq("%s preview -> damaged" % toy_id, String(toy.call("advance_preview_state")), "damaged")
	_held = _t.eq("%s preview -> core_exposed" % toy_id, String(toy.call("advance_preview_state")), "core_exposed")
	_step_seconds(toy, 1.35, dt, Vector3(0.0, 0.5, 42.0), Vector3(0.0, 0.0, 15.0))
	_held = _t.check("%s ramp solidifies when clear" % toy_id, bool(toy.call("ramp_solid")))
	_held = _t.check("%s ramp lowers to rideable slope" % toy_id, float(toy.call("ramp_angle_deg")) > 10.0, "deg=%.2f" % float(toy.call("ramp_angle_deg")))
	_held = _t.check("%s exposes core during core_exposed" % toy_id, float(toy.call("core_exposed_offset")) > 2.0, "off=%.2f" % float(toy.call("core_exposed_offset")))

	# Objective word budget check across states.
	var words_ok := true
	var bad_obj := ""
	for st_name: String in ["idle", "damaged", "core_exposed", "jackpot_meltdown"]:
		toy.call("force_state", st_name)
		toy.call("step_sim", dt, Vector3(0.0, 0.5, 35.0), Vector3(0.0, 0.0, 16.0))
		var obj: String = toy.call("objective_text")
		var words := obj.split(" ", false)
		if words.size() < 2 or words.size() > Objectives.MAX_WORDS or obj.contains("_"):
			words_ok = false
			bad_obj = "%s:%s" % [st_name, obj]
	_held = _t.check("%s objectives stay plain and within WordBudget" % toy_id, words_ok, bad_obj)

	# FlashGuard clamp during peak meltdown: turning FlashGuard.on strictly dampens peak emission.
	FlashGuard.on = false
	toy.call("force_state", "jackpot_meltdown")
	_step_seconds(toy, 0.35, dt, Vector3(0.0, 0.5, 35.0), Vector3(0.0, 0.0, 16.0))
	var peak_off := _max_emission_energy(toy)
	FlashGuard.on = true
	toy.call("step_sim", dt, Vector3(0.0, 0.5, 35.0), Vector3(0.0, 0.0, 16.0))
	var peak_on := _max_emission_energy(toy)
	FlashGuard.reset_for_tests()
	_held = _t.check("%s dampens peak meltdown emission when FlashGuard.on" % toy_id,
		peak_off > 0.8 and peak_on < peak_off - 0.15, "off=%.3f on=%.3f" % [peak_off, peak_on])

	# Ground height smoothly slopes from sanctum (y=3.0) to floor (y=0.0) along lowered ramp.
	toy.call("force_state", "core_exposed")
	_step_seconds(toy, 1.15, dt, Vector3(0.0, 0.5, 45.0), Vector3(0.0, 0.0, 14.0))
	var h_top: float = toy.call("ground_height_at", Vector3(0.0, 0.0, 10.4))
	var h_mid: float = toy.call("ground_height_at", Vector3(0.0, 0.0, 16.0))
	var h_toe: float = toy.call("ground_height_at", Vector3(0.0, 0.0, 22.0))
	_held = _t.check("%s ramp ground_height_at slopes cleanly" % toy_id,
		h_top > h_mid and h_mid > h_toe and h_top > 2.5 and h_toe <= 0.3,
		"top=%.2f mid=%.2f toe=%.2f" % [h_top, h_mid, h_toe])

	toy.free()


func _test_no_crush_and_hysteresis(toy_id: String, dt: float) -> void:
	var toy := _spawn_fresh(toy_id)
	var under_ramp := Vector3(0.0, 0.5, 16.0)
	var far_clear := Vector3(0.0, 0.5, 45.0)

	# No-crush on ramp drop: ball standing under ramp keeps ramp non-solid until clear.
	toy.call("force_state", "core_exposed")
	_step_seconds(toy, 1.2, dt, under_ramp, Vector3.ZERO)
	_held = _t.check("%s holds ramp non-solid while ball is underneath during drop" % toy_id, not bool(toy.call("ramp_solid")))
	_step_seconds(toy, 0.15, dt, far_clear, Vector3(0.0, 0.0, 16.0))
	_held = _t.check("%s solidifies ramp once ball clears span" % toy_id, bool(toy.call("ramp_solid")))

	# No-crush on rearm: ball standing under ramp prevents rearming onto the ball.
	_step_seconds(toy, 7.2, dt, under_ramp, Vector3.ZERO)
	_held = _t.eq("%s enters rearm after exposed window" % toy_id, String(toy.call("state_name")), "rearm")
	_held = _t.check("%s keeps ramp held open while ball stands under rearm" % toy_id, bool(toy.call("ramp_solid")))
	_step_seconds(toy, 1.5, dt, far_clear, Vector3(0.0, 0.0, 16.0))
	_held = _t.eq("%s finishes rearm to idle once ball clears" % toy_id, String(toy.call("state_name")), "idle")

	# Spatial HUD hysteresis (110 m show / 130 m hide).
	toy.call("reset_state")
	toy.call("step_sim", dt, Vector3(0.0, 0.5, 140.0), Vector3.ZERO)
	var h140 := bool(toy.call("hud_visible"))
	toy.call("step_sim", dt, Vector3(0.0, 0.5, 105.0), Vector3.ZERO)
	var h105 := bool(toy.call("hud_visible"))
	toy.call("step_sim", dt, Vector3(0.0, 0.5, 120.0), Vector3.ZERO)
	var h120_stay := bool(toy.call("hud_visible"))
	toy.call("step_sim", dt, Vector3(0.0, 0.5, 135.0), Vector3.ZERO)
	var h135 := bool(toy.call("hud_visible"))
	toy.call("step_sim", dt, Vector3(0.0, 0.5, 120.0), Vector3.ZERO)
	var h120_hidden := bool(toy.call("hud_visible"))
	_held = _t.check("%s spatial HUD hysteresis holds 110..130 m band" % toy_id,
		not h140 and h105 and h120_stay and not h135 and not h120_hidden,
		"140=%s 105=%s 120a=%s 135=%s 120b=%s" % [str(h140), str(h105), str(h120_stay), str(h135), str(h120_hidden)])

	# Anti-stall speed hysteresis (0.45 enter / 0.62 exit of 14 m/s cruise).
	_step_seconds(toy, 1.1, dt, far_clear, Vector3(0.0, 0.0, 3.0))
	var s_enter := bool(toy.call("snapshot")["ball_stalled"])
	_step_seconds(toy, 0.4, dt, far_clear, Vector3(0.0, 0.0, 7.2))
	var s_band := bool(toy.call("snapshot")["ball_stalled"])
	_step_seconds(toy, 0.55, dt, far_clear, Vector3(0.0, 0.0, 10.5))
	var s_exit := bool(toy.call("snapshot")["ball_stalled"])
	_held = _t.check("%s anti-stall speed hysteresis holds 0.45..0.62 band" % toy_id,
		s_enter and s_band and not s_exit,
		"enter=%s band=%s exit=%s" % [str(s_enter), str(s_band), str(s_exit)])

	toy.free()


func _test_clock_and_contact_determinism(toy_id: String, base_hz: float) -> void:
	var rates: Array[float] = [base_hz * 0.75, base_hz, base_hz * 1.5]
	var results: Array[Dictionary] = []
	for hz: float in rates:
		var dt := 1.0 / hz
		var toy := _spawn_fresh(toy_id)
		toy.call("force_state", "core_exposed")
		_step_seconds(toy, 1.0, dt, Vector3(0.0, 0.5, 42.0), Vector3(0.0, 0.0, 15.0))
		results.append(toy.call("snapshot"))
		toy.free()

	var clock_ok := true
	for i in range(1, results.size()):
		if String(results[i]["state"]) != String(results[0]["state"]) \
				or absf(float(results[i]["ramp_deg"]) - float(results[0]["ramp_deg"])) >= 0.8 \
				or absf(float(results[i]["core_offset"]) - float(results[0]["core_offset"])) >= 0.25:
			clock_ok = false
	_held = _t.check("%s state/ramp/core invariant across 3 physics clock rates" % toy_id, clock_ok, str(results))

	# Same-tick contact order determinism (forward vs reversed queue order).
	var def := BashToyDefs.row(toy_id)
	var part_a := String(def["default_hit_part"])
	var toy_fwd := _spawn_fresh(toy_id)
	var toy_rev := _spawn_fresh(toy_id)
	var step_dt := 1.0 / base_hz

	toy_fwd.call("queue_hit", "hull", "ram", 110.0, false, 1, false)
	toy_fwd.call("queue_hit", part_a, "harpoon", 140.0, false, 2, true)
	toy_fwd.call("step_sim", step_dt, Vector3(0.0, 0.5, 35.0), Vector3(0.0, 0.0, 14.0))

	toy_rev.call("queue_hit", part_a, "harpoon", 140.0, false, 2, true)
	toy_rev.call("queue_hit", "hull", "ram", 110.0, false, 1, false)
	toy_rev.call("step_sim", step_dt, Vector3(0.0, 0.5, 35.0), Vector3(0.0, 0.0, 14.0))

	_held = _t.eq("%s same-tick contact sort yields identical snapshot" % toy_id, toy_fwd.call("snapshot"), toy_rev.call("snapshot"))
	toy_fwd.free()
	toy_rev.free()


func _test_world2_hoist_maw(dt: float) -> void:
	var maw := _spawn_fresh("hoist_maw", {"cycles": 2})
	var far := Vector3(0.0, 0.5, 42.0)

	_held = _t.eq("Hoist-Maw starts with outer cover formation", String(maw.call("cover_formation")), "outer")
	maw.call("queue_hit", "tendon_0", "harpoon", 130.0, false, 2, true)
	maw.call("step_sim", dt, far, Vector3(0.0, 0.0, 15.0))
	_held = _t.eq("Hoist-Maw harpoon snaps tendon_0 in one pull", int(maw.call("snapped_tendon_count")), 1)
	_held = _t.eq("Hoist-Maw shifts covers to guard formation when damaged", String(maw.call("cover_formation")), "guard")

	maw.call("queue_hit", "tendon_1", "harpoon", 130.0, false, 2, true)
	maw.call("queue_hit", "tendon_2", "harpoon", 130.0, false, 2, true)
	maw.call("step_sim", dt, far, Vector3(0.0, 0.0, 15.0))
	_held = _t.eq("Snapping all 3 tendons opens Hoist-Maw", String(maw.call("state_name")), "core_exposed")
	_held = _t.eq("Hoist-Maw parks covers during core_exposed", String(maw.call("cover_formation")), "parked")
	_step_seconds(maw, 1.35, dt, far, Vector3(0.0, 0.0, 15.0))
	_held = _t.check("Hoist-Maw upper jaw opens wide (>50 deg)", float(maw.call("jaw_angle_deg")) > 50.0, "jaw=%.2f" % float(maw.call("jaw_angle_deg")))

	maw.call("queue_hit", "core_furnace", "slam", 160.0, true, 2, false)
	_step_seconds(maw, 0.4, dt, far, Vector3(0.0, 0.0, 15.0))
	_held = _t.eq("Core furnace hit triggers jackpot_meltdown", String(maw.call("state_name")), "jackpot_meltdown")
	_held = _t.eq("Hoist-Maw throws nothing back", int(maw.get("kicks_applied")), 0)

	# Counterweight skip shortcut + sweeper jam.
	maw.call("reset_state")
	maw.call("queue_hit", "sweeper", "slam", 140.0, true, 2, false)
	maw.call("step_sim", dt, far, Vector3(0.0, 0.0, 15.0))
	_held = _t.check("Slam jams Hoist-Maw sweeper boom", bool(maw.call("sweeper_jammed")))
	maw.call("queue_hit", "skip", "slam", 140.0, true, 2, false)
	maw.call("step_sim", dt, far, Vector3(0.0, 0.0, 15.0))
	maw.call("queue_hit", "skip", "slam", 140.0, true, 2, false)
	maw.call("step_sim", dt, far, Vector3(0.0, 0.0, 15.0))
	_held = _t.eq("2 Slams on counterweight skip trigger early jaw open", String(maw.call("state_name")), "core_exposed")
	_held = _t.eq("Hoist-Maw counts skip early_opens", int(maw.get("early_opens")), 1)

	maw.free()


func _test_world3_gale_loom(dt: float) -> void:
	var loom := _spawn_fresh("gale_loom", {"cycles": 2})
	var orbit := Vector3(18.0, 0.5, 0.0)

	_held = _t.eq("Gale-Loom starts in gust mode", String(loom.call("snapshot")["mode"]), "gust")
	_held = _t.eq("Gale-Loom starts spinning +1", int(loom.call("snapshot")["spin_dir"]), 1)
	loom.call("queue_hit", "vane_gust", "ram", 120.0, false, 1, false)
	loom.call("step_sim", dt, orbit, Vector3(0.0, 0.0, -14.0))
	_held = _t.eq("Re-hitting active gust vane reverses spin", int(loom.call("snapshot")["spin_dir"]), -1)
	_held = _t.check("Gust mode applies additive tailwind pushes in ring", int(loom.call("snapshot")["tailwind_pushes"]) > 0)

	# Pairwise Cross-Draft Chemistry: gust -> storm -> winch -> gust triggers 2 combos -> early core_exposed!
	loom.call("queue_hit", "vane_storm", "ram", 120.0, false, 1, false)
	loom.call("step_sim", dt, orbit, Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("Hitting vane_storm shifts to storm mode", String(loom.call("snapshot")["mode"]), "storm")

	loom.call("queue_hit", "vane_winch", "ram", 120.0, false, 1, false)
	loom.call("step_sim", dt, orbit, Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("Hitting vane_winch shifts to winch mode", String(loom.call("snapshot")["mode"]), "winch")
	_held = _t.eq("Mode shift within window triggers Cross-Draft combo #1", int(loom.call("cross_draft_count")), 1)
	_held = _t.eq("Cross-Draft combo auto-snaps a stay-winch", int(loom.call("snapped_stay_count")), 1)
	_held = _t.check("Winch mode activates orbiting Kite-Buoys", bool(loom.call("target_live", loom.call("target_node", "buoy_ring"))))

	loom.call("queue_hit", "vane_gust", "ram", 120.0, false, 1, false)
	loom.call("step_sim", dt, orbit, Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("2 Cross-Draft combos open Gale-Loom early", String(loom.call("state_name")), "core_exposed")
	_held = _t.eq("Gale-Loom counts combo early_opens", int(loom.get("early_opens")), 1)

	_step_seconds(loom, 1.35, dt, Vector3(0.0, 0.5, 42.0), Vector3(0.0, 0.0, 14.0))
	loom.call("queue_hit", "bell_core", "ram", 150.0, false, 2, false)
	_step_seconds(loom, 0.35, dt, Vector3(0.0, 0.5, 42.0), Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("Bell core hit triggers jackpot_meltdown", String(loom.call("state_name")), "jackpot_meltdown")

	loom.free()


func _test_world4_kiln_heart(dt: float) -> void:
	var kiln := _spawn_fresh("kiln_heart", {"cycles": 1})
	var apron := Vector3(16.0, 0.5, 6.0)

	_held = _t.check("Kiln-Heart starts below thermal shock heat", not bool(kiln.call("draught_active")))
	kiln.call("queue_hit", "valve_0", "ram", 120.0, false, 1, false)
	kiln.call("step_sim", dt, apron, Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("Cold valve hit does not trigger Thermal Shock", int(kiln.call("snapshot")["thermal_shocks"]), 0)

	kiln.call("queue_hit", "flue_0", "ram", 130.0, false, 1, false)
	kiln.call("step_sim", dt, apron, Vector3(0.0, 0.0, 14.0))
	_held = _t.check("Stoking flue activates Flue Draught above heat threshold", bool(kiln.call("draught_active")))

	kiln.call("queue_hit", "valve_0", "harpoon", 140.0, false, 2, true)
	kiln.call("step_sim", dt, apron, Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("Hot quench valve triggers Thermal Shock #1", int(kiln.call("snapshot")["thermal_shocks"]), 1)
	_held = _t.eq("Thermal Shock shatters an iron boiler hoop", int(kiln.call("snapshot")["hoops_intact"]), 2)
	_held = _t.eq("Thermal Shock unlatches a flue door", int(kiln.call("unlatched_flue_count")), 1)

	kiln.call("queue_hit", "flue_1", "ram", 130.0, false, 1, false)
	kiln.call("step_sim", dt, apron, Vector3(0.0, 0.0, 14.0))
	kiln.call("queue_hit", "flue_2", "ram", 130.0, false, 1, false)
	kiln.call("step_sim", dt, apron, Vector3(0.0, 0.0, 14.0))
	kiln.call("queue_hit", "valve_1", "ram", 130.0, false, 1, false)
	kiln.call("step_sim", dt, apron, Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("2 Thermal Shocks breach Kiln-Heart early", String(kiln.call("state_name")), "core_exposed")
	_held = _t.eq("Kiln-Heart counts thermal shock early_opens", int(kiln.get("early_opens")), 1)

	_step_seconds(kiln, 1.35, dt, Vector3(0.0, 0.5, 42.0), Vector3(0.0, 0.0, 14.0))
	kiln.call("queue_hit", "ingot_core", "slam", 160.0, true, 2, false)
	_step_seconds(kiln, 3.0, dt, Vector3(0.0, 0.5, 42.0), Vector3(0.0, 0.0, 14.0))
	_held = _t.eq("Final chunk transitions Kiln-Heart to collapsed", String(kiln.call("state_name")), "collapsed")
	_step_seconds(kiln, 1.9, dt, Vector3(0.0, 0.5, 42.0), Vector3(0.0, 0.0, 14.0))
	var dome := kiln.get_node_or_null("KilnHull/BottleDome") as Node3D
	_held = _t.check("Collapse blows BottleDome off leaving kiln stump", dome != null and dome.scale.x < 0.2,
		"scale=%.3f" % (dome.scale.x if dome != null else -1.0))

	kiln.free()


func _test_live_yard_and_console() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	var yard: Yard = Yard.hook(game, "bash_showcase", 1)
	var max_wait := ceili(Engine.physics_ticks_per_second * 2.5)
	var wait_ticks := 0
	while not is_instance_valid(yard.bash_toy) and wait_ticks < max_wait:
		await physics_frame
		wait_ticks += 1
	_held = _t.check("Yard.hook('bash_showcase') spawns initial centerpiece", is_instance_valid(yard.bash_toy), "ticks=%d" % wait_ticks)
	if is_instance_valid(yard.bash_toy):
		_held = _t.eq("bash_showcase starts on W1 lockhouse", String(yard.bash_toy.call("bash_toy_id")), "lockhouse")
		_held = _t.eq("cycle_bash_toy_world switches W1 -> W2 hoist_maw", String(yard.cycle_bash_toy_world()), "hoist_maw")
		await physics_frame
		_held = _t.eq("cycle_bash_toy_world switches W2 -> W3 gale_loom", String(yard.cycle_bash_toy_world()), "gale_loom")
		await physics_frame
		_held = _t.eq("cycle_bash_toy_world switches W3 -> W4 kiln_heart", String(yard.cycle_bash_toy_world()), "kiln_heart")
		await physics_frame
		_held = _t.eq("cycle_bash_toy_world wraps W4 -> W1 lockhouse", String(yard.cycle_bash_toy_world()), "lockhouse")
		await physics_frame

		# Live DevConsole 4-world commands.
		var console := DevConsole.new()
		game.add_child(console)
		console.setup(game)
		var list_reply: String = console.commands.run_one("bash_toy list")
		_held = _t.check("DevConsole 'bash_toy list' prints all 4 worlds",
			not list_reply.begins_with("!") and list_reply.contains("lockhouse") and list_reply.contains("hoist_maw")
			and list_reply.contains("gale_loom") and list_reply.contains("kiln_heart"), list_reply)
		var w2_reply: String = console.commands.run_one("bash_toy spawn w2")
		_held = _t.check("DevConsole 'bash_toy spawn w2' spawns hoist_maw",
			not w2_reply.begins_with("!") and w2_reply.contains("hoist_maw"), w2_reply)
		await physics_frame
		var hit_reply: String = console.commands.run_one("bash_toy hit")
		_held = _t.check("DevConsole default 'bash_toy hit' hits hoist_maw tendon",
			not hit_reply.begins_with("!") and hit_reply.contains("damaged"), hit_reply)
		var next_reply: String = console.commands.run_one("bash_toy next")
		_held = _t.check("DevConsole 'bash_toy next' advances to gale_loom",
			not next_reply.begins_with("!") and next_reply.contains("gale_loom"), next_reply)
		await physics_frame
		var w4_reply: String = console.commands.run_one("bash_toy spawn kiln_heart")
		_held = _t.check("DevConsole 'bash_toy spawn kiln_heart' spawns W4 kiln_heart",
			not w4_reply.begins_with("!") and w4_reply.contains("kiln_heart"), w4_reply)
		await physics_frame
		var state_reply: String = console.commands.run_one("bash_toy state core_exposed")
		_held = _t.check("DevConsole 'bash_toy state core_exposed' opens kiln_heart",
			not state_reply.begins_with("!") and state_reply.contains("core_exposed"), state_reply)
		console.queue_free()
	game.queue_free()
	await process_frame
