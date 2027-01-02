extends Node3D

signal landed(at: Vector3, direction: Vector3)

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Arena := preload("res://src/boss/arena.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const Shapes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const BrindleShower := preload("res://src/presentation/brindle_shower.gd")
const Rider := preload("res://src/presentation/brindle_rider.gd")
const FLOODLIGHTS := preload("res://assets/shaders/brindle_floodlights.tres")
const ScreenCards := preload("res://src/core/screen_cards.gd")

const LEDGER := preload("res://assets/models/world_one/fd_ledger_open.glb")
# The ledger comes down open on the free side of the wreck, propped up toward whoever caught him.
const LEDGER_REST := Vector3(2.2, 0.0, -3.1)
const LEDGER_FLIGHT := 0.5
const LEDGER_TILT := 0.6
const LEDGER_HALF := 1.1
const THROW := 13.2
const SKID := 4.2
const SKID_TIME := 0.55
const REBOUND := 0.23
const LIGHT_TIME := 1.05
const BANKS := 24
const BREAK_AT := 0.58
const BURST_TIMES := [0.24, 0.47, 0.70]
const PLATE_COLORS := [Rider.FUR, Rider.GOLD, Rider.INK]
const SCATTER := [Vector3(-4.6, 0.24, 0.2), Vector3(3.7, 0.24, -0.8), Vector3(1.85, 0.43, 0.9),
	Vector3(-2.65, 0.15, 1.2), Vector3(0.35, 0.12, 2.15)]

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
var _rider: Rider
var _launch: Transform3D
var _mark: Marker3D
var _portrait: Basis
var _camera: Camera3D
var _offset: Vector2
var _victor: Callable
var _scrap: MultiMeshInstance3D
var _plates: Array[Transform3D] = []
var _parts: Array[MeshInstance3D] = []
var _ledger: Node3D
var _settled_parts := 0
var _settled_plates := 0


class Wreckage:
	var meshes: Dictionary[String, ArrayMesh] = {}
	var plate := Shapes.bevel_prop_box(Vector3.ONE)
	var paint := Palette.solid(Color.WHITE, 0.0, false)
	var wings: ArrayMesh
	var strip: ArrayMesh
	var metal := Palette.unshaded(Color.WHITE)

	func _init() -> void:
		paint.vertex_color_use_as_albedo = true


static func seat_admiral(scooter: Node3D) -> void:
	if scooter != null and not scooter.has_node("Admiral"):
		scooter.set_meta(&"brindle_wreckage", _build_parts())
		var rider := Rider.new()
		rider.position = Vector3(-2.75, 3.78, 1.2)
		scooter.add_child(rider)


func stage(scooter: Node3D, fallback: Vector3, seconds: float, audio, reward_held := Callable()) -> Node3D:
	name = "RoutScooter"
	add_to_group(ScreenCards.FALLING)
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
	seat_admiral(scooter)
	if scooter != null:
		_rider = scooter.get_node("Admiral")
		_rider.reparent(self)
	else:
		_rider = Rider.new()
		add_child(_rider)
		_rider.global_transform = _start.translated_local(Rider.SEAT)
	_launch = _rider.global_transform
	_portrait = _start.basis.orthonormalized()
	var badge := Marker3D.new()
	badge.name = "AnchorBadge"
	_rider.get_node("Head").add_child(badge)
	badge.position = Vector3(0, 1.61, -0.47)
	badge.add_to_group("brindle_anchor_badge")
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
	var kit: Wreckage = scooter.get_meta(&"brindle_wreckage") if scooter != null and scooter.has_meta(&"brindle_wreckage") else _build_parts()
	var lamps := bank_lights(angle, kit)
	_lights = lamps.multimesh
	_lights.visible_instance_count = 0
	_floods = lamps.get_node("Floodlights")
	_floods.hide()
	add_child(lamps)
	_scatter_plates(kit)
	for label in kit.meshes:
		_add_part(label, kit.meshes[label])
	_ledger = open_ledger()
	_ledger.hide()
	add_child(_ledger)
	_shower_at(_start.origin, reward_held)
	return _wreck


static func open_ledger() -> Node3D:
	var book := LEDGER.instantiate() as Node3D
	book.name = "Ledger"
	return book


func _drop_ledger(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_ledger.show()
	var fall := clampf(seconds / LEDGER_FLIGHT, 0.0, 1.0)
	var point := _wreck.global_position + _portrait * LEDGER_REST * fall
	point.y = _arena.ground(point) + LEDGER_HALF * sin(LEDGER_TILT) + 4.0 * fall * (1.0 - fall) * 2.2
	var spare := 1.0 - fall
	_ledger.global_transform = Transform3D(_portrait * Basis(Vector3.UP, PI + 2.4 * spare) * Basis(Vector3.RIGHT, LEDGER_TILT + TAU * spare), point)


func frame_rout(victor: Callable) -> Marker3D:
	_mark = Marker3D.new()
	_mark.add_to_group("brindle_rout_focus")
	add_child(_mark)
	_mark.global_position = _start.origin
	_camera = get_viewport().get_camera_3d()
	if _camera != null:
		_victor = victor
		_offset = Vector2(_camera.h_offset, _camera.v_offset)
		var toward := _camera.global_basis.z.slide(Vector3.UP)
		if not toward.is_zero_approx():
			_portrait = Basis.looking_at(toward.normalized(), Vector3.UP)
		process_priority = 20
	return _mark


# Where the wreck lies in the end.
func resting_place() -> Vector3:
	return _strike + _downhill * SKID


func _exit_tree() -> void:
	_release_camera()


func _release_camera() -> void:
	if is_instance_valid(_mark) and _mark.is_in_group("brindle_rout_focus"):
		_mark.remove_from_group("brindle_rout_focus")
	if is_instance_valid(_camera):
		_camera.h_offset = _offset.x
		_camera.v_offset = _offset.y
	_camera = null


func _compose(flight: float, landed_for: float) -> void:
	if not is_instance_valid(_camera):
		return
	if _camera != get_viewport().get_camera_3d() or not _victor.is_valid() or _clock >= _flight + LIGHT_TIME:
		_release_camera()
		return
	var target := _camera.to_local(_rider.global_position.lerp(_wreck.global_position, 0.5))
	var ball := _camera.to_local(_victor.call())
	var hold := smoothstep(0.0, 0.32, flight) * (1.0 - smoothstep(0.54, LIGHT_TIME, landed_for))
	var kick := sin(TAU * minf(1.0, landed_for / 0.29)) * (1.0 - smoothstep(0.0, 0.29, landed_for))
	var reach := minf(4.5, maxf(0.0, -ball.z * 0.34))
	_camera.h_offset = _offset.x + hold * clampf((target.x - ball.x) * 0.5, -reach, reach)
	var headroom := clampf(ball.y - ball.z * 0.34, 0.0, 2.93)
	_camera.v_offset = _offset.y + hold * (clampf((target.y - ball.y) * 0.65, -0.65, headroom) - 0.35 * kick)


func stage_kit(kit: Node3D, motion: Dictionary, player_at: Vector3, seconds: float, audio, reward_held: Callable) -> Node3D:
	name = "RoutKit"
	add_to_group(ScreenCards.FALLING)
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
	for share in BURST_TIMES:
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


# Still in the air or on its bounce: cards and labels wait for it.
func falling() -> bool:
	return _clock < _flight + REBOUND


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
	at.y += 9.0 * flight * (1.0 - flight) + 0.43 * lift
	if flight == 1.0:
		at.y += _arena.ground(at) - _arena.ground(_strike)
	var pitch := -0.68 * sin(PI * minf(1.0, flight * 2.0)) + 0.28 * sin(PI * flight)
	var roll := -PI * 0.5 * smoothstep(0.34, 1.0, flight) + 0.32 * lift
	var spin := Basis(Vector3.UP, 0.85 * flight - 1.24 * slide) * _start.basis
	_wreck.global_transform = Transform3D(spin * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch), at)
	var landed_for := maxf(0.0, _clock - _flight)
	_throw_admiral(at, flight, landed_for, lift)
	_tumble(flight, landed_for)
	_drop_ledger(landed_for)
	_compose(flight, landed_for)
	if landed_for > 0.0:
		_kick_plates(landed_for)
	var wave := clampf((_clock - _flight - REBOUND) / (LIGHT_TIME - REBOUND), 0.0, 1.0)
	if wave > 0.0:
		if not _floods.visible:
			_floods.show()
		_floods.set_instance_shader_parameter("wave", wave)
		var lit := roundi(BANKS * smoothstep(0.19, 0.86, wave))
		if lit != _lights.visible_instance_count:
			_lights.visible_instance_count = lit


func _throw_admiral(at: Vector3, flight: float, landed_for: float, lift: float) -> void:
	var flinch := smoothstep(0.0, 0.28, flight)
	var fall := smoothstep(0.48, 1.0, flight)
	var slump := smoothstep(0.0, 0.32, landed_for)
	var facing := _launch.basis.orthonormalized().slerp(_portrait, flinch)
	facing = facing.scaled(_launch.basis.get_scale().lerp(Vector3.ONE, fall))
	var rider_at := at + (_launch.origin - _start.origin).lerp(_portrait * Vector3(-0.26, 1.4, -0.28), flinch)
	rider_at += _portrait * Vector3(-0.93, 0.0, -1.07) * fall
	rider_at.y = lerpf(rider_at.y, _arena.ground(rider_at) + 1.07 + 0.56 * lift, fall)
	var tilt := -0.31 * flinch - 0.63 * fall - 0.43 * slump + 0.22 * lift
	var lean := 0.28 * sin(PI * flight) + 0.24 * fall
	_rider.global_transform = Transform3D(facing * Basis(Vector3.RIGHT, lean) * Basis(Vector3.BACK, tilt), rider_at)
	_rider.pose(flight, landed_for)
	if _mark != null:
		_mark.global_position = rider_at + Vector3.UP * lerpf(2.64, 0.92, slump) * facing.get_scale().y


static func _block(surface: SurfaceTool, tint: Color, at: Vector3, size: Vector3, yaw := 0.0) -> void:
	surface.set_color(tint.srgb_to_linear())
	Shapes.bevel_box(surface, Vector3.ZERO, size, 0.035, 0.5, Transform3D(Basis(Vector3.UP, yaw), at))


static func _build_parts() -> Wreckage:
	var kit := Wreckage.new()
	kit.wings = _wing_lights()
	kit.strip = _bank_strip()
	var steel := Color("63838b")
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in [[Rider.INK, 0.52, 0.36], [steel, 0.37, 0.39], [Rider.GOLD, 0.28, 0.42], [Rider.INK, 0.14, 0.48]]:
		surface.set_color(band[0].srgb_to_linear())
		Shapes.bevel_cyl(surface, Vector3.ZERO, band[1], band[1], band[2], 16)
	for tooth in 16:
		var angle := TAU * tooth / 16
		_block(surface, Color("293538"), Vector3.BACK.rotated(Vector3.UP, angle) * 0.52, Vector3(0.15, 0.38, 0.09), angle)
	var tire := surface.commit()
	kit.meshes["FrontWheel"] = tire
	kit.meshes["RearWheel"] = tire
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_block(surface, steel, Vector3.ZERO, Vector3(1.55, 0.8, 0.95))
	_block(surface, Rider.COAT, Vector3.ZERO, Vector3(1.16, 0.86, 1.0))
	for side in [-1, 1]:
		for height in [-1, 1]:
			_block(surface, Rider.GOLD, Vector3(side * 0.67, height * 0.26, 0), Vector3(0.13, 0.13, 1.04))
	for slot in range(-2, 3):
		_block(surface, Rider.INK, Vector3(slot * 0.18, 0, 0), Vector3(0.1, 0.44, 1.03))
	kit.meshes["MotorHousing"] = surface.commit()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_block(surface, steel, Vector3.ZERO, Vector3(2.25, 0.22, 0.88))
	_block(surface, Rider.INK, Vector3.ZERO, Vector3(1.74, 0.3, 0.63))
	for side in [-1, 1]:
		_block(surface, Rider.GOLD, Vector3(side * 0.91, 0, 0), Vector3(0.12, 0.28, 0.9))
	kit.meshes["Deck"] = surface.commit()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_block(surface, steel, Vector3.ZERO, Vector3(0.16, 0.16, 1.52))
	_block(surface, Rider.GOLD, Vector3.BACK * 0.7, Vector3(1.74, 0.16, 0.16))
	for side in [-1, 1]:
		_block(surface, Rider.INK, Vector3(side * 0.72, 0, 0.7), Vector3(0.46, 0.24, 0.24))
	kit.meshes["Handlebars"] = surface.commit()
	return kit


func _add_part(label: String, mesh: ArrayMesh) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = _scrap.material_override
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	LoosePaint.wear(part)
	part.hide()
	add_child(part)
	_parts.append(part)


func _tumble(flight: float, seconds: float) -> void:
	if flight < BREAK_AT or _settled_parts == _parts.size():
		return
	if not _parts[0].visible:
		_wreck.get_child(0).hide()
		for piece in _parts:
			piece.show()
	var split := (flight - BREAK_AT) / (1.0 - BREAK_AT)
	for index in range(_settled_parts, _parts.size()):
		var part := _parts[index]
		var rest: Vector3 = SCATTER[index]
		var arc := minf(1.0, seconds / (0.44 + 0.055 * index))
		var skip := clampf((seconds - 0.44 - 0.055 * index) / 0.22, 0.0, 1.0)
		var hop := 4.0 * arc * (1.0 - arc) + skip * (1.0 - skip)
		var spread := 0.56 * split + 0.36 * arc + 0.08 * skip
		var point := _wreck.global_position + _portrait * Vector3(rest.x, 0, rest.z) * spread
		point.y = lerpf(point.y, _arena.ground(point) + rest.y, split) + split * (1.0 - split) * (5.0 - index)
		point.y += hop * (2.25 - index * 0.34)
		var turn := (1.0 - split) * 4.3 + (1.0 - arc) * (7.8 - index) + 0.62 * (1.0 - skip)
		var spin := Basis(Vector3.RIGHT, turn if index % 2 else -turn) * Basis(Vector3.UP, turn * 1.4 + index * 0.71)
		part.global_transform = Transform3D(_portrait * spin, point)
		if skip == 1.0:
			_settled_parts = index + 1


func _scatter_plates(kit: Wreckage) -> void:
	_scrap = MultiMeshInstance3D.new()
	_scrap.name = "ThrownPlating"
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_colors = true
	pieces.mesh = kit.plate
	pieces.instance_count = 42
	_scrap.material_override = LoosePaint.of(kit.paint)
	_scrap.multimesh = pieces
	_scrap.hide()
	add_child(_scrap)
	_scrap.global_position = _strike
	for index in pieces.instance_count:
		var bearing := index * 2.4
		var at := Arena.dir(bearing) * (2.0 + 0.29 * index)
		var size := 0.29 + 0.38 * absf(sin(index * 5.2))
		at.y = _arena.ground(_strike + at) - _strike.y + size * 0.14
		var slab := Basis(Vector3.UP, bearing * 3.7).scaled_local(Vector3(1.0 + 0.42 * cos(index), 0.28, 0.63) * size)
		_plates.append(Transform3D(slab, at))
		pieces.set_instance_color(index, PLATE_COLORS[index % 3].srgb_to_linear())


func _kick_plates(seconds: float) -> void:
	if _settled_plates == _plates.size():
		return
	if not _scrap.visible:
		_scrap.show()
	var reached := mini(_plates.size(), ceili(seconds / 0.011))
	var pieces := _scrap.multimesh
	if pieces.visible_instance_count != reached:
		pieces.visible_instance_count = reached
	for index in range(_settled_plates, reached):
		var rest := _plates[index]
		var wave := seconds - 0.011 * index
		var rise := clampf(wave / 0.34, 0.0, 1.0)
		var skip := clampf((wave - 0.34) / 0.19, 0.0, 1.0)
		var hop := 4.0 * rise * (1.0 - rise) + 0.86 * skip * (1.0 - skip)
		var point := rest.origin * Vector3(0.77 + 0.23 * rise, 1.0, 0.77 + 0.23 * rise)
		point.y += hop * (1.2 + 0.75 * sin(index))
		var tumble := Basis(Vector3.RIGHT, TAU * rise + 0.54 * hop) * rest.basis
		pieces.set_instance_transform(index, Transform3D(tumble, point))
		if skip == 1.0:
			_settled_plates = index + 1


func _pose_kit(flight: float, bounce: float, settle: float) -> void:
	var drop := flight * flight
	var recoil := sin(PI * minf(1.0, flight * 2.8))
	var tilt := float(_motion.tilt) * drop - 0.32 * recoil - 0.18 * bounce
	var twist := float(_motion.twist) * (flight * (2.0 - flight) + 0.08 * settle)
	var spin := Basis(Vector3.UP.cross(_downhill), tilt) * Basis(Vector3.UP, twist)
	var at := _start.origin.lerp(_strike, drop) + _downhill * (0.54 * settle - 0.35 * recoil)
	at.y += float(_motion.lift) * 4.0 * flight * (1.0 - flight) + 0.38 * bounce - float(_motion.sink) * drop
	_wreck.global_transform = Transform3D(spin, at)


static func bank_lights(origin_angle: float, kit: Wreckage = null) -> MultiMeshInstance3D:
	var lamps := MultiMeshInstance3D.new()
	lamps.name = "VictoryLights"
	lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gain := FlashGuard.spike(1.0, 1.6)
	var metal := kit.metal if kit != null else Palette.unshaded(Color.WHITE)
	metal.albedo_color = Color(gain, gain, gain)
	metal.vertex_color_use_as_albedo = true
	lamps.material_override = metal
	lamps.multimesh = _banks(kit.wings if kit != null else _wing_lights(), origin_angle)
	var floods := MultiMeshInstance3D.new()
	floods.name = "Floodlights"
	floods.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floods.multimesh = _banks(kit.strip if kit != null else _bank_strip(), origin_angle)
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
