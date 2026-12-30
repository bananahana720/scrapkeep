extends RefCounted

# The first piece teaches the shadow. From the second piece on, one rock leads the ball.
# While the first piece stands no rock lands on a ramp: a player who is still finding out what the skip is for is not
# thrown off the way to it.
# While the Warden is open the rocks land beside the ball's way to it, never on it.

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
const DROP := 34.0
const SHOVE := 4.0
# How high the middle of a load is when it lands.
const SITS := 0.9
const REST := 2.5
const RETRY := 0.1
const GAP := {Hoist.Phase.SKIP: 6.0, Hoist.Phase.SWARM: 5.0, Hoist.Phase.PROP: 2.75}
const FACT := "hoist_ore"
const CREAK := "hoist_creak"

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
	_wait = minf(_wait, WARN)


func step(delta: float, active: bool, phase: int) -> void:
	for fall: Dictionary in falls.duplicate():
		_step_fall(fall, delta)
	if not active or not GAP.has(phase):
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = GAP[phase]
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


func _place(at: Vector3, phase: int) -> Vector3:
	return _rig.beside_ramps(at, OFF_RAMP) if phase == Hoist.Phase.SKIP else at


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
