extends RefCounted

# Drives the real chase camera past a place, one picture at a time, and measures what a player would
# have on the screen. The arms tick at the physics rate and the picture at its own, as in the game.
# Nothing here knows what the rock is made of: every figure is read from the solid world.

const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const State := preload("res://src/movement/ball_state.gd")
const PHYSICS_HZ := 90.0
const WARM_S := 0.25
const ROLL_S := 0.8
const ASPECT := 16.0 / 9.0
const NEAR_M := 2.5
const SPOTS := 40
const COVER_EVERY := 6
const ROCK_M := 30.0
const GRID := 129
# From 50 degrees on a slope is a wall.
const WALL_STEEP := 1.19
const WALL_FEEL := 0.3
const WALL_FOOT := 1.5
# A bank the lens may stand in: so high over the ball's foot and so steep within the lens' reach, 23 degrees.
const BANK_HIGH := 1.5
const BANK_STEEP := 0.42
# So far down the player may look with the lens in a bank, and so much of the ball is in sight from there: up to 30
# degrees up, and up to 40. Higher up the ball leaves the picture on level ground too. A lens this far under the ball's middle would be under the world.
const BANK_LOOK := -0.11
const BANK_BALL := 0.75
const BANK_BALL_HIGH := 0.5
const BANK_UNDER := 1.5
# Two pictures at 60 Hz: so long the lens may take through the ground before the ball is in sight again.
const PASS_S := 0.034
# How long the lens may take from the rock of a wall to its usual height.
const OUT_S := 0.25
const QUICK := 18.0


class Ball:
	var at := Vector3.ZERO
	var state := State.new()

	func shown_position() -> Vector3:
		return at


var space: PhysicsDirectSpaceState3D
var floor_at: Callable
# How high a drawn roof hangs, where there is one.
var roof_at := Callable()
var rig: Chase
# A planted fault: the arm's own place is used and the final picture pass never runs.
var plain_arm := false
# A planted fault: the lens stands where the whole ball fits, whatever the ground is like.
var whole_ball := false
# The ball flies where the ground falls away under it, as in the game. Otherwise it stays on the ground.
var leaves := false
# Seconds a pass takes before and after its place, together.
var roll_s := ROLL_S
# A planted fault: the lens never goes under the ground, not even behind the edge of a drop.
var stays_over := false
# A planted fault: the camera is told the ground lies this much higher than it does.
var told_up := 0.0
# A planted fault: every picture forgets where the lens was, so nothing eases a step.
var no_ease := false
var _coming_out := 0.0
# How much of the ball was in sight when the lens was last over a bank.
var _shown_over := 1.0
# A planted fault: the lens stands this much lower than the camera placed it.
var sinks := 0.0
var _ball := Ball.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()
var _shell := PhysicsShapeQueryParameters3D.new()
var _opened := false


func _init(parent: Node3D, ground: Callable, lens: Script = Chase) -> void:
	floor_at = ground
	space = parent.get_world_3d().direct_space_state
	rig = lens.new()
	parent.add_child(rig)
	rig.set_process(false)
	rig.setup(_ball, Tuning.new())
	rig.cam.make_current()
	_ray.collision_mask = 1
	_ray.hit_back_faces = false
	_sweep.shape = rig.arm.shape
	_sweep.collision_mask = rig.arm.collision_mask
	_shell.shape = SphereShape3D.new()
	_shell.shape.radius = 0.9
	_shell.collision_mask = 1


