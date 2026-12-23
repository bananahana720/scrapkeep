extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const SOUND := "res://assets/audio/foley/%s.wav"
const HEAR_M := 160.0
const TURN_S := 0.24

var busy := true
var _player
var _range_sq: float
var _head := Node3D.new()
var _tool := Node3D.new()
var _sound: AudioStreamPlayer3D
var _phase := 0.0
var _next_sound := 0.0
var _turn := 0.0
var _from := 0.0
var _spot: float
var _cue: String
var _sparks: Array[MeshInstance3D] = []


func setup(row: Dictionary, player, facing: Vector3, height: float) -> void:
	name = "CampWork"
	_player = player
	_range_sq = float(row.alert) ** 2
	_spot = float(row.spot)
	_phase = float(absi(hash(Vector3i(global_position.round()))) % 103) * 0.049
	rotation.y = atan2(-facing.x, -facing.z)
	add_child(_head)
	_head.position.y = height * 0.74
	_box(_head, Vector3(0, 0, -0.32), Vector3(1.15, 0.72, 1.04), Palette.CHARCOAL)
	_box(_head, Vector3(0, 0.37, -0.35), Vector3(1.32, 0.16, 1.24), Palette.COPPER)
	_box(_head, Vector3(0, 0, -0.86), Vector3(0.86, 0.26, 0.1), Palette.ARC, 1.1)
	add_child(_tool)
	_tool.position = Vector3(0, 0.1, -_spot)
	_cue = row.cue
	_fit(row.tool)
	_sound = AudioStreamPlayer3D.new()
	_sound.name = "WorkSound"
	_sound.stream = load(SOUND % row.sound)
	_sound.bus = &"SFX"
	_sound.volume_db = -12.0
	_sound.unit_size = 30.0
	_sound.max_distance = HEAR_M
	add_child(_sound)
	step(0.0)


func _fit(tool: String) -> void:
	match tool:
		"torch":
			_welder()
		"ram":
			_box(self, Vector3(0, -0.68, -_spot), Vector3(2.1, 0.45, 1.4), Palette.VERDIGRIS)
			_box(self, Vector3(0, -0.39, -_spot), Vector3(1.35, 0.17, 1.0), Palette.COPPER)
			_box(_tool, Vector3(0, 0.45, 0), Vector3(0.3, 1.2, 0.3), Palette.STEEL)
			_box(_tool, Vector3.ZERO, Vector3(0.95, 0.46, 0.75), Palette.BRASS)
		"magnet", "hook":
			_box(_tool, Vector3(0, 0.8, 0.8), Vector3(0.25, 0.22, 2.1), Palette.STEEL)
			_box(_tool, Vector3(0, 0.4, 0), Vector3(0.13, 0.95, 0.13), Palette.CABLE)
			if tool == "magnet":
				_box(_tool, Vector3.ZERO, Vector3(1.1, 0.28, 0.74), Palette.COPPER)
				for i in 3:
					_box(_tool, Vector3(0, -0.24 - i * 0.14, 0), Vector3(1.92, 0.11, 1.1), Palette.SLATE)
			else:
				_box(_tool, Vector3(0, -0.42, 0), Vector3(0.6, 0.88, 0.6), Palette.SODIUM, 1.2)
				for y in [-0.94, 0.08]:
					_box(_tool, Vector3(0, y, 0), Vector3(0.88, 0.16, 0.88), Palette.CHARCOAL)
		"jack":
			_box(_tool, Vector3.ZERO, Vector3(0.32, 3.1, 0.42), Palette.COPPER)
			_box(_tool, Vector3(0, 1.49, 0), Vector3(2.6, 0.32, 0.58), Palette.SANDSTONE)
			for side in [-1, 1]:
				_box(_tool, Vector3(0.4 * side, 1.0, 0), Vector3(0.19, 1.2, 0.32), Palette.BRASS).rotation.z = -0.8 * side
		"auger":
			_box(_tool, Vector3.ZERO, Vector3(0.34, 2.6, 0.34), Palette.STEEL)
			for i in 6:
				var tooth := _box(_tool, Vector3(0, -1.0 + i * 0.29, 0), Vector3(0.65 + i * 0.09, 0.21, 0.34), Palette.BRASS)
				tooth.rotation.y = i * 0.74
		"shears":
			_box(self, Vector3(0, 0.1, -_spot), Vector3(3.6, 0.13, 0.13), Palette.SAND)
			for side in [-1, 1]:
				_box(_tool, Vector3.ZERO, Vector3(1.8, 0.17, 0.24), Palette.STEEL).rotation.z = side * 0.5
			_box(_tool, Vector3.ZERO, Vector3(0.46, 0.46, 0.42), Palette.COPPER)
		"yard":
			_box(_tool, Vector3(0, 0.8, 0), Vector3(3.0, 0.16, 0.16), Palette.COPPER)
			for i in 5:
				var cloth := _box(_tool, Vector3(0.22 * i, 0.58 - i * 0.41, -0.12 * sin(i * 0.78)),
					Vector3(2.52 - 0.44 * i, 0.45, 0.1), Palette.SAND if i != 1 else Palette.VERDIGRIS)
				cloth.rotation.x = 0.22 * cos(i * 0.78)
		"drum":
			_box(self, Vector3(0, -0.72, -_spot), Vector3(0.42, 1.6, 0.42), Palette.CHARCOAL)
			for i in 3:
				_box(_tool, Vector3(0, -0.3 + i * 0.21, 0), Vector3(1.4, 0.18, 1.4), Palette.SAND).rotation.y = i * 0.45
			_box(_tool, Vector3(0.9, 0.25, 0), Vector3(1.85, 0.17, 0.19), Palette.COPPER)


