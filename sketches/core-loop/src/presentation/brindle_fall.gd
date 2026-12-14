extends Node3D

signal landed(at: Vector3, direction: Vector3)

const Arena := preload("res://src/boss/arena.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const BrindleShower := preload("res://src/presentation/brindle_shower.gd")
const FLOODLIGHTS := preload("res://assets/shaders/brindle_floodlights.tres")

const THROW := 13.2
const SKID := 4.2
const SKID_TIME := 0.55
const REBOUND := 0.23
const LIGHT_TIME := 1.05
const BANKS := 24

var _arena: Node3D
var _motion: Dictionary
var _audio
var _wreck := Node3D.new()
var _start: Transform3D
var _strike: Vector3
var _downhill: Vector3
var _flight: float
var _clock := 0.0
var _lights: MultiMesh
var _floods: MultiMeshInstance3D
var _shower: BrindleShower


func stage(scooter: Node3D, fallback: Vector3, seconds: float, audio, reward_held := Callable()) -> Node3D:
	name = "RoutScooter"
	_arena = get_parent()
	_audio = audio
	_flight = seconds
	_start = scooter.global_transform if scooter != null else Transform3D(Basis.IDENTITY, fallback)
	var angle: float = _arena.angle_of(_start.origin)
	_downhill = (-Arena.dir(angle) + 0.25 * Arena.tangent(angle)).normalized()
	_strike = _start.origin + _downhill * THROW
	_strike.y = _arena.ground(_strike) + 0.98
	add_child(_wreck)
	_wreck.global_transform = _start
	var model := scooter.get_node_or_null("ScooterModel") if scooter != null else null
	if model != null:
		var chase := BossModel.player_of(model)
		if chase != null:
			chase.stop()
		model.reparent(_wreck, false)
	else:
		var hull := MeshInstance3D.new()
		hull.mesh = BoxMesh.new()
		hull.mesh.size = Vector3(2.0, 1.0, 2.8)
		hull.material_override = Palette.solid(Palette.BRASS, 0.8)
		_wreck.add_child(hull)
	var lamps := bank_lights(angle)
	_lights = lamps.multimesh
	_lights.visible_instance_count = 0
	_floods = lamps.get_node("Floodlights")
	_floods.hide()
	add_child(lamps)
	_shower_at(_start.origin, reward_held)
	return _wreck


func stage_kit(kit: Node3D, motion: Dictionary, player_at: Vector3, seconds: float, audio, reward_held: Callable) -> Node3D:
	name = "RoutKit"
	_arena = get_parent()
	_audio = audio
	_flight = seconds
	_motion = motion
	_start = Transform3D(Basis.IDENTITY, kit.global_position + Vector3.UP * 0.88)
	var away := (_start.origin - player_at) * Vector3(1, 0, 1)
	_downhill = away.normalized().rotated(Vector3.UP, 0.85) if not away.is_zero_approx() else Vector3.RIGHT
	_strike = _start.origin + _downhill * float(motion.travel)
	add_child(_wreck)
	_wreck.global_transform = _start
	kit.reparent(_wreck, true)
	_shower_at(_start.origin + Vector3.UP * 1.2, reward_held)
	return _wreck


func _shower_at(at: Vector3, reward_held: Callable) -> void:
	_shower = BrindleShower.new()
	add_child(_shower)
	_shower.stage(at, _strike, _flight, reward_held)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var before := _clock
	_clock += delta
	_pose()
	for share in [0.24, 0.47, 0.70]:
		if before < _flight * share and _clock >= _flight * share:
			FxLibrary.burst(_arena, "steam_puff", _wreck.global_position, 5, Color("635448"))
			FxLibrary.burst(_arena, "brass_spark", _wreck.global_position, 6)
	if before < _flight and _clock >= _flight:
		var floor_hit := _strike + Vector3.DOWN * 0.88
		landed.emit(floor_hit, _downhill)
		FxLibrary.burst(_arena, "slam_ring", floor_hit, 48, Palette.AMBER)
		FxLibrary.burst(_arena, "slam_dust", floor_hit)
		if _audio != null:
			_audio.play_at("slammed", floor_hit, 0.0, 0.74, "SFX", "womp")
	if before < _flight + REBOUND and _clock >= _flight + REBOUND:
		var scrape := _wreck.global_position + Vector3.DOWN * (0.85 - float(_motion.get("sink", 0.0)))
		FxLibrary.burst(_arena, "brass_spark", scrape)
		FxLibrary.burst(_arena, "steam_puff", _wreck.global_position)
		if _audio != null:
			_audio.play_at("slammed", scrape, -3.0, 0.82, "SFX", "smash_crack")
	if _clock >= _flight + LIGHT_TIME:
		set_process(false)


func settle() -> void:
	if not is_inside_tree():
		return
	if is_instance_valid(_shower):
		_shower.hide()
		_shower.queue_free()
	_clock = _flight + LIGHT_TIME
	_pose()
	set_process(false)


func _pose() -> void:
	var flight := clampf((_clock - BrindleShower.HIT_STOP) / (_flight - BrindleShower.HIT_STOP), 0.0, 1.0)
	var skid := clampf((_clock - _flight) / SKID_TIME, 0.0, 1.0)
	var bounce := clampf((_clock - _flight) / REBOUND, 0.0, 1.0)
	var lift := 4.0 * bounce * (1.0 - bounce)
	var slide := skid * (2.0 - skid)
	if not _motion.is_empty():
		_pose_kit(flight, lift, slide)
		return
	var at := _start.origin.lerp(_strike, flight) + _downhill * SKID * slide
	at.y += 10.0 * flight * (1.0 - flight) + 0.43 * lift
	if flight == 1.0:
		at.y += _arena.ground(at) - _arena.ground(_strike)
	var pitch := PI * flight * flight - 0.38 * sin(PI * minf(1.0, flight * 3.0))
	var roll := -PI * 0.5 * flight + 0.32 * lift
	var spin := Basis(Vector3.UP, 0.85 * flight - 1.24 * slide) * _start.basis
	_wreck.global_transform = Transform3D(spin * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch), at)
	var wave := clampf((_clock - _flight - REBOUND) / (LIGHT_TIME - REBOUND), 0.0, 1.0)
	_floods.visible = wave > 0.0
	_floods.set_instance_shader_parameter("wave", wave)
	_lights.visible_instance_count = roundi(BANKS * smoothstep(0.19, 0.86, wave))


