extends SceneTree

const SpineWorlds := preload("res://tests/spine_worlds_test.gd")
const T := preload("res://tests/support/t.gd")

# Follow the real run into the Waking. Its plate counts the floors left; its body has no stagger
# meter. The meter, the ring, the chord and the open core are guarded on the park Wardens, in
# warden_ring_test, boss_plate_test and world_one_wardens_test.
const TICK_LIMIT := 60 * 30

var _t := T.new("stub_boss_read_test")
var _game
var _ticks := 0


func _initialize() -> void:
	_game = SpineWorlds.ThreeWorldGame.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _filled(plate) -> int:
	var count := 0
	for pip in plate.pips():
		if pip["filled"]:
			count += 1
	return count


func _strike(warden) -> void:
	var result: Dictionary = warden.judge_hit("slam", 9999.0, true, 3)
	warden.on_struck("slam", String(result.get("part", "")), result)
	if bool(result.get("shatter", false)):
		warden.take_damage(float(result.get("dealt", 0.0)))


func _body_spam(warden, plate) -> bool:
	for i in 12:
		_strike(warden)
	return not warden.staggered() and warden.chunks_left() == 4 and _filled(plate) == 4


func _finish(failed := false) -> void:
	_game.free()
	ChallengeDials.reset()
	quit(1 if failed else _t.verdict())


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	var flow = _game.flow
	_game.ctx.calm = true
	var posture_events: Array = []
	var weak_points: Array = []
	var brindle_plate_names: Array = []
	_game.events.posture_changed.connect(func(enemy: Node3D, _p: float, staggered: bool):
		posture_events.append([enemy, staggered]))
	_game.events.weak_point_opened.connect(func(point: String, _at: Vector3, _s: float): weak_points.append(point))
	_game.events.boss_arena_entered.connect(func():
		var plate = _game.hud.boss_plate
		if plate != null and plate.active() and _game.ctx.boss == _game.boss:
			brindle_plate_names.append(plate.drawn_words()))
	flow.press_start()
	flow.choose_class(0)
	# Through stage 1 and Brindle to world two's stub arena.
	var last_stage := -1
	while _ticks < TICK_LIMIT:
		_ticks += 1
		var module = flow._boss_module() if flow.state_name() == "boss" else null
		if module != null and module != _game.boss:
			break
		if module == _game.boss:
			module._defeat("ram", _game.ctx.player.ball_position())
		elif flow.state_name() in ["stage", "beacon", "gates", "launch"] and _game.run.stage != last_stage:
			last_stage = _game.run.stage
			flow._finish_stage()
		await physics_frame
	var stub = flow._boss_module()
	_t.check("reached world two's stub arena", _game.run.stage == 2 and stub != null and stub != _game.boss and stub.active(),
		"stage %d, state %s" % [_game.run.stage, flow.state_name()])
	if stub == null or not stub.active():
		_finish(true)
		return
	_t.eq("Brindle's arena in world one seated his own plate", brindle_plate_names, [["Admiral", "Brindle"]])
	posture_events.clear()
	await physics_frame
	await physics_frame
	var warden = stub.warden
	var plate = _game.hud.boss_plate
	_t.check("the plate is seated on the stub's Warden with the job of the floor and four pips",
		plate != null and plate.active() and plate.drawn_words().size() > 0 and plate.plate_name() == stub.objective_text()
		and plate.pips().size() == 4 and _filled(plate) == 4 and plate.bar_fraction() == 0.0,
		"plate %s, name %s, %d pips" % [plate != null, plate.plate_name() if plate != null else "", plate.pips().size() if plate != null else -1])
	if plate == null:
		_finish(true)
		return
	_t.check("no stagger ring stands round a boss that has none", warden.get_node_or_null("WardenRing") == null)
	_t.check("blows on its body neither fill a bar nor open a weak point", _body_spam(warden, plate) and weak_points.is_empty(), str(weak_points))
	for k in [2, 3, 4]:
		stub.jump_to_phase(k)
		await physics_frame
		await physics_frame
		_t.eq("the plate loses a pip with floor %d" % (k - 1), _filled(plate), 5 - k)

	# Nothing is filed under a stage's Warden row.
	var posture_rows := 0
	var stages: Dictionary = _game.run_log.get("_stages")
	for key in stages:
		if stages[key].has("posture"):
			posture_rows += 1
	_t.eq("the run log files no stage Warden row for the stub", posture_rows, 0)
	_finish()
