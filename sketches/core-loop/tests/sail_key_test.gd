# smoke: timeout=300s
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
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const SAIL := FirstSteps.SAIL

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
	if T.plant_active("--plant-deaf"):
		profile.glyph_uses[SAIL] = 1
	_t.check("a ball that lands by itself is asked for nothing", not await _fall(Vector3(0, 98, -606), Vector3(0, -2, 26), false))
	_t.check("the key comes to a ball that falls short", await _fall(Vector3(0, 90, -372), Vector3(0, 0, 26), false))
	_t.check("and is not learned by falling", profile.uses(SAIL) == 0)
	await _fall(Vector3(0, 90, -372), Vector3(0, 0, 26), true)
	_t.check("a sail that was out has been learned", profile.uses(SAIL) > 0)
	_t.check("and the key stays away", not await _fall(Vector3(0, 90, -372), Vector3(0, 0, 26), false))
	quit(_t.verdict())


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