# Rock as the parks have it: heights on a 2 m grid, along z. The wall curves up out of the floor with
# `bend` metres of radius and then climbs at `steep` degrees.
static func valley(parent: Node3D, width: float, steep: float, bend: float) -> Dictionary:
	var slope := deg_to_rad(steep)
	var data := PackedFloat32Array()
	for z in GRID:
		for x in GRID:
			var out := maxf(absf((x - GRID / 2) * 2.0) - width / 2.0, 0.0)
			data.append(bend - sqrt(bend * bend - out * out) if out < bend * sin(slope)
				else minf(bend * (1.0 - cos(slope)) + (out - bend * sin(slope)) * tan(slope), ROCK_M))
	var ground := func(x: float, z: float) -> float:
		var at := Vector2(x, z) / 2.0 + Vector2.ONE * (GRID / 2)
		var cell := Vector2i(at.floor()).clampi(0, GRID - 2)
		var f := at - Vector2(cell)
		var k := cell.y * GRID + cell.x
		if f.x + f.y <= 1.0:
			return data[k] + (data[k + 1] - data[k]) * f.x + (data[k + GRID] - data[k]) * f.y
		return data[k + GRID + 1] + (data[k + GRID] - data[k + GRID + 1]) * (1.0 - f.x) + (data[k + 1] - data[k + GRID + 1]) * (1.0 - f.y)
	var body := StaticBody3D.new()
	var part := CollisionShape3D.new()
	var map := HeightMapShape3D.new()
	map.map_width = GRID
	map.map_depth = GRID
	map.map_data = data
	part.shape = map
	part.scale = Vector3(2, 1, 2)
	body.add_child(part)
	parent.add_child(body)
	return {"body": body, "ground": ground}


# 1 m from the foot of the valley's wall, or `up` metres high on it.
static func beside(ground: Callable, width: float, up := 0.0) -> Vector3:
	var x := width / 2.0 - 2.0
	while up > 0.0 and ground.call(x, 0.0) < up:
		x += 0.1
	return Vector3(x, float(ground.call(x, 0.0)) + 1.0, 0.0)


static func tally() -> Dictionary:
	return {"frames": 0, "seen": 0.0, "least": 1.0, "lost": 0, "cut": 0, "rock": 0, "opened": 0, "jump_m": 0.0, "jump_deg": 0.0, "jumps": 0,
		"roof": 0, "cover": 0.0, "near": INF, "big": 0.0, "worst": ""}


# One pass along the wall with the view held at `bearing`, or turned at `turn` radians a second.
func pass_by(at: Vector3, wall: Vector3, bearing: float, pitch: float, hz: int, speed: float, out: Dictionary, turn := 0.0) -> void:
	var way := wall.cross(Vector3.UP).normalized()
	var back := minf(_free(at, -way, speed * (WARM_S + roll_s * 0.5)), speed * (WARM_S + roll_s * 0.5))
	var ahead := minf(_free(at, way, speed * roll_s * 0.5), speed * roll_s * 0.5)
	var length := (back + ahead) / speed if speed > 0.0 else WARM_S + roll_s * 0.5
	var from := at - way * back
	var step := 1.0 / hz
	_ball.at = _on_floor(from, at.y)
	_ball.state.velocity = way * speed
	_ball.state.grounded = true
	rig.snap(-wall.rotated(Vector3.UP, bearing), pitch)
	rig.arm.spring_length = Chase.REST_ARM
	var physics := 1.0
	var before := Vector3.INF
	var seen_at := Vector3.ZERO
	var shown := Vector3.INF
	var gravity := Tuning.new().f("gravity")
	var falls := 0.0
	for tick in int(length * hz):
		var now := tick * step
		var next := from + way * speed * now
		next = _on_floor(next, float(floor_at.call(next.x, next.z)) + 1.0 if leaves else _ball.at.y)
		if leaves:
			# On the ground the ball falls as fast as the ground does, and where that falls away faster it flies.
			falls -= gravity * step
			if _ball.at.y + falls * step > next.y:
				next.y = _ball.at.y + falls * step
			else:
				falls = minf((next.y - _ball.at.y) / step, 0.0) if tick > 0 else 0.0
			_ball.state.velocity.y = falls
		_ball.at = next
		rig.yaw += turn * step
		physics += step * PHYSICS_HZ
		if physics >= 1.0:
			physics = fmod(physics, 1.0)
			_tick_arm()
		if no_ease:
			rig.forget_lens()
		rig._process(step)
		_opened = false
		if not plain_arm:
			rig.frame_pod(_told, _on_cut, shown)
		if stays_over:
			var eye := rig.cam.global_position
			rig.cam.global_position.y = maxf(eye.y, float(floor_at.call(eye.x, eye.z)) + rig.CAM_FLOOR_CLEARANCE)
		shown = rig.cam.global_position - _ball.at
		var local: Vector3 = rig.cam.global_basis.inverse() * -shown
		if now >= WARM_S and before.is_finite():
			_judge(out, before, local, seen_at, tick, "at=%s wall=%s bearing=%d pitch=%.2f hz=%d speed=%d" % [
				_ball.at.snapped(Vector3.ONE * 0.1), wall.snapped(Vector3.ONE * 0.01), roundi(rad_to_deg(bearing)), pitch, hz, speed])
		before = local
		seen_at = local.normalized()


