# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# The Dam's Warden waits for a ball that comes from behind or beside its gates: the fight begins in the run-up, where the
# gates and their stream lie before the player, and until then the goal mark leads there. A blow on the drum starts it
# from anywhere.
# PLANT --plant-in-front (the ball lies in the run-up instead) -> [the Warden waits]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# Along the foot of the dam, under the gates, on the ramp's side, and where the water comes down.
const BEHIND := [Vector2(45, 572), Vector2(20, 580), Vector2(-30, 566), Vector2(0, 552)]
const BEFORE := [Vector2(0, 520), Vector2(40, 525), Vector2(-35, 525)]

var t := T.new("dam_front_start_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _again(at: Vector2) -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await _hold(at, 2)


# The ball lies there on the ground with the drum in its picture.
func _hold(at: Vector2, ticks: int) -> void:
	var w = game.flow.warden
	for i in ticks:
		var ball: Vector3 = game.ctx.terrain.drop_point(at.x, at.y, 1.05)
		var to: Vector3 = w.family_point_at() - ball
		game.player.reset_to(ball)
		game.camera.snap(Vector3(to.x, 0.0, to.z).normalized())
		await physics_frame


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for at: Vector2 in BEFORE if T.plant_active("--plant-in-front") else BEHIND:
			var says := "%d Hz, from (%.0f, %.0f): " % [hz, at.x, at.y]
			await _again(at)
			await _hold(at, hz)
			t.check(says + "the Warden waits", not game.flow.engaged())
			var w = game.flow.warden
			var mark: Vector3 = w.where_now()
			t.check(says + "the goal mark leads to the run-up", mark.z < w.mount_driver.foot(w).z - 9.0, str(mark))
			t.check(says + "under the goal's lamp, not the sign for water", w.where_open() == null)
			await _hold(Vector2(mark.x, mark.z), 12)
			t.check(says + "there the fight begins", game.flow.engaged())
		for at: Vector2 in BEFORE:
			await _again(at)
			await _hold(at, 12)
			t.check("%d Hz, from (%.0f, %.0f): the fight begins at once" % [hz, at.x, at.y], game.flow.engaged())
		await _again(BEHIND[0])
		game.ctx.spawner.strike(game.flow.warden, "bolt", 1.0)
		await physics_frame
		t.check("%d Hz: a blow starts it from behind too" % hz, game.flow.engaged())
	quit(t.verdict())
