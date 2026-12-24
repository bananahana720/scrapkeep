extends MeshInstance3D

const Augments := preload("res://src/movement/augments.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const SHADOW := preload("res://assets/shaders/roll_shadow.gdshader")
const WAKE := preload("res://assets/shaders/roll_wake.gdshader")

const REACH := 6.0
const SETTLE := 0.20
const SKIM_GAP := 0.56
const SKIM_TIME := 0.34
const SPRAY_LENGTH := 3.2
const LOOSE := [RollResponse.SAND, RollResponse.SLICK, RollResponse.TAILINGS, RollResponse.BASALT]
const EMIT := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY

var _ray := PhysicsRayQueryParameters3D.new()
var _dust: GPUParticles3D
var _on_lake := false
var _tone := Color.TRANSPARENT
var _min_speed: float
var _rate: float
var _air := 0.0
var _press := 0.0
var _settled := false
var _radius := 0.0
var _tail := 0.0
var _rolling := false
var _carry := 0.0
var _side := 1.0
var _rng := RandomNumberGenerator.new()
var _finish := -1
var _weight := 0.0
var _wet := false
var _scrape := 0.0
var _spray_length := 0.0
var _spray_phase := 0.0


func _init(dust: GPUParticles3D) -> void:
	name = "RollContact"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ray.collision_mask = Augments.WORLD_MASK
	var patch := BoxMesh.new()
	patch.size = Vector3(2.0, 0.6, 2.0)
	var shade := ShaderMaterial.new()
	shade.shader = SHADOW
	shade.render_priority = -8
	shade.set_shader_parameter("erosion", FxLibrary.erosion_atlas())
	patch.material = shade
	mesh = patch
	extra_cull_margin = SPRAY_LENGTH
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var row := EventKinds.juice("rolling")
	_min_speed = row["min_speed"]
	_rate = row["fx"]["roll_dust"]
	_dust = dust
	_dust.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_dust.fixed_fps = 0
	_dust.draw_order = GPUParticles3D.DRAW_ORDER_INDEX
	_dust.material_override = _wake_material()
	clear()


static func _wake_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WAKE
	mat.set_shader_parameter("sand", FxLibrary.colour("roll_dust", "rolling"))
	mat.set_shader_parameter("erosion", FxLibrary.erosion_atlas())
	return mat


# The dust as the ball raises it and as a landing throws it, drawn once before play.
static func warm_views() -> Array[Node3D]:
	var trail := FxLibrary.build("roll_dust")
	trail.material_override = _wake_material()
	trail.visible = true
	trail.process_mode = Node.PROCESS_MODE_ALWAYS
	trail.preprocess = 0.1
	trail.emitting = true
	var landing := CPUParticles3D.new()
	landing.mesh = trail.draw_pass_1
	landing.material_override = trail.material_override
	landing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landing.set_meta("no_shadow", true)
	landing.amount = 1
	landing.process_mode = Node.PROCESS_MODE_ALWAYS
	landing.emitting = true
	return [trail, landing]


func clear() -> void:
	visible = false
	_air = 0.0
	_press = 0.0
	_settled = false
	_radius = 0.0
	_rolling = false
	_tail = 0.0
	_carry = 0.0
	_side = 1.0
	_rng.seed = FxLibrary.SEED
	_finish = -1
	_weight = 0.0
	_wet = false
	_scrape = 0.0
	_end_spray()
	_dust.set_instance_shader_parameter("scrape", 0.0)
	set_instance_shader_parameter("water", false)
	_dust.restart()
	_dust.emitting = false
	_dust.visible = false


# The shadow hugs the ground. Airborne grains finish their flight in world space.
func step(delta: float, at: Vector3, state: BallState, roll: RollResponse = null) -> bool:
	if delta <= 0.0:
		return false
	var normal := state.contact_normal if roll == null else roll.normal
	var point := at - normal * Tuning.RADIUS if roll == null else roll.point
	var touching := state.grounded if roll == null else roll.contact
	if roll != null:
		_finish_roll(roll)
		var wet := touching and roll.kind == RollResponse.WATER
		if wet != _wet:
			_wet = wet
			set_instance_shader_parameter("water", wet)
			if wet and state.velocity.y < -3.0 and not WorldFx.on_water():
				_scatter(roll, clampf(-state.velocity.y / 14.0, 0.35, 1.0), 8)
	var scour := 0.0
	if touching:
		_press = SETTLE if _air >= 0.075 else maxf(0.0, _press - delta)
		_air = 0.0
		_shadow(point, normal, 0.0)
		var slope_scour := 1.0 - smoothstep(0.72, 0.93, normal.y)
		var turn_scour := (0.0 if roll == null else roll.drift) * 0.78
		var pace_scour := smoothstep(11.0, 22.0, state.velocity.slide(normal).length()) * 0.44
		scour = maxf(slope_scour, maxf(turn_scour, pace_scour))
	else:
		_air += delta
		_press = 0.0
		_ray.from = at
		_ray.to = at + Vector3.DOWN * (Tuning.RADIUS + REACH)
		var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
		if hit.is_empty():
			visible = false
		else:
			normal = hit.normal
			var gap := (at - (hit.position as Vector3)).dot(normal) - Tuning.RADIUS
			point = hit.position
			# Brief skips along a steep bank still pull loose grit past the foot.
			# Reuse the shadow hit. Neither the tread nor the contact state bridges air.
			if _rolling and _air < SKIM_TIME and gap < SKIM_GAP and normal.y < 0.86 and _finish != RollResponse.WATER:
				point = at - normal * (Tuning.RADIUS + gap)
				scour = 1.0 - 0.55 * smoothstep(0.0, SKIM_GAP, gap)
			_shadow(point, normal, maxf(0.0, gap))
	var travel := state.velocity.slide(normal) if touching or scour > 0.0 else Vector3.ZERO
	return _wake(delta, point, normal, travel, roll, scour)


func _finish_roll(roll: RollResponse) -> void:
	if not is_equal_approx(_weight, roll.weight):
		_weight = roll.weight
		_settled = false
	var tone := roll.spray_tone()
	if tone != _tone:
		_tone = tone
		(_dust.material_override as ShaderMaterial).set_shader_parameter("sand", tone)
		set_instance_shader_parameter("bounce", tone.srgb_to_linear())
	if roll.kind == _finish and roll.on_lake == _on_lake:
		return
	_end_spray()
	_finish = roll.kind
	_on_lake = roll.on_lake
	var mat := _dust.material_override as ShaderMaterial
	mat.set_shader_parameter("finish", _finish)
	mat.set_shader_parameter("foamless", _on_lake)
	mat.set_shader_parameter("glint", RollResponse.LAKE_GLINT if _on_lake else RollResponse.SEA_GLINT)


func _shadow(point: Vector3, normal: Vector3, gap: float) -> void:
	var settled := gap == 0.0 and _press == 0.0
	if not settled or not _settled:
		_settled = settled
		var weight := smoothstep(0.0, SETTLE, _press)
		_radius = 1.44 - 0.23 * weight + 0.56 * smoothstep(0.05, 1.60, gap)
		var strength := (0.96 + 0.04 * weight) * (1.0 - 0.48 * smoothstep(0.05, 1.35, gap))
		_radius *= 1.0 + _weight * 0.15
		set_instance_shader_parameter("opacity", minf(1.0, strength + 0.08 * _weight) * (1.0 - smoothstep(1.0, REACH, gap)))
	var plane := Basis(Quaternion(Vector3.UP, normal))
	global_transform = Transform3D(plane.scaled_local(Vector3(_radius, 1.0, _radius)), point)
	visible = true


# Use the same world-space pool and surface as the wake, even on a vertical drop.
func press(roll: RollResponse, strength: float) -> void:
	if not roll.contact:
		return
	_finish_roll(roll)
	var drive := clampf(strength, 0.25, 1.0)
	_scatter(roll, drive, 8 + roundi(8.0 * drive))


func _scatter(roll: RollResponse, drive: float, count: int) -> void:
	_dust.visible = true
	_dust.global_position = roll.point
	_tail = _dust.lifetime
	var plane := Basis(Quaternion(Vector3.UP, roll.normal))
	var spray := roll.kind == RollResponse.WATER
	for i in count:
		var angle := TAU * (i + _rng.randf() * 0.56) / count
		var out := plane * Vector3.RIGHT.rotated(Vector3.UP, angle)
		var lift := _rng.randf_range(1.8, 3.4) if spray else _rng.randf_range(0.6, 1.3)
		var shove := _rng.randf_range(5.5, 9.0) * (0.65 + drive * 0.45 + 0.24 * _weight)
		var kick := out * shove + roll.normal * lift + roll.gust * 0.5
		var from := roll.point + out * 0.83 + roll.normal * 0.055
		_dust.emit_particle(Transform3D(Basis.IDENTITY, from), kick, Color.WHITE, Color.WHITE, EMIT)


func _end_spray() -> void:
	if _spray_length > 0.0:
		set_instance_shader_parameter("spray", Vector4.ZERO)
	_spray_length = 0.0
	_spray_phase = 0.0


# A thin veil bridges the foot to the separating puffs. Project it with the
# shadow so it rides the bank even during a short skip between contacts.
func _spray(stride: float, velocity: Vector3, scour: float) -> void:
	if scour <= 0.0 or _finish not in LOOSE or stride <= 0.0:
		_end_spray()
		return
	_spray_length = minf(SPRAY_LENGTH, _spray_length + stride)
	_spray_phase = fposmod(_spray_phase + stride * 0.25, 1.0)
	var back := -velocity.normalized()
	set_instance_shader_parameter("spray", Vector4(back.x, back.y, back.z, _scrape))
	set_instance_shader_parameter("swath", Vector2(_spray_length, _spray_phase))


func _wake(delta: float, point: Vector3, normal: Vector3, velocity: Vector3, roll: RollResponse, scour: float) -> bool:
	var speed := velocity.length()
	if _scrape != scour:
		_scrape = move_toward(_scrape, scour, delta * 10.0)
		_dust.set_instance_shader_parameter("scrape", _scrape)
	if speed < _min_speed * (1.0 - 0.42 * scour) or WorldFx.on_water():
		_end_spray()
		_rolling = false
		_tail = maxf(0.0, _tail - delta)
		_dust.visible = _tail > 0.00001
		return false
	var start := not _rolling or point.distance_to(_dust.global_position) > 2.0 * speed * delta + Tuning.RADIUS
	var previous := point if start else _dust.global_position
	_spray(point.distance_to(previous), velocity, scour)
	_dust.global_position = point
	_dust.visible = true
	_rolling = true
	_tail = _dust.lifetime
	var across := normal.cross(velocity).normalized()
	var drive := minf(speed / (_min_speed * 2.0), 1.0)
	var thrust := 0.0 if roll == null else maxf(roll.boost, roll.slam)
	var skid := 0.0 if roll == null else roll.drift
	var spray := _finish == RollResponse.WATER
	var wisp := _finish == RollResponse.CLOUD
	var rate := drive * (1.42 + 0.24 * _weight + 0.72 * skid + 0.58 * thrust)
	var count := _rate * minf(delta, 0.1) * lerpf(rate, 1.56, scour)
	if spray:
		count *= 1.35
	# Space sub-frame births along the contact path, even on a slow frame.
	if start:
		_carry = 1.0
	var births := floori(_carry + count)
	for i in births:
		var t := clampf((1.0 + i - _carry + _rng.randf_range(-0.32, 0.32)) / count, 0.0, 1.0)
		var out := across * _side
		var from := previous.lerp(point, t) + out * _rng.randf_range(0.14, 0.52) * (1.0 - 0.32 * scour) + normal * 0.07
		var fan := _rng.randf_range(2.2, 6.4) * drive * (1.0 + 0.56 * skid + 0.30 * _weight - 0.18 * scour)
		var lift := _rng.randf_range(0.6, 1.95) * (1.0 + 0.48 * thrust + 0.25 * scour)
		var kick := out * fan + normal * lift * (1.72 if spray else 1.0) - velocity * (0.18 * scour)
		if roll != null:
			kick += roll.gust * (1.0 if wisp else 0.35) - velocity * (0.06 * thrust)
		_dust.emit_particle(Transform3D(Basis.IDENTITY, from), kick, Color.WHITE, Color.WHITE, EMIT)
		_side = -_side
	_carry += count - births
	return start
