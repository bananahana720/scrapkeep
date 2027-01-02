extends "res://tools/moves_robot.gd"

# The fighting robot with Tally and a crew (combat/tally_crew.gd). It asks whether leading the helpers pays; no test judges by it.
#   CREW=0 today's Tally, 1 a crew on orders.
#   TACTIC=commands rolls to where the crowd stands between it and a helper, and calls on the beat. TACTIC=ignores rams and throws and never calls. TACTIC=mashes tags and whistles all the time.
# A helper that comes home can be thrown again, so a call home counts one more than a tag.
# Start it as moves_robot.gd, with PILOT=<Tally's place>.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const LINE_M := 2.6
const CALL_GAP_S := 0.35
const SHOT_GAP_S := 0.45
const PATIENT_S := 2.0
const WORTH_IT := 2
const CROWD_M := 35.0
const BEHIND_M := 9.0

var tactic := ""
var version := 0
var crew: Object
var _shot_s := 0.0
var _call_s := 0.0
var _up_s := 0.0
var _raised := 0
var _speed_sum := 0.0
var _seen_ids := {}


func _enter() -> void:
	tactic = setting("TACTIC", "commands")
	version = int(setting("CREW", "1"))
	await super()
	ctx.tuning.set_value("crew", float(version))
	crew = ctx.spawner.crew
	crew.share = float(setting("SHARE", str(crew.share)))


func _physics_process(delta: float) -> bool:
	var out := super(delta)
	if not ready or out or version == 0 or crew == null:
		return out
	_shot_s += delta
	_call_s += delta
	_speed_sum += ball.planar_velocity().length()
	var units: Array = ctx.spawner.ally_husks.husks
	for unit: Node3D in units:
		if not _seen_ids.has(unit.get_instance_id()):
			_seen_ids[unit.get_instance_id()] = true
			_raised += 1
	_up_s += delta * units.size()
	var rings: bool = ctx.spawner.machine_throw.ringing != null
	src.press.erase("special_pressed")
	if not rings:
		src.press.erase("fire_pressed")
	if tactic == "commands":
		_commands(units, rings)
	elif tactic == "mashes":
		if not rings and _shot_s > SHOT_GAP_S:
			_shoots(_nearest())
		if _call_s > CALL_GAP_S and not units.is_empty():
			_calls_home()
	return out


func _shoots(at: Node3D) -> void:
	if at == null:
		return
	var to := at.global_position - ball.ball_position()
	camera.yaw = atan2(-to.x, -to.z)
	src.press["fire_pressed"] = true
	_shot_s = 0.0


func _calls_home() -> void:
	src.press["harpoon_pressed"] = true
	_call_s = 0.0


func _nearest() -> Node3D:
	var best: Node3D = null
	var least := INF
	for foe in _others():
		var far := foe.global_position.distance_to(ball.ball_position())
		if far < least:
			least = far
			best = foe
	return best


# How many stand on the way.
func _on_line(from: Vector3, to: Vector3) -> int:
	return get_nodes_in_group("enemy").filter(func(foe: Node3D) -> bool:
		if foe.is_dead():
			return false
		var at := Geometry3D.get_closest_point_to_segment(foe.global_position.slide(Vector3.UP), from.slide(Vector3.UP), to.slide(Vector3.UP))
		return at.distance_to(foe.global_position.slide(Vector3.UP)) < LINE_M and at.distance_to(from.slide(Vector3.UP)) > 2.0).size()


func _commands(units: Array, rings: bool) -> void:
	var waiting := units.filter(func(unit: Node3D) -> bool: return not unit.in_hand and not crew.is_running(unit) and unit.age > 0.3)
	var here := ball.ball_position() + ball.planar_velocity() * 0.4
	var home := 0
	var patient := true
	for unit: Node3D in waiting:
		home += _on_line(unit.global_position, here)
		patient = patient and unit.age < PATIENT_S
	var best := _nearest()
	var most := 0
	for foe in _others():
		var many := 0
		for unit: Node3D in waiting:
			many += _on_line(unit.global_position, foe.global_position)
		if many > most:
			most = many
			best = foe
	var wants := WORTH_IT if patient else 1
	if not rings and not waiting.is_empty():
		_gets_behind_them(waiting[0].global_position)
	if MusicBeat.on_time() and _call_s > CALL_GAP_S and home >= wants and home + 1 >= most:
		_calls_home()
	elif not rings and _shot_s > SHOT_GAP_S and not waiting.is_empty() and MusicBeat.on_time() and most >= 1:
		_shoots(best)


# Through the crowd to its far side, seen from the helper.
func _gets_behind_them(helper: Vector3) -> void:
	var centre := Vector3.ZERO
	var near := 0
	for foe in _others():
		if foe.global_position.distance_to(helper) < CROWD_M:
			centre += foe.global_position
			near += 1
	if near == 0:
		return
	centre /= near
	var place := centre + (centre - helper).slide(Vector3.UP).normalized() * BEHIND_M
	var to := (place - ball.ball_position()).slide(Vector3.UP)
	if to.length() > 3.0:
		_push(to.normalized(), false)


func _report() -> void:
	super()
	print("CREW %d %s seed %s stage %s: beaten %d, hurt %.0f, raised %d, %.0f s up, calls %d, on the beat %d, struck %d, came home %d, %.1f m/s" % [
		version, tactic, setting("SEED", "1"), setting("STAGE", "1"), beaten, hurt, _raised, _up_s, crew.calls if crew != null else 0, crew.calls_on_beat if crew != null else 0,
		crew.struck if crew != null else 0, crew.homes if crew != null else 0, rolled_m / clock])
