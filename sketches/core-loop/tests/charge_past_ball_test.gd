extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# A machine that drives its own body at the ball gives it the written shove and no more, at any speed of the ball, and
# never rams itself on it. A ball that drives at the machine still lands its own ram, and rolls on.

# PLANT --plant-solid -> [the push is the written one]: the charging body stays solid

const PlayerBall := preload("res://src/movement/player_ball.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const PlatedBrute := preload("res://src/combat/plated_brute.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const CHARGES := ["lunge", "charge", "slam", "shield_charge", "haul"]
const KIND_OF := {"lunge": "chaser", "charge": "miniboss", "slam": "miniboss", "shield_charge": "plated_brute", "haul": "rogue_skip"}
# Ball's speed, its way as the machine sees it, whether that is the ball's own ram.
const BALLS := [[0.0, "still", false], [3.0, "toward", false], [8.0, "away", false], [8.0, "across", false],
	[16.0, "across", false], [8.0, "toward", true], [16.0, "toward", true]]
const FROM_M := 9.0
const AHEAD_M := 7.0
const WARN_S := 6.0
const AFTER_S := 0.6
const GRACE_S := 2.0
# The ground's slope and hold change a ball by about this much in that time.
const SPARE := 2.0
const THROWN := 7.0
const PULL := 2.0

var charges := CHARGES
var _hits := 0
var _rams := 0
var _stomps := 0
var _wall: StaticBody3D


func _suite() -> String:
	return "charge_past_ball_test"


func _all() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--charge="):
			charges = [word.trim_prefix("--charge=")]
	_game.events.enemy_struck.connect(func(_enemy, kind: String, _force: float):
		_rams += int(kind == PlayerBall.RAM)
		_stomps += int(kind == PlayerBall.STOMP))
	var cases := []
	for charge in charges:
		for row in BALLS:
			# A ball that rolls has left the ring before a slam lands in it.
			if charge != "slam" or row[0] == 0.0:
				cases.append(_meets.bind(charge, row[0], row[1], row[2], false))
		if charge != "slam":
			cases.append(_meets.bind(charge, 0.0, "still", false, true))
			# Thrown up, it is as fast as in a ram, but it does not drive at the machine.
			cases.append(_meets.bind(charge, 5.0, "away", false, false, THROWN))
			# A pull that began while the ball stood still does not take its ram away.
			cases.append(_meets.bind(charge, 16.0, "toward", true, false, 0.0, true))
		if charge == "lunge":
			cases.append(_stomped)
	# Every case at one rate, in turn. One rate given: all of them at that.
	for i in cases.size():
		var hz: int = rates[i % rates.size()]
		Engine.physics_ticks_per_second = hz
		await cases[i].call(hz)


func _shove(charge: String) -> float:
	match charge:
		"lunge":
			return Chaser.SHOVE
		"slam":
			return Miniboss.SLAM_SHOVE
		"charge":
			return Miniboss.CHARGE_SHOVE
		"shield_charge":
			return PlatedBrute.CHARGE_SHOVE
	return Rogue.ATTACKS.haul.shove


# Starts the warning of this charge now.
func _warns(enemy, charge: String) -> void:
	var to: Vector3 = (_game.player.ball_position() - enemy.global_position).slide(Vector3.UP)
	match charge:
		"lunge":
			enemy.begin_lunge(to)
		"shield_charge":
			enemy.begin_charge(to)
		"haul":
			enemy.begin_attack_seq(to, 0)
		_:
			enemy.begin_attack_seq(to, int(charge == "charge"))


func _under_way(enemy, charge: String) -> bool:
	match charge:
		"lunge":
			return enemy.state == Chaser.State.LUNGE
		"shield_charge":
			return enemy.phase == PlatedBrute.Phase.LIVE
		"haul":
			return enemy.state == Rogue.State.STRIKE
		"slam":
			return enemy.state == Miniboss.State.SLAM_LEAP
	return enemy.state == Miniboss.State.CHARGE


# The machine under way in its charge, or null.
func _charging(charge: String, hz: int):
	if is_instance_valid(_wall):
		_wall.free()
	for other in get_nodes_in_group("enemy"):
		other.free()
	# Many blows in a row end the run, and no machine charges after that.
	_game.run.set_max_hp(99999.0)
	var spot := _spot("open")
	_game.player.reset_to(spot)
	_game.player.set_frozen(true)
	_game.ctx.calm = true
	# Longer than one blow blocks the next.
	for i in int(GRACE_S * hz):
		await physics_frame
	_game.ctx.calm = false
	var enemy = _game.combat.spawn_enemy(KIND_OF[charge], _game.ctx.terrain.drop_point(spot.x, spot.z - FROM_M, 3.0))
	enemy.hit_player.connect(func(_amount: float, _push: Vector3): _hits += 1)
	for i in int(0.4 * hz):
		await physics_frame
	_warns(enemy, charge)
	for i in int(WARN_S * hz):
		if _under_way(enemy, charge):
			_game.player.set_frozen(false)
			return enemy
		await physics_frame
	return null


func _meets(hz: int, charge: String, speed: float, way: String, rams: bool, walled: bool, up := 0.0, pulled := false) -> void:
	var label := "%d Hz, %s, ball %s at %.0f m/s%s: " % [hz, charge, way, speed, " before a wall" if walled else (" thrown up" if up > 0.0 else (" pulled aside" if pulled else ""))]
	var enemy = await _charging(charge, hz)
	if enemy == null or enemy.telegraph() == null:
		_t.check(label + "the charge comes", false)
		return
	var lane: Node3D = enemy.telegraph()
	var at: Vector3 = lane.center
	var before := Vector3.ZERO
	if charge != "slam":
		at += lane.dir * AHEAD_M
		before = {"still": Vector3.ZERO, "toward": -lane.dir, "away": lane.dir, "across": lane.dir.cross(Vector3.UP)}[way] * speed
		if way == "across":
			# So that it is in the middle of the lane when the machine comes.
			at -= before * 0.15
	at = _game.ctx.terrain.drop_point(at.x, at.z, Tuning.RADIUS + 0.02)
	if walled:
		_build_wall(at, lane.dir)
	var pull: Vector3 = lane.dir.cross(Vector3.UP) * PULL if pulled else Vector3.ZERO
	_game.player.reset_to(at, before + Vector3.UP * up)
	if pulled:
		_game.player.reset_to(at)
		_game.player.crowd_control("cable", pull, false)
		_game.player.set_velocity_now(before)
	_hits = 0
	_rams = 0
	var change := 0.0
	var met := false
	var alive := true
	var left: float = Miniboss.SLAM_LEAP if charge == "slam" else 0.0
	for i in int((left + AFTER_S) * hz):
		if pulled:
			_game.player.crowd_control("cable", pull, false)
		await physics_frame
		alive = alive and is_instance_valid(enemy) and not enemy.is_dead()
		if alive:
			met = met or not _game.player.exceptions.clear_of(enemy)
		var now: Vector3 = _game.player.state.velocity
		change = maxf(change, (now - before).slide(Vector3.UP).length())
	print("CHARGE %schange=%.1f hits=%d rams=%d alive=%s" % [label, change, _hits, _rams, alive])
	_t.check(label + "the machine reaches it", met or _hits > 0)
	_t.check(label + "the push is the written one", change <= _shove(charge) + SPARE, "%.1f m/s, may %.1f" % [change, _shove(charge) + SPARE])
	if rams:
		_t.check(label + "the ball's own ram lands once", _rams == 1, "%d rams" % _rams)
	else:
		_t.check(label + "the machine does not ram itself on it", _rams == 0 and alive, "%d rams, alive %s" % [_rams, alive])
	if speed == 0.0:
		_t.check(label + "the blow still lands and shoves", _hits >= 1 and (walled or change > _shove(charge) * 0.5), "%d hits, %.1f m/s" % [_hits, change])


# A ball that comes down on a lunging machine stomps it.
func _stomped(hz: int) -> void:
	var label := "%d Hz, a ball that comes down on the lunge: " % hz
	var enemy = await _charging("lunge", hz)
	if enemy == null:
		_t.check(label + "the charge comes", false)
		return
	var lane: Node3D = enemy.telegraph()
	var at: Vector3 = lane.center + lane.dir * AHEAD_M
	var ground: float = _game.ctx.terrain.height(at.x, at.z)
	_stomps = 0
	_game.player.reset_to(Vector3(at.x, ground + enemy.half_height * 2.0 + Tuning.RADIUS + 1.5, at.z), Vector3.DOWN * 12.0)
	for i in int(AFTER_S * hz):
		await physics_frame
	_t.check(label + "it is a stomp", _stomps == 1, "%d stomps" % _stomps)


func _build_wall(at: Vector3, way: Vector3) -> void:
	_wall = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30.0, 30.0, 2.0)
	shape.shape = box
	_wall.add_child(shape)
	root.add_child(_wall)
	_wall.global_transform = Transform3D(Basis.looking_at(way), at + way * (Tuning.RADIUS + 1.05))
