extends SceneTree

# Whoever follows the goal's arrow from behind the powerhouse gets to the Warden's yard. In the real Dam a ball stands at
# points of the pocket between the powerhouse, the haul road and the dam's foot, its camera turned once to the goal, and
# rolls with the forward key alone. Every one is past the narrows (x 60) within TIME_S. Three more start further east,
# where the abutment meets the dam, and get the time their longer way takes.
# Told, not checked: the same from the slope above the powerhouse and from its roof.
# Planted: a ball that is aimed at the powerhouse's back wall does not get there.
# smoke: solo timeout=240s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const FROM := [[102, 560], [102, 608], [116, 560], [116, 608], [130, 560], [130, 608], [144, 560], [144, 608],
	[116, 584], [144, 584], [150, 625], [170, 617], [199, 612]]
const ALSO_FROM := [[120, 400], [120, 530]]
const PAST_X := 60.0
const TIME_S := 6.5
const POCKET_X := 144.0
const EAST_MPS := 12.0

var t := T.new("dam_way_to_yard_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	for i in 150:
		await physics_frame
	var beacon: Array = _game.ctx.terrain.map().park.landmark.beacon
	var goal := Vector2(beacon[0], beacon[1])
	for from: Array in FROM:
		var went: Dictionary = await _roll(Vector2(from[0], from[1]), goal,
			TIME_S + maxf(0.0, from[0] - POCKET_X) / EAST_MPS)
		t.check("from (%d, %d) forward alone leads past the narrows" % from, went.passed, str(went))
	var lost: Dictionary = await _roll(Vector2(116, 560), Vector2(120, 500), TIME_S)
	t.check("planted: aimed at the powerhouse's back wall it does not", not lost.passed, str(lost))
	for from: Array in ALSO_FROM:
		print("told: from (%d, %d) %s" % [from[0], from[1], await _roll(Vector2(from[0], from[1]), goal, 14.0)])
	StageLocks.active = true
	_game.free()
	quit(t.verdict())


func _roll(from: Vector2, goal: Vector2, seconds: float) -> Dictionary:
	var player = _game.player
	player.source.hold = {}
	player.reset_to(Vector3(from.x, _game.ctx.terrain.height(from.x, from.y) + 1.1, from.y), Vector3.ZERO)
	_game.camera.snap(Vector3(goal.x - from.x, 0.0, goal.y - from.y).normalized())
	for i in 5:
		await physics_frame
	var hz := Engine.physics_ticks_per_second
	var still := 0.0
	var path := []
	for i in int(seconds * hz):
		player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		var at: Vector3 = player.shown_position()
		if player.state.velocity.length() < 1.5 and i > hz / 2:
			still += 1.0 / hz
		if i % hz == 0:
			path.append("(%.0f %.0f %.0f)" % [at.x, at.y, at.z])
		if at.x < PAST_X:
			return {"passed": true, "s": snappedf(float(i) / hz, 0.1), "still_s": snappedf(still, 0.1), "path": " ".join(path)}
	var end: Vector3 = player.shown_position()
	return {"passed": false, "end": end.round(), "still_s": snappedf(still, 0.1), "path": " ".join(path)}
