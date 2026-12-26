extends SceneTree

# smoke: fixed-fps=60 timeout=900s

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# A run that is left in a boss fight comes back at that boss, whichever way it was left. The fight starts over.

var _t := T.new("run_continue_boss_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_boss_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for world in _c.game.ctx.stages.worlds():
		await _boss(world)
	_c.close()
	quit(_t.verdict())


func _boss(world: int) -> void:
	var stage: int = _c.game.ctx.stages.last_of(world)
	_c.game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	_c.game.run.add_cogs(40 + stage)
	_c.game.run.landed = true
	_c.game.flow.save_cleared(Vector3(0.0, 4.0, 20.0))
	if not _t.check("%d: Continue on the way to the boss" % stage, await _c.again()):
		return
	await _c.ticks(3)
	var fresh := _picture()
	_t.check("%d: the fight is on" % stage, fresh.fighting, str(fresh))
	for way in ["window", "pause", "title", "hard close"]:
		_c.game.ctx.boss.phase += 1
		await _c.ticks(30)
		_c.leave(way)
		_t.check("%d: Continue after the %s" % [stage, way], await _c.again())
		await _c.ticks(3)
		_t.eq("%d: the same boss, from the start, after the %s" % [stage, way], _picture(), fresh)


func _picture() -> Dictionary:
	var game = _c.game
	var boss = game.ctx.boss
	return {"stage": game.run.stage, "state": game.flow.state_name(), "arena": game.flow.in_arena,
		"fighting": boss != null and boss.active(), "phase": boss.phase if boss != null else -1, "cogs": game.run.cogs}
