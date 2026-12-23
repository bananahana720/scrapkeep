extends SceneTree

const MindSurfaces := preload("res://src/presentation/mind_surfaces.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("mind_rim_cut_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	var shader := load(MindSurfaces.SHADER_PATH) as Shader
	_t.check("mind_machine.gdshader loads", shader != null)
	if shader != null:
		var code := shader.code
		_t.check("shader gates chase_cut by chase_cut_max_dist", code.contains("chase_cut_max_dist") and code.contains("length(_cb) < chase_cut_max_dist"))
		_t.check("shader does not disable chase_cut globally on exterior wall", not code.contains("allow_chase_cut = false"))
	var bank_mat := MindSurfaces.material_for("hall_ashlar_bank") as ShaderMaterial
	var bank_max = bank_mat.get_shader_parameter("chase_cut_max_dist") if bank_mat != null else null
	_t.check("hall_ashlar_bank allows chase cut within 16 m", bank_max != null and is_equal_approx(float(bank_max), 16.0))
	var rib_mat := MindSurfaces.material_for("hall_rib_iron") as ShaderMaterial
	_t.check("hall_rib_iron exists and uses slot_mode 10", rib_mat != null and int(rib_mat.get_shader_parameter("slot_mode")) == 10)
	var solid_mat := MindSurfaces.solid_material_for("hall_ashlar_bank") as ShaderMaterial
	var solid_max = solid_mat.get_shader_parameter("chase_cut_max_dist") if solid_mat != null else null
	_t.check("solid_material_for no longer locks out chase cut", solid_max != null and is_equal_approx(float(solid_max), 16.0))

	# Verify all 8 rim places (every 45 deg): chase cam (~8.5 m outside ball) -> cut ON; 60 m away -> cut OFF!
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var ball := out * 43.2 + Vector3.UP * 6.8
		var eye_chase := ball + out * 7.8 + Vector3.UP * 2.2
		var eye_far := out * 60.0 + Vector3.UP * 14.0
		_t.check("rim %d deg chase cam (<16 m) enables cut" % (i * 45), MindSurfaces.cut_allowed(eye_chase, ball, 1.0))
		_t.check("rim %d deg far cam (60 m) disables cut" % (i * 45), not MindSurfaces.cut_allowed(eye_far, ball, 1.0))

	# Planted fault: zero max_dist (or zero ball_radius) MUST fail the chase-cam check!
	var p_ball := Vector3(43.2, 6.8, 0.0)
	var p_eye := Vector3(51.0, 9.0, 0.0)
	var planted_off := MindSurfaces.cut_allowed(p_eye, p_ball, 1.0, 0.0)
	_t.check("planted fault: max_dist=0.0 turns rim cut OFF", not planted_off)
	_t.check("planted fault: ball_radius=0.0 turns rim cut OFF", not MindSurfaces.cut_allowed(p_eye, p_ball, 0.0))

	quit(_t.verdict())
