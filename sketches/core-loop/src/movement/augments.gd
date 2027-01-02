extends RefCounted

const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const GRAPPLE := "grapple"
const PYLON := "pylon"
const VAULT := "vault"
const SPRINT := "sprint"
const BLINK := "blink"
const GLIDE := "glide"
const CLAW_PULL := "claw_pull"
const SURGE := "surge"
const RECOIL := "recoil"
const SLAM := "slam"

const SPECS := [
	{"key": GRAPPLE, "label": "Harpoon", "hint": "Fire and hold the line, release to let go, winch to pull"},
	{"key": PYLON, "label": "Pylon", "hint": "E near a steep face or a close wall hook; hold Space to slingshot"},
	{"key": VAULT, "label": "Vault kick", "hint": "Space in the air at a steep face"},
	{"key": SPRINT, "label": "Overdrive sprint", "hint": "hold Shift; crowd control slides off"},
	{"key": BLINK, "label": "Smoke blink", "hint": "Shift; 8 m through your own smoke"},
	{"key": GLIDE, "label": "Glide", "hint": "hold Space falling, after the air jump"},
	{"key": CLAW_PULL, "label": "Claw pull", "hint": "Shift; a planted claw pulls you along the aim"},
	{"key": SURGE, "label": "Flywheel surge", "hint": "Shift; steam surges you along your travel"},
	{"key": RECOIL, "label": "Recoil split", "hint": "Shift; fire behind you and ride the kick"},
	{"key": SLAM, "label": "Smash", "hint": "Ctrl while airborne; plants on flat, launches on slopes"},
]
const SHARED := [SLAM]
const DEFAULT_MOVEMENT := "grapple"

const AIM_NONE := 0
const AIM_REACH := 1
const AIM_ASSIST := 2
const AIM_BODY := 3
const AIM_CAST := 90.0
const ASSIST_RINGS := [0.34, 0.85]
const ASSIST_SPOKES := 8
const _ASSIST_COS: Array[float] = [1.0, 0.70710678, 0.0, -0.70710678, -1.0, -0.70710678, 0.0, 0.70710678]
const _ASSIST_SIN: Array[float] = [0.0, 0.70710678, 1.0, 0.70710678, 0.0, -0.70710678, -1.0, -0.70710678]
const WORLD_MASK := 1
# Aim volumes for contraptions must never turn into solid terrain under the ball.
const GRAPPLE_HANDLE_MASK := 1 << 12
const HANDLES := &"grapple_handles"
# On a tall machine that is hooked at its own position: where its visible body below that place begins, in the world.
const BODY_FROM := &"hook_body_from"
# Parts an enemy wears in the open: plain nodes in WORN_GROUP. A hook tears one off and lets go.
const WORN := &"grapple_worn"
const WORN_GROUP := &"grapple_worn_part"
const STAKE_MASK := 128
const STAKE_GROUP := "sable_stake"

const MIN_ROPE := 2.5
const ANCHOR_GROUP := "harpoon_anchor"
const WORLD_ANCHOR_GROUP := "world_anchor"
# A beaten machine that lies about as a hook point (off_shift.gd).
const BEATEN_GROUP := "off_shift"
const REEL_GRACE := 0.25
const SWING_APEX_IMPULSE := 0.25
const SWING_APEX_MIN_SPEED := 6.0
const SWING_TENSION_MARGIN := 0.65
const SWING_TIGHT_M := 0.1
# A line that must not turn the ball hangs through by this much, so it never goes tight.
const SLACK_M := 1.0
const LINE_IDLE := 0
const LINE_LATCHED := 1
const LINE_SMASH := 2
const SMASH_MAX := 1.2
const BREAK_STRETCH := 1.5
const POLE_BRACE := 1.6
const POLE_SNAP := 0.4
const POLE_KICK := 4.0
const POLE_CLEAR := 1.5
const POLE_EXIT := 0.15
const POLE_EXIT_SABLE := 0.25
const POLE_EXIT_CAP := 60.0
const WALKABLE_Y := 0.7
# How squarely the view faces into a mount for a hemmed-in launch to turn round.
const INTO_FACE := -0.5
const FACE_REACH := 1.5
const FACE_MAX_TILT := 0.866
const FACE_RAYS := 8
const SLAM_RAMP := 4.0
# A ball that comes down with less speed along the ground than this came straight down.
const SKID_WAY_MPS := 1.0
# How far up the ground has to face for the player to take it for level: a slope of 25 degrees at most.
const SKID_LEVEL := 0.906
const SLAM_RADIUS := 9.0
const SLAM_KNOCK := 26.0
const RAM_KNOCK := 24.0
const PLANT_SPIN_DAMP := 0.5

const MOUNT_OFFSET := 2.2
const MOUNT_HOOK_REACH := 6.0
# Where the ball does not fit at MOUNT_OFFSET it hangs closer to the face or further up it, as near to that place as it can.
const MOUNT_OFFSETS := [MOUNT_OFFSET, 1.8, 1.4, 1.1]
const MOUNT_RISES := [0.0, 0.35, 0.7, 1.05, 1.4, 1.75, 2.1]
# A ball that lies on the ground touches it.
const MOUNT_TOUCH := 0.1
const MOUNT_COOLDOWN := 0.25
# A direction key held this long rolls the ball off its mount. A key still down from before the mount
# counts once it was let go, or after MOUNT_KEY_OLD_S.
const MOUNT_KEY_S := 0.25
const MOUNT_KEY_OLD_S := 0.5
const MOUNT_ROLL_MIN := 8.0
const MOUNT_ROOM_M := 12.0
# How far ahead, and how far down, a ball looks for ground before a key from before the mount rolls it off.
const MOUNT_AHEAD_M := 3.0
const MOUNT_DROP_M := 8.0
# How much of a stick's push must lie on an axis to press it, and to keep it pressed: 40 and 20 degrees off
# the other axis. A thumb that wavers in between presses nothing new. Keys lie at 0 and 45 degrees.
const MOUNT_STICK_DOWN := 0.643
const MOUNT_STICK_KEEP := 0.342
const MOUNT_REPEL_RADIUS := 8.0
const MOUNT_REPEL_KNOCK := 20.0

const PASS_PUSH := 6.0
const PASS_BUFFER := 0.25
const SLING := "sling"
const FRESH_POLE_S := 1.5
const FRESH_POLE_VIEW := 0.5
const SLING_NEAR := 4.0
const SLING_WIDE := 12.0
const SLING_LIFT := 13.0
const PASS_MEMORY := 2
const SLINGSHOT_CHARGE := 0.8
const SLINGSHOT_FULL := 1.3
const VAULT_GAIN := 1.8
const ENEMY_MASK := 4
const VAULT_CAP := 45.0
const MASS_FULL := 990.0
const MASS_BONUS := 8.0
const MASS_HEFT_DIVISOR := 450.0
const MASS_GAP := 1.0
const LAUNCH_CEILING := 45.0
const VAULT_FACE_COOLDOWN := 1.5
const SPRINT_CRUISE := 1.25
# Every machine rammed in a sprint shifts up: the gears, the speed and the seconds each one adds.
const GEARS := 4
const GEAR_CRUISE := 0.07
const GEAR_SPRINT_S := 0.35
const BLINK_DISTANCE := 8.0
const BLINK_BACKOFF := 0.5
const CLAW_PULL_REACH := 12.0
const CLAW_PULL_SCALE := 1.5
const CLAW_PULL_LIFT := 2.0
# A leap goes from machine to machine: how fast at least, how long the ball is on its way, the hop off each.
const LEAP_REACH := 24.0
const LEAP_KEEP_REACH := 27.0
const LEAP_ANGLE := deg_to_rad(35.0)
const LEAP_KEEP_ANGLE := deg_to_rad(42.0)
const LEAP_SPEED := 30.0
# The steepest a leap climbs or dives. A machine that needs more is not offered: the ball would have to brake for it.
const LEAP_RISE := 30.0
const LEAP_KEEP_RISE := LEAP_RISE * 1.15
const LEAP_S := 1.4
const LEAP_HOP := 9.0
# A leap comes down on top of the machine, not beside its feet, where the floor would end the chain.
const LEAP_OVER := 1.5
# How long the machine just left is no target again, so the next press goes on and not back down.
const LEAP_REST := 1.0
const LEAP_ROOF_S := 0.25
const SURGE_MIN_SPEED := 2.0
const SURGE_SCALE := 1.3
const RECOIL_SCALE := 1.3
const RECOIL_LIFT := 1.5
const SKID_KEEP := 0.6
# The share of gravity left on a rising sail, for a pilot whose own glide meets open sky.
const SAIL_CLIMB_GRAVITY := 0.6


