# smoke: fixed-fps=90
extends SceneTree
# guards: src/combat/enemy.gd _round_block _setup_common _move_body

# A chaser whose straight way to a ball at rest ends square against something solid goes round it. Before this guard
# it pushed against the block for as long as the ball lay there, just out of its own reach, and never attacked.

const Context := preload("res://src/core/context.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const FROM := 15.0
const BLOCK_AT := 11.5
const WAIT_S := 14.0

# So far outside the edge of the way out it still walks away from it.
const EDGE_RAD := 0.1

const RATES := [60, 90, 120]

var _t := T.new("walker_round_block_test")
var _game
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
	var ctx: Context = _game.ctx
	var terrain := ctx.terrain
	var block: StaticBody3D = null
	if block_m > 0.0:
		block = StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(block_m, 30.0, 1.0)
		shape.shape = box
		block.add_child(shape)
		root.add_child(block)
		var at := _ball + way * BLOCK_AT
		@warning_ignore("unsafe_method_access")
		block.global_transform = Transform3D(Basis.looking_at(way), Vector3(at.x, terrain.height(at.x, at.z), at.z))
	var from := _ball + way * FROM
	@warning_ignore("unsafe_method_access")
	var unit = _game.combat.spawn_enemy("chaser", terrain.drop_point(from.x, from.z, 1.8))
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
	var terrain = _game.ctx.terrain
	var from := _ball + out * far
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4.0, 30.0, 1.0)
	wall.add_child(shape)
	root.add_child(wall)
	var at := from + along * 1.6
	wall.global_transform = Transform3D(Basis.looking_at(along), Vector3(at.x, terrain.height(at.x, at.z), at.z))
	var unit = _game.combat.spawn_enemy("chaser", terrain.drop_point(from.x, from.z, 1.8))
	unit.hp = 1000000.0
	var after := -1.0
	for tick in int(WAIT_S * Engine.physics_ticks_per_second):
		await _frames(1)
		if unit.state_name() == "windup":
			after = float(tick) / Engine.physics_ticks_per_second
			break
	unit.free()
	wall.free()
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
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	_ball = _game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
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
			_t.check(rate + "a wall beside it, %.0f m off at the edge of the way out, does not hold it, %d" % [far, side], late >= 0.0, "%.2f s" % late)
