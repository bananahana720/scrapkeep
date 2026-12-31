extends SceneTree

const Game := preload("res://src/game.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const Combat := preload("res://src/combat/combat.gd")
const CampHub := preload("res://src/world/camp_hub.gd")
const CampSandbox := preload("res://src/world/camp_sandbox.gd")
const CampEnemyPicker := preload("res://src/ui/camp_enemy_picker.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Flow := preload("res://src/core/flow.gd")
const Profile := preload("res://src/core/profile.gd")
const Screens := preload("res://src/ui/screens.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Intent := preload("res://src/movement/intent.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const WeaponEjectFx := preload("res://src/presentation/weapon_eject_fx.gd")
const SoundEdges := preload("res://tests/sound_edges_test.gd")
const Practice := preload("res://tools/support/camp_practice.gd")
const T := preload("res://tests/support/t.gd")

const NEW_SFX_IDS := [
	"wf_sable_spark", "wf_sable_turret", "wf_sable_vent", "wf_imp_arc",
	"wf_rivet_shot", "wf_rivet_hot", "wf_imp_machinist",
	"wf_kest_lob", "wf_kest_dud_click", "wf_imp_ordnance",
	"wf_tarn_shear", "wf_tarn_bleed", "wf_imp_shear",
	"wf_tally_stamp", "wf_tally_jam", "wf_imp_stamp",
	"wf_cannon_pulse", "wf_cannon_vent", "wf_imp_breech",
	"wf_patch_fork", "wf_imp_splice",
	"cadence_patch_bridge_open", "cadence_patch_splice_hit", "cadence_patch_vent",
]

var _t := T.new("weapon_feel_prototype_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	WeaponFeelRegistry.reset_for_tests()
	_test_profiles_and_registry()
	_test_active_mechanics_all_pilots()
	_test_ballistics_clock_invariance()
	_test_tactile_audio_and_reticle()
	_test_camera_kick_and_aim_guard()
	await _test_eject_fx()
	await _test_recoil_momentum_and_live_sandbox()
	WeaponFeelRegistry.reset_for_tests()
	MotionPrefs.reduced_motion = false
	quit(_t.verdict())


func _check(label: String, ok: bool, detail := "") -> void:
	var _passed := _t.check(label, ok, detail)


func _eq(label: String, got: Variant, want: Variant) -> void:
	var _passed: Variant = _t.eq(label, got, want)


func _press() -> Intent:
	var i := Intent.new()
	i.fire_pressed = true
	i.fire_held = true
	return i


func _hold() -> Intent:
	var i := Intent.new()
	i.fire_held = true
	return i


func _tap() -> Intent:
	var i := Intent.new()
	i.fire_pressed = true
	return i


func _release() -> Intent:
	var i := Intent.new()
	i.fire_released = true
	return i


func _idle() -> Intent:
	return Intent.new()


# --- 1. Resource Profiles & Registry -----------------------------------------------------------

func _test_profiles_and_registry() -> void:
	_check("the ordinary game keeps its own guns", WeaponFeelRegistry.DEFAULT_MODE == WeaponFeelRegistry.MODE_OLD and WeaponFeelRegistry.profile_for("rapid_laser") == null)
	var _new_mode := WeaponFeelRegistry.set_mode(WeaponFeelRegistry.MODE_NEW)
	var ids := WeaponFeelRegistry.PROFILE_PATHS.keys()
	_eq("all 8 weapon .tres profiles are registered", ids.size(), 8)
	for id: String in ids:
		var prof := WeaponFeelRegistry.profile_for(id)
		_check("%s profile loads as WeaponFeelProfile" % id, prof is WeaponFeelProfile, str(prof))
		if prof is WeaponFeelProfile:
			var errs: Array[String] = prof.validate()
			_eq("%s .tres profile passes validate()" % id, errs, [])
			_check("%s has non-empty fire_sfx_id in SfxBank" % id, prof.fire_sfx_id != "" and SfxBank.has_recipe(prof.fire_sfx_id), prof.fire_sfx_id)
	_eq("alias fan_burst maps to rapid_laser", WeaponFeelRegistry.canonical_id("fan_burst"), "rapid_laser")
	_eq("alias balance_due maps to ledger_reader", WeaponFeelRegistry.canonical_id("balance_due"), "ledger_reader")
	_eq("alias claw_rake maps to claw_sweep", WeaponFeelRegistry.canonical_id("claw_rake"), "claw_sweep")

	var _old_mode := WeaponFeelRegistry.set_mode(WeaponFeelRegistry.MODE_OLD)
	_check("Old mode hides all WeaponFeelProfiles", not WeaponFeelRegistry.is_new() and WeaponFeelRegistry.profile_for("rapid_laser") == null)
	_check("raw_profile_for still inspects .tres even in Old mode", WeaponFeelRegistry.raw_profile_for("rapid_laser") != null)
	var _toggled := WeaponFeelRegistry.toggle_mode()
	_check("toggle_mode returns to New hardware mode", WeaponFeelRegistry.is_new() and WeaponFeelRegistry.profile_for("rapid_laser") != null)

	# Planted fault: invalid profile must be caught by validate().
	var bad := WeaponFeelProfile.new()
	bad.weapon_id = ""
	bad.mechanic_kind = "invented_kind"
	bad.heat_seam_range = Vector2(0.9, 0.2)
	bad.delivery_mode = "warp_beam"
	bad.eject_pool = "confetti"
	var bad_errs: Array[String] = bad.validate()
	_check("planted: invalid WeaponFeelProfile is caught by validate()", bad_errs.size() >= 4, str(bad_errs))


# --- 2. Active Mechanics Across All 7 Pilots at 60 / 90 / 120 Hz -------------------------------

func _test_active_mechanics_all_pilots() -> void:
	for hz: int in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		_check_sable_coil_peak(hz, dt)
		_check_rivet_iron_heat(hz, dt)
		_check_kest_primer_skim(hz, dt)
		_check_tarn_piston_latch(hz, dt)
		_check_tally_escapement(hz, dt)
		_check_cannon_breech(hz, dt)
		_check_patch_phase_snap(hz, dt)

	# Old baseline passthrough guard: null profile yields mechanical_mode == false and zero faults.
	var pat_r: Pattern = Weapons.base(Weapons.RAPID_LASER)
	var old_drv := WeaponDriver.new()
	old_drv.reset(pat_r)
	old_drv.set_feel_profile(null)
	var base_dt := 1.0 / float(Engine.physics_ticks_per_second)
	var _s1 := old_drv.step(base_dt, _press(), Weapons.RAPID_LASER, pat_r, pat_r.rate)
	var osnap := old_drv.state_snapshot()
	_check("Old baseline driver reports mechanical_mode == false", not bool(osnap["mechanical_mode"]) and String(osnap["mechanic_kind"]) == "legacy", str(osnap))


func _row(shots: Array) -> Dictionary:
	return shots[0]


func _step_for(drv: WeaponDriver, pat: Pattern, weapon: String, intent: Intent, seconds: float, dt: float, ctx_data := {}) -> void:
	var ticks := maxi(1, roundi(seconds / dt))
	for _i in ticks:
		var _shots := drv.step(dt, intent, weapon, pat, pat.rate, ctx_data)


func _check_sable_coil_peak(hz: int, dt: float) -> void:
	var pat: Pattern = Weapons.base(Weapons.ARC_CASTER)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.ARC_CASTER)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# 3 quick taps build 3 primed coil stacks.
	for _k in 3:
		var _s2 := drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
		var _s3 := drv.step(dt, _release(), Weapons.ARC_CASTER, pat, pat.rate)
		_step_for(drv, pat, Weapons.ARC_CASTER, _idle(), 0.25, dt)
	var primed := int(drv.state_snapshot()["primed_stacks"])
	_eq("Sable %d Hz: 3 taps prime 3 coil stacks" % hz, primed, 3)
	# Hold charge into Peak Overcharge sweet-spot and release.
	var _s4 := drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
	var saw_peak := false
	for _i in ceili(1.6 / dt):
		var _s5 := drv.step(dt, _hold(), Weapons.ARC_CASTER, pat, pat.rate)
		if String(drv.state_snapshot()["overcharge_state"]) == "peak":
			saw_peak = true
			break
	var rel: Array = drv.step(dt, _release(), Weapons.ARC_CASTER, pat, pat.rate)
	var fired_overcharge := rel.size() > 0 and String(_row(rel).get("kind", "")) == WeaponDriver.SHOT_OVERCHARGE
	_check("Sable %d Hz: releasing in peak fires SHOT_OVERCHARGE" % hz, saw_peak and fired_overcharge, "peak=%s rel=%s" % [saw_peak, str(rel)])
	# Hold past overcook -> blowback fault -> vent clear.
	_step_for(drv, pat, Weapons.ARC_CASTER, _idle(), 0.6, dt)
	var _s6 := drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
	var faulted := false
	for _i in ceili(2.5 / dt):
		var _s7 := drv.step(dt, _hold(), Weapons.ARC_CASTER, pat, pat.rate)
		if bool(drv.state_snapshot()["fault_active"]):
			faulted = true
			break
	_check("Sable %d Hz: overcooking triggers coil blowback fault" % hz, faulted)
	var cleared := false
	for _i in ceili(1.5 / dt):
		var _s8 := drv.step(dt, _idle(), Weapons.ARC_CASTER, pat, pat.rate)
		if String(drv.state_snapshot()["vent_state"]) == "open":
			var _s9 := drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
			cleared = not bool(drv.state_snapshot()["fault_active"])
			break
	_check("Sable %d Hz: pressing in Coil Purge window clears fault" % hz, cleared)


func _check_rivet_iron_heat(hz: int, dt: float) -> void:
	var pat: Pattern = Weapons.base(Weapons.RAPID_LASER)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.RAPID_LASER)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	var saw_seam := false
	var faulted := false
	# Fanning the cylinder while sprinting pushes iron heat cleanly through Red-Hot Seam ("seam") and across reload into Breech Lock.
	var _s10 := drv.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
	for _i in ceili(2.4 / dt):
		var _s11 := drv.step(dt, _hold(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
		var sn := drv.state_snapshot()
		if String(sn["heat_zone"]) == "seam":
			saw_seam = true
		if bool(sn["fault_active"]):
			faulted = true
			break
	_check("Rivet %d Hz: firing climbs into Red-Hot Seam" % hz, saw_seam)
	_check("Rivet %d Hz: sustained heat past 1.0 triggers Breech Lock fault" % hz, faulted, str(drv.state_snapshot()))
	# Planted fault (at 60 Hz): tapping before vent window spends the notch without clearing.
	if hz == 60:
		var drv_miss := WeaponDriver.new()
		drv_miss.reset(pat)
		drv_miss.set_feel_profile(prof)
		var _s12 := drv_miss.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
		for _i in ceili(2.4 / dt):
			var _s13 := drv_miss.step(dt, _hold(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
			if bool(drv_miss.state_snapshot()["fault_active"]):
				break
		var _s14 := drv_miss.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate)
		var ms := drv_miss.state_snapshot()
		_check("planted: early vent tap spends notch and keeps fault locked", bool(ms["fault_active"]) and String(ms["vent_state"]) == "spent", str(ms))
	var vented := false
	for _i in ceili(1.5 / dt):
		var _s15 := drv.step(dt, _idle(), Weapons.RAPID_LASER, pat, pat.rate)
		if String(drv.state_snapshot()["vent_state"]) == "open":
			var _s16 := drv.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate)
			vented = not bool(drv.state_snapshot()["fault_active"])
			break
	_check("Rivet %d Hz: Vent Slam notch clears Breech Lock" % hz, vented)


func _check_kest_primer_skim(hz: int, dt: float) -> void:
	var pat: Pattern = Weapons.base(Weapons.STICKY_CHARGE)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.STICKY_CHARGE)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Hold into hot primer window and release -> hot throw.
	var _s17 := drv.step(dt, _press(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
	var saw_primer := false
	for _i in ceili(1.0 / dt):
		var _s18 := drv.step(dt, _hold(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
		if bool(drv.state_snapshot()["primer_hot"]):
			saw_primer = true
			break
	var rel: Array = drv.step(dt, _release(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
	_check("Kest %d Hz: holding enters primer_hot and releases armed lob" % hz, saw_primer and rel.size() > 0 and bool(_row(rel).get("primer_hot", false)), str(rel))
	# Overcook triggers misfire.
	var drv2 := WeaponDriver.new()
	drv2.reset(pat)
	drv2.set_feel_profile(prof)
	var _s19 := drv2.step(dt, _press(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
	var misfired := false
	for _i in ceili(2.5 / dt):
		var s: Array = drv2.step(dt, _hold(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
		if s.size() > 0 and String(_row(s).get("kind", "")) == WeaponDriver.SHOT_MISFIRE:
			misfired = true
			break
	_check("Kest %d Hz: holding past primer overcook fires SHOT_MISFIRE" % hz, misfired)


func _check_tarn_piston_latch(hz: int, dt: float) -> void:
	var pat: Pattern = Weapons.base(Weapons.CLAW_SWEEP)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.CLAW_SWEEP)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Beat 1
	var s1: Array = drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
	_check("Tarn %d Hz: Beat 1 fires" % hz, s1.size() == 1)
	# Wait until cooldown finishes, then press immediately inside crisp Beat-2 latch window.
	for _i in ceili(0.6 / dt):
		var _s20 := drv.step(dt, _idle(), Weapons.CLAW_SWEEP, pat, pat.rate)
		if drv.cooldown_s() <= 0.0:
			break
	var s2: Array = drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
	var latched := bool(drv.state_snapshot()["piston_latched"])
	_check("Tarn %d Hz: crisp Beat 2 sets piston_latched" % hz, s2.size() == 1 and latched, str(drv.state_snapshot()))
	# Wait for Beat-3 open window and fire Heavy Rend.
	var rend := false
	for _i in ceili(1.0 / dt):
		var _s21 := drv.step(dt, _idle(), Weapons.CLAW_SWEEP, pat, pat.rate)
		if String(drv.state_snapshot()["window"]) == "open":
			var s3: Array = drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
			rend = s3.size() == 1 and String(_row(s3).get("kind", "")) == WeaponDriver.SHOT_BEAT_3
			break
	_check("Tarn %d Hz: Beat 3 fires heavy_rend" % hz, rend)
	# Return Vent notch opens during Beat-3 recovery via rhythm_state.
	var return_vent := false
	for _i in ceili(1.2 / dt):
		var _s22 := drv.step(dt, _idle(), Weapons.CLAW_SWEEP, pat, pat.rate)
		if String(drv.state_snapshot()["rhythm_state"]) == "open":
			var _s23 := drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
			return_vent = bool(drv.state_snapshot()["return_pressurized"])
			break
	_check("Tarn %d Hz: Return Vent notch pressurizes recovery" % hz, return_vent)


func _check_tally_escapement(hz: int, dt: float) -> void:
	var pat: Pattern = Weapons.base(Weapons.LEDGER_READER)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.LEDGER_READER)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Stamp 1 opens beat cycle; 4 timed paid stamps trigger Audit Close.
	var saw_audit := false
	var _s24 := drv.step(dt, _press(), Weapons.LEDGER_READER, pat, pat.rate)
	for _stamp in 6:
		for _i in ceili(1.5 / dt):
			var _s25 := drv.step(dt, _idle(), Weapons.LEDGER_READER, pat, pat.rate)
			if String(drv.state_snapshot()["window"]) == "open":
				var shots: Array = drv.step(dt, _press(), Weapons.LEDGER_READER, pat, pat.rate)
				if shots.size() > 0 and String(_row(shots).get("kind", "")) == WeaponDriver.SHOT_AUDIT_CLOSE:
					saw_audit = true
				break
		if saw_audit:
			break
	_check("Tally %d Hz: 4th rhythmic stamp fires SHOT_AUDIT_CLOSE" % hz, saw_audit)


func _check_cannon_breech(hz: int, dt: float) -> void:
	var pat: Pattern = Weapons.base(Weapons.CANNON_LANE)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.CANNON_LANE)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Hold to Rail lock, release -> fires rail and opens Breech Cycle recovery notch via rhythm_state.
	var _s26 := drv.step(dt, _press(), Weapons.CANNON_LANE, pat, pat.rate)
	for _i in ceili(1.2 / dt):
		var _s27 := drv.step(dt, _hold(), Weapons.CANNON_LANE, pat, pat.rate)
		if String(drv.state_snapshot()["lock_stage"]) == WeaponDriver.SHOT_RAIL:
			break
	var rel: Array = drv.step(dt, _release(), Weapons.CANNON_LANE, pat, pat.rate)
	_check("Cannon %d Hz: Rail fires and builds thermal heat" % hz, rel.size() > 0 and float(drv.state_snapshot()["heat"]) > 0.0, str(rel))
	var cycled := false
	for _i in ceili(1.2 / dt):
		var _s28 := drv.step(dt, _idle(), Weapons.CANNON_LANE, pat, pat.rate)
		if String(drv.state_snapshot()["rhythm_state"]) == "open":
			var _s29 := drv.step(dt, _press(), Weapons.CANNON_LANE, pat, pat.rate)
			cycled = bool(drv.state_snapshot()["breech_primed"])
			break
	_check("Cannon %d Hz: Breech Cycle recovery tap sets breech_primed" % hz, cycled)


func _check_patch_phase_snap(hz: int, dt: float) -> void:
	var pat: Pattern = Weapons.base(Weapons.FORKED_LEAD)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.FORKED_LEAD)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Hold auto-fire to widen phase drift.
	_step_for(drv, pat, Weapons.FORKED_LEAD, _hold(), 0.7, dt)
	var gap := float(drv.state_snapshot()["phase_gap"])
	_check("Patch %d Hz: sustained fire widens phase_gap drift" % hz, gap > 0.15, "gap=%.3f" % gap)
	# Pause and resume in Phase Snap beat 3 times -> Short Circuit on 3rd!
	var saw_snap := false
	var saw_short := false
	for _rep in 3:
		var opened := false
		for _i in ceili(0.8 / dt):
			var _s30 := drv.step(dt, _idle(), Weapons.FORKED_LEAD, pat, pat.rate)
			if String(drv.state_snapshot()["rhythm_state"]) == "open":
				opened = true
				break
		if opened:
			var shots: Array = drv.step(dt, _press(), Weapons.FORKED_LEAD, pat, pat.rate)
			if shots.size() > 0:
				var kind := String(_row(shots).get("kind", ""))
				if kind == WeaponDriver.SHOT_PHASE_SNAP:
					saw_snap = true
				elif kind == WeaponDriver.SHOT_SHORT_CIRCUIT:
					saw_short = true
			_step_for(drv, pat, Weapons.FORKED_LEAD, _hold(), 0.15, dt)
	_check("Patch %d Hz: Phase Snap rhythm fires SHOT_PHASE_SNAP and 3rd fires SHOT_SHORT_CIRCUIT" % hz, saw_snap and saw_short, "snap=%s short=%s" % [saw_snap, saw_short])


# --- 3. Analytic Ballistics & Clock Invariance (60 / 90 / 120 Hz) ------------------------------

func _test_ballistics_clock_invariance() -> void:
	var origin := Vector3(0.0, 2.0, 0.0)
	var dir := Vector3(0.0, 0.0, -1.0)
	var std_bolt := {
		"origin": origin, "dir": dir, "right": Vector3.RIGHT, "up": Vector3.UP,
		"speed": 42.0, "leg_v0": 42.0, "accel": 12.0, "min_speed": 10.0, "max_speed": 140.0,
		"max_dist": 60.0, "gravity": 18.0, "shape_mode": "",
	}
	var ref_pos: Vector3 = Bolts.eval_leg(std_bolt, 0.5)["pos"]
	for hz: int in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		var t := 0.0
		var ticks := roundi(0.5 / dt)
		for _i in ticks:
			t += dt
		var pos: Vector3 = Bolts.eval_leg(std_bolt, t)["pos"]
		_check("ballistics standard drop+accel invariant at %d Hz" % hz, pos.distance_to(ref_pos) < 0.005 and pos.y < origin.y, "dist=%.4f y=%.3f" % [pos.distance_to(ref_pos), pos.y])

	# Tarn crescent lateral arc peaks mid-flight.
	var cres_bolt := {
		"origin": origin, "dir": dir, "right": Vector3.RIGHT, "up": Vector3.UP,
		"speed": 48.0, "leg_v0": 48.0, "accel": 0.0, "min_speed": 10.0, "max_speed": 140.0,
		"max_dist": 18.0, "gravity": 4.0, "shape_mode": "crescent",
		"arc_start_deg": -40.0, "arc_end_deg": 38.0, "arc_r_start": 1.3, "arc_r_end": 18.0, "arc_cant_deg": 10.0,
	}
	var cres_mid: Vector3 = Bolts.eval_leg(cres_bolt, 0.12)["pos"]
	_check("Tarn crescent delivery sweeps laterally along right axis", absf(cres_mid.x) > 0.3, str(cres_mid))

	# Patch twin converging pinch meets at focus distance (18 m at 60 m/s -> t = 0.3 s).
	var left_bolt := {
		"origin": origin, "dir": dir, "right": Vector3.RIGHT, "up": Vector3.UP,
		"speed": 60.0, "leg_v0": 60.0, "accel": 0.0, "min_speed": 10.0, "max_speed": 140.0,
		"max_dist": 40.0, "gravity": 0.0, "shape_mode": "pinch",
		"pinch_side": -1.0, "pinch_offset_m": 0.85, "pinch_focus_m": 18.0,
	}
	var right_bolt := left_bolt.duplicate()
	right_bolt["pinch_side"] = 1.0
	var left_at: Vector3 = Bolts.eval_leg(left_bolt, 0.3)["pos"]
	var right_at: Vector3 = Bolts.eval_leg(right_bolt, 0.3)["pos"]
	_check("Patch twin pinch bolts converge cleanly at focus distance (18 m)", absf(left_at.x - right_at.x) < 0.01, "left=%.4f right=%.4f" % [left_at.x, right_at.x])


# --- 4. Tactile Audio Recipes & AimReticle Patch + Hardware Instruments ------------------------

func _test_tactile_audio_and_reticle() -> void:
	var blip_size := int(0.12 * SfxBank.RATE)
	var edge_bad: Array = []
	var peak_bad: Array = []
	var blip_bad: Array = []
	for id: String in NEW_SFX_IDS:
		_check("SfxBank has recipe for %s" % id, SfxBank.has_recipe(id))
		var buf := SfxBank.samples(id)
		if buf.size() == blip_size or buf.is_empty():
			blip_bad.append("%s(%d)" % [id, buf.size()])
		var faults := SoundEdges.faults(buf)
		if not faults.is_empty():
			edge_bad.append("%s:%s" % [id, str(faults)])
		var peak := 0.0
		for v in buf:
			peak = maxf(peak, absf(v))
		var peak_db := linear_to_db(maxf(peak, 0.000001)) + SfxBank.trim_db(id)
		if peak_db > -1.5:
			peak_bad.append("%s(%.2f dB)" % [id, peak_db])
	_eq("all 24 new weapon SFX bake distinct non-blip buffers", blip_bad, [])
	_eq("all 24 new weapon SFX pass SoundEdges clean start/end", edge_bad, [])
	_eq("all 24 new weapon SFX stay below -1.5 dBTP after trim", peak_bad, [])

	# AimReticle legacy hold_auto guard vs New Patch phase_snap instrument.
	var legacy_auto := AimReticle.cadence_marks({"trigger": "hold_auto", "mag": 6, "chamber": 3}, ClassDef.PATCH_COLOR)
	_eq("legacy hold_auto without mechanical_mode still returns []", legacy_auto, [])

	for state_row: Dictionary in [
		{"name": "rest", "rhythm_state": "idle", "vent_state": "idle", "last_shot": "auto", "mint": []},
		{"name": "open", "rhythm_state": "open", "vent_state": "idle", "last_shot": "auto", "mint": ["jaw_open", "bridge_open"]},
		{"name": "hit", "rhythm_state": "hit", "vent_state": "idle", "last_shot": "phase_snap", "mint": []},
		{"name": "vent", "rhythm_state": "spent", "vent_state": "hit", "last_shot": "auto", "mint": []},
	]:
		var snap := {
			"trigger": "hold_auto", "mechanical_mode": true, "mechanic_kind": "phase_snap",
			"phase_gap": 0.45, "combo_count": 2, "combo_max": 3,
			"rhythm_state": state_row["rhythm_state"], "vent_state": state_row["vent_state"],
			"last_shot": state_row["last_shot"],
		}
		var marks := AimReticle.cadence_marks(snap, ClassDef.PATCH_COLOR, 0.02)
		_check("Patch %s draws reticle marks" % state_row["name"], marks.size() >= 6, str(marks.size()))
		var nearest := INF
		var has_brass := false
		var mint: Array = state_row["mint"]
		var mint_bad: Array = []
		for m: Dictionary in marks:
			nearest = minf(nearest, AimReticle.mark_reach(m))
			var col := Color(m["color"], 1.0)
			if col.is_equal_approx(Palette.BRASS):
				has_brass = true
			if col.is_equal_approx(EventKinds.role_color("live")) and not mint.has(m["role"]):
				mint_bad.append(m["role"])
		_check("Patch %s clears DOT_CLEAR, avoids brass, reserves mint" % state_row["name"],
			nearest > AimReticle.DOT_CLEAR and not has_brass and mint_bad.is_empty(),
			"nearest=%.2f brass=%s mint_bad=%s" % [nearest, has_brass, str(mint_bad)])


# --- 5. Camera Kick Curves & Aim Never Clamped Guard -------------------------------------------

func _test_camera_kick_and_aim_guard() -> void:
	MotionPrefs.reduced_motion = false
	var cam := ChaseCamera.new()
	root.add_child(cam)
	cam.yaw = 0.25
	cam.pitch = -0.18
	var yaw0: float = cam.yaw
	var pitch0: float = cam.pitch
	var step_dt := 1.0 / float(Engine.physics_ticks_per_second)
	cam.recoil_kick_curve(0.16, 0.05, 0.02, 1.4, 0.6, 1.2, 0.08, 320.0, 20.0)
	cam.step_weapon_kick(step_dt)
	var kick_pos: Vector3 = cam.weapon_kick_offset()
	var kick_ang: Vector2 = cam.weapon_kick_angles()
	_check("ChaseCamera recoil_kick_curve drives visual kick offset & pitch", kick_pos.length() > 0.01 and absf(kick_ang.x) > 0.001, "pos=%s ang=%s" % [kick_pos, kick_ang])
	_check("ChaseCamera kick NEVER mutates player yaw or pitch",
		is_equal_approx(cam.yaw, yaw0) and is_equal_approx(cam.pitch, pitch0),
		"yaw=%.4f pitch=%.4f" % [cam.yaw, cam.pitch])
	for _i in ceili(1.5 / step_dt):
		cam.step_weapon_kick(step_dt)
	_check("ChaseCamera kick spring settles cleanly back to rest", cam.weapon_kick_offset().length() < 0.005, str(cam.weapon_kick_offset()))
	# Reduced motion guard.
	MotionPrefs.reduced_motion = true
	cam.recoil_kick_curve(0.25, 0.08, 0.03, 1.8, 1.0, 1.5, 0.08, 320.0, 20.0)
	cam.step_weapon_kick(step_dt)
	_check("MotionPrefs.reduced_motion zeroes weapon camera kick", cam.weapon_kick_offset().length() < 0.0001 and cam.weapon_kick_angles().length() < 0.0001)
	MotionPrefs.reduced_motion = false
	cam.free()


# --- 6. WeaponEjectFx Pooling & Reset ----------------------------------------------------------

func _test_eject_fx() -> void:
	var fx := WeaponEjectFx.new()
	root.add_child(fx)
	fx.setup(null)
	var prof_hw := WeaponFeelRegistry.raw_profile_for(Weapons.RAPID_LASER)
	var prof_flat := WeaponFeelRegistry.raw_profile_for(Weapons.LEDGER_READER)
	fx.spawn_for_shot(prof_hw, Vector3(0.0, 1.2, 0.0), Vector3.FORWARD, false)
	fx.spawn_for_shot(prof_flat, Vector3(0.0, 1.2, 0.0), Vector3.FORWARD, true)
	_eq("WeaponEjectFx uses exactly 2 MultiMesh draw calls", fx.DRAWS, 2)
	_check("WeaponEjectFx spawns pooled hardware and flat card ejecta", fx.live_count() >= 2, str(fx.live_count()))
	var step_dt := 1.0 / float(Engine.physics_ticks_per_second)
	for _i in ceili(0.5 / step_dt):
		fx._process(step_dt)
	fx.reset_for_tests()
	_eq("WeaponEjectFx.reset_for_tests clears all pooled ejecta", fx.live_count(), 0)
	fx.free()
	await process_frame


# --- 7. Sacred Momentum Recoil & Live Sandbox Old vs. New Toggle -------------------------------

func _length(v: Vector3) -> float:
	return v.length()


func _rise(v: Vector3) -> float:
	return v.y


# One rule for every gun: a shot in its lit window, fired away from where the ball is going, throws the ball on. Nothing else moves it.
func _test_kick(game: Game, yard: Vector3) -> void:
	var feel: Resource = WeaponFeelRegistry.raw_profile_for("arc_caster")
	var timed := {"kind": WeaponDriver.SHOT_OVERCHARGE}
	var player: PlayerBall = game.player
	var combat: Combat = game.combat
	var kick := func(aim: Vector3, shot: Dictionary, speed: float, high: bool) -> Vector3:
		player.reset_to(yard + Vector3(0.0, 1.05, 4.0), Vector3.FORWARD)
		player.add_velocity(Vector3.FORWARD * speed - player.planar_velocity())
		player.state.grounded = not high
		return combat.apply_weapon_recoil(feel, aim.normalized(), shot)
	_eq("a mistimed shot does not kick", kick.call(Vector3.BACK, {"kind": WeaponDriver.SHOT_CHARGED}, 18.0, true), Vector3.ZERO)
	for high: bool in [false, true]:
		var where := "in the air" if high else "on the ground"
		_eq("aiming ahead %s never slows" % where, kick.call(Vector3.FORWARD, timed, 18.0, high), Vector3.ZERO)
		_check("aiming sideways %s never turns" % where, _length(kick.call(Vector3.RIGHT, timed, 18.0, high)) < 0.001)
		var on: Vector3 = kick.call(Vector3.BACK, timed, 18.0, high)
		_check("aiming behind %s throws the ball on" % where, on.z < -1.0 and absf(on.x) < 0.001, str(on))
		var slant: Vector3 = kick.call(Vector3(1.0, 0.0, 1.0), timed, 18.0, high)
		_check("a slant shot %s adds less, and only along the way" % where, slant.z < 0.0 and slant.z > on.z and absf(slant.x) < 0.001, str(slant))
		_check("no kick %s takes the ball past 40" % where, _length(kick.call(Vector3.BACK, timed, 39.0, high)) <= 1.01)
	_check("aiming down in the air hops", _rise(kick.call(Vector3.DOWN, timed, 18.0, true)) > 2.0)
	_eq("aiming up never presses the ball down", kick.call(Vector3.UP, timed, 18.0, true), Vector3.ZERO)


# A timed lightning shot marks the machine it hits. The ram on it sends the lightning on, once, and harder for a harder ram.
func _test_live_mark(game: Game, sandbox: CampSandbox, marked: Node3D) -> void:
	var combat: Combat = game.combat
	var feel: Resource = WeaponFeelRegistry.raw_profile_for("arc_caster")
	var others: Array[Node3D] = []
	for i in 2:
		var other: Node3D = sandbox.spawn("chaser")
		other.set_physics_process(false)
		other.global_position = marked.global_position + Vector3(4.0 * (i + 1), 0.0, 0.0)
		others.append(other)
	await physics_frame
	var hp := func() -> float: return others.reduce(func(sum: float, e: Node3D) -> float: return sum + maxf(0.0, float(e.get("hp"))), 0.0)
	for body: Node3D in others + [marked]:
		body.set("hp", 9000.0)
	var shoot := func(kind: String, charge := 1.0) -> void:
		var rec := {"dir": Vector3.FORWARD, "max_dist": 40.0, "damage": 1.0}
		combat.stamp_ballistic_bolt(rec, feel, {"kind": kind, "charge": charge}, Vector3.ZERO)
		if int(rec.get("live_mark_jumps", 0)) > 0:
			combat.set_mark_live(marked, int(rec["live_mark_jumps"]))
	var ram := func(speed: float) -> float:
		var before: float = hp.call()
		combat.strike(marked, "ram", speed)
		return before - float(hp.call())
	shoot.call(WeaponDriver.SHOT_PLAIN)
	_eq("a ram after a quick spark stays on its machine", ram.call(24.0), 0.0)
	shoot.call(WeaponDriver.SHOT_CHARGED, 0.4)
	_eq("and so does one after a half charge", ram.call(24.0), 0.0)
	shoot.call(WeaponDriver.SHOT_CHARGED)
	var small: float = ram.call(24.0)
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	_check("a full charge let go late still sends some on, a timed one more", small > 0.0 and float(ram.call(24.0)) > small * 1.3, "%.1f" % small)
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	_check("a timed shot marks its machine", combat.live_mark_left(marked) > 2.9)
	var soft: float = ram.call(14.0)
	_check("the ram on a marked machine sends the lightning on", soft > 0.0, "%.1f" % soft)
	_eq("one mark serves one ram", ram.call(24.0), 0.0)
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	var beside: float = float(marked.get("hp"))
	combat.strike(others[0], "ram", 24.0)
	_check("a ram on the machine beside it sets the mark off too", combat.live_mark_left(marked) == 0.0 and float(marked.get("hp")) < beside)
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	others[1].global_position = marked.global_position + Vector3(combat.LIVE_MARK_RANGE_M + 3.0, 0.0, 0.0)
	combat.strike(others[1], "ram", 24.0)
	_check("a ram further off leaves the mark standing", combat.live_mark_left(marked) > 0.0)
	others[1].global_position = marked.global_position + Vector3(8.0, 0.0, 0.0)
	combat.strike(marked, "ram", 24.0)
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	var hard: float = ram.call(28.0)
	_check("a harder ram sends more", hard > soft * 1.2, "%.1f against %.1f" % [hard, soft])
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	for _i in ceili((combat.LIVE_MARK_SECONDS + 0.1) * Engine.physics_ticks_per_second):
		await physics_frame
	_eq("the mark runs out by itself", combat.live_mark_left(marked), 0.0)
	_eq("a mark left too long is spent", ram.call(24.0), 0.0)
	combat.set_mark_live(marked, 3)
	_check("a new mark on an old one gets its whole time", combat.live_mark_left(marked) > 2.9, "%.2f" % combat.live_mark_left(marked))
	combat.strike(marked, "ram", 24.0)
	var extra: Node3D = sandbox.spawn("chaser")
	extra.set_physics_process(false)
	extra.global_position = marked.global_position + Vector3(-3.0, 0.0, 0.0)
	await physics_frame
	combat.set_mark_live(extra, 3)
	extra.call("take_damage", 99999.0)
	_check("the mark of a machine that dies goes to the next one", combat.live_mark_left(marked) > 2.0)
	for other: Node3D in others:
		other.queue_free()


func _at(bolt: Dictionary, t: float) -> Vector3:
	return Bolts.eval_leg(bolt, t)["pos"]


# However fast the ball rolls and whichever way, each gun's bolt passes through what the crosshair was on.
func _test_lands_on_crosshair(game: Game) -> void:
	var combat: Combat = game.combat
	for id: String in ["arc_caster", "pylon_turret", "rapid_laser", "forked_lead", "cannon_lane"]:
		var feel: Resource = WeaponFeelRegistry.raw_profile_for(id)
		for kind: String in [WeaponDriver.SHOT_PLAIN, WeaponDriver.SHOT_CHARGED, WeaponDriver.SHOT_OVERCHARGE]:
			var worst := 0.0
			for far: float in [8.0, 25.0, 45.0]:
				for roll: Vector3 in [Vector3.ZERO, Vector3.RIGHT * 35.0, Vector3.BACK * 35.0]:
					var bolt := {"origin": Vector3.ZERO, "dir": Vector3.FORWARD, "max_dist": 60.0, "speed": 1.0, "damage": 1.0, "phase": 0.0}
					combat.stamp_ballistic_bolt(bolt, feel, {"kind": kind}, roll, far)
					var _plain := bolt.erase("shape_mode")
					var t: float = Bolts.leg_time(bolt["speed"], bolt["accel"], bolt["min_speed"], bolt["max_speed"], far)
					worst = maxf(worst, _at(bolt, t).distance_to(Vector3.FORWARD * far))
			_check("%s %s lands on the crosshair" % [id, kind], worst < 0.35, "%.2f m off" % worst)


func _test_recoil_momentum_and_live_sandbox() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await physics_frame

	var player: PlayerBall = game.player
	var combat: Combat = game.combat
	var camera: ChaseCamera = game.camera
	var flow: Flow = game.flow
	var screens: Screens = game.screens
	var audio: Audio = game.audio()
	var profile: Profile = game.ctx.profile
	var hub: CampHub = game.camp_hub
	hub.ensure_built()
	var _stood := Practice.stand(hub)
	var sandbox: CampSandbox = game.camp_sandbox()
	_check("game.camp_sandbox() locates CampSandbox node", sandbox != null, str(sandbox))
	var yard: Vector3 = hub.piece("camp_sandbox_yard").global_position
	var box: Vector3 = hub.socket("camp_call_box", "interact").origin
	var bench: Vector3 = sandbox.call("bench_position")
	_check("Test Bench sits inside yard fence and >= 6 m clear of Call Box",
		Vector2(bench.x - yard.x, bench.z - yard.z).length() < 21.0 and bench.distance_to(box) >= 6.0,
		"bench=%s box=%s" % [bench, box])

	var run_before := {"kills": game.run.kills, "hp": game.run.hp, "stage": game.run.stage, "mass": game.run.mass, "state": flow.state_name()}
	var profile_before := {
		"gen": profile.generation(),
		"last_pilot": profile.last_pilot(),
		"kills": profile.stat("kills"),
	}
	var class_before: Resource = game.run.class_def
	sandbox.met_override = CampSandbox.kinds()

	# Enter camp walk and roll into the sandbox yard.
	screens.toggle_camp()
	await physics_frame
	player.reset_to(yard + Vector3(0.0, 1.2, 4.0), Vector3.ZERO)
	await physics_frame
	await physics_frame
	await process_frame
	await process_frame

	_check("rolling into sandbox yard arms live fighting and shows reticle",
		sandbox.fighting() and game.hud.reticle.visible,
		"fighting=%s reticle=%s hud_vis=%s" % [sandbox.fighting(), game.hud.reticle.visible, game.hud.visible])

	# Verify camera sight ray is invariant under recoil kick on a live ChaseCamera.
	var sight_before: Transform3D = ChaseCamera.sight_view(camera.cam).global_transform
	camera.recoil_kick_curve(0.18, 0.05, 0.02, 1.5, 0.7, 1.2, 0.08, 320.0, 20.0)
	await process_frame
	var sight_after: Transform3D = ChaseCamera.sight_view(camera.cam).global_transform
	_check("live ChaseCamera sight ray is untouched by weapon recoil kick",
		sight_before.basis.z.dot(sight_after.basis.z) > 0.9999,
		"dot=%.6f" % sight_before.basis.z.dot(sight_after.basis.z))

	_test_kick(game, yard)
	_test_lands_on_crosshair(game)

	# Cycle all 7 pilots live in the sandbox and verify each equips its weapon & .tres profile.
	player.reset_to(yard + Vector3(0.0, 1.2, 4.0), Vector3.ZERO)
	await physics_frame
	var seen_pilots := {}
	for _p in 7:
		var pid: String = sandbox.call("active_pilot_id")
		seen_pilots[pid] = combat.active_weapon()
		_check("sandbox pilot %s equips active weapon with feel profile in New mode" % pid,
			combat.active_weapon() != "" and combat.weapon_driver.state_snapshot()["mechanical_mode"],
			"%s -> %s" % [pid, combat.active_weapon()])
		sandbox.call("cycle_pilot", 1)
		await physics_frame
	_eq("cycling pilots visits all 7 pilots live in the sandbox", seen_pilots.size(), 7)

	# Quick-toggle Old vs New live mid-sandbox and verify live weapon firing switches audio & driver mode!
	sandbox.call("select_pilot", "runner_gunner")
	await physics_frame
	var dummy: Node3D = sandbox.spawn("chaser")
	_check("spawned sandbox chaser for live A/B comparison", dummy != null)
	if dummy != null:
		dummy.set_physics_process(false)
		dummy.global_position = player.shown_position() + Vector3.FORWARD * 10.0
	await _test_live_mark(game, sandbox, dummy)
	camera.snap(Vector3.FORWARD, 0.0)
	var scripted := Intent.Scripted.new()
	player.source = scripted

	# Fire in NEW hardware mode
	sandbox.call("set_weapon_feel_mode", WeaponFeelRegistry.MODE_NEW)
	audio.reset_cue_log()
	scripted.press["fire_pressed"] = true
	scripted.hold["fire_held"] = true
	await physics_frame
	scripted.hold.clear()
	await physics_frame
	var new_shots: Array = audio.cue_log.filter(func(c: Array) -> bool: return c[0] == "shot_fired")
	_check("New mode sandbox shot fires hardware SFX (wf_rivet_shot) and heats weapon",
		new_shots.size() >= 1 and String(new_shots[0][1]) == "wf_rivet_shot" and float(combat.weapon_driver.state_snapshot()["heat"]) > 0.0,
		"shots=%s heat=%.2f" % [str(new_shots), float(combat.weapon_driver.state_snapshot()["heat"])])

	# Toggle to OLD baseline mode live
	sandbox.call("toggle_weapon_feel")
	_eq("toggle_weapon_feel switches live to Old baseline", sandbox.call("weapon_feel_mode"), WeaponFeelRegistry.MODE_OLD)
	_check("Old baseline clears feel_profile on weapon_driver", not combat.weapon_driver.state_snapshot()["mechanical_mode"])
	audio.reset_cue_log()
	for _i in 20:
		await physics_frame
	scripted.press["fire_pressed"] = true
	scripted.hold["fire_held"] = true
	await physics_frame
	scripted.hold.clear()
	await physics_frame
	var old_shots: Array = audio.cue_log.filter(func(c: Array) -> bool: return c[0] == "shot_fired")
	_check("Old mode sandbox shot reverts to legacy weapon_zap and mechanical_mode == false",
		old_shots.size() >= 1 and String(old_shots[0][1]) == "weapon_zap" and not bool(combat.weapon_driver.state_snapshot()["mechanical_mode"]),
		"shots=%s all=%s fighting=%s cd=%.3f mech=%s" % [str(old_shots), str(audio.cue_log), sandbox.fighting(), combat.weapon_driver.cooldown_s(), str(combat.weapon_driver.state_snapshot()["mechanical_mode"])])

	# Toggle back via Call Box picker button
	sandbox.open_picker()
	await process_frame
	var page: CampEnemyPicker = screens.walk_page()
	_check("Call Box opens with weapon rig and pilot buttons", page != null and page.feel_button != null and page.pilot_button != null)
	page.feel_button.pressed.emit()
	_eq("Call Box weapon rig button flips back to New hardware", sandbox.call("weapon_feel_mode"), WeaponFeelRegistry.MODE_NEW)
	page.back_button.pressed.emit()
	await process_frame

	# Leave camp walk and verify 100% sandbox isolation.
	screens.toggle_camp()
	await physics_frame
	await process_frame
	var run_after := {"kills": game.run.kills, "hp": game.run.hp, "stage": game.run.stage, "mass": game.run.mass, "state": flow.state_name()}
	var profile_after := {
		"gen": profile.generation(),
		"last_pilot": profile.last_pilot(),
		"kills": profile.stat("kills"),
	}
	_eq("leaving sandbox preserves run stats", run_after, run_before)
	_eq("leaving sandbox restores prior run.class_def", game.run.class_def, class_before)
	_eq("leaving sandbox leaves profile save untouched", profile_after, profile_before)
	_check("leaving sandbox disarms sandbox fighting and keeps flow in title", not sandbox.fighting() and flow.state_name() == "title")

	game.queue_free()
	await process_frame
