extends RefCounted

# A current, in metres relative to the foot of the spillway. Leave either
# bank and gravity takes over. Only the idle pickup reaches beyond the banks.
const APRON := -38.0
# The wreck comes down alone in the picture. Only then the next choice shows.
var reveal_in := 1.5
# Over a crest the yard first lies still: the wreck comes down, then the river. A channel fills at once.
const STILL := 2.6
var still := 0.0
var foot: Vector3
var axis: String
var profile: String
var width: float
var gate_width: float
var taper_start: float
var taper_run: float
var bend: float
var rise: float
var fall: float
var run: float
var lift: float
var spill: float
var pickup: float
var objective := ""
var _ground := Callable()
var _idle := 0.0
var _collecting := false
var _climbed := false
var _entered := false
var _run_up := false
var _carrying := false
var _behind_s := 0.0
var _was_past := INF
var _came_past := false
var _line_counts := true
# Where the exit line lies, along the stream from the foot.
var _line := INF
var _in_reach := false
var _dry_s := 0.0
# How far the net under the way out has the spray cover the picture.
var veil := 0.0
var _held_s := 0.0
var _round_s := 0.0
var _rounds := 0
# The arch whose card a ball gets that the water takes without one. -1: none.
var gives := -1
var _rig
var _spray: ColorRect
# How deep the water stands over its bed: on the crest at the gates, this far behind it, and in the pool at its end. A ball
# lies half in it and is never hidden.
const SILL_DEEP_M := 0.35
const STREAM_DEEP_M := 0.75
const POOL_DEEP_M := 0.9
const SILL_M := 14.0
# The pool is looked for this far past the point where the ball leaves.
const SHORE_REACH_M := 60.0
# A ball that got behind the arches without a card gets the nearest arch's, and the water takes it: at once where it
# crosses the exit line, this far past the arches, at any speed; PRESSED_S after it came past them if it presses on; and
# RESTED_S after it got there, or after the arches rose around it, whatever else it does. The line does not count for a ball
# that lay beyond it when they rose. Whoever steers back keeps the choice. The line reaches BESIDE_M past either bank, at
# any height. Beyond it no water carries a ball that has its card, so after DRY_S it leaves as it would at the river's end.
const EXIT_LINE_M := 19.0
const PRESSED_S := 2.2
const RESTED_S := 8.0
const BESIDE_M := 60.0
const DRY_S := 3.0
const VEIL_S := 0.8
const SLOW_MPS := 5.0
# On the apron something solid can stand in the stream, and the water would press a ball against it for good. After HELD_S
# below HELD_MPS with something solid downstream the water goes round it, back a little and toward the middle, no harder
# than it pushes anyway, until AHEAD_M are clear. It tries ROUND_S long, and as long again each time that was not enough.
const HELD_S := 0.5
const HELD_MPS := 1.0
const TOUCH_M := 0.6
const AHEAD_M := 4.0
const ROUND_S := 1.2
const ROUND_MPS := 9.0
const PUSH_MPS2 := 35.0
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const ExitNet := preload("res://src/world/park/exit_net.gd")


func _init(exit: Dictionary, cruise: float, rig, heading: Vector3, ground := Callable()) -> void:
	var row: Dictionary = exit["river"]
	var p: Array = row["foot"]
	foot = Vector3(p[0], p[1], p[2])
	axis = String(row.get("axis", "z"))
	profile = String(row.get("profile", "crest"))
	width = row["width_m"]
	gate_width = maxf(float(row.get("gate_width_m", width)), width)
	taper_start = maxf(float(row.get("taper_start_m", 0.0)), 0.0)
	taper_run = maxf(float(row.get("taper_run_m", 0.0)), 0.0)
	bend = float(row.get("bend_m", 0.0))
	rise = float(row.get("rise_m", 0.0))
	fall = float(row.get("fall_m", 0.0))
	run = row["run_m"]
	lift = float(row.get("lift_mps", 0.0))
	spill = maxf(row["spill_mps"], cruise * float(exit["speed_cruise"]))
	pickup = row["pickup_s"]
	objective = String(row.get("objective", ""))
	_line = run * 0.3 if profile == "channel" else 0.0
	if profile != "channel":
		still = STILL
		reveal_in = STILL
	_ground = ground
	_rig = rig
	if _rig != null:
		_rig.release_gates(self, heading)


