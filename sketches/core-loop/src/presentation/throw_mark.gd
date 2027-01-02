extends MeshInstance3D

# Shows which machine the next press throws, and when: a ring closes in on it and meets the ring round it on the beat.
# Without music there is no beat, and the ring stands still.
const Palette := preload("res://src/core/palette.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const MARK := preload("res://assets/shaders/throw_mark.gdshader")
const PRIORITY := 7
const WIDE := 2.0
const LAST_S := 0.25

var throws: MachineThrow
var _paint := ShaderMaterial.new()


func setup(throws_ref: MachineThrow) -> void:
	throws = throws_ref
	name = "ThrowMark"
	_dress(self, _paint)
	hide()


static func _dress(view: MeshInstance3D, paint: ShaderMaterial) -> void:
	paint.shader = MARK
	paint.render_priority = PRIORITY
	paint.set_shader_parameter("tone", Palette.LEDGER_CREAM)
	paint.set_shader_parameter("ink", Palette.CHARCOAL)
	paint.set_shader_parameter("own", Palette.ARC)
	var quad := QuadMesh.new()
	quad.custom_aabb = AABB(Vector3.ONE * -4.0, Vector3.ONE * 8.0)
	view.mesh = quad
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func warm_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	_dress(view, ShaderMaterial.new())
	return view


# 0 just after a beat, 1 on the next one.
static func closing() -> float:
	var beat := MusicBeat.now()
	return fposmod(beat.x, beat.y) / beat.y if beat != Vector2.ZERO else 0.5


func _process(_delta: float) -> void:
	var held := throws.ringing
	visible = held != null and (held.lives() or not held.wreck.is_empty())
	if not visible:
		return
	global_position = held.at()
	_paint.set_shader_parameter("size", maxf(held.radius(), 0.8) * WIDE)
	_paint.set_shader_parameter("closes", closing())
	_paint.set_shader_parameter("sends", float(throws.sends_next()))
	_paint.set_shader_parameter("met", 1.0 if MusicBeat.on_time() else 0.0)
	_paint.set_shader_parameter("shows", clampf(held.left / LAST_S, 0.0, 1.0))
