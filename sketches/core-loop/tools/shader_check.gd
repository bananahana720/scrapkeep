extends SceneTree

# Has the graphics card compile shaders and draws each once, on a small quad before the camera. Godot reads a shader
# without complaint that the card then refuses, and such a surface draws nothing. scripts/shader-check.mjs starts this
# and reads the errors out of the log.

const SETTLE := 4


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	var paths := OS.get_cmdline_user_args()
	var wide := ceili(sqrt(paths.size()))
	for i in paths.size():
		var view := MeshInstance3D.new()
		view.mesh = QuadMesh.new()
		view.mesh.size = Vector2.ONE * 0.9
		view.position = Vector3(i % wide - (wide - 1) * 0.5, float(i) / wide - (wide - 1) * 0.5, -maxf(2.0, wide))
		view.material_override = ShaderMaterial.new()
		view.material_override.shader = load(paths[i])
		root.add_child(view)
		for n in SETTLE:
			await process_frame
		await RenderingServer.frame_post_draw
		print("shader_check: ", paths[i])
	quit()