# The view rises evenly from `bottom` to `top` at `pace` degrees a second, and comes back if `back`. Answers the lowest lens over
# the ground, the most the lens' height and the picture's width change per degree, the fastest move of the picture
# against the ball and, by whole five degrees of the way up, what is on the screen.
func rise(at: Vector3, wall: Vector3, bearing: float, hz: int, speed: float, bottom := 0.0, top := 85.0, pace := 45.0, back := true) -> Dictionary:
	var out := {"low": INF, "height_rate": 0.0, "wide_rate": 0.0, "pace": 0.0, "rock": 0, "aim": 0.0, "frames": 0, "steps": [], "where": "", "fast": ""}
	var way := wall.cross(Vector3.UP).normalized()
	var step := 1.0 / hz
	var lasts := WARM_S + (top - bottom) / pace * (2.0 if back else 1.0)
	var from := at - way * speed * lasts * 0.5
	_ball.at = _on_ground(from, at.y)
	_ball.state.velocity = way * speed
	_ball.state.grounded = true
	rig.snap(-wall.rotated(Vector3.UP, bearing), deg_to_rad(bottom))
	var physics := 1.0
	var shown := Vector3.INF
	var before := Vector3.INF
	var told := {}
	var last := Vector3.ZERO
	var was := _ball.at
	var settle := 0.0
	for tick in int(lasts * hz):
		var now := tick * step
		_ball.at = _on_ground(from + way * speed * now, _ball.at.y)
		var jumped := absf(_ball.at.y - was.y) > 1.5 * speed * step + 0.01
		if jumped:
			settle = 0.3
		settle -= step
		was = _ball.at
		var turned := bottom + clampf(now - WARM_S, 0.0, lasts) * pace
		var degrees := turned if turned <= top else maxf(2.0 * top - turned, bottom)
		rig.pitch = deg_to_rad(degrees)
		physics += step * PHYSICS_HZ
		if physics >= 1.0:
			physics = fmod(physics, 1.0)
			_tick_arm()
		if no_ease:
			rig.forget_lens()
		rig._process(step)
		var aim := rig.cam.global_basis
		var sight := rig.cam.sight.global_transform
		if not plain_arm:
			rig.frame_pod(_told, _on_cut, shown)
		if whole_ball:
			rig.cam.global_position = _ball.at + rig.cam.global_basis * Vector3(0.0, 0.42, 1.0 / tan(deg_to_rad(rig.cam.fov) * 0.5)) * 4.6
		if not aim.is_equal_approx(rig.cam.global_basis) or sight != rig.cam.sight.global_transform:
			out.aim += 1
		var eye := rig.cam.global_position
		shown = eye - _ball.at
		var local := rig.cam.global_basis.inverse() * -shown
		_coming_out -= step
		var over := _over(eye)
		if now >= WARM_S and before.is_finite():
			out.frames += 1
			if over < out.low:
				out.low = over
				out.where = "%.0f deg, ball %s" % [degrees, _ball.at.snapped(Vector3.ONE * 0.1)]
			if in_rock(eye):
				out.rock += 1
			out.height_rate = maxf(out.height_rate, absf(shown.y - last.x) / (pace * step))
			out.wide_rate = maxf(out.wide_rate, absf(rig.cam.fov - last.y) / (pace * step))
			if settle <= 0.0 and local.distance_to(before) * hz > out.pace:
				out.pace = local.distance_to(before) * hz
				out.fast = "ball %s, %.0f deg %s to %s" % [_ball.at.snapped(Vector3.ONE * 0.1), degrees, before.snapped(Vector3.ONE * 0.01), local.snapped(Vector3.ONE * 0.01)]
			var five := roundi(degrees / 5.0) * 5
			if turned <= top and absf(degrees - five) < pace * step and not told.has(five):
				told[five] = true
				out.steps.append([five, shown.y, rig.cam.fov, _share(eye, tan(deg_to_rad(rig.cam.fov) * 0.5)), shown.length()])
		before = local
		last = Vector3(shown.y, rig.cam.fov, 0.0)
	return out


