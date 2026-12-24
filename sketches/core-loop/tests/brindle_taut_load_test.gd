extends SceneTree
# A hooked load that is held taut tears off by itself after a short strain and flies home into the furnace, whether
# the player holds on or lets go. Letting go early still throws it. The ball rolls on as it was.
# PLANT --plant-firm-load -> [90 Hz a load held on a taut rope tears off by itself]
# PLANT --plant-late-sign -> [90 Hz it shows the strain from the first pull until it goes]
# PLANT --plant-tugged-ball -> [90 Hz the ball rolls on as it was]
# PLANT --plant-dead-hand -> [90 Hz letting go early still throws it]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Load := preload("res://src/boss/crane_load.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_taut_load_test")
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
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	_boss = _game.boss
	_game.ctx.calm = true
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _held(hz)
		await _let_go_early(hz)
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == 90 and T.plant_active(flag)


# A load on the crane, the ball on the floor before it, and the player's hook in it.
func _hook(hz: int) -> Node3D:
	_game.player.source.hold = {}
	_game.player.release_grapple()
	_boss.jump_to_phase(1)
	var cargo: Node3D = _boss.works.loads[0]
	cargo.lift(_boss.arena.point_at(_boss.arena.angle_of(_boss.ship.global_position), 30.0, 2.0), 20)
	for i in hz:
		_boss.advance(1.0 / hz)
	var out: Vector3 = (cargo.global_position - _boss.ship.global_position).slide(Vector3.UP).normalized()
	var at: Vector3 = cargo.global_position + out * 9.0
	at.y = _boss.arena.ground(at) + 1.02
	Harness.put_ball(_game, at, out * 6.0)
	await physics_frame
	_game.player.source.hold = {"harpoon_held": true}
	_game.player.grapple_to(cargo.global_position, Vector3.ZERO, cargo)
	return cargo


func _held(hz: int) -> void:
	var cargo := await _hook(hz)
	var creaks := []
	var hear := func(_at, share): creaks.append(snappedf(share, 0.01))
	cargo.strained.connect(hear)
	_t.check("%d Hz (premise) the hook holds the load" % hz, _game.player.kit.hooked and _game.player.kit.anchor_body == cargo)
	var torn := -1.0
	var jerk := 0.0
	var was: Vector3 = _game.player.planar_velocity()
	var hits: int = _boss.works.hits
	for i in 10 * hz:
		if _planted(hz, "--plant-firm-load"):
			cargo.global_position = _game.player.ball_position() + Vector3.UP * 4.0
		await physics_frame
		_game.run.heal(1000.0)
		var now: Vector3 = _game.player.planar_velocity()
		if cargo.airborne():
			torn = float(i + 1) / hz
			await physics_frame
			await physics_frame
			jerk = _game.player.planar_velocity().distance_to(now)
			break
		was = now
	if _planted(hz, "--plant-firm-load"):
		torn = -1.0
	_t.check("%d Hz a load held on a taut rope tears off by itself" % hz, torn >= Load.STRAIN * 0.9 and torn <= Load.STRAIN + 1.0,
		"after %.2f s" % torn)
	if _planted(hz, "--plant-late-sign"):
		creaks[0] += 0.3
	_t.check("%d Hz it shows the strain from the first pull until it goes" % hz,
		creaks.size() >= Load.CREAKS and creaks[0] <= 0.05 and creaks[-1] >= 0.75, str(creaks))
	if _planted(hz, "--plant-tugged-ball"):
		jerk += 5.0
	_t.check("%d Hz the ball rolls on as it was" % hz, torn > 0.0 and jerk < 1.5 and not _game.player.kit.hooked,
		"%.2f m/s apart two ticks later" % jerk)
	for i in 2 * hz:
		await physics_frame
		if _boss.works.hits > hits:
			break
	_t.check("%d Hz it flies into the furnace and counts once" % hz, _boss.works.hits == hits + 1, "%d" % (_boss.works.hits - hits))
	cargo.strained.disconnect(hear)


func _let_go_early(hz: int) -> void:
	var cargo := await _hook(hz)
	for i in roundi(0.4 * hz):
		await physics_frame
	var held: bool = not cargo.airborne()
	_game.player.source.hold = {}
	_game.player.source.press = {"harpoon_released": not _planted(hz, "--plant-dead-hand")}
	var flown := -1.0
	for i in roundi(0.3 * hz):
		await physics_frame
		if cargo.airborne():
			flown = float(i + 1) / hz
			break
	_t.check("%d Hz letting go early still throws it" % hz, held and flown > 0.0, "held %s, in the air %.2f s later" % [held, flown])
