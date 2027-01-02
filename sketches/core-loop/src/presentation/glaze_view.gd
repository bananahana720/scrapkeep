extends Node3D
# What the glazed Warden looks like while it goes through its phrase (combat/glaze_phrase.gd): a pose for every moment, its
# fire, steam and dust. It only reads the phrase and hears the fight (combat/warden_glaze.gd). When the fight is over it
# steps the last part of the phrase by itself.
#
# Poses are aims. What is shown runs after them, each part as fast as its weight lets it, so nothing jumps between two parts
# of the phrase; only the wheel and the feet are where the sums say.

const GlazeBody := preload("res://src/presentation/glaze_body.gd")
const GlazePose := preload("res://src/presentation/glaze_pose.gd")
const GlazePhrase := preload("res://src/combat/glaze_phrase.gd")
const Fight := preload("res://src/combat/warden_glaze.gd")
const Warden := preload("res://src/combat/warden.gd")
const HeatBeds := preload("res://src/presentation/heat_beds.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")
const FAN_LOOK: Shader = preload("res://assets/shaders/glaze_fan.gdshader")
const SIGN_LOOK: Shader = preload("res://assets/shaders/glaze_sign.gdshader")

# The sign over it after a hit of its own heat: how long and how big.
const SIGN_S := 2.6
const SIGN_M := 3.4
const FAN_CARDS := 420
const STEAM := Color(0.86, 0.90, 0.95, 0.62)
const SMOKE := Color(0.50, 0.44, 0.42, 0.55)
const SPARK := Color(1.0, 0.84, 0.56)
const HEAT := Color(1.0, 0.36, 0.08)
# How fast a part comes after its aim, per second: what is heavy is slow.
const RATES := {"crouch": 9.0, "forward": 7.0, "sway": 5.0, "pitch": 9.0, "full": 9.0, "look": 6.0, "nod": 8.0, "jaw": 16.0, "mane": 7.0,
	"flue_in": 9.0, "tail_side": 7.0, "tail_up": 6.0, "sits": 3.0, "flying": 9.0}
# A step: when a foot is so far from where it should stand it is lifted and put down there, one after another.
const STEP_FROM_M := 0.55
const STEP_S := 0.48
const FOOT_BACK := 8.0
const STEP_UP_M := 0.30
const EMBER_DIES_S := 1.2
const TAIL_LATE_S := 0.09
# A blow rocks it like a weight on a spring.
const ROCK_RATE := 7.0
const ROCK_STEP_S := 0.008
const ROCK_DAMP := 0.28

signal knocks(which: int)

var phrase: GlazePhrase
var body: GlazeBody
var ground: Callable
# Where the ball is, for its eyes.
var ball := Vector3.ZERO
# It goes on by itself: the fight is over.
var alone := false
var answer := 0.0
var _aim := {}
var _now := {}
var _feet: Array[Vector3] = []
var _loose: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _steps: Array[Dictionary] = [{}, {}, {}, {}]
var _tail: Array[float] = []
var _rock := Vector2.ZERO
var _rock_speed := Vector2.ZERO
var _fan: MultiMeshInstance3D
var _fan_look := ShaderMaterial.new()
var _sign: MeshInstance3D
var _sign_look := ShaderMaterial.new()
var _sign_left := 0.0
var _puff: GPUParticles3D
var _boil: GPUParticles3D
var _dust: GPUParticles3D
var _bare := 0.0
var _clock := 0.0
var _seen := &""
var _beats := 0
var _eyes: Object
var _beds: Array[Dictionary] = []


func setup(of: GlazePhrase, land: Callable) -> void:
	name = "GlazeView"
	phrase = of
	ground = land
	body = GlazeBody.new()
	add_child(body)
	for key: String in RATES:
		_aim[key] = 0.0
		_now[key] = 0.0
	for i in 4:
		_feet.append(Vector3.INF)
	for i in 30:
		_tail.append(0.0)
	_build_fire()
	show_now(0.0, 0.0)


# Gives the Warden of this fight its body, once. False for every other one.
static func dressed(node: Node) -> bool:
	var warden := node as Warden
	if warden == null or not warden.mount_driver is Fight:
		return false
	if not warden.has_node("GlazeView"):
		new().follow(warden, warden.mount_driver)
	return true