func half_width_at(along: float) -> float:
	if gate_width <= width or taper_run <= 0.0:
		return width * 0.5
	var k := clampf((along - taper_start) / taper_run, 0.0, 1.0)
	return lerpf(gate_width, width, k) * 0.5


# The middle of the water's surface, in metres downstream of the foot and up from it. It starts `from_m` downstream, or on
# the crest of its bed if that lies further on, falls with its bed and never climbs, and where the bed climbs again it lies
# level behind it as a pool.
func sample_path(from_m := 0.0, step_m := 2.0) -> PackedVector2Array:
	var path := PackedVector2Array()
	if not _ground.is_valid():
		path.append(Vector2(0.0, STREAM_DEEP_M))
		path.append(Vector2(run + 10.0, STREAM_DEEP_M - fall))
		return path
	var beds := PackedFloat32Array()
	var crest := 0
	for i in ceili((run + SHORE_REACH_M) / step_m) + 1:
		beds.append(bed(i * step_m, 0.0, 0.0))
		if i * step_m < run * 0.5 and beds[i] > beds[crest] + 0.05:
			crest = i
	crest = maxi(crest, ceili(from_m / step_m))
	var low := crest
	for i in range(crest, beds.size()):
		if beds[i] < beds[low]:
			low = i
	var pool := beds[low] + POOL_DEEP_M
	for i in range(crest, beds.size()):
		var deep := lerpf(SILL_DEEP_M, STREAM_DEEP_M, clampf((i - crest) * step_m / SILL_M, 0.0, 1.0))
		if i > low and beds[i] >= pool:
			break
		path.append(Vector2(i * step_m, maxf(beds[i] + deep, pool) if i <= low else pool))
	for i in range(path.size() - 2, -1, -1):
		path[i].y = maxf(path[i].y, path[i + 1].y)
	return path


# How high the bed lies over the foot, this far downstream and to the side, or `dry` where nobody knows the ground.
func bed(along: float, side: float, dry: float) -> float:
	if profile != "channel" or not _ground.is_valid():
		return dry
	return float(_ground.call(foot.x + (along if axis == "x" else side), foot.z + (side if axis == "x" else along))) - foot.y


func clear() -> void:
	if is_instance_valid(_spray):
		var fade := _spray.create_tween()
		fade.tween_interval(0.12)
		fade.tween_property(_spray.material, "shader_parameter/wash", 0.0, 0.46)
		fade.tween_callback(_spray.queue_free)
	if is_instance_valid(_rig):
		_rig.reset_gates()


# Where the water leaves the park.
func way_out() -> Vector3:
	return foot + (Vector3.RIGHT if axis == "x" else Vector3.BACK) * run + Vector3.UP * (rise - fall)


# Whether the water had the ball on the last step, not just whether this ride is set up.
func carrying() -> bool:
	return _carrying


