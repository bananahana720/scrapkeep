extends RefCounted

# A current, in metres relative to the foot of the spillway. Leave either
# bank and gravity takes over. Only the idle pickup reaches beyond the banks.
const APRON := -38.0
var reveal_in := 0.8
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
var _rig
var _spray: ColorRect
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const AppShell := preload("res://src/core/app_shell.gd")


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


func sample_path(step_m := 10.0) -> PackedVector2Array:
	var path := PackedVector2Array()
	var end_s := run + 10.0
	var s := 0.0
	while s <= end_s + 0.01:
		var clamped := minf(s, end_s)
		var y: float
		if _ground.is_valid():
			var wx := foot.x + (clamped if axis == "x" else 0.0)
			var wz := foot.z + (0.0 if axis == "x" else clamped)
			y = float(_ground.call(wx, wz)) - foot.y + 0.45
		else:
			y = -fall * clampf(clamped / maxf(run, 1.0), 0.0, 1.0) + 0.45
		path.append(Vector2(clamped, y))
		if clamped >= end_s:
			break
		s += step_m
	return path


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
	# a side entry or a dive under the bend is in the same current.
	var wet: bool = profile != "channel" and pos.z >= APRON and absf(pos.x) <= width * 0.5 + player.tuning.RADIUS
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
		if is_instance_valid(_spray):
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
		_spray.material.set_shader_parameter("wash", smoothstep(run - 15.0, run - 3.5, pos.z) * smoothstep(rise - 16.0, rise - 10.0, pos.y))
	if _climbed and pos.z >= run and pos.y > rise - 10.0:
		_trace("crossing", v)
		return true
	var force := current(pos, v, gravity)
	# Pressure at the outer lip sheds outward drift. Inward steering is free.
	if wet and not _climbed and absf(pos.x) > width * 0.5 - 3.0:
		force.x = -signf(pos.x) * clampf(signf(pos.x) * v.x * 12.0 + 6.0, 0.0, 120.0)
	player.add_external_accel(force)
	return false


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
		return Vector3.BACK * clampf((spill - v.z) * 3.0, 0.0, 35.0)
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
