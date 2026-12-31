extends SceneTree
# smoke: solo timeout=300s

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Objectives := preload("res://src/core/objectives.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

var t := T.new("park_handoff_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.world.set_physics_process(false)
	game.player.set_physics_process(false)
	game.camera.set_physics_process(false)
	game.presentation.process_mode = Node.PROCESS_MODE_DISABLED
	var before := Engine.physics_ticks_per_second
	# From fast to slow: the arrow holds its last answer by a clock that counts ticks, and a higher rate turns it back.
	for hz in [120, 90, 60]:
		Engine.physics_ticks_per_second = hz
		for stage in [4, 6]:
			for seed_n in 2:
				var needs: Array = LockRows.job(ParkDefs.of(stage).map, seed_n).get("needs", [])
				if needs.size() != 2:
					continue
				game.run.run_seed_override = seed_n
				game.run.run_seed = seed_n
				game.run.pocket_draw_cache = {}
				for first in [0, 1]:
					await _route(game, hz, stage, needs, first)
	Engine.physics_ticks_per_second = before
	game.free()
	quit(t.verdict())


func _route(game, hz: int, stage: int, needs: Array, first: int) -> void:
	var tag := "%d Hz %d %s first " % [hz, stage, needs[first]]
	game.flow.enter_stage(stage, Vector3.ZERO, first == 1)
	# The job alone. How it takes turns with what the park shows first is park_lead_test's.
	game.world.park_lead.begin("", {})
	game.player.set_frozen(true)
	for frame in 3:
		await physics_frame
	var gate = game.world.locks
	t.eq(tag + "the same run chooses the opening event", game.flow.stage_def().get("alternate_opening"), bool(game.run.run_seed & 1))
	var activities = game.world.activities
	var marks = game.hud.edge_markers
	var marker := func() -> Array: return marks.targets().filter(func(m): return m.has("job_step"))
	var speed := Vector3(28, 0, -21)
	game.player.set_velocity_now(speed)
	var yaw: float = game.camera.yaw
	var opening: Dictionary = gate.job_target()
	if not t.check(tag + "both orders start on the suggested site", opening.get("kind") == needs[0] and opening.get("step") == 1, str(opening)):
		return
	t.check(tag + "one bracket independent of the detour", marker.call().size() == 1 and marker.call()[0].tag == Objectives.job_tag(opening))
	t.check(tag + "first objective", game.flow.objective_text().contains("1/2"))
	var done: String = needs[first]
	var other: String = needs[1 - first]
	if done == "hauler_bounty":
		activities.site(done).brute.take_damage(100000.0)
		await physics_frame
	else:
		game.events.activity_done.emit(done, opening.at)
	game.events.activity_done.emit(done, opening.at)
	game.events.activity_done.emit("cracked_cache", opening.at)
	var live: Dictionary = gate.job_target()
	if not t.check(tag + "one success advances once", live.get("step") == 2 and live.get("kind") == other and live.get("after") == done, str(live)):
		return
	var site = activities.site(other)
	var body = site.brute if other == "hauler_bounty" else site
	var initial: Vector3 = body.global_position
	body.global_position += Vector3(7, 0, 3)
	var expected: Vector3 = body.global_position
	# A place far behind a rolling ball is not offered, so roll toward this one.
	speed = (expected - game.player.shown_position()).slide(Vector3.UP).normalized() * 35.0
	game.player.set_velocity_now(speed)
	var targets: Array = marker.call()
	t.check(tag + "tracks the live body", targets.size() == 1 and targets[0].at == expected and targets[0].tag == Objectives.job_tag(live), str(targets))
	var words: String = game.flow.objective_text()
	t.check(tag + "only the remaining action is named", words.contains("2/2") and words.contains(Objectives.activity_words(other)) and not words.contains(Objectives.activity_words(done)), words)
	# Some layouts have a second camp. It is still a valid way to finish.
	var skips := func() -> bool:
		var fallback: Dictionary = gate.job_target()
		if fallback.is_empty():
			return marker.call().is_empty() and gate.job_words().is_empty()
		return fallback.kind == other and fallback.at != expected and marker.call()[0].at == fallback.at
	site.failed = true
	t.check(tag + "no failed stop", skips.call())
	site.failed = false
	site.visible = false
	t.check(tag + "no hidden stop", skips.call())
	site.visible = true
	site.done = true
	t.check(tag + "no completed stop", skips.call())
	site.done = false
	site.pending_drop = expected
	t.check(tag + "no pending payout", skips.call())
	site.pending_drop = Vector3.INF
	if other == "hauler_bounty":
		site.brute = null
		t.check(tag + "no arrow to an abandoned haul", gate.job_target().is_empty())
		site.brute = body
	if stage == 4 and first == 0:
		await _screen(marks, body, tag)
	body.global_position = initial
	if first == 1:
		game.events.warden_engaged.emit(stage)
		t.check(tag + "combat takes priority", gate.job_target().is_empty() and marker.call().is_empty())
	game.events.activity_done.emit(other, initial)
	t.eq(tag + "yard ends on completion or combat", gate.yard_ahead(), false)
	t.check(tag + "no stale handoff", marker.call().is_empty() and not game.flow.objective_text().contains("2/2"))
	t.eq(tag + "no change to motion or aim", [game.player.state.velocity, game.camera.yaw], [speed, yaw])


# With the goal in the picture its lamp is the one answer, and a stop past the edge gets no arrow. With
# the goal out of the picture the arrow shows the way to the stop, and keeps its side of the boundary.
# A stop the ball rolls away from has been passed: the arrow then stays with the goal ahead.
func _screen(marks, body: Node3D, tag: String) -> void:
	var cam := root.get_camera_3d()
	var was := cam.global_transform
	var nothing := [false, false]
	var edge := [true, false]
	var face := [false, true]
	var goal: Vector3 = marks.targets().filter(func(m): return m.kind in marks.GOALS)[0].at
	var ahead := (goal - cam.global_position).slide(Vector3.UP).normalized()
	cam.look_at(cam.global_position + ahead)
	t.eq(tag + "beside the goal's lamp a stop has no arrow, and its mark once it is in view", _forms(marks, body, cam), [nothing, nothing, face, face, nothing])
	var player = marks.game.player
	var rolled: Vector3 = player.state.velocity
	player.set_velocity_now(ahead * 35.0)
	await _lead_time(marks, cam, ahead)
	t.eq(tag + "a stop behind the rolling ball leaves the arrow to the goal", _forms(marks, body, cam, [-4.0]), [nothing])
	player.set_velocity_now(-ahead * 35.0)
	await _lead_time(marks, cam, ahead)
	t.eq(tag + "edge arrow keeps its side of the boundary", _forms(marks, body, cam), [edge, edge, face, face, nothing])
	# A stop that has just left the picture: the one arrow may be the goal's and stays with it for LEAD_S.
	await _lead_time(marks, cam, ahead)
	t.eq(tag + "and comes back to the stop once the goal has had its time", _forms(marks, body, cam, [-4.0]), [edge])
	player.set_velocity_now(rolled)
	cam.global_transform = was


# The arrow stays with its last answer for LEAD_S. Wait that out, then look away from the goal again.
func _lead_time(marks, cam: Camera3D, ahead: Vector3) -> void:
	for i in ceili(marks.LEAD_S * Engine.physics_ticks_per_second) + 1:
		await physics_frame
	cam.look_at(cam.global_position - ahead)


func _forms(marks, body: Node3D, cam: Camera3D, steps := [-4.0, 12.0, 44.0, 12.0, -4.0]) -> Array:
	var size := root.get_visible_rect().size
	var forms := []
	var edge_x: float = marks.job_view(size, "Clear outpost  2/2").position.x
	for x in steps:
		body.global_position = cam.project_position(Vector2(edge_x + x, size.y * 0.5), 40.0)
		var shown: Array = marks.markers(size)
		var arrow := shown.any(func(m): return m.get("job_step", 0) == 2)
		var bracket := shown.any(func(m): return m.get("tag", "") == "Clear outpost  2/2")
		forms.append([arrow, bracket])
	return forms
