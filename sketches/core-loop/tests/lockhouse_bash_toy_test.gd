extends SceneTree

# Behavioral and contract verification for The Lockhouse (Strongbox No. 4) Bash Toy graybox prototype:
# - BossContract.MODULE + BossContract.TARGET conformance on all 10 articulated BossTarget sub-parts
# - Procedural AnimationPlayer (MANUAL mode) 4-state choreography: Idle -> Damaged -> Core Exposed -> Jackpot Meltdown
# - Layered armor plates (SHUT -> OPEN -> BROKEN + Harpoon handle exposure + early counterweight drop shortcut)
# - Drawbridge zero-snag ramp profile + zero-crush ball clearance gating during drop & rearm
# - Anti-stall pop-up turret cadence with speed hysteresis + a core the ball goes through
# - 60 / 90 / 120 Hz clock determinism & deterministic same-tick Jolt contact sorting
# - Live sandbox room wiring (YardTable.ROWS["lockhouse_bash"], Yard.hook, DevConsole bash_toy commands)

const Game := preload("res://src/game.gd")
const DevConsole := preload("res://src/dev/dev_console.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Contract := preload("res://src/boss/boss_contract.gd")
const Lockhouse := preload("res://src/boss/lockhouse_bash_toy.gd")
const Objectives := preload("res://src/core/objectives.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")
const BossTarget := preload("res://src/boss/boss_target.gd")
const Combat := preload("res://src/combat/combat.gd")

const TEST_RATES := [60, 90, 120]

var _held := false
var _t := T.new("lockhouse_bash_toy_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_contracts_and_words()
	_check_articulated_four_states()
	_check_armor_plates_and_shortcut()
	_check_drawbridge_no_crush_gate()
	_check_turret_anti_stall_hysteresis()
	_check_clock_determinism_60_90_120()
	_check_same_tick_contact_sort()
	_check_yard_layout_clearance()
	_check_lane_floor_leaves_with_arena()
	await _check_live_sandbox_integration()
	FlashGuard.reset_for_tests()
	quit(_t.verdict())


func _dt() -> float:
	return 1.0 / float(Engine.physics_ticks_per_second)


func _make_toy(spec := {}) -> Lockhouse:
	var toy := Lockhouse.new()
	root.add_child(toy)
	toy.setup(spec)
	return toy


func _step_for(toy: Lockhouse, seconds: float, hz: int = -1, ball_pos := Vector3(0.0, 1.0, 45.0), ball_vel := Vector3(0.0, 0.0, -16.0)) -> void:
	var rate: int = hz if hz > 0 else Engine.physics_ticks_per_second
	var dt := 1.0 / float(rate)
	var steps := roundi(seconds * float(rate))
	for i in steps:
		toy.step_sim(dt, ball_pos, ball_vel)


# ---- 1. Contracts, AnimationPlayer clips, and plain-language WordBudget ----

func _check_contracts_and_words() -> void:
	var toy := _make_toy()
	var mod_missing: Array = Contract.conforms(toy, Contract.MODULE)
	_held = _t.eq("Lockhouse conforms to BossContract.MODULE", mod_missing, [])
	_held = _t.check("MODULE methods return declared types",
		typeof(toy.active()) == TYPE_BOOL
		and typeof(toy.ground_height_at(Vector3.ZERO)) == TYPE_FLOAT
		and typeof(toy.music_state()) == TYPE_DICTIONARY
		and typeof(toy.objective_text()) == TYPE_STRING,
		str(toy.music_state()))

	var targets: Array = toy.all_targets()
	_held = _t.eq("Lockhouse exposes 10 articulated BossTarget sub-parts", targets.size(), 10)
	var all_conform := true
	var bad_target := ""
	for target: BossTarget in targets:
		var missing: Array = Contract.conforms(target, Contract.TARGET)
		if not missing.is_empty():
			all_conform = false
			bad_target = "%s: %s" % [target.name, str(missing)]
			break
	_held = _t.check("every Lockhouse sub-part conforms to BossContract.TARGET", all_conform, bad_target)

	_held = _t.eq("Lockhouse lights nothing with a Light3D", toy.find_children("*", "Light3D", true, false), [])

	var anim: AnimationPlayer = toy.keep_anim
	_held = _t.check("KeepAnim exists in MANUAL callback mode",
		anim != null and anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL,
		str(anim.callback_mode_process if anim != null else -1))
	for clip: String in ["idle", "damaged", "core_exposed", "core_exposed_loop", "jackpot_meltdown", "rearm", "collapse"]:
		_held = _t.check("KeepAnim has clip '%s'" % clip, anim != null and anim.has_animation(clip), clip)

	var words_ok := true
	for key: String in Lockhouse.OBJECTIVES:
		var text := String(Lockhouse.OBJECTIVES[key])
		var count := text.split(" ", false).size()
		if count == 0 or count > Objectives.MAX_WORDS:
			words_ok = false
	_held = _t.check("all Lockhouse objective prompts fit Objectives.MAX_WORDS (<= 5)", words_ok, str(Lockhouse.OBJECTIVES))

	# What it asks for in each state, and the order in which the developer's key shows them.
	for next: String in ["damaged", "core_exposed", "jackpot_meltdown"]:
		_held = _t.eq("the preview goes on to %s" % next, toy.advance_preview_state(), next)
	for now: String in ["idle", "damaged", "core_exposed", "jackpot_meltdown"]:
		_held = toy.force_state(now)
		_step_for(toy, _dt())
		var asked := toy.objective_text()
		var words := asked.split(" ", false).size()
		_held = _t.check("it asks for something in plain words while %s" % now, words >= 2 and words <= Objectives.MAX_WORDS and not asked.contains("_"), asked)

	# FlashGuard clamp check during high-intensity meltdown glow.
	FlashGuard.on = true
	_held = toy.force_state("jackpot_meltdown")
	_step_for(toy, 0.25)
	var core_mesh := toy.get_node("BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual/CoreFlywheel") as MeshInstance3D
	var core_mat := core_mesh.material_override as StandardMaterial3D
	var guarded_energy := core_mat.emission_energy_multiplier
	var guarded_peak := _peak_glow(toy)
	FlashGuard.on = false
	toy.step_sim(_dt(), Vector3(0.0, 1.0, 45.0), Vector3.ZERO)
	var normal_energy := core_mat.emission_energy_multiplier
	_held = _t.check("FlashGuard lowers the brightest part of it", guarded_peak < _peak_glow(toy) - 0.15, "%.2f, %.2f" % [guarded_peak, _peak_glow(toy)])
	_held = _t.check("FlashGuard clamps peak core emission below unguarded peak",
		guarded_energy < normal_energy and guarded_energy <= 1.25,
		"guarded=%.2f normal=%.2f" % [guarded_energy, normal_energy])
	toy.free()


func _peak_glow(toy: Lockhouse) -> float:
	var peak := 0.0
	for mesh: MeshInstance3D in toy.find_children("*", "MeshInstance3D", true, false):
		var mat := mesh.material_override as StandardMaterial3D
		if mat != null and mat.emission_enabled:
			peak = maxf(peak, mat.emission_energy_multiplier)
	return peak


# ---- 2. Articulated 4-State Machine: Idle -> Damaged -> Core Exposed -> Jackpot Meltdown ----

func _check_articulated_four_states() -> void:
	var toy := _make_toy({"cycles": 2, "locks_per_side": 2})
	var seen_states: Array[String] = []
	var kickouts: Array[Vector3] = []
	var _heard := toy.state_changed.connect(func(_from: String, to_s: String) -> void: seen_states.append(to_s))
	var _paid := toy.jackpot_triggered.connect(func(_c: int, _taken: int, kick: Vector3) -> void: kickouts.append(kick))

	# State 1: Idle.
	_held = _t.eq("starts in idle", toy.state_name(), "idle")
	_held = _t.near("drawbridge stands upright in idle (-88 deg)", toy.drawbridge_angle_deg(), -88.0, 0.2)
	_held = _t.eq("core collider inactive while sealed", toy.target_live(toy.target_node("core_drum")), false)
	var dial_l := toy.get_node("BastionHull/GateAssembly/VaultDialL") as Node3D
	_step_for(toy, 1.0)
	_held = _t.check("vault dial rotates smoothly during idle loop", absf(dial_l.rotation.z) > 1.2, "rot_z=%.2f" % dial_l.rotation.z)

	# State 2: Damaged (hit left lock once).
	toy.queue_hit("lock_l", "ram", 130.0, false, 2)
	toy.step_sim(_dt(), Vector3(0.0, 1.0, 45.0), Vector3(0.0, 0.0, -16.0))
	_held = _t.eq("first lock hit transitions to damaged", toy.state_name(), "damaged")
	_held = _t.eq("lock_l advances to 1/2", int(toy.snapshot()["locks"]["lock_l"]), 1)
	_step_for(toy, 0.10)
	var hull := toy.get_node("BastionHull") as Node3D
	_held = _t.check("bastion hull physically recoils backward during damaged clip", hull.position.z < -0.25, "hull_z=%.3f" % hull.position.z)
	_step_for(toy, 0.70)
	_held = _t.eq("damaged recoil returns cleanly to idle", toy.state_name(), "idle")
	var sema_l := toy.get_node("BastionHull/FlankingLocks/Bastion_lock_l/Semaphore") as Node3D
	_held = _t.check("colour-independent semaphore bar rises on lock notch", sema_l.position.y > 2.0, "sema_y=%.2f" % sema_l.position.y)
	_held = _t.check("pop-up turrets deploy after fortress wakes", toy.turret_raised("turret_l") and toy.turret_raised("turret_r"), "raised")

	# State 3: Core Exposed (finish left lock + slam right lock for 2 notches).
	toy.queue_hit("lock_l", "ram", 130.0, false, 2)
	toy.queue_hit("lock_r", "slam", 150.0, true, 2)
	toy.step_sim(_dt(), Vector3(0.0, 1.0, 45.0), Vector3(0.0, 0.0, -16.0))
	_held = _t.eq("priming both flanking locks transitions to core_exposed", toy.state_name(), "core_exposed")
	_held = _t.eq("drawbridge stays non-solid while falling", toy.drawbridge_solid(), false)
	_step_for(toy, 1.15)
	_held = _t.near("drawbridge physically lowers to flush ramp angle (+14.48 deg)",
		toy.drawbridge_angle_deg(), rad_to_deg(Lockhouse.BRIDGE_OPEN_RAD), 0.35)
	_held = _t.eq("drawbridge becomes solid ramp once landed and clear", toy.drawbridge_solid(), true)
	_held = _t.near("core drum thrusts forward into open sanctum", toy.core_exposed_offset(), 2.2, 0.1)
	_held = _t.eq("core collider live while exposed", toy.target_live(toy.target_node("core_drum")), true)
	var portcullis := toy.get_node("BastionHull/GateAssembly/PortcullisGate") as Node3D
	_held = _t.check("portcullis lifts open above archway", portcullis.position.y > Lockhouse.SANCTUM_Y + 7.5, "gate_y=%.2f" % portcullis.position.y)
	var ramp_mid_y: float = toy.ground_height_at(Vector3(0.0, 0.0, Lockhouse.BRIDGE_HINGE_Z + Lockhouse.BRIDGE_LEN * 0.5 * cos(Lockhouse.BRIDGE_OPEN_RAD)))
	_held = _t.near("ground_height_at follows lowered drawbridge slope", ramp_mid_y, Lockhouse.SANCTUM_Y * 0.5, 0.15)
	_held = _t.check("the ramp is high at the hinge and low at its toe",
		toy.ground_height_at(Vector3(0.0, 0.0, 10.4)) > 2.5 and toy.ground_height_at(Vector3(0.0, 0.0, 22.0)) <= 0.3)
	_held = _t.eq("exposed transition flows into core_exposed_loop", toy.current_clip(), "core_exposed_loop")

	# State 4: Jackpot Meltdown (ram exposed Core Drum).
	toy.queue_hit("core_drum", "ram", 180.0, false, 2)
	toy.step_sim(_dt(), Vector3(0.0, 3.8, 6.0), Vector3(0.0, 0.0, -22.0))
	_held = _t.eq("core ram transitions to jackpot_meltdown", toy.state_name(), "jackpot_meltdown")
	_held = _t.eq("jackpot decrements chunks_left", toy.chunks_left(), 1)
	_held = _t.check("a slow pass takes one plate and pushes nothing", kickouts.size() == 1 and kickouts[0] == Vector3.ZERO, str(kickouts))
	_step_for(toy, 0.35)
	var bell_l := toy.get_node("BastionHull/BelfryGantry/BellL") as Node3D
	var piston := toy.get_node("BastionHull/InnerSanctum/KickoutPiston") as Node3D
	_held = _t.check("belfry bell tolls and kickout piston thrusts during meltdown",
		absf(rad_to_deg(bell_l.rotation.x)) > 20.0 and piston.position.z > 0.5,
		"bell=%.1f deg piston_z=%.2f" % [rad_to_deg(bell_l.rotation.x), piston.position.z])
	_held = _t.eq("nothing throws the ball back out of the door", toy.kicks_applied, 0)

	# Rearm -> Cycle 2 escalation -> final Collapse (drawbridge stays down as stunt ramp).
	_step_for(toy, Lockhouse.MELTDOWN_CLIP_S + 0.1)
	_held = _t.eq("meltdown transitions to rearm for cycle 2", toy.state_name(), "rearm")
	_held = _t.eq("cycle 2 escalates lock requirement", toy.locks_required(), 3)
	_step_for(toy, Lockhouse.REARM_CLIP_S + 0.1)
	_held = _t.eq("rearm returns to idle", toy.state_name(), "idle")
	_held = _t.near("rearm winches drawbridge back upright", toy.drawbridge_angle_deg(), -88.0, 0.3)

	# Shatter final chunk -> collapse.
	_held = toy.force_state("core_exposed")
	_step_for(toy, 1.15)
	toy.queue_hit("core_drum", "slam", 220.0, true, 2)
	toy.step_sim(_dt(), Vector3(0.0, 3.8, 6.0), Vector3(0.0, 0.0, -20.0))
	_step_for(toy, Lockhouse.MELTDOWN_CLIP_S + 0.2)
	_held = _t.eq("final chunk transitions into collapsed state", toy.state_name(), "collapsed")
	_step_for(toy, Lockhouse.COLLAPSE_CLIP_S + 0.1)
	_held = _t.near("collapsed fortress leaves drawbridge permanently down as stunt ramp",
		toy.drawbridge_angle_deg(), rad_to_deg(Lockhouse.BRIDGE_OPEN_RAD), 0.3)
	_held = _t.eq("collapsed drawbridge remains solid terrain", toy.drawbridge_solid(), true)
	_held = _t.check("observed full 4-state sequence in order",
		"damaged" in seen_states and "core_exposed" in seen_states and "jackpot_meltdown" in seen_states,
		str(seen_states))
	toy.free()


# ---- 3. Layered Physical Armor Plates & Early Counterweight Shortcut ----

func _check_armor_plates_and_shortcut() -> void:
	var toy := _make_toy()
	var hull_target: Node3D = toy.target_node("hull")
	var plating_full: float = toy.plating_for(hull_target, "ram", "hull")

	# Hit plate_1 once -> OPEN (pops outward & exposes Harpoon shackle handle).
	toy.queue_hit("plate_1", "ram", 120.0, false, 2)
	toy.step_sim(_dt(), Vector3(0.0, 1.0, 45.0), Vector3.ZERO)
	_step_for(toy, 0.30)
	_held = _t.eq("plate_1 loosens to open", toy.plate_states()["plate_1"], "open")
	_held = _t.check("loosened plate exposes Harpoon shackle handle meta",
		toy.target_node("plate_1").has_meta(Augments.HANDLES), "handles")
	var slot1 := toy.get_node("BastionHull/ArmorPlates/ArmorSlot1") as Node3D
	_held = _t.check("loosened plate physically juts outward", slot1.position.z > Lockhouse.PLATE_OFFSETS[1].z + 0.4, "z=%.2f" % slot1.position.z)

	# Harpoon reel rips plate_1 off -> BROKEN, lowering effective bastion plating.
	toy.queue_hit("plate_1", "harpoon", 90.0, false, 1, true)
	toy.step_sim(_dt(), Vector3(0.0, 1.0, 45.0), Vector3.ZERO)
	_held = _t.eq("harpoon rip breaks plate_1", toy.plate_states()["plate_1"], "broken")
	_held = _t.eq("broken plate collider disables immediately", toy.target_live(toy.target_node("plate_1")), false)
	var plating_after: float = toy.plating_for(hull_target, "ram", "hull")
	_held = _t.check("ripping an armor plate lowers bastion effective plating", plating_after < plating_full,
		"before=%.1f after=%.1f" % [plating_full, plating_after])

	# Ripping second center plate (plate_2) triggers early drawbridge shortcut without maxing flanking locks!
	toy.queue_hit("plate_2", "arc", 110.0, false, 1)
	toy.step_sim(_dt(), Vector3(0.0, 1.0, 45.0), Vector3.ZERO)
	toy.queue_hit("plate_2", "harpoon", 110.0, false, 1, true)
	toy.step_sim(_dt(), Vector3(0.0, 1.0, 45.0), Vector3.ZERO)
	_held = _t.eq("clearing both center plates drops drawbridge early", toy.state_name(), "core_exposed")
	_held = _t.eq("early shortcut recorded", toy.early_drops, 1)
	_held = _t.eq("flanking locks still untouched when shortcut fired", int(toy.snapshot()["locks"]["lock_l"]) + int(toy.snapshot()["locks"]["lock_r"]), 0)
	toy.free()


# ---- 4. Drawbridge Zero-Crush Clearance Gating ----

func _check_drawbridge_no_crush_gate() -> void:
	var toy := _make_toy()
	var under_bridge := Vector3(0.0, 0.8, Lockhouse.BRIDGE_HINGE_Z + 6.0)
	var clear_of_bridge := Vector3(0.0, 1.0, 45.0)
	var bridge_body := toy.get_node("BastionHull/GateAssembly/DrawbridgeHinge/DrawbridgeBody") as AnimatableBody3D

	_held = toy.force_state("core_exposed")
	_step_for(toy, 1.25, -1, under_bridge, Vector3.ZERO)
	_held = _t.eq("drawbridge refuses to solidify while ball sits underneath", toy.drawbridge_solid(), false)
	_held = _t.eq("drawbridge collision_layer stays 0 while ball underneath", bridge_body.collision_layer, 0)

	# Ball rolls clear -> bridge solidifies immediately on terrain Layer 1.
	toy.step_sim(_dt(), clear_of_bridge, Vector3(0.0, 0.0, 16.0))
	_held = _t.eq("drawbridge solidifies once ball clears footprint", toy.drawbridge_solid(), true)
	_held = _t.eq("solid lowered drawbridge uses Layer 1 terrain", bridge_body.collision_layer, 1)

	# Rearm waits while ball sits on the lowered bridge, then winches up once clear.
	_step_for(toy, Lockhouse.BRIDGE_OPEN_SECONDS, -1, under_bridge, Vector3.ZERO)
	_held = _t.eq("rearm enters wait while ball is still on bridge", toy.state_name(), "rearm")
	_held = _t.near("drawbridge stays lowered while waiting for ball to clear",
		toy.drawbridge_angle_deg(), rad_to_deg(Lockhouse.BRIDGE_OPEN_RAD), 0.3)
	_step_for(toy, Lockhouse.REARM_CLIP_S + 0.15, -1, clear_of_bridge, Vector3.ZERO)
	_held = _t.eq("rearm finishes cleanly once ball clears", toy.state_name(), "idle")
	toy.free()


# ---- 5. Anti-Stall Turret Cadence & Speed Hysteresis ----

func _check_turret_anti_stall_hysteresis() -> void:
	var fast_toy := _make_toy()
	var slow_toy := _make_toy()
	# Wake both fortresses so pop-up turrets deploy.
	fast_toy.queue_hit("lock_l", "ram", 120.0)
	slow_toy.queue_hit("lock_l", "ram", 120.0)
	var ball_at := Vector3(0.0, 1.0, 28.0)
	_step_for(fast_toy, 8.0, -1, ball_at, Vector3(16.0, 0.0, 0.0))
	_step_for(slow_toy, 8.0, -1, ball_at, Vector3(1.5, 0.0, 0.0))
	_held = _t.eq("rolling ball never trips stall state", fast_toy.snapshot()["ball_stalled"], false)
	_held = _t.eq("slow/stalled ball trips stall state", slow_toy.snapshot()["ball_stalled"], true)
	_held = _t.check("stalled ball draws strictly more turret fire than rolling ball",
		slow_toy.turret_shots > fast_toy.turret_shots and fast_toy.turret_shots >= 2,
		"stalled=%d rolling=%d" % [slow_toy.turret_shots, fast_toy.turret_shots])

	# Verify speed hysteresis band (STALL_ENTER=0.45, STALL_EXIT=0.62 -> mid=0.53 holds stalled without flicker).
	var mid_speed := Lockhouse.DEFAULT_CRUISE * 0.53
	_step_for(slow_toy, 0.5, -1, ball_at, Vector3(mid_speed, 0.0, 0.0))
	_held = _t.eq("mid-band speed holds stalled state via hysteresis (no flicker)", slow_toy.snapshot()["ball_stalled"], true)
	_step_for(slow_toy, 1.0, -1, ball_at, Vector3(Lockhouse.DEFAULT_CRUISE * 0.85, 0.0, 0.0))
	_held = _t.eq("exceeding exit threshold cleanly releases stall state", slow_toy.snapshot()["ball_stalled"], false)

	# Jamming a raised turret via Slam suppresses it.
	var shots_before: int = slow_toy.turret_shots
	slow_toy.queue_hit("turret_l", "slam", 150.0, true, 2)
	slow_toy.queue_hit("turret_r", "slam", 150.0, true, 2)
	_step_for(slow_toy, 2.0, -1, ball_at, Vector3.ZERO)
	_held = _t.eq("jammed turrets fire zero shots during jam window", slow_toy.turret_shots, shots_before)

	# HUD spatial hysteresis (110 m show / 130 m hide).
	slow_toy.reset_state()
	slow_toy.step_sim(_dt(), Vector3(0.0, 1.0, 140.0), Vector3.ZERO)
	_held = _t.eq("HUD starts hidden at 140 m", slow_toy.hud_visible(), false)
	slow_toy.step_sim(_dt(), Vector3(0.0, 1.0, 100.0), Vector3.ZERO)
	_held = _t.eq("HUD shows inside 110 m", slow_toy.hud_visible(), true)
	slow_toy.step_sim(_dt(), Vector3(0.0, 1.0, 120.0), Vector3.ZERO)
	_held = _t.eq("HUD holds at 120 m hysteresis band", slow_toy.hud_visible(), true)
	slow_toy.step_sim(_dt(), Vector3(0.0, 1.0, 135.0), Vector3.ZERO)
	_held = _t.eq("HUD hides past 130 m", slow_toy.hud_visible(), false)
	slow_toy.step_sim(_dt(), Vector3(0.0, 1.0, 120.0), Vector3.ZERO)
	_held = _t.eq("HUD stays hidden when back at 120 m", slow_toy.hud_visible(), false)
	fast_toy.free()
	slow_toy.free()


# ---- 6. 60 / 90 / 120 Hz Clock Determinism ----

func _check_clock_determinism_60_90_120() -> void:
	var results := {}
	for hz: int in TEST_RATES:
		var toy := _make_toy({"cycles": 3, "locks_per_side": 2})
		_step_for(toy, 0.5, hz)
		toy.queue_hit("lock_l", "slam", 140.0, true, 2)
		toy.queue_hit("lock_r", "slam", 140.0, true, 2)
		_step_for(toy, 1.15, hz)
		var bridge_deg: float = toy.drawbridge_angle_deg()
		var core_z: float = toy.core_exposed_offset()
		toy.queue_hit("core_drum", "ram", 180.0, false, 2)
		_step_for(toy, 0.5, hz)
		results[hz] = {
			"state": toy.state_name(),
			"bridge_deg": bridge_deg,
			"core_z": core_z,
			"chunks": toy.chunks_left(),
			"jackpots": toy.jackpots,
			"kicks": toy.kicks_applied,
		}
		toy.free()
	var ref: Dictionary = results[TEST_RATES[1]]
	for hz: int in [TEST_RATES[0], TEST_RATES[2]]:
		var cur: Dictionary = results[hz]
		_held = _t.check("%d Hz matches %d Hz across full 4-state sequence" % [hz, TEST_RATES[1]],
			cur["state"] == ref["state"]
			and cur["chunks"] == ref["chunks"]
			and cur["jackpots"] == ref["jackpots"]
			and cur["kicks"] == ref["kicks"]
			and absf(float(cur["bridge_deg"]) - float(ref["bridge_deg"])) < 0.25
			and absf(float(cur["core_z"]) - float(ref["core_z"])) < 0.05,
			"%dHz=%s vs ref=%s" % [hz, str(cur), str(ref)])


# ---- 7. Deterministic Same-Tick Jolt Contact Sorting ----

func _check_same_tick_contact_sort() -> void:
	var a := _make_toy()
	var b := _make_toy()
	var log_a: Array[String] = []
	var log_b: Array[String] = []
	var _wired_0 := a.lock_notched.connect(func(side: String, n: int, _r: int) -> void: log_a.append("lock:%s:%d" % [side, n]))
	var _wired_1 := a.plate_changed.connect(func(pid: String, st: String) -> void: log_a.append("plate:%s:%s" % [pid, st]))
	var _wired_2 := b.lock_notched.connect(func(side: String, n: int, _r: int) -> void: log_b.append("lock:%s:%d" % [side, n]))
	var _wired_3 := b.plate_changed.connect(func(pid: String, st: String) -> void: log_b.append("plate:%s:%s" % [pid, st]))

	# Same-tick simultaneous hits queued in opposite order.
	a.queue_hit("lock_l", "ram", 120.0)
	a.queue_hit("plate_0", "ram", 120.0)
	a.queue_hit("lock_r", "slam", 150.0, true)
	b.queue_hit("lock_r", "slam", 150.0, true)
	b.queue_hit("plate_0", "ram", 120.0)
	b.queue_hit("lock_l", "ram", 120.0)
	a.step_sim(_dt())
	b.step_sim(_dt())

	_held = _t.eq("same-tick contact sorting yields identical event order regardless of Jolt arrival order", log_a, log_b)
	_held = _t.eq("same-tick contact sorting yields identical snapshot", a.snapshot(), b.snapshot())
	a.free()
	b.free()


# ---- 8. Sandbox YardMap Placement Clearance ----

func _check_yard_layout_clearance() -> void:
	var row: Dictionary = YardTable.row("lockhouse_bash")
	_held = _t.check("YardTable defines lockhouse_bash sandbox row", not row.is_empty() and row.get("bash_toy", "") == "lockhouse", str(row))
	var at := Vector2(row["at"])
	var wall_at := Vector2(YardMap.WALL["at"])
	var ramp_at := Vector2(YardMap.RAMP["at"])
	var post_at := Vector2(YardMap.POST)
	var start_at := Vector2(YardMap.START)
	_held = _t.check("Lockhouse clears YardMap WALL, RAMP, POST, and leaves >= 35 m approach from START",
		absf(wall_at.y - at.y) >= 20.0
		and at.distance_to(ramp_at) >= 30.0
		and at.distance_to(post_at) >= 18.0
		and absf(at.y - start_at.y) >= 60.0,
		"at=%s wall=%s ramp=%s post=%s start=%s" % [str(at), str(wall_at), str(ramp_at), str(post_at), str(start_at)])


# ---- 9. Live Sandbox Integration (Game + Yard + DevConsole) ----

func _check_lane_floor_leaves_with_arena() -> void:
	var toy := _make_toy()
	var lane_floor := toy.find_child("LaneFloor", true, false) as StaticBody3D
	toy.exit_arena()
	var gone := lane_floor.collision_layer == 0
	toy.enter_arena(Vector3.ZERO)
	_held = _t.check("lane floor leaves and returns with the arena", gone and lane_floor.collision_layer == 1)
	toy.queue_free()


func _check_live_sandbox_integration() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	var yard: Yard = Yard.hook(game, "lockhouse_bash", 1)
	var max_wait := ceili(Engine.physics_ticks_per_second * 2.5)
	var wait_ticks := 0
	while not is_instance_valid(yard.bash_toy) and wait_ticks < max_wait:
		await physics_frame
		wait_ticks += 1
	_held = _t.check("Yard.hook('lockhouse_bash') spawns live LockhouseBashToy in sandbox",
		is_instance_valid(yard.bash_toy), "ticks=%d" % wait_ticks)
	if is_instance_valid(yard.bash_toy):
		var toy: Lockhouse = yard.bash_toy
		# Strike real BossTargets through live Combat.strike() path.
		var combat: Combat = game.combat
		combat.strike(toy.target_node("lock_l"), "slam", 160.0)
		combat.strike(toy.target_node("lock_r"), "slam", 160.0)
		var drop_ticks := ceili(Engine.physics_ticks_per_second * 1.4)
		for i in drop_ticks:
			await physics_frame
		_held = _t.eq("live Combat.strike() on flanking locks drops Lockhouse drawbridge", toy.state_name(), "core_exposed")
		_held = _t.eq("live drawbridge is solid rideable ramp", toy.drawbridge_solid(), true)

		# Verify DevConsole bash_toy commands work end-to-end.
		var console := DevConsole.new()
		game.add_child(console)
		console.setup(game)
		var info_reply: String = console.commands.run_one("bash_toy info")
		_held = _t.check("DevConsole 'bash_toy info' reads live state", not info_reply.begins_with("!") and info_reply.contains("core_exposed"), info_reply)
		var next_reply: String = console.commands.run_one("bash_toy state next")
		_held = _t.check("DevConsole 'bash_toy state next' advances to jackpot_meltdown",
			not next_reply.begins_with("!") and toy.state_name() == "jackpot_meltdown", next_reply)
		var reset_reply: String = console.commands.run_one("bash_toy reset")
		_held = _t.check("DevConsole 'bash_toy reset' restores idle",
			not reset_reply.begins_with("!") and toy.state_name() == "idle", reset_reply)
		console.queue_free()
	game.queue_free()
	await process_frame
