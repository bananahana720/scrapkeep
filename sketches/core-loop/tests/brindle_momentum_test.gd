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
const Phases := preload("res://src/combat/fight_phases.gd")
const Opening := preload("res://src/boss/opening_beat.gd")
const Augments := preload("res://src/movement/augments.gd")
const CodexEntries := preload("res://src/boss/codex_entries.gd")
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
var _plants := []
var _hit := false
var _met := false


func _initialize() -> void:
	for id in CASES:
		if T.plant_active("--plant-stop-" + id):
			_plants.append(id)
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
	_game.events.player_hit.connect(func(_damage, _source): _hit = true)
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	# First, while nothing has been found in this run.
	if _plants.is_empty():
		_finds_the_drop()
	var normal := Engine.physics_ticks_per_second
	var rates: Array = [90] if not _plants.is_empty() else [60, 90, 120]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			rates = [int(arg.trim_prefix("--hz="))]
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for id in CASES:
			if not _plants.is_empty() and id not in _plants:
				continue
			for roll in _rolls(id):
				await _judge(hz, id, roll)
	Engine.physics_ticks_per_second = normal
	quit(_t.verdict())


func _rolls(id: String) -> Array:
	match id:
		"slag":
			return [{"speed": 10.0, "way": "out"}, {"speed": 5.5, "way": "in"}, {"speed": 10.0, "way": "in"}, {"speed": 10.0, "way": "along"}]
		"charge":
			return [{"speed": 5.5, "way": "crossing"}, {"speed": 10.0, "way": "crossing"}, {"speed": 10.0, "way": "leaving"}]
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
	# A catch wins the fight, and the next roll needs a new one.
	if _game.flow.state_name() != "boss":
		Harness.start_run(_game)
		Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
		await physics_frame
	_game.flow.retry_stage()
	_game.run.heal(1000.0)
	await physics_frame
	_met = false
	_boss.catches = 0
	var line: Vector3 = await call("_stage_" + id, roll, touch)
	var out := []
	_hit = false
	for i in ceili((0.75 if id == "slag" else WATCH) * Engine.physics_ticks_per_second):
		await physics_frame
		if touch and not _met:
			_met = call("_met_" + id)
			if _met and id in _plants:
				_game.player.body().set_live_velocity(Vector3.ZERO)
		out.append(_game.player.planar_velocity().dot(line))
	return out


func _send(at: Vector3, line: Vector3, speed: float) -> Vector3:
	line = line.slide(Vector3.UP).normalized()
	Harness.put_ball(_game, at, line * speed)
	return line


func _ground(angle: float, r: float) -> Vector3:
	return _boss.arena.point_at(angle, r, 1.02)


# --- slag: a ring that is already live ---

func _stage_slag(roll: Dictionary, touch: bool) -> Vector3:
	_boss.jump_to_phase(2)
	_boss.ship.move_to(_boss.arena.global_position, Vector3.FORWARD)
	var angle := deg_to_rad(100.0)
	if touch:
		var h := Hazard.new()
		h.ground = _boss.arena.ground
		h.commit_annulus("slag_ring_a", Hazard.Threat.Type.INSTANT, _boss.arena.global_position, Vector2(10.0, 22.0), Rules.SLAG_REACH, 1.0, 6.0)
		_boss.arena.add_child(h)
		_boss.hazards.append(h)
		h.age = 1.0
		h.state = Hazard.LIVE
	var out := Arena.dir(angle)
	match roll.way:
		"out":
			return _send(_ground(angle, Arena.RING_A.x - 0.3), out, roll.speed)
		"in":
			return _send(_ground(angle, 21.9), -out, roll.speed)
	return _send(_ground(angle, 18.0), Arena.tangent(angle), roll.speed)


func _met_slag() -> bool:
	return _hit


# --- charge: the hull is running and the ball is in front of its bow ---

func _stage_charge(roll: Dictionary, touch: bool) -> Vector3:
	_boss.jump_to_phase(3)
	# Use the real commitment so lane geometry and bow motion stay paired.
	Harness.put_ball(_game, _ground(deg_to_rad(100.0), 27.0))
	var h := _live_mark("charge")
	if h == null:
		return Vector3.ZERO
	var side := h.side()
	var half := Requisition.HULL.z * 0.5
	var edge := h.half_width - 0.2
	var at := h.centre + h.heading * (half + 1.4) + side * (-edge if roll.way == "crossing" else 0.5)
	at.y = _boss.arena.ground(at) + 1.02
	if not touch:
		_boss.jump_to_phase(3)
	# _live_mark compresses the entire wind-up into one tick. Let Jolt
	# finish that placement with the ball clear before starting either roll.
	_boss.set_physics_process(false)
	Harness.put_ball(_game, at + Vector3.UP * 40.0)
	await physics_frame
	_boss.set_physics_process(true)
	return _send(at, side, roll.speed)