# `aim` is where the player looks. `keys` is the frame the held keys are read in, where that differs.
static func apply(kit, state, tuning, intent, aim: Basis, body_state, keys: Variant = null) -> void:
	if kit == null:
		return
	var step: float = body_state.step
	kit.tick_timers(step)
	kit.vault_aim = {}
	if _mount(kit, state, tuning, intent, aim, body_state, step, keys):
		if kit.on(SPRINT):
			kit.abilities.slot(AbilityState.MOVEMENT).active = false
			state.cruise_boost = 1.0
		return
	if _hold_plant(kit, state, intent, body_state, step):
		if kit.on(SPRINT) and kit.sprinting:
			kit.sprinting = false
			kit.abilities.slot(AbilityState.MOVEMENT).active = false
			state.cruise_boost = 1.0
		return
	_sprint(kit, state, tuning, intent, aim, body_state, step)
	_vault(kit, state, tuning, aim, body_state)
	_blink(kit, tuning, intent, aim, body_state)
	_claw_pull(kit, tuning, intent, aim, body_state)
	_surge(kit, tuning, intent, aim, body_state)
	_recoil(kit, tuning, intent, aim, body_state)
	_slam(kit, state, tuning, intent, aim, body_state, step)
	if kit.motion is MotionMode.Planted:
		return
	_glide(kit, state, tuning, intent, aim, body_state, step)
	_grapple(kit, tuning, intent, aim, body_state, step)


static func holding(kit) -> bool:
	if kit == null:
		return false
	var mode: MotionMode = kit.motion
	return mode.is_holding()


static func mass_room(kit, speed: float) -> float:
	if kit == null or not kit.mass_on or kit.mass_gap > 0.0:
		return 0.0
	return minf(MASS_BONUS * kit.mass_q, maxf(0.0, LAUNCH_CEILING - speed))


static func mass_spend(kit, speed: float) -> float:
	var add := mass_room(kit, speed)
	if add > 0.0:
		kit.mass_gap = MASS_GAP
	return add


static func vault_exit(incoming: float, jump_speed: float, gain := VAULT_GAIN) -> float:
	return minf(VAULT_CAP, maxf(jump_speed, incoming * gain))


static func face_key(point: Vector3, normal: Vector3) -> String:
	var n := normal.normalized()
	return "%d,%d,%d:%d" % [roundi(n.x / 0.3), roundi(n.y / 0.3), roundi(n.z / 0.3), roundi(n.dot(point) / 3.0)]


static func _vault(kit, state, tuning, aim: Basis, body_state) -> void:
	if not kit.on(VAULT) or state.grounded or kit.hooked:
		return
	var mask := WORLD_MASK | (ENEMY_MASK if kit.knob("vault_enemies") else 0)
	var face := _steepest_face(body_state, mask)
	if face.is_empty():
		return
	var key := face_key(face["point"], face["normal"])
	if kit.vault_faces.get(key, 0.0) > 0.0:
		return
	var incoming: float = body_state.linear_velocity.length()
	var dir := eject_direction(face["normal"], aim)
	var speed := vault_exit(incoming, tuning.physics.jump_speed, kit.knob("vault_gain"))
	if kit.mass_on:
		speed = maxf(speed, incoming)
	kit.vault_aim = {"point": face["point"], "normal": face["normal"], "dir": dir, "speed": speed + mass_room(kit, speed)}
	if state.jump_buffer <= 0.0:
		return
	state.jump_buffer = 0.0
	state.coyote = 0.0
	speed += mass_spend(kit, speed)
	body_state.linear_velocity = dir * speed
	kit.vault_faces[key] = kit.knob("vault_lock")
	kit.last_vault_face = key
	if kit.knob("vault_air"):
		state.air_actions = 1
	kit.facts.append(["vault_kicked", [face["point"], speed]])
	kit.facts.append(["dashed", [dir]])


static func _burst_can_spend(kit) -> bool:
	if kit.mounted:
		return false
	if kit.on(SPRINT):
		return kit.abilities.ready(AbilityState.MOVEMENT) and not kit.sprinting
	if kit.on(BLINK):
		return kit.abilities.ready(AbilityState.MOVEMENT) or (kit.cloaked and kit.knob("cloak_free_blink"))
	if kit.on(CLAW_PULL) or kit.on(SURGE) or kit.on(RECOIL):
		return kit.abilities.ready(AbilityState.MOVEMENT)
	return false


static func _sprint(kit, state, tuning, intent, aim: Basis, body_state, step: float) -> void:
	if not kit.on(SPRINT):
		kit.sprinting = false
		state.cruise_boost = 1.0
		return
	var slot = kit.abilities.slot(AbilityState.MOVEMENT)
	if intent.movement_released:
		kit.movement_buffer = 0.0
	if kit.sprinting:
		var drain: float = kit.knob("sprint_fire_drain") if intent.fire_held and not kit.knob("sprint_through") else 1.0
		if kit.knob("sprint_perpetual") and state.tier >= SpeedTier.FAST:
			drain = 0.0
		kit.sprint_left -= step * drain
		if kit.sprint_left <= 0.0 or not intent.movement_held:
			kit.sprinting = false
		elif not state.grounded and kit.knob("sprint_float") < 1.0:
			var v: Vector3 = body_state.linear_velocity
			v.y += tuning.physics.gravity * (1.0 - kit.knob("sprint_float")) * step
			body_state.linear_velocity = v
	elif (intent.movement_pressed or kit.movement_buffer > 0.0) and kit.abilities.spend(AbilityState.MOVEMENT):
		kit.movement_buffer = 0.0
		kit.sprinting = true
		kit.sprint_left = slot.duration
		var v: Vector3 = body_state.linear_velocity
		var flat := Vector3(v.x, 0.0, v.z)
		var dir := flat.normalized() if flat.length_squared() > 0.0001 else _flat_forward(aim, v)
		if kit.knob("sprint_kick") > 0.0:
			body_state.linear_velocity += dir * kit.knob("sprint_kick")
		kit.facts.append(["sprint_started", [dir]])
		kit.facts.append(["dashed", [dir]])
	slot.active = kit.sprinting
	if not kit.sprinting:
		kit.sprint_gear = 0
	state.cruise_boost = SPRINT_CRUISE + GEAR_CRUISE * kit.sprint_gear if kit.sprinting else 1.0


static func _blink(kit, tuning, intent, aim: Basis, body_state) -> void:
	if not kit.on(BLINK) or not (intent.movement_pressed or kit.movement_buffer > 0.0):
		return
	if not (kit.cloaked and kit.knob("cloak_free_blink")) and not kit.abilities.spend(AbilityState.MOVEMENT):
		return
	kit.movement_buffer = 0.0
	var v: Vector3 = body_state.linear_velocity
	var dir := _flat_forward(aim, v)
	var from: Vector3 = body_state.transform.origin
	var lift := Vector3.UP * 0.3
	var reach: float = BLINK_DISTANCE * tuning.mod("dash_impulse")
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS * 0.95
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, from + lift)
	query.motion = dir * reach
	query.collision_mask = WORLD_MASK
	var safe: PackedFloat32Array = body_state.get_space_state().cast_motion(query)
	var travel := reach * (safe[0] if safe.size() > 0 else 1.0)
	var to := from + lift + dir * _blink_clear(body_state.get_space_state(), query, dir, travel)
	body_state.transform = Transform3D(body_state.transform.basis, to)
	var speed := maxf(Vector2(v.x, v.z).length(), tuning.physics.dash_impulse)
	body_state.linear_velocity = Vector3(dir.x * speed, maxf(v.y, 0.0), dir.z * speed)
	kit.facts.append(["blink_used", [from, to]])
	kit.facts.append(["dashed", [dir]])


