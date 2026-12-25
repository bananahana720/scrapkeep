extends SceneTree

# The part a machine that runs off wears (runner.gd), in the real parks: it is paid once, also after Continue.
# (a) a hook aimed at the part takes it at once, and the ball keeps its speed;
# (b) rammed twice and continued, the machine still wears the same part and the third ram pays it, once;
# (c) continued after that, the machine is gone and nothing is paid again.
# Planted: when the park forgets what it gave, the part is paid twice.
# smoke: solo timeout=600s fixed-fps=60

const ContinuedRun := preload("res://tests/support/continued_run.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Runner := preload("res://src/world/runner.gd")
const RunnerRows := preload("res://src/world/runner_rows.gd")
const Intent := preload("res://src/movement/intent.gd")

const BEHIND_M := 22.0
const HOOK_S := 4.0
const SPEED := 20.0
# A ball that hooks the part may lose no more than rolling costs it.
const LOST_MPS := 1.5

var _t := preload("res://tests/support/t.gd").new("runner_part_test")
var _run


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	for stage in range(1, ParkDefs.COUNT + 1):
		var rows := RunnerRows.of(String(ParkDefs.DEFS[stage - 1].get("map", "")))
		for row: Dictionary in rows:
			await _hooked(row, stage)
			await _rammed(row, stage)
	_t.eq("every machine was met", _t.checks > 0, true)
	quit(_t.verdict())


func _start(row: Dictionary, stage: int) -> Runner:
	_run = ContinuedRun.new(self, "runner_part")
	_run.table = "park"
	await _run.start(stage, 0)
	_run.game.ctx.calm = true
	return _machine(row)


func _machine(row: Dictionary) -> Runner:
	return _run.game.world.get_node("Runner_" + String(row.id))


func _level_m(row: Dictionary) -> float:
	return preload("res://src/world/route.gd").new(RunnerRows.road(row)).lengths[int(row.home) + 1]


func _hooked(row: Dictionary, stage: int) -> void:
	var runner := await _start(row, stage)
	var game = _run.game
	var parts: Array = game.run.parts.duplicate()
	runner.set_off(_level_m(row))
	await physics_frame
	var ahead := -runner.global_basis.z
	game.player.reset_to(runner.global_position - ahead * BEHIND_M + Vector3.UP * 1.2, ahead * SPEED)
	var part: Node3D = runner.get_node("WornPart")
	var id: String = runner.part_id
	var before := 0.0
	var after := -1.0
	for i in int(HOOK_S * Engine.physics_ticks_per_second):
		if not is_instance_valid(part) or not part.is_inside_tree():
			break
		var look: Vector3 = part.global_position - game.camera.aim_origin()
		game.camera.yaw = atan2(-look.x, -look.z)
		game.camera.pitch = atan2(look.y, Vector2(look.x, look.z).length())
		if runner.state == Runner.RUNNING and i > 10 and i % 20 == 0:
			game.player.source.press = {"harpoon_pressed": true}
		before = game.player.planar_velocity().length() if runner.state == Runner.RUNNING else before
		await physics_frame
		if runner.state != Runner.RUNNING and after < 0.0:
			after = game.player.planar_velocity().length()
	_t.eq("%s: one hook takes the part, no ram needed" % row.id, [game.run.parts.slice(parts.size()), runner.rams], [[id], 0])
	_t.check("%s: the hook costs no speed" % row.id, after >= before - LOST_MPS, "%.1f, then %.1f m/s" % [before, after])
	_run.close()


func _ram(runner: Runner) -> void:
	var rams := runner.rams
	for i in 3 * Engine.physics_ticks_per_second:
		if runner.rams > rams:
			return
		_run.game.player.reset_to(runner.global_position + Vector3.UP)
		await physics_frame


func _rammed(row: Dictionary, stage: int) -> void:
	var runner := await _start(row, stage)
	runner.set_off(_level_m(row))
	var id := runner.part_id
	var parts: Array = _run.game.run.parts.duplicate()
	await _ram(runner)
	await _ram(runner)
	_t.eq("%s: two rams pay no part" % row.id, _run.game.run.parts, parts)
	_t.check("%s: the run is continued" % row.id, await _go_on())
	runner = _machine(row)
	_t.eq("%s: it stands again, rammed twice, with the same part" % row.id, [runner.state, runner.rams, runner.part_id], [Runner.STANDING, 2, id])
	runner.set_off(_level_m(row))
	await _ram(runner)
	await _run.ticks(90)
	_t.eq("%s: the third ram pays the part once" % row.id, _run.game.run.parts, parts + [id])
	_t.check("%s: the run is continued again" % row.id, await _go_on())
	runner = _machine(row)
	_t.eq("%s: it is gone and pays nothing more" % row.id, [runner.state, runner.has_node("WornPart"), _run.game.run.parts], [Runner.GONE, false, parts + [id]])
	_run.game.flow.keep_now()
	await _run.frames(3)
	_run.change_progress(func(doc): doc.given.taken = {})
	_t.check("planted: a park that forgets is continued", await _reopen())
	runner = _machine(row)
	runner.set_off(_level_m(row))
	for i in 3:
		await _ram(runner)
	await _run.ticks(90)
	_t.eq("planted: a park that forgets pays a second part", _run.game.run.parts.size(), parts.size() + 2)
	_run.close()


func _go_on() -> bool:
	_run.game.flow.keep_now()
	await _run.frames(3)
	return await _reopen()


func _reopen() -> bool:
	if not await _run.again():
		return false
	_run.game.ctx.calm = true
	await _run.built()
	return true
