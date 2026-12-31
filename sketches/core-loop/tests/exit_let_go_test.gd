# smoke: fixed-fps=60 timeout=600s (nine wins, or a share with --park=NAME)
extends SceneTree
# guards: src/build/reward_gates.gd _read_drift _takes_back step

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# After the win a player who lies behind the arches without a key keeps the choice for LOOK_S: neither the ground that
# rolls the ball back through an arch nor the Flume's exit line chooses for them. Whoever steers back through an arch, or
# came rolling back with speed of their own, gets its card, and so does one who presses on behind the Flume's arches.
# --plant-touched makes every ball count as steered: the let-go starts of the Dam, the Isles and the Crown go red.

const LOOK_S := 15.0
const SHOWN_LATEST_S := 6.0
const CARD_S := 12.0
# The arches take a card from a second after they show.
const OPEN_S := 1.5
const STAGES := {"dam": 1, "flume": 2, "islands": 5, "crown": 6}
# Metres past the arches' line, metres aside, speed back toward it when the arches show, the stick then, gets a card.
const RIDES := {
	"dam": [[4.0, 0.0, 0.0, 0.0, false], [16.0, 25.0, 0.0, 0.0, false], [12.0, 0.0, 0.0, -1.0, true], [12.0, 0.0, 12.0, 0.0, true]],
	"flume": [[4.0, 0.0, 0.0, 0.0, false], [12.0, -8.0, 0.0, 1.0, true]],
	"islands": [[9.0, 0.0, 0.0, 0.0, false]],
	"crown": [[9.0, 16.0, 0.0, 0.0, false], [12.0, 0.0, 12.0, 0.0, true]],
}

var _t := T.new("exit_let_go_test")
var _game
var _source := Intent.Scripted.new()
var _taken := ""


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var parks: Array = RIDES.keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--park="):
			parks = [arg.trim_prefix("--park=")]
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	for i in 2:
		await process_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.events.reward_chosen.connect(func(id: String) -> void: _taken = id)
	if T.plant_active("--plant-touched"):
		_game.build.gates.steers = func() -> Vector3: return Vector3.RIGHT * 0.2
	for i in 3:
		await process_frame
	for park: String in parks:
		for ride: Array in RIDES[park]:
			await _win(park, ride)
	quit(_t.verdict())


func _win(park: String, ride: Array) -> void:
	_source.hold = {}
	_game.flow.enter_stage(STAGES[park], Vector3.ZERO, false)
	for i in 900:
		if _game.run.stage == STAGES[park] and _game.ctx.terrain.is_ready(STAGES[park]):
			break
		await physics_frame
	for i in 3:
		await physics_frame
	var slots: Array = _game.ctx.terrain.map().gate_slots
	var way: Vector3 = slots[0]["facing"]
	var middle: Vector2 = (slots[0]["at"] + slots[-1]["at"]) * 0.5
	var line := Vector3(middle.x, 0.0, middle.y)
	var at: Vector3 = line + way * ride[0] + way.cross(Vector3.UP) * ride[1]
	at = _game.ctx.terrain.drop_point(at.x, at.z, 1.05)
	_game.player.reset_to(at, Vector3.ZERO)
	_game.camera.snap(way)
	_taken = ""
	_game.flow.unseal()
	var gates = _game.ctx.build.gates
	var hz := Engine.physics_ticks_per_second
	var steered: bool = ride[4]
	var shown := -1
	var took := -1
	for i in roundi((SHOWN_LATEST_S + maxf(LOOK_S, CARD_S)) * hz):
		await physics_frame
		if shown < 0 and gates.is_open() and gates.visible:
			shown = i
		if steered and shown >= 0:
			var stood := i - shown
			if stood < roundi(OPEN_S * hz):
				_game.player.reset_to(at, Vector3.ZERO)
			elif stood == roundi(OPEN_S * hz):
				_game.player.reset_to(at, -way * ride[2])
				_source.hold = {"move": Vector2(0.0, ride[3])} if ride[3] != 0.0 else {}
		if _taken != "":
			took = i
			break
		if shown >= 0 and i - shown >= roundi((CARD_S if steered else LOOK_S) * hz):
			break
	var label := "%s, %.0f m behind the arches, %.0f m aside" % [park, ride[0], ride[1]]
	var ends: Vector3 = _game.player.shown_position() - line
	var told := "shown after %.1f s, card %s, ends %.0f m past them" % [float(shown) / hz, "after %.1f s more" % (float(took - shown) / hz) if took >= 0 else "none", ends.dot(way)]
	if steered:
		var how := "steering back" if ride[3] < 0.0 else "pressing on" if ride[3] > 0.0 else "rolling back at %.0f m/s" % ride[2]
		_t.check("%s, %s: gets a card" % [label, how], shown >= 0 and took >= 0, told)
	else:
		_t.check("%s, no key: keeps the choice for %.0f s" % [label, LOOK_S], shown >= 0 and took < 0, told)