static func _blink_clear(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, dir: Vector3, travel: float) -> float:
	var start: Vector3 = query.transform.origin
	query.motion = Vector3.ZERO
	query.collision_mask = ENEMY_MASK
	var at := travel
	while at > 0.0:
		query.transform.origin = start + dir * at
		var solid := false
		for hit in space.intersect_shape(query, 8):
			if hit["collider"] is StaticBody3D:
				solid = true
				break
		if not solid:
			return at
		at -= BLINK_BACKOFF
	return 0.0


static func _claw_pull(kit, tuning, intent, aim: Basis, body_state) -> void:
	if not kit.on(CLAW_PULL) or not (intent.movement_pressed or kit.movement_buffer > 0.0):
		return
	if kit.knob("claw_leap"):
		_claw_leap(kit, tuning, body_state)
		return
	if not kit.abilities.spend(AbilityState.MOVEMENT):
		return
	kit.movement_buffer = 0.0
	var v: Vector3 = body_state.linear_velocity
	var dir := _flat_forward(aim, v)
	var from: Vector3 = body_state.transform.origin
	var pull := dir
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * CLAW_PULL_REACH, WORLD_MASK)
	var hit: Dictionary = body_state.get_space_state().intersect_ray(query)
	if not hit.is_empty():
		var to_plant: Vector3 = (hit["position"] as Vector3) - from
		if to_plant.length_squared() > 0.0001:
			pull = to_plant.normalized()
	var speed := maxf(Vector2(v.x, v.z).length(), tuning.physics.dash_impulse * CLAW_PULL_SCALE)
	var velocity := pull * speed
	velocity.y = maxf(pull.y * speed, CLAW_PULL_LIFT)
	body_state.linear_velocity = velocity
	kit.facts.append(["dashed", [dir]])


# The way across the ground sets the time, so the ball keeps all its speed; the height only sets the climb.
static func leap_velocity(to: Vector3, now: Vector3, gravity: float) -> Vector3:
	var flat := Vector3(to.x, 0.0, to.z)
	var speed := maxf(Vector2(now.x, now.z).length(), LEAP_SPEED)
	var time := maxf(flat.length() / speed, 0.05)
	return flat.normalized() * speed + Vector3.UP * ((to.y + LEAP_OVER) / time + gravity * time * 0.5)


static func _claw_leap(kit, tuning, body_state) -> void:
	var body = kit.leap_aim
	if not is_instance_valid(body) or not kit.abilities.spend(AbilityState.MOVEMENT):
		return
	kit.movement_buffer = 0.0
	var to: Vector3 = body.global_position - body_state.transform.origin
	body_state.linear_velocity = leap_velocity(to, body_state.linear_velocity, tuning.physics.gravity)
	kit.leap_body = body
	kit.leap_left = LEAP_S
	kit.facts.append(["dashed", [Vector3(to.x, 0.0, to.z).normalized()]])


static func _surge(kit, tuning, intent, aim: Basis, body_state) -> void:
	if not kit.on(SURGE) or not (intent.movement_pressed or kit.movement_buffer > 0.0):
		return
	if not kit.abilities.spend(AbilityState.MOVEMENT):
		return
	kit.movement_buffer = 0.0
	var v: Vector3 = body_state.linear_velocity
	var planar := Vector2(v.x, v.z).length()
	var dir := Vector3(v.x, 0.0, v.z) / planar if planar > SURGE_MIN_SPEED else _flat_forward(aim, v)
	var speed := maxf(planar, tuning.physics.dash_impulse * SURGE_SCALE)
	body_state.linear_velocity = Vector3(dir.x * speed, v.y, dir.z * speed)
	kit.facts.append(["dashed", [dir]])


static func _recoil(kit, tuning, intent, aim: Basis, body_state) -> void:
	if not kit.on(RECOIL) or not (intent.movement_pressed or kit.movement_buffer > 0.0):
		return
	if not kit.abilities.spend(AbilityState.MOVEMENT):
		return
	kit.movement_buffer = 0.0
	var v: Vector3 = body_state.linear_velocity
	var dir := _flat_forward(aim, v)
	var speed := maxf(Vector2(v.x, v.z).length(), tuning.physics.dash_impulse * RECOIL_SCALE)
	body_state.linear_velocity = Vector3(dir.x * speed, maxf(v.y, RECOIL_LIFT), dir.z * speed)
	kit.facts.append(["dashed", [dir]])


static func attach(kit, from: Vector3, point: Vector3, normal := Vector3.ZERO, body: Node3D = null) -> void:
	var anchor_pt := point
	var floor_rope := MIN_ROPE
	if anchor_line(body):
		anchor_pt = body.anchor_point(point, from)
		floor_rope = Tuning.ANCHOR_MIN_ROPE
	var rope_len := maxf(floor_rope, from.distance_to(anchor_pt)) + (SLACK_M if keeps_line(body) else 0.0)
	if body != null:
		_kit_attach_body(kit, body, anchor_pt, point - body.global_position, normal, rope_len)
	else:
		_kit_attach_world(kit, anchor_pt, normal, rope_len)
	kit.fresh_left = 0.0
	if kit.motion is MotionMode.Slamming:
		_kit_enter_rolling(kit)
	kit.slam_buffer = 0.0


static func commit_smash(kit, tuning, velocity: Vector3) -> void:
	if not haul_open(kit):
		return
	_kit_commit_line_smash(kit, SMASH_MAX, maxf(velocity.length(), tuning.physics.harpoon_smash_speed))
	if kit.motion is MotionMode.Slamming:
		_kit_enter_rolling(kit)


static func landing_body(kit) -> Variant:
	if kit == null or not (kit.line is LineState.SmashCommitted):
		return null
	var sc: LineState.SmashCommitted = kit.line
	return sc.body if is_instance_valid(sc.body) else null


static func haul_open(kit) -> bool:
	var body = kit.anchor_body
	if kit.grip == "flail" and not (is_instance_valid(body) and body.has_method("comes_loose")):
		return false
	return not (kit.on_body and anchor_line(body)) or (body.has_method("staggered") and body.staggered())


static func no_aim() -> Dictionary:
	return {"state": AIM_NONE, "point": Vector3.ZERO, "normal": Vector3.ZERO}


static func grapple_target(space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3,
		ball: Vector3, reach: float, assist_deg: float, mask := WORLD_MASK, walkable := true) -> Dictionary:
	forward = forward.normalized()
	var centre := _hook_ray(space, from, forward, ball, reach, mask, walkable)
	if not centre.is_empty():
		var body = centre["collider"]
		if mask != WORLD_MASK and body is Node3D and (body.is_in_group("enemy") or body.is_in_group(STAKE_GROUP)):
			return {"state": AIM_BODY, "point": centre["position"], "normal": centre["normal"], "body": body}
		return _world_aim(AIM_REACH, centre)
	if assist_deg <= 0.0:
		return no_aim()
	var side := forward.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = forward.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(forward).normalized()
	var cast_len := minf(AIM_CAST, from.distance_to(ball) + reach + 1.0)
	var reach_sq := reach * reach
	var sweep := PhysicsRayQueryParameters3D.create(from, from, WORLD_MASK | GRAPPLE_HANDLE_MASK)
	for ring in ASSIST_RINGS:
		var spread := tan(deg_to_rad(assist_deg * float(ring)))
		var best := {}
		var nearest_sq := reach_sq
		for i in ASSIST_SPOKES:
			var dir := (forward + (side * _ASSIST_COS[i] + up * _ASSIST_SIN[i]) * spread).normalized()
			sweep.to = from + dir * cast_len
			var hit := space.intersect_ray(sweep)
			if hit.is_empty():
				continue
			var gap_sq: float = (hit["position"] as Vector3).distance_squared_to(ball)
			if gap_sq <= nearest_sq and _can_hook(hit, walkable):
				nearest_sq = gap_sq
				best = hit
		if not best.is_empty():
			return _world_aim(AIM_ASSIST, best)
	return no_aim()


