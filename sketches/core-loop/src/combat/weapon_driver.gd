extends RefCounted

const Pattern := preload("res://src/combat/pattern.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const TriggerController := preload("res://src/combat/triggers/trigger_controller.gd")
const WeaponSnapshot := preload("res://src/combat/triggers/weapon_snapshot.gd")
const HoldAutoTrigger := preload("res://src/combat/triggers/hold_auto_trigger.gd")
const PressTrigger := preload("res://src/combat/triggers/press_trigger.gd")
const TapChargeTrigger := preload("res://src/combat/triggers/tap_charge_trigger.gd")
const LobSnapTrigger := preload("res://src/combat/triggers/lob_snap_trigger.gd")
const BeatsTrigger := preload("res://src/combat/triggers/beats_trigger.gd")
const StampTrigger := preload("res://src/combat/triggers/stamp_trigger.gd")
const LockTrigger := preload("res://src/combat/triggers/lock_trigger.gd")

const BUFFER_S := TriggerController.BUFFER_S
const EPS := TriggerController.EPS

const WINDOW_IDLE := TriggerController.WINDOW_IDLE
const WINDOW_WAITING := TriggerController.WINDOW_WAITING
const WINDOW_OPEN := TriggerController.WINDOW_OPEN
const WINDOW_SPENT := TriggerController.WINDOW_SPENT
const WINDOW_HIT := TriggerController.WINDOW_HIT

const INTERRUPT_ATTEMPT := TriggerController.INTERRUPT_ATTEMPT
const INTERRUPT_ULTIMATE := TriggerController.INTERRUPT_ULTIMATE
const INTERRUPT_MOUNT := TriggerController.INTERRUPT_MOUNT
const INTERRUPT_SWAP := TriggerController.INTERRUPT_SWAP

const SHOT_PLAIN := TriggerController.SHOT_PLAIN
const SHOT_PRESS := TriggerController.SHOT_PRESS
const SHOT_HOT := TriggerController.SHOT_HOT
const SHOT_FAN := TriggerController.SHOT_FAN
const SHOT_SPARK := TriggerController.SHOT_SPARK
const SHOT_CHARGED := TriggerController.SHOT_CHARGED
const SHOT_OVERCHARGE := TriggerController.SHOT_OVERCHARGE
const SHOT_MISFIRE := TriggerController.SHOT_MISFIRE
const SHOT_THROW := TriggerController.SHOT_THROW
const SHOT_SNAP := TriggerController.SHOT_SNAP
const SHOT_SNAP_AIRBURST := TriggerController.SHOT_SNAP_AIRBURST
const SHOT_BEAT_1 := TriggerController.SHOT_BEAT_1
const SHOT_BEAT_2 := TriggerController.SHOT_BEAT_2
const SHOT_BEAT_3 := TriggerController.SHOT_BEAT_3
const SHOT_STAMP := TriggerController.SHOT_STAMP
const SHOT_AUDIT_CLOSE := TriggerController.SHOT_AUDIT_CLOSE
const SHOT_PULSE := TriggerController.SHOT_PULSE
const SHOT_RAIL := TriggerController.SHOT_RAIL
const SHOT_BARRAGE := TriggerController.SHOT_BARRAGE
const SHOT_PHASE_SNAP := TriggerController.SHOT_PHASE_SNAP
const SHOT_SHORT_CIRCUIT := TriggerController.SHOT_SHORT_CIRCUIT

var _state: TriggerController.DriverState = TriggerController.DriverState.new()
var _controller: TriggerController = HoldAutoTrigger.new()

var recover_s: float:
	get:
		return _state.recover_s
	set(value):
		_state.recover_s = maxf(value, 0.0)

var charge_level: float:
	get:
		return charge_fraction()
	set(value):
		var tap := _controller as TapChargeTrigger
		if tap != null:
			tap.set_held_charge(value)


static func _make_controller(trigger: String) -> TriggerController:
	match trigger:
		Pattern.TRIGGER_PRESS:
			return PressTrigger.new()
		Pattern.TRIGGER_TAP_CHARGE:
			return TapChargeTrigger.new()
		Pattern.TRIGGER_LOB_SNAP:
			return LobSnapTrigger.new()
		Pattern.TRIGGER_BEATS:
			return BeatsTrigger.new()
		Pattern.TRIGGER_STAMP:
			return StampTrigger.new()
		Pattern.TRIGGER_LOCK:
			return LockTrigger.new()
		_:
			return HoldAutoTrigger.new()


func set_feel_profile(profile: WeaponFeelProfile) -> void:
	if _state.feel_profile == profile:
		return
	var prev_mech: String = _state.active_mech()
	_state.feel_profile = profile
	if _state.active_mech() != prev_mech:
		_state.reset_mech()
		_controller.reset_mech_state()


func step(delta: float, intent: Object, weapon: String, pattern: Resource, rate_hz: float,
		context: Dictionary = {}) -> Array:
	var pat: Pattern = pattern as Pattern
	var trigger: String = String(pat.trigger) if pat != null else Pattern.DEFAULT_TRIGGER
	if _state.weapon != weapon or _controller.trigger_id() != trigger:
		_switch_weapon(weapon, pat, trigger)
	elif pat != null:
		_controller.sync_pattern(pat, false)
	var was_held: bool = _state.press_held
	var held: bool = bool(intent.get("fire_held")) if intent != null else false
	var pressed: bool = bool(intent.get("fire_pressed")) if intent != null else false
	if bool(context.get("silent", false)):
		held = false
		pressed = false
	var released: bool = (bool(intent.get("fire_released")) if intent != null else false) or (was_held and not held)
	_state.press_held = held
	_state.buffer_latched = false
	var shots: Array = _controller.step(_state, delta, weapon, pat, rate_hz, pressed, held, released, context)
	if _state.buffered and not _state.buffer_latched:
		_state.buffer_s -= delta
		if _state.buffer_s <= EPS:
			_state.clear_buffer()
	if not shots.is_empty():
		_state.fire_seq += 1
		var first_shot: Dictionary = shots[0] as Dictionary
		_state.last_shot_kind = String(first_shot.get("kind", SHOT_PLAIN))
	return shots


func sync_pattern(weapon: String, pattern: Resource) -> void:
	var pat: Pattern = pattern as Pattern
	if pat == null or (_state.weapon != "" and _state.weapon != weapon):
		return
	var trigger: String = String(pat.trigger)
	if _state.weapon != weapon or _controller.trigger_id() != trigger:
		_switch_weapon(weapon, pat, trigger)
		return
	_controller.sync_pattern(pat, false)


func top_up_cylinder() -> bool:
	var press := _controller as PressTrigger
	return press.top_up_cylinder(_state) if press != null else false


func hot_reload_cylinder(weapon: String, pattern: Resource) -> int:
	var press := _controller as PressTrigger
	if pattern != null and (_state.weapon != weapon or press == null or press.mag <= 0):
		var _ignored: Array = step(0.0, null, weapon, pattern, 0.0)
		press = _controller as PressTrigger
	return press.hot_reload_cylinder(_state) if press != null else 0


func commit_recovery(seconds: float) -> void:
	_state.cooldown = maxf(_state.cooldown, 0.0) + maxf(seconds, 0.0)


func commit_stamp(paid: bool, rate_mult: float = 1.0) -> void:
	var stamp := _controller as StampTrigger
	if stamp != null:
		stamp.commit_stamp(_state, paid, rate_mult)


func commit_lob_throw(rate_mult: float = 1.0, primer_hot: bool = false, airborne_throw: bool = false) -> int:
	var lob := _controller as LobSnapTrigger
	return lob.commit_lob_throw(_state, rate_mult, primer_hot, airborne_throw) if lob != null else 0


func consume_snap_window(token: int) -> bool:
	var lob := _controller as LobSnapTrigger
	return lob.consume_snap_window(token) if lob != null else false


func notify_lob_charge_gone(token: int) -> void:
	var lob := _controller as LobSnapTrigger
	if lob != null:
		lob.notify_lob_charge_gone(token)


func consume_buffer() -> void:
	_state.clear_buffer()


func set_lob_charging(active: bool) -> void:
	var lob := _controller as LobSnapTrigger
	if lob != null:
		lob.set_lob_charging(_state, active)


func arm_instant_max_charge(duration_s: float = Weapons.VAULT_INSTANT_CHARGE_S) -> void:
	var tap := _controller as TapChargeTrigger
	if tap != null:
		tap.arm_instant_max_charge(duration_s)


func reset(pattern: Resource = null) -> void:
	var pat: Pattern = pattern as Pattern
	if pat != null:
		var trigger: String = String(pat.trigger)
		if _controller.trigger_id() != trigger:
			_controller = _make_controller(trigger)
	_state.reset_all()
	_controller.reset()
	if pat != null:
		_controller.sync_pattern(pat, true)


func interrupt(reason: String) -> void:
	match reason:
		INTERRUPT_ATTEMPT, INTERRUPT_SWAP:
			reset()
		INTERRUPT_ULTIMATE:
			_state.hold_s = 0.0
			_state.clear_buffer()
			_state.clear_rhythm()
			_controller.interrupt(reason)
		INTERRUPT_MOUNT:
			_state.hold_s = 0.0
			_state.clear_buffer()
			_controller.interrupt(reason)


func is_reloading() -> bool:
	return _controller.is_reloading()


func charge_fraction() -> float:
	return _controller.charge_fraction()


func snapshot() -> WeaponSnapshot:
	var snap := WeaponSnapshot.new()
	var profile: WeaponFeelProfile = _state.feel_profile
	var mech: String = _state.active_mech()
	snap.weapon = _state.weapon
	snap.trigger = _controller.trigger_id()
	snap.ready = _state.cooldown <= 0.0 and _state.recover_s <= 0.0 and not _state.fault.active and _controller.is_ready()
	snap.cooldown = maxf(_state.cooldown, 0.0)
	snap.recover = maxf(_state.recover_s, 0.0)
	snap.held = _state.press_held
	snap.hold = _state.hold_s
	snap.buffered = _state.buffered
	snap.window = _controller.window_state
	snap.window_open = snap.window == WINDOW_OPEN
	snap.window_spent = snap.window == WINDOW_SPENT
	snap.window_t = _controller.window_t
	snap.window_range = _controller.window_s
	snap.fire_seq = _state.fire_seq
	snap.last_shot_kind = _state.last_shot_kind
	snap.mechanical_mode = mech != WeaponFeelProfile.MECHANIC_LEGACY
	snap.mechanic_kind = mech
	snap.heat = _state.heat
	snap.heat_zone = _state.heat_zone()
	snap.heat_seam_range = profile.heat_seam_range if profile != null else Vector2.ZERO
	snap.fault_active = _state.fault.active
	snap.fault_kind = _state.fault.kind
	snap.fault_frac = _state.fault.frac()
	snap.vent_state = _state.fault.vent_state
	snap.vent_t = _state.fault.t
	snap.vent_s = _state.fault.duration_s
	snap.vent_range = _state.fault.vent_range
	snap.rhythm_state = _state.rhythm_state
	snap.rhythm_frac = clampf(_state.rhythm_t / _state.rhythm_s, 0.0, 1.0) if _state.rhythm_s > 0.0 else 0.0
	snap.rhythm_t = _state.rhythm_t
	snap.rhythm_s = _state.rhythm_s
	snap.rhythm_range = _state.rhythm_range
	snap.phase_gap = _state.phase_gap()
	snap.combo_max = int(profile.finisher_combo_count) if profile != null else 0
	snap.mech_event_seq = _state.mech_event_seq
	snap.mech_event_kind = _state.mech_event_kind
	snap.mech_intensity = _state.mech_intensity
	_controller.fill_snapshot(_state, snap)
	return snap


func state_snapshot() -> Dictionary:
	return snapshot().to_dict()


func cooldown_s() -> float:
	return _state.cooldown


func set_cooldown_s(seconds: float) -> void:
	_state.cooldown = seconds


static func charge_rate_for_tier(tier: int) -> float:
	if tier >= SpeedTier.BLAZING:
		return Weapons.CHARGE_BLAZING_RATE
	if tier >= SpeedTier.FAST:
		return Weapons.CHARGE_FAST_RATE
	return 1.0


static func base_dps(pattern: Resource) -> float:
	var pat: Pattern = pattern as Pattern
	if pat == null:
		return 0.0
	var dmg: float = float(pat.damage)
	match String(pat.trigger):
		Pattern.TRIGGER_PRESS:
			var mag: int = int(pat.mag)
			var floor_s: float = float(pat.floor_s)
			var reload_s: float = float(pat.reload_s)
			if mag > 0 and floor_s > 0.0:
				var cycle: float = float(maxi(mag - 1, 0)) * floor_s + maxf(reload_s, 0.0)
				return (float(mag) * dmg / cycle) if cycle > 0.0 else 0.0
			return (dmg / floor_s) if floor_s > 0.0 else dmg * float(pat.rate)
		Pattern.TRIGGER_TAP_CHARGE:
			var floor_s: float = float(pat.floor_s)
			var sparks: float = float(maxi(int(pat.spark_count), 1))
			return (dmg * sparks / floor_s) if floor_s > 0.0 else dmg * sparks * float(pat.rate)
		Pattern.TRIGGER_LOB_SNAP:
			var floor_s: float = float(pat.floor_s)
			var charges: float = float(maxi(int(pat.count), 1))
			return (dmg * charges / floor_s) if floor_s > 0.0 else dmg * charges * float(pat.rate)
		Pattern.TRIGGER_BEATS:
			var floors: Array = pat.beat_floors_s
			var mults: Array = pat.beat_mults
			var f1: float = float(floors[0]) if floors.size() >= 1 else float(pat.floor_s)
			var f2: float = float(floors[1]) if floors.size() >= 2 else f1
			var m1: float = float(mults[0]) if mults.size() >= 1 else 1.0
			var m2: float = float(mults[1]) if mults.size() >= 2 else m1
			var cycle: float = f1 + f2
			return (dmg * (m1 + m2) / cycle) if cycle > 0.0 else dmg * float(pat.rate)
		Pattern.TRIGGER_STAMP:
			var cost: float = maxf(float(pat.cast_cost), Pattern.MIN_CAST_COST)
			return (dmg / (Weapons.PRESSURE_ROLL_S * cost)) if Weapons.PRESSURE_ROLL_S > 0.0 else 0.0
		Pattern.TRIGGER_LOCK:
			var rec_s: float = float(pat.recover_s)
			return (dmg / rec_s) if rec_s > 0.0 else dmg * float(pat.rate)
		_:
			return dmg * float(pat.rate)


func _switch_weapon(weapon: String, pat: Pattern, trigger: String) -> void:
	var prev_trigger: String = _controller.trigger_id()
	var trigger_changed: bool = prev_trigger != trigger
	var stay_hold_auto: bool = prev_trigger == Pattern.TRIGGER_HOLD_AUTO and trigger == Pattern.TRIGGER_HOLD_AUTO
	var prev_weapon: String = _state.weapon
	_state.weapon = weapon
	if trigger_changed:
		_controller = _make_controller(trigger)
	if not stay_hold_auto and (prev_weapon != "" or trigger_changed):
		var mount_swap: bool = not trigger_changed and ((prev_weapon == Weapons.ARC_CASTER and weapon == Weapons.PYLON_TURRET)
			or (prev_weapon == Weapons.PYLON_TURRET and weapon == Weapons.ARC_CASTER))
		var keep_cooldown: float = _state.cooldown if (not trigger_changed and (prev_weapon == "" or mount_swap)) else 0.0
		var keep_recover: float = _state.recover_s if mount_swap else 0.0
		reset(pat)
		_state.cooldown = keep_cooldown
		_state.recover_s = keep_recover
	elif pat != null:
		_controller.sync_pattern(pat, true)
