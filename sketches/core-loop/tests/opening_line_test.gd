extends SceneTree
# smoke: fixed-fps=60 timeout=600s (the lines follow the game's clock, and some minutes of it are played)

# The first words of every pilot a new player can choose, in a real start from an empty save: through the menu and
# the launch take, with a ball that never stops.
#   - Once they are up they stay for their whole time, though a fight begins 0.3 s later, a Warden is sighted whose
#     crew has something to say, messages come in, of which the needed one then waits, and a warning asks for the
#     screen on every frame. A hull that breaks meanwhile is spoken of within DANGER_WITHIN_S.
#   - With a fight on from the start they wait for it, and come in the calm after it.
#   - A save whose first run ended after 5 seconds, or under the first line, hears that line in the next.
#   - They are said once. Only when a scene that wants everybody quiet took them down do they come again.
#
# PLANT --plant-like-any-line -> [Sable: the line stands to the end, whatever begins]
# PLANT --plant-no-fight -> [Sable waits while the fight is on]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const MomentWatch := preload("res://src/core/moment_watch.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const STEP := 1.0 / 30.0
const SLOW := 6.0
const PUSH := 12.0
const LOST_AFTER_S := 150.0
const FIGHT_AFTER_S := 0.3
const FIGHT_S := 75.0
const CALM_WITHIN_S := 20.0
const AGAIN_S := 45.0
const FRAME_S := 0.05
const MESSAGE := "A message in the meantime"
const LESSER := "A lesser message"
# No warning waits longer than this behind the words.
const DANGER_WITHIN_S := 8.0

var _t := T.new("opening_line_test")
var _game
var _bubble
var _clock := 0.0
var _picked: Array = []
var _fighting := false
# The messages still due when the line has gone.
var _messages: Array[String] = []
var _machine: Node3D


func _initialize() -> void:
	Engine.max_physics_steps_per_frame = 1
	_run.call_deferred()


# A new save, this pilot chosen with the keyboard, and the ball in the park.
func _start(index: int) -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	_game.ctx.calm = true
	_game.bot_driven = false
	_game.launch_take.force_live = true
	_bubble = _game.get_node("Workshop").bubble
	_picked = []
	_fighting = false
	_game.ctx.lines.director.picked.connect(func(id: String, moment: String):
		if moment == "opening":
			_picked.append({"at": _clock, "id": id}))
	await _launch(index)


# From the title into a run, through the menu.
func _launch(index: int) -> void:
	var take = _game.launch_take
	_game.flow.show_title()
	await process_frame
	await process_frame
	_game.flow.press_start()
	await process_frame
	await process_frame
	_game.screen_key(KEY_1 + index)
	take.set_process(false)
	while take.phase in [LaunchTake.WIND, LaunchTake.COVER]:
		take.advance(STEP)
		await process_frame
	_game.player.source = Intent.Scripted.new()
	while take.busy():
		take.advance(STEP)
		await process_frame
	_clock = 0.0


func _end() -> void:
	_game.bot_driven = true
	_game.free()
	await process_frame


func _fight(on: bool) -> void:
	_fighting = on
	if on:
		var ball: Vector3 = _game.player.shown_position()
		_machine = _game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(20.0, 2.0, 0.0))
	elif is_instance_valid(_machine):
		_machine.remove_from_group("enemy")
		_machine.queue_free()


# One frame of play: the ball is pushed on whenever it slows, round in a wide turn.
func _play_frame() -> void:
	var ball = _game.player
	if ball.state.velocity.length() < SLOW:
		ball.set_velocity_now(Vector3(cos(_clock * 0.5), 0.0, sin(_clock * 0.5)) * PUSH)
	_game.events.pressure_changed.emit(0.85 if _fighting else 0.0)
	if _fighting and is_instance_valid(_machine):
		_machine.global_position = ball.shown_position() + Vector3(20.0, 2.0, 0.0)
	await process_frame
	_clock += _game.get_process_delta_time()


func _until_opening(within: float) -> bool:
	var until := _clock + within
	var before := _picked.size()
	while _clock < until and _picked.size() == before:
		await _play_frame()
	return _picked.size() > before


func _words() -> String:
	for row in LineRows.ROWS:
		if row.id == _picked.back().id:
			return row.text
	return ""


# How long the line that has just gone up stays, and its shortest whole time.
func _stands(disturbed: bool) -> Array:
	var words := _words()
	var from := _clock
	var whole: float = MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * _bubble.text.split(" ").size()
	if T.plant_active("--plant-like-any-line"):
		_bubble.say_line("moss", words)
	while _bubble.still_up(words) and _clock < from + 20.0:
		if disturbed and not _fighting and _clock - from >= FIGHT_AFTER_S:
			_fight(true)
			_game.events.warden_sighted.emit(_game.run.stage)
			_game.hud.toast(LESSER, Palette.SAND, "diamond", 2)
			_game.hud.toast(MESSAGE)
			_game.hud.toast(LESSER, Palette.SAND, "diamond", 2)
		if _fighting:
			_game.ctx.screen_busy.claim("test:warning", ScreenBusy.Rank.BOSS)
		await _play_frame()
	_game.ctx.screen_busy.done("test:warning")
	_messages = _game.hud.toast_texts()
	return [_clock - from, whole]


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	var pilots := {}
	for i in _game.flow.classes.size():
		if _game.pilot_unlocked(_game.flow.classes[i]):
			pilots[i] = _game.flow.classes[i].display_name
	await _end()
	var longest := 0.0
	for row in LineRows.ROWS:
		if row.moment == "opening":
			longest = maxf(longest, MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * row.text.split(" ").size() + MossBubble.FADE)
	_t.check("the longest first line is gone before a warning or a Warden's name has waited too long",
		longest < minf(DANGER_WITHIN_S, FlourishPlayer.QUEUE_WAIT), "%.2f s" % longest)
	_t.eq("a new player can choose these", pilots.values(), ["Sable", "Rivet", "Cannon"])
	for index in pilots:
		await _under_attack(index, pilots[index])
		await _after_the_fight(index, pilots[index])
		await _hull_breaks(index, pilots[index])
	await _after_a_scene(pilots.keys()[0])
	for index in pilots:
		await _lost_early(index, pilots[index], false)
	await _lost_early(pilots.keys()[0], pilots.values()[0], true)
	quit(_t.verdict())


