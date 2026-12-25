# smoke: fixed-fps=90
extends SceneTree

# A machine may strike once the player has seen it come. A pack shares its looks, and before this guard the look of
# whichever member came first spoke for all: with that one behind the camera or behind a wall, a pack mate in plain
# view was never seen and stood beside the ball without one attack for as long as that lasted.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const SEEN_WITHIN_S := 3.0

const RATES := [60, 90, 120]

var _t := T.new("arrival_pack_sight_test")
var _game
var _ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


# A spot so far ahead of the camera, or behind it when negative.
func _ahead(metres: float) -> Vector3:
	var way: Vector3 = -_game.camera.yaw_basis().z
	way.y = 0.0
	way = way.normalized() * metres
	return _game.ctx.terrain.drop_point(_ball.x + way.x, _ball.z + way.z, 1.8)


# Two machines of one pack, the first of them where the player does not look. Seconds until the second is seen.
func _seen_after(first_at: float, second_at: float, pack: int) -> float:
	_game.ctx.calm = false
	var first = _game.combat.spawn_enemy("lobber", _ahead(first_at))
	var second = _game.combat.spawn_enemy("lobber", _ahead(second_at))
	for unit in [first, second]:
		unit.set_meta(AttackBudget.PACK_META, pack)
		unit.hp = 100000.0
	var out := -1.0
	for tick in int(SEEN_WITHIN_S * Engine.physics_ticks_per_second):
		# Both stay put, so the first never walks into view.
		first.global_position = _ahead(first_at)
		second.global_position = _ahead(second_at)
		await _frames(1)
		if String(second.get_meta("arrival_state", "")) == "live":
			out = float(tick) / Engine.physics_ticks_per_second
			break
	print("first %.0f m, second %.0f m: first %s, second %s after %.2f s" % [first_at, second_at,
		first.get_meta("arrival_state", ""), second.get_meta("arrival_state", ""), out])
	first.free()
	second.free()
	_game.ctx.calm = true
	return out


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
	var beacon: Vector3 = _game.flow.beacon.global_position
	_ball = _game.ctx.terrain.drop_point(beacon.x, beacon.z - 125.0, 1.05)
	await _frames(120)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pass("%d Hz: " % hz)
	_game.free()
	quit(_t.verdict())


func _pass(rate: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var both: float = await _seen_after(14.0, 10.0, 7001 + Engine.physics_ticks_per_second * 10)
	_t.check(rate + "a pack in full view is seen", both >= 0.0, "%.2f s" % both)
	var split: float = await _seen_after(-30.0, 10.0, 7002 + Engine.physics_ticks_per_second * 10)
	_t.check(rate + "so is the one in view when its pack mate is behind the camera", split >= 0.0, "%.2f s" % split)