# The ball goes straight from one place to another with the view held. Answers the lens' lowest place over the ground
# and highest over the ball, the fastest move of the picture and how many are over QUICK, the least share of the ball in sight
# and the last one, how long after its start less than half of it was in sight, how far the ball reaches over the
# crosshair at the end, how often the lens changes sides and how far it goes back the way it came. The view may swing.
func roll(from: Vector3, to: Vector3, speed: float, look: Vector3, pitch: float, hz: int, swing := 0.0) -> Dictionary:
	var side := 0.0
	var out := {"flips": 0, "low": INF, "high": -INF, "pace": 0.0, "least": 1.0, "end": 0.0, "over": 0.0, "far": 0.0, "fast": "", "quick": 0, "lost_s": 0.0, "hop": 0.0, "covers": 0.0}
	var way := (to - from).normalized()
	var step := 1.0 / hz
	_ball.at = from
	_ball.state.velocity = way * speed
	_ball.state.grounded = true
	rig.snap(look, pitch)
	var physics := 1.0
	var shown := Vector3.INF
	var before := Vector3.INF
	var went := Vector3.ZERO
	for tick in int((WARM_S * 2.0 + (from.distance_to(to) / speed + 0.5 if speed > 0.0 else 1.0)) * hz):
		var gone := maxf(tick * step - WARM_S * 2.0, 0.0) * speed
		_ball.at = from + way * minf(gone, from.distance_to(to))
		if swing > 0.0:
			rig.yaw = atan2(-look.x, -look.z) + swing * sin(TAU * tick * step * 0.8)
		if gone >= from.distance_to(to):
			_ball.state.velocity = Vector3.ZERO
		physics += step * PHYSICS_HZ
		if physics >= 1.0:
			physics = fmod(physics, 1.0)
			_tick_arm()
		if no_ease:
			rig.forget_lens()
		rig._process(step)
		rig.frame_pod(_told, _on_cut, shown)
		rig.cam.global_position.y -= sinks
		var eye := rig.cam.global_position
		shown = eye - _ball.at
		var local := rig.cam.global_basis.inverse() * -shown
		if tick * step >= WARM_S and before.is_finite():
			_coming_out -= step
			out.low = minf(out.low, _over(eye))
			out.high = maxf(out.high, shown.y)
			out.end = _share(eye, tan(deg_to_rad(rig.cam.fov) * 0.5))
			out.least = minf(out.least, out.end)
			out.over = shown.y
			out.far = shown.length()
			if gone > 0.0 and out.end < 0.5:
				out.lost_s = gone / speed
			# How far the ball reaches over the middle of the picture, in degrees: there the player cannot see what they aim at.
			out.covers = rad_to_deg(asin(minf(Tuning.RADIUS / shown.length(), 1.0)) - (-rig.cam.global_basis.z).angle_to(-shown))
			# A hop: from one picture to the next the lens goes back the way it came.
			var step_now := local - before
			if went.dot(step_now) < 0.0:
				out.hop = maxf(out.hop, minf(went.length(), step_now.length()))
			went = step_now
			if local.distance_to(before) * hz > QUICK:
				out.quick += 1
			if absf(local.x) > 0.3 and signf(local.x) != side:
				out.flips += int(side != 0.0)
				side = signf(local.x)
			if local.distance_to(before) * hz > out.pace:
				out.pace = local.distance_to(before) * hz
				out.fast = "ball %s, lens %s to %s" % [_ball.at.snapped(Vector3.ONE * 0.1), before.snapped(Vector3.ONE * 0.1), local.snapped(Vector3.ONE * 0.1)]
		before = local
	return out


# How high the lens stands over the ground. In the rock behind a wall, which the game does not draw from there, it
# may stand anywhere, and it comes out of there as it goes: then the answer is INF.
func _over(eye: Vector3) -> float:
	var over := eye.y - float(floor_at.call(eye.x, eye.z))
	var bank := _bank_behind(eye)
	if over >= Chase.CAM_FLOOR_CLEARANCE - 0.05:
		if bank:
			_coming_out = maxf(_coming_out, PASS_S)
			_shown_over = _share(eye, tan(deg_to_rad(rig.cam.fov) * 0.5))
		return over
	if _wall_between(eye) or bank and _bank_shows(eye):
		_coming_out = OUT_S
	return INF if _coming_out > 0.0 else over


