extends SceneTree
# guards: src/world/park/park_terrain.gd _align_on_cut reset_for_tests

# Terrain3D keeps a bare pointer to the camera it follows. A film camera that is freed after its
# scene must not take the engine down, and the ground must follow the next camera at once.
# The old code asked the add-on for its camera back and died with signal 11, so a crash is this
# test's red: the run ends without a verdict.

const T := preload("res://tests/support/t.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

const ROUNDS := 40
const JUNK := 3000
const FILM_AT := Vector3(420, 90, -310)
const PLAY_AT := Vector3(-154, 170, -695)

var t := T.new("terrain_lost_camera_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var lens := Camera3D.new()
	holder.add_child(lens)
	lens.current = true
	await process_frame
	var render: Node3D = ParkTerrain.make_render(holder, "Render")
	var ground := ParkTerrain.new()
	holder.add_child(ground)
	ground.start("park_test", null, false, render)
	await process_frame
	render.show()
	var followed := 0
	var returned := 0
	for i in ROUNDS:
		var film := Camera3D.new()
		holder.add_child(film)
		film.global_position = FILM_AT
		film.current = true
		RenderingServer.frame_pre_draw.emit()
		followed += int(render.get_snapped_position() == FILM_AT)
		lens.global_position = PLAY_AT
		lens.current = true
		film.free()
		# Whatever comes next takes the freed memory. Small blocks of every size reach it here.
		var junk := []
		for n in JUNK:
			var block := PackedByteArray()
			block.resize(1 + n % 240)
			block.fill(0x5A)
			junk.append(block)
		# On odd rounds a second physics tick runs before the next picture.
		if i % 2 == 1:
			render.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		RenderingServer.frame_pre_draw.emit()
		returned += int(render.get_snapped_position() == PLAY_AT)
	t.eq("the ground follows a film camera", followed, ROUNDS)
	t.eq("the ground is back under the ball's camera after the film camera is gone", returned, ROUNDS)
	quit(t.verdict())
