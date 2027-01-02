extends MeshInstance3D

# Shows which machines the next press throws, and when: a ring closes in on each and meets the ring round it on the beat.
# A machine that Kest or Patch threw keeps its ring in the air: the next shot bursts it or pulls it home.
# Without music there is no beat, and the ring stands still.
const Palette := preload("res://src/core/palette.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const MARK := preload("res://assets/shaders/throw_mark.gdshader")
const PRIORITY := 7
const WIDE := 2.0
const LAST_S := 0.25
# One more that joins may break far ahead: its mark flies there from the first one, so the throw is seen to reach for it.
const REACHES_S := 0.2
# The mark of a place lies so high over the ground.
const LIES_M := 0.15

var throws: MachineThrow
# Which machine of the load this one marks, 0 for the one before the ball.
var place := 0
var _marks: MachineThrow.Ring
var _reached := 0.0
var _paint := ShaderMaterial.new()


func setup(throws_ref: MachineThrow, place_ref := 0) -> void:
	throws = throws_ref
	place = place_ref
	name = "ThrowMark%d" % place if place > 0 else "ThrowMark"
	_dress(self, _paint)
	hide()


static func _dress(view: MeshInstance3D, paint: ShaderMaterial) -> void:
	paint.shader = MARK
	paint.render_priority = PRIORITY
	paint.set_shader_parameter("tone", Palette.LEDGER_CREAM)
	paint.set_shader_parameter("ink", Palette.CHARCOAL)
	paint.set_shader_parameter("own", Palette.ARC)
	var quad := QuadMesh.new()
	quad.custom_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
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


func _process(delta: float) -> void:
	# What flies comes first, as it does for the press. What rings meanwhile gets its mark after that.
	var bursts := throws.to_burst(0) != null
	var held := throws.to_burst(place) if bursts else throws.carried(place)
	var comes := throws.coming() if held == null and (place == 0 or throws.carried(place - 1) != null) else null
	if comes != null:
		_marks = null
		_shows_place(comes)
		return
	visible = held != null and (held.lives() or not held.wreck.is_empty())
	if not visible:
		_marks = null
		return
	if bursts:
		# It is on its way: the mark flies with it.
		_marks = null
		_reached = 1.0
	elif held != _marks:
		_marks = held
		_reached = 0.0
	_reached = minf(_reached + delta / REACHES_S, 1.0)
	global_position = held.at()
	var first := throws.ringing
	if _reached < 1.0 and place > 0 and (first.lives() or not first.wreck.is_empty()):
		global_position = first.at().lerp(global_position, ease(_reached, 0.5))
	_paint.set_shader_parameter("lies", 0.0)
	_paint.set_shader_parameter("size", maxf(held.radius(), 0.8) * WIDE)
	_paint.set_shader_parameter("closes", closing())
	_paint.set_shader_parameter("sends", float(throws.sends_next()) if place == 0 and not bursts else 0.0)
	_paint.set_shader_parameter("met", 1.0 if MusicBeat.on_time() else 0.0)
	_paint.set_shader_parameter("shows", 1.0 if bursts else clampf(throws.ringing.left / LAST_S, 0.0, 1.0))


# Where a machine comes back to Tarn: the ring stands there and closes in as it arrives.
func _shows_place(comes: MachineThrow.Return) -> void:
	show()
	_paint.set_shader_parameter("lies", 1.0)
	global_position = comes.ground + Vector3.UP * LIES_M
	_paint.set_shader_parameter("size", MachineThrow.CATCH_M * 2.0)
	_paint.set_shader_parameter("closes", 1.0 - comes.left / comes.takes)
	_paint.set_shader_parameter("sends", 0.0)
	_paint.set_shader_parameter("met", 0.0)
	_paint.set_shader_parameter("shows", 1.0)
