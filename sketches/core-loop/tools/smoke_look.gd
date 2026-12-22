extends SceneTree

# Stills of the simulated column over the Dam, from 600, 250 and 60 m, and eight frames of its
# motion from 250 m.
#   godot --path sketches/core-loop -s res://tools/smoke_look.gd -- --out=<folder> [--atlas=<folder>]

const Game := preload("res://src/game.gd")
const Six := preload("res://src/presentation/smoke_six.gdshader")
const OldColumn := preload("res://src/presentation/smoke_column.gd")

const SIZE := Vector2(320.0, 560.0)
const RANGES := [600.0, 250.0, 60.0]
const EYE_M := 7.0

var _game: Game
var _out := ""
var _atlas := "res://assets/smoke"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--atlas="):
			_atlas = arg.trim_prefix("--atlas=")
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _still(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, label])


func _texture(path: String) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _card() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 24
	for row in rows:
		var low := 1.0 - float(row) / rows
		var high := 1.0 - float(row + 1) / rows
		for uv: Vector2 in [Vector2(0, low), Vector2(1, high), Vector2(1, low), Vector2(0, low), Vector2(0, high), Vector2(1, high)]:
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x - 0.5, 1.0 - uv.y, 0.0))
	return st.commit()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _wait(240)
	var old := root.find_child("WardenSmoke", true, false) as Node3D
	if old == null:
		print("LOOK no Warden smoke to replace")
		quit(1)
		return
	var home: Vector3 = old.home
	# Every old column goes, or its foot glow shows under the new one.
	for node: Node in root.find_children("*", "Node3D", true, false):
		if node.get_script() == OldColumn:
			node.process_mode = Node.PROCESS_MODE_DISABLED
			for view: Node in node.find_children("*", "GeometryInstance3D", true, false):
				(view as GeometryInstance3D).visible = false
			print("LOOK hid %s" % node.get_path())
	var material := ShaderMaterial.new()
	material.shader = Six
	material.set_shader_parameter("lit_a", _texture(_atlas + "/column_a.png"))
	material.set_shader_parameter("lit_b", _texture(_atlas + "/column_b.png"))
	material.set_shader_parameter("size", SIZE)
	material.set_shader_parameter("heat", 0.3)
	material.set_shader_parameter("density", 1.5)
	var column := MeshInstance3D.new()
	column.mesh = _card()
	column.material_override = material
	column.custom_aabb = AABB(Vector3(-600, 0, -600), Vector3(1200, SIZE.y, 1200))
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_game.add_child(column)
	column.global_position = home + Vector3.DOWN * 4.0

	var camera := Camera3D.new()
	camera.far = 2400.0
	camera.fov = _game.camera.cam.fov
	root.add_child(camera)
	camera.current = true
	var world: Node = _game.world
	var away: Vector3 = _game.player.shown_position() - home
	away.y = 0.0
	away = away.normalized()
	for reach: float in RANGES:
		var at := home + away * reach
		at.y = maxf(float(world.terrain.height(at.x, at.z)) + EYE_M, home.y - 30.0)
		camera.global_position = at
		camera.look_at(home + Vector3.UP * minf(reach * 0.33, 150.0))
		await _wait(20)
		await _still("column_%dm" % int(reach))
		if reach == 250.0:
			for i in 8:
				material.set_shader_parameter("clock", i * 0.25)
				await _wait(2)
				await _still("strip_%d" % i)
			material.set_shader_parameter("clock", 0.0)
	print("LOOK home %s away %s" % [home, away])
	quit()
