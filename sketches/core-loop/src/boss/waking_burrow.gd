extends MeshInstance3D

const CueWarm := preload("res://src/combat/boss_cue_warm.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PUFF_INDICES := [0, 1, 2, 2, 1, 3]
const QUAD := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
const INDICES := [8, 7, 1, 1, 7, 0]
const COOL := 1.45

var _lane: Hazard
var _skin := ShaderMaterial.new()
var _since := -1.0
var _duration := 0.0
var _beat := Vector4.INF


static func prepare(host: Node) -> void:
	var sample = new()
	var lane := Hazard.new()
	lane.half_width = 1.0
	lane.length = 1.0
	sample.mesh = _strip(lane)
	CueWarm.submit(host, sample)
	lane.free()


func _init() -> void:
	_skin.shader = preload("res://src/boss/waking_burrow.gdshader")
	# Above the fill, below the collider outline.
	_skin.render_priority = Hazard.Threat.LIVE_PRIORITY
	material_override = _skin


func attach(lane: Hazard, floor_body: Node3D) -> void:
	_lane = lane
	_duration = lane.live_seconds
	name = "BurrowSeam"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin.set_shader_parameter("extent", Vector2(lane.half_width, lane.length))
	floor_body.add_child(self)
	global_position = lane.centre
	mesh = _strip(lane)
	lane.painter().paint([], ["stripe", "fill"])
	advance(0.0)


static func _strip(lane: Hazard) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv2(Vector2.ZERO)
	# Follow the bank beyond both rails so the heat can spill onto adjacent plates.
	var width := lane.half_width + 2.8
	var steps := ceili(lane.length)
	var side := lane.side()
	for i in steps + 1:
		var along := lane.length * i / steps
		for j in 7:
			var across := width * (j / 3.0 - 1.0)
			var point := lane.heading * along + side * across
			point.y = lane.ground_at(point + lane.centre) - lane.centre.y + Hazard.DRAW_LIFT
			st.set_uv(Vector2(across, along))
			st.add_vertex(point)
			if i == 0 or j == 0:
				continue
			var end := i * 7 + j
			for offset in INDICES:
				st.add_index(end - offset)
	# Bank-height dust puffs share the strip draw and expand in view space.
	for i in steps * 2:
		var along := lane.length * (i + 0.5) / (steps * 2.0)
		var across := (lane.half_width + 0.4) * (1.0 if i % 2 else -1.0)
		var point := lane.heading * along + side * across
		point.y = lane.ground_at(point + lane.centre) - lane.centre.y
		var start := (steps + 1) * 7 + i * 4
		for corner in QUAD:
			st.set_uv(Vector2(across, along))
			st.set_uv2(corner)
			st.add_vertex(point)
		for offset in PUFF_INDICES:
			st.add_index(start + offset)
	return st.commit()


func _physics_process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if is_instance_valid(_lane) and not _lane.is_done():
		_lane.painter().paint([], ["stripe_motion", "fill"])
		_since = _lane.age - _lane.warn_seconds
		_update_beat(_lane.live_fraction() if _lane.is_live() else _lane.warn_fraction())
	elif _since < 0.0 or _since + delta >= _duration + COOL:
		queue_free()
	else:
		_since = maxf(_duration, _since + delta)
		_update_beat(1.0)


func _update_beat(progress: float) -> void:
	var next := Vector4(progress, _since, _duration, FlashGuard.info(1.0))
	if next != _beat:
		_beat = next
		_skin.set_shader_parameter("beat", next)
