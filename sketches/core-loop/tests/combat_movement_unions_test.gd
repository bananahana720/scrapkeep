extends SceneTree

# guards: src/combat/threat_zone.gd is_hostile
# guards: src/combat/weapon_driver.gd snapshot
# guards: src/combat/bolts.gd fire
# guards: src/combat/bolts.gd split_children
# guards: src/movement/augment_kit.gd enter_slamming
# guards: src/movement/physics_tuning.gd sync_key

# Verifies typed combat and movement union invariants: ThreatZone sharing across
# Telegraph and Hazard, WeaponDriver typed WeaponSnapshot parity, BoltRecord
# child-inheritance and shader resources, AugmentKit MotionMode/LineState mutual
# exclusivity, and PhysicsTuning cache synchronization on Tuning.

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const WeaponSnapshot := preload("res://src/combat/triggers/weapon_snapshot.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const AugmentKit := preload("res://src/movement/augment_kit.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Intent := preload("res://src/movement/intent.gd")

const BOLT_LINE_SHADER := preload("res://assets/shaders/bolt_line.gdshader")
const BOLT_LIGHT_SHADER := preload("res://assets/shaders/bolt_light.gdshader")
const BOLT_TICK_SHADER := preload("res://assets/shaders/bolt_tick.gdshader")


class FlatGround:
	func height(_x: float, _z: float) -> float:
		return 0.0


class DummyTarget extends Node3D:
	var radius: float = 0.8
	var half_height: float = 1.0

	func is_dead() -> bool:
		return false

	func weak_points() -> Array:
		return []


var _t: T = T.new("combat_movement_unions_test")
var _arena: Node3D


func _initialize() -> void:
	if _t.refused:
		return
	_arena = Node3D.new()
	root.add_child(_arena)


func _process(_delta: float) -> bool:
	if _t.refused:
		return true
	_check_threat_zone()
	_check_weapon_snapshot()
	_check_bolt_records_and_shaders()
	_check_bolt_dict_contract()
	_check_motion_and_line_unions()
	_check_physics_tuning_sync()
	_arena.free()
	quit(_t.verdict())
	return true


@warning_ignore_start("return_value_discarded")
func _check_threat_zone() -> void:
	var ground := FlatGround.new()
	var want_kind: String = Threat.kind(Threat.Type.INSTANT)

	var tel: Telegraph = Telegraph.ring(_arena, ground, Threat.Type.INSTANT, Vector3.ZERO, 4.0, 0.5, Palette.HAZARD)
	var tel_live := [false]
	tel.went_live.connect(func() -> void: tel_live[0] = true)
	_t.check("Telegraph inherits ThreatZone", tel is ThreatZone)
	_t.check("hostile Telegraph reports hostile ThreatZone", tel.is_hostile() and tel.threat_kind() == want_kind)
	tel.step(0.6)
	_t.check("Telegraph emits shared went_live signal on expiry", tel_live[0])

	var haz := Hazard.new()
	haz.ground = func(_p: Vector3) -> float: return 0.0
	haz.commit_annulus("union_annulus", Threat.Type.INSTANT, Vector3(12.0, 0.0, 0.0), Vector2(2.0, 5.0), 1.5, 0.5, 1.0)
	_arena.add_child(haz)
	var haz_live := [false]
	haz.went_live.connect(func() -> void: haz_live[0] = true)
	_t.check("Hazard inherits ThreatZone", haz is ThreatZone)
	_t.check("hostile Hazard reports hostile ThreatZone", haz.is_hostile() and haz.threat_kind() == want_kind)
	haz.step(haz.warn_seconds + 0.1)
	_t.check("Hazard emits shared went_live signal on expiry", haz_live[0])


func _check_weapon_snapshot() -> void:
	var driver := WeaponDriver.new()
	var pat := Pattern.new()
	pat.trigger = Pattern.TRIGGER_PRESS
	pat.mag = 6
	pat.floor_s = 0.12
	pat.reload_s = 0.8
	driver.reset(pat)
	driver.recover_s = 0.25
	_t.near("recover_s public property stores clamped recovery time", driver.recover_s, 0.25, 0.001)
	var snap: WeaponSnapshot = driver.snapshot()
	var as_dict: Dictionary = driver.state_snapshot()
	_t.eq("typed WeaponSnapshot matches state_snapshot() dictionary", snap.to_dict(), as_dict)
	_t.eq("press pattern selects press trigger controller", snap.trigger, Pattern.TRIGGER_PRESS)
	_t.eq("press trigger initializes full cylinder", [snap.mag, snap.chamber], [6, 6])

	driver.recover_s = 0.0
	var intent := Intent.new()
	intent.fire_pressed = true
	intent.fire_held = true
	var shots: Array = driver.step(0.05, intent, Weapons.RAPID_LASER, pat, 0.0)
	_t.eq("press trigger fires one shot on initial press", shots.size(), 1)
	var after: WeaponSnapshot = driver.snapshot()
	_t.eq("shot decrements cylinder chamber and increments fire_seq", [after.chamber, after.fire_seq], [5, 1])

	var tap := Pattern.new()
	tap.trigger = Pattern.TRIGGER_TAP_CHARGE
	tap.charge_s = 0.6
	driver.reset(tap)
	driver.charge_level = 0.5
	_t.near("charge_level public property updates tap-charge controller", driver.charge_level, 0.5, 0.001)


func _check_bolt_records_and_shaders() -> void:
	_t.check("extracted bolt shaders load as Shader resources",
		BOLT_LINE_SHADER is Shader and BOLT_LIGHT_SHADER is Shader and BOLT_TICK_SHADER is Shader)

	var parent_rec: Bolts.BoltRecord = Bolts.BoltRecord.from_dict({
		"origin": Vector3(1.0, 2.0, 3.0),
		"dir": Vector3.FORWARD,
		"speed": 48.0,
		"max_dist": 30.0,
		"damage": 14.0,
		"weapon_id": Weapons.RAPID_LASER,
		"bits": ShotBits.union(ShotBits.bit("pierce"), ShotBits.bit("bounce")),
		"pierce": 2,
		"chain_jumps": 1,
		"travelled": 9.5,
		"bounces": 2,
		"acts": 3,
	})
	var child_rec: Bolts.BoltRecord = parent_rec.spawn_child({"dir": Vector3.RIGHT, "damage": 7.0})
	_t.eq("BoltRecord.spawn_child inherits combat stats and applies overrides",
		[child_rec.weapon_id, child_rec.pierce, child_rec.chain_jumps, child_rec.damage, child_rec.dir],
		[Weapons.RAPID_LASER, 2, 1, 7.0, Vector3.RIGHT])
	_t.eq("BoltRecord.spawn_child resets per-flight runtime counters",
		[child_rec.travelled, child_rec.bounces, child_rec.acts],
		[0.0, 0, 0])
	_t.eq("BoltRecord.spawn_child preserves ShotBits flags", child_rec.bits, parent_rec.bits)

	var pinch_rec: Bolts.BoltRecord = Bolts.BoltRecord.from_dict({
		"origin": Vector3.ZERO,
		"dir": Vector3.FORWARD,
		"speed": 40.0,
		"max_dist": 25.0,
		"shape_mode": "pinch",
		"pinch_side": 1.0,
		"pinch_offset_m": 1.2,
	})
	_t.check("pinch shape selects PinchFlight union variant", pinch_rec.flight is Bolts.PinchFlight)


func _check_bolt_dict_contract() -> void:
	var split_bit: int = ShotBits.bit("split")
	var parent: Dictionary = {
		"origin": Vector3.ZERO,
		"dir": Vector3.FORWARD,
		"speed": 40.0,
		"max_dist": 30.0,
		"damage": 10.0,
		"kind": Weapons.strike_kind(Weapons.RAPID_LASER),
		"weapon_id": Weapons.RAPID_LASER,
		"radius": 0.4,
		"knock": 0.0,
		"chain_jumps": 0,
		"chain_range": 0.0,
		"chain_falloff": 0.0,
		"color": Color.WHITE,
		"source": "weapon",
		"bits": split_bit,
	}
	var kids: Array = Bolts.split_children(parent, Vector3.FORWARD * 4.0, 1, 4.0)
	_t.eq("split_children emits two child dictionaries", kids.size(), 2)
	var first_kid: Dictionary = kids[0]
	_t.check("split child retains chain_jumps, chain_range, chain_falloff, and kind keys when zero",
		first_kid.has("chain_jumps") and int(first_kid["chain_jumps"]) == 0
		and first_kid.has("chain_range") and is_equal_approx(float(first_kid["chain_range"]), 0.0)
		and first_kid.has("chain_falloff") and is_equal_approx(float(first_kid["chain_falloff"]), 0.0)
		and first_kid.has("kind") and String(first_kid["kind"]) == Weapons.strike_kind(Weapons.RAPID_LASER))

	var unit_chain_parent: Dictionary = parent.duplicate()
	unit_chain_parent["chain_jumps"] = 1
	unit_chain_parent["chain_range"] = 9.0
	unit_chain_parent["chain_falloff"] = 1.0
	var chain_kids: Array = Bolts.split_children(unit_chain_parent, Vector3.FORWARD * 4.0, 1, 4.0)
	var chain_kid: Dictionary = chain_kids[0]
	_t.check("split child retains chain_falloff == 1.0 for chaining bolts",
		chain_kid.has("chain_jumps") and int(chain_kid["chain_jumps"]) == 1
		and chain_kid.has("chain_range") and is_equal_approx(float(chain_kid["chain_range"]), 9.0)
		and chain_kid.has("chain_falloff") and is_equal_approx(float(chain_kid["chain_falloff"]), 1.0))

	var pool := Bolts.new()
	_arena.add_child(pool)
	pool.setup()
	var target := DummyTarget.new()
	_arena.add_child(target)
	target.global_position = Vector3.FORWARD * 4.0
	var side_dir: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(Bolts.SPLIT_ANGLE_DEG))
	var child_target := DummyTarget.new()
	_arena.add_child(child_target)
	child_target.global_position = target.global_position + side_dir * 4.0

	var seen_hits: Array = []
	pool.on_hit = func(bolt: Dictionary, enemy: Node3D, _point: Vector3, _part: String) -> void:
		seen_hits.append([
			enemy == child_target,
			int(bolt["chain_jumps"]),
			float(bolt["chain_range"]),
			float(bolt["chain_falloff"]),
			String(bolt["kind"]),
			bolt["color"] == Color.WHITE,
		])
	pool.fire(parent)
	var space: PhysicsDirectSpaceState3D = _arena.get_world_3d().direct_space_state
	for _tick in 40:
		if pool.live() < 1:
			break
		pool.step(1.0 / 60.0, space, [target, child_target])
	_t.check("split child hits on_hit with direct chain_jumps, chain_range, chain_falloff, and kind keys",
		seen_hits.size() == 2 and seen_hits[1] == [true, 0, 0.0, 0.0, Weapons.strike_kind(Weapons.RAPID_LASER), true],
		str(seen_hits))

	pool.clear()
	var pierce_bolt: Dictionary = parent.duplicate()
	pierce_bolt["bits"] = 0
	pierce_bolt["pierce"] = 1
	var synced_wide := [0.0]
	pool.on_hit = func(bolt: Dictionary, _enemy: Node3D, _point: Vector3, _part: String) -> void:
		bolt["width_scale"] = 1.75
	pool.on_flight = func(bolt: Dictionary, _from: Vector3, _to: Vector3) -> void:
		synced_wide[0] = float(bolt.get("width_scale", 0.0))
	pool.fire(pierce_bolt)
	for _tick in 12:
		if pool.live() < 1:
			break
		pool.step(1.0 / 60.0, space, [target])
	_t.near("on_hit callback mutation to width_scale syncs back into BoltRecord", float(synced_wide[0]), 1.75, 0.001)

	var raw_rec := Bolts.BoltRecord.new()
	var raw_dict: Dictionary = raw_rec.as_dict()
	_t.check("default BoltRecord.as_dict exposes chain_jumps, chain_range, chain_falloff, and kind",
		raw_dict.has("chain_jumps") and raw_dict.has("chain_range") and raw_dict.has("chain_falloff") and raw_dict.has("kind"))

	pool.free()
	target.free()
	child_target.free()


