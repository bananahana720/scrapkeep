extends "res://tools/rogue_film.gd"

# rogue_film.gd's ride, measured tick by tick from the moment the rogue has arrived until it leaves:
# what it does, whether a ball can roll to it, whether it is open, whether its mark's spot is in the
# picture, and what a press of the hook would take. Each stretch it stands out of reach is listed with its place.
#   -- --site=own --via=x,z;x,z --style=ram|pass --look=1 (the player keeps the lens on the machine) --trace=<file>

const BossSpot := preload("res://src/ui/boss_spot.gd")
const Augments := preload("res://src/movement/augments.gd")

var _trace: Array[String] = ["s,act,airborne,reachable,open,spot_in_picture,gap_m,aim_off_deg,hook,ball_mps,ring,x,z"]
var _ticks := {"fight": 0, "airborne": 0, "unreachable": 0, "open": 0, "open_seen": 0, "seen": 0}
# Unbroken ticks now and at the most: standing out of reach, and out of reach with the leaps between.
var _stand := Vector2i.ZERO
var _away := Vector2i.ZERO
var _reachable := false
var _stretch := {}
var _stretches: Array[String] = []
var _hook_takes := {}
var _hook_was := ""
var _lost: Array[String] = []
var _windups: Array[String] = []
var _winding := ""
var _wound := Vector2i.ZERO
# Ticks of wind-up by why the ring was not to be had: in all, with that as the only reason, and at a hand's speed.
var _short := {}
var _only := {}
var _why := {}
var _began := ""
var _hand := Vector2i.ZERO


func _initialize() -> void:
	_args["look"] = "0"
	_args["trace"] = ""
	super._initialize()


func _ride(way: Vector2, seconds: float) -> void:
	_note("map %s" % _game.ctx.terrain.map().park.map)
	physics_frame.connect(_probe)
	await super._ride(way, seconds)
	physics_frame.disconnect(_probe)
	_sum_up()


func _drive(heading: Vector3, dt: float) -> void:
	super._drive(heading, dt)
	var rogue = _game.world.rogue
	if String(_args.look) != "1" or not is_instance_valid(rogue) or not rogue.in_the_fight():
		return
	var to: Vector3 = rogue.global_position - _game.camera.cam.global_position
	_game.camera.yaw = atan2(-to.x, -to.z)
	_game.camera.pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _probe() -> void:
	var hz := float(Engine.physics_ticks_per_second)
	var rogue = _game.world.rogue
	if not _rec or not is_instance_valid(rogue) or not rogue.in_the_fight():
		return
	var ball: Vector3 = _game.player.ball_position()
	var airborne: bool = rogue.in_flight()
	# In the air it keeps the answer of the place it left.
	if not airborne:
		_reachable = rogue.ball_can_come(rogue.global_position, ball)
	var open: bool = rogue.is_weak()
	var cam: Camera3D = _game.camera.cam
	var spot: Vector3 = BossSpot.spot_of(rogue)
	var seen := not cam.is_position_behind(spot) and root.get_visible_rect().has_point(cam.unproject_position(spot))
	_ticks.fight += 1
	_ticks.airborne += int(airborne)
	_ticks.unreachable += int(not airborne and not _reachable)
	_ticks.open += int(open)
	_ticks.seen += int(seen)
	_ticks.open_seen += int(open and seen)
	_stand.x = _stand.x + 1 if not airborne and not _reachable else 0
	_stand.y = maxi(_stand.x, _stand.y)
	_away.x = _away.x + 1 if not _reachable else 0
	_away.y = maxi(_away.x, _away.y)
	if not airborne and not _reachable:
		if _stretch.is_empty():
			_stretch = {"from": _clock, "at": rogue.global_position, "ball": ball, "ticks": 0}
		_stretch.ticks += 1
	elif not _stretch.is_empty():
		_end_stretch("it leapt" if airborne else "a ball can come")
	var takes := _hook_takes_now(rogue)
	var off := rad_to_deg((-cam.global_basis.z).angle_to(rogue.global_position - cam.global_position))
	var gap := ball.distance_to(rogue.global_position)
	var act := String(rogue.Act.keys()[rogue.act]).to_lower()
	_hook_takes[takes] = int(_hook_takes.get(takes, 0)) + 1
	if _hook_was == "rogue" and takes != "rogue":
		_lost.append("%.2f s to %s (%s%s, %.0f m, %.0f deg off the aim)" % [_clock, takes, act, ", in the air" if airborne else "", gap, off])
	_hook_was = takes
	var ring: bool = rogue.has_method("ram_breaks") and rogue.ram_breaks()
	var winding := act if act == "cast" or act == "lift" else ""
	if winding != _winding and _winding != "":
		_end_windup()
	_winding = winding
	_wound += Vector2i(int(ring), int(winding != ""))
	if winding != "":
		if _began == "":
			_began = "%.0f m off at %.0f m/s" % [gap, _speed()]
		var short: PackedStringArray = rogue.ram_shortfalls(true)
		for reason in short:
			_short[reason] = int(_short.get(reason, 0)) + 1
			_why[reason] = int(_why.get(reason, 0)) + 1
		if short.size() == 1:
			_only[short[0]] = int(_only.get(short[0], 0)) + 1
		if _speed() >= 12.0 and _speed() <= 25.0:
			_hand += Vector2i(int(ring), 1)
	_trace.append("%.2f,%s,%d,%d,%d,%d,%.1f,%.0f,%s,%.1f,%d,%.1f,%.1f" % [_clock, act, int(airborne), int(_reachable), int(open), int(seen), gap, off, takes, _speed(), int(ring),
		rogue.global_position.x, rogue.global_position.z])