func _welder() -> void:
	for side in [-1.0, 1.0]:
		_box(self, Vector3(side * 0.6, -0.31, -_spot * 0.58), Vector3(0.14, 0.22, _spot), Palette.CHARCOAL)
		_box(self, Vector3(side * 0.6, -0.51, -_spot * 0.52), Vector3(0.11, 0.12, _spot), Palette.COPPER).rotation.x = 0.42
	_box(self, Vector3(0, -0.14, -_spot), Vector3(2.2, 0.18, 1.0), Palette.RUST)
	_box(self, Vector3(0, -0.02, -_spot), Vector3(1.85, 0.09, 0.46), Palette.STEEL)
	_box(_tool, Vector3(0, 0.48, 0.16), Vector3(0.24, 1.0, 0.24), Palette.BRASS).rotation.x = 0.34
	_box(_tool, Vector3(0, 0.82, 0.72), Vector3(0.24, 0.24, 1.36), Palette.CHARCOAL)
	_box(_tool, Vector3.ZERO, Vector3(0.23, 0.18, 0.24), Palette.ICE, 1.5)
	for i in 9:
		_sparks.append(_box(_tool, Vector3.ZERO, Vector3(0.06, 0.34, 0.06), Palette.SODIUM, 1.2))


func _box(parent: Node3D, at: Vector3, size: Vector3, tint: Color, light := 0.0) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = Palette.solid(tint, light)
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func alert() -> void:
	if not busy:
		return
	busy = false
	_sound.stop()
	_from = _head.rotation.y
	_tool.hide()
	for child in get_children():
		if child is MeshInstance3D:
			child.hide()


func step(dt: float) -> bool:
	var ball: Vector3 = _player.shown_position()
	var d2 := global_position.distance_squared_to(ball)
	if d2 <= _range_sq:
		alert()
	if not busy:
		_turn += dt
		var to := to_local(ball)
		var t := smoothstep(0.0, TURN_S, _turn)
		_head.rotation = Vector3(lerpf(-0.42, 0.0, t), lerp_angle(_from, atan2(-to.x, -to.z), t), 0.0)
		_head.scale = Vector3.ONE * maxf(0.01, 1.0 - smoothstep(0.16, TURN_S, _turn))
		return _turn < TURN_S
	if d2 > HEAR_M * HEAR_M:
		return true
	_phase += dt
	_next_sound -= dt
	if _next_sound <= 0.0:
		_sound.play()
		_next_sound = 2.85 + 0.73 * sin(_phase * 1.35)
	var sweep := sin(_phase * 1.95)
	_head.rotation = Vector3(-0.42, -sweep * 0.46, 0)
	match _cue:
		"patch":
			_tool.position.y = -0.08 + absf(sweep) * 0.98
		"carry":
			_tool.position = Vector3(sweep * 0.83, 0.4 + 0.3 * cos(_phase * 3.9), -_spot)
		"prop":
			_tool.rotation.z = 0.26 * (sweep - 1.0)
			_tool.position.y = 0.15 + 0.36 * sweep
		"drill":
			_tool.rotation.y = _phase * 4.2
			_tool.position.y = 0.15 + 0.42 * sweep
		"lamp":
			_tool.position.y = 0.48 + 0.65 * sweep
			_tool.rotation.z = 0.28 * cos(_phase * 1.95)
		"splice":
			_tool.position.x = sweep * 0.65
			_tool.get_child(0).rotation.z = -absf(sweep) * 0.55
			_tool.get_child(1).rotation.z = absf(sweep) * 0.55
		"sail":
			_tool.position.y = 0.58 * sweep
			_tool.rotation.y = 0.38 * cos(_phase * 1.95)
		"lash":
			_tool.rotation.y = _phase * 1.5
			_tool.position.y = 0.18 * sweep
		"weld":
			_tool.position.x = sweep * 0.8
	if not _sparks.is_empty() and not Motion.reduced_motion:
		for i in _sparks.size():
			var t := fmod(_phase * 1.9 + i * 0.38, 1.0)
			var v := Vector3(cos(i * 4.3), 1.8 + sin(i * 5.1) * 0.45, sin(i * 4.3))
			_sparks[i].position = v * t - Vector3.UP * 1.8 * t * t
			_sparks[i].rotation.z = atan2(-v.x, v.y - t * 3.6)
			_sparks[i].scale = Vector3.ONE * (1.0 - t)
	return true