func _check_motion_and_line_unions() -> void:
	var kit := AugmentKit.new()
	_t.check("AugmentKit starts in Rolling motion and Idle line states",
		kit.motion is MotionMode.Rolling and kit.line is LineState.Idle and not kit.is_holding())

	kit.enter_gliding()
	_t.check("enter_gliding activates Gliding exclusively",
		kit.motion is MotionMode.Gliding and kit.gliding and not kit.slamming and not kit.mounted)

	kit.enter_slamming(12.0, Vector3(0.0, -12.0, 0.0))
	_t.check("enter_slamming replaces Gliding with Slamming",
		kit.motion is MotionMode.Slamming and kit.slamming and not kit.gliding and is_equal_approx(kit.slam_fall, 12.0))

	kit.enter_planted(0.25, Vector3(2.0, 0.0, 0.0), Vector3.UP, Vector3(4.0, 0.0, 0.0))
	_t.check("enter_planted enters holding Planted state",
		kit.motion is MotionMode.Planted and kit.is_holding() and not kit.slamming and is_equal_approx(kit.plant_time, 0.25))

	kit.enter_mounted(Vector3(0.0, 3.0, 0.0), Vector3(0.0, 3.0, -1.0), Vector3.BACK, 18.0, true, Vector2.ZERO, Vector3.ZERO)
	_t.check("enter_mounted enters holding Mounted state exclusively",
		kit.motion is MotionMode.Mounted and kit.mounted and kit.is_holding() and is_equal_approx(kit.plant_time, 0.0))

	kit.enter_rolling()
	_t.check("enter_rolling returns to non-holding Rolling state",
		kit.motion is MotionMode.Rolling and not kit.mounted and not kit.is_holding())

	kit.attach_world(Vector3(0.0, 4.0, -8.0), Vector3.BACK, 8.0)
	_t.check("attach_world enters LatchedWorld with wire_id latched_world",
		kit.line is LineState.LatchedWorld and kit.hooked and not kit.on_body and kit.line.state_id() == "latched_world")

	var target := Node3D.new()
	kit.attach_body(target, Vector3(0.0, 2.0, -6.0), Vector3.ZERO, Vector3.BACK, 6.0)
	_t.check("attach_body enters LatchedBody with target node",
		kit.line is LineState.LatchedBody and kit.hooked and kit.on_body and kit.line.target_node() == target)

	kit.commit_line_smash(1.2, 26.0)
	_t.check("commit_line_smash upgrades LatchedBody to SmashCommitted",
		kit.line is LineState.SmashCommitted and kit.line.state_id() == "smash_committed" and is_equal_approx(kit.smash_floor, 26.0))

	kit.drop_line("let_go")
	_t.check("drop_line resets line to Idle",
		kit.line is LineState.Idle and not kit.hooked and not kit.on_body)
	target.free()


