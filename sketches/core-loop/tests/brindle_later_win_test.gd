# smoke: fixed-fps=60 timeout=600s (three wins ridden to a gate, a fourth that waits out its whole time)
extends SceneTree

# Somebody who has beaten Brindle before gets the short win, and its gates wait for the ball as the first win's do: in
# the second and the third win a rolling ball steers itself through a gate and gets that gate's part, none is given
# before, and the win goes on only then. In a fourth nobody takes a gate: after Boss.CHOICE_LIMIT_S the first part is
# given, once.

const Game := preload("res://src/game.gd")
const Boss := preload("res://src/boss/boss.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 60
const DIR := "user://brindle_later_win_test/"
const RING_M := 24.0
const ROLL_MS := 22.0
const PUSH_MS := 30.0
const OPEN_S := 8.0
const RIDE_S := 25.0
const ON_S := 40.0

var _t := T.new("brindle_later_win_test")
var _game
var _source := Intent.Scripted.new()
var _wins := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	Engine.physics_ticks_per_second = HZ
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	_game.run_store_path = DIR + "run.json"
	root.add_child(_game)
	Harness.install(_game)
	_game.ctx.calm = true
	_game.player.source = _source
	await _frames(2)
	for win in 3:
		await _ride_to_a_gate()
	await _take_none()
	_game.free()
	await _frames(2)
	quit(_t.verdict())


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, seconds: float) -> float:
	for i in roundi(seconds * HZ):
		if done.call():
			return float(i) / HZ
		await physics_frame
	return seconds if done.call() else -1.0


# The next run won at the first world's boss with the ball rolling round the bowl.
func _win(label: String) -> bool:
	_wins += 1
	_game.flow.show_title()
	await _frames(2)
	Harness.start_run(_game)
	await _frames(5)
	_game.flow.enter_stage(_game.ctx.stages.last_of(1), Vector3.ZERO, false)
	Harness.enter(_game, Vector3(0.0, 0.0, 16.0))
	await _frames(2)
	if not _t.check("%s: the arena stands" % label, _game.flow.state_name() == "boss" and is_instance_valid(_game.boss.arena), _game.flow.state_name()):
		return false
	var angle := 1.3 * _wins
	Harness.put_ball(_game, Harness.ground_spot(_game.boss, angle, RING_M), Vector3(-sin(angle), 0.0, cos(angle)) * ROLL_MS)
	_game.camera.snap(Vector3(-sin(angle), 0.0, cos(angle)))
	await _frames(1)
	var seen: bool = _game.ctx.profile.earned("brindle_routed")
	Harness.defeat(_game)
	await _frames(1)
	_t.check("%s: Brindle was %sbeaten before" % [label, "" if _wins > 1 else "not "], seen == (_wins > 1))
	return _t.check("%s: two parts are offered" % label, _game.boss.brindle_cobalt_offers.size() == 2, _game.flow.state_name())


func _gates() -> Node:
	return _game.boss.arena.get_node_or_null("BrindleCobaltGates") if is_instance_valid(_game.boss.arena) else null


func _count(part_id: String) -> int:
	return Array(_game.run.parts).count(part_id)


func _ride_to_a_gate() -> void:
	var label := "win %d" % (_wins + 1)
	if not await _win(label):
		return
	var offers: Array = _game.boss.brindle_cobalt_offers.duplicate()
	var opened := await _until(func(): return _gates() != null and _gates().is_open(), OPEN_S)
	_t.check("%s: the gates open" % label, opened >= 0.0, "after %.2f s, flow %s" % [opened, _game.flow.state_name()])
	var given := _count(offers[0]) + _count(offers[1])
	var took := -1.0
	for i in roundi(RIDE_S * HZ):
		if _game.boss.brindle_cobalt_picked != "":
			took = float(i) / HZ
			break
		if _game.flow.state_name() != "victory":
			break
		_steer()
		await physics_frame
	_source.hold = {}
	var got: String = _game.boss.brindle_cobalt_picked
	_t.check("%s: the ball rolls through a gate and gets its part, once, and none before" % label, given == 0 and took >= 0.0
		and got in offers and _count(offers[0]) + _count(offers[1]) == 1 and _count(got) == 1 and _game.flow.state_name() == "victory",
		"gates after %.2f s, taken %.2f s later: '%s' of %s, %d given before, flow %s; ball %.0v, gates %s" % [opened, took, got, offers, given, _game.flow.state_name(),
			_game.player.shown_position(), _gates().offers.map(func(offer): return offer["at"].round()) if _gates() != null else []])
	var on := await _until(func(): return _game.flow.state_name() == "stage", ON_S)
	_t.check("%s: then the win goes on" % label, on >= 0.0 and _count(offers[0]) + _count(offers[1]) == 1, "after %.1f s, flow %s" % [on, _game.flow.state_name()])


# The stick alone, by the way the player looks: at the nearest gate that stands open, else the nearest, through its
# front or round to it first.
func _steer() -> void:
	var gates = _gates()
	if gates == null or not gates.is_open():
		return
	var ball: Vector3 = _game.player.shown_position()
	var best := 0
	var least := INF
	for i in gates.offers.size():
		var cost: float = ball.distance_to(gates.offers[i]["at"]) + (0.0 if gates.armed(i) else 1000.0)
		if cost < least:
			least = cost
			best = i
	var at: Vector3 = gates.offers[best]["at"]
	var facing: Vector3 = gates.offers[best]["facing"]
	var to := at + facing * (4.0 if (ball - at).dot(facing) < 0.0 else -16.0) - ball
	to.y = 0.0
	var velocity: Vector3 = _game.player.planar_velocity()
	var push := to.normalized() * maxf(PUSH_MS, velocity.length()) - velocity
	_game.camera.snap((push if push.length() > 1.0 else to).normalized())
	_source.hold = {"move": Vector2(0.0, 1.0)}


func _take_none() -> void:
	var label := "win %d, no gate taken" % (_wins + 1)
	if not await _win(label):
		return
	Harness.put_ball(_game, Harness.ground_spot(_game.boss, 0.0, 0.0))
	var offers: Array = _game.boss.brindle_cobalt_offers.duplicate()
	var held := await _until(func(): return not _game.flow.choice_open(), Boss.CHOICE_LIMIT_S + 2.0)
	_t.check("%s: the win waits %.0f s with nothing given" % [label, Boss.CHOICE_LIMIT_S], absf(held - Boss.CHOICE_LIMIT_S) < 0.5
		and _game.flow.state_name() == "victory" and _count(offers[0]) + _count(offers[1]) == 0,
		"%.2f s, flow %s, first x%d, second x%d" % [held, _game.flow.state_name(), _count(offers[0]), _count(offers[1])])
	var on := await _until(func(): return _game.flow.state_name() == "stage", ON_S)
	_t.check("%s: then the first part is given once and the win goes on" % label, on >= 0.0 and _count(offers[0]) == 1 and _count(offers[1]) == 0,
		"after %.1f s, first x%d, second x%d" % [on, _count(offers[0]), _count(offers[1])])
