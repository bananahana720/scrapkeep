extends SceneTree
# What the blast in the Pit costs per frame, in real time and drawn, without vsync.
#   node scripts/pit-blast-cost.mjs
# The same fall is watched again and again, with the dust and without it in turns, once from below in the cloud
# and once from above behind it. The first fall is only there to warm up. In it the red lane is shown for the
# first time, and what that took is printed.
# At the end the fall is stopped at MOMENTS, and the same picture is drawn with the dust and without it in turns.
# That number does not depend on what else the machine is doing.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PitBlast := preload("res://src/world/pit_blast.gd")

const STAGE := 3
const FACE := "west_face"
const GOES := 3
const FALL_S := 4.0
const LANE_S := 0.15
## Seconds after the rock starts to move.
const MOMENTS := [0.2, 0.5, 0.9, 1.4, 2.0, 2.8, 3.6]
const PAIRS := 7
const BATCH := 10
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
	var warm: Dictionary = await _fall(EYES.values()[0], true)
	print("| the red lane shown for the first time: longest tick %.1f ms (usual %.1f), longest frame %.1f ms (usual %.1f)" % [
		warm.lane_tick, warm.usual_tick, warm.lane_frame, warm.usual_frame])
	print("| eye                      dust   frames   usual ms   worst 1 % ms")
	for eye_name: String in EYES:
		var all := {true: [], false: []}
		for go in GOES:
			for dusty: bool in ([true, false] if go % 2 == 0 else [false, true]):
				var got: Dictionary = await _fall(EYES[eye_name], dusty)
				all[dusty].append_array(got.frame)
		for dusty: bool in [true, false]:
			var row: Array = all[dusty]
			print("| %-24s %-4s %7d %10.2f %14.2f" % [eye_name, "with" if dusty else "none", row.size(), _at(row, 0.5), _at(row, 0.99)])
	print("| extra ms for the dust, the same picture with and without, at %s s" % str(MOMENTS))
	for eye_name: String in EYES:
		print("| %-24s %s" % [eye_name, await _pairs(EYES[eye_name])])
	game.free()
	quit()


func _at(all: Array, share: float) -> float:
	var sorted := all.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * share), sorted.size() - 1)]


func _pairs(look: Array) -> String:
	var blasts := await _crank(look)
	var dust: MultiMesh = (blasts.get_node("BlastDust") as MultiMeshInstance3D).multimesh
	while blasts.phase_of(FACE) != PitBlast.Phase.SLIDING:
		await physics_frame
	var out := PackedStringArray()
	var ticks := 0
	for at: float in MOMENTS:
		while ticks < at * Engine.physics_ticks_per_second:
			await physics_frame
			ticks += 1
		paused = true
		await process_frame
		var extra := []
		for pair in PAIRS:
			var took := {}
			for dusty: bool in ([true, false] if pair % 2 == 0 else [false, true]):
				dust.visible_instance_count = -1 if dusty else 0
				RenderingServer.force_draw(false)
				var began := Time.get_ticks_usec()
				for i in BATCH:
					RenderingServer.force_draw(false)
				took[dusty] = (Time.get_ticks_usec() - began) / 1000.0 / BATCH
			extra.append(took[true] - took[false])
		dust.visible_instance_count = -1
		paused = false
		out.append("%.2f" % _at(extra, 0.5))
	return "   ".join(out)


func _crank(look: Array) -> PitBlast:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	var blasts: PitBlast = game.world.blasts
	eye.look_at_from_position(look[0], look[1])
	eye.make_current()
	blasts.crank(FACE)
	while blasts.fuse_left(FACE) > PitBlast.MARK_S + 1.0:
		Engine.time_scale = HURRY
		await process_frame
	Engine.time_scale = 1.0
	return blasts


func _fall(look: Array, dusty: bool) -> Dictionary:
	var blasts := await _crank(look)
	if not dusty:
		(blasts.get_node("BlastDust") as MultiMeshInstance3D).multimesh.visible_instance_count = 0
	var got := {"frame": [], "lane_tick": 0.0, "lane_frame": 0.0, "usual_tick": 0.0, "usual_frame": 0.0}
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
