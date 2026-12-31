# smoke: solo timeout=240s fixed-fps=90 (every wait is counted in physics frames)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Redline := preload("res://src/combat/redline.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const InstrumentDisplay := preload("res://src/ui/instruments/instrument_display.gd")
const T := preload("res://tests/support/t.gd")

# A shell at full heat goes off after its fuse. The sign beside the ball stands from the first moment and names the key that
# empties it. Pressed some time later the key is still in time: as the brake on flat ground, as the slam from three heights,
# at four places. Left alone, the shell costs health. While the sign stands no tool shows its own key: that lay across it.

const SPEED := 33.0
# How long a player takes to read the sign and press.
const READ_S := 0.8
const PLACES := [Vector2(0.0, 540.0), Vector2(0.0, 500.0), Vector2(30.0, 540.0), Vector2(-30.0, 540.0)]

var t := T.new("too_hot_sign_test")
var game: Variant
var _source := Intent.Scripted.new()
var _own := 0
var _keys_cold := 0


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = _source
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	game.flow.choose_class(1)
	@warning_ignore("unsafe_method_access")
	game.ctx.events.player_hit.connect(func(_amount: float, source: String) -> void: _own += int(source == Redline.COOK_OFF_SOURCE))
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _burn(hz, PLACES[0], 0.0, false)
		for place: Vector2 in PLACES:
			for up: float in [0.0, 6.0, 12.0, 25.0]:
				await _burn(hz, place, up, true)
	@warning_ignore("return_value_discarded")
	t.check("the tools do show their keys beside a cold ball", _keys_cold > 0, str(_keys_cold))
	@warning_ignore("unsafe_method_access")
	game.free()
	quit(t.verdict())


func _shown() -> bool:
	@warning_ignore("unsafe_method_access")
	return KeyGlyphs.VENT in game.hud.key_glyphs.shown_prompts()


# How many tools show their key once they are all just back, which is when a key is worth a look.
func _tool_keys() -> int:
	@warning_ignore("unsafe_method_access")
	var display := game.hud.instrument_display as InstrumentDisplay
	for tool in display.reading.tools:
		tool.back_for = 0.0
	display._look_at_tools(0.0)
	return display.reading.tools.filter(func(tool: InstrumentDisplay.Reading.Tool) -> bool: return tool.key > 0.0).size()


# The ball is hot at speed, on the ground or this high up.
func _burn(hz: int, place: Vector2, up: float, acts: bool) -> void:
	var player: Variant = game.player
	var red: Variant = player.redline
	var say := "%d Hz, %s, %.0f m up, %s: " % [hz, place, up, "key" if acts else "no key"]
	_source.hold = {}
	@warning_ignore("unsafe_method_access")
	red.set_mode(Redline.ON)
	_own = 0
	@warning_ignore("unsafe_method_access")
	var at: Vector3 = game.ctx.terrain.drop_point(place.x, place.y, player.tuning.RADIUS + 0.05) + Vector3.UP * up
	@warning_ignore("unsafe_method_access")
	player.reset_to(at, Vector3.FORWARD * SPEED)
	await physics_frame
	var cold := _shown()
	_keys_cold += _tool_keys()
	@warning_ignore("unsafe_method_access")
	red.add_heat(Redline.MAX)
	await _frames(hz * 0.15)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check(say + "the sign stands from the start and names the key", not cold and _shown()
		and "COOL THE BALL" in game.hud.key_glyphs.drawn_words(), str(game.hud.key_glyphs.drawn_words()))
	@warning_ignore("return_value_discarded")
	t.check(say + "no tool's own key stands beside the sign", _tool_keys() == 0, str(_tool_keys()))
	for i in floori(hz * (Redline.COOK_OFF_S + 0.3)):
		if acts and i == floori(hz * READ_S):
			_source.hold = {"brake_held": true}
		@warning_ignore("unsafe_method_access")
		if not acts and player.ball_position().distance_to(at) > 12.0:
			@warning_ignore("unsafe_method_access")
			player.reset_to(at, Vector3.FORWARD * SPEED)
		elif not acts:
			@warning_ignore("unsafe_method_access")
			player.set_velocity_now(Vector3.FORWARD * SPEED)
		await physics_frame
		# Cold, by the key or by going off: nothing more can come of this one.
		if red.value < Redline.MAX:
			break
	await _frames(hz * 0.2)
	_source.hold = {}
	@warning_ignore("return_value_discarded")
	t.eq(say + "the shell went off", _own, 0 if acts else 1)
	@warning_ignore("return_value_discarded")
	t.eq(say + "the sign is gone", _shown(), false)


func _frames(count: float) -> void:
	for i in ceili(count):
		await physics_frame