func follow(warden: Warden, fight: Fight) -> void:
	top_level = true
	warden.add_child(self)
	var terrain: Object = warden.terrain
	setup(fight.phrase, func(x: float, z: float) -> float: return terrain.call(&"height", x, z))
	fight.figure_node = self
	warden.wear_solid(body.skeleton)
	_eyes = warden.target
	var stage: Node3D = warden.world_root
	var _a := knocks.connect(fight.knocks)
	var _b := fight.rang.connect(func(ball_glows: bool, says_why: bool) -> void:
		flare(HEAT if ball_glows else STEAM)
		if says_why:
			_say_which(ball_glows))
	var _c := fight.rocked.connect(shove)
	var _d := fight.plate_fell.connect(func(part: StringName, at: Transform3D) -> void: _lie_down(body.drop_plate(part, stage, at), at))
	var _e := fight.lid_struck.connect(func() -> void: body.lid_open = 0.0)
	var _f := fight.dusty.connect(puff_dust)
	var _g := fight.ember_laid.connect(func(built: Dictionary, seconds: float) -> void:
		var bed := HeatBeds.fire(built)
		stage.add_child(bed)
		bed.global_transform = built.frame
		_beds.append({"built": built, "bed": bed, "left": seconds}))
	var _h := fight.ember_out.connect(_ember_out)
	var _i := fight.gave_out.connect(func() -> void:
		reparent(stage, true)
		alone = true)


# Once a plate lies still it is ground: a low hump to roll over.
func _lie_down(mesh: MeshInstance3D, at: Transform3D) -> void:
	var timer := get_tree().create_timer(GlazeBody.STILL_S, false, true)
	var _done := timer.timeout.connect(func() -> void:
		if not is_instance_valid(mesh):
			return
		var hump := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = mesh.mesh.create_convex_shape(true, true)
		hump.add_child(shape)
		mesh.get_parent().add_child(hump)
		hump.global_transform = at)


func _ember_out(built: Dictionary) -> void:
	for i in range(_beds.size() - 1, -1, -1):
		if is_same(_beds[i].built, built):
			var bed: Node3D = _beds[i].bed
			if is_instance_valid(bed):
				bed.queue_free()
			_beds.remove_at(i)


func _build_fire() -> void:
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = card
	many.instance_count = FAN_CARDS
	var chance := RandomNumberGenerator.new()
	chance.seed = 11
	for i in FAN_CARDS:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		many.set_instance_custom_data(i, Color(chance.randf(), chance.randf_range(-1.0, 1.0), chance.randf_range(0.7, 1.4), chance.randf_range(0.5, 1.2)))
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * SIGN_M
	_sign_look.shader = SIGN_LOOK
	_sign = MeshInstance3D.new()
	_sign.mesh = sheet
	_sign.material_override = _sign_look
	_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sign.visible = false
	add_child(_sign)
	_fan = MultiMeshInstance3D.new()
	_fan.multimesh = many
	_fan_look.shader = FAN_LOOK
	_fan.material_override = _fan_look
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fan.custom_aabb = AABB(Vector3(-62.0, -4.0, -62.0), Vector3(124.0, 14.0, 124.0))
	_fan.visible = false
	add_child(_fan)
	_puff = _cloud(70, 1.6, Vector2(2.2, 2.2), SMOKE, 0.35, 9.0, 12.0)
	_boil = _cloud(110, 1.5, Vector2(4.4, 4.4), STEAM, 5.0, 9.0, 14.0)
	_dust = _cloud(60, 1.0, Vector2(2.6, 2.6), Color(0.62, 0.55, 0.48, 0.34), 1.2, 3.0, 55.0)


func _cloud(count: int, life: float, size: Vector2, colour: Color, wide: float, speed: float, spread: float) -> GPUParticles3D:
	var out := StokerView.thin(HeatView.cloud(count, life, size, colour, Color(colour, 0.0)))
	out.local_coords = false
	out.emitting = false
	out.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = wide
	way.direction = Vector3.UP
	way.spread = spread
	way.initial_velocity_min = speed * 0.6
	way.initial_velocity_max = speed
	way.gravity = Vector3(0.0, 0.8, 0.0)
	add_child(out)
	return out


func _process(delta: float) -> void:
	if is_instance_valid(_eyes):
		ball = _eyes.call(&"shown_position")
	if alone:
		phrase.step(delta, ball)
	for ember in _beds:
		ember.left -= delta
		HeatBeds.go_down(ember.bed, ember.built, clampf(float(ember.left) / EMBER_DIES_S, 0.0, 1.0))
	show_now(delta, 0.0 if alone else Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second)


