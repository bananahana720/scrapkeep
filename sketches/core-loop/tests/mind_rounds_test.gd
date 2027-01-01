# smoke: timeout=600s (the whole last fight, the real ball, headless)
extends SceneTree

# The Mind's fight driven end to end with the real ball. A player who watches the floor and goes in while the hand is
# down wins in a few minutes; a player who only charges is hurt far more. No line of the fight writes the ball's
# velocity, the way in it covers is never the only one, and every mark is on the floor long enough to leave.
# `learner` reads the same floor but sees each thing 0.9 s late, as a first-timer does.
# `-- reader`, `-- learner`, `-- charger` or `-- idler` runs one player. Without one, all four play side by side, each in
# a game of its own: one after another they take longer than a test may.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")

const ChildRuns := preload("res://tests/trees/child_runs.gd")

# Each player, and how many checks it has to pass.
const PLAYERS := {"reader": 4, "learner": 2, "charger": 1, "idler": 1}
const CHILD_SECONDS := 560.0
const CAP_SECONDS := 420.0
const CAP_CARELESS := 120.0
const CIRCLE := 20.0
const PACE := 22.0
const REACT := 0.35
const SLOW_REACT := 0.9
const LONGEST := 330.0
const SHORTEST := 75.0
const LEAST_WARN := 0.9

var t := T.new("mind_rounds_test")
var game
var player
var mind


func _initialize() -> void:
	if OS.get_cmdline_user_args().is_empty():
		_all_at_once()
		quit(t.verdict())
		return
	for who: String in PLAYERS:
		if T.plays(who):
			await _open()
			await _play(who)
			game.queue_free()
			await process_frame
	quit(t.verdict())


func _all_at_once() -> void:
	var jobs := []
	for who: String in PLAYERS:
		jobs.append({"script": "res://tests/mind_rounds_test.gd", "args": [who]})
	var results := ChildRuns.run(jobs, CHILD_SECONDS, maxi(2, OS.get_processor_count()))
	for i in results.size():
		var result: Dictionary = results[i]
		var who: String = PLAYERS.keys()[i]
		print(result["log"])
		var told := ChildRuns.summary(result)
		var lines: Array = told["checks"]
		var passed := lines.filter(func(line: String) -> bool: return line.ends_with(" -> PASS")).size()
		var errors: Array = told["errors"]
		var clean: bool = not result["timed_out"] and errors.is_empty() and String(result["log"]).contains("%s | ended" % who)
		var _ok := t.check("the %s played to the end and passed" % who, clean and passed == int(PLAYERS[who]) and not lines.any(func(line: String) -> bool: return line.ends_with(" -> FAIL")),
			"%d of %d, %.0f s, timed out %s, %s" % [passed, PLAYERS[who], result["seconds"], result["timed_out"], errors.slice(0, 2)])


func _open() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.flow.victory_lap = false
	player = game.player
	player.source = Intent.Scripted.new()
	Harness.boot(game)
	Harness.enter_world(game, 3)
	mind = Harness.module(game, 3)
	game.run.set_max_hp(100000.0)


# Turn a wish in the world into the stick, whatever way the camera looks, and push against the drift as a hand does.
func _roll(toward: Vector3, more := {}) -> void:
	var drift: Vector3 = player.body().linear_velocity
	var flat := Vector3(toward.x, 0.0, toward.z).normalized() * PACE - Vector3(drift.x, 0.0, drift.z)
	flat = flat.normalized() if flat.length() > 1.0 else Vector3(toward.x, 0.0, toward.z).normalized()
	var look: Basis = game.camera.yaw_basis()
	player.source.hold = {"move": Vector2(flat.dot(look.x), flat.dot(-look.z))}.merged(more)


# Round the last glove the short way, wide enough not to touch it.
func _round_the_back(out: Vector3) -> Vector3:
	var turn: float = mind.gloves.facing.signed_angle_to(out.normalized(), Vector3.UP)
	var way := 1.0 if turn >= 0.0 else -1.0
	var pull := clampf((11.0 - out.length()) / 4.0, -1.0, 1.0)
	return out.normalized().rotated(Vector3.UP, way * PI * 0.5) + out.normalized() * pull


