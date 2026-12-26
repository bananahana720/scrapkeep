extends SceneTree
# smoke: fixed-fps=60 timeout=900s (the lines follow the game's clock, and the start of a game is played at two paces)

# A new player who never lets the ball rest hears the pilot's first words within WITHIN_S of the start, fast or slow, in
# the first park, where some machine is always near. They never come in a named fight: where one is on, they come within
# AFTER_FIGHT_S of its end.
# Nobody speaks into another's line, and never more than five moving messages are up.
#   --pace=6   plays one pace, --hz=N one rate, --seed=N one run
# PLANT --plant-machines -> [12 m/s, 90 Hz, run 1: the pilot's first words within 40 s, or soon after a named fight]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const MessageRoom := preload("res://src/ui/message_room.gd")
const T := preload("res://tests/support/t.gd")

const PACES := [12.0, 6.0]
const RATES := [60, 90, 120]
const RUNS := [1, 2]
# Every run rolls off another way.
const RUN_TURN := TAU / 3.0
const HEALTH := 1.0e6
const WITHIN_S := 40.0
# Long enough for the words to be over and the goal to be read.
const WATCH_S := 32.0
const AFTER_FIGHT_S := 5.0
const LONGEST_S := 120.0
const STEP := 1.0 / 30.0

var _t := T.new("first_words_rolling_test")


func _initialize() -> void:
	Engine.max_physics_steps_per_frame = 4
	if T.plant_active("--plant-machines"):
		var director: GDScript = load("res://src/core/line_director.gd")
		var bent := director.source_code.replace("other_side or past or machines)", "other_side or past)")
		assert(bent != director.source_code)
		director.source_code = bent
		director.reload()
	_run.call_deferred()


func _asked(name: String, all: Array) -> Array:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--%s=" % name):
			return [float(word.get_slice("=", 1))]
	return all


func _run() -> void:
	var usual := Engine.physics_ticks_per_second
	for hz in _asked("hz", RATES):
		Engine.physics_ticks_per_second = int(hz)
		for run_seed in _asked("seed", RUNS):
			for pace in _asked("pace", PACES):
				await _ride(pace, int(hz), int(run_seed))
	Engine.physics_ticks_per_second = usual
	quit(_t.verdict())


func _ride(pace: float, hz: int, run_seed: int) -> void:
	var tag := "%.0f m/s, %d Hz, run %d: " % [pace, hz, run_seed]
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	game.ctx.profile.set_memory(LineMemory.blank())
	game.run.run_seed_override = run_seed
	game.screens.prologue_enabled = false
	game.bot_driven = false
	game.launch_take.force_live = true
	await _launch(game)
	# The ball is not driven out of the way of anything.
	game.run.set_max_hp(HEALTH)
	game.run.hp = HEALTH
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
	var until := WITHIN_S
	var most := 0
	var crowd := []
	var line := ""
	var cut := []
	while clock[0] < WATCH_S or clock[0] < minf(until, LONGEST_S) + 1.0 and words[0] < 0.0:
		var ball = game.player
		var way := Vector3.RIGHT.rotated(Vector3.DOWN, clock[0] * 0.5 + (run_seed - 1) * RUN_TURN) * pace
		ball.set_velocity_now(way + Vector3.UP * ball.state.velocity.y)
		await process_frame
		clock[0] += game.get_process_delta_time()
		if game.ctx.screen_busy.named_fight():
			fight_end = clock[0]
			until = maxf(until, clock[0] + AFTER_FIGHT_S)
		var up: Array = game.hud.moving_messages() + game.hud.edge_markers.shown()
		if up.size() > most:
			most = up.size()
			crowd = up
		var said: String = bubble.text if bubble.visible else ""
		# The hello's own second line may follow its first at once.
		if said != line and said != "" and line != "" and bubble.mood != "exchange":
			cut.append("%.1f s: %s" % [clock[0], said])
		line = said
	_t.check(tag + "the crew's hello comes first", hello[0] >= 0.0 and (words[0] < 0.0 or hello[0] < words[0]), "hello at %.1f s" % hello[0])
	_t.check(tag + "the ride has no named fight", fight_end < 0.0, "one counts until %.1f s" % fight_end)
	_t.check(tag + "the pilot's first words within %.0f s, or soon after a named fight" % WITHIN_S, words[0] >= 0.0 and words[0] <= until,
		"at %.1f s, wanted by %.1f" % [words[0], until] if words[0] >= 0.0 else "not in %.0f s" % clock[0])
	_t.check(tag + "nobody speaks into another's line", cut.is_empty(), str(cut))
	_t.check(tag + "five moving messages at most", most <= MessageRoom.LIMIT, "%d: %s" % [most, crowd])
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