# Whether the ground between the ball and WALL_FOOT behind the lens climbs as steeply as a wall anywhere, felt every
# quarter of a metre. A wall's foot is part of it.
func _wall_between(eye: Vector3) -> bool:
	var way := Vector2(eye.x - _ball.at.x, eye.z - _ball.at.z)
	way += way.normalized() * WALL_FOOT
	var steps := ceili(way.length() / 0.25)
	for i in steps + 1:
		var x := _ball.at.x + way.x * i / maxf(steps, 1.0)
		var z := _ball.at.z + way.y * i / maxf(steps, 1.0)
		var slope := Vector2(float(floor_at.call(x + WALL_FEEL, z)) - float(floor_at.call(x - WALL_FEEL, z)),
			float(floor_at.call(x, z + WALL_FEEL)) - float(floor_at.call(x, z - WALL_FEEL))) / (2.0 * WALL_FEEL)
		if slope.length() >= WALL_STEEP:
			return true
	return false


# Whether the ground behind the ball climbs as a bank the lens may stand in, with the view up.
func _bank_behind(eye: Vector3) -> bool:
	if -rig.cam.global_basis.z.y < BANK_LOOK:
		return false
	var way := Vector2(eye.x - _ball.at.x, eye.z - _ball.at.z).normalized()
	var climb := 0.0
	var steep := 0.0
	for i in 9:
		var x := _ball.at.x + way.x * (i + 0.5)
		var z := _ball.at.z + way.y * (i + 0.5)
		climb = maxf(climb, float(floor_at.call(x, z)) - float(floor_at.call(_ball.at.x, _ball.at.z)))
		steep = maxf(steep, Vector2(float(floor_at.call(x + 1.0, z)) - float(floor_at.call(x - 1.0, z)), float(floor_at.call(x, z + 1.0)) - float(floor_at.call(x, z - 1.0))).length() / 2.0)
	return climb >= BANK_HIGH and steep >= BANK_STEEP


# Whether the ball is in sight of a lens in the bank, as much as the player is owed at this angle or as it was before
# the lens went in.
func _bank_shows(eye: Vector3) -> bool:
	var look := asin(clampf(-rig.cam.global_basis.z.y, -1.0, 1.0))
	if eye.y < _ball.at.y - BANK_UNDER:
		return false
	var owed := BANK_BALL if look <= deg_to_rad(30.5) else BANK_BALL_HIGH
	return look > deg_to_rad(40.5) or _share(eye, tan(deg_to_rad(rig.cam.fov) * 0.5)) >= minf(owed, _shown_over)


func _told(x: float, z: float) -> float:
	return float(floor_at.call(x, z)) + told_up


func _judge(out: Dictionary, before: Vector3, local: Vector3, seen_at: Vector3, tick: int, label: String) -> void:
	var eye := rig.cam.global_position
	var half := tan(deg_to_rad(rig.cam.fov) * 0.5)
	out.frames += 1
	var share := _share(eye, half)
	out.seen += share
	if share < 0.5:
		out.lost += 1
	var axis := -local.z
	if axis <= Tuning.RADIUS or absf(local.y) + Tuning.RADIUS > axis * half * 1.04 or absf(local.x) + Tuning.RADIUS > axis * half * ASPECT * 1.04:
		out.cut += 1
	var buried := in_rock(eye)
	if buried:
		out.rock += 1
	if _opened:
		out.opened += 1
	if roof_at.is_valid() and eye.y > float(roof_at.call(eye.x, eye.z)):
		out.roof += 1
	var jump := local.distance_to(before)
	var turn := rad_to_deg(seen_at.angle_to(local.normalized()))
	if share < out.least or buried and out.worst == "":
		out.worst = "%s eye=%s share=%.2f rock=%s" % [label, eye.snapped(Vector3.ONE * 0.1), share, buried]
	out.least = minf(out.least, share)
	if jump > out.jump_m:
		out["jump_at"] = label
	out.jump_m = maxf(out.jump_m, jump)
	out.jump_deg = maxf(out.jump_deg, turn)
	if jump > 0.5:
		out.jumps += 1
	out.near = minf(out.near, local.length())
	out.big = maxf(out.big, Tuning.RADIUS / (maxf(axis, 0.1) * half))
	if tick % COVER_EVERY == 0:
		out.cover = maxf(out.cover, _cover(eye, half))