static func _world_aim(state: int, hit: Dictionary) -> Dictionary:
	var out := {"state": state, "point": hit["position"], "normal": hit["normal"]}
	var body = hit.get("collider")
	if body is Node3D and body.is_in_group(WORLD_ANCHOR_GROUP):
		out["body"] = body
	return out


static func hookable_body(body) -> bool:
	return _live_enemy(body) and not body.has_meta(HANDLES)


# A body that lists handles is hooked by them and never by its own shell.
static func handles_of(body) -> Array:
	return body.get_meta(HANDLES) if _live_enemy(body) and body.has_meta(HANDLES) else []


# A body that wears parts is still hooked by its own shell.
static func worn_by(body) -> Array:
	return body.get_meta(WORN).filter(is_worn) if _live_enemy(body) and body.has_meta(WORN) else []


static func is_worn(node) -> bool:
	return is_instance_valid(node) and node.is_in_group(WORN_GROUP)


static func _live_enemy(body) -> bool:
	return body is CollisionObject3D and not body.is_queued_for_deletion() and body.is_in_group("enemy") and (body.collision_layer & ENEMY_MASK) != 0 \
		and not (body.has_method("is_dead") and body.is_dead())


static func _hook_ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3,
		ball: Vector3, reach: float, mask := WORLD_MASK, walkable := true) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * AIM_CAST, mask | GRAPPLE_HANDLE_MASK)
	var skipped: Array[RID] = []
	var hit := {}
	for i in 3:
		query.exclude = skipped
		hit = space.intersect_ray(query)
		if hit.is_empty() or mask == WORLD_MASK:
			break
		var behind: bool = ((hit["position"] as Vector3) - ball).dot(dir) <= 0.0
		if not (behind and _live_enemy(hit["collider"])):
			break
		skipped.append(hit["rid"])
		hit = {}
	if hit.is_empty() or (hit["position"] as Vector3).distance_to(ball) > reach:
		return {}
	return hit if _can_hook(hit, walkable) else {}


static func _can_hook(hit: Dictionary, walkable: bool) -> bool:
	var body := hit["collider"] as Node3D
	if body != null and body.is_in_group("enemy"):
		return hookable_body(body)
	return walkable or (hit["normal"] as Vector3).y <= WALKABLE_Y or (body != null and body.is_in_group(STAKE_GROUP))


static func _glide(kit, state, tuning, intent, aim: Basis, body_state, step: float) -> void:
	var v: Vector3 = body_state.linear_velocity
	var opens: bool = v.y < 0.0 or ((kit.motion is MotionMode.Gliding) and (kit.open_sky or kit.in_updraft)) or kit.climbs_on_sail()
	kit.in_updraft = false
	var should_glide: bool = kit.can_glide() and intent.jump_held and not state.grounded \
		and state.air_actions <= 0 and opens and not (kit.motion is MotionMode.Slamming)
	if should_glide:
		_kit_enter_gliding(kit)
	elif kit.motion is MotionMode.Gliding:
		_kit_enter_rolling(kit)
	if not (kit.motion is MotionMode.Gliding):
		return
	if v.y >= 0.0:
		if kit.climbs_on_sail():
			v.y += tuning.physics.gravity * (1.0 - SAIL_CLIMB_GRAVITY) * step
			body_state.linear_velocity = v
		return
	# The engine has already pulled a full step of gravity into the velocity, so hand
	# part of it back instead of fighting it with an opposing force.
	v.y += tuning.physics.gravity * (1.0 - tuning.physics.glide_gravity) * step
	var trade: float = maxf(0.0, -v.y) * clampf(tuning.physics.glide_lift * step, 0.0, 1.0)
	v.y += trade
	v += _flat_forward(aim, v) * trade
	body_state.linear_velocity = v


## A slam that went through a floor is over there, so it does not anchor the ball on what is below. A key
## held on, or pressed as the floor gave way, is spent with it and slams again only once let go.
static func spend_slam(kit) -> void:
	if kit.motion is MotionMode.Slamming:
		_kit_enter_rolling(kit)
	kit.slam_buffer = 0.0
	kit.brake_from_ground = true


static func _slam(kit, state, tuning, intent, view: Basis, body_state, step: float) -> void:
	var v: Vector3 = body_state.linear_velocity
	var top: float = tuning.physics.slam_speed
	if kit.motion is MotionMode.Slamming:
		var slam: MotionMode.Slamming = kit.motion
		if state.grounded:
			_kit_enter_rolling(kit)
			kit.slam_buffer = 0.0
			_plant(kit, state, tuning, view, body_state)
			_hold_plant(kit, state, intent, body_state, step)
			return
		slam.fall = maxf(0.0, -v.y)
		v.y = move_toward(v.y, -top, top * SLAM_RAMP * step)
		slam.velocity = v
		body_state.linear_velocity = v
		return
	if not intent.brake_held and kit.slam_buffer <= 0.0:
		kit.brake_from_ground = false
	elif state.grounded and kit.slam_buffer <= 0.0:
		kit.brake_from_ground = true
	var want_slam: bool = (intent.brake_held and not kit.brake_from_ground) or kit.slam_buffer > 0.0
	var cur_line: LineState = kit.line
	if kit.on(SLAM) and want_slam and not state.grounded and not cur_line.is_hooked():
		kit.slam_buffer = 0.0
		kit.brake_from_ground = false
		# What rises stops at once and all that goes sideways stays. Already falling, it lands with force from the next step on.
		v.y = move_toward(minf(v.y, 0.0), -top, top * SLAM_RAMP * step)
		_kit_enter_slamming(kit, -v.y, v)
		body_state.linear_velocity = v


static func _plant(kit, state, tuning, view: Basis, body_state) -> void:
	var n: Vector3 = state.contact_normal
	var flat := pow(clampf(n.dot(Vector3.UP), 0.0, 1.0), tuning.physics.slam_flat_exp)
	var hit: Vector3 = kit.slam_velocity
	var into := hit.dot(n)
	var exit := hit - n * into
	var downhill := Vector3.DOWN - n * Vector3.DOWN.dot(n)
	if downhill.length_squared() > 0.000001:
		exit += downhill.normalized() * maxf(0.0, -into) * tuning.physics.slam_downhill
	_kit_enter_planted(kit, tuning.physics.slam_anchor_max * flat, body_state.transform.origin, n, exit * (1.0 - flat))
	kit.slam_landed = kit.slam_fall
	kit.slam_flat = flat
	state.impact = maxf(state.impact, kit.slam_fall * flat)
	if kit.smash_flavour == "skid":
		_skid(kit, n, hit, into, view, body_state)


# The skid goes on the way the ball came down. A ball that came straight down skids where the player looks: its own front
# has rolled anywhere by then, and a slope too slight to see would choose the way. A steep one still sends it downhill.
static func _skid(kit, n: Vector3, hit: Vector3, into: float, view: Basis, body_state) -> void:
	var along := hit - n * into
	var way := hit if n.y > SKID_LEVEL else along
	var forward := Vector3(way.x, 0.0, way.z)
	if forward.length() < SKID_WAY_MPS:
		forward = Vector3(-view.z.x, 0.0, -view.z.z)
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	forward = (forward - n * forward.dot(n)).normalized()
	var speed: float = along.length() + maxf(0.0, -into) * kit.knob("skid_keep")
	kit.plant_time = 0.0
	kit.plant_total = 0.0
	kit.plant_exit = forward * speed
	body_state.linear_velocity = kit.plant_exit


