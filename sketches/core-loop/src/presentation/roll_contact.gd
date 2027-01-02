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

# Metres below the ball at which its shadow is first seen, and the height up to which a hop looks as it always did.
const REACH := 25.0
const HOP := 2.0
# Ground that lies further than this above or below the last ground is another floor: the shadow fades over to it.
const STEP_M := 0.8
const FADE_S := 0.12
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
var _firm := false
var _weight := 0.0
var _wet := false
var _scrape := 0.0
var _spray_length := 0.0
var _spray_phase := 0.0
# The floor the shadow lies on, and the one it is leaving.
var _foot := Vector3.ZERO
var _up := Vector3.UP
var _share := 0.0
var _rest: MeshInstance3D
var _rest_foot := Vector3.ZERO
var _rest_up := Vector3.UP
var _rest_share := 0.0
var _dry := 1.0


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
	_rest = MeshInstance3D.new()
	_rest.name = "LeavingShadow"
	_rest.mesh = patch
	_rest.top_level = true
	_rest.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rest.extra_cull_margin = SPRAY_LENGTH
	_rest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rest)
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
	_rest.visible = false
	_share = 0.0
	_rest_share = 0.0
	_dry = 1.0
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
	_firm = false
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
		_foot = point
		_up = normal
		_share = 0.0 if _wet else 1.0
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
			_leave()
			visible = false
		else:
			normal = hit.normal
			var gap := (at - (hit.position as Vector3)).dot(normal) - Tuning.RADIUS
			point = hit.position
			var wet := gap > 1.0 and roll != null and roll.over_water(point)
			_dry = move_toward(_dry, 0.0 if wet else 1.0, delta / FADE_S)
			# Brief skips along a steep bank still pull loose grit past the foot.
			# Reuse the shadow hit. Neither the tread nor the contact state bridges air.
			if _rolling and _air < SKIM_TIME and gap < SKIM_GAP and normal.y < 0.86 and _finish != RollResponse.WATER:
				point = at - normal * (Tuning.RADIUS + gap)
				scour = 1.0 - 0.55 * smoothstep(0.0, SKIM_GAP, gap)
			_fall(delta, at, point, normal, maxf(0.0, gap))
	_fade_rest(delta, at)
	var travel := state.velocity.slide(normal) if touching or scour > 0.0 else Vector3.ZERO
	return _wake(delta, point, normal, travel, roll, scour)


func _finish_roll(roll: RollResponse) -> void:
	if not is_equal_approx(_weight, roll.weight):
		_weight = roll.weight
		_settled = false
	_firm = roll.firm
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
	mat.set_shader_parameter("glint", roll.glint())


# The spot of a floor straight below the ball.
static func _below(at: Vector3, foot: Vector3, up: Vector3) -> Vector3:
	return Vector3(at.x, foot.y - ((at.x - foot.x) * up.x + (at.z - foot.z) * up.z) / maxf(up.y, 0.2), at.z)


func _leave() -> void:
	if _share > _rest_share:
		_rest_foot = _foot
		_rest_up = _up
		_rest_share = _share
		_rest.set_instance_shader_parameter("bounce", get_instance_shader_parameter("bounce"))
	_share = 0.0


# In flight the shadow lies on the floor straight below. A step up or down fades from one floor to the other.
func _fall(delta: float, at: Vector3, point: Vector3, normal: Vector3, gap: float) -> void:
	var last := _below(at, _foot, _up)
	var last_gap := (at - last).dot(_up) - Tuning.RADIUS
	var fresh := _share <= 0.0 and _rest_share <= 0.0
	if gap <= HOP and (fresh or last_gap <= HOP):
		_share = 1.0
		_up = normal
		_foot = point
	else:
		if absf(last.y - point.y) > STEP_M or _share <= 0.0:
			var rest := _below(at, _rest_foot, _rest_up)
			if _rest_share > 0.0 and absf(rest.y - point.y) <= STEP_M:
				var share := _rest_share
				var up := _rest_up
				_rest_share = 0.0
				_leave()
				_share = share
				_up = up
			elif _rest_share <= 0.0 or _share <= 0.0 or last_gap < 0.0:
				_leave()
				_up = normal
			else:
				# Two floors are still changing places. The third waits its turn.
				point = last
				normal = _up
		_foot = point
		_up = normal if gap <= HOP else _up.lerp(normal, 1.0 - exp(-12.0 * delta)).normalized()
		_share = minf(1.0, _share + delta / FADE_S)
		gap = maxf(0.0, (at - _foot).dot(_up) - Tuning.RADIUS)
	_shadow(_foot, _up, gap, at.y - _foot.y - Tuning.RADIUS, _share)


func _fade_rest(delta: float, at: Vector3) -> void:
	_rest_share = maxf(0.0, _rest_share - delta / FADE_S)
	var foot := _below(at, _rest_foot, _rest_up)
	var gap := (at - foot).dot(_rest_up) - Tuning.RADIUS
	_rest.visible = _rest_share > 0.0 and gap > -0.25
	if _rest.visible:
		_lay(_rest, foot, _rest_up, maxf(0.0, gap), at.y - foot.y - Tuning.RADIUS, _rest_share)


func _shadow(point: Vector3, normal: Vector3, gap: float, drop := 0.0, share := 1.0) -> void:
	var settled := gap == 0.0 and _press == 0.0 and share == 1.0
	if settled and _settled:
		global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)).scaled_local(Vector3(_radius, 1.0, _radius)), point)
	else:
		_settled = settled
		_radius = _lay(self, point, normal, gap, drop, share)
	visible = true


# Soft, wide and faint from high up. Tighter and darker as the ground comes closer.
func _lay(patch: MeshInstance3D, point: Vector3, normal: Vector3, gap: float, drop: float, share: float) -> float:
	var weight := smoothstep(0.0, SETTLE, _press)
	var radius := 1.44 - 0.23 * weight + 0.56 * smoothstep(0.05, 1.60, gap) + 0.9 * smoothstep(HOP, 20.0, gap)
	var strength := (0.96 + 0.04 * weight) * (1.0 - 0.48 * smoothstep(0.05, 1.35, gap))
	radius *= 1.0 + _weight * 0.15
	var height := 1.0 - smoothstep(1.0, 6.0, minf(gap, HOP))
	if gap > HOP:
		height *= 1.0 - pow(minf(1.0, (gap - HOP) / (REACH - HOP)), 3.0)
	height *= 1.0 - smoothstep(REACH - 4.0, REACH, drop)
	# No dark spot stands on water: from a hop's height on there is none.
	height *= lerpf(1.0 - smoothstep(1.0, HOP, gap), 1.0, _dry)
	patch.set_instance_shader_parameter("opacity", minf(1.0, strength + 0.08 * _weight) * height * share)
	patch.set_instance_shader_parameter("loft", smoothstep(HOP, 6.0, gap))
	patch.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)).scaled_local(Vector3(radius, 1.0, radius)), point)
	return radius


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
	if scour <= 0.0 or not (_finish in LOOSE or _firm) or stride <= 0.0:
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
