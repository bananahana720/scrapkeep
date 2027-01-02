extends SceneTree
# smoke: fixed-fps=90 timeout=120s
# guards: src/presentation/audio.gd _transport_now
# guards: tools/bot_driver.gd _repeat_by_seed
# guards: tools/bot_clock.gd count_steps

# Rule: one seed plays one game wherever a robot is built by hand, with nothing else set (BotDriver._repeat_by_seed). Two
# games with the same seed are the same in every step: the run's seed, the dice, the ball and the music's clock, which
# followed the machine. Another seed is another game. A caller's own run seed and wall_clock = true are left alone.
# A robot that comes some steps after its game finds music that ran by the machine's clock. From then on it runs by steps
# as well, and it does not stand still until they catch up (audio.gd _transport_now).

const Game := preload("res://src/game.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Flow := preload("res://src/core/flow.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const T := preload("res://tests/support/t.gd")
const EXPECTED_CHECKS := 13

# quirk: two seeds roll apart only near the end of the second second; 178 steps end just before it.
const STEPS := 178
# The steps between the game and a robot that comes late.
const LATE := 36
const HZ := 90
# quirk: the music counts its samples with a fraction of a time since the engine's start, so a game that starts later in
# the same engine can round one sample the other way in a step. It never adds up.
const MUSIC_SLACK := 1
const SEED := 3
const OTHER_SEED := 4
const OWN_SEED := 77


# The small flat yard: it stands sooner than a park.
class YardGame extends Game:
	func _chosen_table() -> Variant:
		return YardTable


var _t := T.new("bot_same_seed_test")
var _game: YardGame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Each game starts with the clock off, as a batch leaves it: the robot itself turns it on.
	var late := await _play(SEED, LATE)
	var late_again := await _play(SEED, LATE)
	for what: String in ["run seed", "dice", "ball", "music since"]:
		_same_steps(what, late, late_again, ", robot %d steps late" % LATE)
	_clock_runs("the music clock runs, robot %d steps late" % LATE, late)
	var first := await _play(SEED)
	var again := await _play(SEED)
	_same_steps("run seed", first, again)
	_same_steps("dice", first, again)
	_same_steps("ball", first, again)
	_same_steps("music clock", first, again)
	_clock_runs("the music clock runs", first)
	var run: RunState = _game.run
	run.run_seed_override = OWN_SEED
	SimClock.ticks = false
	BotDriver.wall_clock = true
	var _robot := BotDriver.new(_game, "skipper", SEED)
	var _own := _t.eq("a run seed the caller gave is kept", run.run_seed_override, OWN_SEED)
	var _wall := _t.eq("wall_clock = true leaves the clock to the machine", SimClock.ticks, false)
	BotDriver.wall_clock = false
	_robot = null
	var other := await _play(OTHER_SEED)
	var _other := _t.check("another seed is another game", other[0]["run seed"] != first[0]["run seed"] and other[-1]["ball"] != first[-1]["ball"],
		"%s and %s" % [first[-1], other[-1]])
	_game.queue_free()
	_game = null
	for i in 3:
		await process_frame
	SimClock.reset_for_tests()
	var _count := _t.eq("check count", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())


# A game and a robot built by hand, the robot `late` steps after the game is ready, and what they are in each step.
func _play(seed_number: int, late := 0) -> Array[Dictionary]:
	if _game != null:
		_game.queue_free()
		await physics_frame
	# A step is not a whole number of milliseconds, so both games start on a full second.
	while Engine.get_physics_frames() % HZ != 0:
		await physics_frame
	SimClock.ticks = false
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	for i in late:
		await physics_frame
	var robot := BotDriver.new(_game, "skipper", seed_number)
	robot.start()
	var steps: Array[Dictionary] = []
	var run: RunState = _game.run
	var player: PlayerBall = _game.player
	var music: MusicEngine = _game.presentation.audio.engine
	var heard := music.clock
	for i in STEPS:
		var _over := robot.tick(1.0 / HZ)
		await physics_frame
		steps.append({"run seed": run.run_seed, "dice": [robot.rng.state, _game.ctx.rng.state, _game.build.loot_rng.state],
			"ball": [player.ball_position(), player.state.velocity], "music clock": music.clock,
			"music since": music.clock - heard})
	return steps


func _same_steps(what: String, first: Array[Dictionary], again: Array[Dictionary], when := "") -> void:
	var at := 0
	while at < STEPS and _same(what, first[at], again[at]):
		at += 1
	var _all := _t.check("the same seed gives the same %s in every step%s" % [what, when], at == STEPS,
		"" if at == STEPS else "step %d: %s and %s" % [at, first[at][what], again[at][what]])


func _clock_runs(label: String, steps: Array[Dictionary]) -> void:
	var from: float = steps[0]["music clock"]
	var to: float = steps[-1]["music clock"]
	var _runs := _t.check(label, to > from, "%s to %s" % [from, to])


func _same(what: String, one: Dictionary, two: Dictionary) -> bool:
	if not what.begins_with("music"):
		return one[what] == two[what]
	var here: int = one[what]
	var there: int = two[what]
	return absi(here - there) <= MUSIC_SLACK