static func _hold_plant(kit, state, intent, body_state, step: float) -> bool:
	if not (kit.motion is MotionMode.Planted):
		return false
	var plant: MotionMode.Planted = kit.motion
	if plant.time <= 0.0:
		_kit_enter_rolling(kit)
		return false
	if intent.boost_pressed and state.boost_cooldown > 0.0 and state.boost_cooldown <= FeelTuning.live().boost_buffer:
		state.boost_buffer = FeelTuning.live().boost_buffer
	var jump_cancel: bool = state.jump_buffer > 0.0 or intent.jump_pressed
	var boost_cancel: bool = (intent.boost_pressed or state.boost_buffer > 0.0) and state.boost_cooldown <= 0.0
	var burst_cancel: bool = (intent.movement_pressed or kit.movement_buffer > 0.0) and _burst_can_spend(kit)
	var cur_line: LineState = kit.line
	var harpoon_cancel: bool = cur_line.is_hooked()
	if jump_cancel or boost_cancel or burst_cancel or harpoon_cancel:
		plant.jump_queued = false
		plant.boost_queued = false
		var exit_vel := plant.exit_velocity
		var plant_n := plant.normal
		_kit_enter_rolling(kit)
		if body_state.linear_velocity.length_squared() < exit_vel.length_squared():
			body_state.linear_velocity = exit_vel
		state.velocity = body_state.linear_velocity
		var cancel_axis: Vector3 = Rules.roll_axis(body_state.linear_velocity, plant_n)
		body_state.angular_velocity = cancel_axis / Tuning.RADIUS if cancel_axis != Vector3.ZERO else Vector3.ZERO
		if jump_cancel:
			state.jump_buffer = maxf(state.jump_buffer, FeelTuning.live().jump_buffer)
		if boost_cancel:
			intent.boost_pressed = true
		return false
	plant.time -= step
	if plant.time > 0.0:
		_pin(body_state, plant.at)
		return true
	var done_exit := plant.exit_velocity
	var done_n := plant.normal
	var want_jump := plant.jump_queued
	var want_boost := plant.boost_queued
	_kit_enter_rolling(kit)
	body_state.linear_velocity = done_exit
	state.velocity = done_exit
	var axis: Vector3 = Rules.roll_axis(done_exit, done_n)
	body_state.angular_velocity = axis / Tuning.RADIUS if axis != Vector3.ZERO else Vector3.ZERO
	if want_jump:
		state.jump_buffer = FeelTuning.live().jump_buffer
	if want_boost:
		intent.boost_pressed = true
	return false


static func _mount(kit, state, tuning, intent, aim: Basis, body_state, step: float, keys: Variant = null) -> bool:
	if kit.motion is MotionMode.Mounted:
		var m: MotionMode.Mounted = kit.motion
		# The anchor already moved while we were pinned, including on the release tick.
		_keep_body_line(kit, tuning, body_state)
		var gauge = kit.slingshot
		if not kit.on(PYLON):
			_kit_enter_rolling(kit)
			gauge.cancel()
			return false
		if intent.mount_pressed:
			if gauge.cancel():
				kit.facts.append(["gauge_cancelled", ["slingshot", "dropped"]])
			_dismount(kit, Vector3.ZERO)
			body_state.linear_velocity = Vector3.ZERO
			return false
		if intent.cancel_pressed and gauge.cancel():
			kit.facts.append(["gauge_cancelled", ["slingshot", "cancel"]])
		if not gauge.charging and state.jump_buffer > 0.0:
			state.jump_buffer = 0.0
			state.coyote = 0.0
			gauge.begin()
			kit.facts.append(["gauge_charging", ["slingshot"]])
		if gauge.step(step, intent.jump_held):
			var launch := _slingshot(kit, tuning, aim, gauge.fired_fraction)
			if kit.mass_on:
				launch += launch.normalized() * mass_spend(kit, launch.length())
			_dismount(kit, launch)
			kit.facts.append(["gauge_released", ["slingshot", gauge.fired_fraction]])
			body_state.linear_velocity = kit.dismount_velocity
			return false
		var roll := Vector3.ZERO
		if _rolls_off(kit, intent, gauge.charging, step):
			roll = _roll_off(kit, tuning, intent, aim, aim if keys == null else keys, body_state.get_space_state())
			if m.keys == m.key_old and not _ground_ahead(kit, roll.normalized(), body_state.get_space_state()):
				m.key_s = 0.0
				roll = Vector3.ZERO
		if roll != Vector3.ZERO:
			# Nothing launches the ball here, so this counts as letting go, not as a slingshot.
			_dismount(kit, Vector3.ZERO)
			body_state.linear_velocity = roll
			body_state.angular_velocity = Vector3.UP.cross(roll) / Tuning.RADIUS
			return false
		kit.slingshot_aim = {"dir": mount_exit_direction(m.normal, aim, kit.hemmed_in),
			"speed": _slingshot_shown(kit, tuning, aim, gauge.fraction()), "fill": gauge.fraction()}
		_pin(body_state, m.point)
		return true
	if not kit.on(PYLON):
		return false
	if kit.knob("mount_pass"):
		_pass(kit, state, tuning, intent, aim, body_state)
		return false
	if not intent.mount_pressed or kit.mount_block > 0.0:
		return false
	if kit.line is LineState.SmashCommitted:
		return false
	var spot := _mount_spot(kit, body_state)
	if spot.is_empty():
		return false
	var banked: float = body_state.linear_velocity.length()
	var mount_line: LineState = kit.line
	if mount_line.is_hooked() and kit.winching:
		banked *= kit.knob("winch_bank")
	var mount_keys := _keys(intent.move, Vector2.ZERO)
	_kit_enter_mounted(kit, spot["at"], spot["point"], spot["normal"], banked, true, mount_keys, body_state.linear_velocity)
	kit.mount_planted = true
	kit.slam_buffer = 0.0
	kit.sprinting = false
	state.air_actions = 1
	_pin(body_state, spot["at"])
	return true


# Touch and go: the ball plants and launches in the same step, so it never stops. A face it
# just used turns the ball without adding speed.
static func _pass(kit, state, tuning, intent, aim: Basis, body_state) -> void:
	if intent.mount_pressed:
		kit.pass_buffer = PASS_BUFFER
	if kit.pass_buffer <= 0.0 or kit.mount_block > 0.0 or kit.line_state == LINE_SMASH:
		return
	var spot := _mount_spot(kit, body_state)
	if spot.is_empty():
		return
	kit.pass_buffer = 0.0
	var incoming: float = body_state.linear_velocity.length()
	var normal: Vector3 = spot["normal"]
	var key := face_key(spot["point"], normal)
	var fresh: bool = not key in kit.pass_faces
	var speed := maxf(incoming, pass_speed(incoming, tuning.physics.jump_speed) if fresh else 0.0)
	if kit.mass_on and fresh:
		speed += mass_spend(kit, speed)
	kit.pass_fresh = fresh
	if fresh:
		kit.pass_faces.append(key)
		if kit.pass_faces.size() > PASS_MEMORY:
			kit.pass_faces.pop_front()
	if kit.hooked:
		kit.drop_line("pass")
	kit.mount_banked = incoming
	kit.mount_face = spot["point"]
	kit.mount_normal = normal
	kit.mount_point = spot["at"]
	kit.mount_planted = true
	state.air_actions = 1
	_dismount(kit, mount_exit_direction(normal, aim, kit.hemmed_in) * speed)
	body_state.linear_velocity = kit.dismount_velocity


static func pass_speed(incoming: float, jump_speed: float) -> float:
	return maxf(incoming, minf(LAUNCH_CEILING, maxf(jump_speed, incoming + PASS_PUSH)))


# The direction keys that are down, one sign for each axis. `was` are those of the tick before.
static func _keys(move: Vector2, was: Vector2) -> Vector2:
	if move.length_squared() < 0.02:
		return Vector2.ZERO
	var way := move.normalized()
	return Vector2(_key(way.x, was.x), _key(way.y, was.y))


