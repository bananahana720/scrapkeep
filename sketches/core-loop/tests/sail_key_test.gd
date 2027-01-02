# smoke: timeout=300s fixed-fps=15
# slow: seven falls and four sails over the open sky, each some seconds of game time
extends SceneTree
# guards: src/ui/first_steps.gd _teach_sail _falls_short

# Over the open sky of the Islands the key of the sail stands beside a ball that would fall into the net,
# and never comes back once the sail was out. A ball that comes down on a deck by itself is asked for nothing.
# PLANT --plant-deaf -> [the key comes to a ball that falls short]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const SAIL := FirstSteps.SAIL
# Past the seam of the landing sheet with the deck.
const ON_THE_LOOM := -110.0

var _t := T.new("sail_key_test")
var _g: Game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded")
func _run() -> void:
	StageLocks.active = false
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = _source
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 240:
		await physics_frame
	var profile: UiProfile = _g.hud.profile
	profile.glyph_uses.erase(SAIL)
	_key_rules()
	if T.plant_active("--plant-deaf"):
		profile.glyph_uses[SAIL] = 1
	_t.check("a ball that lands by itself is asked for nothing", not await _fall(Vector3(0, 98, -606), Vector3(0, -2, 26), false))
	_t.check("the key comes to a ball that falls short", await _fall(Vector3(0, 90, -372), Vector3(0, 0, 26), false))
	_t.check("and is not learned by falling", profile.uses(SAIL) == 0)
	_t.check("a key that is held already and opens nothing is not asked for", await _asked_while_held() == 0)
	await _fall(Vector3(0, 90, -372), Vector3(0, 0, 26), true)
	_t.check("a sail that was out has been learned", profile.uses(SAIL) > 0)
	_t.check("and the key stays away", not await _fall(Vector3(0, 90, -372), Vector3(0, 0, 26), false))
	await _crosses()
	quit(_t.verdict())


# From the tram the far deck is within reach of the sail, however late the key is pressed, and the way on is open.
func _crosses() -> void:
	for speed: float in [20.0, 30.0]:
		for wait: float in [0.1, 1.2]:
			var at := await _sail_over(speed, wait)
			_t.check("a sail opened %.1f s after the lip at %.0f m/s reaches the loom deck and rolls on" % [wait, speed], at.z > ON_THE_LOOM and at.y > 60.0, str(at.round()))


func _sail_over(speed: float, wait: float) -> Vector3:
	_source.hold = {}
	_g.world.ride = null
	_g.player.reset_to(Vector3(0, _g.ctx.terrain.height(0, -400) + 1.05, -400), Vector3(0, 0, speed))
	_g.camera.snap(Vector3.BACK)
	var air := 0.0
	for i in 20 * Engine.physics_ticks_per_second:
		await physics_frame
		var ball: Vector3 = _g.player.ball_position()
		if ball.z > -380.0 and not _g.player.state.grounded:
			air += 1.0 / Engine.physics_ticks_per_second
			if air >= wait and _source.hold.is_empty():
				_source.press["jump_pressed"] = true
				_source.hold = {"jump_held": true}
		if ball.y < 40.0 or ball.z > ON_THE_LOOM:
			break
	_source.hold = {}
	return _g.player.ball_position()


# It waits for no voice line, its track says hold, and a ball the net has already caught needs no sail.
func _key_rules() -> void:
	var keys: Object = _g.hud.key_glyphs
	keys.teach(SAIL, "jump", "ab_kest_glide", Vector3.INF, true)
	_t.check("the key waits for no voice line and no other key", keys.lesson_now(0.0, {"hushed": true}, false) == SAIL)
	_t.check("its track says: hold", keys.holds(SAIL))
	keys.forget(SAIL)
	var net: Object = _g.world.catch_net
	var was: String = net.state
	net.state = CatchNet.HANGING
	_t.check("a net that has the ball is busy", not _g.world.net_waits())
	net.state = was


# Jumps off the lip and keeps the key down. The air jump is unspent, so the sail stays shut.
func _asked_while_held() -> int:
	_source.hold = {}
	_g.player.reset_to(Vector3(10, _g.ctx.terrain.height(10, -398) + 1.05, -398), Vector3(0, 0, 26))
	_g.camera.snap(Vector3.BACK)
	var asked := 0
	for i in 200:
		if i == 20:
			_source.press["jump_pressed"] = true
			_source.hold = {"jump_held": true}
		await physics_frame
		if not _g.player.kit.gliding and i > 20:
			asked += int(_g.hud.key_glyphs.shown.any(func(prompt: Dictionary) -> bool: return prompt["verb"] == SAIL))
		if _g.player.ball_position().y < 40.0:
			break
	_source.hold = {}
	return asked


# Lets a ball go over the sky, and says whether the key stood there before it was in the net or on a deck.
func _fall(from: Vector3, going: Vector3, sail: bool) -> bool:
	_source.hold = {}
	_g.player.reset_to(from, going)
	_g.camera.snap(Vector3.BACK)
	var seen := false
	for i in 180:
		if sail:
			_source.hold = {"jump_held": true}
			if i == 5:
				_source.press["jump_pressed"] = true
		await physics_frame
		seen = seen or _g.hud.key_glyphs.shown.any(func(prompt: Dictionary) -> bool: return prompt["verb"] == SAIL)
		if _g.player.ball_position().y < 40.0 or _g.player.state.grounded and i > 10:
			break
	_source.hold = {}
	return seen
