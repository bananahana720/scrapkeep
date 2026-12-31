class_name PinballMath
extends RefCounted

## Deterministic, tick-rate-invariant geometry, anti-entrapment, and chain-launch
## utilities shared by all kinetic pinball playfield interactables.

const SWEEP_MAX_M := 8.0
const CORNER_WINDOW_S := 0.85
const CORNER_MAX_HITS := 3
const CORNER_MIN_PROGRESS_M := 4.0
const BALL_RADIUS := 1.0


static func nearest_point_on_segment_xz(p: Vector3, from: Vector3, to: Vector3) -> Dictionary:
	var ab := Vector2(to.x - from.x, to.z - from.z)
	var len_sq := ab.length_squared()
	var t := 1.0
	if len_sq > 1e-6:
		t = clampf(Vector2(p.x - from.x, p.z - from.z).dot(ab) / len_sq, 0.0, 1.0)
	var pt := from.lerp(to, t)
	var dx := pt.x - p.x
	var dz := pt.z - p.z
	return {"point": pt, "t": t, "dist_sq": dx * dx + dz * dz}


## Swept segment [from, to] against active face [a, b] with outward unit normal `n_out` (XZ).
## Prevents fast-ball tunneling at 60/90/120 Hz and strictly rejects hits approaching from behind.
static func sweep_segment_vs_face_xz(
		from: Vector3,
		to: Vector3,
		a: Vector3,
		b: Vector3,
		n_out: Vector3,
		endcap_margin: float,
		slab_depth: float
) -> Dictionary:
	var ab := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var face_len := ab.length()
	if face_len < 1e-4:
		return {"hit": false}
	var tangent := ab / face_len
	var d0 := (from - a).dot(n_out)
	var d1 := (to - a).dot(n_out)
	if (d0 < -0.25 and d1 < -0.25) or (d0 > slab_depth and d1 > slab_depth):
		return {"hit": false}
	if d0 < -0.25 and d1 >= -0.25:
		return {"hit": false}
	var t := 0.0
	if d0 > slab_depth and d1 <= slab_depth and absf(d0 - d1) > 1e-6:
		t = clampf((d0 - slab_depth) / (d0 - d1), 0.0, 1.0)
	elif d0 >= -0.25 and d0 <= slab_depth:
		t = 0.0
	else:
		t = 1.0
	var pt := from.lerp(to, t)
	var along := (pt - a).dot(tangent)
	if along < endcap_margin or along > face_len - endcap_margin:
		return {"hit": false}
	return {"hit": true, "point": pt, "t": t, "along": along, "tangent": tangent}


## Detects corner oscillation (>= 3 kicks in 0.85 s with < 4.0 m net displacement)
## and biases the exit kick toward open arena space with extra vault lift.
static func apply_corner_escape(
		history: Array,
		now_s: float,
		pos: Vector3,
		kick_dir: Vector3,
		escape_hint: Vector3
) -> Dictionary:
	while not history.is_empty() and now_s - float(history[0]["t"]) > CORNER_WINDOW_S:
		history.pop_front()
	history.append({"t": now_s, "pos": pos})
	if history.size() < CORNER_MAX_HITS:
		return {"dir": kick_dir, "extra_lift": 0.0, "escaped": false}
	var origin: Vector3 = history[0]["pos"]
	var progress := Vector2(pos.x - origin.x, pos.z - origin.z).length()
	if progress >= CORNER_MIN_PROGRESS_M:
		return {"dir": kick_dir, "extra_lift": 0.0, "escaped": false}
	history.clear()
	var open_dir := Vector3(escape_hint.x, 0.0, escape_hint.z)
	if open_dir.length_squared() < 0.01:
		open_dir = kick_dir
	else:
		open_dir = (kick_dir * 0.35 + open_dir.normalized() * 0.65).normalized()
	return {"dir": open_dir, "extra_lift": 5.5, "escaped": true}