static func _key(part: float, was: float) -> float:
	return signf(part) if absf(part) >= (MOUNT_STICK_KEEP if signf(part) == was else MOUNT_STICK_DOWN) else 0.0


static func _rolls_off(kit, intent, charging: bool, step: float) -> bool:
	kit.mount_age += step
	var keys := _keys(intent.move, kit.mount_keys)
	var old: Vector2 = kit.mount_key_old
	var was_fresh: bool = kit.mount_keys != old
	kit.mount_key_old = Vector2(old.x if keys.x == old.x else 0.0, old.y if keys.y == old.y else 0.0)
	var fresh: bool = keys != kit.mount_key_old
	if fresh and not was_fresh:
		kit.mount_key_s = 0.0
	kit.mount_keys = keys
	# A winch held on a hooked line pulls the ball back on, so it keeps it on. Who holds a shot with the key
	# from the way here still down is shooting, not leaving.
	var stays: bool = charging or (kit.hooked and intent.winch_held)
	var shooting: bool = intent.fire_held or intent.special_held or intent.line_held
	if not kit.mount_rolls or keys == Vector2.ZERO or stays or (shooting and not fresh):
		kit.mount_key_s = 0.0
		return false
	kit.mount_key_s += step
	# Half a step of slack, so that every tick rate lets go on the tick nearest to the time.
	var slack := step * 0.5
	return kit.mount_key_s + slack >= MOUNT_KEY_S and (fresh or kit.mount_age + slack >= MOUNT_KEY_OLD_S)


# Whether there is ground where the ball would roll to: ground that climbs in between, or ground below. A
# leaning wall is no ground, so the look down starts as far out as the wall comes out on the way down.
static func _ground_ahead(kit, way: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var normal: Vector3 = kit.mount_normal
	var ahead := way * MOUNT_AHEAD_M
	if normal.y > 0.0 and normal.y < WALKABLE_Y:
		var out := Vector3(normal.x, 0.0, normal.z)
		ahead += out * MOUNT_DROP_M * normal.y / out.length_squared()
	var to: Vector3 = kit.mount_point + ahead
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(kit.mount_point, to, WORLD_MASK))
	if not hit.is_empty():
		if hit["normal"].y >= WALKABLE_Y:
			return true
		# Another wall: look down on this side of it.
		to = kit.mount_point.lerp(hit["position"], 0.9)
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(to, to + Vector3.DOWN * MOUNT_DROP_M, WORLD_MASK)).is_empty()


# The way the keys ask for, or along the wall if they point into it. Speed the ball
# already had that way stays whole. Speed it only had into the wall comes back up to cruise.
static func _roll_off(kit, tuning, intent, aim: Basis, keys: Basis, space: PhysicsDirectSpaceState3D) -> Vector3:
	var way := Rules.level_way(intent, keys).normalized()
	var out := Vector3(kit.mount_normal.x, 0.0, kit.mount_normal.z).normalized()
	var into := way.dot(out)
	if kit.mount_normal.y < WALKABLE_Y and into < 0.0:
		way -= out * into
		if way.length() < 0.1:
			way = _side_along(kit, aim, Vector3.UP.cross(out), space)
		way = way.normalized()
	var had: float = kit.mount_along.dot(way)
	return way * maxf(maxf(had, minf(kit.mount_banked, tuning.physics.cruise)), MOUNT_ROLL_MIN)


# With the keys straight into the wall the ball goes on the way it came along it. If it came in almost
# square, it takes the side with more room, and with the same room on both the camera's right.
static func _side_along(kit, aim: Basis, side: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var came: float = kit.mount_along.dot(side)
	if absf(came) > 0.2 * kit.mount_along.length():
		return side * signf(came)
	var right := side if side.dot(aim.x) >= 0.0 else -side
	return right if _room(space, kit.mount_point, right) >= _room(space, kit.mount_point, -right) - Tuning.RADIUS else -right


static func _room(space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * MOUNT_ROOM_M, WORLD_MASK | ENEMY_MASK))
	return MOUNT_ROOM_M if hit.is_empty() else from.distance_to(hit["position"])


static func _dismount(kit, velocity: Vector3) -> void:
	if kit.motion is MotionMode.Mounted:
		_kit_enter_rolling(kit)
	kit.mount_block = MOUNT_COOLDOWN
	kit.dismount_velocity = velocity
	kit.dismount_fired = true


static func _slingshot(kit, tuning, aim: Basis, fraction := 0.0) -> Vector3:
	var speed := maxf(tuning.physics.jump_speed, kit.mount_banked * tuning.physics.slingshot_keep + tuning.physics.slingshot_boost)
	speed *= AbilityState.Gauge.scaled(fraction, 1.0, SLINGSHOT_FULL)
	return mount_exit_direction(kit.mount_normal, aim, kit.hemmed_in) * speed


static func _slingshot_shown(kit, tuning, aim: Basis, fraction: float) -> float:
	var speed := _slingshot(kit, tuning, aim, fraction).length()
	return speed + mass_room(kit, speed)


static func eject_direction(normal: Vector3, aim: Basis) -> Vector3:
	var n := normal.normalized()
	var look: Vector3 = -aim.z
	var along := look - n * look.dot(n)
	if along.length_squared() > 0.01:
		return (along.normalized() * 0.8 + n * 0.6 + Vector3.UP * 0.35).normalized()
	return (n + Vector3.UP * 0.65).normalized()


static func _mount_spot(kit, body_state) -> Dictionary:
	return mount_face(kit, body_state.get_space_state(), body_state.transform.origin)


static func mount_face(kit, space: PhysicsDirectSpaceState3D, origin: Vector3) -> Dictionary:
	var reach_scale: float = kit.knob("mount_reach")
	var face := _steepest_face_at(space, origin, WORLD_MASK, reach_scale)
	if not face.is_empty():
		var held := _with_place(space, origin, face)
		# Within reach of a wall a hold never fails: where nothing else is free the ball stays where it is.
		if held.is_empty():
			face["at"] = origin
		return face
	if kit.hooked and kit.on(GRAPPLE) and not kit.on_body and absf(kit.anchor_normal.y) < FACE_MAX_TILT \
			and kit.anchor_normal != Vector3.ZERO \
			and origin.distance_to(kit.anchor) <= MOUNT_HOOK_REACH * reach_scale:
		return _with_place(space, origin, {"point": kit.anchor, "normal": kit.anchor_normal.normalized()})
	return {}


# The face with `at`, where the ball hangs on it. Empty: it fits nowhere else than where it is. A face that leans over the ball would
# otherwise press it into the ground, and a wall close behind it into that wall.
static func _with_place(space: PhysicsDirectSpaceState3D, origin: Vector3, face: Dictionary) -> Dictionary:
	var normal: Vector3 = face["normal"]
	var best: Vector3 = face["point"] + normal * MOUNT_OFFSET
	if not _fits(space, origin, best):
		var up := (Vector3.UP - normal * normal.y).normalized()
		var places := []
		for out: float in MOUNT_OFFSETS:
			for rise: float in MOUNT_RISES:
				places.append(face["point"] + normal * out + up * rise)
		places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(best) < b.distance_squared_to(best))
		var free := places.find_custom(func(place: Vector3) -> bool: return _fits(space, origin, place))
		if free < 0:
			return {}
		best = places[free]
	face["at"] = best
	return face


# The whole ball has room at `to`, and nothing solid lies between it and `from`: ground is thin, so a ball under it
# touches nothing.
static func _fits(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)).is_empty():
		return false
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS - MOUNT_TOUCH
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = to
	query.collision_mask = WORLD_MASK
	return space.intersect_shape(query, 1).is_empty()


static func _pin(body_state, at: Vector3) -> void:
	body_state.transform = Transform3D(body_state.transform.basis, at)
	body_state.linear_velocity = Vector3.ZERO
	body_state.angular_velocity *= PLANT_SPIN_DAMP


static func _keep_body_line(kit, tuning, body_state) -> void:
	if kit.hooked and kit.on_body and kit.on(GRAPPLE):
		var origin: Vector3 = body_state.transform.origin
		if _follow(kit, tuning, origin):
			kit.rope = maxf(kit.rope, origin.distance_to(kit.anchor))