func step(delta: float, player, offers: Array, chosen: bool) -> bool:
	reveal_in = maxf(0.0, reveal_in - delta)
	_carrying = false
	still = maxf(0.0, still - delta)
	if still > 0.0:
		return false
	var pos: Vector3 = player.shown_position() - foot
	var v: Vector3 = player.state.velocity
	var gravity: float = player.tuning.f("gravity")
	if is_instance_valid(_rig):
		_rig.reflect_surge(foot + pos, v)
	if player.intent.move.length_squared() >= 0.02 or player.intent.brake_held:
		_idle = 0.0
		_collecting = false
		_run_up = false
	elif v.length() < 1.5:
		_idle += delta
	else:
		_idle = 0.0
	if _idle >= pickup:
		_collecting = true
	# The submerged apron starts on the yard side of the arches. Even a missed arch,
	# a side entry or a dive under the bend is in the same current, but a ball that has
	# not chosen is carried only up to the arches: past them it rolls back for another go.
	var over: bool = profile != "channel" and pos.z >= APRON and absf(pos.x) <= width * 0.5 + player.tuning.RADIUS
	var wet: bool = over and (chosen or offers.is_empty() or pos.z < _arch_line(offers))
	# Off the side before the crest and back on the dry yard: the water has let go of this ball.
	if profile != "channel" and not _climbed and not over and pos.z < 0.0:
		_entered = false
	# Nobody chooses before the arches show, so no time runs until then.
	gives = -1 if chosen or offers.is_empty() or reveal_in > 0.0 else _give(delta, pos, offers, player)
	if chosen and _leaves_dry(delta, pos, player):
		return true
	if not chosen and not wet and not _entered:
		if _collecting and not offers.is_empty():
			var gate: Dictionary = offers[offers.size() >> 1]
			var to: Vector3 = gate.at - foot - pos
			to.y = 0.0
			if profile == "channel":
				var drift := (to * 1.5).limit_length(14.0) - Vector3(v.x, 0.0, v.z)
				player.add_external_accel(drift.limit_length(16.0))
				return false
			# Come around to the yard side, then cross toward the spillway.
			var ahead := to.dot(gate.facing)
			var offset: Vector3 = to - gate.facing * ahead
			if ahead > 6.0 and offset.length() < 3.0:
				_run_up = true
			elif ahead < -1.0:
				_run_up = false
			_push_toward(player, to + gate.facing * (4.0 if _run_up else -10.0), v)
		return false
	if profile == "channel":
		return _step_channel(pos, v, player)
	# The 84 m banks end at the crest. Past them the rider is already
	# skimming the reservoir. Don't drop a diagonal exit through the lake.
	if (not _climbed and not wet and absf(pos.x) > width * 0.5) or pos.z < -100.0:
		if is_instance_valid(_spray) and _dry_s <= 0.0 and veil <= 0.0:
			_spray.material.set_shader_parameter("wash", 0.0)
		if _collecting:
			_push_toward(player, Vector3(-pos.x, 0.0, -pos.z - 20.0), v)
		return false
	_collecting = false
	_carrying = _entered or pos.z >= 0.0
	if wet and not _entered:
		spill = maxf(spill, v.z)
	if not _entered and pos.z >= 0.0:
		_entered = true
		_trace("lift", v)
		spill = maxf(spill, v.z)
	if not _climbed and pos.y >= rise - 5.0:
		_climbed = true
		_trace("crest", v)
	if _climbed and not AppShell.headless():
		if _spray == null:
			_spray = _make_spray(player)
		_spray.material.set_shader_parameter("wash", maxf(veil, smoothstep(run - 15.0, run - 3.5, pos.z) * smoothstep(rise - 16.0, rise - 10.0, pos.y)))
	if _climbed and pos.z >= run and pos.y > rise - 10.0:
		_trace("crossing", v)
		return true
	var force := current(pos, v, gravity)
	if chosen and pos.z < 0.0 and _goes_round(delta, v, player):
		var aside := Vector3(-signf(pos.x) if pos.x != 0.0 else 1.0, 0.0, -0.75).normalized() * ROUND_MPS
		force = ((aside - Vector3(v.x, 0.0, v.z)) * 4.0).limit_length(PUSH_MPS2)
	# Pressure at the outer lip sheds outward drift. Inward steering is free.
	if wet and not _climbed and absf(pos.x) > width * 0.5 - 3.0:
		force.x = -signf(pos.x) * clampf(signf(pos.x) * v.x * 12.0 + 6.0, 0.0, 120.0)
	player.add_external_accel(force)
	return false


func _goes_round(delta: float, v: Vector3, player) -> bool:
	if not ExitNet.lets_go(player, Vector3.RIGHT if axis == "x" else Vector3.BACK):
		_held_s = 0.0
		_round_s = 0.0
		return false
	if _round_s > 0.0:
		_round_s = 0.0 if _is_clear(player, AHEAD_M) else maxf(0.0, _round_s - delta)
		return _round_s > 0.0
	_held_s = _held_s + delta if v.length() < HELD_MPS else 0.0
	if _held_s >= HELD_S and not _is_clear(player, TOUCH_M):
		_rounds += 1
		_round_s = ROUND_S * _rounds
		_held_s = 0.0
	return _round_s > 0.0


