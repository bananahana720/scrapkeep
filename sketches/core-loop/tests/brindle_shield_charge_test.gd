extends SceneTree
# guards: src/boss/boss.gd _charge_hit _let_ball_through
# A shielded ball in the lane of Brindle's charge. The blow does not count, and his hull goes over the ball
# without taking it along: it used to push the ball through the rim wall and out of the bowl.
# PLANT --plant-solid-hull -> [the ball stays in the bowl], [his hull does not carry the ball]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Consumables := preload("res://src/build/consumables.gd")
const T := preload("res://tests/support/t.gd")

const OUT := 34.0
const BEARINGS := [1.3, 2.2, 3.6]
const LIMIT := 12.0

var _t := T.new("brindle_shield_charge_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for bearing: float in BEARINGS:
			await _lie_in_the_lane(hz, bearing)
	quit(_t.verdict())


func _lie_in_the_lane(hz: int, bearing: float) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.start_run(game)
	Harness.enter(game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	var boss = game.boss
	game.ctx.calm = false
	boss.jump_to_phase(3)
	var tag := "%d Hz, bearing %.1f: " % [hz, bearing]
	Harness.put_ball(game, Harness.ground_spot(boss, bearing, OUT))
	var hull: PhysicsBody3D = boss.ship.hull
	if "--plant-solid-hull" in OS.get_cmdline_user_args():
		physics_frame.connect(func() -> void:
			if is_instance_valid(hull) and is_instance_valid(game):
				hull.remove_collision_exception_with(game.player.body()))
	var left := LIMIT
	var stood: Vector3 = boss.ship.global_position
	while left > 0.0:
		await physics_frame
		left -= 1.0 / hz
		if boss.ship.global_position.distance_to(stood) * hz > Rules.CHARGE_SPEED * 0.8:
			break
		stood = boss.ship.global_position
	_t.check(tag + "he charges", left > 0.0)
	var shield: float = Consumables.row_of(Consumables.MOSS_PATCH)["grace_s"]
	game.run.grant_consumable_grace(shield)
	var under := 0
	var fastest := 0.0
	var farthest := 0.0
	for tick in roundi((shield + 1.0) * hz):
		await physics_frame
		if game.run.shielded():
			var at: Vector3 = hull.to_local(game.player.shown_position()).abs()
			under += int(at.x < Requisition.HULL.x * 0.5 and at.z < Requisition.HULL.z * 0.5)
			fastest = maxf(fastest, game.player.planar_velocity().length())
			farthest = maxf(farthest, boss.arena.radius_of(game.player.shown_position()))
	_t.check(tag + "his hull goes over the ball", under > 0)
	_t.check(tag + "the ball stays in the bowl", farthest < boss.arena.BANK_R - 1.0, "%.1f m out" % farthest)
	_t.check(tag + "his hull does not carry the ball", fastest < 5.0, "%.1f m/s" % fastest)
	for tick in 3 * hz:
		if hull.get_collision_exceptions().is_empty():
			break
		await physics_frame
	_t.check(tag + "his hull is solid again afterwards", hull.get_collision_exceptions().is_empty())
	game.free()
	await physics_frame