static func _grapple(kit, tuning, intent, aim: Basis, body_state, step: float) -> void:
	var cur_line: LineState = kit.line
	if not cur_line.is_hooked():
		return
	var origin: Vector3 = body_state.transform.origin
	if cur_line.is_on_body():
		if not _follow(kit, tuning, origin):
			return
		if kit.line is LineState.SmashCommitted:
			_haul(kit, tuning, intent, body_state, step)
		elif keeps_line(kit.anchor_body):
			_run_along(kit, tuning, intent, body_state, step)
		elif kit.anchor_body.is_in_group(STAKE_GROUP) and kit.knob("throw_poles"):
			_ride_sling(kit, tuning, intent.harpoon_held, aim, body_state, step)
		elif anchor_line(kit.anchor_body):
			_ride(kit, tuning, intent.harpoon_held, body_state, step, kit.anchor_body.anchor_velocity(), Tuning.ANCHOR_MIN_ROPE)
		elif pole_line(kit):
			_ride_pole(kit, tuning, intent, body_state, step)
		elif intent.harpoon_held and kit.grip != "flail":
			_winch_body(kit, tuning, body_state, step)
			kit.reel_body = kit.anchor_body
			kit.reel_left = REEL_GRACE
		return
	_ride(kit, tuning, kit.winching, body_state, step, Vector3.ZERO, MIN_ROPE)


static func keeps_line(body) -> bool:
	return is_instance_valid(body) and body.has_method("hook_keeps_line") and body.hook_keeps_line()


# The pull goes along the ball's own way and never aside. The line ends where the ball has passed, or where the
# Warden is no target any more.
static func _run_along(kit, tuning, intent, body_state, step: float) -> void:
	var v: Vector3 = body_state.linear_velocity
	var to_anchor: Vector3 = kit.anchor - body_state.transform.origin
	kit.rope = to_anchor.length() + SLACK_M
	var speed := v.length()
	if not kit.anchor_body.draws_hook() or (speed > 1.0 and to_anchor.dot(v) <= 0.0):
		kit.drop_line("passed")
	elif intent.harpoon_held and speed > 1.0:
		body_state.linear_velocity = v + v / speed * clampf(tuning.physics.reel_speed - speed, 0.0, tuning.physics.reel_force * step)


# The line is tight and sits on something that does not give: the world, a post or a Warden. A rope that already
# swings the ball counts as tight until it hangs through by SWING_TENSION_MARGIN.
static func swings(kit, origin: Vector3, already: bool) -> bool:
	if kit == null or not kit.hooked or kit.mounted or kit.line_state != LINE_LATCHED:
		return false
	if kit.on_body and not (anchor_line(kit.anchor_body) or pole_line(kit)):
		return false
	return origin.distance_to(kit.anchor) >= kit.rope - (SWING_TENSION_MARGIN if already else SWING_TIGHT_M)


static func anchor_line(body) -> bool:
	return is_instance_valid(body) and body.is_in_group(ANCHOR_GROUP)


# A pilot's own pole is a sling, not a place to hang: it pulls the ball in and lets go by itself
# as the ball passes, faster and with lift. Passed wide, the line swings the ball round instead.
static func _ride_sling(kit, tuning, pull: bool, aim: Basis, body_state, step: float) -> void:
	var to_anchor: Vector3 = kit.anchor - body_state.transform.origin
	var dist := to_anchor.length()
	if _line_cut(body_state.get_space_state(), body_state.transform.origin, kit.anchor):
		kit.drop_line()
		return
	var v: Vector3 = body_state.linear_velocity
	var closing := v.dot(to_anchor / maxf(dist, 0.001))
	if kit.sling_closing and (dist <= SLING_NEAR or (closing <= 0.0 and dist <= SLING_WIDE)):
		var stood = kit.anchor_body.get("out")
		var out: Vector3 = stood if stood is Vector3 else Vector3.UP
		var speed := pass_speed(v.length(), tuning.physics.jump_speed)
		if out.y < WALKABLE_Y:
			v = mount_exit_direction(out, aim, kit.hemmed_in) * speed
		else:
			var flat := Vector3(v.x, 0.0, v.z)
			var ahead := flat.normalized() if flat.length() > 0.5 else _flat_forward(aim, v)
			v = Vector3(ahead.x * speed, maxf(v.y, SLING_LIFT), ahead.z * speed)
		body_state.linear_velocity = v
		kit.facts.append(["vault_kicked", [body_state.transform.origin, v.length()]])
		kit.drop_line(SLING)
		return
	kit.sling_closing = kit.sling_closing or closing > 1.0
	if pull and closing > 0.0 or pull and dist > SLING_WIDE:
		_winch_body(kit, tuning, body_state, step, MIN_ROPE)
	_ride(kit, tuning, false, body_state, step, Vector3.ZERO, MIN_ROPE)


# Something solid stands between the ball and its pole. Pulling on would press the ball against it.
static func _line_cut(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + to.direction_to(from) * 0.1, WORLD_MASK)).is_empty()


static func _ride_pole(kit, tuning, intent, body_state, step: float) -> void:
	var body = kit.anchor_body
	kit.pole_time += step
	if kit.pole_time >= POLE_BRACE + POLE_SNAP:
		var away: Vector3 = body_state.transform.origin - body.global_position
		if away.length() > 0.01:
			body_state.linear_velocity += away.normalized() * POLE_KICK
		kit.drop_line("brace")
		return
	var carried: Vector3 = body.velocity if body is CharacterBody3D else Vector3.ZERO
	_ride(kit, tuning, intent.harpoon_held, body_state, step, carried, pole_rope(body))


static func pole_line(kit) -> bool:
	return kit.on_body and kit.grip == "pole" and kit.line_state == LINE_LATCHED and not anchor_line(kit.anchor_body)


static func pole_exit(v: Vector3, to_body: Vector3, share: float) -> Vector3:
	var across := v - to_body * v.dot(to_body)
	var out := v + across * share
	if out.length() > POLE_EXIT_CAP:
		out = out.normalized() * maxf(v.length(), POLE_EXIT_CAP)
	return out


static func swing_sling_velocity(v: Vector3, to_anchor: Vector3, rope: float, share := SWING_APEX_IMPULSE,
		min_speed := SWING_APEX_MIN_SPEED, tension_margin := SWING_TENSION_MARGIN) -> Vector3:
	var dist := to_anchor.length()
	if dist < 0.01 or share <= 0.0:
		return v
	# Gate apex tangential boost by radial tension (line taut or pulling outward against tether).
	var dir := to_anchor / dist
	var radial_out := -v.dot(dir)
	var taut := dist >= maxf(MIN_ROPE, rope) - tension_margin
	if not taut and radial_out <= 0.25:
		return v
	var across := v - dir * v.dot(dir)
	if across.length() < min_speed:
		return v
	var out := v + across * share + Vector3.UP * (across.length() * share * 0.12)
	if out.length() > POLE_EXIT_CAP:
		out = out.normalized() * maxf(v.length(), POLE_EXIT_CAP)
	return out


static func pole_bracing(kit) -> bool:
	return pole_line(kit) and kit.pole_time >= POLE_BRACE


static func pole_rope(body) -> float:
	var r = body.get("radius")
	return maxf(Tuning.ANCHOR_MIN_ROPE, (float(r) if r != null else 0.0) + Tuning.RADIUS + POLE_CLEAR)


static func _ride(kit, tuning, pull: bool, body_state, step: float, carried: Vector3, floor_rope: float) -> void:
	var to_anchor: Vector3 = kit.anchor - body_state.transform.origin
	var dist := to_anchor.length()
	if dist < 0.001:
		return
	var dir := to_anchor / dist
	if pull:
		_winch_body(kit, tuning, body_state, step, floor_rope)
		if kit.on_body:
			_arrive(tuning, body_state, step, dir, dist, carried, floor_rope)
	if dist <= kit.rope:
		return
	var v: Vector3 = body_state.linear_velocity
	var outward := -(v - carried).dot(dir)
	if outward > 0.0:
		v += dir * outward
	v += dir * (dist - kit.rope) * tuning.physics.rope_spring
	body_state.linear_velocity = v


