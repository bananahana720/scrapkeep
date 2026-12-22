# PLANT --plant-stop-slag -> [90 Hz slag keeps the ball rolling]
# PLANT --plant-stop-charge -> [90 Hz charge keeps the ball rolling]
# PLANT --plant-stop-crane -> [90 Hz crane sweep keeps the ball rolling]
# PLANT --plant-stop-load -> [90 Hz ramming a load keeps the ball rolling]
# PLANT --plant-stop-flight -> [90 Hz a load in flight keeps the ball rolling]
# PLANT --plant-stop-release -> [90 Hz letting go of a load keeps the ball rolling]
# PLANT --plant-stop-wheel -> [90 Hz a wheel keeps the ball rolling]
# PLANT --plant-stop-jib -> [90 Hz a fallen crane keeps the ball rolling]
# PLANT --plant-stop-scooter -> [90 Hz the scooter keeps the ball rolling]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Arena := preload("res://src/boss/arena.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

# Momentum is sacred. Every contact in the fight may push the ball or hurt it, and none may take
# the speed it already had. Each case rolls the real ball through one contact, on the real physics,
# and rolls it again with the contact absent. The speed along the line it was travelling must stay
# within KEEP of the undisturbed roll. A sideways shove passes and a shove straight back does not.
#
# Evidence limit: the ball is unsteered and each contact is staged. The hull itself is a wall and
# is not a case here.

const KEEP := 0.7
const WATCH := 0.35
const CASES := ["slag", "charge", "crane", "load", "flight", "release", "wheel", "jib", "scooter"]
const NAMES := {"slag": "slag", "charge": "charge", "crane": "crane sweep", "load": "ramming a load",
	"flight": "a load in flight", "release": "letting go of a load", "wheel": "a wheel",
	"jib": "a fallen crane", "scooter": "the scooter"}

var _t := T.new("brindle_momentum_test")
var _game
var _boss
var _plant := ""
var _met := false


func _initialize() -> void:
	for id in CASES:
		if T.plant_active("--plant-stop-" + id):
			_plant = id
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_boss = _game.boss
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	var normal := Engine.physics_ticks_per_second
	var rates: Array = [90] if _plant != "" else [60, 90, 120]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			rates = [int(arg.trim_prefix("--hz="))]
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for id in CASES:
			if _plant != "" and _plant != id:
				continue
			for roll in _rolls(id):
				await _judge(hz, id, roll)
	Engine.physics_ticks_per_second = normal
	quit(_t.verdict())


# Below cruise a marked hit lands; at and past cruise it is waived, so those three roll at 10.
func _rolls(id: String) -> Array:
	match id:
		"slag":
			return [{"speed": 10.0, "way": "out"}, {"speed": 10.0, "way": "in"}, {"speed": 10.0, "way": "along"}]
		"charge":
			return [{"speed": 10.0, "way": "crossing"}, {"speed": 10.0, "way": "leaving"}]
		"crane":
			return [{"speed": 10.0, "way": "through"}]
		"load":
			return [{"speed": 5.5, "way": "slow"}, {"speed": 14.0, "way": "cruise"}, {"speed": 40.0, "way": "fast"}]
		"scooter":
			return [{"speed": 28.0, "way": "from behind"}]
	return [{"speed": 14.0, "way": "cruise"}]


func _judge(hz: int, id: String, roll: Dictionary) -> void:
	var free: Array = await _roll(id, roll, false)
	var hit: Array = await _roll(id, roll, true)
	var worst := 1.0
	var at := 0.0
	for i in mini(free.size(), hit.size()):
		if free[i] < 2.0:
			break
		if hit[i] / free[i] < worst:
			worst = hit[i] / free[i]
			at = (i + 1.0) / hz
	_t.check("%d Hz %s keeps the ball rolling" % [hz, NAMES[id]], _met and worst >= KEEP,
		"%s at %.1f m/s, met %s, kept %.0f%% of the speed along its line %.2f s in" % [roll.way, roll.speed, _met, worst * 100.0, at])


