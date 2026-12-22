extends RefCounted

const Augments := preload("res://src/movement/augments.gd")
const AbilityState := preload("res://src/core/ability_state.gd")


const STICKY := 1.5
const PARALLAX_MIN_CONE_DEG := 32.0
const CHAIN_GRACE_S := 0.8
const DEFAULT_SWING_GRAVITY := 26.0
const CHAIN_SNAP_RADIUS_M := 6.5
const HANDLE_CONE_DEG := 24.0
const WORN_CONE_DEG := 5.0
const CABLE_EYES := {
	"intake_headworks": {"centre": Vector3(0.0, 19.33, 0.0), "radius": 1.89, "barrel": 2.52, "hub": 2.98},
}


static func target(kit, tuning, space: PhysicsDirectSpaceState3D, enemies: Array, from: Vector3,
		forward: Vector3, ball: Vector3) -> Dictionary:
	var reach: float = tuning.f("rope_range")
	var assist: float = tuning.f("grapple_assist_deg")
	forward = forward.normalized()
	var handle := _handle(enemies, space, from, forward, ball, reach)
	if not handle.is_empty():
		kit.lock_body = null
		return handle
	var locked := _lock(kit, tuning, space, enemies, from, forward, ball, reach)
	var worn := _worn(enemies, space, from, forward, ball, reach, locked)
	if not worn.is_empty():
		return worn
	if not locked.is_empty():
		return locked
	var world := Augments.grapple_target(space, from, forward, ball, reach, assist,
		Augments.WORLD_MASK | Augments.ENEMY_MASK | Augments.STAKE_MASK, false)
	if int(world.get("state", Augments.AIM_NONE)) != Augments.AIM_NONE:
		var pt: Vector3 = world.get("point", Vector3.ZERO)
		var through := pt if world.has("body") else pt + ball.direction_to(pt) * 0.04
		var los := space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, through, Augments.WORLD_MASK))
		if not los.is_empty():
			var hit_pt: Vector3 = los["position"]
			if hit_pt.distance_to(pt) > 0.65:
				if hit_pt.distance_to(ball) <= reach and (los["normal"] as Vector3).y <= Augments.WALKABLE_Y:
					world["point"] = hit_pt
					world["normal"] = los["normal"]
				else:
					return Augments.no_aim()
			if not world.has("body"):
				_centre_on_eye(world, los, space, ball, reach)
	return world


static func _centre_on_eye(world: Dictionary, hit: Dictionary, space: PhysicsDirectSpaceState3D,
		ball: Vector3, reach: float) -> void:
	var surface := hit.get("collider") as StaticBody3D
	if surface == null:
		return
	var mount := surface.get_parent() as Node3D
	if mount == null or not mount.has_meta("park_recipe"):
		return
	var eye: Dictionary = CABLE_EYES.get(mount.get_meta("park_recipe"), {})
	if eye.is_empty():
		return
	var centre: Vector3 = eye.centre
	var offset := mount.to_local(world.point) - centre
	if absf(absf(offset.z) - eye.barrel) > 0.02 or Vector2(offset.x, offset.y).length() > eye.radius:
		return
	var face := Vector3.BACK * signf(offset.z)
	if (mount.global_basis * face).normalized().dot(hit.normal) < 0.99:
		return
	var socket := mount.to_global(centre + face * eye.hub)
	if ball.distance_to(socket) <= reach and space.intersect_ray(
			PhysicsRayQueryParameters3D.create(ball, socket, Augments.WORLD_MASK)).is_empty():
		world["socket"] = socket


static func _lock(kit, tuning, space: PhysicsDirectSpaceState3D, enemies: Array, from: Vector3,
		forward: Vector3, ball: Vector3, reach: float) -> Dictionary:
	var cone := deg_to_rad(tuning.f("harpoon_lock_deg"))
	var ball_cone := maxf(cone * 2.5, deg_to_rad(PARALLAX_MIN_CONE_DEG))
	var held = kit.lock_body
	var found: Array = []
	for candidate in enemies:
		var enemy := candidate as CollisionObject3D
		if enemy == null or (enemy.collision_layer & Augments.ENEMY_MASK) == 0:
			continue
		var centre := enemy.global_position
		var from_ball := centre - ball
		var gap := from_ball.length()
		if gap > reach or from_ball.dot(forward) <= 0.0:
			continue
		var stick := STICKY if enemy == held else 1.0
		var cam_angle := forward.angle_to(centre - from)
		if cam_angle > cone * stick:
			continue
		if gap > 0.05 and forward.angle_to(from_ball) > ball_cone * stick:
			continue
		if Augments.hookable_body(enemy):
			found.append([cam_angle, enemy])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var cam_to_ball := from.distance_to(ball)
	var checks := 0
	for entry in found:
		checks += 1
		if checks > 4:
			break
		var enemy: Node3D = entry[1]
		var target_pos: Vector3 = enemy.global_position
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, target_pos, Augments.WORLD_MASK)).is_empty():
			continue
		var cam_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, target_pos, Augments.WORLD_MASK))
		if not cam_hit.is_empty():
			var hit_dist := from.distance_to(cam_hit["position"] as Vector3)
			var target_dist := from.distance_to(target_pos)
			var clear_r := maxf(float(enemy.get("radius")) if enemy.get("radius") != null else 0.8, 0.8)
			if hit_dist > cam_to_ball + 0.5 and hit_dist < target_dist - clear_r:
				continue
		kit.lock_body = enemy
		var away := ball - target_pos
		return {"state": Augments.AIM_BODY, "point": target_pos,
			"normal": away.normalized() if away.length() > 0.01 else Vector3.UP, "body": enemy}
	kit.lock_body = null
	return {}