# A blow from `way`: it rocks, and shifts its feet.
func shove(way: Vector3, hard: float) -> void:
	var here := way.rotated(Vector3.UP, -float(phrase.place().yaw))
	_rock_speed += Vector2(here.x, here.z) * hard


# Over its back stands what the ball has to be: a drop when it has to cool off, a flame when it has to glow.
func _say_which(ball_glows: bool) -> void:
	_sign_left = SIGN_S
	_sign_look.set_shader_parameter("flame", 0.0 if ball_glows else 1.0)


func _show_sign(delta: float) -> void:
	_sign_left = maxf(0.0, _sign_left - delta)
	_sign.visible = _sign_left > 0.0
	var age := SIGN_S - _sign_left
	_sign_look.set_shader_parameter("shown", smoothstep(0.0, 0.15, age) * smoothstep(0.0, 0.4, _sign_left))
	_sign.position = Vector3(0.0, 7.6 + 0.5 * sin(minf(age, 0.35) / 0.35 * PI), 0.8)


func flare(colour: Color) -> void:
	answer = 1.0
	body.look.set_shader_parameter("answer", colour)


func show_now(delta: float, more: float) -> void:
	_clock += delta
	var s: float = phrase.t + more
	if phrase.state != _seen:
		_seen = phrase.state
		_beats = 0
	_set_aim(phrase.state, s, s / phrase.long if phrase.long < INF else 0.0)
	for key: String in RATES:
		var aim: float = _aim[key]
		_now[key] = lerpf(_now[key], aim, 1.0 - exp(-float(RATES[key]) * delta)) if delta > 0.0 else aim
	_step_rock(delta)
	var place := phrase.place(more)
	var at: Vector3 = place.at
	var foot := Vector3(at.x, ground.call(at.x, at.z), at.z)
	global_transform = Transform3D(Basis(Vector3.UP, place.yaw), foot)
	var pose := body.pose
	for key: String in RATES:
		pose.set(key, _now[key])
	pose.spin = place.spin
	pose.lean = place.lean
	pose.lift = at.y
	pose.sway += _rock.x
	pose.forward += _rock.y
	_curl(pose, phrase.state, s)
	_drag_tail(pose, delta)
	_stand(pose, delta)
	_show_heat(delta)
	body.show_pose()
	body.step_plates(delta)
	_show_fire(s)
	_show_sign(delta)


# --- the poses ---------------------------------------------------------------------------------

static func _wave(t: float, over: float) -> float:
	return sin(t * TAU / over)