# A pulled ball comes to rest beside its anchor with a brake this many times the pull. Without a limit the last metres,
# or a wheel that comes nearer by itself, struck the ball by 3 m/s in one step.
const ARRIVE_BRAKE := 3.0


static func _arrive(tuning, body_state, step: float, dir: Vector3, dist: float, carried: Vector3, floor_rope := Tuning.ANCHOR_MIN_ROPE) -> void:
	var v: Vector3 = body_state.linear_velocity
	var closing := (v - carried).dot(dir)
	var pull: float = tuning.physics.reel_force
	var cap := sqrt(2.0 * pull * maxf(0.0, dist - floor_rope))
	if closing > cap:
		body_state.linear_velocity = v - dir * minf(closing - cap, ARRIVE_BRAKE * pull * step)


static func _follow(kit, tuning, origin: Vector3) -> bool:
	var body = kit.anchor_body
	if not is_instance_valid(body) or not body.is_inside_tree() or (body.has_method("is_dead") and body.is_dead()):
		kit.drop_line("body_died")
		return false
	kit.anchor = body.global_position + kit.anchor_offset
	if kit.line_state == LINE_LATCHED and anchor_line(body):
		kit.anchor = body.anchor_point(kit.anchor)
	var dist := origin.distance_to(kit.anchor)
	if dist > BREAK_STRETCH * tuning.physics.rope_range:
		kit.drop_line("out_of_reach")
		return false
	if kit.line_state == LINE_LATCHED and not anchor_line(body) and not kit.grip in ["pole", "flail"]:
		var radius = body.get("radius")
		var centre_dist := origin.distance_to(body.global_position)
		if centre_dist <= MIN_ROPE + Tuning.RADIUS + (float(radius) if radius != null else 0.0):
			kit.drop_line("passed")
			return false
	return true


static func _winch_body(kit, tuning, body_state, step: float, stop := 0.0) -> void:
	var to_anchor: Vector3 = kit.anchor - body_state.transform.origin
	var dist := to_anchor.length()
	if dist < 0.001:
		return
	var dir := to_anchor / dist
	var v: Vector3 = body_state.linear_velocity
	if dist > stop:
		var gain := clampf(tuning.physics.reel_speed - v.dot(dir), 0.0, tuning.physics.reel_force * step)
		v += dir * gain
	kit.rope = maxf(maxf(MIN_ROPE, stop), minf(kit.rope, dist))
	body_state.linear_velocity = v


static func _haul(kit, tuning, intent, body_state, step: float) -> void:
	kit.smash_left -= step
	if kit.smash_left <= 0.0:
		kit.drop_line("timeout")
		return
	if intent.jump_pressed or intent.boost_pressed or intent.movement_pressed:
		kit.drop_line()
		return
	var to_anchor: Vector3 = kit.anchor - body_state.transform.origin
	var dist := to_anchor.length()
	if dist < 0.001:
		return
	var dir := to_anchor / dist
	var v: Vector3 = body_state.linear_velocity
	var speed := maxf(v.length(), kit.smash_floor)
	v = dir * speed
	kit.rope = minf(kit.rope, dist)
	kit.line_closing = speed
	body_state.linear_velocity = v


static func _steepest_face(body_state, mask := WORLD_MASK, reach_scale := 1.0) -> Dictionary:
	return _steepest_face_at(body_state.get_space_state(), body_state.transform.origin, mask, reach_scale)


static func _steepest_face_at(space: PhysicsDirectSpaceState3D, origin: Vector3, mask := WORLD_MASK, reach_scale := 1.0) -> Dictionary:
	var reach: float = Tuning.RADIUS + FACE_REACH * reach_scale
	var best := {}
	var flattest := 2.0
	for i in FACE_RAYS:
		var angle := TAU * float(i) / float(FACE_RAYS)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var hit: Dictionary = space.intersect_ray(
			PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, mask))
		if hit.is_empty():
			continue
		var tilt: float = absf((hit["normal"] as Vector3).y)
		if tilt >= FACE_MAX_TILT or tilt >= flattest:
			continue
		flattest = tilt
		best = {"normal": hit["normal"], "point": hit["position"]}
	return best


static func _flat_forward(aim: Basis, velocity: Vector3) -> Vector3:
	var dir: Vector3 = -aim.z
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		return dir.normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD


static func bank_exit(v_in: float, anchor_to_ball: Vector3, aim: Basis, kit) -> Vector3:
	var speed := maxf(v_in, minf(LAUNCH_CEILING, maxf(v_in, 13.0) * 1.25 + 4.0))
	return eject_direction(anchor_to_ball, aim) * (speed + mass_room(kit, speed))


# `away` is a ball the pack is attacking. Looking into a sloped face aims the
# launch up it and drops the ball back, so that launch leaves the face instead.
static func mount_exit_direction(normal: Vector3, aim: Basis, away := false) -> Vector3:
	if normal.y < WALKABLE_Y:
		var out := Vector3(normal.x, 0.0, normal.z).normalized()
		if away and normal.y > 0.0 and (-aim.z).dot(out) < INTO_FACE:
			return (out + Vector3.UP * 0.65).normalized()
		# Along a face that leans over the ball, a look straight at it points into the ground.
		return eject_direction(out if normal.y < 0.0 and out != Vector3.ZERO else normal, aim)
	var flat := Vector3(-aim.z.x, 0.0, -aim.z.z)
	flat = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	return flat * cos(deg_to_rad(12.0)) + Vector3.UP * sin(deg_to_rad(12.0))


static func mount_outpost(kit, state, at: Vector3, normal: Vector3, speed: float) -> void:
	_kit_enter_mounted(kit, at + normal * MOUNT_OFFSET, at, normal, speed, false, Vector2.ZERO, Vector3.ZERO)
	kit.mount_planted = false
	kit.sprinting = false
	state.air_actions = 1


# AugmentKit preloads Augments, so these transition delegates isolate the cyclic-boundary kit calls.
static func _kit_enter_rolling(kit: RefCounted) -> void:
	@warning_ignore("unsafe_method_access")
	kit.enter_rolling()


static func _kit_enter_gliding(kit: RefCounted) -> void:
	@warning_ignore("unsafe_method_access")
	kit.enter_gliding()


static func _kit_enter_slamming(kit: RefCounted, fall: float, velocity: Vector3) -> void:
	@warning_ignore("unsafe_method_access")
	kit.enter_slamming(fall, velocity)


static func _kit_enter_planted(kit: RefCounted, time: float, at: Vector3, normal: Vector3, exit_velocity: Vector3) -> void:
	@warning_ignore("unsafe_method_access")
	kit.enter_planted(time, at, normal, exit_velocity)


static func _kit_enter_mounted(kit: RefCounted, point: Vector3, face: Vector3, normal: Vector3, banked: float,
		rolls: bool, keys: Vector2, along: Vector3) -> void:
	@warning_ignore("unsafe_method_access")
	kit.enter_mounted(point, face, normal, banked, rolls, keys, along)


static func _kit_attach_body(kit: RefCounted, body: Node3D, anchor_pt: Vector3, offset: Vector3, normal: Vector3, rope_len: float) -> void:
	@warning_ignore("unsafe_method_access")
	kit.attach_body(body, anchor_pt, offset, normal, rope_len)


static func _kit_attach_world(kit: RefCounted, anchor_pt: Vector3, normal: Vector3, rope_len: float) -> void:
	@warning_ignore("unsafe_method_access")
	kit.attach_world(anchor_pt, normal, rope_len)


static func _kit_commit_line_smash(kit: RefCounted, max_s: float, speed: float) -> void:
	@warning_ignore("unsafe_method_access")
	kit.commit_line_smash(max_s, speed)
