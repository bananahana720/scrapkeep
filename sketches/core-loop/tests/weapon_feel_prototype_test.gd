extends SceneTree

const Game := preload("res://src/game.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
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
	_t.check("the ordinary game keeps its own guns", WeaponFeelRegistry.DEFAULT_MODE == WeaponFeelRegistry.MODE_OLD and WeaponFeelRegistry.profile_for("rapid_laser") == null)
	WeaponFeelRegistry.set_mode(WeaponFeelRegistry.MODE_NEW)
	var ids := WeaponFeelRegistry.PROFILE_PATHS.keys()
	_t.eq("all 8 weapon .tres profiles are registered", ids.size(), 8)
	for id in ids:
		var prof := WeaponFeelRegistry.profile_for(id)
		_t.check("%s profile loads as WeaponFeelProfile" % id, prof is WeaponFeelProfile, str(prof))
		if prof is WeaponFeelProfile:
			var errs: Array[String] = prof.validate()
			_t.eq("%s .tres profile passes validate()" % id, errs, [])
			_t.check("%s has non-empty fire_sfx_id in SfxBank" % id, prof.fire_sfx_id != "" and SfxBank.has_recipe(prof.fire_sfx_id), prof.fire_sfx_id)
	_t.eq("alias fan_burst maps to rapid_laser", WeaponFeelRegistry.canonical_id("fan_burst"), "rapid_laser")
	_t.eq("alias balance_due maps to ledger_reader", WeaponFeelRegistry.canonical_id("balance_due"), "ledger_reader")
	_t.eq("alias claw_rake maps to claw_sweep", WeaponFeelRegistry.canonical_id("claw_rake"), "claw_sweep")

	WeaponFeelRegistry.set_mode(WeaponFeelRegistry.MODE_OLD)
	_t.check("Old mode hides all WeaponFeelProfiles", not WeaponFeelRegistry.is_new() and WeaponFeelRegistry.profile_for("rapid_laser") == null)
	_t.check("raw_profile_for still inspects .tres even in Old mode", WeaponFeelRegistry.raw_profile_for("rapid_laser") != null)
	WeaponFeelRegistry.toggle_mode()
	_t.check("toggle_mode returns to New hardware mode", WeaponFeelRegistry.is_new() and WeaponFeelRegistry.profile_for("rapid_laser") != null)

	# Planted fault: invalid profile must be caught by validate().
	var bad := WeaponFeelProfile.new()
	bad.weapon_id = ""
	bad.mechanic_kind = "invented_kind"
	bad.heat_seam_range = Vector2(0.9, 0.2)
	bad.delivery_mode = "warp_beam"
	bad.eject_pool = "confetti"
	var bad_errs: Array[String] = bad.validate()
	_t.check("planted: invalid WeaponFeelProfile is caught by validate()", bad_errs.size() >= 4, str(bad_errs))


# --- 2. Active Mechanics Across All 7 Pilots at 60 / 90 / 120 Hz -------------------------------

func _test_active_mechanics_all_pilots() -> void:
	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		_check_sable_coil_peak(hz, dt)
		_check_rivet_iron_heat(hz, dt)
		_check_kest_primer_skim(hz, dt)
		_check_tarn_piston_latch(hz, dt)
		_check_tally_escapement(hz, dt)
		_check_cannon_breech(hz, dt)
		_check_patch_phase_snap(hz, dt)

	# Old baseline passthrough guard: null profile yields mechanical_mode == false and zero faults.
	var pat_r: Resource = Weapons.base(Weapons.RAPID_LASER)
	var old_drv := WeaponDriver.new()
	old_drv.reset(pat_r)
	old_drv.set_feel_profile(null)
	var base_dt := 1.0 / float(Engine.physics_ticks_per_second)
	old_drv.step(base_dt, _press(), Weapons.RAPID_LASER, pat_r, pat_r.rate)
	var osnap := old_drv.state_snapshot()
	_t.check("Old baseline driver reports mechanical_mode == false", not bool(osnap["mechanical_mode"]) and String(osnap["mechanic_kind"]) == "legacy", str(osnap))


func _step_for(drv: WeaponDriver, pat: Resource, weapon: String, intent: Intent, seconds: float, dt: float, ctx_data := {}) -> Array:
	var ticks := maxi(1, roundi(seconds / dt))
	var shots: Array = []
	for _i in ticks:
		var s: Array = drv.step(dt, intent, weapon, pat, pat.rate, ctx_data)
		shots.append_array(s)
	return shots


func _check_sable_coil_peak(hz: int, dt: float) -> void:
	var pat: Resource = Weapons.base(Weapons.ARC_CASTER)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.ARC_CASTER)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# 3 quick taps build 3 primed coil stacks.
	for _k in 3:
		drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
		drv.step(dt, _release(), Weapons.ARC_CASTER, pat, pat.rate)
		_step_for(drv, pat, Weapons.ARC_CASTER, _idle(), 0.25, dt)
	var primed := int(drv.state_snapshot()["primed_stacks"])
	_t.eq("Sable %d Hz: 3 taps prime 3 coil stacks" % hz, primed, 3)
	# Hold charge into Peak Overcharge sweet-spot and release.
	drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
	var saw_peak := false
	for _i in ceili(1.6 / dt):
		drv.step(dt, _hold(), Weapons.ARC_CASTER, pat, pat.rate)
		if String(drv.state_snapshot()["overcharge_state"]) == "peak":
			saw_peak = true
			break
	var rel: Array = drv.step(dt, _release(), Weapons.ARC_CASTER, pat, pat.rate)
	var fired_overcharge := rel.size() > 0 and String(rel[0].get("kind", "")) == WeaponDriver.SHOT_OVERCHARGE
	_t.check("Sable %d Hz: releasing in peak fires SHOT_OVERCHARGE" % hz, saw_peak and fired_overcharge, "peak=%s rel=%s" % [saw_peak, str(rel)])
	# Hold past overcook -> blowback fault -> vent clear.
	_step_for(drv, pat, Weapons.ARC_CASTER, _idle(), 0.6, dt)
	drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
	var faulted := false
	for _i in ceili(2.5 / dt):
		drv.step(dt, _hold(), Weapons.ARC_CASTER, pat, pat.rate)
		if bool(drv.state_snapshot()["fault_active"]):
			faulted = true
			break
	_t.check("Sable %d Hz: overcooking triggers coil blowback fault" % hz, faulted)
	var cleared := false
	for _i in ceili(1.5 / dt):
		drv.step(dt, _idle(), Weapons.ARC_CASTER, pat, pat.rate)
		if String(drv.state_snapshot()["vent_state"]) == "open":
			drv.step(dt, _press(), Weapons.ARC_CASTER, pat, pat.rate)
			cleared = not bool(drv.state_snapshot()["fault_active"])
			break
	_t.check("Sable %d Hz: pressing in Coil Purge window clears fault" % hz, cleared)


