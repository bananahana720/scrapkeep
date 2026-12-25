extends SceneTree
# smoke: fixed-fps=60 (the lines follow the game's clock, and the start of a game is played at three paces)

# A new player who never lets the ball rest hears the pilot's first words within WITHIN_S of the start, fast or slow, on
# calm ground. The first park's machines stand near its start; here they do nothing, and machines that do nothing are no
# fight (screen_busy.gd).
#   --pace=6   plays one pace

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const T := preload("res://tests/support/t.gd")

const PACES := [20.0, 12.0, 6.0]
const WITHIN_S := 30.0
const NEAR_M := 60.0
const STEP := 1.0 / 30.0

var _t := T.new("first_words_rolling_test")


func _initialize() -> void:
	Engine.max_physics_steps_per_frame = 1
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--pace="):
			only = word.trim_prefix("--pace=")
	for pace in PACES:
		if only == "" or float(only) == pace:
			await _ride(pace)
	quit(_t.verdict())


func _ride(pace: float) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	game.ctx.profile.set_memory(LineMemory.blank())
	game.ctx.calm = true
	game.screens.prologue_enabled = false
	game.bot_driven = false
	game.launch_take.force_live = true
	await _launch(game)
	var bubble = game.get_node("Workshop").bubble
	var hello := [-1.0]
	var words := [-1.0]
	var clock := [0.0]
	if bubble.greeting():
		hello[0] = 0.0
	bubble.said.connect(func(mood: String):
		if mood == "exchange" and hello[0] < 0.0:
			hello[0] = clock[0])
	game.ctx.lines.director.picked.connect(func(_id: String, moment: String):
		if moment == "opening" and words[0] < 0.0:
			words[0] = clock[0])
	var fight_end := -1.0
	var near_for := 0.0
	while clock[0] < WITHIN_S + 1.0 and words[0] < 0.0:
		var ball = game.player
		var by := false
		for machine in get_nodes_in_group("enemy"):
			machine.process_mode = Node.PROCESS_MODE_DISABLED
			by = by or machine.global_position.distance_to(ball.shown_position()) < NEAR_M
		var way := Vector3(cos(clock[0] * 0.5), 0.0, sin(clock[0] * 0.5)) * pace
		ball.set_velocity_now(way + Vector3.UP * ball.state.velocity.y)
		await process_frame
		clock[0] += game.get_process_delta_time()
		if bubble.in_combat():
			fight_end = clock[0]
		if by:
			near_for += game.get_process_delta_time()
	_t.check("%.0f m/s: the crew's hello comes first" % pace, hello[0] >= 0.0 and (words[0] < 0.0 or hello[0] < words[0]), "hello at %.1f s" % hello[0])
	_t.check("%.0f m/s: machines stand near the ball for a while" % pace, near_for > 5.0, "%.1f s" % near_for)
	_t.check("%.0f m/s: the ride has no fight" % pace, fight_end < 0.0, "one counts until %.1f s" % fight_end)
	_t.check("%.0f m/s: the pilot's first words within %.0f s" % [pace, WITHIN_S], words[0] >= 0.0 and words[0] <= WITHIN_S,
		"at %.1f s" % words[0] if words[0] >= 0.0 else "not in %.0f s" % clock[0])
	game.bot_driven = true
	game.free()
	await process_frame


func _launch(game) -> void:
	var take = game.launch_take
	game.flow.show_title()
	await process_frame
	await process_frame
	game.presentation.flourish.stop_all()
	game.hud.launch_card.visible = false
	game.flow.press_start()
	await process_frame
	await process_frame
	game.screen_key(KEY_1)
	take.set_process(false)
	while take.phase in [LaunchTake.WIND, LaunchTake.COVER]:
		take.advance(STEP)
		await process_frame
	game.player.source = Intent.Scripted.new()
	while take.busy():
		take.advance(STEP)
		await process_frame
