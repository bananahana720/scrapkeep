extends RefCounted


const Overtime := preload("res://src/world/overtime.gd")
const Augments := preload("res://src/movement/augments.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Redline := preload("res://src/combat/redline.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Activities := preload("res://src/world/activities.gd")

const BRAKE_ABOVE := 3.0
const TRADE_REACH := 12.0
const TRADE_S := 120.0
const ROUTE_REACHED := 15.0
const BELL_S := 85.0
const POT_S := 30.0
# How near the Warden the ball stops for the yard's crew, as a share of the ring in which a stop calls it.
const YARD_SHARE := 0.9
const YARD_S := 20.0
# A hot shell is rolled around the nearest machine at this distance, so that its blows just miss.
const CIRCLE_M := 15.0
const CIRCLE_NEAR_M := 60.0
const CIRCLE_S := 60.0
const SLAM_NEAR_M := 7.0
# A mark is crossed when the ball is out on its far side this long before the blow.
const CROSS_M := 7.0
const CROSS_NEAR_M := 45.0
const CROSS_SPARE_S := 0.15
const LINE_HOME_TICKS := 4

var hands := {"called_shot": true, "trade": true, "overtime": true, "heat": true}

var _driver
var _game
var _shot_state := ""
var _trade_stage := -1
var _trade_clock := 0.0
var _trade_told := false
var _bell_clock := 0.0
var _pot_clock := 0.0
var _route: Array[Vector3] = []
var _trade_said := -1
var _press_gap := 0.0
var _route_for := ""
var _device_told := {}
var _yard_clock := 0.0
var _yard_stage := -1
var _yard_state := ""
var _heat_stage := -1
var _heat_told := 0
var _circle_s := 0.0
var _blasts_told := 0
var _rings_told := 0
var _pot_said := -1
var _cash_told := false
var _line_home := 0


func _init(driver, game) -> void:
	_driver = driver
	_game = game


func step(delta: float) -> void:
	_called_shot(delta)
	_tell_heat()


# Says it once a park when the shell gets hotter than before there, so a run without a blast shows how near it came.
func _tell_heat() -> void:
	var redline := _shell()
	if _heat_stage != _game.run.stage:
		_heat_stage = _game.run.stage
		_heat_told = 0
		_circle_s = 0.0
	if redline.detonations + redline.cook_offs > _blasts_told:
		_say("heat: spent")
	_blasts_told = redline.detonations + redline.cook_offs
	var tens := floori(redline.value / 10.0)
	if tens > _heat_told:
		_heat_told = tens
		_say("heat: %.0f%s" % [redline.value, "" if _warden_lives() else ", the Warden is down"])


func _called_shot(delta: float) -> void:
	var build = _game.ctx.build
	var shot = build.called_shot if build != null else null
	if shot == null or not shot.enabled():
		return
	if shot.state != _shot_state:
		_shot_state = shot.state
		_say("called shot is %s (%s)" % [shot.state if shot.state != "" else "idle", shot.called])
	if shot.state != "window":
		_line_home = 0
		return
	if not hands["called_shot"]:
		return
	var warden = _game.flow.warden
	if not is_instance_valid(warden):
		return
	var ball: Vector3 = _ball()
	_driver.look_at_point(ball, warden.global_position, false, delta)
	_driver.hold_off_warden_line(0.3)
	var kit = _game.player.kit
	_line_home = _line_home + 1 if not kit.hooked and kit.line_state == Augments.LINE_IDLE else 0
	var interact = _game.world.get("interact")
	if _line_home >= LINE_HOME_TICKS and shot.can_call() and (interact == null or interact.target == null):
		_driver.source.press["mount_pressed"] = true


func stage(delta: float) -> bool:
	var build = _game.ctx.build if _game.ctx != null else null
	var shot = build.called_shot if build != null else null
	var calling: bool = hands["called_shot"] and shot != null and shot.enabled() and shot.state == "window"
	if not calling and _bell_mid_overtime():
		if _bell(delta):
			return true
	if not calling and (_spend(delta) or _cross(delta)):
		return true
	if _driver.note().get("warden_engaged_s") != null:
		return false
	if _yard_fights():
		return _wait_for_wave(delta)
	if _bell(delta):
		return true
	if _trade(delta):
		return true
	return _circle(delta) or _yard(delta)


func _bell_mid_overtime() -> bool:
	var locks = _game.world.locks if _game.world != null else null
	var overtime = locks.overtime if locks != null else null
	return hands["overtime"] and overtime != null and overtime.state == "offered" and overtime.rings > 0 and not overtime.cashed


func _nearest(ball: Vector3, but_for: Node3D = null) -> Node3D:
	var near: Node3D = null
	var best := CIRCLE_NEAR_M
	for enemy: Node3D in _group("enemy"):
		var off: float = Vector2(enemy.global_position.x - ball.x, enemy.global_position.z - ball.z).length()
		if off < best and enemy != but_for and not enemy.call("is_dead"):
			best = off
			near = enemy
	return near


# A full shell is spent on the nearest machine: a ram on the way, a slam on top of it.
func _spend(delta: float) -> bool:
	if not hands["heat"] or _shell().spend_left <= 0.0:
		return false
	var ball: Vector3 = _ball()
	var near := _nearest(ball)
	if near == null:
		return false
	_aim_for("spend the heat")
	_toward(near.global_position, null, delta, near, false)
	if Vector2(near.global_position.x - ball.x, near.global_position.z - ball.z).length() < SLAM_NEAR_M:
		if _game.player.state.grounded:
			_driver.source.press["jump_pressed"] = true
		elif _game.player.state.velocity.y < BRAKE_ABOVE:
			_driver.source.hold["brake_held"] = true
	return true


func _wants_heat() -> bool:
	var redline := _shell()
	return hands["heat"] and redline.hot() and not redline.redline()


# How long a mark still warns, 0 when its blow has come.
func _warns_s(mark: Node3D) -> float:
	if mark.has_method("is_live") and mark.call("is_live"):
		return 0.0
	for clock: String in ["seconds_until_live", "remaining_warn"]:
		if mark.has_method(clock):
			return float(mark.call(clock))
	return 0.0


# A hot shell is filled by rolling through a danger mark and out again before the blow lands.
func _cross(delta: float) -> bool:
	var v: Vector3 = _speed()
	if not _wants_heat() or v.length() < BRAKE_ABOVE or not _game.player.state.grounded:
		return false
	var ball: Vector3 = _ball()
	var to := Vector3.INF
	var soonest := INF
	for mark: Node3D in _group(Threat.GROUP):
		var left := _warns_s(mark)
		if left <= 0.0:
			continue
		var way := Vector3(mark.global_position.x - ball.x, 0.0, mark.global_position.z - ball.z)
		var inside: bool = mark.call("contains", ball)
		var dir := v.normalized() if inside else way.normalized()
		var takes: float = ((0.0 if inside else way.length()) + CROSS_M) / maxf(v.length(), 1.0)
		if way.length() > CROSS_NEAR_M or dir.dot(v.normalized()) < 0.5 or takes > left - CROSS_SPARE_S or takes >= soonest:
			continue
		soonest = takes
		to = ball + dir * (way.length() + CROSS_M + 10.0)
	if to == Vector3.INF:
		return false
	_aim_for("through a danger mark")
	_toward(to, null, delta, null, false)
	return true


# Rolling fills the shell to a share only. What fills the rest is a blow that just misses a ball at speed.
func _circle(delta: float) -> bool:
	if not _wants_heat() or _circle_s > CIRCLE_S:
		return false
	var ball: Vector3 = _ball()
	var near := _nearest(ball, _game.flow.warden)
	if near == null:
		return false
	_circle_s += delta
	_aim_for("around a machine")
	var out := Vector3(ball.x - near.global_position.x, 0.0, ball.z - near.global_position.z).normalized()
	var v: Vector3 = _speed()
	var side := 1.0 if out.cross(v).y >= 0.0 else -1.0
	_toward(near.global_position + out.rotated(Vector3.UP, side * 0.9) * CIRCLE_M, null, delta)
	return true


# The bell stands in a yard whose crew was beaten, and the crew comes for a ball that stops near the Warden.
func _yard_fights() -> bool:
	var locks: StageLocks = _game.world.locks if _game.world != null else null
	return hands["overtime"] and locks != null and locks.lock_state == "fighting"


# Between two waves no machine stands, and whoever rolls on to the next job loses the yard and its bell.
func _wait_for_wave(delta: float) -> bool:
	var locks: StageLocks = _game.world.locks
	if not locks.crew_alive().is_empty():
		return false
	_aim_for("yard, the next wave")
	_driver.act_toward(locks.lock_centre, null, delta)
	return true


func _yard(delta: float) -> bool:
	if _yard_stage != _game.run.stage:
		_yard_stage = _game.run.stage
		_yard_clock = 0.0
	var locks: StageLocks = _game.world.locks if _game.world != null else null
	if locks != null and locks.lock_state != _yard_state:
		_yard_state = locks.lock_state
		_say("yard: %s%s" % [_yard_state, ", won" if locks.lock_won else ""])
	if not hands["overtime"] or locks == null or locks.lock_state != "armed" or not locks.offers_bell() or _yard_clock > YARD_S:
		return false
	# No crew lands while an event of the park runs.
	var activities: Activities = _game.world.activities
	if not is_instance_valid(_game.flow.warden) or activities.event_in_progress():
		return false
	var warden: Node3D = _game.flow.warden
	var ball: Vector3 = _ball()
	var to := Vector3(warden.global_position.x - ball.x, 0.0, warden.global_position.z - ball.z)
	if to.length() > float(locks.lock_row().within_m) * YARD_SHARE or not _game.player.state.grounded:
		return false
	if _yard_clock == 0.0:
		_say("yard: stopping for its crew")
	_yard_clock += delta
	_aim_for("yard crew")
	_driver.source.hold = {"brake_held": true}
	return true


func _bell(delta: float) -> bool:
	var locks = _game.world.locks if _game.world != null else null
	var overtime: Overtime = locks.overtime if locks != null else null
	if overtime != null and overtime.rings != _rings_told:
		_rings_told = overtime.rings
		_say("overtime bell: %d rings, %s" % [overtime.rings, overtime.state])
	if overtime != null and overtime.cashed and not _cash_told:
		_cash_told = true
		_say("overtime pot cashed: cores %d" % _game.run.bonus_cores)
	var first_ring: bool = overtime != null and overtime.takes_rings() and overtime.rings == 0
	if not hands["overtime"] or overtime == null or not (first_ring or overtime.pays()):
		_bell_clock = 0.0
		_pot_clock = 0.0
		return false
	if overtime.pays():
		return _pot(overtime, delta)
	_pot_clock = 0.0
	_bell_clock += delta
	if _bell_clock > BELL_S:
		return false
	if _bell_clock <= delta * 1.5:
		_say("overtime bell: heading there")
	_aim_for("overtime bell")
	_ram_prop(overtime.prop_at("bell"), delta)
	return true


func _pot(overtime: Overtime, delta: float) -> bool:
	_pot_clock += delta
	if _pot_clock > POT_S:
		return false
	_aim_for("overtime pot")
	if int(_pot_clock) % 10 == 0 and int(_pot_clock) != _pot_said:
		_pot_said = int(_pot_clock)
		_say("overtime pot: %.0f m away, speed %.1f, %s" % [_ball().distance_to(overtime.prop_at("pot")), _speed().length(), overtime.state])
	_ram_prop(overtime.prop_at("pot"), delta)
	return true


func _ram_prop(target: Vector3, delta: float) -> void:
	var ball: Vector3 = _ball()
	var flat := Vector3(target.x - ball.x, 0.0, target.z - ball.z)
	var dist := flat.length()
	var dir := flat / dist if dist > 0.05 else Vector3.FORWARD
	if dist < 4.5 and _speed().length() < 11.0:
		_toward(ball - dir * 14.0, null, delta)
		return
	_toward(target + dir * 10.0, null, delta)


func _trade(delta: float) -> bool:
	if not hands["trade"]:
		return false
	var activities = _game.world.activities if _game.world != null else null
	if activities == null:
		return false
	var stage_no: int = _game.run.stage
	if _trade_stage != stage_no:
		_trade_stage = stage_no
		_trade_clock = 0.0
		_trade_told = false
	for site in activities.sites:
		if not is_instance_valid(site) or site.rule.get("finishes", "") != "trade":
			continue
		if not _trade_told:
			_trade_told = true
			_say("trade %s at %.0f m: %s" % [site.id, _ball().distance_to(site.global_position), str(site.trade_devices.map(func(d): return d.offer.get("cost_kind", "") + ("/marks" if d.offer.get("marks", false) else "")))])
		if site.trade_devices.any(func(d): return d.spent):
			continue
		for device in site.trade_devices:
			if device.spent and not _device_told.has(str(device.id) + "spent"):
				_device_told[str(device.id) + "spent"] = true
				_say("trade device %s: taken" % device.id)
			if device.spent or not device.offer.get("marks", false) or not device.ready_now():
				continue
			_trade_clock += delta
			if not _device_told.has(device):
				_device_told[device] = true
				_say("trade device %s: heading there" % device.id)
			if _trade_clock > TRADE_S:
				if _trade_clock < TRADE_S + delta * 2.0:
					_say("trade device %s: out of time" % device.id)
				return false
			var ball: Vector3 = _ball()
			var at: Vector3 = device.reach_point()
			_aim_for("trade device")
			if int(_trade_clock) % 10 == 0 and int(_trade_clock) != _trade_said:
				_trade_said = int(_trade_clock)
				_say("trade: %.0f m away, %.0f m above, route %d points, speed %.1f" % [ball.distance_to(at), at.y - ball.y, _route.size(), _speed().length()])
			if _route_for != str(device.id):
				_route_for = str(device.id)
				_route = _driver.graph_path(ball, at)
			while not _route.is_empty() and Vector2(ball.x - _route[0].x, ball.z - _route[0].z).length() < ROUTE_REACHED:
				_route.pop_front()
			if ball.distance_to(at) > TRADE_REACH:
				_toward(at if _route.is_empty() else _route[0], null, delta)
			else:
				_creep(at, ball, delta)
				_driver.source.hold["mount_held"] = true
				var interact = _game.world.get("interact")
				_press_gap -= delta
				if interact != null and interact.target == device and interact.hold_fraction() <= 0.0 and _press_gap <= 0.0:
					_press_gap = 0.8
					_driver.source.press["mount_pressed"] = true
			return true
	return false


func _ball() -> Vector3:
	return _game.player.ball_position()


func _speed() -> Vector3:
	return _game.player.planar_velocity()


func _shell() -> Redline:
	return _game.player.redline


func _warden_lives() -> bool:
	if not is_instance_valid(_game.flow.warden):
		return false
	var warden: Node3D = _game.flow.warden
	return not warden.call("is_dead")


func _group(named: StringName) -> Array[Node]:
	var game: Node = _game
	return game.get_tree().get_nodes_in_group(named)


func _aim_for(goal: String) -> void:
	_driver.set_goal(goal)


func _toward(point: Vector3, aim: Variant, delta: float, fight: Node3D = null, evade := true) -> void:
	_driver.act_toward(point, aim, delta, fight, evade)


func _say(line: String) -> void:
	print("self-play: hand %s (stage %d, %.0f s)" % [line, _game.run.stage, _game.run.stage_time])


func _creep(point: Vector3, ball: Vector3, delta: float) -> void:
	var to := Vector3(point.x - ball.x, 0.0, point.z - ball.z)
	var speed: float = _speed().length()
	_driver.look_at_point(ball, point, false, delta)
	var hold := {}
	if speed > BRAKE_ABOVE:
		hold["brake_held"] = true
	elif to.length() > 1.0:
		hold["move"] = _driver.world_to_stick(to.normalized())
	_driver.source.hold = hold
