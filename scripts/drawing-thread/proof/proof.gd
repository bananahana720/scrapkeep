extends SceneTree
# What the game does to the drawing while the drawing thread works: batches, signs and particles that move between steps, and
# materials that come and go. Stock Godot 4.7.2 prints errors here, hangs or aborts on closing. prove.sh says which engine does.

const BATCHES := 24
const PER_BATCH := 128
const SIGNS := 64
const MADE_A_STEP := 48

var _batches: Array[MultiMesh] = []
var _signs: Array[ColorRect] = []
var _bursts: Array[GPUParticles3D] = []
var _views: Array[MeshInstance3D] = []
var _shader := Shader.new()
var _page: ImageTexture
var _left := 900
var _steps := 0
var _others := -1


func _initialize() -> void:
	_shader.code = "shader_type spatial; uniform vec4 tone = vec4(1.0); uniform float bright = 0.0; void fragment() { ALBEDO = tone.rgb; EMISSION = vec3(bright); }"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--steps="):
			_left = int(arg.trim_prefix("--steps="))
	var eye := Camera3D.new()
	eye.position.z = 40.0
	root.add_child(eye)
	for i in BATCHES:
		var view := MultiMeshInstance3D.new()
		view.multimesh = MultiMesh.new()
		view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		view.multimesh.mesh = BoxMesh.new()
		view.multimesh.instance_count = PER_BATCH
		root.add_child(view)
		_batches.append(view.multimesh)
	for i in SIGNS:
		var part := ColorRect.new()
		part.size = Vector2(8, 8)
		root.add_child(part)
		_signs.append(part)
	for i in 16:
		var burst := GPUParticles3D.new()
		burst.process_material = ParticleProcessMaterial.new()
		burst.draw_pass_1 = QuadMesh.new()
		burst.one_shot = true
		burst.lifetime = 0.2
		root.add_child(burst)
		_bursts.append(burst)
		var view := MeshInstance3D.new()
		view.mesh = SphereMesh.new()
		view.position = Vector3(i * 2 - 16, 8, 0)
		root.add_child(view)
		_views.append(view)


func _physics_process(_delta: float) -> bool:
	_steps += 1
	if _steps == 10:
		_letters()
	for b in BATCHES:
		for i in PER_BATCH:
			_batches[b].set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(i % 16 - 8, b - 12, sin(_steps * 0.1 + i))))
	for i in SIGNS:
		_signs[i].position = Vector2(i * 9, 40.0 + 20.0 * sin(_steps * 0.2 + i))
	for i in _bursts.size():
		_bursts[i].visible = (_steps + i) % 9 < 5
		if (_steps + i) % 9 == 0:
			_bursts[i].restart()
	# Half of them are made and changed on other threads, as a park's are while it loads, and all go at once.
	if _others >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_others)
	_others = WorkerThreadPool.add_group_task(_make, 2)
	var mine: Array[ShaderMaterial] = []
	for i in MADE_A_STEP:
		mine.append(_paint(i))
	_views[_steps % _views.size()].material_override = mine[0]
	return _steps >= _left


# A font goes on drawing letters into its picture while the last ones are on their way to the card.
func _letters() -> void:
	var page := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	_page = ImageTexture.create_from_image(page)
	RenderingServer.call_on_render_thread(OS.delay_msec.bind(50))
	page.fill(Color.RED)
	_page.update(page)
	page.fill(Color.BLUE)
	RenderingServer.call_on_render_thread(_read_page.bind(_page.get_rid()))


static func _read_page(page: RID) -> void:
	if RenderingServer.texture_2d_get(page).get_pixel(1, 1) != Color.RED:
		push_error("A picture that was sent shows what was drawn into it later")


func _make(_part: int) -> void:
	for i in MADE_A_STEP:
		_paint(i)


func _paint(i: int) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = _shader
	paint.set_shader_parameter("tone", Color.from_hsv(i / float(MADE_A_STEP), 0.8, 0.9))
	paint.set_shader_parameter("bright", i * 0.01)
	return paint


func _finalize() -> void:
	WorkerThreadPool.wait_for_group_task_completion(_others)
	print("proof: %d steps, %d pictures" % [_steps, Engine.get_frames_drawn()])