# The planar speed along the starting line, tick by tick.
func _roll(id: String, roll: Dictionary, touch: bool) -> Array:
	_game.flow.retry_stage()
	_game.run.heal(1000.0)
	await physics_frame
	_met = false
	_boss.catches = 0
	var line: Vector3 = call("_stage_" + id, roll, touch)
	var out := []
	for i in ceili(WATCH * Engine.physics_ticks_per_second):
		await physics_frame
		if touch and not _met:
			_met = call("_met_" + id)
			if _met and _plant == id:
				_game.player.body().set_live_velocity(Vector3.ZERO)
		out.append(_game.player.planar_velocity().dot(line))
	return out


func _quiet(phase: int) -> void:
	_boss.jump_to_phase(phase)
	_boss._next_attack = INF
	_boss._phases._began = -10.0
	_boss._clear_preview()


func _send(at: Vector3, line: Vector3, speed: float) -> Vector3:
	line = line.slide(Vector3.UP).normalized()
	Harness.put_ball(_game, at, line * speed)
	return line


func _ground(angle: float, r: float) -> Vector3:
	return _boss.arena.point_at(angle, r, 1.02)


# --- slag: a ring that is already live ---

func _stage_slag(roll: Dictionary, touch: bool) -> Vector3:
	_quiet(2)
	_boss.ship.move_to(_boss.arena.global_position, Vector3.FORWARD)
	var angle := deg_to_rad(100.0)
	if touch:
		var h = _boss._new_hazard()
		h.commit_annulus("slag_ring_a", Hazard.Threat.Type.INSTANT, _boss.arena.global_position, Arena.RING_A, Rules.SLAG_REACH, 1.0, 6.0)
		_boss._add_hazard(h)
		h.age = 1.0
		h.state = Hazard.LIVE
	var out := Arena.dir(angle)
	match roll.way:
		"out":
			return _send(_ground(angle, Arena.RING_A.x - 0.3), out, roll.speed)
		"in":
			return _send(_ground(angle, Arena.RING_A.y + 0.3), -out, roll.speed)
	return _send(_ground(angle, 18.0), Arena.tangent(angle), roll.speed)


func _met_slag() -> bool:
	return _boss._grace.size() > 0


# --- charge: the hull is running and the ball is in front of its bow ---

func _stage_charge(roll: Dictionary, touch: bool) -> Vector3:
	_quiet(3)
	var from: Vector3 = _boss.arena.point_at(deg_to_rad(100.0), 25.0)
	var heading: Vector3 = -Arena.dir(deg_to_rad(100.0))
	_boss.ship.move_to(from, heading)
	var half := Requisition.HULL.z * 0.5
	var h = _boss._new_hazard()
	h.commit_lane("charge", Hazard.Threat.Type.LANE, from, heading, half, 40.0, Requisition.HULL.x * 0.5 + 1.0,
		Requisition.HULL.y + 0.5, 1.0, 2.0)
	if touch:
		_boss._add_hazard(h)
		h.age = 1.0
		h.state = Hazard.LIVE
		_boss._charge = {"state": "run", "hazard": h, "from": from, "heading": heading, "length": 30.0,
			"into_wall": false, "jib": {}, "travelled": 0.0, "cued": false}
	else:
		_boss._charge = {"state": "recover", "timer": 9.0}
		_boss.ship.move_to(from + heading.rotated(Vector3.UP, PI * 0.5) * 60.0, heading)
	var side: Vector3 = h.side()
	var edge: float = h.half_width - 0.2
	var at := from + heading * (half + 2.2) + side * (-edge if roll.way == "crossing" else 0.5)
	at.y = _boss.arena.ground(at) + 1.02
	if not touch:
		h.free()
	return _send(at, side, roll.speed)


func _met_charge() -> bool:
	return _boss._grace.size() > 0


# --- crane: the sweep crosses the ball ---

func _stage_crane(roll: Dictionary, touch: bool) -> Vector3:
	_quiet(1)
	var ball: Vector3 = _boss.arena.point_at(_boss._ship_angle + 0.9, 30.0, 1.02)
	if touch:
		_boss._commit_crane(0, ball)
		var h = _boss._cranes[0]["hazard"]
		h.age = h.warn_seconds + h.live_seconds * 0.35
		h.state = Hazard.LIVE
		ball = h.centre + Arena.dir(lerpf(h.a_from, h.a_to, 0.45)) * 13.0
	else:
		ball = _boss.ship.sweep_origin(0) + (ball - _boss.ship.global_position).normalized() * 13.0
	ball.y = _boss.arena.ground(ball) + 1.02
	return _send(ball, ball - _boss.ship.global_position, roll.speed)