func _check_physics_tuning_sync() -> void:
	var tuning := Tuning.new()
	_t.check("Tuning removes dead legacy_spin_probe flag", not Tuning.FLAGS.has("legacy_spin_probe"))
	_t.check("Tuning exposes typed PhysicsTuning cache", tuning.physics is PhysicsTuning)

	for spec: Dictionary in Tuning.SPECS:
		var key: String = String(spec["key"])
		var cached: Variant = tuning.physics.lookup(key)
		if cached != null:
			_t.near("default PhysicsTuning.%s matches Tuning.f()" % key, float(cached), tuning.f(key), 0.0001)

	tuning.set_value("gravity", 31.5)
	_t.near("set_value syncs PhysicsTuning.gravity", tuning.physics.gravity, 31.5, 0.0001)

	tuning.set_mod("drive_accel", 1.25)
	_t.near("set_mod syncs PhysicsTuning.drive_accel", tuning.physics.drive_accel, tuning.f("drive_accel"), 0.0001)

	tuning.clear_mods()
	_t.near("clear_mods restores PhysicsTuning.drive_accel", tuning.physics.drive_accel, tuning.f("drive_accel"), 0.0001)

	tuning.reset()
	_t.near("reset restores PhysicsTuning.gravity", tuning.physics.gravity, 26.0, 0.0001)
@warning_ignore_restore("return_value_discarded")
