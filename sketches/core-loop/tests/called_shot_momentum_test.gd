extends SceneTree

const Game := preload("res://src/game.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
var t := preload("res://tests/support/t.gd").new("called_shot_momentum_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var defaults := Tuning.new()
	t.eq("a core is carried by default", defaults.option("carry_core"), "on")
	t.eq("no bet is offered in a Warden's fight by default", defaults.option("called_shot"), "off")
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	Harness.start_run(game)
	await process_frame
	game.player.tuning.set_option("called_shot", "on")
	var shot = game.build.called_shot
	var original_hz := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		shot.clear()
		var warden = game.flow.warden
		var aim: Vector3 = game.ctx.aim_forward()
		game.player.reset_to(warden.global_position - aim * 30.0, aim * 40.0)
		warden.global_position = game.ctx.aim_origin() + aim * 30.0
		var body: RigidBody3D = game.player.body()
		var intent = game.player.intent
		intent.move = Vector2(0.5, 1.0)
		var before := [body.linear_velocity, game.ctx.aim_forward(), intent.move, game.player.kit.line_state]
		game.events.warden_engaged.emit(game.run.stage)
		for tick in roundi(hz * 0.75):
			shot.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		t.eq("aim alone never bets", shot.state, "window")
		t.check("interact routed while rolling", game.world.interact.claims())
		intent.interact_pressed = true
		game.world.interact.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		intent.interact_pressed = false
		t.eq("called at %d Hz" % hz, [shot.state, shot.called], ["called", "DUNK"])
		t.eq("no brake", intent.brake_held, false)
		t.eq("motion and line unchanged", [body.linear_velocity, game.ctx.aim_forward(), intent.move, game.player.kit.line_state], before)
	Engine.physics_ticks_per_second = original_hz
	game.free()
	quit(t.verdict())
