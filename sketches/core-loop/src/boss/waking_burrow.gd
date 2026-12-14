extends MeshInstance3D

const Hazard := preload("res://src/boss/hazard.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const COOL := 1.45

var _lane: Hazard
var _skin := ShaderMaterial.new()
var _since := -1.0
var _duration := 0.0


func attach(lane: Hazard, floor_body: Node3D) -> void:
	_lane = lane
	_duration = lane.live_seconds
	name = "BurrowSeam"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin.shader = preload("res://src/boss/waking_burrow.gdshader")
	_skin.set_shader_parameter("extent", Vector2(lane.half_width, lane.length))
	material_override = _skin
	floor_body.add_child(self)
	global_position = lane.centre
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Follow the bank beyond both rails so the heat can spill onto adjacent plates.
	var width := lane.half_width + 2.8
	var steps := ceili(lane.length)
	for i in steps:
		for j in 6:
			for corner: int in [0, 1, 2, 2, 1, 3]:
				var across := width * ((j + (corner & 1)) / 3.0 - 1.0)
				var along := lane.length * (i + (corner >> 1)) / steps
				var point := lane.heading * along + lane.side() * across
				point.y = lane.ground_at(point + lane.centre) - lane.centre.y + Hazard.DRAW_LIFT
				st.set_uv(Vector2(across, along))
				st.add_vertex(point)
	st.index()
	mesh = st.commit()
	lane.painter().paint([], ["stripe"])
	advance(0.0)


func _physics_process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if is_instance_valid(_lane) and not _lane.is_done():
		_lane.painter().paint([], ["stripe_motion"])
		_since = _lane.age - _lane.warn_seconds
		_skin.set_shader_parameter("beat", Vector4(_lane.warn_fraction(), _since, _duration, FlashGuard.info(1.0)))
	elif _since < 0.0 or _since + delta >= _duration + COOL:
		queue_free()
	else:
		_since = maxf(_duration, _since + delta)
		_skin.set_shader_parameter("beat", Vector4(1.0, _since, _duration, FlashGuard.info(1.0)))