func _check_rivet_iron_heat(hz: int, dt: float) -> void:
	var pat: Resource = Weapons.base(Weapons.RAPID_LASER)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.RAPID_LASER)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	var saw_seam := false
	var faulted := false
	# Fanning the cylinder while sprinting pushes iron heat cleanly through Red-Hot Seam ("seam") and across reload into Breech Lock.
	drv.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
	for _i in ceili(2.4 / dt):
		drv.step(dt, _hold(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
		var sn := drv.state_snapshot()
		if String(sn["heat_zone"]) == "seam":
			saw_seam = true
		if bool(sn["fault_active"]):
			faulted = true
			break
	_t.check("Rivet %d Hz: firing climbs into Red-Hot Seam" % hz, saw_seam)
	_t.check("Rivet %d Hz: sustained heat past 1.0 triggers Breech Lock fault" % hz, faulted, str(drv.state_snapshot()))
	# Planted fault (at 60 Hz): tapping before vent window spends the notch without clearing.
	if hz == 60:
		var drv_miss := WeaponDriver.new()
		drv_miss.reset(pat)
		drv_miss.set_feel_profile(prof)
		drv_miss.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
		for _i in ceili(2.4 / dt):
			drv_miss.step(dt, _hold(), Weapons.RAPID_LASER, pat, pat.rate, {"sprinting": true})
			if bool(drv_miss.state_snapshot()["fault_active"]):
				break
		drv_miss.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate)
		var ms := drv_miss.state_snapshot()
		_t.check("planted: early vent tap spends notch and keeps fault locked", bool(ms["fault_active"]) and String(ms["vent_state"]) == "spent", str(ms))
	var vented := false
	for _i in ceili(1.5 / dt):
		drv.step(dt, _idle(), Weapons.RAPID_LASER, pat, pat.rate)
		if String(drv.state_snapshot()["vent_state"]) == "open":
			drv.step(dt, _press(), Weapons.RAPID_LASER, pat, pat.rate)
			vented = not bool(drv.state_snapshot()["fault_active"])
			break
	_t.check("Rivet %d Hz: Vent Slam notch clears Breech Lock" % hz, vented)


func _check_kest_primer_skim(hz: int, dt: float) -> void:
	var pat: Resource = Weapons.base(Weapons.STICKY_CHARGE)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.STICKY_CHARGE)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Hold into hot primer window and release -> hot throw.
	drv.step(dt, _press(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
	var saw_primer := false
	for _i in ceili(1.0 / dt):
		drv.step(dt, _hold(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
		if bool(drv.state_snapshot()["primer_hot"]):
			saw_primer = true
			break
	var rel: Array = drv.step(dt, _release(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
	_t.check("Kest %d Hz: holding enters primer_hot and releases armed lob" % hz, saw_primer and rel.size() > 0 and bool(rel[0].get("primer_hot", false)), str(rel))
	# Overcook triggers misfire.
	var drv2 := WeaponDriver.new()
	drv2.reset(pat)
	drv2.set_feel_profile(prof)
	drv2.step(dt, _press(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
	var misfired := false
	for _i in ceili(2.5 / dt):
		var s: Array = drv2.step(dt, _hold(), Weapons.STICKY_CHARGE, pat, pat.rate, {"live_charges": 0})
		if s.size() > 0 and String(s[0].get("kind", "")) == WeaponDriver.SHOT_MISFIRE:
			misfired = true
			break
	_t.check("Kest %d Hz: holding past primer overcook fires SHOT_MISFIRE" % hz, misfired)


func _check_tarn_piston_latch(hz: int, dt: float) -> void:
	var pat: Resource = Weapons.base(Weapons.CLAW_SWEEP)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.CLAW_SWEEP)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Beat 1
	var s1: Array = drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
	_t.check("Tarn %d Hz: Beat 1 fires" % hz, s1.size() == 1)
	# Wait until cooldown finishes, then press immediately inside crisp Beat-2 latch window.
	for _i in ceili(0.6 / dt):
		drv.step(dt, _idle(), Weapons.CLAW_SWEEP, pat, pat.rate)
		if drv.cooldown_s() <= 0.0:
			break
	var s2: Array = drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
	var latched := bool(drv.state_snapshot()["piston_latched"])
	_t.check("Tarn %d Hz: crisp Beat 2 sets piston_latched" % hz, s2.size() == 1 and latched, str(drv.state_snapshot()))
	# Wait for Beat-3 open window and fire Heavy Rend.
	var rend := false
	for _i in ceili(1.0 / dt):
		drv.step(dt, _idle(), Weapons.CLAW_SWEEP, pat, pat.rate)
		if String(drv.state_snapshot()["window"]) == "open":
			var s3: Array = drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
			rend = s3.size() == 1 and String(s3[0].get("kind", "")) == WeaponDriver.SHOT_BEAT_3
			break
	_t.check("Tarn %d Hz: Beat 3 fires heavy_rend" % hz, rend)
	# Return Vent notch opens during Beat-3 recovery via rhythm_state.
	var return_vent := false
	for _i in ceili(1.2 / dt):
		drv.step(dt, _idle(), Weapons.CLAW_SWEEP, pat, pat.rate)
		if String(drv.state_snapshot()["rhythm_state"]) == "open":
			drv.step(dt, _press(), Weapons.CLAW_SWEEP, pat, pat.rate)
			return_vent = bool(drv.state_snapshot()["return_pressurized"])
			break
	_t.check("Tarn %d Hz: Return Vent notch pressurizes recovery" % hz, return_vent)


func _check_tally_escapement(hz: int, dt: float) -> void:
	var pat: Resource = Weapons.base(Weapons.LEDGER_READER)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.LEDGER_READER)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Stamp 1 opens beat cycle; 4 timed paid stamps trigger Audit Close.
	var saw_audit := false
	drv.step(dt, _press(), Weapons.LEDGER_READER, pat, pat.rate)
	for _stamp in 6:
		for _i in ceili(1.5 / dt):
			drv.step(dt, _idle(), Weapons.LEDGER_READER, pat, pat.rate)
			if String(drv.state_snapshot()["window"]) == "open":
				var shots: Array = drv.step(dt, _press(), Weapons.LEDGER_READER, pat, pat.rate)
				if shots.size() > 0 and String(shots[0].get("kind", "")) == WeaponDriver.SHOT_AUDIT_CLOSE:
					saw_audit = true
				break
		if saw_audit:
			break
	_t.check("Tally %d Hz: 4th rhythmic stamp fires SHOT_AUDIT_CLOSE" % hz, saw_audit)


func _check_cannon_breech(hz: int, dt: float) -> void:
	var pat: Resource = Weapons.base(Weapons.CANNON_LANE)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.CANNON_LANE)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Hold to Rail lock, release -> fires rail and opens Breech Cycle recovery notch via rhythm_state.
	drv.step(dt, _press(), Weapons.CANNON_LANE, pat, pat.rate)
	for _i in ceili(1.2 / dt):
		drv.step(dt, _hold(), Weapons.CANNON_LANE, pat, pat.rate)
		if String(drv.state_snapshot()["lock_stage"]) == WeaponDriver.SHOT_RAIL:
			break
	var rel: Array = drv.step(dt, _release(), Weapons.CANNON_LANE, pat, pat.rate)
	_t.check("Cannon %d Hz: Rail fires and builds thermal heat" % hz, rel.size() > 0 and float(drv.state_snapshot()["heat"]) > 0.0, str(rel))
	var cycled := false
	for _i in ceili(1.2 / dt):
		drv.step(dt, _idle(), Weapons.CANNON_LANE, pat, pat.rate)
		if String(drv.state_snapshot()["rhythm_state"]) == "open":
			drv.step(dt, _press(), Weapons.CANNON_LANE, pat, pat.rate)
			cycled = bool(drv.state_snapshot()["breech_primed"])
			break
	_t.check("Cannon %d Hz: Breech Cycle recovery tap sets breech_primed" % hz, cycled)


func _check_patch_phase_snap(hz: int, dt: float) -> void:
	var pat: Resource = Weapons.base(Weapons.FORKED_LEAD)
	var prof := WeaponFeelRegistry.raw_profile_for(Weapons.FORKED_LEAD)
	var drv := WeaponDriver.new()
	drv.reset(pat)
	drv.set_feel_profile(prof)
	# Hold auto-fire to widen phase drift.
	_step_for(drv, pat, Weapons.FORKED_LEAD, _hold(), 0.7, dt)
	var gap := float(drv.state_snapshot()["phase_gap"])
	_t.check("Patch %d Hz: sustained fire widens phase_gap drift" % hz, gap > 0.15, "gap=%.3f" % gap)
	# Pause and resume in Phase Snap beat 3 times -> Short Circuit on 3rd!
	var saw_snap := false
	var saw_short := false
	for _rep in 3:
		var opened := false
		for _i in ceili(0.8 / dt):
			drv.step(dt, _idle(), Weapons.FORKED_LEAD, pat, pat.rate)
			if String(drv.state_snapshot()["rhythm_state"]) == "open":
				opened = true
				break
		if opened:
			var shots: Array = drv.step(dt, _press(), Weapons.FORKED_LEAD, pat, pat.rate)
			if shots.size() > 0:
				var kind := String(shots[0].get("kind", ""))
				if kind == WeaponDriver.SHOT_PHASE_SNAP:
					saw_snap = true
				elif kind == WeaponDriver.SHOT_SHORT_CIRCUIT:
					saw_short = true
			_step_for(drv, pat, Weapons.FORKED_LEAD, _hold(), 0.15, dt)
	_t.check("Patch %d Hz: Phase Snap rhythm fires SHOT_PHASE_SNAP and 3rd fires SHOT_SHORT_CIRCUIT" % hz, saw_snap and saw_short, "snap=%s short=%s" % [saw_snap, saw_short])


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
	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		var t := 0.0
		var ticks := roundi(0.5 / dt)
		for _i in ticks:
			t += dt
		var pos: Vector3 = Bolts.eval_leg(std_bolt, t)["pos"]
		_t.check("ballistics standard drop+accel invariant at %d Hz" % hz, pos.distance_to(ref_pos) < 0.005 and pos.y < origin.y, "dist=%.4f y=%.3f" % [pos.distance_to(ref_pos), pos.y])

	# Tarn crescent lateral arc peaks mid-flight.
	var cres_bolt := {
		"origin": origin, "dir": dir, "right": Vector3.RIGHT, "up": Vector3.UP,
		"speed": 48.0, "leg_v0": 48.0, "accel": 0.0, "min_speed": 10.0, "max_speed": 140.0,
		"max_dist": 18.0, "gravity": 4.0, "shape_mode": "crescent",
		"arc_start_deg": -40.0, "arc_end_deg": 38.0, "arc_r_start": 1.3, "arc_r_end": 18.0, "arc_cant_deg": 10.0,
	}
	var cres_mid: Vector3 = Bolts.eval_leg(cres_bolt, 0.12)["pos"]
	_t.check("Tarn crescent delivery sweeps laterally along right axis", absf(cres_mid.x) > 0.3, str(cres_mid))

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
	_t.check("Patch twin pinch bolts converge cleanly at focus distance (18 m)", absf(left_at.x - right_at.x) < 0.01, "left=%.4f right=%.4f" % [left_at.x, right_at.x])


# --- 4. Tactile Audio Recipes & AimReticle Patch + Hardware Instruments ------------------------

func _test_tactile_audio_and_reticle() -> void:
	var blip_size := int(0.12 * SfxBank.RATE)
	var edge_bad: Array = []
	var peak_bad: Array = []
	var blip_bad: Array = []
	for id in NEW_SFX_IDS:
		_t.check("SfxBank has recipe for %s" % id, SfxBank.has_recipe(id))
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
	_t.eq("all 24 new weapon SFX bake distinct non-blip buffers", blip_bad, [])
	_t.eq("all 24 new weapon SFX pass SoundEdges clean start/end", edge_bad, [])
	_t.eq("all 24 new weapon SFX stay below -1.5 dBTP after trim", peak_bad, [])

	# AimReticle legacy hold_auto guard vs New Patch phase_snap instrument.
	var legacy_auto := AimReticle.cadence_marks({"trigger": "hold_auto", "mag": 6, "chamber": 3}, ClassDef.PATCH_COLOR)
	_t.eq("legacy hold_auto without mechanical_mode still returns []", legacy_auto, [])

	for state_row in [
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
		_t.check("Patch %s draws reticle marks" % state_row["name"], marks.size() >= 6, str(marks.size()))
		var nearest := INF
		var has_brass := false
		var mint_bad: Array = []
		for m in marks:
			nearest = minf(nearest, AimReticle.mark_reach(m))
			var col := Color(m["color"], 1.0)
			if col.is_equal_approx(Palette.BRASS):
				has_brass = true
			if col.is_equal_approx(EventKinds.role_color("live")) and not (state_row["mint"] as Array).has(m["role"]):
				mint_bad.append(m["role"])
		_t.check("Patch %s clears DOT_CLEAR, avoids brass, reserves mint" % state_row["name"],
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
	_t.check("ChaseCamera recoil_kick_curve drives visual kick offset & pitch", kick_pos.length() > 0.01 and absf(kick_ang.x) > 0.001, "pos=%s ang=%s" % [kick_pos, kick_ang])
	_t.check("ChaseCamera kick NEVER mutates player yaw or pitch",
		is_equal_approx(cam.yaw, yaw0) and is_equal_approx(cam.pitch, pitch0),
		"yaw=%.4f pitch=%.4f" % [cam.yaw, cam.pitch])
	for _i in ceili(1.5 / step_dt):
		cam.step_weapon_kick(step_dt)
	_t.check("ChaseCamera kick spring settles cleanly back to rest", cam.weapon_kick_offset().length() < 0.005, str(cam.weapon_kick_offset()))
	# Reduced motion guard.
	MotionPrefs.reduced_motion = true
	cam.recoil_kick_curve(0.25, 0.08, 0.03, 1.8, 1.0, 1.5, 0.08, 320.0, 20.0)
	cam.step_weapon_kick(step_dt)
	_t.check("MotionPrefs.reduced_motion zeroes weapon camera kick", cam.weapon_kick_offset().length() < 0.0001 and cam.weapon_kick_angles().length() < 0.0001)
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
	_t.eq("WeaponEjectFx uses exactly 2 MultiMesh draw calls", fx.DRAWS, 2)
	_t.check("WeaponEjectFx spawns pooled hardware and flat card ejecta", fx.live_count() >= 2, str(fx.live_count()))
	var step_dt := 1.0 / float(Engine.physics_ticks_per_second)
	for _i in ceili(0.5 / step_dt):
		fx._process(step_dt)
	fx.reset_for_tests()
	_t.eq("WeaponEjectFx.reset_for_tests clears all pooled ejecta", fx.live_count(), 0)
	fx.free()
	await process_frame


# --- 7. Sacred Momentum Recoil & Live Sandbox Old vs. New Toggle -------------------------------

# One rule for every gun: a shot in its lit window, fired away from where the ball is going, throws the ball on. Nothing else moves it.
func _test_kick(game, yard: Vector3) -> void:
	var feel: Resource = WeaponFeelRegistry.raw_profile_for("arc_caster")
	var timed := {"kind": WeaponDriver.SHOT_OVERCHARGE}
	var kick := func(aim: Vector3, shot: Dictionary, speed: float, high: bool) -> Vector3:
		game.player.reset_to(yard + Vector3(0.0, 1.05, 4.0), Vector3.FORWARD)
		game.player.add_velocity(Vector3.FORWARD * speed - game.player.planar_velocity())
		game.player.state.grounded = not high
		return game.combat.apply_weapon_recoil(feel, aim.normalized(), shot)
	_t.eq("a mistimed shot does not kick", kick.call(Vector3.BACK, {"kind": WeaponDriver.SHOT_CHARGED}, 18.0, true), Vector3.ZERO)
	for high: bool in [false, true]:
		var where := "in the air" if high else "on the ground"
		_t.eq("aiming ahead %s never slows" % where, kick.call(Vector3.FORWARD, timed, 18.0, high), Vector3.ZERO)
		_t.check("aiming sideways %s never turns" % where, (kick.call(Vector3.RIGHT, timed, 18.0, high) as Vector3).length() < 0.001)
		var on: Vector3 = kick.call(Vector3.BACK, timed, 18.0, high)
		_t.check("aiming behind %s throws the ball on" % where, on.z < -1.0 and absf(on.x) < 0.001, str(on))
		var slant: Vector3 = kick.call(Vector3(1.0, 0.0, 1.0), timed, 18.0, high)
		_t.check("a slant shot %s adds less, and only along the way" % where, slant.z < 0.0 and slant.z > on.z and absf(slant.x) < 0.001, str(slant))
		_t.check("no kick %s takes the ball past 40" % where, (kick.call(Vector3.BACK, timed, 39.0, high) as Vector3).length() <= 1.01)
	_t.check("aiming down in the air hops", (kick.call(Vector3.DOWN, timed, 18.0, true) as Vector3).y > 2.0)
	_t.eq("aiming up never presses the ball down", kick.call(Vector3.UP, timed, 18.0, true), Vector3.ZERO)


# A timed lightning shot marks the machine it hits. The ram on it sends the lightning on, once, and harder for a harder ram.
func _test_live_mark(game, sandbox: Node, marked: Node3D) -> void:
	var combat = game.combat
	var feel: Resource = WeaponFeelRegistry.raw_profile_for("arc_caster")
	var others: Array[Node3D] = []
	for i in 2:
		var other: Node3D = sandbox.spawn("chaser")
		other.set_physics_process(false)
		other.global_position = marked.global_position + Vector3(4.0 * (i + 1), 0.0, 0.0)
		others.append(other)
	await physics_frame
	var hp := func() -> float: return others.reduce(func(sum: float, e: Node3D) -> float: return sum + maxf(0.0, float(e.hp)), 0.0)
	for body: Node3D in others + [marked]:
		body.hp = 9000.0
	var shoot := func(kind: String) -> void:
		var rec := {"dir": Vector3.FORWARD, "max_dist": 40.0, "damage": 1.0}
		combat.stamp_ballistic_bolt(rec, feel, {"kind": kind}, Vector3.ZERO)
		if int(rec.get("live_mark_jumps", 0)) > 0:
			combat.set_mark_live(marked, int(rec["live_mark_jumps"]))
	var ram := func(speed: float) -> float:
		var before: float = hp.call()
		combat.strike(marked, "ram", speed)
		return before - float(hp.call())
	shoot.call(WeaponDriver.SHOT_CHARGED)
	_t.eq("a ram after a mistimed shot stays on its machine", ram.call(24.0), 0.0)
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	_t.check("a timed shot marks its machine", combat.live_mark_left(marked) > 2.9)
	var soft: float = ram.call(14.0)
	_t.check("the ram on a marked machine sends the lightning on", soft > 0.0, "%.1f" % soft)
	_t.eq("one mark serves one ram", ram.call(24.0), 0.0)
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	var hard: float = ram.call(28.0)
	_t.check("a harder ram sends more", hard > soft * 1.2, "%.1f against %.1f" % [hard, soft])
	shoot.call(WeaponDriver.SHOT_OVERCHARGE)
	for _i in ceili((combat.LIVE_MARK_SECONDS + 0.1) * Engine.physics_ticks_per_second):
		await physics_frame
	_t.eq("the mark runs out by itself", combat.live_mark_left(marked), 0.0)
	_t.eq("a mark left too long is spent", ram.call(24.0), 0.0)
	for other: Node3D in others:
		other.queue_free()


# However fast the ball rolls and whichever way, each gun's bolt passes through what the crosshair was on.
func _test_lands_on_crosshair(game) -> void:
	for id: String in ["arc_caster", "pylon_turret", "rapid_laser", "forked_lead", "cannon_lane"]:
		var feel: Resource = WeaponFeelRegistry.raw_profile_for(id)
		for kind: String in [WeaponDriver.SHOT_PLAIN, WeaponDriver.SHOT_CHARGED, WeaponDriver.SHOT_OVERCHARGE]:
			var worst := 0.0
			for far: float in [8.0, 25.0, 45.0]:
				for roll: Vector3 in [Vector3.ZERO, Vector3.RIGHT * 35.0, Vector3.BACK * 35.0]:
					var bolt := {"origin": Vector3.ZERO, "dir": Vector3.FORWARD, "max_dist": 60.0, "speed": 1.0, "damage": 1.0, "phase": 0.0}
					game.combat.stamp_ballistic_bolt(bolt, feel, {"kind": kind}, roll, far)
					bolt.erase("shape_mode")
					var t: float = Bolts.leg_time(bolt["speed"], bolt["accel"], bolt["min_speed"], bolt["max_speed"], far)
					worst = maxf(worst, (Bolts.eval_leg(bolt, t)["pos"] as Vector3).distance_to(Vector3.FORWARD * far))
			_t.check("%s %s lands on the crosshair" % [id, kind], worst < 0.35, "%.2f m off" % worst)


func _test_recoil_momentum_and_live_sandbox() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await physics_frame

	var hub = game.camp_hub
	hub.ensure_built()
	Practice.stand(hub)
	var sandbox: Node = game.camp_sandbox()
	_t.check("game.camp_sandbox() locates CampSandbox node", sandbox != null, str(sandbox))
	var yard: Vector3 = hub.piece("camp_sandbox_yard").global_position
	var box: Vector3 = hub.socket("camp_call_box", "interact").origin
	var bench: Vector3 = sandbox.call("bench_position")
	_t.check("Test Bench sits inside yard fence and >= 6 m clear of Call Box",
		Vector2(bench.x - yard.x, bench.z - yard.z).length() < 21.0 and bench.distance_to(box) >= 6.0,
		"bench=%s box=%s" % [bench, box])

	var run_before := {"kills": game.run.kills, "hp": game.run.hp, "stage": game.run.stage, "mass": game.run.mass, "state": game.flow.state_name()}
	var profile_before := {
		"gen": game.ctx.profile.generation(),
		"last_pilot": game.ctx.profile.last_pilot(),
		"kills": game.ctx.profile.stat("kills"),
	}
	var class_before: Resource = game.run.class_def
	sandbox.met_override = sandbox.kinds()

	# Enter camp walk and roll into the sandbox yard.
	game.screens.toggle_camp()
	await physics_frame
	game.player.reset_to(yard + Vector3(0.0, 1.2, 4.0), Vector3.ZERO)
	await physics_frame
	await physics_frame
	await process_frame
	await process_frame

	_t.check("rolling into sandbox yard arms live fighting and shows reticle",
		sandbox.fighting() and game.hud.reticle.visible,
		"fighting=%s reticle=%s hud_vis=%s" % [sandbox.fighting(), game.hud.reticle.visible, game.hud.visible])

	# Verify camera sight ray is invariant under recoil kick on a live ChaseCamera.
	var sight_before: Transform3D = ChaseCamera.sight_view(game.camera.cam).global_transform
	game.camera.recoil_kick_curve(0.18, 0.05, 0.02, 1.5, 0.7, 1.2, 0.08, 320.0, 20.0)
	await process_frame
	var sight_after: Transform3D = ChaseCamera.sight_view(game.camera.cam).global_transform
	_t.check("live ChaseCamera sight ray is untouched by weapon recoil kick",
		sight_before.basis.z.dot(sight_after.basis.z) > 0.9999,
		"dot=%.6f" % sight_before.basis.z.dot(sight_after.basis.z))

	_test_kick(game, yard)
	_test_lands_on_crosshair(game)

	# Cycle all 7 pilots live in the sandbox and verify each equips its weapon & .tres profile.
	game.player.reset_to(yard + Vector3(0.0, 1.2, 4.0), Vector3.ZERO)
	await physics_frame
	var seen_pilots := {}
	for _p in 7:
		var pid: String = sandbox.call("active_pilot_id")
		seen_pilots[pid] = game.combat.active_weapon()
		_t.check("sandbox pilot %s equips active weapon with feel profile in New mode" % pid,
			game.combat.active_weapon() != "" and game.combat.weapon_driver.state_snapshot()["mechanical_mode"],
			"%s -> %s" % [pid, game.combat.active_weapon()])
		sandbox.call("cycle_pilot", 1)
		await physics_frame
	_t.eq("cycling pilots visits all 7 pilots live in the sandbox", seen_pilots.size(), 7)

	# Quick-toggle Old vs New live mid-sandbox and verify live weapon firing switches audio & driver mode!
	sandbox.call("select_pilot", "runner_gunner")
	await physics_frame
	var dummy: Node3D = sandbox.spawn("chaser")
	_t.check("spawned sandbox chaser for live A/B comparison", dummy != null)
	if dummy != null:
		dummy.set_physics_process(false)
		dummy.global_position = game.player.shown_position() + Vector3.FORWARD * 10.0
	await _test_live_mark(game, sandbox, dummy)
	game.camera.snap(Vector3.FORWARD, 0.0)
	var scripted := Intent.Scripted.new()
	game.player.source = scripted

	# Fire in NEW hardware mode
	sandbox.call("set_weapon_feel_mode", WeaponFeelRegistry.MODE_NEW)
	game.audio().reset_cue_log()
	scripted.press["fire_pressed"] = true
	scripted.hold["fire_held"] = true
	await physics_frame
	scripted.hold.clear()
	await physics_frame
	var new_shots: Array = game.audio().cue_log.filter(func(c: Array): return c[0] == "shot_fired")
	_t.check("New mode sandbox shot fires hardware SFX (wf_rivet_shot) and heats weapon",
		new_shots.size() >= 1 and String(new_shots[0][1]) == "wf_rivet_shot" and float(game.combat.weapon_driver.state_snapshot()["heat"]) > 0.0,
		"shots=%s heat=%.2f" % [str(new_shots), float(game.combat.weapon_driver.state_snapshot()["heat"])])

	# Toggle to OLD baseline mode live
	sandbox.call("toggle_weapon_feel")
	_t.eq("toggle_weapon_feel switches live to Old baseline", sandbox.call("weapon_feel_mode"), WeaponFeelRegistry.MODE_OLD)
	_t.check("Old baseline clears feel_profile on weapon_driver", not game.combat.weapon_driver.state_snapshot()["mechanical_mode"])
	game.audio().reset_cue_log()
	for _i in 20:
		await physics_frame
	scripted.press["fire_pressed"] = true
	scripted.hold["fire_held"] = true
	await physics_frame
	scripted.hold.clear()
	await physics_frame
	var old_shots: Array = game.audio().cue_log.filter(func(c: Array): return c[0] == "shot_fired")
	_t.check("Old mode sandbox shot reverts to legacy weapon_zap and mechanical_mode == false",
		old_shots.size() >= 1 and String(old_shots[0][1]) == "weapon_zap" and not bool(game.combat.weapon_driver.state_snapshot()["mechanical_mode"]),
		"shots=%s all=%s fighting=%s cd=%.3f mech=%s" % [str(old_shots), str(game.audio().cue_log), sandbox.fighting(), game.combat.weapon_driver.cooldown_s(), str(game.combat.weapon_driver.state_snapshot()["mechanical_mode"])])

	# Toggle back via Call Box picker button
	sandbox.open_picker()
	await process_frame
	var page = game.screens.walk_page()
	_t.check("Call Box opens with weapon rig and pilot buttons", page != null and page.feel_button != null and page.pilot_button != null)
	page.feel_button.pressed.emit()
	_t.eq("Call Box weapon rig button flips back to New hardware", sandbox.call("weapon_feel_mode"), WeaponFeelRegistry.MODE_NEW)
	page.back_button.pressed.emit()
	await process_frame

	# Leave camp walk and verify 100% sandbox isolation.
	game.screens.toggle_camp()
	await physics_frame
	await process_frame
	var run_after := {"kills": game.run.kills, "hp": game.run.hp, "stage": game.run.stage, "mass": game.run.mass, "state": game.flow.state_name()}
	var profile_after := {
		"gen": game.ctx.profile.generation(),
		"last_pilot": game.ctx.profile.last_pilot(),
		"kills": game.ctx.profile.stat("kills"),
	}
	_t.eq("leaving sandbox preserves run stats", run_after, run_before)
	_t.eq("leaving sandbox restores prior run.class_def", game.run.class_def, class_before)
	_t.eq("leaving sandbox leaves profile save untouched", profile_after, profile_before)
	_t.check("leaving sandbox disarms sandbox fighting and keeps flow in title", not sandbox.fighting() and game.flow.state_name() == "title")

	game.queue_free()
	await process_frame
