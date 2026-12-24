extends SceneTree
# A hooked load that is held taut tears off by itself after a short strain and flies home into the furnace, whether
# the player holds on or lets go. Letting go early still throws it. The ball rolls on as it was.
# The magnet over it, which the ball never covers, rattles exactly as long as the rope is taut. That is only
# drawn: the magnet, the hook and the load go their way without it.
# PLANT --plant-firm-load -> [90 Hz a load held on a taut rope tears off by itself]
# PLANT --plant-late-sign -> [90 Hz it shows the strain from the first pull until it goes]
# PLANT --plant-tugged-ball -> [90 Hz the ball rolls on as it was]
# PLANT --plant-dead-hand -> [90 Hz letting go early still throws it]
# PLANT --plant-still-magnet -> [90 Hz the magnet rattles from the first taut tick to the last]
# PLANT --plant-long-rattle -> [90 Hz it hangs still again as soon as the player lets go]
# PLANT --plant-moved-hook -> [90 Hz the rattle is only drawn]
# PLANT --plant-full-swing -> [90 Hz with reduced motion it swings half as far]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Load := preload("res://src/boss/crane_load.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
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
		await _rattle(hz)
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


# How far the magnet is drawn from where it is.
func _off() -> float:
	return _boss.ship.drawn_magnet(0).distance_to(_boss.ship.magnets[0].global_position)


func _rattle(hz: int) -> void:
	var cargo := await _hook(hz)
	var kit = _game.player.kit
	var slack := 0.0
	var least := INF
	var most := 0.0
	var ticks := 0
	var bent := 0.0
	var ways := [[], []]
	var half := -1.0
	for i in 3 * hz:
		var ball: Vector3 = _game.player.ball_position()
		await physics_frame
		_game.run.heal(1000.0)
		if cargo.airborne() or ticks >= roundi(0.6 * hz):
			break
		var off := _off()
		if ticks == 0 and off < 0.001 and not _planted(hz, "--plant-still-magnet"):
			continue
		ticks += 1
		slack = maxf(slack, kit.rope - ball.distance_to(cargo.global_position))
		if _planted(hz, "--plant-still-magnet"):
			off = 0.0
		least = minf(least, off)
		most = maxf(most, off)
		var full: float = cargo.magnet_shake().length()
		MotionPrefs.reduced_motion = not _planted(hz, "--plant-full-swing")
		half = cargo.magnet_shake().length() / maxf(full, 0.0001)
		MotionPrefs.reduced_motion = false
		var slip: Vector3 = cargo.magnet_shake() if _planted(hz, "--plant-moved-hook") else Vector3.ZERO
		for k in 2:
			var way: Array = ways[k]
			way.append((cargo.anchor_point(Vector3.ZERO) if k else _boss.ship.magnets[0].global_position) + slip)
			if way.size() > 2:
				bent = maxf(bent, (way[-1] - 2.0 * way[-2] + way[-3]).length())
	_t.check("%d Hz the magnet rattles from the first taut tick to the last" % hz, ticks >= roundi(0.55 * hz) and least > 0.01 and most > 0.2 and slack < Load.TAUT_M + 0.4,
		"%d ticks, %.2f to %.2f m, the rope %.2f m short of its length at most" % [ticks, least, most, slack])
	_t.check("%d Hz the rattle is only drawn" % hz, ticks > 3 and bent < 0.08, "magnet and hook leave their way by %.3f m in a tick at most" % bent)
	_t.check("%d Hz with reduced motion it swings half as far" % hz, absf(half - 0.5) < 0.01, "%.2f of its way" % half)
	_game.player.source.hold = {}
	_game.player.source.press = {"harpoon_released": true}
	var after := 0.0
	var late := -1
	for i in roundi(0.3 * hz):
		await physics_frame
		if late < 0 and not kit.hooked:
			late = 0
		if late >= 0:
			late += 1
			after = maxf(after, _off() if late > 1 else 0.0)
	if _planted(hz, "--plant-long-rattle"):
		after += 0.2
	_t.check("%d Hz it hangs still again as soon as the player lets go" % hz, late > 1 and after < 0.001, "%.3f m off, from the tick after the hook is out" % after)