func _end_windup() -> void:
	var hz := float(Engine.physics_ticks_per_second)
	_windups.append("%s %.1f of %.1f s, began %s; %s" % [_winding, _wound.x / hz, _wound.y / hz, _began, _seconds(_why)])
	_wound = Vector2i.ZERO
	_why = {}
	_began = ""


func _seconds(ticks: Dictionary) -> String:
	var said: Array[String] = []
	for reason in ticks:
		said.append("%s %.2f s" % [reason, ticks[reason] / float(Engine.physics_ticks_per_second)])
	return ", ".join(said) if not said.is_empty() else "nothing short"


func _end_stretch(how: String) -> void:
	var at: Vector3 = _stretch.at
	var ball: Vector3 = _stretch.ball
	_stretches.append("%.1f s from %.2f s at x %.0f z %.0f (height %.0f), the ball at x %.0f z %.0f (height %.0f); ended: %s" % [
		_stretch.ticks / float(Engine.physics_ticks_per_second), _stretch.from, at.x, at.z, at.y, ball.x, ball.z, ball.y, how])
	_stretch = {}


func _hook_takes_now(rogue: Node3D) -> String:
	var aim: Dictionary = _game.player.kit.aim
	var body = aim.get("body")
	if is_instance_valid(body):
		if body == rogue:
			return "rogue"
		var kind = body.get("kind")
		return String(kind) if kind != null else "a post or handle"
	if aim.get("hook_point", false):
		return "a post or handle"
	return "nothing" if int(aim.get("state", Augments.AIM_NONE)) == Augments.AIM_NONE else "rock or wall"


func _sum_up() -> void:
	var hz := float(Engine.physics_ticks_per_second)
	var of := maxf(_ticks.fight, 1.0)
	_note("FIGHT %.1f s: in the air %.0f %%, STANDS OUT OF REACH %.0f %%, longest %.1f s (%.1f s with the leaps between)" % [
		_ticks.fight / hz, 100.0 * _ticks.airborne / of, 100.0 * _ticks.unreachable / of, _stand.y / hz, _away.y / hz])
	if not _stretch.is_empty():
		_end_stretch("the ride ended")
	_note("AWAY %d stretches" % _stretches.size())
	for line in _stretches:
		_note("  away " + line)
	_note("MARK open %.0f %%, spot in the picture %.0f %%, open and in the picture %.0f %%" % [
		100.0 * _ticks.open / of, 100.0 * _ticks.seen / of, 100.0 * _ticks.open_seen / of])
	var shares: Array[String] = []
	for name in _hook_takes:
		shares.append("%s %.0f %%" % [name, 100.0 * _hook_takes[name] / of])
	if _winding != "":
		_end_windup()
	_note("RING %d wind-ups" % _windups.size())
	for line in _windups:
		_note("  RING " + line)
	_note("RING short by: %s. As the only reason: %s. Ball at 12 to 25 m/s: on %.2f of %.2f s" % [
		_seconds(_short), _seconds(_only), _hand.x / hz, _hand.y / hz])
	_note("HOOK would take: %s; left the rogue %d times" % [", ".join(shares), _lost.size()])
	for line in _lost.slice(0, 12):
		_note("  lost at " + line)
	if String(_args.trace) != "":
		FileAccess.open(_args.trace, FileAccess.WRITE).store_string("\n".join(_trace) + "\n")
