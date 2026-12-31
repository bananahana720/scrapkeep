extends SceneTree

# The river a park is left on lies 0.75 m deep over its bed. A lens that looks up from low over the bed is under its
# surface, and then the water must not hang across the ball. Rules:
# - from under it, the ball looks as it does with no river there
# - from over it, the river is drawn
# Drawn, this is measured on the picture; headless, only the shader's text is read.
# PLANT --plant-other-side -> [the water has one rule for a lens under it]: drawn, the picture turns red too

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const WATER := "res://src/world/park/river_water.gdshaderinc"
const SEES_OUT := "falls_m > 0.0 ? -0.04 : 0.0"
const DEEP_M := 0.75
const HALF_M := 19.0
const LENS_BACK_M := 6.5
# Where the ball stands in the picture, and the share of it that may look different.
const BALL_BOX := Rect2i(130, 60, 60, 60)
const DIFFERS := 0.06
const MAY_DIFFER := 0.15

var _t := T.new("river_from_under_test")
var _view: SubViewport
var _river: MeshInstance3D
var _lens: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var text := FileAccess.get_file_as_string(WATER)
	if T.plant_active("--plant-other-side"):
		text = text.replace(SEES_OUT, "-2.0")
	@warning_ignore("return_value_discarded")
	_t.eq("the water has one rule for a lens under it", text.count(SEES_OUT), 1)
	if AppShell.headless():
		print("headless: the picture is not measured")
		quit(_t.verdict())
		return
	_build(text)
	var under := await _differs(DEEP_M - 0.45)
	var over := await _differs(DEEP_M + 1.2)
	@warning_ignore("return_value_discarded")
	_t.check("from under it the river leaves the ball alone", under < MAY_DIFFER, "%.2f of the ball looks different" % under)
	@warning_ignore("return_value_discarded")
	_t.check("from over it the river is seen", over > MAY_DIFFER, "%.2f looks different" % over)
	quit(_t.verdict())


func _build(water: String) -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(320, 180)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	_view.add_child(sun)
	var ground := PlaneMesh.new()
	ground.size = Vector2(400.0, 400.0)
	@warning_ignore("return_value_discarded")
	_solid(ground, Color("9c6b45"), Vector3.ZERO)
	_solid(SphereMesh.new(), Color("3a7f8c"), Vector3.UP).scale = Vector3.ONE * 2.0
	_river = MeshInstance3D.new()
	_river.mesh = _sheet()
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode cull_disabled, depth_draw_always;\n" + water
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("front", 1e4)
	look.set_shader_parameter("keep_center", 1.0)
	_river.material_override = look
	_view.add_child(_river)
	_lens = Camera3D.new()
	_lens.fov = 70.0
	_view.add_child(_lens)
	_lens.current = true


func _solid(mesh: Mesh, paint: Color, at: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = paint
	view.mesh = mesh
	view.material_override = material
	view.position = at
	_view.add_child(view)
	return view


# The sheet as the park's gates build it: UV along and across, UV2 depth and metres to the bank.
func _sheet() -> ArrayMesh:
	const ROWS := 60
	const ACROSS := 28
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ROWS + 1:
		for j in ACROSS + 1:
			var x := lerpf(-HALF_M, HALF_M, float(j) / ACROSS)
			st.set_uv(Vector2(i * 2.0 + 60.0, x))
			st.set_uv2(Vector2(DEEP_M, HALF_M - absf(x)))
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(Vector3.FORWARD, 1.0))
			st.add_vertex(Vector3(x, DEEP_M, ROWS - i * 2.0))
			if i > 0 and j > 0:
				var b := i * (ACROSS + 1) + j
				var a := b - ACROSS - 1
				for index: Variant in [a - 1, a, b, b, b - 1, a - 1]:
					st.add_index(index)
	return st.commit()


# The share of the ball's place in the picture that the river changes, with the lens this high over the bed.
func _differs(high: float) -> float:
	_lens.global_position = Vector3(0.0, high, LENS_BACK_M)
	_lens.look_at(Vector3.UP)
	_river.visible = false
	var bare := await _picture()
	_river.visible = true
	var wet := await _picture()
	var changed := 0
	for x in range(BALL_BOX.position.x, BALL_BOX.end.x):
		for y in range(BALL_BOX.position.y, BALL_BOX.end.y):
			var a := bare.get_pixel(x, y)
			var b := wet.get_pixel(x, y)
			if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > DIFFERS:
				changed += 1
	return float(changed) / BALL_BOX.get_area()


func _picture() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return _view.get_texture().get_image()