# Whether nothing solid stands this far downstream of the ball. The probe is a little smaller, so the bed does not count.
func _is_clear(player, reach: float) -> bool:
	var ball: RigidBody3D = player.active_body()
	var probe := SphereShape3D.new()
	probe.radius = player.tuning.RADIUS * 0.85
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.collision_mask = 1
	query.exclude = [ball.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, player.ball_position() + Vector3.UP * 0.1)
	query.motion = Vector3.BACK * reach
	return ball.get_world_3d().direct_space_state.cast_motion(query)[0] >= 1.0


func _along(p: Vector3) -> float:
	return p.x if axis == "x" else p.z


func _side(p: Vector3) -> float:
	return p.z if axis == "x" else p.x


func _arch_line(offers: Array) -> float:
	var line := -INF
	for offer in offers:
		line = maxf(line, _along(offer.at - foot))
	return line


func _give(delta: float, pos: Vector3, offers: Array, player) -> int:
	var arches := _arch_line(offers)
	_line = arches + EXIT_LINE_M
	var past := ExitNet.past_arches(foot + pos, offers[0]["at"], offers[0]["facing"])
	var was := _was_past
	_was_past = past
	if was == INF:
		_line_counts = past < EXIT_LINE_M
	var half := half_width_at(_along(pos)) if profile == "channel" else width * 0.5
	if past < 0.0:
		_behind_s = 0.0
		_came_past = false
		_line_counts = true
		_in_reach = false
		return -1
	_came_past = _came_past or was < 0.0
	var steers := _along(player.held_heading())
	if steers < -0.3:
		_behind_s = 0.0
	var beside := absf(_side(pos)) - half
	_in_reach = _in_reach or beside <= BESIDE_M and past >= EXIT_LINE_M
	if steers < -0.3 or beside > 0.0 and not (_in_reach and past >= EXIT_LINE_M):
		return -1
	if _line_counts and was < EXIT_LINE_M and past >= EXIT_LINE_M:
		_behind_s = RESTED_S
	_behind_s += delta * (RESTED_S / PRESSED_S if _came_past and steers > 0.3 else 1.0)
	if _behind_s < RESTED_S:
		return -1
	var nearest := 0
	for i in offers.size():
		if absf(_side(offers[i].at - foot - pos)) < absf(_side(offers[nearest].at - foot - pos)):
			nearest = i
	return nearest


# A ball with its card beyond the exit line and beside the water. The spray of the crest closes over it before it goes.
func _leaves_dry(delta: float, pos: Vector3, player) -> bool:
	var along := _along(pos)
	var half := half_width_at(along) if profile == "channel" else width * 0.5
	var dry := not _climbed and along >= _line and absf(_side(pos)) > half
	_dry_s = _dry_s + delta if dry and _along(player.held_heading()) >= -0.3 else 0.0
	var cover := maxf(veil, smoothstep(DRY_S - VEIL_S, DRY_S, _dry_s))
	if cover > 0.0 and not AppShell.headless():
		if _spray == null:
			_spray = _make_spray(player)
		_spray.material.set_shader_parameter("wash", cover)
	elif not _climbed and is_instance_valid(_spray):
		_spray.material.set_shader_parameter("wash", 0.0)
	return _dry_s >= DRY_S


# How a ball goes over into the next park. One that lay still leaves the way its player looks, with the water's speed.
func leaving(velocity: Vector3, player) -> Vector3:
	if Vector2(velocity.x, velocity.z).length() >= SLOW_MPS:
		return velocity
	var looks: Vector3 = -player.view_basis().z
	return Vector3(looks.x, 0.0, looks.z).normalized() * spill


func _trace(event: String, velocity: Vector3) -> void:
	if OS.has_environment("DAM_TRACE"):
		print("SPILL %d %s %.2f %.2f" % [Engine.get_process_frames(), event, Vector2(velocity.x, velocity.z).length(), velocity.y])