func _under_attack(index: int, who: String) -> void:
	await _start(index)
	var came := await _until_opening(LOST_AFTER_S)
	_t.check("%s speaks in a new game" % who, came)
	if came:
		var at := _clock
		var up: Array = await _stands(true)
		_t.check("%s: the line stands to the end, whatever begins" % who, _fighting and up[0] >= up[1] - FRAME_S, "%.2f s of %.2f, begun at %.1f s" % [up[0], up[1], at])
		_t.check("%s: and a message that came meanwhile comes after it" % who, MESSAGE in _messages, str(_messages))
		_fight(false)
		var first: String = _picked[0].id
		var until := _clock + AGAIN_S
		while _clock < until:
			await _play_frame()
		_t.eq("%s: and is said once" % who, _picked.filter(func(pick): return pick.id == first).size(), 1)
	await _end()


func _after_the_fight(index: int, who: String) -> void:
	await _start(index)
	_fight(not T.plant_active("--plant-no-fight"))
	while _clock < FIGHT_S:
		await _play_frame()
	_t.eq("%s waits while the fight is on" % who, _picked, [])
	_fight(false)
	var from := _clock
	var came := await _until_opening(CALM_WITHIN_S)
	_t.check("%s speaks in the calm after it" % who, came, "%.1f s after it" % (_clock - from))
	if came:
		var up: Array = await _stands(true)
		_t.check("%s: and that line stands to the end too" % who, up[0] >= up[1] - FRAME_S, "%.2f s of %.2f" % up)
	await _end()


# The hull breaks just after the line has gone up: the pilot's word on it comes right behind the line.
func _hull_breaks(index: int, who: String) -> void:
	await _start(index)
	var warned: Array[float] = []
	_game.ctx.lines.director.picked.connect(func(_id: String, moment: String):
		if moment == "low_health":
			warned.append(_clock))
	if await _until_opening(LOST_AFTER_S):
		while _clock < float(_picked[0].at) + FIGHT_AFTER_S:
			await _play_frame()
		var run = _game.run
		run.hp = run.max_hp * MomentWatch.LOW_HULL * 0.5
		run.damage(1.0, "test")
		var from := _clock
		while warned.is_empty() and _clock < from + 2.0 * DANGER_WITHIN_S:
			await _play_frame()
		_t.check("%s: a hull that breaks under the line is spoken of in time" % who,
			not warned.is_empty() and warned[0] - from <= DANGER_WITHIN_S,
			"%.1f s after it" % (warned[0] - from) if not warned.is_empty() else "never")
	await _end()


func _after_a_scene(index: int) -> void:
	await _start(index)
	if await _until_opening(LOST_AFTER_S):
		for i in 20:
			await _play_frame()
		_game.ctx.lines.hush(3.0)
		await _play_frame()
		_t.check("a scene has the quiet it asks for", not _bubble.still_up(_words()))
		var came := await _until_opening(CALM_WITHIN_S)
		_t.check("and the line it took down is said after it", came and _picked[0].id == _picked[1].id, str(_picked))
	await _end()


# The ball is lost after 5 seconds, or when the first line has been up for most of its time, and the player starts again.
func _lost_early(index: int, who: String, under_the_line: bool) -> void:
	await _start(index)
	var until := 5.0
	if under_the_line:
		await _until_opening(LOST_AFTER_S)
		until = _clock + 0.8 * (MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * _words().split(" ").size())
	while _clock < until:
		await _play_frame()
	var ended := "%s, first run lost %s" % [who, "under the line" if under_the_line else "after 5 seconds"]
	_t.eq("%s: said by then" % ended, _picked.size(), 1 if under_the_line else 0)
	_game.run.damage(1.0e9, "test")
	while _game.flow.in_play():
		await _play_frame()
	await _launch(index)
	var came := await _until_opening(LOST_AFTER_S)
	_t.check("%s: the next run has it" % ended, came and _picked[0].id == _picked.back().id and _game.ctx.profile.stat("deaths") >= 1,
		"%s, deaths %s" % [_picked, _game.ctx.profile.stat("deaths")])
	if came:
		var up: Array = await _stands(true)
		_t.check("%s: and it stands to the end there" % ended, up[0] >= up[1] - FRAME_S, "%.2f s of %.2f" % up)
	await _end()
