extends RefCounted

# The first piece teaches the shadow. From the second piece on, one rock leads the ball.
# While the first piece stands no rock lands on a ramp: a player who is still finding out what the skip is for is not
# thrown off the way to it.
# While the Warden is open the rocks land beside the ball's way to it, never on it.
# While there is something to strike, the open Warden or the props, the way from the ball to it is free of rocks, and so
# is the place round it. They fall beside it.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")

const WARN := 1.0
const LEAD := 1.2
const RADIUS := 5.0
const BESIDE := 2.0 * RADIUS + 0.5
# How far the middle of a load stays from the edge of a ramp while the first piece stands.
const OFF_RAMP := RADIUS + 2.0
# While there is a way to keep free: how far the edge of a new mark stays from it, and how near the way may come to
# one that lies there before the mark goes and its rock breaks up in the air.
const ASIDE := 8.0
const KEEPS := 4.0
const DROP := 34.0
const SHOVE := 4.0
# How high the middle of a load is when it lands.
const SITS := 0.9
const REST := 2.5
const RETRY := 0.1
# So long after a slam the next fall is called.
const SHAKEN := 0.6
const MADE_UP := 0.6
const GAP := {Hoist.Phase.SKIP: 6.0, Hoist.Phase.SWARM: 5.0, Hoist.Phase.PROP: 2.75}
const FACT := "hoist_ore"
const CREAK := "hoist_creak"

# The ramps are free of rocks: the plate on one is to be slammed, or has been a moment ago.
var spares_ramps := false
var falls: Array = []
var landed := 0
var hits := 0

var _rig
var _warden
var _wait := 4.0
var _side := 1.0
var _taught := false
var _warning := Look.ore_warning()


func _init(rig, warden) -> void:
	_rig = rig
	_warden = warden


# A slam brings the next fall early, once the ball has had time to leave the skip.
func shake() -> void:
	wait_at_most(SHAKEN)


func wait_at_most(seconds: float) -> void:
	_wait = minf(_wait, seconds)


# `core` is what the ball should go for now, INF for nothing.
func step(delta: float, active: bool, phase: int, core := Vector3.INF) -> void:
	if core.is_finite():
		_free_way(core)
	if spares_ramps:
		_free_ramps()
	for fall: Dictionary in falls.duplicate():
		_step_fall(fall, delta)
	if not active or not GAP.has(phase):
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = GAP[phase]
		if core.is_finite():
			_loose_aside(core, phase)
		else:
			_loose(phase)


func clear() -> void:
	for fall: Dictionary in falls:
		_drop_nodes(fall)
	falls.clear()


func _loose(phase: int) -> void:
	var target = _warden.target
	var ball: Vector3 = target.ball_position()
	var run: Vector3 = target.planar_velocity()
	var ahead := run.normalized() if run.length() > 0.01 else Vector3.FORWARD
	_side = -_side
	var warn := WARN if phase == Hoist.Phase.SKIP else LEAD
	if _warden.staggered():
		_beside_the_way(ball, run.length() * warn, phase, warn)
		return
	var aim := ball + run * warn
	# The very first piece drops on the ball, to teach the shadow. Every one after it drops where the ball is going.
	var first := _place(aim if _taught else ball, phase)
	# One place, one red mark: a rock waits for the mark that is there to go.
	if not _unmarked(first):
		_wait = RETRY
		return
	_mark(first, warn)
	_taught = true
	var across := ahead.cross(Vector3.UP) * BESIDE * _side
	for spot: Vector3 in [aim + across, aim - across]:
		var beside := _place(spot, phase)
		if _unmarked(beside):
			_mark(beside, warn)
			break
	if _warden.fleet != null:
		_warden.fleet.events().world_fact.emit(CREAK, ball)


# One rock on each side of the straight way from the ball to the open Warden, as far along as the ball will be by then.
func _beside_the_way(ball: Vector3, along: float, phase: int, warn: float) -> void:
	var way: Vector3 = (_warden.global_position - ball).slide(Vector3.UP)
	var ahead := way.normalized() if way.length() > 0.01 else Vector3.FORWARD
	var aim := ball + ahead * minf(along, way.length())
	var across := ahead.cross(Vector3.UP) * BESIDE * _side
	for spot: Vector3 in [aim + across, aim - across]:
		var beside := _place(spot, phase)
		if _unmarked(beside):
			_mark(beside, warn)
	if _warden.fleet != null:
		_warden.fleet.events().world_fact.emit(CREAK, ball)


