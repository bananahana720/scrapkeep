# smoke: fixed-fps=60 timeout=600s (all ways between the parks, one after the other)
extends SceneTree

# From one park to the next, on every way between them:
#   - once the gate is taken no machine starts a blow and no mark of one lies on the ground, however late it is taken;
#   - where a boss stands in between, blows are allowed again in its arena and the win leaves none of its marks;
#   - an upgrade that waits opens in the next park, to a player who steers, only after the ball has rolled on its ground
#     for a moment. A turn of the craft that waits after a boss is taken where it opens.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const FROM := [1, 2, 3, 4, 5]
const STRIKES_S := 25.0
const TAKES_S := 6.0
const LEAVES_S := 4.0
const BEFORE_M := 26.0
const OPENS_S := 45.0
const LOW_M := 2.6
const DOWN_S := 0.5
const FIGHTS_S := 4.0
const LANDS_S := 12.0
const WIN_S := 90.0

var _t := T.new("park_crossing_test")
var _game


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	for i in 2:
		await process_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(100000.0)
	_game.workshop().armed = true
	for stage: int in FROM:
		await _crosses(stage)
	quit(_t.verdict())


func _crosses(stage: int) -> void:
	var way := "park %d to %d" % [stage, stage + 1]
	_game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _until(20.0, func() -> bool: return _game.run.stage == stage and _game.ctx.terrain.is_ready(stage))
	await _choose()
	var slots: Array = _game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var facing: Vector3 = slot["facing"]
	var at: Vector3 = _game.ctx.terrain.drop_point(slot["at"].x - facing.x * BEFORE_M, slot["at"].y - facing.z * BEFORE_M, 1.05)
	_game.player.reset_to(at, Vector3.ZERO)
	_game.camera.snap(facing)
	_game.flow.unseal()
	await _until(12.0, func() -> bool: return _game.build.gates.is_open() and _game.build.gates.visible)
	# The player took longer than the peace after the win.
	AttackBudget.reset_tree(self)
	var struck := false
	for kind: String in ["chaser", "lobber"]:
		if not struck:
			_game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x - facing.x * 9.0, at.z - facing.z * 9.0, 1.5))
			struck = await _until(STRIKES_S, func() -> bool: return _marks() > 0)
	_t.check(way + ": a machine strikes before the gate is taken", struck)
	await _until(TAKES_S, func() -> bool:
		_game.build.gates.take(0)
		return _game.flow.state_name() == "launch")
	_t.eq(way + ": the gate is taken", _game.flow.state_name(), "launch")
	await _pass(0.1)
	var marks := 0
	for i in _ticks(LEAVES_S):
		await physics_frame
		marks = maxi(marks, _marks())
	_t.eq(way + ": then nothing marks the ground", marks, 0)
	await _choose()
	_game.events.stage_entered.connect(func(_index: int, _retry: bool) -> void: _game.player.tree.open_checkpoint(), CONNECT_ONE_SHOT)
	if _game.ctx.stages.is_world_last(stage):
		if not await _beats_boss(way, stage):
			return
	else:
		_game.flow.enter_stage(stage + 1, _game.ctx.terrain.entry_heading(stage + 1) * 16.0, false)
	var pick = _game.workshop().pick
	var down := 0.0
	var opened := -1.0
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	for i in _ticks(OPENS_S):
		if pick.is_open():
			opened = float(i) / Engine.physics_ticks_per_second
			break
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var low: bool = _game.player.state.grounded and ball.y - _game.ctx.terrain.height(ball.x, ball.z) <= LOW_M
		down = down + 1.0 / Engine.physics_ticks_per_second if low else 0.0
	_game.player.source.hold = {}
	if not _game.player.tree.pending() or opened < 0.0 and _game.world.turn_park():
		_t.skip(way + ": the upgrade", "none is due here")
		return
	_t.check(way + ": the upgrade opens", opened >= 0.0, "after %.1f s" % opened)
	_t.check(way + ": and only after the ball rolled on the ground", down >= DOWN_S, "%.2f s" % down)
	await _choose()


# The boss of the first world is caught for good. The others' win is announced for them.
func _beats_boss(way: String, stage: int) -> bool:
	_game.flow.enter_boss(Vector3(16.0, 0.0, 0.0))
	await _pass(0.1)
	var boss = _game.ctx.boss
	_t.check(way + ": blows are allowed in the boss's arena", not AttackBudget.at_peace())
	await _pass(FIGHTS_S)
	boss.jump_to_phase(4)
	if "scooter" in boss:
		_t.check(way + ": the scooter lands", await _until(LANDS_S, func() -> bool: return boss.scooter_landed()))
		var at: Vector3 = boss.scooter.global_position
		_game.player.reset_to(at, Vector3.FORWARD * 50.0)
		_game.player.body().global_position = at
		_game.player.touch_body(boss.scooter, Vector3.BACK)
		boss.brindle_cobalt_offers = []
	else:
		await _pass(FIGHTS_S)
		_game.events.boss_defeated.emit()
	if not _t.eq(way + ": the boss is beaten", _game.flow.state_name(), "victory"):
		return false
	await _pass(0.1)
	var left := 0
	for i in _ticks(LEAVES_S):
		left = maxi(left, _marks() + (boss.active_hazards().size() if "scooter" in boss else 0))
		await physics_frame
	_t.eq(way + ": the win leaves no mark on the ground", left, 0)
	_game.flow.end_play_out(true)
	return _t.check(way + ": the run goes on", await _until(WIN_S, func() -> bool:
		if _game.workshop().pick.is_open():
			_game.workshop().choose(0)
		return _game.run.stage == stage + 1), _game.flow.state_name())


func _choose() -> void:
	for i in 6:
		if _game.workshop().pick.is_open():
			_game.workshop().choose(0)
		await physics_frame


# Every danger mark there is, whoever drew it, and every shot in the air.
func _marks() -> int:
	return get_nodes_in_group(Threat.GROUP).filter(func(mark: Node) -> bool: return mark.is_visible_in_tree()).size() \
		+ get_nodes_in_group("enemy_shot").size()


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame


func _until(seconds: float, met: Callable) -> bool:
	for i in _ticks(seconds):
		await physics_frame
		if met.call():
			return true
	return false
