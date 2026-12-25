extends "res://tests/support/stay_company_rig.gd"

# The trade stand beside the way (ambush_altar) makes room for the lens by the rule of the bet crate
# (src/world/lens_room.gd), at distances of its own: a ball beside it still sees it.
# smoke: timeout=300s
# PLANT --plant-stays -> [nothing of it is drawn near the lens]
# PLANT --plant-gone -> [all of it is drawn from farther away]
# PLANT --plant-wide -> [it opens only where it hides the ball]

const LensRoom := preload("res://src/world/lens_room.gd")
const AmbushAltar := preload("res://src/world/ambush_altar.gd")
const CUT_AWAY := preload("res://assets/shaders/clear_view_prop.gdshader")
const PARTS := ["AltarPost", "AltarBand", "AltarCap"]
# From the middle of the stand: how high the lens is, how far beside it the stand ends there.
const EYES := {"beside the cap": Vector2(3.6, 0.8), "beside the post": Vector2(1.5, 0.68)}
const NEAR_M := AmbushAltar.LENS_M.x - 0.1
const FAR_M := AmbushAltar.LENS_M.y + 0.2


func _initialize() -> void:
	if T.plant_active("--plant-stays"):
		_plant("1.0 - smoothstep(", "0.0 * smoothstep(")
	if T.plant_active("--plant-gone"):
		_plant("1.0 - smoothstep(", "1.0 - 0.0 * smoothstep(")
	_run.call_deferred()


func _plant(was: String, now: String) -> void:
	var code := LensRoom as GDScript
	assert(code.source_code.contains(was))
	code.source_code = code.source_code.replace(was, now)
	code.reload()


func _run() -> void:
	await _start("stand_lens_test")
	for stage: int in [1, 3]:
		var stand: Node3D = await _stand(stage)
		t.check("stage %d has its stand" % stage, stand != null)
		if stand != null:
			await _look_at(stand, stage)
	g.free()
	quit(t.verdict())


# The Dam's bench has the stand or a bounty, as the run's seed draws it: look for a run that has the stand.
func _stand(stage: int) -> Node3D:
	for k in 12:
		g.ctx.run.run_seed = 1000 + k
		await _enter(stage, true)
		for i in 900:
			if g.world.activities.is_built():
				break
			await process_frame
		var stand: Node3D = g.world.activities.site("ambush_altar")
		if stand != null:
			return stand
	return null


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _look_at(stand: Node3D, stage: int) -> void:
	var lens := Camera3D.new()
	root.add_child(lens)
	var was := root.get_camera_3d()
	lens.make_current()
	for from: String in EYES:
		var eye: Vector2 = EYES[from]
		for step: Array in [[NEAR_M, 1.0, "nothing of it is drawn near the lens"], [FAR_M, 0.0, "all of it is drawn from farther away"]]:
			lens.global_position = stand.to_global(Vector3(eye.y + float(step[0]), eye.x, 0.0))
			await _ticks(3)
			var wrong := []
			for part: String in PARTS:
				var view := stand.get_node(part) as MeshInstance3D
				var paint := view.material_override as ShaderMaterial
				var fade: Variant = view.get_instance_shader_parameter("rout_fade")
				if paint == null or paint.shader != CUT_AWAY or (0.0 if fade == null else float(fade)) != step[1]:
					wrong.append("%s %s" % [part, fade])
			t.check("stage %d, %s: %s" % [stage, from, step[2]], wrong.is_empty(), "wrong %s" % [wrong])
	if is_instance_valid(was):
		was.make_current()
	lens.free()
	var paints := PARTS.map(func(part: String) -> ShaderMaterial: return (stand.get_node(part) as MeshInstance3D).material_override as ShaderMaterial)
	if T.plant_active("--plant-wide"):
		(paints[0] as ShaderMaterial).set_shader_parameter("slender", false)
	t.check("stage %d: it opens only where it hides the ball" % stage, paints.all(_slender) and CUT_AWAY.code.contains("slender ? hides_ball("))


func _slender(paint: ShaderMaterial) -> bool:
	return paint.get_shader_parameter("slender") == true