func _play(who: String) -> void:
	var hz := float(Engine.physics_ticks_per_second)
	var hits := []
	var blows := []
	var starts := {}
	var least := [INF]
	game.events.world_fact.connect(func(kind: String, _at: Vector3):
		if kind.begins_with("mind_"):
			blows.append(kind))
	game.events.boss_attack_telegraphed.connect(func(_id: String, warn: float): least[0] = minf(least[0], warn))
	if OS.has_environment("FROM"):
		while mind.clock < 3.1:
			await physics_frame
		mind.jump_to_phase(int(OS.get_environment("FROM")))
	var hands := 1.0
	var seen_open := 0.0
	var landings := 0
	var clock := 0.0
	var cap := CAP_SECONDS if who in ["reader", "learner"] else CAP_CARELESS
	var react := SLOW_REACT if who == "learner" else REACT
	while mind.active() and clock < cap:
		await physics_frame
		clock += 1.0 / hz
		if not mind.active() or not is_instance_valid(mind.warden):
			break
		if not starts.has(mind.phase):
			starts[mind.phase] = clock
			print("%s | phase %d at %.1f s | hits taken %d | %s" % [who, mind.phase, clock, mind.landings.size(), blows.size()])
		if mind.landings.size() > landings:
			landings = mind.landings.size()
			hits.append("%s p%d" % [mind.landings.back()["id"], mind.phase])
		var ball: Vector3 = player.ball_position()
		if OS.has_environment("TRACE") and fmod(clock, 0.5) < 1.0 / hz:
			print("  %.1f s beat %.1f r %.1f up %.1f v %.1f open %s cover %s blows %d" % [clock, mind.beat.position if mind.beat.running else -1.0,
				Vector2(ball.x - mind.warden.global_position.x, ball.z - mind.warden.global_position.z).length(), ball.y - mind.warden.global_position.y,
				player.body().linear_velocity.length(), mind.guard_open(), mind.guard.cover, mind.guard.blows])
		var out: Vector3 = ball - mind.warden.global_position
		out.y = 0.0
		var side := out.normalized().cross(Vector3.UP) * hands
		seen_open = seen_open + 1.0 / hz if mind.guard_open() else 0.0
		match who:
			"idler":
				player.source.hold = {}
			"charger":
				_roll(-out)
			_:
				var danger := Vector3.ZERO
				for attack in mind.attacks:
					var h = attack["hazards"][0]
					if h.is_done() or h.age < react:
						continue
					if attack["family"] == "rush":
						# The gloves are about to clap shut: one blow, then out.
						if out.length() < MindAttacks.CLAP_REACH + 2.0:
							danger = out
						continue
					var off: float = h.lane_lateral(ball)
					if absf(off) < h.half_width + 2.0 and h.lane_along(ball) > -2.0:
						danger = h.side() * (signf(off) if absf(off) > 0.3 else hands)
				if danger != Vector3.ZERO and not (mind.guard_open() and out.length() < 7.0):
					_roll(danger)
				elif mind.phase == 4 and not mind.guard_open():
					_roll(_round_the_back(out))
				elif mind.phase == 3 and mind.job() == "mind_weight" and mind.guard.idle_cycles >= 0 and not player.kit.hooked:
					_roll(side)
					var weight = mind.weight_ready()
					if weight.global_position.distance_to(ball) < 32.0:
						player.grapple_to(weight.global_position, Vector3.DOWN, weight)
				elif mind.guard_open() and seen_open > react:
					var over: bool = mind.guard.cover == MindGuard.SIDES
					var more := {}
					if over and out.length() < 15.0:
						if player.state.on_floor():
							player.source.press["jump_pressed"] = true
						more = {"jump_held": true}
						if out.length() < 5.0:
							more = {"brake_held": true}
					_roll(-out, more)
				else:
					var pull := clampf((CIRCLE - out.length()) / 6.0, -1.0, 1.0)
					_roll(side + out.normalized() * pull)
	print("%s | ended %.1f s, phase %d, phases at %s" % [who, clock, mind.phase, starts])
	print("%s | hits taken: %s" % [who, hits])
	print("%s | facts: %s" % [who, blows])
	if who == "reader":
		t.check("a player who watches the floor wins", mind.routed(), "phase %d after %.0f s" % [mind.phase, clock])
		t.check("it takes minutes, not seconds", clock > SHORTEST and clock < LONGEST, "%.0f s" % clock)
		t.eq("the fight goes through all four phases", starts.keys(), [1, 2, 3, 4])
		t.check("every mark is on the floor long enough to leave", least[0] >= LEAST_WARN, "shortest %.2f s" % least[0])
	elif who == "learner":
		t.check("a first-timer wins too", mind.routed(), "phase %d after %.0f s" % [mind.phase, clock])
		t.check("and is hurt on the way", hits.size() >= 1, "%d hits" % hits.size())
	elif who == "charger":
		var _ok := t.check("one who only rams never sees the last round", mind.active() and mind.phase < 4, "phase %d after %.0f s" % [mind.phase, clock])
	elif who == "idler":
		t.check("a ball that sits still is hit again and again", hits.size() >= 10, "%d hits" % hits.size())