func _set_aim(state: StringName, t: float, k: float) -> void:
	# At rest it breathes and its tail swings; every part of the phrase writes over that.
	var a := _aim
	a.crouch = 0.0
	a.forward = 0.0
	a.sway = 0.05 * _wave(_clock, 6.4)
	a.pitch = 0.0
	a.full = 0.16 + 0.14 * _wave(_clock, 3.2)
	a.look = 0.0
	a.nod = 0.05 * _wave(_clock + 0.4, 3.2)
	a.jaw = 0.04
	a.mane = 1.0 if phrase.hot else 0.0
	a.flue_in = 0.0
	a.tail_side = 0.32 * _wave(_clock, 4.1)
	a.tail_up = 0.15
	a.sits = 0.0
	a.flying = 0.0
	match state:
		&"sleep":
			a.flue_in = 1.0
		&"turn":
			a.look = phrase.side * 0.87
			a.nod = 0.12
			a.crouch = 0.12
			a.sway = -0.22 * phrase.side
			a.jaw = 0.10
		&"breath":
			a.look = phrase.side * 0.80
			a.full = smoothstep(0.0, 0.85, k)
			a.nod = 0.62 * smoothstep(0.0, 0.8, k)
			a.forward = -0.42 * smoothstep(0.0, 0.8, k)
			a.crouch = 0.18 * smoothstep(0.3, 1.0, k)
			a.sway = -0.22 * phrase.side
			a.jaw = 0.10 + 0.14 * k
			a.mane = 1.0 + 0.10 * sin(t * 38.0) * k
			a.tail_up = 0.9 * k
		&"fan":
			# The head goes down and forward with the breath and sweeps over its half.
			a.look = phrase.side * (0.80 + 0.32 * sin((k - 0.25) * TAU * 0.75))
			a.full = 1.0 - smoothstep(0.1, 0.9, k)
			a.nod = -0.28
			a.forward = 0.34
			a.crouch = 0.46
			a.jaw = GlazePose.JAW_OPEN
			a.tail_up = 0.5
			a.sway = 0.03 * sin(t * 31.0)
		&"open":
			a.look = _to_ball() * 0.6
			a.full = 0.35 + 0.30 * _wave(t, 1.1)
			a.nod = -0.10 + 0.07 * _wave(t + 0.2, 1.1)
			a.jaw = 0.46 + 0.06 * _wave(t, 1.1)
			a.crouch = 0.18
		&"backfire":
			a.full = 1.0 if t < 0.25 else 0.1
			a.nod = 0.7 if t < 0.4 else -0.5 + 0.12 * sin(t * 9.0)
			a.jaw = 0.0 if t < 0.35 else 0.35
			a.look = 0.30 * sin(t * 6.0)
			a.sway = 0.35 * sin(t * 4.2) * (1.0 - k)
			a.crouch = 0.75 * smoothstep(0.05, 0.4, k)
		&"cool":
			a.mane = 1.0 if k < 0.74 else 0.0
			a.jaw = 0.42 * (1.0 - smoothstep(0.7, 0.95, k))
			a.tail_side = 0.8 * sin(t * 11.0) * (1.0 - k)
			a.nod = -0.15 * k
			a.crouch = 0.15 * k
		&"warm":
			a.mane = 0.0 if k < 0.74 else 1.0
			a.tail_side = 0.8 * sin(t * 11.0) * (1.0 - k)
			a.nod = 0.35 * smoothstep(0.6, 0.95, k)
			a.look = 0.25 * sin(t * 13.0) * smoothstep(0.7, 0.8, k)
			a.jaw = 0.25 * smoothstep(0.75, 1.0, k)
		&"curl":
			a.crouch = 0.75
			a.nod = -0.75
			a.tail_up = -1.2
			a.tail_side = 0.0
			a.flue_in = smoothstep(0.05, 0.35, k)
			a.mane = 0.0
		&"roll", &"swerve", &"cross", &"run", &"home":
			a.flue_in = 1.0
			a.tail_side = 0.0
			a.mane = 0.0
			a.full = 0.0
			a.sway = 0.0
		&"uncurl", &"wake":
			a.crouch = 0.75 * (1.0 - smoothstep(0.5, 1.0, k))
			a.nod = 0.25 * k
			a.flue_in = 1.0 - smoothstep(0.6, 1.0, k)
			a.mane = 0.0
		&"look":
			a.look = 0.85 if t < 0.75 else (-0.85 if t < 1.55 else 0.0)
			a.nod = 0.16
			a.sway = -0.12 * float(a.look)
			if phrase.marks.any(func(m: Dictionary) -> bool: return m.id == "tail"):
				a.tail_up = 1.5
				a.tail_side = -1.35
				a.look = 0.7
				a.sway = 0.30
		&"snap":
			a.tail_side = 1.5 if t < 0.32 else 0.2
			a.tail_up = 0.0
			a.sway = -0.35 * (1.0 - k)
			a.look = 0.5 * (1.0 - k)
			a.crouch = 0.3 * (1.0 - k)
		&"leap":
			a.flying = 1.0
			a.pitch = lerpf(-0.45, 0.5, k)
			a.nod = 0.5
			a.tail_up = 0.8
		&"soak":
			a.crouch = 0.5
			a.look = 0.5 * sin(t * 7.0)
			a.nod = 0.4
		&"thrown":
			a.flying = 1.0
			a.pitch = 0.7 * sin(k * TAU)
			a.jaw = 0.4
			a.nod = 0.5
			a.tail_up = 1.0
			a.tail_side = sin(t * 9.0)
		&"stun":
			a.crouch = 1.12
			a.nod = -0.55
			a.look = 0.28 * _wave(t, 1.3)
			a.jaw = 0.30
			a.tail_up = -0.4
			a.sway = 0.10 * _wave(t, 1.3)
		&"rise":
			a.crouch = 1.12 * (1.0 - smoothstep(0.0, 0.8, k))
			a.look = 0.5 * sin(t * 18.0) * (1.0 - k)
		&"give":
			a.crouch = 0.9 * sin(minf(1.0, k * 1.3) * PI)
			a.nod = -0.4 + 0.6 * k
			a.jaw = 0.3 * (1.0 - k)
			a.mane = 0.0
		&"hop":
			a.flying = 1.0 - smoothstep(0.7, 1.0, k)
			a.pitch = lerpf(-0.5, 0.2, k)
			a.nod = 0.3
		&"sit":
			a.sits = smoothstep(GlazePhrase.TURNS_BACK_S - 0.3, GlazePhrase.TURNS_BACK_S + 1.0, t)
			a.crouch = 0.35 * (1.0 - smoothstep(0.0, 0.5, t)) + 0.15 * (1.0 - a.sits)
			a.mane = 0.35
			a.nod = 0.34 + 0.05 * _wave(_clock, 4.6)
			a.look = 0.45 * _wave(_clock, 11.0)


