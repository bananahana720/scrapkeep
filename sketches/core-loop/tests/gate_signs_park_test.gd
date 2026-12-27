# smoke: fixed-fps=60 timeout=180s (one game, five parks; the signs are read after counted frames)
extends SceneTree

# Three reward gates in a real park, seen from the player's own camera behind the ball. From READ_M in, every gate shows
# what its part does, not only its name: at 14 m/s that is 2.9 s before the line. No sign lies on another, on the ball
# or outside the picture, and on the whole way in the signs change between one row and two heights at most twice.
# Evidence limit: a ball put down on the middle gate's line at each metre; how it reads is for eyes.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 5, 6]
const PARTS := [["impact_driver", "brace_frame", "chain_arc"], ["rime_rounds", "riveted_shell", "runner_overclock"]]
const FROM_M := 60
const READ_M := 40
# Nearer than this the outer gates leave the picture at its sides.
const TO_M := 13

var _t := T.new("gate_signs_park_test")


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for stage: int in STAGES:
		await _park(game, stage)
	quit(_t.verdict())


func _park(game, stage: int) -> void:
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if game.run.stage == stage and game.ctx.terrain.is_ready(stage):
			break
	var slot: Dictionary = game.ctx.terrain.map().gate_slots[1]
	var facing: Vector3 = slot["facing"]
	var line := Vector3(slot["at"].x, 0.0, slot["at"].y)
	_put(game, line, facing, FROM_M)
	game.flow.unseal()
	for i in 900:
		await physics_frame
		if i > 60 and not game.flow.choice_blocked():
			break
	var gates = game.ctx.build.gates
	for ids: Array in PARTS:
		gates.close()
		_put(game, line, facing, FROM_M)
		gates.open(ids, game.player.shown_position(), facing)
		for i in 90:
			await physics_frame
		await _way_in(game, gates, line, facing, "park %d, %s" % [stage, ids[0]])


func _way_in(game, gates, line: Vector3, facing: Vector3, what: String) -> void:
	var unread := []
	var touching := []
	var changes := 0
	var last: Array = []
	for m in range(FROM_M, TO_M - 1, -1):
		_put(game, line, facing, m)
		game.camera.snap(facing)
		for i in 3:
			await process_frame
		var signs: Array = gates.signs_now()
		if m <= READ_M and not signs.all(func(s: Dictionary) -> bool: return s["shown"] and s["detail"]):
			unread.append(m)
		var ball := ScreenRegions.ball_box(root.get_camera_3d(), game.player.shown_position())
		var rects: Array[Rect2] = gates.keep_clear_rects()
		for i in rects.size():
			if rects[i].intersects(ball) or not root.get_visible_rect().encloses(rects[i]) or range(i).any(func(k: int) -> bool: return rects[k].intersects(rects[i])):
				touching.append(m)
		var lowered: Array = signs.map(func(s: Dictionary) -> bool: return s["lowered"])
		changes += int(m < FROM_M and lowered != last)
		last = lowered
	_t.check("%s: from %d m in, every gate shows what its part does" % [what, READ_M], unread.is_empty(), "not at %s m" % [unread])
	_t.check("%s: no sign lies on another, on the ball or outside the picture" % what, touching.is_empty(), "at %s m" % [touching])
	_t.check("%s: the signs change their heights at most twice" % what, changes <= 2, "%d changes" % changes)


func _put(game, line: Vector3, facing: Vector3, metres: float) -> void:
	var at := line - facing * metres
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.z, 1.05), Vector3.ZERO)