func _tick_arm() -> void:
	var arm := rig.arm
	_sweep.transform = Transform3D(Basis.IDENTITY, arm.global_position)
	_sweep.motion = arm.global_basis.z * arm.spring_length
	var free := space.cast_motion(_sweep)
	var reach := arm.spring_length if free.is_empty() else free[0] * arm.spring_length
	arm.rest.position = Vector3.BACK * maxf(0.0, reach - (arm.margin if reach < arm.spring_length else 0.0))
	_sweep.motion = Vector3.ZERO


func _free(at: Vector3, way: Vector3, reach: float) -> float:
	if reach <= 0.0:
		return 0.0
	_shell.transform.origin = at + Vector3.UP * 0.25
	_shell.motion = way * reach
	var free := space.cast_motion(_shell)
	return reach if free.is_empty() else free[0] * reach


func _on_floor(at: Vector3, height: float) -> Vector3:
	_ray.from = Vector3(at.x, height + 2.0, at.z)
	_ray.to = Vector3(at.x, height - 6.0, at.z)
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		return Vector3(at.x, height, at.z)
	_ball.state.contact_normal = hit.normal
	# On a slope the shell rests along the slope's own way out, straight over this point.
	return (hit.position as Vector3) + Vector3.UP * minf((Tuning.RADIUS + 0.02) / maxf((hit.normal as Vector3).y, 0.2), 4.0)


# On a step too high for the ball to feel its way up, it lies on top and never inside.
func _on_ground(at: Vector3, height: float) -> Vector3:
	var on := _on_floor(at, height)
	var ground := float(floor_at.call(at.x, at.z))
	return on if on.y >= ground + 0.5 else Vector3(at.x, ground + Tuning.RADIUS, at.z)


func rest_on(at: Vector3) -> Vector3:
	return _on_floor(at, at.y)


# The share of the ball's face that is on the screen with nothing solid before it. The spots lie evenly over
# the face in a sunflower, so a lens two centimetres on never changes it by more than a spot or two.
func _share(eye: Vector3, half: float) -> float:
	var axes := rig.cam.global_basis
	var seen := 0
	for k in SPOTS:
		var out := 0.92 * sqrt((k + 0.5) / SPOTS)
		var spot := _ball.at + (axes.x * cos(TAU * 0.618034 * k) + axes.y * sin(TAU * 0.618034 * k)) * out
		var local := axes.inverse() * (spot - eye)
		if local.z > -0.05 or absf(local.y) > -local.z * half or absf(local.x) > -local.z * half * ASPECT:
			continue
		_ray.from = eye
		_ray.to = spot
		if space.intersect_ray(_ray).is_empty():
			seen += 1
	return float(seen) / SPOTS


# A skin met from its front on the way out and never on the way back has the eye behind it.
func in_rock(eye: Vector3) -> bool:
	if eye.y < float(floor_at.call(eye.x, eye.z)):
		return true
	return _fronts(_ball.at, eye) != _fronts(eye, _ball.at)


func _fronts(from: Vector3, to: Vector3) -> int:
	var way := (to - from).normalized() * 0.02
	_ray.to = to
	var count := 0
	while count < 12:
		_ray.from = from
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			return count
		count += 1
		from = (hit.position as Vector3) + way
		if (to - from).dot(way) <= 0.0:
			return count
	return count


# The largest share of the picture one solid takes from closer than NEAR_M. The floor does not count.
func _cover(eye: Vector3, half: float) -> float:
	var axes := rig.cam.global_basis
	var shares := {}
	for y in 9:
		for x in 16:
			var way := axes * Vector3(((x + 0.5) / 8.0 - 1.0) * half * ASPECT, ((y + 0.5) / 4.5 - 1.0) * half, -1.0)
			_ray.from = eye
			_ray.to = eye + way.normalized() * NEAR_M
			var hit := space.intersect_ray(_ray)
			if not hit.is_empty() and (hit.normal as Vector3).y < 0.7:
				shares[hit.collider_id] = shares.get(hit.collider_id, 0) + 1
	return 0.0 if shares.is_empty() else float(shares.values().max()) / 144.0


func _on_cut(_eye: Vector3, _at: Vector3, depth: float) -> void:
	_opened = _opened or depth > -0.3