func _to_ball() -> float:
	var way := ball - global_position
	return clampf(angle_difference(rotation.y, atan2(way.x, way.z)), -1.0, 1.0)


# Curling is not smoothed after: its two knocks have their moment.
func _curl(pose: GlazePose, state: StringName, t: float) -> void:
	var aft := 0.0
	var chest := 0.0
	var head := 0.0
	match state:
		&"curl":
			aft = _shuts(t, 0.05, 0.46)
			chest = _shuts(t, 0.20, 0.82)
			head = _shuts(t, 0.62, 0.95)
			_knock(t, [0.46, 0.95])
		&"sleep", &"roll", &"swerve", &"cross", &"run", &"home":
			aft = 1.0
			chest = 1.0
			head = 1.0
		&"uncurl", &"wake", &"leap", &"hop":
			var over := 0.6 if state == &"uncurl" else (1.4 if state == &"wake" else 0.45)
			var s := clampf(t / over, 0.0, 1.0)
			head = 1.0 - smoothstep(0.0, 0.5, s)
			chest = 1.0 - smoothstep(0.12, 0.72, s)
			aft = 1.0 - smoothstep(0.3, 1.0, s)
			if state == &"uncurl" or state == &"wake":
				_knock(t, [over * 0.72])
	pose.curl_aft = aft
	pose.curl_chest = chest
	pose.curl_head = head


# Slow, then faster and faster until it is stopped hard.
static func _shuts(t: float, from: float, to: float) -> float:
	var k := clampf((t - from) / (to - from), 0.0, 1.0)
	return k * (0.35 + k * (0.9 - 0.25 * k))


func _knock(t: float, times: Array) -> void:
	while _beats < times.size() and t >= times[_beats]:
		_beats += 1
		knocks.emit(_beats)
		puff_dust(global_position, 10)


# --- weight --------------------------------------------------------------------------------------

func _step_rock(delta: float) -> void:
	var steps := maxi(1, ceili(delta / ROCK_STEP_S))
	for i in steps:
		var h := delta / steps
		_rock_speed += (-_rock * ROCK_RATE * ROCK_RATE - _rock_speed * 2.0 * ROCK_DAMP * ROCK_RATE) * h
		_rock += _rock_speed * h
	_rock = _rock.limit_length(0.9)


# Each joint of the tail shows what the one before it did a little earlier.
func _drag_tail(pose: GlazePose, delta: float) -> void:
	if delta > 0.0:
		_tail.push_front(pose.tail_side)
		var _old: float = _tail.pop_back()
	var back := TAIL_LATE_S / maxf(delta, 0.004)
	for i in 5:
		pose.tail_late[i] = _tail[mini(_tail.size() - 1, roundi(back * i))]


# A fore foot and the hind foot across from it step together. The other two carry it so long.
func _pair_stands(other: int) -> bool:
	return _steps[1].is_empty() and _steps[2].is_empty() if other == 1 else _steps[0].is_empty() and _steps[3].is_empty()


# On its feet, and none of them on its way.
func stands() -> bool:
	return not phrase.curled() and body.pose.curl_aft < 0.01 and body.pose.curl_chest < 0.01 and body.pose.flying < 0.01 and body.pose.lift < 0.01 and _steps.all(func(s: Dictionary) -> bool: return s.is_empty())


