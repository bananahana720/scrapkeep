# smoke: solo timeout=600s fixed-fps=90
# PLANT --plant-deaf -> [while a way out is shown nothing of the bolt points] [a warning that comes and goes does not bring it back]
# PLANT --plant-stays-back -> [and it points again soon after]
extends SceneTree

# A ball that carries a bolt has an arm of light that points to the bolt's goal (presentation/strike_glow.gd). In a
# warning the way out is the only arrow: the arm steps back to the short arcs round the ball, stays back while warnings
# come and go, and points again when they are over. The real summit, the real bolt, a real mark on the ground.
# `--rate=60|90|120`.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const T := preload("res://tests/support/t.gd")

const SUMMIT := 6
const RING_M := 7.0
# The arcs end this near to the ball, the arm goes on to twelve metres.
const ARCS_M := 4.0
const AGAIN_S := 1.5

var t := T.new("strike_arm_yields_test")
var game
var hz := 90
var spot := Vector3.INF


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
	Engine.physics_ticks_per_second = hz
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.flow.enter_stage(SUMMIT, Vector3.ZERO, false)
	await _pass(1.0)
	game.run.set_max_hp(100000.0)
	spot = game.player.ball_position()
	var label := "%d Hz: " % hz
	var field = game.world.strike_field()
	if not t.check(label + "the summit has bolts", field != null):
		quit(t.verdict())
		return
	field.carry.take()
	await _pass(0.5)
	t.check(label + "the bolt has a goal", game.world.strike_target().is_finite())
	t.check(label + "without a warning the arm points", _reach() > ARCS_M * 2.0, "%.1f m" % _reach())
	if T.plant_active("--plant-deaf"):
		game.get_node("StrikeGlow").listens = false
	var mark := _mark()
	await _pass(0.1)
	t.check(label + "the mark shows a way out", game.combat.open_way() != Vector3.ZERO and game.hud.shows_way_out())
	t.check(label + "while a way out is shown nothing of the bolt points", await _farthest(1.0) < ARCS_M)
	t.check(label + "the ball still wears its bolt", _reach() > 1.0, "%.1f m" % _reach())
	var most := 0.0
	for i in 4:
		mark.free()
		most = maxf(most, await _farthest(0.3))
		mark = _mark()
		most = maxf(most, await _farthest(0.2))
	t.check(label + "a warning that comes and goes does not bring it back", most < ARCS_M, "%.1f m" % most)
	if not T.plant_active("--plant-stays-back"):
		mark.free()
	field.carry.take()
	t.check(label + "and it points again soon after", await _farthest(AGAIN_S) > ARCS_M * 2.0, "%.1f m" % _reach())
	game.free()
	quit(t.verdict())


func _mark() -> Node3D:
	return Telegraph.ring(game.combat, game.ctx.terrain, Threat.Type.INSTANT, game.player.ball_position() + Vector3(2.0, 0.0, 1.0), RING_M)


# How far from the ball the farthest piece of the bolt that is drawn stands, over some time and now.
func _farthest(seconds: float) -> float:
	var most := 0.0
	for i in _ticks(seconds):
		await physics_frame
		game.player.reset_to(spot, Vector3.ZERO)
		most = maxf(most, _reach())
	return most


func _reach() -> float:
	var most := 0.0
	for link: MeshInstance3D in game.get_node("StrikeGlow").find_children("*", "MeshInstance3D", true, false):
		if link.is_visible_in_tree():
			most = maxf(most, link.global_position.distance_to(game.player.shown_position()))
	return most


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame
		if spot.is_finite():
			game.player.reset_to(spot, Vector3.ZERO)


func _ticks(seconds: float) -> int:
	return roundi(seconds * hz)
