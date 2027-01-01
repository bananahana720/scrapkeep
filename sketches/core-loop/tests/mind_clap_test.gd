# smoke: fixed-fps=15
# slow: it plays the Mind from its first round, and each blow and each answer is waited out in game time
extends SceneTree
# guards: src/boss/mind.gd _mark_clap _physics_process
# guards: src/boss/mind_attacks.gd clap

# One blow and away: from the second round of the Mind on, a blow that counted is answered. Its foot is marked and the
# gloves clap shut there. A ball that stays is hit, one that has left is not, and the first round only teaches the opening.
# PLANT --plant-no-clap -> [phase 2: a ball that stays at its foot after its blow is hit]
#
# Evidence limit: the ball is put on its place every tick. What the mark looks like is for the film.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const RunState := preload("res://src/core/run_state.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const Mind := preload("res://src/boss/mind.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const T := preload("res://tests/support/t.gd")

const NEAR := 5.0

var _t: T
var _game: Game
var _mod: Mind


func _initialize() -> void:
	_t = T.new("mind_clap_test")
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	var run: RunState = _game.run
	run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	var ends := await _blow(1, NEAR, true)
	var _z := _t.check("the blow that ends the first round is not answered either", ends["counted"] and _mod.phase == 2 and not ends["marked"], str(ends))
	for phase: int in [1, 2, 3]:
		var stays := await _blow(phase, NEAR)
		if phase == 1:
			var _a := _t.check("the first round has no clap", stays["counted"] and not stays["marked"], str(stays))
			continue
		var _b := _t.check("phase %d: a ball that stays at its foot after its blow is hit" % phase, stays["counted"] and stays["hit"], str(stays))
		var _c := _t.check("phase %d: the mark stands for a second or more" % phase, float(stays["warned"]) >= 1.0, "%.2f s" % stays["warned"])
		var _d := _t.check("phase %d: nothing is marked there before the blow" % phase, not stays["early"], str(stays))
		var leaves := await _blow(phase, MindAttacks.CLAP_REACH + 2.0)
		var _e := _t.check("phase %d: one that rolls away is not" % phase, leaves["marked"] and not leaves["hit"], str(leaves))
	_game.free()
	quit(_t.verdict())


# One blow on the open machine, and then the ball held so far from it, off the hand's line.
func _blow(phase: int, far: float, ends_round := false) -> Dictionary:
	_mod.jump_to_phase(phase)
	var out := {"counted": false, "early": false, "marked": false, "hit": false, "warned": 0.0}
	var way := Vector3.RIGHT
	var since := 0.0
	var ball: PlayerBall = _game.player
	for tick in 30 * Engine.physics_ticks_per_second:
		var hub: Vector3 = _mod.warden.global_position
		var there: Vector3 = _mod.drop_point(hub.x + way.x * far, hub.z + way.z * far, _game.tuning.RADIUS)
		ball.reset_to(there, Vector3.ZERO)
		await physics_frame
		for attack: Dictionary in _mod.attacks.duplicate():
			var mark: Node3D = attack["hazards"][0]
			if attack["family"] != "rush":
				# Only the clap is asked here.
				attack["landed"] = true
				var heading: Vector3 = mark.get("heading")
				way = -heading
				continue
			if T.plant_active("--plant-no-clap"):
				mark.queue_free()
				_mod.attacks.erase(attack)
				continue
			out["early"] = out["early"] or not out["counted"]
			out["marked"] = true
			out["warned"] = maxf(float(out["warned"]), float(mark.get("warn_seconds")))
			out["hit"] = out["hit"] or attack["landed"]
		if not out["counted"] and _mod.guard_open() and _mod.beat.count() > Mind.BANG:
			_mod.guard.uncover()
			var _told := _mod.machine_blow({"crack": true, "dealt": 1.0}, "ram")
			out["counted"] = _mod.just_struck()
			if ends_round:
				var posture: BossPosture = _mod.warden.call("posture_model")
				posture.chunks -= 1
		elif out["counted"]:
			since += 1.0 / Engine.physics_ticks_per_second
			if since > 2.6:
				break
	return out