func _live_mark(id: String) -> Hazard:
	for i in ceili(7.0 + Opening.CAP_SECONDS) * Engine.physics_ticks_per_second:
		_boss.advance(1.0 / Engine.physics_ticks_per_second)
		for h in _boss.active_hazards():
			if h.attack_id == id and h.is_live():
				return h
	return null


func _met_charge() -> bool:
	return _hit


# --- crane: the sweep crosses the ball ---

func _stage_crane(roll: Dictionary, touch: bool) -> Vector3:
	_boss.jump_to_phase(1)
	Harness.put_ball(_game, _ground(deg_to_rad(100.0), 27.0))
	var h := _live_mark("crane_0")
	if h == null:
		return Vector3.ZERO
	var ball := h.centre + Arena.dir(h.sweep_angle()) * (h.r_in + h.r_out) * 0.5
	if not touch:
		_boss.jump_to_phase(1)
	ball.y = _boss.arena.ground(ball) + 1.02
	return _send(ball, ball - _boss.ship.global_position, roll.speed)


func _met_crane() -> bool:
	return _boss.catches > 0


# --- load: rammed on the hook, crossed in the air, and let go ---

func _hang() -> Node3D:
	_boss.jump_to_phase(1)
	var cargo: Node3D = _boss.works.loads[0]
	cargo.lift(_boss.arena.point_at(_boss.arena.angle_of(_boss.ship.global_position), 30.0, 2.0), 20)
	# Let the winch carry it to where it really hangs before the ball is sent.
	for i in Engine.physics_ticks_per_second:
		_boss.advance(1.0 / Engine.physics_ticks_per_second)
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


# A load let go of flies into the furnace. The trick is found when it arrives, not when it leaves.
func _finds_the_drop() -> void:
	_hang()
	_game.events.line_state_changed.emit("let_go", _boss.works.loads[0], Vector3.ZERO, "")
	var hits: int = _boss.works.hits
	var early := false
	for i in 4 * Engine.physics_ticks_per_second:
		_boss.advance(1.0 / Engine.physics_ticks_per_second)
		if _boss.works.hits > hits:
			break
		early = early or CodexEntries.CRANE_DROP in _game.ctx.codex.discovered_this_run()
	_t.check("a load in the furnace finds its trick, a load in the air does not",
		not early and CodexEntries.CRANE_DROP in _game.ctx.codex.discovered_this_run(), "early %s" % early)


func _met_load() -> bool:
	return _boss.works.loads[0].airborne()


func _stage_flight(roll: Dictionary, touch: bool) -> Vector3:
	var line := _stage_load(roll, touch)
	if touch:
		_game.events.line_state_changed.emit("let_go", _boss.works.loads[0], Vector3.ZERO, "")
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
		Augments.attach(_game.player.kit, at, cargo.global_position, Vector3.ZERO, cargo)
		_game.player.release_grapple()
		_game.events.line_state_changed.emit("let_go", _boss.works.loads[0], Vector3.ZERO, "")
	return line


func _met_release() -> bool:
	return _boss.works.loads[0].airborne()


# --- wheel, fallen crane ---

func _stage_wheel(roll: Dictionary, touch: bool) -> Vector3:
	_boss.jump_to_phase(2)
	for i in ceili(Phases.TRANSITION_SECONDS * Engine.physics_ticks_per_second) + 1:
		_boss.advance(1.0 / Engine.physics_ticks_per_second)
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
	_boss.jump_to_phase(1)
	_boss.works.loads[0].stolen = 20
	_boss.jump_to_phase(2)
	_boss.works.drop_booms(_boss.ship)
	var jib: Node3D = _boss.works.find_child("FallenJib", true, false).get_parent()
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
	var jib: Node3D = _boss.works.find_child("FallenJib", true, false).get_parent()
	var local: Vector3 = jib.to_local(_game.player.shown_position())
	return absf(local.x) < 1.6


# --- scooter: caught from behind. It is solid, so a ram across its flank may bounce ---

func _stage_scooter(roll: Dictionary, touch: bool) -> Vector3:
	_boss.jump_to_phase(4)
	Harness.put_ball(_game, _ground(deg_to_rad(100.0), 40.0))
	for i in ceili(Rules.EJECT_FLIGHT * Engine.physics_ticks_per_second) + 2:
		_boss.advance(1.0 / Engine.physics_ticks_per_second)
	var spot: float = _boss.arena.angle_of(_boss.scooter.global_position)
	_boss.advance(1.0 / Engine.physics_ticks_per_second)
	var sign_dir := signf(angle_difference(spot, _boss.arena.angle_of(_boss.scooter.global_position)))
	_boss.scooter.set_solid(touch)
	return _send(_ground(spot - sign_dir * 0.085, Rules.SCOOTER_RING), Arena.tangent(spot) * sign_dir, roll.speed)


func _met_scooter() -> bool:
	return _game.player.shown_position().distance_to(_boss.scooter.global_position) < 3.6
