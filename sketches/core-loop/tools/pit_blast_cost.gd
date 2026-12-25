extends SceneTree
# What the blast in the Pit costs per frame, in real time and drawn, without vsync.
#   node scripts/pit-blast-cost.mjs
# The same fall is watched again and again, with the dust and without it in turns, once from below in the cloud
# and once from above behind it. Three falls come before, one after the other: the first without dust, so the red lane
# and the rock are new in it, the second with dust, so the dust is new, the third with nothing new. For each one the
# longest frame is printed, and how many pipelines the graphics card had to make while it was watched. That count does
# not depend on what else the machine is doing. They begin when the park has prepared all it prepares ahead.
# A line below them says when in the first fall each pipeline was made, and which nodes had come in shortly before.
# At the end the fall is stopped at MOMENTS, and the same picture is drawn with the dust and without it in turns.
# That number does not depend on what else the machine is doing.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PitBlast := preload("res://src/world/pit_blast.gd")

const STAGE := 3
const FACE := "west_face"
const GOES := 3
const FALL_S := 4.0
const LANE_S := 0.4
## The rock breaks loose in this first part of its fall, and the dust comes up with it.
const BREAK_S := 0.6
const READY_S := 400.0
const FIRST_FALLS := [["lane and rock new", false], ["dust new", true], ["nothing new", true]]
const PIPELINES := [
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
]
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
## Since the last frame that made a pipeline: what has come into the tree.
var came := {}
var makers := PackedStringArray()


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
	print("| the first falls, after %s: longest frame ms / pipelines made (mesh, surface, draw, specialization)" % await _prepared())
	node_added.connect(_came)
	for row: Array in FIRST_FALLS:
		var got: Dictionary = await _fall(EYES.values()[0], row[1])
		var line := "| %-18s usual %.1f" % [row[0], got.usual_frame]
		for part: String in ["lane", "shots", "break", "rest"]:
			var seen: Dictionary = got.parts.get(part, {"frame": 0.0, "made": []})
			line += "   %s %.1f / %s" % [part, seen.frame, seen.made]
		print(line + "   longest tick at the lane %.1f (usual %.1f)" % [got.parts.get("lane", {"tick": 0.0}).tick, got.usual_tick])
	node_added.disconnect(_came)
	print("| made in these falls: " + ("nothing" if makers.is_empty() else "; ".join(makers)))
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


func _prepared() -> String:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var warm := root.find_child("BakeWarm", true, false)
	var began := Time.get_ticks_msec()
	await create_timer(1.0).timeout
	while warm != null and not warm.is_asked() and Time.get_ticks_msec() - began < READY_S * 1000.0:
		await process_frame
	var took := (Time.get_ticks_msec() - began) / 1000.0
	if warm == null:
		return "no preparing at all"
	return "%.0f s of preparing%s" % [took, "" if warm.is_asked() else ", NOT finished"]


func _came(node: Node) -> void:
	if node is VisualInstance3D or node is CanvasItem:
		var above := node.get_parent()
		var name_of := "%s/%s" % [above.name if above != null else &"", node.name]
		came[name_of] = int(came.get(name_of, 0)) + 1


func _made() -> Array:
	return PIPELINES.map(func(kind: int) -> int: return RenderingServer.get_rendering_info(kind))


func _since(before: Array) -> Array:
	var now := _made()
	return range(now.size()).map(func(i: int) -> int: return now[i] - before[i])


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
	# The scenery of the park comes in piece by piece. A ball needs longer to the crank than that takes.
	var scenery := root.find_child("TargetSetDressing", true, false)
	while scenery != null and not scenery.is_built():
		await process_frame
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
	var got := {"frame": [], "tick": [], "parts": {}}
	var before := []
	var last := Time.get_ticks_usec()
	var slid := -1
	var made := _made()
	came.clear()
	while slid < 0 or last - slid < FALL_S * 1000000.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var frame_ms := (now - last) / 1000.0
		last = now
		if slid < 0 and blasts.phase_of(FACE) == PitBlast.Phase.SLIDING:
			slid = now
		# What a frame draws is made after this line and shows in the next one.
		var part := _part(PitBlast.MARK_S - blasts.fuse_left(FACE), (now - slid) / 1000000.0 if slid >= 0 else -1.0)
		if not got.parts.has(part):
			got.parts[part] = {"frame": 0.0, "tick": 0.0, "from": made}
		var new := _since(made)
		if new.any(func(count: int) -> bool: return count > 0):
			makers.append("%s at %.2f s of the %s, frame %.0f ms, after %s" % [new, (now - slid) / 1000000.0 if slid >= 0 else blasts.fuse_left(FACE), part, frame_ms, came])
			came.clear()
		made = _made()
		var row: Dictionary = got.parts[part]
		row.made = _since(row.from)
		row.frame = maxf(row.frame, frame_ms)
		row.tick = maxf(row.tick, tick.took_ms)
		if slid >= 0 and now > slid:
			got.frame.append(frame_ms)
		elif part == "before":
			before.append(frame_ms)
			got.tick.append(tick.took_ms)
	got.usual_frame = _at(before, 0.5)
	got.usual_tick = _at(got.tick, 0.5)
	return got


func _part(lane_s: float, fall_s: float) -> String:
	if fall_s >= 0.0:
		return "break" if fall_s < BREAK_S else "rest"
	if lane_s < -0.05:
		return "before"
	return "lane" if lane_s < LANE_S else "shots"
