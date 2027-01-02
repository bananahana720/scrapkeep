extends SceneTree
# guards: src/ui/hud.gd _step_back quiet _step_ride _clear_for_scene
# guards: src/ui/instruments/dash_look.gd _with_tools
# guards: src/ui/instruments/both_look.gd alone

const Game := preload("res://src/game.gd")
const Hud := preload("res://src/ui/hud.gd")
const Intent := preload("res://src/movement/intent.gd")
const Events := preload("res://src/core/game_events.gd")
const Flow := preload("res://src/core/flow.gd")
const Carry := preload("res://src/core/ball_carry.gd")
const Ctx := preload("res://src/core/context.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const BothLook := preload("res://src/ui/instruments/both_look.gd")
const DashLook := preload("res://src/ui/instruments/dash_look.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const T := preload("res://tests/support/t.gd")

# The upgrade cards, a ride and a boss's scene each clear a part of the display. It goes and comes back in steps, not
# in one picture, also in a paused game; and what two of them hide stays away until both have let go.

@warning_ignore_start("return_value_discarded")

const SOON := 0.2
const SLOW := 0.5
const RIDE_TAIL := 1.1

var _t := T.new("hud_steps_back_test")
var _game: Game
var _hud: Hud


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame


func _wait(seconds: float) -> void:
	while seconds > 0.0:
		await process_frame
		seconds -= _game.get_process_delta_time()


func _seen(part: String) -> float:
	var item: CanvasItem = _hud.get(part)
	return item.modulate.a


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	var ctx: Ctx = _game.ctx
	ctx.calm = true
	var player: Node = _game.player
	player.set("source", Intent.Scripted.new())
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	_hud = _game.hud
	# The cards of a run's start stop the game after its first picture.
	await _frames(1)
	paused = true
	_hud.quiet(true)
	await _frames(1)
	var gauge: Control = _hud.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is GaugeFace)[0]
	_t.check("gauges without a place yet do not show on their way out", not gauge.is_visible_in_tree() or gauge.position != Vector2.ZERO, str(gauge.position))
	_hud.quiet(false)
	paused = false
	await _wait(1.0)
	await _cards()
	await _two_at_once()
	quit(_t.verdict())


func _cards() -> void:
	_t.eq("the gauges are seen in play", _seen("_instruments"), 1.0)
	paused = true
	_hud.quiet(true)
	var going := 1.0
	while going >= 1.0:
		await process_frame
		going = _seen("_instruments")
	_t.check("the gauges go, and not in one picture", going > 0.0, "%.2f" % going)
	_t.eq("the marks at the edge go with them", _seen("edge_markers"), going)
	_hud.quiet(false)
	await process_frame
	_t.check("called back half way, they turn round from where they are", _seen("_instruments") > going - 0.01, "%.2f to %.2f" % [going, _seen("_instruments")])
	await _wait(SOON)
	_t.eq("and are whole again", _seen("_instruments"), 1.0)
	_hud.quiet(true)
	await _wait(SOON)
	_t.eq("under the cards they are gone", _seen("_instruments"), 0.0)
	_hud.quiet(false)
	await _wait(SOON)
	_t.eq("after the cards they are back", _seen("_instruments"), 1.0)
	paused = false
	_hud.quiet(true)
	await _wait(SOON)
	_hud.quiet(false)
	await _wait(SOON)
	var card: Control = _hud.launch_card
	var heading: CanvasItem = card.get_parent()
	_t.check("the job line comes back also when the game ran on meanwhile", heading.is_visible_in_tree() and _seen("_instruments") == 1.0)
	var look := BothLook.new()
	root.add_child(look)
	look.fade(0.5, false)
	look.alone(Reading.new(), 1.0)
	var dash: CanvasItem = look.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is DashLook)[0]
	_t.eq("at Camp the gauge stands whole, also after a run that ended with the ball behind it", dash.modulate.a, 1.0)
	look.free()


func _two_at_once() -> void:
	var events: Events = _game.events
	var ctx: Ctx = _game.ctx
	var carry: Carry = ctx.carry
	events.quiet_scene.emit(true)
	await _wait(SLOW)
	_t.eq("a scene has the whole picture", _seen("_instruments"), 0.0)
	_hud.quiet(true)
	await _wait(SOON)
	_hud.quiet(false)
	await _wait(SOON)
	_t.eq("cards that close in a scene do not bring the gauges into it", _seen("_instruments"), 0.0)
	events.quiet_scene.emit(false)
	await _wait(SLOW)
	_t.eq("the scene's end brings them", _seen("_instruments"), 1.0)

	carry.let_go.emit()
	await _wait(SOON)
	_t.eq("on a ride the job line is away", _seen("_heading"), 0.0)
	events.quiet_scene.emit(true)
	await _wait(SLOW)
	carry.let_go.emit()
	events.quiet_scene.emit(false)
	await _wait(SLOW)
	_t.eq("a scene that ends on a ride leaves the radio's line away", _seen("_corner_chip"), 0.0)
	await _wait(RIDE_TAIL)
	_t.eq("the ride's end brings the job line", _seen("_heading"), 1.0)
	_t.eq("and the radio's line", _seen("_corner_chip"), 1.0)