func _pose_kit(flight: float, bounce: float, settle: float) -> void:
	var drop := flight * flight
	var recoil := sin(PI * minf(1.0, flight * 2.8))
	var tilt := float(_motion.tilt) * drop - 0.32 * recoil - 0.18 * bounce
	var twist := float(_motion.twist) * (flight * (2.0 - flight) + 0.08 * settle)
	var spin := Basis(Vector3.UP.cross(_downhill), tilt) * Basis(Vector3.UP, twist)
	var at := _start.origin.lerp(_strike, drop) + _downhill * (0.54 * settle - 0.35 * recoil)
	at.y += float(_motion.lift) * 4.0 * flight * (1.0 - flight) + 0.38 * bounce - float(_motion.sink) * drop
	_wreck.global_transform = Transform3D(spin, at)


static func bank_lights(origin_angle: float) -> MultiMeshInstance3D:
	var lamps := MultiMeshInstance3D.new()
	lamps.name = "VictoryLights"
	lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gain := FlashGuard.spike(1.0, 1.6)
	var metal := Palette.unshaded(Color(gain, gain, gain))
	metal.vertex_color_use_as_albedo = true
	lamps.material_override = metal
	lamps.multimesh = _banks(_wing_lights(), origin_angle)
	var floods := MultiMeshInstance3D.new()
	floods.name = "Floodlights"
	floods.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floods.multimesh = _banks(_bank_strip(), origin_angle)
	floods.material_override = FLOODLIGHTS
	floods.set_instance_shader_parameter("gain", FlashGuard.alpha(1.0))
	floods.set_instance_shader_parameter("banks", float(BANKS))
	lamps.add_child(floods)
	return lamps


static func _banks(mesh: ArrayMesh, origin_angle: float) -> MultiMesh:
	var lights := MultiMesh.new()
	lights.transform_format = MultiMesh.TRANSFORM_3D
	lights.mesh = mesh
	lights.instance_count = BANKS
	for index in BANKS:
		var step := ceili(index * 0.5) * (-1 if index % 2 else 1)
		var angle := origin_angle + TAU * step / BANKS
		lights.set_instance_transform(index, Transform3D(Basis(Vector3.UP, -angle), Vector3.ZERO))
	return lights


static func _bank_strip() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for column in 3:
		for tier in 5:
			for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				var point := (Vector2(column, tier) + Vector2(corner)) / Vector2(3, 5)
				var radius := Arena.BANK_R - 10.0 * (1.0 - point.y)
				var angle := (point.x - 0.5) * TAU / BANKS
				surface.set_uv(point)
				surface.add_vertex(Arena.dir(angle) * radius + Vector3.UP * (Arena.surface_height(radius) + 0.09))
	return surface.commit()


static func _wing_lights() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gold := Color("ffac29")
	var mint := Color("40faca")
	for side in [-1.0, 1.0]:
		for tier in 3:
			var base := 48.8 + tier * 1.7
			var reach := 4.4 + tier * 0.86
			_lamp(surface, side, Palette.CHARCOAL, [1.55, base, reach - 0.9, base + 0.6, reach, base + 2.3, 1.55, base + 1.55])
			_lamp(surface, side, gold if tier != 1 else mint, [1.8, base + 0.35, reach - 1.05, base + 0.9, reach - 0.52, base + 1.9, 1.8, base + 1.23], 0.08)
		_lamp(surface, side, Palette.CHARCOAL, [0, 47.3, 2.0, 50.6, 0, 54.1, 0, 50.6])
		_lamp(surface, side, gold, [0, 47.9, 1.65, 50.6, 0, 53.5, 0, 50.6], 0.16)
		_lamp(surface, side, Palette.CHARCOAL, [0, 48.65, 1.2, 50.6, 0, 52.75, 0, 50.6], 0.32)
		_lamp(surface, side, mint, [0, 49.1, 0.7, 50.6, 0, 52.25, 0, 50.6], 0.45)
	return surface.commit()


static func _lamp(surface: SurfaceTool, side: float, tint: Color, points: Array, lift := 0.0) -> void:
	surface.set_color(tint.srgb_to_linear())
	for offset in [0, 2, 4, 0, 4, 6]:
		var radius := lerpf(50.6, points[offset + 1], 0.82)
		var across: float = points[offset] * side * 0.82
		surface.add_vertex(Arena.dir(across / radius) * radius + Vector3.UP * (Arena.surface_height(radius) + 0.12 + lift))