# The nearest handle to the crosshair wins over every other target in a wide cone.
static func _handle(enemies: Array, space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3,
		ball: Vector3, reach: float) -> Dictionary:
	var best := {}
	var limit := deg_to_rad(HANDLE_CONE_DEG)
	for enemy in enemies:
		for handle in Augments.handles_of(enemy):
			if not is_instance_valid(handle) or (handle.collision_layer & Augments.GRAPPLE_HANDLE_MASK) == 0:
				continue
			var point: Vector3 = handle.global_position
			var angle := forward.angle_to(point - from)
			if angle > limit or ball.distance_to(point) > reach or forward.dot(point - ball) <= 0.0:
				continue
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, point, Augments.WORLD_MASK)).is_empty():
				continue
			var cover := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, point, Augments.WORLD_MASK))
			if not cover.is_empty() and from.distance_to(cover["position"]) > from.distance_to(ball) + 0.5:
				continue
			limit = angle
			best = {"state": Augments.AIM_ASSIST, "point": point, "normal": point.direction_to(ball), "body": handle}
	return best


# A part an enemy wears, in a narrow cone. It must be in sight past every body, its wearer's too, and
# nearer to the crosshair than the point a locked body would give.
static func _worn(enemies: Array, space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3,
		ball: Vector3, reach: float, locked: Dictionary) -> Dictionary:
	var best := {}
	var limit := deg_to_rad(WORN_CONE_DEG)
	if not locked.is_empty():
		limit = minf(limit, forward.angle_to(locked["point"] - from))
	for enemy in enemies:
		for part in Augments.worn_by(enemy):
			var point: Vector3 = part.global_position
			var angle := forward.angle_to(point - from)
			if angle >= limit or ball.distance_to(point) > reach or forward.dot(point - ball) <= 0.0:
				continue
			# The camera's own look begins level with the ball: what stands behind that hides nothing.
			var eye := from.move_toward(point, from.distance_to(ball) + 0.5)
			if _covered(space, ball, point) or _covered(space, eye, point):
				continue
			limit = angle
			best = {"state": Augments.AIM_ASSIST, "point": point, "normal": point.direction_to(ball), "body": part}
	return best


static func _covered(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Augments.WORLD_MASK | Augments.ENEMY_MASK)).is_empty()


# Whether the aim is at a surface the hook can bite, which the forged ring marks. A cable
# eye wears its own jaws.
static func marks_surface(aim: Dictionary) -> bool:
	var state := int(aim.get("state", Augments.AIM_NONE))
	return not aim.has("socket") and (state in [Augments.AIM_REACH, Augments.AIM_ASSIST] or Augments.anchor_line(aim.get("body")))


static func warden_guarded(aim: Dictionary) -> bool:
	var body = aim.get("body")
	return is_instance_valid(body) and body.get("kind") == "warden" \
		and body.has_method("staggered") and not body.staggered()


static func line_snapshot(player) -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {}
	if player.has_method("grapple_rig_state"):
		return player.grapple_rig_state()
	var kit = player.get("kit")
	var pos: Vector3 = player.shown_position() if player.has_method("shown_position") else Vector3.ZERO
	var st = player.get("state")
	var ch = player.get("chain")
	var pole_t := float(kit.get("pole_time")) if kit != null and kit.get("pole_time") != null else 0.0
	var grip_s := String(kit.get("grip")) if kit != null and kit.get("grip") != null else ""
	return {
		"hooked": kit != null and kit.get("hooked") != null and bool(kit.get("hooked")),
		"on_body": kit != null and kit.get("on_body") != null and bool(kit.get("on_body")),
		"winching": kit != null and kit.get("winching") != null and bool(kit.get("winching")),
		"rope": float(kit.get("rope")) if kit != null and kit.get("rope") != null else 0.0,
		"anchor": kit.get("anchor") if kit != null and kit.get("anchor") != null else Vector3.ZERO,
		"anchor_body": kit.get("anchor_body") if kit != null else null,
		"anchor_normal": kit.get("anchor_normal") if kit != null and kit.get("anchor_normal") != null else Vector3.ZERO,
		"aim": kit.get("aim") if kit != null and kit.get("aim") != null else Augments.no_aim(),
		"line_state": int(kit.get("line_state")) if kit != null and kit.get("line_state") != null else Augments.LINE_IDLE,
		"pole_time": pole_t,
		"pole_brace": Augments.POLE_BRACE,
		"pole_snap": Augments.POLE_SNAP,
		"pole_bracing": Augments.pole_line(kit) and pole_t >= Augments.POLE_BRACE if kit != null and kit.get("on_body") != null else false,
		"grip": grip_s,
		"shown_position": pos,
		"velocity": st.get("velocity") if st != null and st.get("velocity") != null else Vector3.ZERO,
		"chain": ch.snapshot() if ch != null and ch.has_method("snapshot") else {},
	}


