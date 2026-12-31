extends SceneTree
# slow: he crashes and backs out from three sides, 10 s of play each
# guards: src/boss/boss.gd _keep_dry
# guards: src/boss/bank_flood.gd widen
# He backs out of the wall while he is still open, and burning slag never comes near him on the way.
# Here all the ground burns, so that no line he takes is dry by luck.
# PLANT --plant-dry-where-he-crashed -> [the ground stays dry round him while he backs out]
# PLANT --plant-all-dry -> [the rest of the ground still burns]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Run := preload("res://src/core/run_state.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Boss := preload("res://src/boss/boss.gd")
const Arena := preload("res://src/boss/arena.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")
const T := preload("res://tests/support/t.gd")
const HZ := 90
const BEARINGS := 3

var _t := T.new("brindle_backs_out_dry_test")
var _game: Game
var _boss: Boss
var _arena: Arena


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_arena = _boss.arena
	_boss.set_physics_process(false)
	await physics_frame
	var moved := 0.0
	var steps := 0
	var wet := 0
	var burns := 0
	for k in BEARINGS:
		var flood := _crash(TAU * k / BEARINGS + 0.05)
		if flood == null:
			continue
		var from: Vector3 = _boss.ship.global_position
		while _boss.stunned() and flood.is_live():
			_step(_arena.global_position + Vector3.UP * 40.0)
			if not _boss.stunned():
				break
			if T.plant_active("--plant-dry-where-he-crashed"):
				flood.part(from, Rules.OPEN_DRY_R)
			elif T.plant_active("--plant-all-dry"):
				flood.part(from, 1000.0)
			var at: Vector3 = _boss.ship.global_position
			moved = maxf(moved, (at - from).slide(Vector3.UP).length())
			steps += 1
			wet += 1 if _burns(flood, at, Rules.OPEN_DRY_R - 0.1) else 0
			burns += 1 if _burns(flood, _arena.global_position, _arena.FLOOR_R) else 0
	var _x := _t.check("he backs out while he is open", moved > 3.0, "%.1f m" % moved)
	_x = _t.check("the ground stays dry round him while he backs out", steps > 0 and wet == 0, "%d of %d steps wet" % [wet, steps])
	_x = _t.check("the rest of the ground still burns", steps > 0 and burns == steps, "%d of %d steps" % [burns, steps])
	_game.free()
	quit(_t.verdict())


# A run into the wall at this bearing, as the fight itself makes it, with the ground alight as he strikes.
func _crash(bearing: float) -> BankFlood:
	_boss.jump_to_phase(3)
	var spot: Vector3 = _arena.point_at(bearing, 53.0, 1.05)
	_game.player.intent.move = Vector2.ZERO
	var flood: BankFlood = null
	for i in 14 * HZ:
		_step(spot)
		if _boss.stunned():
			return flood
		if _boss.charging() and flood == null:
			_game.player.intent.move = Vector2.UP
			spot = _arena.global_position + Vector3.UP * 40.0
			flood = _alight()
	return null


func _step(ball: Vector3) -> void:
	Harness.put_ball(_game, ball)
	var run: Run = _game.run
	run.heal(1000.0)
	_boss.advance(1.0 / HZ)


func _alight() -> BankFlood:
	var mark := BankFlood.new()
	mark.ground = _arena.ground
	mark.commit_sector("slag_ring_bank", mark.Threat.Type.INSTANT, _arena.global_position, Vector2(0.0, _arena.BANK_R), 0.0, TAU, Rules.SLAG_REACH, 0.1, 30.0)
	_arena.add_child(mark)
	_boss.hazards.append(mark)
	mark.step(3.0)
	return mark


func _burns(flood: BankFlood, at: Vector3, radius: float) -> bool:
	for k in 24:
		var p: Vector3 = at + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 24.0) * radius
		p.y = _arena.ground(p) + 1.0
		if flood.contains(p):
			return true
	return false
