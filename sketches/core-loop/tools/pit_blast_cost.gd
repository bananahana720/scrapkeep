extends SceneTree
# What the blast in the Pit costs per frame, in real time and drawn, without vsync.
#   node scripts/pit-blast-cost.mjs
# The same fall is watched again and again, with the dust and without it in turns, once from below in the cloud
# and once from above behind it. The first fall is only there to warm up. In it the red lane is shown for the
# first time, and what that took is printed.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PitBlast := preload("res://src/world/pit_blast.gd")

const STAGE := 3
const FACE := "west_face"
const GOES := 3
const FALL_S := 4.0
const LANE_S := 0.15
const HURRY := 4.0
const EYES := {
	"below, in the cloud": [Vector3(-178.0, -77.0, 84.0), Vector3(-205.0, -70.0, 112.0)],
	"above, behind the fall": [Vector3(-246.0, -55.0, 108.0), Vector3(-190.0, -76.0, 108.0)],
}

class Edge extends Node:
	var began := 0
	var took_ms := 0.0
	var first: Edge

	func _physics_process(_delta: float) -> void:
		began = Time.get_ticks_usec()
		if first != null:
			took_ms = (began - first.began) / 1000.0


var game
var eye := Camera3D.new()
var tick := Edge.new()


func _initialize() -> void:
	_run()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	eye.fov = 70.0
	eye.far = 2000.0
	root.add_child(eye)
	tick.first = Edge.new()
	tick.first.process_physics_priority = -2147483648
	tick.process_physics_priority = 2147483647
	root.add_child(tick.first)
	root.add_child(tick)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var warm: Dictionary = await _fall(EYES.values()[0], true)
	print("| the red lane shown for the first time: longest tick %.1f ms (usual %.1f), longest frame %.1f ms (usual %.1f)" % [
		warm.lane_tick, warm.usual_tick, warm.lane_frame, warm.usual_frame])
	print("| eye                      dust   frames   usual ms   worst 1 % ms   gpu usual   gpu worst 1 %")
	for eye_name: String in EYES:
		var all := {true: {"frame": [], "gpu": []}, false: {"frame": [], "gpu": []}}
		for go in GOES:
			for dusty: bool in ([true, false] if go % 2 == 0 else [false, true]):
				var got: Dictionary = await _fall(EYES[eye_name], dusty)
				all[dusty].frame.append_array(got.frame)
				all[dusty].gpu.append_array(got.gpu)
		for dusty: bool in [true, false]:
			var row: Dictionary = all[dusty]
			print("| %-24s %-4s %7d %10.2f %14.2f %11.2f %15.2f" % [eye_name, "with" if dusty else "none", row.frame.size(),
				_at(row.frame, 0.5), _at(row.frame, 0.99), _at(row.gpu, 0.5), _at(row.gpu, 0.99)])
	game.free()
	quit()


func _at(all: Array, share: float) -> float:
	var sorted := all.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * share), sorted.size() - 1)]


func _fall(look: Array, dusty: bool) -> Dictionary:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	var blasts: PitBlast = game.world.blasts
	eye.look_at_from_position(look[0], look[1])
	eye.make_current()
	if not dusty:
		(blasts.get_node("BlastDust") as MultiMeshInstance3D).multimesh.visible_instance_count = 0
	blasts.crank(FACE)
	while blasts.fuse_left(FACE) > PitBlast.MARK_S + 1.0:
		Engine.time_scale = HURRY
		await process_frame
	Engine.time_scale = 1.0
	var got := {"frame": [], "gpu": [], "lane_tick": 0.0, "lane_frame": 0.0, "usual_tick": 0.0, "usual_frame": 0.0}
	var before := {"tick": [], "frame": []}
	var last := Time.get_ticks_usec()
	var slid_ms := -1
	while slid_ms < 0 or Time.get_ticks_msec() - slid_ms < FALL_S * 1000.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var frame_ms := (now - last) / 1000.0
		last = now
		var to_lane := blasts.fuse_left(FACE) - PitBlast.MARK_S
		if slid_ms >= 0:
			got.frame.append(frame_ms)
			got.gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		elif blasts.phase_of(FACE) == PitBlast.Phase.SLIDING:
			slid_ms = Time.get_ticks_msec()
		elif to_lane > 0.05 and to_lane < 0.8:
			before.tick.append(tick.took_ms)
			before.frame.append(frame_ms)
		elif to_lane <= 0.05 and to_lane > -LANE_S:
			got.lane_tick = maxf(got.lane_tick, tick.took_ms)
			got.lane_frame = maxf(got.lane_frame, frame_ms)
	got.usual_tick = _at(before.tick, 0.5)
	got.usual_frame = _at(before.frame, 0.5)
	return got
