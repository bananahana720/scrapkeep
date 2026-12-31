extends SceneTree

@warning_ignore_start("return_value_discarded")

# A blow that would end the run and is caught by the Spare Frame is told once: its own sound, a star and a ring at the
# ball, and the words that the part is used. An ordinary blow tells none of it.

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const Context := preload("res://src/core/context.gd")
const Hud := preload("res://src/ui/hud.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("death_averted_test")
var _game: Game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _game.flow == null or _game.presentation == null:
		return false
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
	var stars: Array = shown.vfx._glyphs.filter(func(one: Dictionary) -> bool: return Vector3(one.get("on_ball", Vector3.INF)).is_finite() and float(one["t"]) < 1.0)
	_game.player.global_position += Vector3(30.0, 0.0, 0.0)
	var ball: Vector3 = _game.player.shown_position()
	for one: Dictionary in stars:
		shown.vfx._draw_glyph(one)
	_t.check("and both roll along with the ball", stars.size() == 2 and stars.all(func(one: Dictionary) -> bool: return (one["node"] as Node3D).global_position.distance_to(ball) < 2.5))
	_t.check("and told in words", "death_averted" in Hud.toast_kinds() and Hud.toast_text("death_averted") != "", Hud.toast_text("death_averted"))
	_game.free()
	quit(_t.verdict())
	return true
