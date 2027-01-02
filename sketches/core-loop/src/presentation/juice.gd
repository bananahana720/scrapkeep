extends Node

const WeaponEjectFx := preload("res://src/presentation/weapon_eject_fx.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Redline := preload("res://src/combat/redline.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const DamageNumbers := preload("res://src/presentation/damage_numbers.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const NUMBER_LIFT := 1.6
const SimClock := preload("res://src/core/sim_clock.gd")
const Parts := preload("res://src/build/parts.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Palette := preload("res://src/core/palette.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Contact := preload("res://src/movement/contact.gd")
const Augments := preload("res://src/movement/augments.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Roster := preload("res://src/combat/roster.gd")
const HitScrape := preload("res://src/presentation/hit_scrape.gd")
const MachinePaint := preload("res://src/presentation/machine_paint.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")
const Thunder := preload("res://src/core/thunder.gd")
const RamReady := preload("res://src/presentation/ram_ready.gd")


const SettingsStore := preload("res://src/ui/settings_store.gd")
const SPINE_CAP_MS := 60.0
const SHAKE_CAP := 0.5
const IMPACT_ZOOM_FRAMES := 2
const IMPACT_ZOOM_S := 2.0 / 60.0
const IMPACT_ZOOM_CAP := 6.5
const IMPACT_ZOOM := {
	"heavy": -3.4,
	"crit": -2.6,
	"harpoon_bit": -2.4,
	"boss_weak_point_hit": -4.2,
	"enemy_rebounded": -3.0,
	"heat_blast": -3.8,
	"core_gained": -2.6,
	"posture_break": -4.6,
	"piece_shattered": -3.2,
}
const SHOT_MICRO_KICK := 0.055
const SHOT_MICRO_RECOIL := 0.045
const HEAVY_STOP_FLOOR_MS := 45.0
const HEAVY_STOP_CAP_MS := 58.0
const PUNCH_PRESETS := {
	"comic": {
		"shot_kick": 1.35, "shot_recoil": 1.45, "shot_rumble": 0.90, "shot_cooldown_ms": 75,
		"move_fov": 1.10, "move_squash": 1.30, "carve_bank": 0.11, "carve_kick": 0.16,
		"bump_squash": 1.30, "bump_kick": 1.25,
		"heavy_stop_mult": 1.22, "impact_zoom_mult": 1.35,
		"spring": 340.0, "damping": 12.5, "speed_couple": 0.0, "fov_snap_s": 0.28,
	},
	"snap": {
		"shot_kick": 1.00, "shot_recoil": 1.00, "shot_rumble": 0.75, "shot_cooldown_ms": 70,
		"move_fov": 1.00, "move_squash": 1.05, "carve_bank": 0.08, "carve_kick": 0.12,
		"bump_squash": 1.10, "bump_kick": 1.10,
		"heavy_stop_mult": 1.08, "impact_zoom_mult": 1.15,
		"spring": 460.0, "damping": 19.0, "speed_couple": 0.0, "fov_snap_s": 0.22,
	},
	"overdrive": {
		"shot_kick": 1.20, "shot_recoil": 1.15, "shot_rumble": 1.00, "shot_cooldown_ms": 65,
		"move_fov": 1.35, "move_squash": 1.20, "carve_bank": 0.14, "carve_kick": 0.22,
		"bump_squash": 1.20, "bump_kick": 1.35,
		"heavy_stop_mult": 0.96, "impact_zoom_mult": 1.28,
		"spring": 560.0, "damping": 20.0, "speed_couple": 0.35, "fov_snap_s": 0.19,
	},
}
const STRIKE_STOP_FACTS := ["enemy_struck", "boss_weak_point_hit", "multi_kill", "harpoon_bit", "posture_changed",
	"posture_break", "boss_defeated", "piece_shattered", "test", "comfort"]
const STOP_FLOOR_MS := 4.0
const STOP_TRIM_FLOOR_MS := 8.0
const BITE_STOP_MS := 0.0
const CONTACT_KINDS := ["ram", "stomp", "slam"]
const THROW_LO := 11.0
const THROW_STOP_MS := [22.0, 58.0]
const THROW_SHAKE := [0.2, 0.5]
const SHATTER_WEIGHT := {3: ["hit", 0.0], 4: ["heavy", 0.0], 5: ["heavy", 30.0]}
const MAX_BURSTS := 6
const SHELL_PER_CLASS := 0.0
const SHELL_RATE := 9.0
const PULSE_SPEED := 9.0
const PULSE_MAX := 0.22
const SHELL_SWING := 0.15

const SPRING := 420.0
const MAX_SQUASH := 0.50
const SPRING_STEP := 1.0 / 120.0
const MAX_SPRING_STEPS := 64

const RUMBLE := {
	"near_miss": {"weak": 0.6, "strong": 0.0, "ms": 60},
	"harpoon_bit": {"weak": 0.35, "strong": 0.1, "ms": 50},
	"ram": {"weak": 0.25, "strong": 0.55, "ms": 100},
	"slammed": {"weak": 0.2, "strong": 0.75, "ms": 150},
	"landed": {"weak": 0.0, "strong": 0.4, "ms": 80},
	"carved": {"weak": 0.35, "strong": 0.15, "ms": 70},
	"bumped": {"weak": 0.2, "strong": 0.6, "ms": 90},
	"player_hit": {"weak": 0.45, "strong": 0.7, "ms": 170},
	"multi_kill": {"weak": 0.4, "strong": 0.3, "ms": 90},
	"crowd_broken": {"weak": 0.45, "strong": 0.95, "ms": 240},
	"boss_weak_point_hit": {"weak": 0.5, "strong": 0.65, "ms": 120},
	"posture_changed": {"weak": 0.35, "strong": 0.8, "ms": 180},
	"posture_break": {"weak": 0.45, "strong": 1.0, "ms": 260},
	"boss_defeated": {"weak": 0.5, "strong": 1.0, "ms": 400},
	"piece_shattered": {"weak": 0.3, "strong": 0.55, "ms": 90},
	"heft_class_changed": {"weak": 0.15, "strong": 0.5, "ms": 220},
	"beacon_unsealed": {"weak": 0.3, "strong": 0.85, "ms": 320},
	"heat_skim": {"weak": 0.6, "strong": 0.0, "ms": 60},
	"heat_redline": {"weak": 0.25, "strong": 0.0, "ms": Redline.COOK_OFF_S * 1000.0},
	"heat_blast": {"weak": 0.4, "strong": 1.0, "ms": 180},
	"shot_called": {"weak": 0.0, "strong": 0.5, "ms": 80},
	"call_met": {"weak": 0.0, "strong": 1.0, "ms": 250},
	"shot_fired": {"weak": 0.22, "strong": 0.06, "ms": 38},
	"ram_ready": {"weak": 0.3, "strong": 0.0, "ms": 45},
	"boosted": {"weak": 0.30, "strong": 0.20, "ms": 65},
	"launched": {"weak": 0.35, "strong": 0.65, "ms": 140},
}
const RUMBLE_FLOOR := 0.05
const TRY_RUMBLE := Vector2(0.45, 0.75)
const TRY_RUMBLE_S := 0.22
const CARVE_PITCH_SPEED := 14.0

const ANSWERED_DB := -10.0

var ctx
var player
var camera
var audio
var vfx
var weapon_eject: WeaponEjectFx
var hook_log: Array = []
# How far the last blow of the ball pushed the camera.
var thump_kick := 0.0
var hit_stop_log: Array = []
var hit_stop_sink: Callable
var localized_stop_sink: Callable
var _pending_localized := {}
# A weak point's longer hold waits for the blow that found it. A shot holds nothing, there too.
var _weak_stop_ms := 0.0
var resolve_of: Callable
var plating_of: Callable
var heft_of: Callable
var number_sink: Callable
# Whether the thing the ball hit there speaks for itself. The plain thud then stays under it.
var bump_answered: Callable
var shell := 1.0
var stop_scale := 1.0
var shake_scale := 1.0
var rumble_scale := 1.0
var punch_scale := SettingsStore.PUNCH_DEFAULT
var multi_log: Array = []
var rumble_log: Array = []
const RUMBLE_LOG_CAP := 512
const LOG_CAP := 2048

var _reduced_motion := false
var _last_shot_feel_ms := -10000
var _last_coil_ms := -10000
var _squash := 0.0
var _squash_velocity := 0.0
var _squash_hold := 0.0
var _axis := Vector3.UP
var _plant_t := -1.0
var _pylon_parts := {}
var _pylon_transform := Transform3D.IDENTITY
var _ghosts: Array = []
var _shell_velocity := 0.0
var _heft_class := 1
var _stops: Array = []
var _hits: Array = []
var _kills: Array = []
# Whether the ball itself struck last.
var _ball_struck := false
# By machine: [whether its last strike was the ball's, when].
var _strikers := {}
var _ball_wrecks := 0
var _crowd := 0
var _crowd_since := -100000
var _ball_hit_ms := -100000
var _thumped := false
var _set_up := false
var _blasts: Array = []
var _weighed: Array = []
var _posture_seen := {}
var _flush_queued := false
var _multi_size := 0
var _number_key_serial := 0
var _multi_last := -100000
var _rumble_until := -1
var _rumble_weak := 0.0
var _rumble_strong := 0.0
var _rumble_fact := ""


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Juice"
	player = ctx.player
	camera = ctx.camera
	if camera != null and camera.has_method("set_feel_mode"):
		camera.set_feel_mode(punch_mode())
	hit_stop_sink = ctx.hit_stop
	var events = ctx.events
	events.landed.connect(_on_landed)
	events.slammed.connect(_on_slammed)
	events.jumped.connect(_on_jumped)
	events.dashed.connect(_on_dashed)
	events.boosted.connect(_on_boosted)
	events.launched.connect(_on_launched)
	SignalWire.listen(player, "swing_launched", _on_swing_launched)
	events.mounted.connect(_on_mounted)
	events.dismounted.connect(_on_dismounted)
	events.enemy_struck.connect(_on_enemy_struck)
	events.enemy_killed.connect(_on_killed)
	events.scrap_collected.connect(_on_scrap)
	events.player_blow.connect(_on_player_hit)
	@warning_ignore("unsafe_method_access")
	events.blow_glanced.connect(_on_blow_glanced)
	@warning_ignore("unsafe_method_access")
	events.death_averted.connect(_on_death_averted)
	events.shot_fired.connect(_on_shot)
	events.stage_entered.connect(func(_stage: int, _retry: bool): _reset())
	for signal_name in ["stage_content_cleared", "boss_arena_entered"]:
		if events.has_signal(signal_name):
			var argc := SignalWire.arg_count(events, signal_name)
			events.connect(signal_name, _reset.unbind(argc) if argc > 0 else _reset)
	events.run_started.connect(func(_class_id: String): _heft_class = 1)
	_wire_loop_rumble(events)
	if ctx.spawner != null and ctx.spawner.has_method("resolve"):
		resolve_of = Callable(ctx.spawner, "resolve")
	if ctx.spawner != null and ctx.spawner.has_method("plating_of"):
		plating_of = Callable(ctx.spawner, "plating_of")
	if ctx.spawner != null and ctx.spawner.has_method("heft"):
		heft_of = Callable(ctx.spawner, "heft")
	var trail = ctx.spawner.get("wear_trail") if ctx.spawner != null else null
	if trail != null:
		SignalWire.listen(trail, "sparked", _on_trail_spark)
	var charges = ctx.spawner.get("sticky") if ctx.spawner != null else null
	if charges != null and charges.has_signal("stuck"):
		charges.stuck.connect(_on_stuck)
	wire_optional()


func wire_optional() -> void:
	var events = ctx.events
	SignalWire.listen(events, "beacon_unsealed", _on_unsealed)
	SignalWire.listen(events, "heft_class_changed", _on_heft_class)
	SignalWire.listen(events, "weight_lifted", _on_weight_lifted)
	SignalWire.listen(events, "heft_class_dropped", _on_heft_class)
	SignalWire.listen(events, "boss_weak_point_hit", _on_weak_point)
	SignalWire.listen(events, "enemy_rebounded", _on_rebounded)
	SignalWire.listen(events, "near_miss", _on_near_miss)
	SignalWire.listen(events, "scrap_lost", _on_scrap_lost)
	SignalWire.listen(events, "sticky_detonated", _on_detonated)
	SignalWire.listen(events, "rocket_jumped", _on_rocket_jumped)
	SignalWire.listen_part_shown(events, _on_part)
	SignalWire.listen(events, "core_gained", _on_core)
	SignalWire.listen(events, "quick_break", _on_quick_break)
	SignalWire.listen(events, "harpoon_bit", _on_harpoon_bit)
	SignalWire.listen(events, "carved", _on_carved)
	SignalWire.listen(events, "bumped", _on_bumped)
	SignalWire.listen(events, "enemy_walled", _on_walled)
	SignalWire.listen(events, "enemy_fell", _on_fell)
	SignalWire.listen(events, "posture_changed", _on_posture)
	SignalWire.listen(events, "boss_defeated", _on_boss_defeated)


func _on_harpoon_bit(_enemy: Node3D, _at: Vector3) -> void:
	request_hit_stop(BITE_STOP_MS / 1000.0, "harpoon_bit")
	impact_zoom("harpoon_bit")
	rumble("harpoon_bit")


func _on_carved(_at: Vector3, seconds: float, speed: float) -> void:
	var share := clampf(seconds / 1.2, 0.4, 1.0)
	var preset := punch_preset()
	var couple := _speed_boost_mult()
	if audio != null and not _win_plays_out():
		audio.play("carved", lerpf(-4.0, 0.0, share), clampf(speed / CARVE_PITCH_SPEED, 0.85, 1.25))
	var travel: Vector3 = player.planar_velocity() if player != null else Vector3.FORWARD
	var dir := travel.normalized() if travel.length() > 0.2 else Vector3.FORWARD
	var right: Vector3 = camera.yaw_basis().x if camera != null else Vector3.RIGHT
	var side := dir.dot(right)
	var bank_sign := -1.0 if side >= 0.0 else 1.0
	if camera != null and camera.has_method("bank_kick"):
		camera.bank_kick(bank_sign * float(preset["carve_bank"]) * share * couple)
	_camera("kick", "carved", -dir, float(preset["carve_kick"]) * share * couple)
	_camera("punch_fov", "carved", Vector3.ZERO, 3.2 * share * float(preset["move_fov"]) * couple, float(preset["fov_snap_s"]))
	if not _reduced_motion:
		squash(-0.12 * share * float(preset["move_squash"]), dir)
	rumble("carved", share)


func _win_plays_out() -> bool:
	var flow = ctx.get("flow") if ctx != null else null
	return flow != null and flow.has_method("plays_out") and flow.plays_out()


static func collision_share(row: Dictionary, speed: float) -> float:
	return clampf((speed - float(row["min_speed"])) / (float(row["full_speed"]) - float(row["min_speed"])), 0.0, 1.0)


static func _span(pair: Array, share: float) -> float:
	return lerpf(float(pair[0]), float(pair[1]), share)


func _on_bumped(at: Vector3, normal: Vector3, speed: float) -> void:
	var row := EventKinds.juice("bumped")
	var share := collision_share(row, speed)
	var preset := punch_preset()
	var couple := _speed_boost_mult()
	squash(lerpf(0.16, float(row["squash"]), share) * float(preset["bump_squash"]), normal)
	_camera("kick", "bumped", -normal, maxf(0.10, float(row["kick"]) * share) * float(preset["bump_kick"]) * couple)
	if audio != null:
		var spoken := bump_answered.is_valid() and bool(bump_answered.call(at))
		audio.play("bumped", _span(row["db"], share) + (ANSWERED_DB if spoken else 0.0), _span(row["pitch"], share))
	if vfx != null:
		vfx.play_fx("bumped", at, Color.TRANSPARENT, "", normal)
	if share >= float(row["shake_from"]):
		request_shake(float(row["shake"]) * share, 0.18, "bumped")
	rumble("bumped", maxf(share, 0.40))


func _on_walled(enemy: Node3D, at: Vector3, normal: Vector3, speed: float) -> void:
	var row := EventKinds.juice("enemy_walled")
	var share := collision_share(row, speed)
	if audio != null:
		audio.play("enemy_walled", _span(row["db"], share), _span(row["pitch"], share))
	if vfx != null:
		vfx.play_fx("enemy_walled", at, Color.TRANSPARENT, "", normal)
	var by_gun: bool = Thunder.on and enemy != null and _strikers.has(enemy.get_instance_id()) and not _strikers[enemy.get_instance_id()][0]
	if not by_gun and player != null and at.distance_to(player.shown_position()) <= float(row["near_m"]):
		request_shake(float(row["shake"]) * share, 0.15, "enemy_walled")


func _on_fell(at: Vector3, speed: float) -> void:
	var row := EventKinds.juice("enemy_fell")
	if speed < float(row["min_speed"]):
		return
	var share := collision_share(row, speed)
	if audio != null:
		audio.play_at("enemy_fell", at, _span(row["db"], share), _span(row["pitch"], share))
	if vfx != null:
		vfx.play_fx("enemy_fell", at, Color.TRANSPARENT, "", Vector3.UP)


func on_prop_kicked(at: Vector3, mode: String, speed: float, stuff: String) -> void:
	var all: Dictionary = EventKinds.juice("prop_kicked")
	var row: Dictionary = all["moves"][mode]
	var made: Dictionary = all["stuffs"][stuff]
	var share := clampf((speed - 4.0) / 26.0, 0.0, 1.0)
	if audio != null:
		audio.play("prop_kicked", float(row["db"]) + float(made["db"]) + 4.0 * share, float(made["pitch"]) * _span(row["pitch"], share), "SFX", String(made["sound"]))
	if vfx != null and vfx.has_method("burst"):
		vfx.burst("dust", at - Vector3.UP * 0.4, EventKinds.color("landed"), int(row["dust"]))


# A curse breaks: as much as the ball's heaviest ram, and a ring as wide as what it knocks over.
func on_curse_broke(at: Vector3) -> void:
	_thump(at, 0.8, 14, "enemy_struck")
	request_shake(0.45, 0.35, "enemy_struck")
	rumble("ram")
	if vfx != null:
		var drawn: Node = vfx
		drawn.call(&"impact_shockwave", at, 40.0, Vector3.UP, Palette.LEDGER_CREAM, "break_ring")
		drawn.call(&"burst", "debris", at, Palette.CHARCOAL, 12)
		drawn.call(&"burst", "fountain", at, Palette.LEDGER_CREAM, 20)
	if audio != null:
		var voice: Node = audio
		voice.call(&"play_at", "world_fact", at, 0.0, 1.0, "SFX", "curse_ball_break")


# A bell swings, a log rolls, a needle whirls or washing flaps.
func on_scene_struck(at: Vector3, kind: String, speed: float, pitch: float) -> void:
	var row: Dictionary = EventKinds.juice("scene_struck")[kind]
	if audio != null:
		var voice: Node = audio
		voice.call(&"play_at", "scene_struck", at, _span(row["db"], collision_share(EventKinds.juice("scene_struck"), speed)), pitch * float(row["pitch"]), "SFX", String(row["sound"]))


# A truck, a hut or an engine goes up under the ball, and comes down behind it.
func on_prop_heaved(at: Vector3, what: String, speed: float, stuff: String) -> void:
	var all: Dictionary = EventKinds.juice("prop_heaved")
	var row: Dictionary = all[what]
	var share := clampf(speed / float(all["full_speed"]), 0.0, 1.0)
	if audio != null:
		audio.play("prop_heaved", _span(row["db"], share), _span(row["pitch"], share), "SFX", String(row[stuff]))
	if vfx != null:
		vfx.play_fx("prop_heaved", at, Color.TRANSPARENT, what)
	var player = ctx.get("player")
	if player != null and at.distance_to(player.shown_position()) <= float(all["near_m"]):
		request_shake(float(row["shake"]) * share, 0.15, "prop_heaved")


func _reset() -> void:
	if ctx.run.has_method("heft_class"):
		_heft_class = int(ctx.run.heft_class())
	if camera != null:
		camera.set_lock(null)
	_squash = 0.0
	_squash_velocity = 0.0
	_squash_hold = 0.0
	_plant_t = -1.0
	_last_shot_feel_ms = -10000
	_last_coil_ms = -10000
	_hits.clear()
	_kills.clear()
	_strikers.clear()
	_ball_struck = false
	_ball_wrecks = 0
	_crowd = 0
	_ball_hit_ms = -100000
	_set_up = false
	_blasts.clear()
	_weighed.clear()
	_posture_seen.clear()
	_multi_size = 0
	_number_key_serial = 0
	for ghost in _ghosts:
		if is_instance_valid(ghost["node"]):
			ghost["node"].queue_free()
	_ghosts.clear()


func set_comfort(id: String, level: float) -> void:
	level = clampf(level, 0.0, 1.0)
	match id:
		"shake":
			shake_scale = level
			if camera != null:
				camera.motion_scale = level
		SettingsStore.RUMBLE:
			rumble_scale = level
		"hitstop":
			stop_scale = level
		SettingsStore.PUNCH:
			punch_scale = level
			if camera != null and camera.has_method("set_feel_mode"):
				camera.set_feel_mode(punch_mode())


func set_reduced_motion(on: bool) -> void:
	_reduced_motion = on
	if camera != null:
		camera.reduced_motion = on


func comfort(id: String) -> float:
	match id:
		"shake":
			return shake_scale
		SettingsStore.RUMBLE:
			return rumble_scale
		"hitstop":
			return stop_scale
		SettingsStore.PUNCH:
			return punch_scale
	return stop_scale


func punch_mode() -> String:
	return SettingsStore.punch_mode_of(punch_scale)


func punch_preset() -> Dictionary:
	return PUNCH_PRESETS[punch_mode()]


func _speed_boost_mult() -> float:
	var couple := float(punch_preset()["speed_couple"])
	if couple <= 0.0 or player == null or not player.has_method("speed_fraction"):
		return 1.0
	return 1.0 + couple * clampf(float(player.speed_fraction()), 0.0, 1.0)


func _escalate_heavy_stop(base_ms: float) -> float:
	var mult := float(punch_preset()["heavy_stop_mult"])
	return clampf(maxf(base_ms, HEAVY_STOP_FLOOR_MS) * mult, HEAVY_STOP_FLOOR_MS, HEAVY_STOP_CAP_MS)


# Loads the springs and throws the pilot in the seat. The shell is steel and keeps its shape.
func squash(amount: float, axis: Vector3) -> void:
	var boosted := amount * (1.14 if (not _reduced_motion and amount >= 0.28) else 1.0)
	_squash = clampf(boosted, -MAX_SQUASH, MAX_SQUASH)
	_squash_velocity = 0.0
	_squash_hold = 0.052 if (not _reduced_motion and amount >= 0.25) else 0.0
	if axis.length_squared() > 0.01:
		_axis = axis.normalized()
	if not _reduced_motion and amount >= 0.28 and player != null:
		var now := SimClock.msec()
		if vfx != null and vfx.has_method("anticipation_coil") and now - _last_coil_ms >= 160:
			_last_coil_ms = now
			var base_at: Vector3 = player.shown_position() - _axis * (Tuning.RADIUS * 0.92)
			var col: Color = player.class_color() if player.has_method("class_color") else Palette.AMBER
			vfx.anticipation_coil(base_at, _axis, absf(_squash), col)
		var pod: Node = player.pod_mount() if player.has_method("pod_mount") else null
		if pod != null:
			var live := pod.find_child("PilotLiveliness", true, false)
			if live != null and live.has_method("trigger_landing"):
				live.trigger_landing(clampf(amount * 2.2, 0.5, 1.8))


func pulse(amount: float) -> void:
	var room := clampf(1.0 - signf(amount) * (shell - shell_target()) / SHELL_SWING, 0.0, 1.0)
	_shell_velocity = clampf(_shell_velocity + amount * room * PULSE_SPEED, -PULSE_MAX * PULSE_SPEED, PULSE_MAX * PULSE_SPEED)


func _on_landed(impact: float) -> void:
	squash(clampf(impact / 24.0, 0.0, 0.44), player.state.contact_normal)
	rumble("landed", clampf((impact - 10.0) / 16.0, 0.0, 1.0))
	if impact > 18.0:
		_camera("kick", "landed", Vector3.DOWN, impact * 0.012)


func _on_jumped(air: bool) -> void:
	if not _reduced_motion:
		squash(-0.24 if air else -0.30, Vector3.UP)


func _on_slammed(_at: Vector3, strength: float, _flatness: float) -> void:
	if strength < 0.05:
		return
	var preset := punch_preset()
	var couple := _speed_boost_mult()
	squash((0.32 + 0.20 * minf(strength, 1.0)) * float(preset["move_squash"]), player.state.contact_normal)
	rumble("slammed", minf(strength, 1.0))
	_camera("kick", "slammed", Vector3.DOWN, (0.38 + 0.38 * minf(strength, 1.5)) * float(preset["bump_kick"]) * couple)
	_camera("punch_fov", "slammed", Vector3.ZERO, -4.6 * minf(strength, 1.5) * float(preset["impact_zoom_mult"]), float(preset["fov_snap_s"]))


func _process(delta: float) -> void:
	if player == null:
		return
	step_springs(delta)
	var juice: Node3D = player.juice_node()
	juice.basis = Basis.from_scale(Vector3.ONE * shell)
	var ground: Vector3 = player.state.contact_normal if player.state.grounded else Vector3.UP
	juice.position = ground * Tuning.RADIUS * (shell - 1.0)
	var mount: Node3D = player.pod_mount() if player.has_method("pod_mount") else null
	if mount != null:
		mount.position = juice.position
	_animate_pylon(delta)
	if vfx != null and audio != null:
		vfx.set_chain(audio.kill_streak.length if audio.kill_streak.live(SimClock.msec()) else 0, audio.kill_streak.rung)


func step_springs(delta: float) -> void:
	var steps := clampi(ceili(delta / SPRING_STEP), 1, MAX_SPRING_STEPS)
	var h := delta / float(steps)
	var target := shell_target()
	var preset := punch_preset()
	var spring := float(preset["spring"])
	var damping := float(preset["damping"])
	for _i in steps:
		if _squash_hold > 0.0:
			_squash_hold = maxf(0.0, _squash_hold - h)
		else:
			var accel := -spring * _squash - damping * _squash_velocity
			_squash_velocity += accel * h
			_squash += _squash_velocity * h
		var shell_accel := SHELL_RATE * SHELL_RATE * (target - shell) - 2.0 * 0.45 * SHELL_RATE * _shell_velocity
		_shell_velocity += shell_accel * h
		shell += _shell_velocity * h


func squash_amount() -> float:
	return _squash


func _on_dashed(direction: Vector3) -> void:
	var preset := punch_preset()
	var couple := _speed_boost_mult()
	_camera("punch_fov", "dashed", direction, 7.5 * float(preset["move_fov"]) * couple, float(preset["fov_snap_s"]))
	squash(-0.20 * float(preset["move_squash"]), direction)


func _on_boosted(direction: Vector3) -> void:
	var preset := punch_preset()
	var couple := _speed_boost_mult()
	_camera("punch_fov", "boosted", direction, 5.5 * float(preset["move_fov"]) * couple, float(preset["fov_snap_s"]))
	_camera("kick", "boosted", -direction, 0.14 * float(preset["bump_kick"]) * couple)
	squash(-0.16 * float(preset["move_squash"]), direction)
	rumble("boosted")


func _on_swing_launched(_at: Vector3) -> void:
	var velocity: Vector3 = player.state.velocity
	var strength := clampf(velocity.length() / 40.0, 0.25, 1.0)
	var preset := punch_preset()
	_camera("punch_fov", "swing_launched", velocity, 9.0 * float(preset.move_fov) * strength, 0.38)
	_camera("kick", "swing_launched", -velocity, 0.32 * float(preset.bump_kick) * strength)
	squash(-0.22 * float(preset.move_squash) * strength, velocity)
	rumble("launched", 0.75 * strength)
	if audio != null:
		audio.play("line_state_changed", lerpf(-4.0, 3.0, strength), lerpf(0.88, 1.04, strength), "SFX", "sling_kick", 1)


func _on_launched(velocity: Vector3) -> void:
	var preset := punch_preset()
	var couple := _speed_boost_mult()
	_camera("punch_fov", "launched", velocity, 16.0 * minf(float(preset["move_fov"]), 1.25), 0.85)
	_camera("kick", "launched", -velocity, 0.65 * float(preset["bump_kick"]) * couple)
	squash(-0.32 * float(preset["move_squash"]), velocity)
	rumble("launched")


func _on_dismounted(velocity: Vector3) -> void:
	_eject_ghost()
	if velocity.length() < 1.0:
		return
	_camera("punch_fov", "dismounted", velocity, clampf(4.0 + velocity.length() * 0.2, 4.0, 10.0), 0.35)
	squash(-0.25, velocity)


var _spawner_cached: Node = null
var _near_miss_glyph_ms := -1000
var _root_cached: Node = null


func _is_horde_active() -> bool:
	if not is_instance_valid(_root_cached):
		_root_cached = ctx.get("root") if ctx != null else null
	return _root_cached != null and bool(_root_cached.get_meta("horde_active", false))


func _on_enemy_struck(enemy: Node3D, kind: String, force: float) -> void:
	if not is_instance_valid(enemy):
		return
	_ball_struck = Thunder.is_ball(kind)
	if Thunder.on:
		if _ball_struck and RamReady.ready_for_ram(enemy):
			_set_up = true
		var struck_ms := SimClock.msec()
		if _ball_struck or kind == Thunder.SWUNG:
			_ball_hit_ms = struck_ms
		var ours := _ball_struck or kind == Thunder.SWUNG or (kind == Thunder.THROWN and struck_ms - _ball_hit_ms <= Thunder.THROWN_MS)
		_strikers[enemy.get_instance_id()] = [ours, struck_ms]
	if not is_instance_valid(_spawner_cached):
		var sp = ctx.get("spawner") if ctx != null else null
		if sp is Node and sp.has_method("pending_strike_result"):
			_spawner_cached = sp
	var horde_on := _is_horde_active()
	if kind == "synergy" or (horde_on and (kind == "arc" or kind == "pin" or kind == "fusion" or kind == "item_proc")):
		var dealt_syn := force
		if is_instance_valid(_spawner_cached):
			var pend_syn: Dictionary = _spawner_cached.pending_strike_result(enemy)
			if not pend_syn.is_empty():
				if not bool(pend_syn.get("full", true)) or bool(pend_syn.get("absorbed", false)):
					return
				dealt_syn = float(pend_syn.get("dealt", force))
		if enemy.is_inside_tree():
			if horde_on:
				var now_ms := SimClock.msec()
				var last_ms: int = int(enemy.get_meta("_syn_num_ms", -1000))
				if now_ms - last_ms < 120:
					return
				enemy.set_meta("_syn_num_ms", now_ms)
			if not enemy.has_meta(BossRules.QUIET_HITS):
				_raise_number(_number_key(enemy), dealt_syn, enemy.global_position, kind, false)
		return
	var result := {"dealt": force, "punch": force, "full": true, "part": "", "plating": 0.0}
	var used_pending := false
	if is_instance_valid(_spawner_cached):
		var pend_res: Dictionary = _spawner_cached.pending_strike_result(enemy)
		if not pend_res.is_empty():
			result = pend_res
			used_pending = true
	if not used_pending and resolve_of.is_valid():
		result = resolve_of.call(enemy, kind, force)
	if not bool(result.get("full", true)):
		return
	var player_pos: Vector3 = player.shown_position()
	var at: Vector3 = enemy.global_position if enemy.is_inside_tree() else player_pos
	var dealt := float(result.get("dealt", force))
	var key := _number_key(enemy)
	var absorbed := bool(result.get("absorbed", false))
	var look := ImpactLook.current(enemy)
	if look.is_empty():
		var plating := float(plating_of.call(enemy)) if plating_of.is_valid() else -INF
		look = ImpactLook.strike(enemy, {"kind": kind, "impact": _impact_key(enemy, kind), "result": result, "force": force}, player, plating, false)
	var body_plating := float(look.plating)
	var crit := bool(look.crit)
	var impact: Dictionary = look.impact
	var contact: Vector3 = look.at
	var direction := player_pos.direction_to(contact) if contact != player_pos else Vector3.FORWARD
	var iron := WardenIron.worn_by(enemy)
	_hits.append({"contact": contact, "damage": dealt, "crit": crit, "look": look, "kind": kind,
		"stop": impact["stop"] != "none", "shake": float(impact["shake"]), "key": key, "world": at, "throw": _throw_of(kind, force), "absorbed": absorbed,
		"enemy": enemy, "iron": iron, "skin": Color.BLACK if iron else MachinePaint.of(enemy), "dir": direction, "shear": crit or impact["stop"] == "heavy" or body_plating > 0.0})
	_queue_flush()


func _number_key(enemy: Node3D) -> String:
	if not is_instance_valid(enemy):
		return ""
	if enemy.has_meta("_juice_number_key"):
		return String(enemy.get_meta("_juice_number_key"))
	_number_key_serial += 1
	var key := "e%d" % _number_key_serial
	enemy.set_meta("_juice_number_key", key)
	return key


func _raise_number(key: String, dealt: float, at: Vector3, kind: String, crit: bool) -> void:
	if number_sink.is_valid():
		number_sink.call(key, dealt, at + Vector3.UP * NUMBER_LIFT, DamageNumbers.type_of_kind(kind), "player", crit)


func _impact_key(enemy: Node3D, kind: String) -> String:
	if is_instance_valid(_spawner_cached) and is_instance_valid(enemy):
		var last: Dictionary = _spawner_cached.last_impact
		if not last.is_empty() and int(last.get("enemy", 0)) == enemy.get_instance_id():
			return String(last["key"])
		return kind
	var last = ctx.spawner.get("last_impact") if ctx != null and ctx.spawner != null else null
	if last is Dictionary and not last.is_empty() and is_instance_valid(enemy) and int(last.get("enemy", 0)) == enemy.get_instance_id():
		return String(last["key"])
	return kind


func _throw_of(kind: String, force: float) -> float:
	if not kind in CONTACT_KINDS:
		return -1.0
	var heft := float(heft_of.call()) if heft_of.is_valid() else (float(ctx.spawner.heft()) if ctx != null and ctx.spawner != null and ctx.spawner.has_method("heft") else 1.0)
	if kind == "slam":
		return minf(force * Contact.heft_knock(heft), maxf(force, Contact.KNOCK_CEILING))
	return Contact.ram_knock(Augments.RAM_KNOCK, force, heft)


static func throw_share(throw: float) -> float:
	return clampf((throw - THROW_LO) / (Contact.KNOCK_CEILING - THROW_LO), 0.0, 1.0)


static func throw_stop_ms(throw: float, crit := false) -> float:
	var ms := lerpf(THROW_STOP_MS[0], THROW_STOP_MS[1], throw_share(throw))
	if crit:
		ms *= float(EventKinds.juice("enemy_struck")["crit"]["stop_mult"])
	return minf(ms, SPINE_CAP_MS)


static func stop_ms_for(damage: float, crit := false, heavy := false) -> float:
	var row := EventKinds.juice("enemy_struck")
	var ms := clampf(float(row["stop_ms"]) + float(row["stop_per_damage"]) * maxf(damage, 0.0), float(row["stop_min_ms"]), float(row["stop_cap_ms"]))
	if crit:
		ms *= float(row["crit"]["stop_mult"])
	if heavy:
		ms += float(row["heavy"]["stop_add_ms"])
	return minf(ms, SPINE_CAP_MS)


func _queue_flush() -> void:
	if not _flush_queued:
		_flush_queued = true
		flush.call_deferred()


func flush() -> void:
	_flush_queued = false
	var caught := 0
	for h in _hits:
		if h["kind"] == "sticky":
			caught += 1
	var b_row := EventKinds.juice("sticky_detonated")
	if not _blasts.is_empty():
		var any_crit := false
		for b in _blasts:
			if b[1]:
				any_crit = true
				break
		if any_crit:
			for hit in _hits:
				if hit["kind"] == "sticky":
					hit["crit"] = true
		for blast in _blasts:
			if Thunder.on:
				break
			_camera("punch_fov", "sticky_detonated", Vector3.ZERO,
				minf(float(b_row["punch_fov"]) + float(b_row["punch_per_enemy"]) * caught, float(b_row["punch_cap"])), 0.3)
		_blasts.clear()
	var landed := _flush_weighed()
	var struck := _flush_hits()
	var shake := maxf(float(landed["shake"]), float(struck["shake"]))
	if camera != null and shake > 0.0:
		request_shake(shake, 0.3 if float(landed["shake"]) > float(struck["shake"]) else 0.2, String(landed["fact"]) if float(landed["shake"]) > float(struck["shake"]) else "enemy_struck")
	var stop := maxf(float(landed["stop"]), float(struck["stop"]))
	if stop > 0.0 and _weak_stop_ms > stop:
		request_hit_stop(_weak_stop_ms / 1000.0, "boss_weak_point_hit")
	elif stop > 0.0:
		request_hit_stop(stop / 1000.0, String(landed["fact"]) if float(landed["stop"]) > float(struck["stop"]) else "enemy_struck")
	_weak_stop_ms = 0.0
	_pending_localized.clear()
	_flush_kills()
	_ball_wrecks = 0
	_set_up = false


func _flush_weighed() -> Dictionary:
	var out := {"stop": 0.0, "shake": 0.0, "fact": ""}
	var kick := 0.0
	var kick_fact := ""
	var fov := 0.0
	var fov_fact := ""
	var rumble_strength := 0.0
	var rumble_fact := ""
	for record in _weighed:
		var fact := String(record["fact"])
		var rec_kick := float(record["kick"])
		if rec_kick > kick:
			kick = rec_kick
			kick_fact = fact
		var rec_fov := float(record["punch_fov"])
		if absf(rec_fov) > absf(fov):
			fov = rec_fov
			fov_fact = fact
		var rec_rumble := maxf(float(record["strength"]), 0.35)
		if rec_rumble > rumble_strength:
			rumble_strength = rec_rumble
			rumble_fact = fact
		if float(record["stop_ms"]) > float(out["stop"]):
			out["stop"] = float(record["stop_ms"])
			out["fact"] = fact
		out["shake"] = maxf(float(out["shake"]), float(record["shake"]))
		if out["fact"] == "":
			out["fact"] = fact
	if kick > 0.0:
		_camera("kick", kick_fact, Vector3.DOWN, kick * float(punch_preset()["bump_kick"]))
	if not is_zero_approx(fov):
		_camera("punch_fov", fov_fact, Vector3.ZERO, fov * float(punch_preset()["impact_zoom_mult"]), 0.30)
	if rumble_strength > 0.0:
		rumble(rumble_fact, rumble_strength)
	if float(out["stop"]) >= 25.0:
		if float(out["stop"]) < 55.0:
			out["stop"] = _escalate_heavy_stop(float(out["stop"]))
	_weighed.clear()
	return out


func _flush_hits() -> Dictionary:
	_thumped = false
	if _hits.is_empty():
		return {"stop": 0.0, "shake": 0.0}
	var row := EventKinds.juice("enemy_struck")
	var stop := 0.0
	var shake := 0.0
	var lead := {}
	var by_ball := false
	var accent := {}
	var crit := false
	var shear := false
	var contact := Vector3.ZERO
	var impact_dir := Vector3.ZERO
	var targets: Array = []
	for i in _hits.size():
		var hit: Dictionary = _hits[i]
		var weight: Dictionary = hit.look.weight
		var throw := float(hit.get("throw", -1.0))
		if hit["stop"]:
			var base_stop := stop_ms_for(hit["damage"], hit["crit"]) if weight.is_empty() else float(weight["stop_ms"])
			stop = maxf(stop, maxf(base_stop, throw_stop_ms(throw, hit["crit"]) if throw >= 0.0 else 0.0))
			if hit["crit"] and Thunder.moves(hit["kind"]):
				shake = maxf(shake, float(row["crit"]["shake"]))
		var base_shake := float(hit["shake"]) if weight.is_empty() else float(weight["shake"])
		if Thunder.moves(hit["kind"]):
			by_ball = true
			shake = maxf(shake, maxf(base_shake, lerpf(THROW_SHAKE[0], THROW_SHAKE[1], throw_share(throw)) if throw >= 0.0 else 0.0))
		elif hit["stop"]:
			# A bomb or a special's blast is no gunfire: it shakes a little, without a kick or a zoom.
			shake = maxf(shake, base_shake * float(Thunder.BLAST_SHAKE))
		crit = crit or hit["crit"]
		shear = shear or bool(hit.get("shear", false))
		var enemy_ref = hit.get("enemy")
		if is_instance_valid(enemy_ref) and enemy_ref is Node and not targets.has(enemy_ref):
			targets.append(enemy_ref)
		if hit.get("dir", Vector3.ZERO) != Vector3.ZERO:
			impact_dir = Vector3(hit["dir"])
		if contact == Vector3.ZERO:
			contact = hit["contact"]
		if not weight.is_empty():
			var equal: bool = not lead.is_empty() and weight.fx_scale == lead.look.weight.fx_scale
			# With the ball in the same instant, its hit leads and not a gun's heavier wreck.
			if not lead.is_empty() and Thunder.moves(lead.kind) != Thunder.moves(hit.kind):
				if Thunder.moves(hit.kind):
					lead = hit
			elif lead.is_empty() or weight.fx_scale > lead.look.weight.fx_scale or (equal and
					(throw > lead.throw or (throw == lead.throw and hit.damage > lead.damage))):
				lead = hit
		var element := String(hit.look.element)
		if hit.look.finish.sound != "" and (accent.is_empty() or hit.damage > accent.damage):
			accent = hit
		if vfx != null and i < MAX_BURSTS:
			# A fatal blow may have gained a full spray when health settled.
			# A gun round draws no lightning round its target; frost and heat keep their own cards.
			var lightning: bool = hit.look.finish.form == ImpactLook.Form.SPARK
			if (hit["stop"] or not lightning) and weight.is_empty() and hit.look.finish.form != ImpactLook.Form.STEEL and vfx.has_method("contact_accent"):
				vfx.contact_accent(hit.contact, 0.88 if hit.look.split else 0.67, hit.look.finish)
			vfx.play_fx("enemy_struck", hit["contact"], DamageNumbers.effect_colour(DamageNumbers.type_of_kind(element), "player", hit["crit"]), "crit" if hit["crit"] else "")
		if not hit.get("absorbed", false) and not (is_instance_valid(enemy_ref) and enemy_ref.has_meta(BossRules.QUIET_HITS)):
			_raise_number(hit["key"], hit["damage"], hit["world"], element, hit["crit"])
	var heavy := not lead.is_empty()
	if heavy:
		contact = lead["contact"]
		impact_dir = lead["dir"]
		if lead.look.finish.sound != "":
			accent = lead
	if stop > 0.0:
		stop += EventKinds.STOP_PER_EXTRA_HIT_MS * mini(_hits.size() - 1, 5)
		if heavy:
			stop = _escalate_heavy_stop(stop) if stop >= 32.0 else minf(stop * float(punch_preset()["heavy_stop_mult"]), HEAVY_STOP_CAP_MS)
		_pending_localized = {"targets": targets, "dir": impact_dir if by_ball else Vector3.ZERO, "at": contact, "shear": shear}
	if not accent.is_empty() and audio != null:
		audio.play("enemy_struck", -8.0 if accent.look.weight.is_empty() else -4.0, 1.0, "SFX", accent.look.finish.sound)
	if crit and audio != null:
		audio.play("enemy_struck", 0.0, 1.0, "SFX", String(row["crit"]["sound"]))
	if by_ball and crit and not heavy and stop > 0.0:
		impact_zoom("crit")
	if by_ball and not heavy and stop > 0.0 and impact_dir != Vector3.ZERO:
		_camera("kick", "enemy_struck", impact_dir, 0.14 * float(punch_preset()["bump_kick"]))
		_camera("punch_fov", "enemy_struck", Vector3.ZERO, -1.8 * float(punch_preset()["impact_zoom_mult"]), 0.14)
	if heavy:
		var weight: Dictionary = lead.look.weight
		var share := throw_share(lead["throw"])
		var wrecked := _ball_wrecks > 0
		if by_ball:
			_thumped = true
			var steps := int(Thunder.SET_UP["steps"]) if _set_up else 0
			var grown := Thunder.grown(_charge_wrecks(SimClock.msec()) + steps) if wrecked else 1.0
			_thump(contact, float(weight["kick"]) * Thunder.share(wrecked, "kick") * grown, int(row["heavy"]["dust"]), "enemy_struck", Thunder.share(wrecked, "zoom"))
			shake *= Thunder.share(wrecked, "shake") * grown
		if vfx != null and vfx.has_method("impact_spray"):
			var finish: Dictionary = lead.look.finish.merged({"bare": WardenIron.SHED} if lead["iron"] else {"skin": lead["skin"]})
			vfx.impact_spray(lead["contact"], impact_dir, float(weight["fx_scale"]) * lerpf(0.7, 1.0, share), finish)
		# The fall of a big machine keeps its deep voice, whoever brought it down.
		var big_fall: bool = weight.get("fact", "") == "enemy_killed" and weight.get("weight", "") in ["massive", "climax"]
		if audio != null and weight["body"] != "" and (by_ball or big_fall):
			audio.play("enemy_struck", weight["body_db"], weight["body_ratio"], "SFX", weight["body"])
		if by_ball:
			rumble("ram", lerpf(0.45, 1.0, share) * Thunder.share(wrecked, "pad"))
	_hits.clear()
	return {"stop": stop, "shake": shake}


func _thump(at: Vector3, kick: float, dust: int, fact: String, zoom := 1.0) -> void:
	var preset := punch_preset()
	var couple := _speed_boost_mult()
	var travel: Vector3 = player.planar_velocity()
	var along: Vector3 = travel.normalized() if travel.length() > 0.5 else (at - player.shown_position()).normalized()
	thump_kick = kick * float(preset["bump_kick"]) * couple
	_camera("kick", fact, along, thump_kick)
	impact_zoom("enemy_rebounded" if fact == "enemy_rebounded" else "heavy", zoom)
	squash(0.28 * float(preset["move_squash"]), along)
	if vfx != null and vfx.has_method("burst"):
		vfx.burst("dust", at - Vector3.UP * 0.5, EventKinds.color("landed"), dust)


func _on_rebounded(enemy: Node3D, _speed: float) -> void:
	var row := EventKinds.juice("enemy_rebounded")
	var at: Vector3 = enemy.global_position if is_instance_valid(enemy) and enemy.is_inside_tree() else player.shown_position()
	_thump(at, float(row["kick"]), int(row["dust"]), "enemy_rebounded")
	if camera != null:
		request_shake(float(row["shake"]), 0.2, "enemy_rebounded")


func _on_weak_point(_point_id: String) -> void:
	if _ball_struck or not Thunder.on:
		_camera("kick", "boss_weak_point_hit", Vector3.DOWN, 0.28 * float(punch_preset()["bump_kick"]))
		impact_zoom("boss_weak_point_hit")
		rumble("boss_weak_point_hit")
	_weak_stop_ms = _escalate_heavy_stop(stop_ms_for(30.0, true))
	_queue_flush()


func _on_posture(enemy: Node3D, _posture: float, staggered: bool) -> void:
	if not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	var seen: Array = _posture_seen.get(id, [false, BossPosture.CHUNKS])
	var chunks: int = int(enemy.chunks_left()) if enemy.has_method("chunks_left") else int(seen[1])
	_posture_seen[id] = [staggered, chunks]
	var lost := maxi(int(seen[1]) - chunks, 0)
	var at: Vector3 = enemy.global_position if enemy.is_inside_tree() else player.shown_position()
	if lost > 0 and chunks <= 0:
		weigh("posture_break", {"staggered": true}, at)
	elif staggered and not bool(seen[0]):
		weigh("posture_changed", {"staggered": true, "chunks_lost": lost}, at)
	elif lost > 0:
		weigh("posture_changed", {"chunks_lost": lost}, at)


func _on_boss_defeated() -> void:
	weigh("boss_defeated", {}, player.shown_position() if player != null else Vector3.ZERO)


func on_piece_shattered(tier: int, at: Vector3, by_gun := false) -> void:
	if by_gun and Thunder.on:
		return
	var record := shatter_weight(tier)
	if record.is_empty():
		return
	record["at"] = at
	_weighed.append(record)
	_queue_flush()


static func shatter_weight(tier: int) -> Dictionary:
	if not SHATTER_WEIGHT.has(tier):
		return {}
	var key := String(SHATTER_WEIGHT[tier][0])
	var profile: Dictionary = EventKinds.WEIGHT[key]
	var stop := float(profile["stop_ms"]) if not profile["stop_ms"] is String else stop_ms_for(float(SHATTER_WEIGHT[tier][1]), false, profile["stop_ms"] == "heavy")
	return {"fact": "piece_shattered", "weight": key, "strength": 1.0, "stop_ms": stop, "shake": float(profile["shake"]),
		"kick": float(profile["kick"]), "punch_fov": float(profile["punch_fov"])}


func weigh(fact: String, args: Dictionary, at: Vector3) -> Dictionary:
	var record := EventKinds.weigh(fact, args)
	record["at"] = at
	_weighed.append(record)
	_queue_flush()
	return record


func _on_unsealed(_stage: int) -> void:
	var row := EventKinds.juice("beacon_unsealed")
	_camera("punch_fov", "beacon_unsealed", Vector3.ZERO, float(row["punch_fov"]), 0.6)
	rumble("beacon_unsealed")
	request_hit_stop(0.0, "beacon_unsealed")


func _on_killed(kind: String, at: Vector3, _value: int) -> void:
	if Roster.is_warden_or_boss(kind):
		return
	var run = ctx.get("run") if ctx != null else null
	var tags = run.get("kill_tags") if run != null else null
	_kills.append(tags.get("contact", at) if tags is Dictionary else at)
	@warning_ignore("unsafe_method_access")
	if tags is Dictionary and _by_ball(int(tags.get("id", 0))):
		_ball_wrecks += 1
	_queue_flush()


# A machine the ball knocks off a ledge dies later and is still the ball's. One a gun hit since is not.
func _by_ball(id: int) -> bool:
	var last: Array = _strikers.get(id, [false, 0])
	@warning_ignore("return_value_discarded")
	_strikers.erase(id)
	return last[0] and SimClock.msec() - int(last[1]) <= Thunder.FALL_MS


func _flush_kills() -> void:
	if _kills.is_empty():
		return
	var row := EventKinds.juice("enemy_killed")
	if vfx != null:
		for at in _kills:
			vfx.kill_pop(at)
	var now := SimClock.msec()
	var before := _multi_size if now - _multi_last <= int(row["multi_ms"]) else 0
	_multi_size = before + _kills.size()
	_multi_last = now
	_kills.clear()
	if Thunder.on:
		_break_crowd(now)
	for mark in [4, 8] if Thunder.on and _ball_wrecks > 0 else [2, 4, 8]:
		if before < mark and _multi_size >= mark:
			_log_push(multi_log, [mark, now])
			if not Thunder.on:
				rumble("multi_kill", minf(0.5 + mark / 8.0, 1.0))
				_camera("punch_fov", "multi_kill", Vector3.ZERO, -2.0 - mark * 0.5, 0.3)
			if audio != null:
				audio.play("enemy_killed", 2.0, 1.0, "SFX", "kill_pop")
			if vfx != null:
				vfx.glyph("enemy_killed", player.shown_position(), 1.0, 3.0 + mark, 0.35, Vector3.UP, "ring")


func _charge_over(now: int) -> bool:
	return now < _crowd_since or now - _crowd_since > int(Thunder.CROWD["ms"])


# The machines this charge has wrecked, those of this moment included.
func _charge_wrecks(now: int) -> int:
	return _ball_wrecks + (0 if _charge_over(now) else _crowd)


# The third step: the ball itself wrecked a crowd. Once a crowd, however many more fall.
func _break_crowd(now: int) -> void:
	if _ball_wrecks == 0:
		return
	if _charge_over(now):
		_crowd_since = now
		_crowd = 0
	var before := _crowd
	_crowd += _ball_wrecks
	if before >= int(Thunder.CROWD["kills"]):
		return
	if _crowd < int(Thunder.CROWD["kills"]):
		if _crowd > 1 or not _thumped:
			_camera("punch_fov", "charge_grows", Vector3.ZERO, float(Thunder.GROW["zoom"][_crowd - 1]), float(Thunder.GROW["zoom_s"]))
		return
	rumble("crowd_broken")
	_camera("punch_fov", "crowd_broken", Vector3.ZERO, float(Thunder.CROWD["zoom"]), float(Thunder.CROWD["zoom_s"]))
	if audio != null:
		@warning_ignore("unsafe_method_access")
		audio.crowd_broken()


func _on_scrap(_amount: int, _at: Vector3, _total: int) -> void:
	var row := EventKinds.juice("scrap_collected")
	var rung: int = audio.scrap_streak.rung if audio != null else 0
	pulse(minf(float(row["pulse"]) * (1.0 + 0.2 * rung), float(row["pulse_cap"])))


func _on_scrap_lost(_amount: int, _at: Vector3, _total: int, _cause: String) -> void:
	pulse(float(EventKinds.juice("scrap_lost")["pulse"]))
	squash(0.3, Vector3.UP)


func _on_part(part_id: String, _source: String) -> void:
	if vfx == null:
		return
	var row := EventKinds.juice("part_gained")
	if vfx.has_method("burst"):
		vfx.burst("fountain", player.shown_position() + Vector3.UP * 0.8, part_tint(part_id), int(row["fountain"]))
	pulse(0.12)


static func part_tint(part_id: String) -> Color:
	var def: Resource = Parts.def(part_id)
	if def == null:
		return EventKinds.color("part_gained")
	var rung := ItemGen.resolve_rarity(String(def.rarity))
	var tint: Color = Palette.SANDSTONE if rung in ["", "common"] else RewardGates.rarity_color(rung)
	return EventKinds.juice("part_gained")["element"].get(String(def.element), tint)


func _on_core(_source: String, at: Vector3, _count: int) -> void:
	pulse(0.16)
	impact_zoom("core_gained")
	rumble("piece_shattered", 0.8)
	if vfx != null and vfx.has_method("burst"):
		vfx.burst("fountain", at + Vector3.UP * 0.6, EventKinds.color("core_gained"), int(EventKinds.juice("core_gained")["fountain"]))


func _on_quick_break(_stage: int, _seconds: float, at: Vector3) -> void:
	pulse(0.12)
	if vfx != null and vfx.has_method("burst"):
		var row := EventKinds.juice("quick_break")
		vfx.burst("fountain", at + Vector3.UP * float(row["rise"]), EventKinds.color("quick_break"), int(row["fountain"]))


func _on_near_miss(_kind: String, at: Vector3) -> void:
	var row := EventKinds.juice("near_miss")
	request_hit_stop(0.0, "near_miss")
	var crowded := _is_horde_active()
	if crowded:
		var now_ms := SimClock.msec()
		if now_ms - _near_miss_glyph_ms < 120:
			return
		_near_miss_glyph_ms = now_ms
	_camera("punch_fov", "near_miss", Vector3.ZERO, float(row["punch_fov"]), 0.25)
	rumble("near_miss")
	if vfx != null:
		# In a pack the escape chevron owns direction. A travel arrow here
		# can cover the cockpit and point against the next escape.
		if not crowded:
			var travel: Vector3 = player.planar_velocity()
			vfx.glyph("near_miss", at + Vector3.UP * 1.8, 0.6, 1.4, 0.35, travel if travel.length() > 0.5 else Vector3.ZERO, "", Color(0, 0, 0, 0), "P2")
		vfx.glyph("near_miss", at, 1.0, 4.0, 0.3, Vector3.UP, "ring", Color(0, 0, 0, 0), "P2")


func _on_blow_glanced(from: Vector3) -> void:
	if vfx != null and from.is_finite():
		@warning_ignore("unsafe_method_access")
		vfx.hit_slide(from - player.shown_position())


func _on_death_averted(_hp: float) -> void:
	squash(0.32, Vector3.UP)
	if vfx == null:
		return
	@warning_ignore("unsafe_method_access")
	vfx.ball_glyph("death_averted", Vector3.UP * 1.9, 0.8, 1.8, 0.7)
	@warning_ignore("unsafe_method_access")
	vfx.ball_glyph("death_averted", Vector3.ZERO, 1.0, 7.0, 0.45, Vector3.UP, "ring")


# Draws only what the accepted blow says: its side and whether it was marked.
func _on_player_hit(blow: Dictionary) -> void:
	var row := EventKinds.juice("player_hit")
	var amount: float = blow["amount"]
	var source: String = blow["source"]
	var big: bool = blow["marked"]
	_log_push(hook_log, ["hit_scrape", "player_hit"])
	squash(float(row["squash"]), Vector3.ZERO)
	rumble("player_hit", clampf(0.5 + amount / (30.0 * ChallengeDials.blow_size()), 0.5, 1.0))
	var team := DamageNumbers.team_of_source(source)
	if number_sink.is_valid():
		number_sink.call("player", amount, player.shown_position() + Vector3.UP * 1.4, "kinetic", team, false)
	if vfx == null:
		return
	var from = blow["from"] if (blow["from"] as Vector3).is_finite() else null
	var ball: Vector3 = player.shown_position()
	var by = blow["by"]
	var level := LandingBook.hurt_of(ctx.run, blow)
	# Turned away whole, it leaves nothing on the ball. What the armour paid alone leaves no red.
	var paid: bool = level != DamageRule.Hurt.NONE or float(blow["armoured"]) > 0.0
	if paid and (blow["side"] as Vector3).is_finite() and vfx.hit_scrape(blow["side"] - ball, float(blow["hull"]), big, level) \
			and level != DamageRule.Hurt.NONE and is_instance_valid(by) and by.has_method("hold_strike_light"):
		by.hold_strike_light(HitScrape.seconds_of(level))
	if not big:
		return
	var side := Vector3.ZERO if from == null else Vector3(from.x - ball.x, 0.0, from.z - ball.z).normalized()
	_camera("kick", "player_hit", -side, float(row["big_kick"]))
	if not _reduced_motion:
		vfx.burst("debris", ball + side * 0.8 + player.planar_velocity() * 0.12, Palette.STEEL, int(row["big_shards"]))


func _on_shot(weapon_id: String, from: Vector3, to: Vector3) -> void:
	var row := EventKinds.juice("shot_fired")
	var feel: Dictionary = row["weapons"].get(weapon_id, {})
	var aim := (to - from)
	if aim.length() < 0.01:
		return
	aim = aim.normalized()
	var preset := punch_preset()
	var now := SimClock.msec()
	var profile: WeaponFeelProfile = WeaponFeelRegistry.profile_for(weapon_id)
	if profile != null and bool(profile.tactile_feedback_enabled):
		var host: Object = ctx
		var spawner: Variant = host.get("spawner") if host != null else null
		var last_s: Dictionary = spawner.last_shot if (spawner != null and "last_shot" in spawner) else {}
		var skind := String(last_s.get("kind", "plain"))
		var is_power: bool = skind in ["charged", "overcharge", "hot", "rail", "barrage", "beat_3", "audit_close", "phase_snap", "short_circuit", "snap_airburst"] \
			or bool(last_s.get("sixth_hot", false)) or bool(last_s.get("heat_seam", false))
		var cd_ms := mini(int(preset["shot_cooldown_ms"]), int(profile.feel_cooldown_ms))
		if now - _last_shot_feel_ms >= cd_ms:
			_last_shot_feel_ms = now
			var couple := _speed_boost_mult()
			var pmult := float(profile.cam_power_shot_mult) if is_power else 1.0
			var k_scale := float(preset["shot_kick"]) * couple * pmult * shake_scale
			var eye: Object = camera
			if eye != null and eye.has_method("recoil_kick_curve") and k_scale > 0.0:
				eye.call("recoil_kick_curve",
					float(profile.cam_back_m) * k_scale,
					float(profile.cam_up_m) * k_scale,
					float(profile.cam_side_m) * k_scale,
					float(profile.cam_pitch_deg) * k_scale,
					float(profile.cam_roll_deg) * k_scale,
					float(profile.cam_fov_deg) * k_scale,
					float(profile.cam_fov_s),
					float(profile.cam_spring_stiffness),
					float(profile.cam_spring_damping),
					bool(profile.cam_alternate_side))
			var recoil_amt := float(profile.ball_squash_recoil) * float(preset["shot_recoil"]) * (1.25 if is_power else 1.0)
			if not _reduced_motion and recoil_amt > absf(_squash):
				squash(recoil_amt, aim)
			var r_share := float(preset["shot_rumble"]) * clampf((float(profile.rumble_weak) + float(profile.rumble_strong)) / 0.28, 0.5, 1.8)
			rumble("shot_fired", clampf(r_share, 0.0, 1.0))
		if weapon_eject != null:
			weapon_eject.spawn_for_shot(profile, from, aim, is_power)
		return
	if now - _last_shot_feel_ms >= int(preset["shot_cooldown_ms"]):
		_last_shot_feel_ms = now
		var couple := _speed_boost_mult()
		var kick_amt := maxf(float(feel.get("kick", 0.0)), SHOT_MICRO_KICK) * float(preset["shot_kick"]) * couple
		var recoil_amt := maxf(float(feel.get("recoil", 0.0)), SHOT_MICRO_RECOIL) * float(preset["shot_recoil"])
		if not Thunder.on:
			_camera("kick", "shot_fired", -aim, kick_amt)
		if not _reduced_motion and recoil_amt > absf(_squash):
			squash(recoil_amt, aim)
		if not Thunder.on:
			rumble("shot_fired", float(preset["shot_rumble"]))
		elif SimClock.display_msec() >= _rumble_until:
			rumble("shot_fired", Thunder.GUN_TICK)
	if weapon_id == "sticky_charge" and audio != null:
		var throw: Dictionary = row["throw"]
		audio.play("shot_fired", float(throw["db"]), float(throw["pitch"]), "SFX", String(throw["sound"]))


# Wear skips the strike event so a patch cannot trigger another weapon proc.
func _on_trail_spark(at: Vector3) -> void:
	var finish: Dictionary = ImpactLook.FINISH.arc
	if vfx != null:
		vfx.contact_accent(at, 0.67, finish)
	if audio != null:
		audio.play("enemy_struck", -8.0, 1.0, "SFX", finish.sound)


func _on_stuck(at: Vector3) -> void:
	var stick: Dictionary = EventKinds.juice("shot_fired")["stick"]
	if audio != null:
		audio.play("shot_fired", -2.0, float(stick["pitch"]), "SFX", String(stick["sound"]))
	if vfx != null:
		vfx.play_fx("sticky_stuck", at, EventKinds.color("sticky_detonated"))


func _on_detonated(at: Vector3, crit: bool) -> void:
	var row := EventKinds.juice("sticky_detonated")
	var color := EventKinds.color("sticky_detonated")
	_blasts.append([at, crit])
	_queue_flush()
	if camera != null and not Thunder.on:
		request_shake(float(row["shake"]), 0.25, "sticky_detonated")
	if vfx != null:
		vfx.glyph("sticky_detonated", at + Vector3.UP * 0.8, 1.0, 4.0, 0.18, Vector3.ZERO, "flash")
		vfx.glyph("sticky_detonated", at + Vector3.UP * 0.2, 1.0, 9.0, 0.4, Vector3.UP, "ring")
		if vfx.has_method("burst"):
			vfx.burst("debris", at + Vector3.UP * 0.4, color, int(row["debris"]))
			vfx.burst("dust", at, EventKinds.color("landed"), int(row["dust"]))
	var away: Vector3 = player.shown_position() - at
	if away.length() < float(row["near_m"]):
		var dir := away.normalized() if away.length() > 0.1 else Vector3.UP
		if not Thunder.on:
			_camera("kick", "sticky_detonated", dir, float(row["near_kick"]))
		squash(0.3, dir)


func _on_rocket_jumped(_at: Vector3, _speed: float) -> void:
	var row := EventKinds.juice("rocket_jumped")
	_camera("kick", "rocket_jumped", Vector3.DOWN, float(row["kick"]))
	_camera("punch_fov", "rocket_jumped", Vector3.UP, float(row["punch_fov"]), 0.5)
	squash(-float(row["squash"]), Vector3.UP)


func _on_weight_lifted(_heft: float) -> void:
	squash(0.32, Vector3.UP)
	rumble("heft_class_changed")
	_log_push(hook_log, ["weight_lifted", "heft_class_changed"])


func _on_heft_class(heft_class: int, _heft: float) -> void:
	if heft_class > _heft_class:
		squash(0.32, Vector3.UP)
		rumble("heft_class_changed")
		_log_push(hook_log, ["class_up", "heft_class_changed"])
	_heft_class = heft_class


func shell_target() -> float:
	return 1.0 + SHELL_PER_CLASS * (_heft_class - 1)


static func _log_push(log_arr: Array, entry: Variant, cap := LOG_CAP) -> void:
	if log_arr.size() >= cap:
		log_arr.pop_front()
	log_arr.append(entry)


func _camera(hook: String, fact: String, direction: Vector3, amount: float, time := 0.3) -> void:
	_log_push(hook_log, [hook, fact])
	if camera == null:
		return
	match hook:
		"punch_fov":
			camera.punch_fov(amount, time)
		"kick":
			camera.kick(direction, amount)


func rumble(fact: String, share := 1.0) -> void:
	var row: Dictionary = RUMBLE.get(fact, {})
	if row.is_empty():
		return
	var scale := clampf(share, 0.0, 1.0) * rumble_scale
	var weak := float(row["weak"]) * scale
	var strong := float(row["strong"]) * scale
	var seconds := float(row["ms"]) / 1000.0
	var now := SimClock.display_msec()
	var running := now < _rumble_until
	if rumble_log.size() >= RUMBLE_LOG_CAP:
		rumble_log.pop_front()
	var in_play: bool = ctx == null or ctx.flow == null or ctx.flow.in_play()
	# A new pulse ends the one that runs. One of the light motor alone never ends one of the heavy motor, but for a danger.
	# Nor does it end that danger: the fuse is felt for as long as it burns.
	var cuts_heavy := running and fact != "heat_redline" and strong == 0.0 \
			and (_rumble_strong > RUMBLE_FLOOR or _rumble_fact == "heat_redline")
	if not in_play or cuts_heavy or maxf(weak, strong) < RUMBLE_FLOOR or (running and weak <= _rumble_weak and strong <= _rumble_strong):
		rumble_log.append([fact, weak, strong, seconds, false])
		return
	_rumble_weak = weak
	_rumble_strong = strong
	_rumble_until = now + int(row["ms"])
	_rumble_fact = fact
	rumble_log.append([fact, weak, strong, seconds, true])
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, weak, strong, seconds)


# What the pad does at this level, felt on the settings page.
func try_rumble() -> void:
	if rumble_scale <= 0.0:
		return
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, TRY_RUMBLE.x * rumble_scale, TRY_RUMBLE.y * rumble_scale, TRY_RUMBLE_S)


func rumbling() -> String:
	return _rumble_fact if SimClock.display_msec() < _rumble_until else ""


func _stop_rumble(fact: String) -> void:
	if _rumble_fact != fact or SimClock.display_msec() >= _rumble_until:
		return
	_rumble_until = 0
	_rumble_weak = 0.0
	_rumble_strong = 0.0
	_rumble_fact = ""
	for device in Input.get_connected_joypads():
		Input.stop_joy_vibration(device)


func _on_redline_blast(_at: Vector3, force: float) -> void:
	var preset := punch_preset()
	rumble("heat_blast")
	_camera("kick", "heat_blast", Vector3.DOWN, 0.42 * clampf(force / 20.0, 0.8, 1.4) * float(preset["bump_kick"]))
	impact_zoom("heat_blast")
	squash(0.32 * float(preset["move_squash"]), Vector3.UP)


func _wire_loop_rumble(events) -> void:
	var redline = player.get("redline")
	if redline != null:
		redline.skimmed.connect(func(_at: Vector3): rumble("heat_skim"))
		redline.redlined.connect(func():
			if redline.fuse_left() > 0.0:
				rumble("heat_redline"))
		redline.fuse_lit.connect(func(burning: bool):
			if burning:
				rumble("heat_redline")
			else:
				_stop_rumble("heat_redline"))
		redline.detonated.connect(_on_redline_blast)
		redline.cooked_off.connect(_on_redline_blast)
		redline.changed.connect(func(_value: float, band: int):
			if band < 3:
				_stop_rumble("heat_redline"))
	events.world_fact.connect(func(kind: String, _at: Vector3):
		if kind == "shot_called" or kind == "call_met":
			rumble(kind))


func impact_zoom(fact: String, scale := 1.0) -> float:
	var mult := float(punch_preset()["impact_zoom_mult"])
	var amount := clampf(float(IMPACT_ZOOM.get(fact, 0.0)) * clampf(scale, 0.0, 1.5) * mult, -IMPACT_ZOOM_CAP, IMPACT_ZOOM_CAP)
	if is_zero_approx(amount):
		return 0.0
	_camera("punch_fov", fact, Vector3.ZERO, amount, IMPACT_ZOOM_S)
	return amount


func effective_shake_cap() -> float:
	var cap := SHAKE_CAP
	if camera != null and camera.has_method("active_profiles"):
		var profiles = camera.get("PROFILES")
		if profiles is Dictionary:
			for row in camera.active_profiles():
				if profiles.has(row):
					cap = minf(cap, float(profiles[row].get("shake_cap", cap)))
	return cap


func request_shake(amount: float, time: float, _fact: String) -> void:
	if camera == null:
		return
	camera.shake(minf(amount, effective_shake_cap()), time)


func request_hit_stop(seconds: float, fact: String) -> void:
	var now := SimClock.msec()
	if not STRIKE_STOP_FACTS.has(fact):
		_log_push(hit_stop_log, [seconds, 0.0, fact, now])
		return
	var wanted := minf(seconds * 1000.0, SPINE_CAP_MS) * stop_scale
	_stops = _stops.filter(func(stop: Array): return now - int(stop[0]) < 1000)
	var spent := 0.0
	var recent := 0.0
	for stop in _stops:
		spent += float(stop[1])
		if now - int(stop[0]) < EventKinds.STOP_WINDOW_MS:
			recent += float(stop[1])
	var sent := minf(wanted, minf(EventKinds.STOP_BUDGET_MS - spent, EventKinds.STOP_WINDOW_BUDGET_MS - recent))
	var spaced := _stops.is_empty() or now - int(_stops.back()[0]) - float(_stops.back()[1]) >= EventKinds.STOP_GAP_MS
	var in_play: bool = ctx == null or ctx.flow == null or ctx.flow.in_play()
	if not in_play or not spaced or wanted < STOP_FLOOR_MS or sent < minf(wanted, STOP_TRIM_FLOOR_MS):
		_log_push(hit_stop_log, [seconds, 0.0, fact, now])
		return
	if not _only_wrecks():
		_stops.append([now, sent])
	_log_push(hit_stop_log, [seconds, sent / 1000.0, fact, now])
	_log_push(hook_log, ["hit_stop", fact])
	if hit_stop_sink.is_valid():
		hit_stop_sink.call(sent / 1000.0)
	if localized_stop_sink.is_valid() and not _pending_localized.is_empty():
		localized_stop_sink.call(
			sent / 1000.0,
			_pending_localized.get("targets", []),
			_pending_localized.get("dir", Vector3.ZERO),
			_pending_localized.get("at", Vector3.ZERO),
			bool(_pending_localized.get("shear", false))
		)


# A wreck is not held, so a blow that only left wrecks leaves the next machine its hold.
func _only_wrecks() -> bool:
	var targets: Array = _pending_localized.get("targets", [])
	return not targets.is_empty() and targets.all(func(body): return not is_instance_valid(body) or (body.has_method("is_dead") and body.is_dead()))


func reset_stops() -> void:
	_stops.clear()


func _on_mounted(_at: Vector3, banked_speed: float) -> void:
	_plant_t = 0.0
	_camera("punch_fov", "mounted", Vector3.ZERO, -3.0, 0.2)
	squash(0.25 + minf(banked_speed / 60.0, 0.15), player.kit.mount_normal)


func _pylon() -> Dictionary:
	if not _pylon_parts.is_empty():
		return _pylon_parts
	var pylon: Node3D = player.pylon_node()
	if pylon == null:
		return {}
	for child in pylon.get_children():
		if child is MeshInstance3D and child.mesh is CylinderMesh:
			var part := "post" if (child.mesh as CylinderMesh).height > 0.5 else "plate"
			_pylon_parts[part] = {"node": child, "rest": child.transform, "height": (child.mesh as CylinderMesh).height}
	return _pylon_parts


func _animate_pylon(delta: float) -> void:
	var parts := _pylon()
	if parts.is_empty():
		return
	var pylon: Node3D = player.pylon_node()
	if pylon.visible:
		_pylon_transform = pylon.global_transform
	for ghost in _ghosts.duplicate():
		ghost["t"] += delta / 0.16
		var node: Node3D = ghost["node"]
		if ghost["t"] >= 1.0:
			node.queue_free()
			_ghosts.erase(ghost)
			continue
		var s := 1.0 - ease(ghost["t"], 0.4)
		node.scale = Vector3(1.0, maxf(0.01, s), 1.0)
	if _plant_t < 0.0:
		return
	_plant_t += delta
	var t := clampf(_plant_t / 0.16, 0.0, 1.0)
	var drive := 1.0 + 0.12 * sin(t * PI) if t > 0.45 else lerpf(0.15, 1.12, t / 0.45)
	if parts.has("post"):
		var post: Dictionary = parts["post"]
		var node: MeshInstance3D = post["node"]
		var rest: Transform3D = post["rest"]
		node.transform = Transform3D(rest.basis.scaled(Vector3(1.0, drive, 1.0)), Vector3(rest.origin.x, post["height"] * 0.5 * drive, rest.origin.z))
	if parts.has("plate"):
		var plate: Dictionary = parts["plate"]
		var flare := lerpf(1.7, 1.0, ease(t, 0.3))
		(plate["node"] as MeshInstance3D).transform = Transform3D(plate["rest"].basis.scaled(Vector3(flare, 1.0, flare)), plate["rest"].origin)
	if t >= 1.0:
		_plant_t = -1.0
		_restore_pylon()


func _restore_pylon() -> void:
	for part in _pylon_parts.values():
		(part["node"] as Node3D).transform = part["rest"]


func _eject_ghost() -> void:
	var parts := _pylon()
	_plant_t = -1.0
	_restore_pylon()
	if not parts.has("post") or ctx.root == null:
		return
	var source: MeshInstance3D = parts["post"]["node"]
	var holder := Node3D.new()
	holder.name = "PylonEject"
	ctx.root.add_child(holder)
	holder.global_transform = _pylon_transform
	var ghost := MeshInstance3D.new()
	ghost.mesh = source.mesh
	ghost.material_override = source.material_override
	ghost.transform = parts["post"]["rest"]
	holder.add_child(ghost)
	_ghosts.append({"node": holder, "t": 0.0})
