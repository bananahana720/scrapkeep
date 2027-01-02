extends SceneTree

# The light crowd of a horde on a bare floor round a ball, without the game: what one step of it costs, what a picture
# of it costs, and what it looks like. On a machine with a graphics card, in an offscreen window:
#   godot --path . --script res://tools/crowd_stand.gd -- --many=64,128,256 --stage=1 --speed=6
#   --shot=<absolute file>  saves a picture of the last number, `--at=2.5` seconds after the machines set off
# "step" is the middle of all steps in microseconds, "worst" the slowest of a hundred, "frame" the time from picture to
# picture in milliseconds. Headless there is no picture and "frame" says nothing.

const HordeCrowd := preload("res://src/world/horde_crowd.gd")
const Rows := preload("res://src/world/light_crowd_rows.gd")
const HZ := 90.0
const SECONDS := 5.0

# The crowd only borrows it, so it is kept here.
var _floor := Floor.new()
var _settings: Dictionary[String, String] = {"many": "64,128,256", "stage": "1", "speed": "6", "shot": "", "at": "2.5"}


class Floor:
	extends RefCounted

	func heights(spots: PackedVector2Array) -> PackedFloat64Array:
		var level := PackedFloat64Array()
		var _sized := level.resize(spots.size())
		return level


func _init() -> void:
	for said in OS.get_cmdline_user_args():
		var pair := said.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2:
			_settings[pair[0]] = pair[1]
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var ball := _scene()
	var camera := Camera3D.new()
	camera.far = 400.0
	root.add_child(camera)
	var row: Dictionary = Rows.row(int(_settings["stage"]))
	var numbers := _settings["many"].split_floats(",")
	for many in numbers:
		var crowd := HordeCrowd.LightCrowd.new()
		root.add_child(crowd)
		crowd.setup(_floor.heights, null, 1.0)
		crowd.gait = float(row["gait"])
		crowd.dress(row["kind"], HordeCrowd.figure(row["kind"], float(row["size"])), HordeCrowd.WornPaint.material())
		for side in 4:
			var from := Vector3.FORWARD.rotated(Vector3.UP, side * 0.7 - 1.0) * 34.0
			var _set_down := crowd.pour(from, int(many) >> 2, row["kind"], from.rotated(Vector3.UP, PI * 0.5) * 0.3)
		await _roll(crowd, ball, camera, many == numbers[-1])
		crowd.queue_free()
		await process_frame
	quit()


func _roll(crowd: Node3D, ball: Node3D, camera: Camera3D, last: bool) -> void:
	var steps: Array[int] = []
	var frames: Array[int] = []
	var going := Vector3.FORWARD * float(_settings["speed"])
	ball.position = Vector3.UP
	var before := Time.get_ticks_usec()
	for n in int(HZ * SECONDS):
		ball.position += going / HZ
		camera.look_at_from_position(ball.position + Vector3(0.0, 4.6, 9.0), ball.position + Vector3(0.0, 1.0, -6.0))
		var from := Time.get_ticks_usec()
		crowd.call("step", 1.0 / HZ, ball.position, going)
		steps.append(Time.get_ticks_usec() - from)
		var shoots: bool = last and _settings["shot"] != "" and n == int(float(_settings["at"]) * HZ)
		# A picture on a computer without a graphics card takes a second, so there only the one that is wanted is drawn.
		if DisplayServer.get_name() != "headless" and (_settings["shot"] == "" or shoots):
			await RenderingServer.frame_post_draw
			frames.append(Time.get_ticks_usec() - before)
			before = Time.get_ticks_usec()
		if shoots:
			await RenderingServer.frame_post_draw
			var saved := root.get_texture().get_image().save_png(_settings["shot"])
			print("CROWD picture %s" % error_string(saved))
			break
	steps.sort()
	frames.sort()
	print("CROWD many=%d step=%d worst=%d frame=%.2f" % [crowd.call("alive"), steps[steps.size() >> 1],
		steps[int(steps.size() * 0.99)], frames[frames.size() >> 1] / 1000.0 if not frames.is_empty() else 0.0])


func _scene() -> Node3D:
	return scene_in(root)


static func scene_in(under: Node) -> Node3D:
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("a9b7bd")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("c4ccd2")
	sky.environment.ambient_light_energy = 0.6
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 400.0
	ground.mesh = plane
	ground.material_override = _paint(Color("8d7a62"))
	var ball := MeshInstance3D.new()
	var shell := SphereMesh.new()
	shell.radius = 1.0
	shell.height = 2.0
	ball.mesh = shell
	ball.material_override = _paint(Color("4a4f55"))
	for thing: Node3D in [sun, ground, ball]:
		under.add_child(thing)
	under.add_child(sky)
	return ball


static func _paint(colour: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	return paint
