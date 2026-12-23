extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Augments := preload("res://src/movement/augments.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const T := preload("res://tests/support/t.gd")
# PLANT --plant-late-turn -> [90 Hz solid scooter has its driving direction]
# PLANT --plant-blind-hook -> [a load wins 2.0 degrees off the crosshair]
# PLANT --plant-shell-hook -> [the closed hull is no target 24.1 degrees from a load]
var _t := T.new("brindle_catch_test")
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
	_hook()
	_crash()
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		if hz != 60:
			_boss.enter_arena(Vector3.RIGHT * 18.0)
		await _landing(hz)
		_boss.exit_arena()
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _hook() -> void:
	var hull = _boss.ship.hull
	var handle = _boss.works.loads[0]
	var at: Vector3 = hull.global_position
	var from := at + Vector3.UP * 12.0
	var ball := from + Vector3.DOWN * 2.0
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	hull.set_tint("slate")
	var hit: Dictionary = hull.judge_hit("ram", 140.0, false, 1)
	hull.on_struck("ram", "", hit)
	_t.check("a hull bump neither banks posture nor asks for speed", _boss.posture() == 0.0 and hit.gain == 0.0 and hull.tint_state != "slate")
	handle.collision_layer = 0 if T.plant_active("--plant-blind-hook") else Augments.GRAPPLE_HANDLE_MASK
	var edge := Harpoon.HANDLE_CONE_DEG
	for angle in [2.0, 12.0, edge - 0.1]:
		handle.global_position = from + Vector3.DOWN.rotated(Vector3.FORWARD, deg_to_rad(angle)) * 8.0
		_game.player.kit.lock_body = hull
		var aim := Harpoon.target(_game.player.kit, _game.tuning, space, [hull], from, Vector3.DOWN, ball)
		_t.check("a load wins %.1f degrees off the crosshair" % angle, aim.get("body") == handle and aim.state == Augments.AIM_ASSIST)
	if T.plant_active("--plant-shell-hook"):
		hull.remove_meta(Augments.HANDLES)
	for angle in [edge + 0.1, 40.0]:
		handle.global_position = from + Vector3.DOWN.rotated(Vector3.FORWARD, deg_to_rad(angle)) * 8.0
		_game.player.kit.lock_body = hull
		var aim := Harpoon.target(_game.player.kit, _game.tuning, space, [hull], from, Vector3.DOWN, ball)
		_t.check("the closed hull is no target %.1f degrees from a load" % angle, aim.state == Augments.AIM_NONE, str(aim))
	_boss.works.enter(2)
	var open := Harpoon.target(_game.player.kit, _game.tuning, space, [hull], from, Vector3.DOWN, ball)
	_t.check("past the cranes the hull takes a line again", open.get("body") == hull, str(open))
	_boss.works.enter(1)
	handle.retire()


func _crash() -> void:
	_boss.jump_to_phase(3)
	var plates: Array = _boss.ship.get_node("FurnaceThroat").find_children("CrashPlate*", "MeshInstance3D", true, false)
	var target: Array = _boss.plate_targets()
	_t.check("a charge leaves a bearing on the hull", target.size() == 1 and target[0].at == _boss.ship.hull.global_position)
	_boss.works.score(3, _boss.ship.global_position)
	for tween in get_processed_tweens():
		tween.custom_step(1.6)
	_t.check("one shoe breaks free per crash", plates.size() == _boss.works.QUOTAS[3] and plates.filter(func(p): return p.visible).size() == plates.size() - 1)


func _landing(hz: int) -> void:
	var dt := 1.0 / hz
	var arena = _boss.arena
	Harness.put_ball(_game, arena.point_at(0.5, Rules.SCOOTER_RING, 1.1))
	_boss.jump_to_phase(4)
	var mark = _boss.eject_mark()
	var angle: float = arena.angle_of(mark.centre)
	for i in roundi(Rules.EJECT_FLIGHT * hz) - 4:
		_boss.advance(dt)
	var aft: Vector3 = arena.point_at(angle - 3.13 / Rules.SCOOTER_RING, Rules.SCOOTER_RING, 1.1)
	Harness.put_ball(_game, aft)
	var peak := 0.0
	var turn := 0.0
	for i in 10:
		var landed: bool = _boss.scooter_landed()
		var prior: Basis = _boss.scooter.global_basis
		_boss.advance(dt)
		if hz == 90 and T.plant_active("--plant-late-turn") and not landed and _boss.scooter_landed():
			_boss.scooter.move_to(_boss.scooter.global_position, Basis.IDENTITY)
		if landed:
			turn = maxf(turn, prior.z.angle_to(_boss.scooter.global_basis.z))
		await physics_frame
		peak = maxf(peak, _game.player.body().linear_velocity.length())
	_t.check("%d Hz solid scooter has its driving direction" % hz, _boss.scooter_landed() and turn < 0.02 and peak < 12.0,
		"peak %.2f m/s, largest solid turn %.2f degrees" % [peak, rad_to_deg(turn)])
