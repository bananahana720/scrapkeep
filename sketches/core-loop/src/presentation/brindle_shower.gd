extends Node2D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const GLOW := preload("res://assets/ui/crest_glow.svg")
const DUST := preload("res://assets/ui/brindle_dust.svg")
const SHARDS := preload("res://assets/shaders/brindle_shower.gdshader")
const HIT_STOP := 0.08
const FLARE_END := 0.23
const SPRAY_TIME := 1.48
const COOL_TIME := 2.32
const INK := Color("142027")
const WHITE_HOT := Color("fff8db")
const HEAT := Color("ff7014")

var _catch: Vector3
var _crash: Vector3
var _landing: float
var _reward_held: Callable
var _clock := 0.0
var _spray: MultiMeshInstance3D
var _rain: MultiMeshInstance3D


func stage(caught: Vector3, strike: Vector3, seconds: float, reward_held: Callable) -> void:
	name = "BrindleShower"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_catch = caught
	_crash = strike + Vector3.DOWN * 0.88
	_landing = seconds
	_reward_held = reward_held
	_spray = batch(82, SPRAY_TIME, 9.0)
	_rain = batch(126, COOL_TIME, 11.0)
	for burst in [_spray, _rain]:
		burst.hide()
		add_child(burst)
	_spray.global_position = _catch
	_rain.global_position = _crash


static func batch(count: int, seconds: float, reach: float) -> MultiMeshInstance3D:
	var dice := RandomNumberGenerator.new()
	dice.seed = 472 + count
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_custom_data = true
	pieces.mesh = QuadMesh.new()
	pieces.instance_count = count
	pieces.custom_aabb = AABB(Vector3(-12, -1, -12), Vector3(24, 18, 24))
	for index in count:
		var angle := dice.randf_range(0.0, TAU)
		var span := seconds * dice.randf_range(0.34, 1.0)
		var scatter := Vector2.from_angle(angle) * dice.randf_range(1.6, reach)
		pieces.set_instance_transform(index, Transform3D.IDENTITY)
		pieces.set_instance_custom_data(index, Color(scatter.x, scatter.y, span, dice.randf_range(0.65, 1.65)))
	var material := ShaderMaterial.new()
	material.shader = SHARDS
	var burst := MultiMeshInstance3D.new()
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst.multimesh = pieces
	burst.material_override = material
	return burst


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if get_tree().paused and not (_reward_held.is_valid() and _reward_held.call()):
		return
	_clock += delta
	if _clock >= _landing + COOL_TIME:
		queue_free()
	else:
		_step_burst(_spray, _clock - HIT_STOP, SPRAY_TIME)
		_step_burst(_rain, _clock - _landing, COOL_TIME)
		queue_redraw()


func _step_burst(burst: MultiMeshInstance3D, time: float, span: float) -> void:
	burst.visible = time >= 0.0 and time < span
	if burst.visible:
		burst.set_instance_shader_parameter("age", time)
		burst.set_instance_shader_parameter("heat", FlashGuard.alpha(1.0))


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var screen := get_viewport_rect().size
	var scale_px := screen.y / 720.0
	var since_crash := _clock - _landing
	if _clock < FLARE_END and not camera.is_position_behind(_catch):
		_flash(camera.unproject_position(_catch), screen)
	if since_crash >= 0.0 and not camera.is_position_behind(_crash):
		_dust(camera, since_crash, scale_px)


func _glow(at: Vector2, extent: Vector2, tint: Color) -> void:
	draw_texture_rect(GLOW, Rect2(at - extent, extent * 2.0), false, tint)


static func flash_strength(seconds: float) -> float:
	return FlashGuard.alpha(1.0 - smoothstep(0.025, 0.17, seconds))


func _flash(at: Vector2, screen: Vector2) -> void:
	var light := flash_strength(_clock)
	var flare := FlashGuard.alpha(1.0 - smoothstep(HIT_STOP, FLARE_END, _clock))
	var radius := screen.y * (0.22 + _clock * 1.9)
	draw_rect(Rect2(Vector2.ZERO, screen), Color(WHITE_HOT, light * 0.85))
	_glow(at, Vector2.ONE * screen.y * 0.64, Color(HEAT, flare * 0.62))
	if FlashGuard.on or flare < 0.001:
		return
	for index in 15:
		var axis := Vector2.from_angle(index * TAU / 15.0 - 0.21 + 0.13 * sin(index * 5.3))
		var reach := radius * (1.0 + 0.47 * cos(index * 7.9))
		var base := at + axis * reach * smoothstep(0.04, 0.24, _clock) * 0.62
		var corner := axis.orthogonal() * radius * 0.095 * flare
		draw_colored_polygon([base - corner, at + axis * reach, base + corner], Color(WHITE_HOT, flare))
	_glow(at, Vector2.ONE * radius, Color(Color.WHITE, flare))
	_glow(at, Vector2(screen.x, screen.y * 0.08), Color(Color.WHITE, light))


func _dust(camera: Camera3D, time: float, scale_px: float) -> void:
	var roll := 1.0 - pow(1.0 - minf(time / 1.85, 1.0), 3.0)
	var fade := 1.0 - smoothstep(0.18, 1.84, time)
	if fade <= 0.0:
		return
	var centre := camera.unproject_position(_crash)
	var plume := Vector2(160, 275) * scale_px * (0.24 + roll)
	_glow(centre - Vector2(0, plume.y * 0.63), plume, Color(INK, 0.62 * fade))
	_glow(centre, Vector2(210, 80) * scale_px, Color(HEAT, FlashGuard.alpha(0.72 * fade)))
	for index in 18:
		var axis := Vector2.from_angle(index * TAU / 18.0)
		var point := _crash + Vector3(axis.x, 0.0, axis.y) * roll * (8.5 + sin(4.0 * index))
		if camera.is_position_behind(point):
			continue
		var at := camera.unproject_position(point)
		var metre := minf(at.distance_to(camera.unproject_position(point + camera.global_basis.x)), 72.0 * scale_px)
		var height := (0.52 + 2.05 * roll) * (1.0 + 0.32 * sin(27.7 * index)) * metre
		var size_px := Vector2(height * (3.8 - roll), height)
		var rect := Rect2(at - size_px * Vector2(0.5, 0.81), size_px)
		if at.x < centre.x:
			rect.size.x *= -1.0
		var strength := fade * (0.22 if at.y > centre.y else 0.62)
		_glow(at, size_px * Vector2(0.75, 0.59), Color(INK, strength * 0.58))
		draw_texture_rect(DUST, rect, false, Color(Color.WHITE, strength))
