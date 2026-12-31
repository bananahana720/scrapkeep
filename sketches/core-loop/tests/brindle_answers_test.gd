extends SceneTree
# The small answers of the fight: a wheel just missed strikes a spark, a ram on the shut hull lands
# like iron, metal that looks dead is dead, the lens stays out of his hull and the wedge that points
# at a hit never covers a panel the player is reading. The order to lure him leads nobody into the fire.
# PLANT --plant-silent-wheel -> [90 Hz a wheel just missed answers once]
# PLANT --plant-soft-hull -> [a ram on the shut hull is answered]
# PLANT --plant-black-burn -> [90 Hz the bank burns only while it glows]
# PLANT --plant-inside -> [the lens stays out of his hull]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Poured := preload("res://tests/support/poured.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Arena := preload("res://src/boss/arena.gd")
const Boss := preload("res://src/boss/boss.gd")
const Objectives := preload("res://src/core/objectives.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")
const View := preload("res://src/boss/brindle_view.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_answers_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	await physics_frame
	_hull()
	_lens()
	_order()
	for hz in [60, 90, 120]:
		_wheel(hz)
		_crust(hz)
	_game.free()
	quit(_t.verdict())


# The order to lure him from the wall must not stand while the wall is about to burn, or burns.
func _order() -> void:
	var boss: Boss = _boss
	boss.jump_to_phase(3)
	var said: Array[String] = [_said(boss)]
	var mark := BankFlood.new()
	mark.ground = boss.arena.ground
	var arena: Arena = boss.arena
	Works.heat_bank(mark, arena, arena.point_at(0.7, 50.0, 1.05), Vector3.ZERO)
	arena.add_child(mark)
	boss.hazards.append(mark)
	var step := 1.0 / Engine.physics_ticks_per_second
	for seconds: float in [0.1, mark.warn_seconds, mark.live_seconds]:
		for i in ceili(seconds / step):
			mark.step(step)
		said.append(_said(boss))
	var _silent := _t.check("without a fire he leaves a warden's order alone", not boss.plate_reading().has("job"))
	var want: Array[String] = ["bait_charge", "leave_wall", "leave_wall", "bait_charge"]
	var _held := _t.eq("the order leads off the wall from the warning until the fire is out", said, want)
	mark.free()
	var _freed := _t.eq("a fire that is gone from the scene gives no order", _said(boss), "bait_charge")
	boss.hazards.clear()


func _said(boss: Boss) -> String:
	return Objectives.choose({"state": "boss"}.merged(boss.plate_reading(), true))


func _wheel(hz: int) -> void:
	var told := []
	for miss in [0.0, 8.0, 12.0]:
		_boss.works.enter(2)
		_boss.works.brushes = 0
		var vent: Node3D = _boss.works.vents[0]
		var out: Vector3 = (vent.global_position - _boss.arena.global_position).slide(Vector3.UP).normalized()
		var way := out.cross(Vector3.UP)
		var speed := 14.0
		for i in roundi(3.0 * hz):
			var at: Vector3 = vent.global_position - out * miss + way * (speed * i / hz - 21.0)
			if hz == 90 and T.plant_active("--plant-silent-wheel") and miss == 8.0:
				at -= out * 6.0
			_boss.works.open_vent(at, way * speed)
		told.append(_boss.works.brushes)
	_t.check("%d Hz a wheel just missed answers once" % hz, told == [0, 1, 0], "hit, miss by 8 m, by 12 m: %s" % [told])


func _hull() -> void:
	_boss.works.rebuffs = 0
	Harness.put_ball(_game, _boss.ship.to_global(Vector3(0.0, 1.0, -9.0)))
	if not T.plant_active("--plant-soft-hull"):
		_boss.on_struck(_boss.ship.hull, "ram", "", {"gain": 0.0})
		_boss.on_struck(_boss.ship.hull, "ram", "", {"gain": 0.0})
	_t.eq("a ram on the shut hull is answered", _boss.works.rebuffs, 1)


func _crust(hz: int) -> void:
	_boss.jump_to_phase(3)
	var mark = BankFlood.new()
	mark.ground = _boss.arena.ground
	var ball: Vector3 = _boss.arena.point_at(0.7, 50.0, 1.05)
	Works.heat_bank(mark, _boss.arena, ball, Vector3.ZERO)
	_boss.arena.add_child(mark)
	var wrong := 0
	var burnt := 0
	for i in roundi(9.0 * hz):
		mark.step(1.0 / hz)
		var burns: bool = mark.is_live() and mark.contains(ball)
		# Glowing slag under the ball: the pour takes a moment to run down to it.
		var glows: bool = mark.heat() > 0.0 and Poured.over(mark, ball)
		if hz == 90 and T.plant_active("--plant-black-burn") and mark.age > mark.warn_seconds + Works.BANK_LIVE * 0.6:
			glows = false
		burnt += int(burns)
		wrong += int(burns != glows)
	_t.check("%d Hz the bank burns only while it glows" % hz, burnt > Works.BANK_LIVE * 0.6 * hz and wrong == 0, "%d steps hot, %d wrong" % [burnt, wrong])
	mark.free()


func _lens() -> void:
	var view = _boss.works.get_node("Sightline")
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var ship: Node3D = _boss.ship
	var inside := 0
	var views := 0
	for side in range(0, 360, 20):
		for gap in [7.0, 10.0, 14.0]:
			var ball: Vector3 = ship.to_global(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(side)) * gap)
			ball.y = _boss.arena.ground(ball) + 1.05
			for turn in range(0, 360, 20):
				lens.global_basis = Basis.from_euler(Vector3(-0.2, deg_to_rad(turn), 0.0))
				lens.global_position = ball + lens.global_basis.z * 8.5
				if not T.plant_active("--plant-inside"):
					view.clear_view(lens, ball)
				views += 1
				inside += int(View.CHASSIS.grow(-0.05).has_point(ship.global_transform.orthonormalized().affine_inverse() * lens.global_position))
	_t.check("the lens stays out of his hull", inside == 0, "%d of %d views inside" % [inside, views])
	lens.free()
