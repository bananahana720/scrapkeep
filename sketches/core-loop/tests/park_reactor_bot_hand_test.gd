# smoke: solo timeout=120s
extends SceneTree

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Bot := preload("res://tools/bot_driver.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("park_reactor_bot_hand_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	var bot := Bot.new(game, "skipper", 1)
	bot.start()
	await physics_frame
	await physics_frame
	var w = game.flow.warden
	var foot: Vector3 = w.mount_driver.foot(w)
	game.player.reset_to(foot + Vector3(0, 1, -16))
	var hz := Engine.physics_ticks_per_second
	var waited := 0
	var early := 0
	var rode := false
	for tick in hz * 15:
		bot.tick(1.0 / hz)
		await physics_frame
		if w.chunks_left() < 3:
			break
		if not rode and w.mount_driver.count.time < Count.COUNT - 1.0:
			waited += 1
			early += int(game.player.shown_position().z > w.mount_driver.foot(w).z - 4.0)
		rode = rode or w.mount_driver.riding
	t.check("the pilot stands at the dry gate for a second or more", waited >= hz, "%d ticks" % waited)
	t.eq("and does not roll into it before the last lamp", early, 0)
	t.check("then it rides the water", rode)
	t.eq("a real ride lands one hit", w.chunks_left(), 2)
	game.free()
	quit(t.verdict())