# One rock beside the ball, by turns to either hand, or behind it, where the way to `core` stays free.
func _loose_aside(core: Vector3, phase: int) -> void:
	var ball: Vector3 = _warden.target.ball_position()
	var way := Vector3(core.x - ball.x, 0.0, core.z - ball.z)
	way = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	_side = -_side
	var off := RADIUS + ASIDE + 0.5
	var across := way.cross(Vector3.UP) * off * _side
	for spot: Vector3 in [ball + across, ball - across, ball - way * off, core + across, core - across]:
		var at := _place(spot, phase)
		if way_gap(at, ball, core) >= ASIDE and _unmarked(at):
			_mark(at, LEAD)
			return
	_wait = RETRY


# How far the edge of a mark at `at` is from the straight way between ball and core.
static func way_gap(at: Vector3, ball: Vector3, core: Vector3) -> float:
	var near := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), Vector2(ball.x, ball.z), Vector2(core.x, core.z))
	return near.distance_to(Vector2(at.x, at.z)) - RADIUS


func _free_way(core: Vector3) -> void:
	var ball: Vector3 = _warden.target.ball_position()
	for fall: Dictionary in falls.duplicate():
		if not fall["down"] and way_gap(fall["at"], ball, core) < KEEPS:
			_break_up(fall)


# One that made way is made up for, so that the rocks never fall silent.
func _break_up(fall: Dictionary) -> void:
	_rig.shatter_rock(fall["rock"])
	_drop_nodes(fall)
	falls.erase(fall)
	_wait = minf(_wait, MADE_UP)


# What still hangs over a ramp when its plate is called breaks up in the air.
func _free_ramps() -> void:
	for fall: Dictionary in falls.duplicate():
		if not fall["down"] and _rig.beside_ramps(fall["at"], RADIUS) != fall["at"]:
			_break_up(fall)


func _place(at: Vector3, phase: int) -> Vector3:
	return _rig.beside_ramps(at, OFF_RAMP) if phase == Hoist.Phase.SKIP or spares_ramps else at


func _unmarked(at: Vector3) -> bool:
	for mark in _rig.get_tree().get_nodes_in_group(Threat.GROUP):
		if mark is Telegraph and not mark.is_queued_for_deletion() and mark.gap_to(at) < RADIUS:
			return false
	return true


func _mark(at: Vector3, warn: float) -> void:
	var up: float = _rig.ground.height(at.x, at.z)
	var ring: Node3D = Telegraph.secondary_ring(_rig.get_parent(), _rig.ground, Threat.Type.INSTANT, Vector3(at.x, up, at.z), RADIUS, warn)
	ring.struck_by = _warden.kind
	ring.tall = true  # The rock falls from above.
	var cue := Look.view(_warning, null, Vector3.UP * 3.0)
	cue.name = "OreWarning"
	cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(cue)
	var rock: Node3D = _rig.make_load()
	rock.global_position = Vector3(at.x, up + DROP, at.z)
	falls.append({"at": Vector3(at.x, up, at.z), "age": 0.0, "warn": warn, "ring": ring, "cue": cue, "rock": rock, "down": false})


func _step_fall(fall: Dictionary, delta: float) -> void:
	fall["age"] += delta
	var share := clampf(float(fall["age"]) / fall["warn"], 0.0, 1.0)
	if is_instance_valid(fall["rock"]):
		fall["rock"].global_position.y = fall["at"].y + SITS + DROP * (1.0 - share * share)
	if is_instance_valid(fall["ring"]):
		fall["ring"].set_progress(share)
		fall["cue"].position.y = lerpf(3.0, 1.0, share)
		fall["cue"].visible = share < 0.85
	if not fall["down"] and share >= 1.0:
		fall["down"] = true
		_land(fall)
	if fall["age"] >= fall["warn"] + REST:
		_drop_nodes(fall)
		falls.erase(fall)


# A boulder pushes along the ball's own line, never against it.
static func rock_push(dir: Vector3) -> Vector3:
	return dir * SHOVE


func _land(fall: Dictionary) -> void:
	landed += 1
	var target = _warden.target
	if is_instance_valid(fall["ring"]):
		if fall["ring"].contains(target.ball_position()):
			var run: Vector3 = target.planar_velocity()
			if _warden.deal_big_hit(rock_push(run.normalized())):
				hits += 1
		fall["ring"].queue_free()
	_rig.shatter_rock(fall["rock"])
	if _warden.fleet != null:
		_warden.fleet.events().world_fact.emit(FACT, fall["at"])


func _drop_nodes(fall: Dictionary) -> void:
	for key in ["ring", "rock"]:
		if is_instance_valid(fall[key]):
			fall[key].queue_free()