static func grip_kind(snap: Dictionary) -> String:
	if bool(snap.get("hooked", false)):
		if not bool(snap.get("on_body", false)):
			return "world"
		var g := String(snap.get("grip", ""))
		return g if g != "" else "reel"
	var aim: Dictionary = snap.get("aim", {})
	var g := String(aim.get("grip", ""))
	if g != "":
		return g
	var st := int(aim.get("state", Augments.AIM_NONE))
	if st == Augments.AIM_REACH or st == Augments.AIM_ASSIST:
		return "world"
	if st == Augments.AIM_BODY:
		return "reel"
	return ""


static func pole_countdown_fraction(snap: Dictionary) -> float:
	if String(snap.get("grip", "")) != "pole" or not bool(snap.get("hooked", false)):
		return 0.0
	var brace := float(snap.get("pole_brace", Augments.POLE_BRACE))
	var snap_w := float(snap.get("pole_snap", Augments.POLE_SNAP))
	var total := maxf(0.01, brace + snap_w)
	var left := clampf(total - float(snap.get("pole_time", 0.0)), 0.0, total)
	return left / total


static func chain_grace_fraction(snap: Dictionary) -> float:
	var chain: Dictionary = snap.get("chain", {})
	return clampf(float(chain.get("grace_left", 0.0)) / CHAIN_GRACE_S, 0.0, 1.0)


static func swing_arc_points(origin: Vector3, velocity: Vector3, anchor: Vector3, rope: float, steps := 10,
		gravity := DEFAULT_SWING_GRAVITY) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var pos := origin
	var vel := velocity
	var dist := origin.distance_to(anchor)
	var tether := maxf(2.0, minf(rope, dist) if rope > 0.1 else dist)
	var dt := 0.045
	pts.append(pos)
	for _i in steps:
		vel += Vector3.DOWN * gravity * dt
		var to_a := anchor - pos
		var d := to_a.length()
		if d >= tether and d > 0.01:
			var dir := to_a / d
			var out_v := -vel.dot(dir)
			if out_v > 0.0:
				vel += dir * out_v
		pos += vel * dt
		var next_to_a := anchor - pos
		var nd := next_to_a.length()
		if nd > tether and nd > 0.01:
			pos = anchor - (next_to_a / nd) * tether
		pts.append(pos)
	return pts


static func chain_snap_hint(origin: Vector3, velocity: Vector3, anchor: Vector3, rope: float,
		targets: Array, radius := CHAIN_SNAP_RADIUS_M, gravity := DEFAULT_SWING_GRAVITY) -> Dictionary:
	var arc := swing_arc_points(origin, velocity, anchor, rope, 12, gravity)
	var best := {}
	var best_d := radius
	for target_row in targets:
		if not (target_row is Dictionary):
			continue
		var pt: Vector3 = target_row.get("point", Vector3.INF)
		if not pt.is_finite():
			continue
		for i in range(1, arc.size()):
			var d := arc[i].distance_to(pt)
			if d < best_d:
				best_d = d
				best = {
					"id": String(target_row.get("id", "")),
					"kind": String(target_row.get("kind", "")),
					"point": pt,
					"arc_index": i,
					"dist": d,
				}
	return best


static func burst_wait(kit) -> float:
	if kit.mounted:
		return INF
	if kit.on(Augments.SPRINT):
		if kit.sprinting:
			return INF
		return _slot_wait(kit.abilities, AbilityState.MOVEMENT)
	if kit.on(Augments.BLINK):
		if kit.cloaked and kit.knob("cloak_free_blink"):
			return 0.0
		return _slot_wait(kit.abilities, AbilityState.MOVEMENT)
	if kit.on(Augments.CLAW_PULL) or kit.on(Augments.SURGE) or kit.on(Augments.RECOIL):
		return _slot_wait(kit.abilities, AbilityState.MOVEMENT)
	return INF


static func _slot_wait(abilities, name: String) -> float:
	if abilities.ready(name):
		return 0.0
	var s = abilities.slot(name)
	if not s.available or abilities.silenced(name):
		return INF
	var cd: float = abilities.cooldown_of(name)
	if cd <= 0.0:
		return INF
	return maxf(0.0, cd - s.recharge)


static func burst_ready(kit) -> bool:
	return burst_wait(kit) <= 0.0
