class_name PinballChainTracker
extends RefCounted

## Tracks multi-toy enemy pinball combos, enemy-to-enemy bowling pin collisions,
## and high-speed wall-slam rebounds deterministically across 60 / 90 / 120 Hz.

const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Contact := preload("res://src/movement/contact.gd")

const CHAIN_HOLD_S := 2.4
const COMBO_HOLD_S := 3.2
const PIN_DEDUP_S := 3.0
const PIN_EXTRA_REACH_M := 0.40
const PIN_FORWARD_DOT := 0.45
const WALL_REBOUND_MIN_MPS := 11.0
const WALL_REBOUND_KEEP := 0.78

var active_combo: int = 0
var best_combo: int = 0
var combo_timer_s: float = 0.0
var total_toy_hits: int = 0
var total_pins: int = 0
var total_wall_slams: int = 0
var total_kills: int = 0

var _clock_s: float = 0.0
var _enemy_chains: Dictionary = {} # enemy_id -> {hits: int, timer: float}
var _pinned_keys: Dictionary = {}  # "carrier:knocks:victim" -> expire_s


func reset() -> void:
	active_combo = 0
	best_combo = 0
	combo_timer_s = 0.0
	total_toy_hits = 0
	total_pins = 0
	total_wall_slams = 0
	total_kills = 0
	_clock_s = 0.0
	_enemy_chains.clear()
	_pinned_keys.clear()


func record_toy_launch(enemy: Node3D) -> int:
	if not is_instance_valid(enemy):
		return 0
	var eid := enemy.get_instance_id()
	var row: Dictionary = _enemy_chains.get(eid, {"hits": 0, "timer": 0.0})
	row["hits"] = int(row["hits"]) + 1
	row["timer"] = CHAIN_HOLD_S
	_enemy_chains[eid] = row
	total_toy_hits += 1
	_bump_combo()
	return int(row["hits"])


func enemy_chain_count(enemy: Node3D) -> int:
	if not is_instance_valid(enemy):
		return 0
	var row: Dictionary = _enemy_chains.get(enemy.get_instance_id(), {})
	return int(row.get("hits", 0))


func on_enemy_walled(enemy: Node3D, at: Vector3, normal: Vector3, into_speed: float) -> Dictionary:
	if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and bool(enemy.call("is_dead"))):
		return {}
	if into_speed < KineticToyBase.THROWN_MPS:
		return {}
	var eid := enemy.get_instance_id()
	var row: Dictionary = _enemy_chains.get(eid, {"hits": 0, "timer": 0.0})
	row["hits"] = int(row["hits"]) + 1
	row["timer"] = CHAIN_HOLD_S
	_enemy_chains[eid] = row
	total_wall_slams += 1
	_bump_combo()

	var chain_hits := int(row["hits"])
	var slam_dmg := clampf(10.0 + into_speed * 0.75, 12.0, 38.0) * (1.0 + 0.15 * float(mini(chain_hits, 6)))
	if "last_damage_source" in enemy:
		enemy.set("last_damage_source", "pinball_wall_slam")
	var dealt := float(enemy.call("take_damage", slam_dmg)) if enemy.has_method("take_damage") else 0.0
	var killed := enemy.has_method("is_dead") and bool(enemy.call("is_dead"))
	if killed:
		total_kills += 1
	elif into_speed >= WALL_REBOUND_MIN_MPS:
		var flat_n := Vector3(normal.x, 0.0, normal.z)
		if flat_n.length_squared() > 0.01:
			flat_n = flat_n.normalized()
			var ev := Vector3.ZERO
			if enemy.get("velocity") is Vector3:
				ev = enemy.get("velocity")
			var flat_v := Vector3(ev.x, 0.0, ev.z)
			var reb_dir := flat_v.normalized().bounce(flat_n) if flat_v.length_squared() > 0.25 else flat_n
			if reb_dir.dot(flat_n) < 0.25:
				reb_dir = (reb_dir + flat_n * 0.5).normalized()
			var reb_speed := into_speed * WALL_REBOUND_KEEP
			if enemy.has_method("redirect_knock"):
				enemy.call("redirect_knock", reb_dir, reb_speed, 3.2)
			elif enemy.has_method("knock"):
				var w := maxf(float(enemy.get("weight")) if enemy.get("weight") != null else 1.0, 0.5)
				enemy.call("knock", (reb_dir + Vector3.UP * 0.18).normalized(), reb_speed * w)

	return {
		"enemy": enemy,
		"at": at,
		"normal": normal,
		"into_speed": into_speed,
		"damage": dealt,
		"chain_hits": chain_hits,
		"killed": killed,
	}


