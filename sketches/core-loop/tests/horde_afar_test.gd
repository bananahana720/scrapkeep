# smoke: fixed-fps=90
extends SceneTree

# Rule: a machine with a badge or a signal is always drawn in full. Far from the ball it still steps like the crowd out
# there, and near the ball it is itself again.

const Enemy := preload("res://src/combat/enemy.gd")
const Game := preload("res://src/game.gd")
const HordeSoA := preload("res://src/combat/horde_soa.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("horde_afar_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	for tick in 10:
		await physics_frame
	for few in [true, false]:
		await _case(few)
	_game.free()
	await process_frame
	quit(_t.verdict())


func _clear() -> void:
	for e in get_nodes_in_group("enemy"):
		_game.combat.spatial_hash.remove(e)
		e.free()
	await physics_frame


func _case(few: bool) -> void:
	await _clear()
	var here: Vector3 = _game.player.shown_position()
	var name := "small crowd" if few else "big crowd"
	var leader := _game.combat.spawn_enemy("dispatcher", here + Vector3.FORWARD * 100.0) as Enemy
	var boss := _game.combat.spawn_enemy("miniboss", here + Vector3.FORWARD * 110.0) as Enemy
	for i in 10 if few else 28:
		_game.combat.spawn_enemy("chaser", here + Vector3.FORWARD.rotated(Vector3.UP, 0.2 * i) * 30.0)
	for tick in 30:
		await physics_frame
	_t.check("%s: a leader far off takes no full step" % name, leader.is_afar() and not leader.is_physics_processing(), str(leader.lod_tier))
	_t.check("%s: it is still drawn in full" % name, not leader.is_proxy_rendered() and leader.is_shadow_caster_kind())
	_t.check("%s: a shot can still hit it" % name, leader.lod_tier != Enemy.LodTier.FAR)
	_t.check("%s: a boss far off keeps every step" % name, boss.is_physics_processing() and not boss.is_afar())
	leader.global_position = here + Vector3.FORWARD * (HordeSoA.AFAR_M + HordeSoA.AFAR_BACK_M) * 0.5
	for tick in 20:
		await physics_frame
	_t.check("%s: between the two distances it stays as it was" % name, leader.is_afar())
	leader.global_position = here + Vector3.FORWARD * (HordeSoA.AFAR_BACK_M - 15.0) + Vector3.UP
	for tick in 20:
		await physics_frame
	_t.check("%s: near the ball it is itself again" % name, not leader.is_afar() and leader.is_physics_processing() and leader.lod_tier == Enemy.LodTier.NEAR)