# Feet stay where they were put on the ground. A foot that is left too far from its place takes a step.
func _stand(pose: GlazePose, delta: float) -> void:
	var up := phrase.curled() and phrase.state != &"curl" or pose.flying > 0.5 or (pose.lift > 0.02 and phrase.state != &"sit")
	var frame := Transform3D(Basis(Vector3.UP, rotation.y), global_position)
	for i in 4:
		var home := pose.home(i)
		if phrase.state == &"stun":
			home += Vector3(0.75 * signf(home.x), 0.0, 0.5 if i < 2 else -0.4)
		var place := frame * home
		place.y = ground.call(place.x, place.z) + home.y + (maxf(0.0, pose.lift) if up or phrase.state == &"sit" else 0.0)
		if not _feet[i].is_finite():
			_feet[i] = place
			_loose[i] = home
		elif up:
			# Off the ground a foot comes from where it stood to where it belongs.
			_loose[i] = _loose[i].lerp(home, 1.0 - exp(-FOOT_BACK * delta))
			_feet[i] = frame * _loose[i]
			_feet[i].y += place.y - frame.origin.y - home.y
			_steps[i] = {}
		elif not _steps[i].is_empty():
			var step := _steps[i]
			step.t += delta / STEP_S
			var k: float = minf(1.0, step.t)
			var from: Vector3 = step.from
			_feet[i] = from.lerp(place, smoothstep(0.0, 1.0, k)) + Vector3.UP * STEP_UP_M * (1.0 - 0.6 * pose.sits) * sin(k * PI)
			pose.foot_pitch[i] = 0.5 * sin(k * PI)
			if k >= 1.0:
				_steps[i] = {}
		elif _feet[i].distance_to(place) > STEP_FROM_M and _pair_stands(1 if i == 0 or i == 3 else 0):
			_steps[i] = {"t": 0.0, "from": _feet[i]}
		pose.foot_at[i] = frame.affine_inverse() * _feet[i]
		if not up:
			_loose[i] = pose.foot_at[i]


func puff_dust(at: Vector3, count: int) -> void:
	if is_inside_tree():
		StokerView.dust(get_parent() as Node3D, (get_parent() as Node3D).to_local(at), count, 7.0, Vector3.UP, 80.0)


# --- heat ----------------------------------------------------------------------------------------

func _show_heat(delta: float) -> void:
	if phrase.state == &"warm" or phrase.state == &"cool":
		body.show_heat(phrase.state == &"cool", phrase.state == &"warm", phrase.through())
	else:
		body.show_heat(phrase.hot, phrase.hot, 1.0)
	answer = maxf(0.0, answer - delta * 2.2)
	body.look.set_shader_parameter("answers", answer)
	if phrase.plates == 0:
		_bare = minf(1.0, _bare + delta / 1.6)
		body.look.set_shader_parameter("bare", _bare)
	var breath := 0.0
	var lid := 0.0
	match phrase.state:
		&"breath":
			breath = 0.7 * phrase.t / phrase.long
			lid = 0.35 + 0.25 * sin(phrase.t * 24.0) * phrase.t / phrase.long
		&"fan":
			breath = 1.0 - 0.6 * phrase.t / phrase.long
			lid = 0.8
		&"open":
			breath = 0.25
			lid = 0.12
		&"backfire":
			lid = 1.0
	body.lid_open = lerpf(body.lid_open, lid, 1.0 - exp(-14.0 * delta))
	body.look.set_shader_parameter("breath", breath)


func _show_fire(s: float) -> void:
	var fan := phrase.state == &"fan"
	_fan.visible = fan
	if fan:
		var way := phrase.fan_way()
		_fan.global_transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), global_position)
		_fan_look.set_shader_parameter("since", s)
		_fan_look.set_shader_parameter("half_angle", phrase.fan_half() * 0.97)
		_fan_look.set_shader_parameter("reach_m", GlazePhrase.FAN_M)
		_fan_look.set_shader_parameter("speed", GlazePhrase.FAN_MPS)
		_fan_look.set_shader_parameter("blows_s", GlazePhrase.FAN_BLOWS_S)
	_puff.position = body.pose.shown[&"Flue"] * Vector3(0.0, 1.4, 0.0)
	_puff.emitting = phrase.state in [&"breath", &"fan", &"backfire", &"open"]
	_boil.position = Vector3(0.0, 0.5, 0.0)
	_boil.emitting = phrase.state == &"soak" or (phrase.state == &"thrown" and s < 0.35)
	_dust.position = Vector3(0.0, 0.3, -1.5)
	_dust.emitting = phrase.state in [&"roll", &"cross", &"run", &"home"]