func step(delta: float, enemies: Array) -> Array[Dictionary]:
	_clock_s += delta
	if combo_timer_s > 0.0:
		combo_timer_s = maxf(0.0, combo_timer_s - delta)
		if combo_timer_s <= 0.0:
			active_combo = 0

	for key: String in _pinned_keys.keys():
		if _clock_s >= float(_pinned_keys[key]):
			KineticToyBase.drop(_pinned_keys.erase(key))

	var live: Array = []
	for enemy: Variant in enemies:
		if not is_instance_valid(enemy) or not (enemy is Node3D):
			continue
		if KineticToyBase.is_dead_actor(enemy):
			continue
		live.append(enemy)
	live.sort_custom(func(a: Node3D, b: Node3D) -> bool: return SpatialHash.target_before(a, b))

	var live_ids := {}
	for enemy: Node3D in live:
		var eid: int = enemy.get_instance_id()
		live_ids[eid] = true
		if _enemy_chains.has(eid):
			var row: Dictionary = _enemy_chains[eid]
			row["timer"] = maxf(0.0, float(row["timer"]) - delta)
			var ev: Vector3 = enemy.get("velocity") if enemy.get("velocity") is Vector3 else Vector3.ZERO
			if float(row["timer"]) <= 0.0 and Vector2(ev.x, ev.z).length() < 3.0:
				KineticToyBase.drop(_enemy_chains.erase(eid))
	for eid: int in _enemy_chains.keys():
		if not live_ids.has(eid):
			KineticToyBase.drop(_enemy_chains.erase(eid))

	var pin_events: Array[Dictionary] = []
	for carrier: Node3D in live:
		if not (carrier.has_method("is_knocked") and bool(carrier.call("is_knocked"))):
			continue
		var cvel: Vector3 = carrier.get("velocity") if carrier.get("velocity") is Vector3 else Vector3.ZERO
		var flat := Vector3(cvel.x, 0.0, cvel.z)
		var speed := flat.length()
		if carrier.has_method("knocked_speed"):
			speed = float(carrier.call("knocked_speed"))
		if speed < maxf(Weapons.PIN_MIN_SPEED, KineticToyBase.THROWN_MPS) or flat.length_squared() < 0.25:
			continue

		var heading := flat.normalized()
		var cid: int = carrier.get_instance_id()
		var c_knocks := int(carrier.get("knocks")) if carrier.get("knocks") != null else 0
		var c_radius := float(carrier.get("radius")) if carrier.get("radius") != null else 1.0
		var chain_row: Dictionary = _enemy_chains.get(cid, {})
		var c_chain := int(chain_row.get("hits", 1))

		for victim: Node3D in live:
			var vid: int = victim.get_instance_id()
			if vid == cid:
				continue
			if victim.has_method("is_dead") and bool(victim.call("is_dead")):
				continue
			var key := "%d:%d:%d" % [cid, c_knocks, vid]
			if _pinned_keys.has(key):
				continue
			var off: Vector3 = victim.global_position - carrier.global_position
			if absf(off.y) > 2.4:
				continue
			var flat_off := Vector3(off.x, 0.0, off.z)
			var dist := flat_off.length()
			var v_radius := float(victim.get("radius")) if victim.get("radius") != null else 1.0
			if dist > c_radius + v_radius + PIN_EXTRA_REACH_M:
				continue
			var dir := flat_off / dist if dist > 0.01 else heading
			if dir.dot(heading) < PIN_FORWARD_DOT:
				continue

			_pinned_keys[key] = _clock_s + PIN_DEDUP_S
			total_pins += 1
			_bump_combo()

			var v_row: Dictionary = _enemy_chains.get(vid, {"hits": 0, "timer": 0.0})
			v_row["hits"] = maxi(int(v_row["hits"]) + 1, c_chain + 1)
			v_row["timer"] = CHAIN_HOLD_S
			_enemy_chains[vid] = v_row

			var dmg := minf(Weapons.PIN_CAP, Weapons.PIN_BASE + Weapons.PIN_PER_SPEED * speed) * (1.0 + 0.15 * float(mini(c_chain, 6)))
			var carry_speed := maxf(speed * Weapons.PIN_CARRY, 14.0)
			if victim.has_method("redirect_knock"):
				victim.call("redirect_knock", dir, carry_speed, 3.6)
			elif victim.has_method("knock"):
				var vw := maxf(float(victim.get("weight")) if victim.get("weight") != null else 1.0, 0.5)
				victim.call("knock", (dir + Vector3.UP * 0.22).normalized(), carry_speed * vw)
			if "last_damage_source" in victim:
				victim.set("last_damage_source", "pinball_bowl")
			var dealt := float(victim.call("take_damage", dmg)) if victim.has_method("take_damage") else 0.0
			var killed: bool = victim.has_method("is_dead") and bool(victim.call("is_dead"))
			if killed:
				total_kills += 1
			pin_events.append({
				"carrier": carrier,
				"victim": victim,
				"at": (carrier.global_position + victim.global_position) * 0.5,
				"damage": dealt,
				"chain_hits": int(v_row["hits"]),
				"killed": killed,
			})

	return pin_events


func _bump_combo() -> void:
	active_combo += 1
	best_combo = maxi(best_combo, active_combo)
	combo_timer_s = COMBO_HOLD_S
