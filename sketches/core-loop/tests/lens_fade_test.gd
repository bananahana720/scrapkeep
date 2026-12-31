extends SceneTree

# PF-53: the ball's dust and a kill's burst mark are world-space, and the chase camera flies
# through them at speed, so one puff 1 to 3 m from the lens filled the screen. The dust fades out by
# view distance, like the ball's trail (vfx.gd TRAIL_NEAR); the kill mark keeps its alpha and shrinks
# to a share of the view instead. The first boss's crane sweeps its light through the lens: where that adds up near the
# lens it made one picture nearly white, so it fades out too, in every branch of its shader. Headless: this pins the fade's distances, the shader text that
# applies them, the parameters the materials carry and the mark's size in the picture.
# PLANT --plant-crane-glare -> [the crane's light thins out before the lens, whichever part of it is drawn]
# PLANT --plant-crane-dim -> [the crane's light is whole at the ball]
const T := preload("res://tests/support/t.gd")
const CraneField := preload("res://src/boss/crane_field.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const KillMark := preload("res://src/presentation/kill_mark.gd")
const Vfx := preload("res://src/presentation/vfx.gd")

var t := T.new("lens_fade_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lib: GDScript = FxLibrary
	var consts := lib.get_script_constant_map()
	if not t.check("FxLibrary names the lens fade distances", consts.has("LENS_FADE")):
		quit(t.verdict())
		return
	var fade: Vector2 = consts["LENS_FADE"]
	t.check("the fade is under the play distance (7.5 m at the nearest)", fade.y < 7.5 and fade.x > 0.0 and fade.x < fade.y)
	t.check("the fade function exists", lib.has_method("lens_alpha"))
	if lib.has_method("lens_alpha"):
		t.check("gone at the near distance", lib.call("lens_alpha", fade.x) < 0.001)
		t.check("gone nearer than that", lib.call("lens_alpha", 0.2) < 0.001)
		t.check("whole at the full distance", lib.call("lens_alpha", fade.y) > 0.999)
		t.check("whole at the play distance", lib.call("lens_alpha", 7.5) > 0.999)
		t.check("half-way between is between", lib.call("lens_alpha", (fade.x + fade.y) * 0.5) > 0.3
			and lib.call("lens_alpha", (fade.x + fade.y) * 0.5) < 0.7)

	var puff := FxLibrary.look_material("puff")
	t.check("the puff shader fades by view distance", puff.shader.code.contains("smoothstep(lens_fade.x, lens_fade.y, length(VERTEX))"))
	t.check("the puff shader defines its own default fade", puff.shader.code.contains("uniform vec2 lens_fade = vec2(1.5, 4.0)"))
	t.check("the puff material carries the same distances", puff.get_shader_parameter("lens_fade") == fade)
	for kind in ["glow", "bead", "star"]:
		t.check("the %s look is untouched" % kind, not FxLibrary.look_material(kind).shader.code.contains("lens_fade"))

	_check_crane_light()

	# The kill mark keeps its alpha and caps its size instead: a kill must never read as a hit.
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0.0, 0.0, 0.0)
	cam.make_current()
	var mark := KillMark.new()
	root.add_child(mark)
	t.check("the mark's fade is gone", not mark._SHADER.contains("lens_fade"))
	# How much of the picture's height a mark takes at its widest: a drone's, and a merged kill at the density cap
	# (2.5) by a full-might build (1.15), which is the largest the game draws.
	for pair in [["drone", Vfx.KILL_MARK_M], ["heavy", Vfx.KILL_MARK_M * 2.5 * 1.15]]:
		for eye: float in [3.0, 7.0, 8.0, 15.0, 30.0]:
			var share := _peak_width(mark, pair[1], eye) / (2.0 * eye * tan(deg_to_rad(cam.fov) * 0.5))
			t.check("a %s's mark %.0f m off is at most a fifth of the picture high" % [pair[0], eye], share <= 0.2001, "%.3f" % share)
	var small := _peak_width(mark, 3.0, 12.0)
	t.check("at 12 m a small mark is its own size", is_equal_approx(small, 3.0 * KillMark.OVERSHOOT), "%.3f m" % small)

	# Nothing snaps as the eye backs off from the largest mark.
	var big := Vfx.KILL_MARK_M * 0.5 * 2.5 * 1.15 * KillMark.OVERSHOOT
	var rising := true
	var widest_step := 0.0
	var last := big * KillMark.cap(big, 1.9, 65.0)
	for i in range(0, 76):
		var size := big * KillMark.cap(big, 2.0 + i * 0.1, 65.0)
		rising = rising and size >= last - 0.0001
		widest_step = maxf(widest_step, absf(size - last) / big)
		last = size
	t.check("a merged mark never shrinks as the eye backs off, 2 to 9.5 m", rising)
	t.check("no 0.1 m step changes it by more than 6%% of its size (widest %.3f)" % widest_step, widest_step < 0.06)
	quit(t.verdict())


func _check_crane_light() -> void:
	var field := CraneField.new()
	var material: ShaderMaterial = field.material_override
	var code := material.shader.code
	if T.plant_active("--plant-crane-glare"):
		code = code.replace("smoothstep(lens_fade.x, lens_fade.y, length(eye_way))", "1.0")
	# The last word on the light, after every branch, by the place that is drawn.
	var lines := code.get_slice("void fragment()", 1).strip_edges().trim_suffix("}").strip_edges().split("\n")
	var ends := lines[-1]
	var _thins := t.check("the crane's light thins out before the lens, whichever part of it is drawn",
		ends.strip_edges() == "ALBEDO *= smoothstep(lens_fade.x, lens_fade.y, length(eye_way));"
		and code.contains("eye_way = pos.xyz;\n\tPOSITION = PROJECTION_MATRIX * pos;"), ends)
	var span: Vector2 = material.get_shader_parameter("lens_fade")
	if T.plant_active("--plant-crane-dim"):
		span.y = 12.0
	var _gone := t.check("the crane's light is gone in the last metres before the lens", span.x >= 1.5 and span.x < span.y, str(span))
	var _whole := t.check("the crane's light is whole at the ball", span.y <= 7.0, str(span))
	field.free()


# The width in metres of the mark at the top of its pop, at its own alpha.
func _peak_width(mark: KillMark, size: float, eye: float) -> float:
	mark.clear()
	mark.fire(Vector3(0.0, 0.0, -eye), size, Color.WHITE)
	mark.step(KillMark.LIFE * KillMark.POP)
	var node: MeshInstance3D = mark.get_children().filter(func(child: Node3D): return child.visible)[0]
	var alpha := float((node.material_override as ShaderMaterial).get_shader_parameter("alpha"))
	t.check("its alpha is the pop curve's, not faded by distance", is_equal_approx(alpha,
		float(KillMark.shape_at(KillMark.POP, 0)["alpha"])), "%.2f at %.0f m" % [alpha, eye])
	return node.basis.get_scale().x * 2.0
