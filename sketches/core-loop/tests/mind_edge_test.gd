# smoke: fixed-fps=15 timeout=300s (the live Mind, headless)
extends SceneTree
# guards: src/boss/mind.gd _up_to_ball _step_towards _lying_weights

# A ball that has come to rest at the edge of the Mind's room is not safe there. In every phase something strikes it within
# ten seconds, at four places round the bowl and at two tick rates. In the last phase the machine walks up to it, stays out
# of the weights that lie on the floor and of the cabinets, and moves no faster than it walks.
#
# Evidence limit: the ball is put back on its place every tick, twice just under the rim, where
# left alone it would roll off the bank, and twice where the floor ends. Headless.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Mind := preload("res://src/boss/mind.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")

const EDGE_R := [43.5, 35.5]
const WITHIN := 10.0
const GIVE_UP := 20.0
# The fight's opening and the break before a phase, in which nothing strikes.
const BREAKS_FOR := 3.5
# Each place lies across the room from the one before or a quarter further, so the machine has the longest way.
const TURNS := [45.0, 225.0, 135.0, 315.0]
const BODY_R := 2.4

var _t
var _game
var _mod


func _initialize() -> void:
	_t = T.new("mind_edge_test")
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	for phase: int in [1, 2, 3]:
		await _edge(phase, 120, TURNS.slice(0, 1))
	for hz: int in [60, 120]:
		await _edge(4, hz, TURNS)
	Engine.physics_ticks_per_second = 90
	_game.free()
	quit(_t.verdict())


func _edge(phase: int, hz: int, turns: Array) -> void:
	Engine.physics_ticks_per_second = hz
	_mod.jump_to_phase(phase)
	for tick in roundi(BREAKS_FOR * hz):
		await physics_frame
	var waits := []
	var fastest := 0.0
	var nearest_weight := INF
	var farthest := 0.0
	for turn: float in turns:
		var hub: Vector3 = _mod.pad.global_position
		var at: Vector3 = hub + Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn)) * EDGE_R[waits.size() / 2]
		at.y = _mod.room.surface(at.x, at.z) + _game.tuning.RADIUS
		var before: int = _mod.landings.size()
		var waited := 0
		var was: Vector3 = _mod.warden.global_position
		while _mod.landings.size() == before and waited < GIVE_UP * hz:
			_game.player.reset_to(at)
			await physics_frame
			waited += 1
			var now: Vector3 = _mod.warden.global_position
			fastest = maxf(fastest, (now - was).slide(Vector3.UP).length() * hz)
			was = now
			farthest = maxf(farthest, (now - hub).slide(Vector3.UP).length())
			for weight in _mod.room.weights:
				nearest_weight = minf(nearest_weight, (now - weight.global_position).slide(Vector3.UP).length())
		waits.append(snappedf(float(waited) / hz, 0.1))
	var label := "phase %d at %d Hz" % [phase, hz]
	_t.check("%s: a ball at rest at the edge is struck within %.0f s" % [label, WITHIN], waits.all(func(wait): return wait <= WITHIN), "after %s s" % [waits])
	if phase == 4:
		_t.check("%s: the machine walks, it never jumps" % label, fastest <= Mind.LOOSE_SPEED * 1.1, "%.1f m/s" % fastest)
		_t.check("%s: it passes the weights on the floor" % label, not _mod.room.weights.is_empty() and nearest_weight >= Mind.WEIGHT_CLEAR - 0.1, "%.2f m" % nearest_weight)
		_t.check("%s: it stays clear of the cabinets" % label, farthest <= MindRoom.CABINET_R - MindRoom.CABINET_REACH - BODY_R, "%.1f m out" % farthest)
