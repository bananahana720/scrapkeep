# While a crew machine's name bar is up, crew talk waits: a line that stands leaves at once, none begins,
# nothing is lost, and it is said once the machine has gone. A danger call still comes.
# smoke: fixed-fps=60
extends SceneTree

const Fisher := preload("res://src/combat/rogue_fisher.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const WORDS := "Packed you a spare seal."

var _t := T.new("crew_talk_bar_test")
var _game
var _rogue: Node3D


func _initialize() -> void:
	if _t.refused:
		return
	_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _wait_s(1.0)
	_game.run.set_max_hp(99999.0)

	_t.check("planted control: a line can be said on a quiet park", await _say(WORDS), _bubble().text)
	await _wake_rogue()
	_t.check("the machine's bar is up in its first phase", _game.ctx.screen_busy.crew_bar_up() and _rogue.phase < 2, "phase %d" % _rogue.phase)
	_t.check("the line that stood leaves at once", not _bubble().showing(), _bubble().text)
	_t.check("no quiet line may begin under the bar", not _bubble().open_for_line(false), "")
	_t.check("a danger call still may", _bubble().open_for_line(true), "")
	await _wait_s(20.0)
	_t.check("nothing is said under the bar", not _bubble().showing(), _bubble().text)

	_rogue.queue_free()
	var again := await _until(WORDS, 30.0)
	_t.check("the line that left is said again", again >= 0.0, "%.2f s" % again)
	_game.world.rogue_plan = {}
	_run_out()


func _run_out() -> void:
	_game.free()
	quit(_t.verdict())


func _bubble():
	return _game.get_node("Workshop").bubble


func _wait_s(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		for enemy in get_nodes_in_group("enemy"):
			if enemy != _rogue and enemy != _game.flow.warden:
				enemy.queue_free()
		await physics_frame


func _until(words: String, seconds: float) -> float:
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(seconds / tick):
		if _bubble().showing() and _bubble().text.contains(words):
			return i * tick
		await _wait_s(tick)
	return -1.0


# Says the line, waiting out whatever the park itself is saying.
func _say(words: String) -> bool:
	for i in 60:
		if not _bubble().showing() and _bubble().open_for_line(false):
			_bubble().say_line("moss", words)
			await _wait_s(0.5)
			return _bubble().showing() and _bubble().text.contains(words)
		await _wait_s(1.0)
	return false


# The world wakes this attempt's rogue as it does in play: a plan whose site is under the ball.
func _wake_rogue() -> void:
	var ball: Vector3 = _game.player.shown_position()
	_game.world.rogue_plan = {"kind": "rogue_crane", "site": "test", "at": Vector2(ball.x, ball.z), "radius_m": 12.0, "trigger_m": 20.0}
	for i in 30:
		await physics_frame
		if _game.world.rogue != null:
			break
	_rogue = _game.world.rogue
	_t.check("planted control: the crew machine woke", _rogue != null, "")
	_rogue.begin_act(Fisher.Act.OPEN)
	await _wait_s(0.2)