func _met_crane() -> bool:
	return _boss.catches > 0


# --- load: rammed on the hook, crossed in the air, and let go ---

func _hang() -> Node3D:
	_quiet(1)
	var cargo: Node3D = _boss.works.loads[0]
	cargo.lift(_boss.arena.point_at(_boss._ship_angle, 30.0, 2.0), 20)
	# Let the winch carry it to where it really hangs before the ball is sent.
	for i in 180:
		_boss._step_crane(0, 1.0 / 90.0, Vector3.UP * 400.0)
	return cargo


func _outward(at: Vector3) -> Vector3:
	return (at - _boss.ship.global_position).slide(Vector3.UP).normalized()


func _stage_load(roll: Dictionary, touch: bool) -> Vector3:
	var cargo := _hang()
	var at := cargo.global_position
	var line := _outward(at)
	if not touch:
		_boss.works.enter(1)
	return _send(at - line * 0.5, line, roll.speed)


func _met_load() -> bool:
	return _boss.works.loads[0].airborne()


func _stage_flight(roll: Dictionary, touch: bool) -> Vector3:
	var line := _stage_load(roll, touch)
	if touch:
		_boss.works.loads[0]._released = true
	return line


func _met_flight() -> bool:
	return _boss.works.loads[0].airborne()


func _stage_release(roll: Dictionary, touch: bool) -> Vector3:
	var cargo := _hang()
	var out := _outward(cargo.global_position)
	var at: Vector3 = cargo.global_position + out * 9.0
	at.y = _boss.arena.ground(at) + 1.02
	var line := _send(at, out.cross(Vector3.UP), roll.speed)
	if touch:
		_game.player.grapple_to(cargo.global_position, Vector3.ZERO, cargo)
		_boss.works.loads[0].hooked = true
		_game.player.release_grapple()
		_boss.works.loads[0]._released = true
	return line


func _met_release() -> bool:
	return _boss.works.loads[0].airborne()


# --- wheel, fallen crane ---

func _stage_wheel(roll: Dictionary, touch: bool) -> Vector3:
	_quiet(2)
	var vent: Node3D = _boss.works.vents[0]
	var line := vent.global_basis.y
	var at := vent.global_position - line * 5.0
	at.y = _boss.arena.ground(at) + 1.02
	if not touch:
		vent.hide()
	return _send(at, line, roll.speed)


func _met_wheel() -> bool:
	return _boss.works.opened != 0


func _stage_jib(roll: Dictionary, touch: bool) -> Vector3:
	_quiet(1)
	_boss.works.loads[0].stolen = 20
	_quiet(2)
	_boss.works.drop_booms(_boss.ship)
	var jib: Node3D = _boss.works._jibs[0]
	var rest := jib.global_position - jib.global_basis.z * 3.0
	rest.y = _boss.arena.ground(rest) + 1.04
	for tween in get_processed_tweens():
		tween.custom_step(2.0)
	jib.global_position = rest
	if not touch:
		jib.global_position += Vector3.DOWN * 200.0
	var line := jib.global_basis.x
	var at := rest - jib.global_basis.z * 4.0 - line * 3.0
	at.y = _boss.arena.ground(at) + 1.02
	return _send(at, line, roll.speed)


func _met_jib() -> bool:
	var jib: Node3D = _boss.works._jibs[0]
	var local: Vector3 = jib.to_local(_game.player.ball_position())
	return absf(local.x) < 1.6


# --- scooter: caught from behind. It is solid, so a ram across its flank may bounce ---

func _stage_scooter(roll: Dictionary, touch: bool) -> Vector3:
	_boss.jump_to_phase(4)
	var e: Dictionary = _boss._eject
	e["landed"] = true
	e["dir"] = 1.0
	e["angle"] = deg_to_rad(100.0)
	_boss.scooter.move_to(_boss.arena.point_at(e["angle"], Rules.SCOOTER_RING, 0.7))
	_boss.scooter.set_solid(touch)
	var spot := deg_to_rad(100.0)
	return _send(_ground(spot - 0.085, Rules.SCOOTER_RING), Arena.tangent(spot), roll.speed)


func _met_scooter() -> bool:
	return _game.player.ball_position().distance_to(_boss.scooter.global_position) < 3.6
