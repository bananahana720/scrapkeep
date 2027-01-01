# smoke: fixed-fps=90
extends SceneTree
@warning_ignore_start("unsafe_method_access")

# guards: src/combat/enemy.gd _round_block _setup_common _move_body
# guards: src/combat/chaser.gd _round_block _stand_apart
# A chaser whose straight way to a ball at rest ends square against something solid goes round it. Before this guard
# it pushed against the block for as long as the ball lay there, just out of its own reach, and never attacked.

const Context := preload("res://src/core/context.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const FROM := 15.0
const RING_M := 6.0
const BLOCK_AT := 11.5
const WAIT_S := 14.0
const BEHIND_S := 20.0

# So far outside the edge of the way out it still walks away from it.
const EDGE_RAD := 0.1

const RATES := [60, 90, 120]

var _t := T.new("walker_round_block_test")
var _game: Game
var _ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


# Seconds until a chaser on the far side of a block this wide winds up, or -1.
func _attacks_after(block_m: float, way: Vector3) -> float:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	await _frames(Engine.physics_ticks_per_second)
	var block := _block(_ball + way * BLOCK_AT, way, block_m) if block_m > 0.0 else null
	return await _winds_up_after(_ball + way * FROM, block)


# Seconds until a chaser winds up that stands this far from the ball, just beside the way out, with a wall on the side it
# drifts to, or -1. Out there it cannot attack yet, so standing still would be for good.
func _attacks_from_the_edge(far: float, side: float) -> float:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	await _frames(Engine.physics_ticks_per_second * 2)
	LandingBook.lead_out(Vector3.LEFT)
	var yaw := LandingBook.exit_yaw() + side * (LandingBook.exit_half() + EDGE_RAD)
	var out := Vector3(sin(yaw), 0.0, cos(yaw))
	var along := Vector3(out.z, 0.0, -out.x) * side
	var from := _ball + out * far
	return await _winds_up_after(from, _block(from + along * 1.6, along, 4.0))


# Two that wait and drift the same way meet a wall one behind the other. For how many of the last ticks they stand in one place.
func _in_one_place(side: float) -> int:
	var ctx: Context = _game.ctx
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	await _frames(Engine.physics_ticks_per_second * 2)
	LandingBook.lead_out(Vector3.LEFT)
	var yaw := LandingBook.exit_yaw() + side * PI * 0.5
	var out := Vector3(sin(yaw), 0.0, cos(yaw))
	var along := Vector3(out.z, 0.0, -out.x) * side
	var from := _ball + out * RING_M
	var block := _block(from + along * 1.6, along, 8.0)
	var pair: Array[Chaser] = []
	for i in 3:
		var at := from - along * 0.4 * i
		var unit: Chaser = ctx.spawner.spawn_enemy("chaser", ctx.terrain.drop_point(at.x, at.z, 1.8))
		# Every second one turns the other way: that one goes.
		if i == 1:
			unit.free()
			continue
		unit.hp = 1000000.0
		pair.append(unit)
	var close := 0
	var ticks := 3 * Engine.physics_ticks_per_second
	for tick in ticks:
		# Nobody's turn comes, so they only wait.
		AttackBudget.make_peace(1.0)
		await _frames(1)
		close += int(tick > ticks / 2.0 and pair[0].global_position.distance_to(pair[1].global_position) < 1.0)
	for unit in pair:
		unit.free()
	block.free()
	AttackBudget.end_peace()
	return close


func _block(at: Vector3, way: Vector3, wide_m: float) -> StaticBody3D:
	var ctx: Context = _game.ctx
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(wide_m, 30.0, 1.0)
	shape.shape = box
	block.add_child(shape)
	root.add_child(block)
	block.global_transform = Transform3D(Basis.looking_at(way), Vector3(at.x, ctx.terrain.height(at.x, at.z), at.z))
	return block


# How often a chaser that stands behind a wall of 5 m, with the ball beyond it, hits the ball in this time.
func _blows_from_behind(angle: float) -> int:
	var ctx: Context = _game.ctx
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	await _frames(Engine.physics_ticks_per_second * 2)
	LandingBook.lead_out(Vector3.LEFT)
	var yaw := LandingBook.exit_yaw() + angle
	var out := Vector3(sin(yaw), 0.0, cos(yaw))
	var from := _ball + out * RING_M
	var block := _block(_ball + out * 3.6, out, 5.0)
	var unit: Chaser = ctx.spawner.spawn_enemy("chaser", ctx.terrain.drop_point(from.x, from.z, 1.8))
	unit.hp = 1000000.0
	var blows := 0
	var hp: float = _game.run.hp
	for tick in int(BEHIND_S * Engine.physics_ticks_per_second):
		await _frames(1)
		blows += int(_game.run.hp < hp)
		hp = _game.run.hp
	unit.free()
	block.free()
	return blows


# Puts a chaser there and takes it and the block away again.
func _winds_up_after(from: Vector3, block: StaticBody3D) -> float:
	var ctx: Context = _game.ctx
	var unit = ctx.spawner.spawn_enemy("chaser", ctx.terrain.drop_point(from.x, from.z, 1.8))
	unit.hp = 1000000.0
	var after := -1.0
	for tick in int(WAIT_S * Engine.physics_ticks_per_second):
		await _frames(1)
		if unit.state_name() == "windup":
			after = float(tick) / Engine.physics_ticks_per_second
			break
	unit.free()
	if block != null:
		block.free()
	return after


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	var ctx: Context = _game.ctx
	var spawn: Vector3 = ctx.terrain.spawn_point(1)
	_ball = ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pass("%d Hz: " % hz)
	_game.free()
	quit(_t.verdict())


func _pass(rate: String) -> void:
	for way: Vector3 in [Vector3.LEFT, Vector3.BACK]:
		var open: float = await _attacks_after(0.0, way)
		_t.check(rate + "with nothing in its way it attacks, from %s" % way, open >= 0.0, "%.2f s" % open)
		for wide: float in [4.0, 10.0]:
			# Every second machine turns the other way round the ball.
			for turn in 2:
				var late: float = await _attacks_after(wide, way)
				_t.check(rate + "a block %.0f m wide from %s does not stop it, %d" % [wide, way, turn], late >= 0.0, "%.2f s" % late)
	for far: float in [8.0, 11.0]:
		for side: float in [-1.0, 1.0]:
			var late: float = await _attacks_from_the_edge(far, side)
			@warning_ignore("return_value_discarded")
			_t.check(rate + "a wall beside it, %.0f m off at the edge of the way out, does not hold it, %d" % [far, side], late >= 0.0, "%.2f s" % late)
	for side: float in [-1.0, 1.0]:
		var close: int = await _in_one_place(side)
		@warning_ignore("return_value_discarded")
		_t.check(rate + "two that wait by a wall do not stand in one place, %d" % side, close == 0, "%d ticks" % close)
	for angle: float in [-0.5, 0.5]:
		var blows: int = await _blows_from_behind(PI * angle)
		@warning_ignore("return_value_discarded")
		_t.check(rate + "a wall between it and the ball does not keep the ball safe, %.2f" % angle, blows > 0, "%d blows" % blows)
