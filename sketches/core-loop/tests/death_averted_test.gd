# guards: src/presentation/juice.gd _on_death_averted
# guards: src/presentation/audio.gd _on_death_averted
extends SceneTree

@warning_ignore_start("return_value_discarded")

# A blow that would end the run and is caught by the Spare Frame is told once: its own sound, a star and a ring at the
# ball, and the words that the part is used. An ordinary blow tells none of it.

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const Context := preload("res://src/core/context.gd")
const Hud := preload("res://src/ui/hud.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("death_averted_test")
var _game: Game
var _sign: Node3D


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _game.flow == null or _game.presentation == null:
		return false
	if _sign != null:
		return _rolls_along()
	var ctx: Context = _game.ctx
	var shown: Presentation = _game.presentation
	var audio: Audio = shown.audio
	audio.sound_ready = true
	ctx.run.stage = 1
	ctx.run.one_shot_guard = false
	ctx.run.death_save_hook = func() -> float: return 20.0
	var glyphs: Dictionary = shown.vfx.spawned
	var told := func() -> Array:
		var heard := audio.cue_log.filter(func(cue: Array) -> bool: return cue[1] == "spare_frame" and cue[2] == "now").size()
		return [heard, int(glyphs.get("death_averted", 0))]
	ctx.run.hp = 50.0
	ctx.run.damage(5.0, "test")
	_t.eq("an ordinary blow says nothing of it", told.call(), [0, 0])
	ctx.run.damage(1.0e6, "test")
	_t.check("fixture: the run goes on", ctx.run.hp > 0.0 and ctx.run.death_save_spent)
	_t.eq("the blow it catches is heard once and seen as a star and a ring", told.call(), [1, 2])
	_t.check("and told in words", "death_averted" in Hud.toast_kinds() and Hud.toast_text("death_averted") != "", Hud.toast_text("death_averted"))
	@warning_ignore("unsafe_method_access")
	var star: Dictionary = shown.vfx.ball_glyph("death_averted", Vector3.UP, 1.0, 1.0, 1.0)
	_sign = star["node"]
	Harness.put_ball(_game, ctx.player.shown_position() + Vector3(30.0, 0.0, 0.0), Vector3.ZERO)
	return false


func _rolls_along() -> bool:
	@warning_ignore("unsafe_method_access")
	var ball: Vector3 = _game.ctx.player.shown_position()
	_t.check("a sign on the ball rolls along with it", _sign.visible and _sign.global_position.distance_to(ball) < 2.0, "%s, ball %s" % [_sign.global_position, ball])
	_game.free()
	quit(_t.verdict())
	return true
