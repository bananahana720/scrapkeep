# smoke: timeout=240s
extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# What the roaming rogue has lost stays lost after Continue: its health, its phase and its pieces. That holds for one the
# game was closed on in the middle of the fight, for one that had gone home, and when Continue comes twice before it is
# met again. A retry is a new try: it is whole.

# Park -> the share of its health it loses. The crane leaves by itself at half; the skip has its second phase there.
const LOST := {1: 0.3, 4: 0.55}
const BESIDE_M := 22.0

var _t := T.new("run_continue_rogue_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_rogue_test")
	_run.call_deferred()


func _run() -> void:
	for stage: int in LOST:
		await _park(stage)
	quit(_t.verdict())


func _park(stage: int) -> void:
	await _c.start(stage)
	_c.game.ctx.calm = true
	var rogue: Node3D = await _met()
	var says := "park %d: " % stage
	if not _t.check(says + "the rogue is met", rogue != null):
		return
	if rogue.has_method("begin_act"):
		rogue.begin_act(rogue.Act.OPEN)
		rogue.tear_off(Vector3.UP)
	var whole := _left(rogue)
	rogue.take_damage(rogue.max_hp * LOST[stage])
	var had := _left(rogue)
	_t.check(says + "it has lost something", had.health < 0.75 and (had.phase == 2 or had.has("pieces")), str(had))
	_c.game.flow.keep_now()
	await _continues(says + "closed in the fight, ")
	_t.eq(says + "closed in the fight, it is as hurt as it was", _left(await _met()), had)

	rogue = _c.game.world.rogue
	_c.game.player.reset_to(_c.game.ctx.terrain.spawn_point(stage) + Vector3.UP * 2.0)
	rogue.go_home()
	rogue.gone()
	await _c.ticks(2)
	_c.game.flow.keep_now()
	for time in ["once", "twice"]:
		await _continues(says + "gone home, %s, " % time)
		_c.game.flow.keep_now()
	_t.eq(says + "gone home, it is as hurt as it was", _left(await _met()), had)

	_c.game.flow.retry_stage()
	await _c.built()
	_c.game.ctx.calm = true
	var fresh := _left(await _met())
	_t.check(says + "a retry meets a whole one", fresh.health == 1.0 and fresh.phase == 1 and fresh.get("pieces", 0) >= whole.get("pieces", 0), str(fresh))
	_c.close()


func _continues(says: String) -> void:
	_t.check(says + "Continue goes on", await _c.again())
	await _c.built()
	_c.game.ctx.calm = true


func _left(rogue: Node3D) -> Dictionary:
	if rogue == null:
		return {}
	var out := {"health": snappedf(rogue.hp / rogue.max_hp, 0.001), "phase": rogue.phase}
	if rogue.has_method("pieces_left"):
		out["pieces"] = rogue.pieces_left()
	return out


# The rogue of the park, woken by the world itself at its own place.
func _met() -> Node3D:
	var plan: Dictionary = _c.game.world.rogue_plan
	if plan.is_empty():
		return null
	_c.game.player.reset_to(_c.game.ctx.terrain.drop_point(plan.at.x + BESIDE_M, plan.at.y, Tuning.RADIUS + 0.05))
	_c.game.ctx.calm = false
	for i in 60:
		await _c.ticks(1)
		if is_instance_valid(_c.game.world.rogue):
			break
	_c.game.ctx.calm = true
	return _c.game.world.rogue