func _step_channel(pos: Vector3, v: Vector3, player) -> bool:
	var along: float = pos.x if axis == "x" else pos.z
	var side: float = pos.z if axis == "x" else pos.x
	var v_along: float = v.x if axis == "x" else v.z
	if absf(side) > half_width_at(along) or along < -100.0:
		if _collecting:
			var aim := Vector3(12.0 - along, 0.0, -side) if axis == "x" else Vector3(-side, 0.0, 12.0 - along)
			_push_toward(player, aim, v)
		return false
	if along < 0.0:
		if _collecting:
			var push_in := Vector3(2.0 - along, 0.0, -side) if axis == "x" else Vector3(-side, 0.0, 2.0 - along)
			_push_toward(player, push_in, v)
		return false
	_collecting = false
	_carrying = true
	if not _entered:
		_entered = true
		spill = maxf(spill, v_along)
	if along >= run:
		return true
	var target := spill + 2.0
	var accel := clampf((target - v_along) * 4.0, 0.0, 45.0)
	player.add_external_accel((Vector3.RIGHT if axis == "x" else Vector3.BACK) * accel)
	return false


func _push_toward(player, to: Vector3, v: Vector3) -> void:
	var drift := (to * 1.5).limit_length(10.0) - Vector3(v.x, 0.0, v.z)
	player.add_external_accel(drift.limit_length(9.0))


func current(p: Vector3, v: Vector3, gravity: float) -> Vector3:
	if p.z < 0.0 and p.y < 10.0:
		return Vector3.BACK * clampf((spill - v.z) * 3.0, 0.0, PUSH_MPS2)
	# The bend supplies centripetal force. Pressure falls off as the ball
	# matches the water, leaving its lateral motion entirely to the driver.
	var forward := clampf((bend - p.z) * 5.0 - v.z * 4.0, -75.0, 45.0)
	var up := clampf((lift - v.y) * 5.0 + gravity, 0.0, 87.0)
	# Gravity rounds the upper lip. A shallow upwelling carries the ball
	# across both parapets, then it falls into the next park.
	var head := lift * lift / (2.0 * gravity)
	if p.y >= rise - head:
		forward = clampf((spill - v.z) * 4.0, 0.0, 35.0)
		up = clampf(gravity + (rise - p.y) * 5.0 - v.y * 6.0, 0.0, gravity * 2.0)
	return Vector3(0.0, up, forward)


# Draw the spray on the world canvas. The HUD stays above it, and the
# curtain lives on the player through the change of terrain roots.
func _make_spray(player) -> ColorRect:
	var veil := ColorRect.new()
	veil.name = "CrestSpray"
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type canvas_item;
render_mode unshaded;
uniform float wash = 0.0;
uniform float motion = 1.0;
float spray_noise(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = dot(a, vec2(23.0, 57.0)) + vec4(0.0, 23.0, 57.0, 80.0);
	vec4 r = fract(sin(n) * 1437.2);
	return mix(mix(r.x, r.y, f.x), mix(r.z, r.w, f.x), f.y);
}
void fragment() {
	vec2 uv = UV - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float t = TIME * motion;
	vec2 p = uv * vec2(6.5, 5.0) + vec2(0.0, t * 2.6);
	float mist = 0.54 * spray_noise(p) + 0.28 * spray_noise(p * 2.1 + t) + 0.18 * spray_noise(5.3 * p);
	float beads = smoothstep(0.76, 0.9, spray_noise(p * vec2(10.0, 3.0) + t * 4.0));
	float weight = mist * 0.36 + length(uv) * 0.24 + UV.y * 0.21;
	vec3 colour = mix(vec3(0.30, 0.57, 0.59), vec3(0.91, 0.95, 0.89), mist + beads * 0.16);
	COLOR = vec4(colour, smoothstep(0.76, 1.16, weight + wash * 1.2));
}"""
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion or FlashGuard.on else 1.0)
	veil.material = mat
	player.add_child(veil)
	return veil
