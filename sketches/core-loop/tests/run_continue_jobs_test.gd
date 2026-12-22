extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# A job that is half done when the game is closed is half done after Continue: rounds that were paid, marks that were
# taken, a limit that is running, and the jobs that a yard still asks for.

const KINDS := ["scattered_marks", "objective_limit", "round_arena"]
const STEP := 1.0 / 90.0
# With this draw one of the parks asks for two jobs.
const DRAW := 0
const MOST_STEPS := 90 * 120

var _t := T.new("run_continue_jobs_test")
var _c
var _seen := {}


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_jobs_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1, 1, DRAW)
	for stage in range(1, 7):
		await _park(stage)
	for kind in KINDS:
		if not _seen.has(kind):
			_t.skip(kind, "none of the six parks drew one")
	_t.check("a yard was half done", _seen.has("yard"))
	_c.close()
	quit(_t.verdict())


func _park(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	var half := {}
	for s in game.world.activities.sites:
		if s.id in KINDS and not _seen.has(s.id) and not s.done and not s.failed:
			_half(game, s)
			_seen[s.id] = true
			half[s.given_id] = _state(s)
	var needs: Array = game.world.locks.job_remaining()
	if needs.size() > 1:
		game.events.activity_done.emit(needs[0], game.player.ball_position())
		needs = game.world.locks.job_remaining()
		_seen["yard"] = true
	print("%d: kinds %s, half done %s, the yard asks for %s" % [stage, game.world.activities.sites.map(func(s): return s.id), half, needs])
	await _c.ticks(2)
	for s in game.world.activities.sites:
		if half.has(s.given_id):
			half[s.given_id] = _state(s)
	game.flow.keep_now()
	_t.check("%d: Continue goes on" % stage, await _c.again_at_once())
	game = _c.game
	await _c.built()
	_t.eq("%d: the yard asks for what was left" % stage, game.world.locks.job_remaining(), needs)
	var found := 0
	for s in game.world.activities.sites:
		if half.has(s.given_id):
			found += 1
			_t.eq("%d: %s goes on" % [stage, s.given_id], _state(s), half[s.given_id])
	_t.eq("%d: every half-done job is there" % stage, found, half.size())


func _half(game, s) -> void:
	var jobs = game.world.activities
	match s.id:
		"scattered_marks":
			jobs.step_pocket(s, STEP, s.targets[0])
			_t.check("a mark was taken", s.marks_taken == 1)
		"objective_limit":
			jobs.step_pocket(s, STEP, s.global_position)
			_t.check("the limit runs", s.started)
		"round_arena":
			for i in MOST_STEPS:
				jobs.step_pocket(s, STEP, s.global_position)
				if s.round_payments == 1:
					break
				for enemy in s.pack:
					if is_instance_valid(enemy) and not enemy.is_dead():
						game.ctx.spawner.strike(enemy, "ram", 1000000.0)
			_t.check("a round was paid", s.round_payments == 1 and not s.done)


func _state(s) -> Dictionary:
	var at: Array = s.round_rewards.map(func(reward): return [Vector3i(reward.pickup.global_position.round()), reward.parts])
	return {"done": s.done, "failed": s.failed, "marks": s.marks_taken, "taken": s.taken.size(), "rounds": s.round_payments, "rewards": at, "running": s.id == "objective_limit" and s.started}