## Momentum-preserving non-braking radial/normal player kick delta (for player.add_velocity).
## Presses slowed/stopped balls hardest while guaranteeing fast rolling balls never lose speed.
static func momentum_preserving_kick(
		vel: Vector3,
		out_normal: Vector3,
		slow_kick: float,
		fast_kick: float,
		bounce_mult: float,
		tangent_bonus: float,
		bonus_fade_low: float,
		bonus_fade_high: float,
		lift_mps: float,
		max_exit_mps: float
) -> Vector3:
	var n := Vector3(out_normal.x, 0.0, out_normal.z)
	if n.length_squared() < 1e-4:
		n = Vector3.FORWARD
	else:
		n = n.normalized()
	var v_flat := Vector3(vel.x, 0.0, vel.z)
	var pre_speed := v_flat.length()
	var v_n := v_flat.dot(n)
	var v_t := v_flat - n * v_n

	var slow_t := clampf(pre_speed / 14.0, 0.0, 1.0)
	var min_out_n := lerpf(slow_kick, fast_kick, slow_t)
	var out_n := maxf(min_out_n, -v_n * bounce_mult) if v_n < 0.0 else maxf(v_n + 4.0, min_out_n)
	var v_out := v_t + n * out_n

	var out_speed := v_out.length()
	var fade_span := maxf(bonus_fade_high - bonus_fade_low, 0.1)
	var bonus_share := clampf((bonus_fade_high - pre_speed) / fade_span, 0.0, 1.0)
	var target_speed := out_speed + tangent_bonus * bonus_share
	var cap := maxf(max_exit_mps, pre_speed)
	target_speed = clampf(target_speed, maxf(pre_speed, min_out_n), cap)
	if out_speed > 1e-4:
		v_out = v_out * (target_speed / out_speed)

	var dv := v_out - v_flat
	var target_y := maxf(vel.y, lift_mps)
	dv.y = clampf(target_y - vel.y, 0.0, lift_mps)
	return dv


## Weight-aware, chain-escalating enemy launch using EnemyBase.redirect_knock() (with safe fallback).
static func launch_enemy_chain(
		enemy: Node3D,
		dir: Vector3,
		base_speed: float,
		weight_exp: float,
		chain_mult: float,
		chain_floor: float,
		max_speed: float,
		lift: float,
		chain_state: Dictionary,
		now_s: float,
		chain_window_s: float,
		max_stacks: int
) -> Dictionary:
	var id := enemy.get_instance_id()
	var w := maxf(float(enemy.get("weight")) if enemy.get("weight") != null else 1.0, 0.5)
	var in_speed := 0.0
	if enemy.get("velocity") is Vector3:
		var ev: Vector3 = enemy.get("velocity")
		in_speed = Vector2(ev.x, ev.z).length()
	if enemy.has_method("knocked_speed"):
		in_speed = maxf(in_speed, float(enemy.call("knocked_speed")))

	var prev: Dictionary = chain_state.get(id, {})
	var is_chained := not prev.is_empty() and (now_s - float(prev["t"])) <= chain_window_s \
		and (in_speed >= 4.0 or (enemy.has_method("is_knocked") and bool(enemy.call("is_knocked"))))
	var stacks := mini(int(prev.get("stacks", 0)) + 1, max_stacks) if is_chained else 0
	chain_state[id] = {"t": now_s, "stacks": stacks}

	var eff_base := base_speed / pow(w, weight_exp)
	var desired := eff_base
	if is_chained:
		desired = clampf(maxf(eff_base, in_speed * chain_mult + chain_floor), eff_base, max_speed)

	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 1e-4 else Vector3.FORWARD
	if enemy.has_method("redirect_knock"):
		enemy.call("redirect_knock", flat_dir, desired, lift)
	elif enemy.has_method("knock"):
		var force := maxf(desired, in_speed * chain_mult + chain_floor) * w
		enemy.call("knock", (flat_dir + Vector3.UP * (lift / maxf(desired, 1.0))).normalized(), force)
	return {"speed": desired, "stacks": stacks, "chained": is_chained, "velocity": flat_dir * desired + Vector3.UP * lift}


## Closed-form critically-damped centering acceleration (tick-rate invariant across 60/90/120 Hz).
static func critically_damped_accel(offset_xz: Vector3, vel_xz: Vector3, omega: float, delta: float, max_accel: float) -> Vector3:
	var dt := maxf(delta, 1e-5)
	var e := exp(-omega * dt)
	var v_next := (vel_xz - omega * (vel_xz + omega * offset_xz) * dt) * e
	return ((v_next - vel_xz) / dt).limit_length(max_accel)
