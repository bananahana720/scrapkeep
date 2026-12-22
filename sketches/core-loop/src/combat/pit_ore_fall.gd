extends RefCounted

# Ore shaken loose from the headframe. A shadow grows for a second, then a boulder lands on it.
# One lands where the ball is now and one beside its path, so a ball that keeps rolling is never under either.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")

const WARN := 1.0
const RADIUS := 5.0
const BESIDE := 9.5
const DROP := 34.0
const SHOVE := 4.0
const ROCK := 2.2
const REST := 2.5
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
		_loose()


func clear() -> void:
	for fall: Dictionary in falls:
		_drop_nodes(fall)
	falls.clear()


func _loose() -> void:
	var target = _warden.target
	var ball: Vector3 = target.ball_position()
	var run: Vector3 = target.planar_velocity()
	var ahead := run.normalized() if run.length() > 1.0 else Vector3.FORWARD
	_side = -_side
	_mark(ball)
	_mark(ball + run * WARN + ahead.cross(Vector3.UP) * BESIDE * _side)
	_fact(CREAK, ball)


func _mark(at: Vector3) -> void:
	var up: float = _rig.ground.height(at.x, at.z)
	var ring: Node3D = Telegraph.ring(_rig.get_parent(), _rig.ground, Threat.Type.INSTANT, Vector3(at.x, up, at.z), RADIUS)
	ring.tall = true  # The rock falls from above.
	var rock: Node3D = _rig.make_rock(ROCK)
	rock.global_position = Vector3(at.x, up + DROP, at.z)
	falls.append({"at": Vector3(at.x, up, at.z), "age": 0.0, "ring": ring, "rock": rock, "down": false})


func _step_fall(fall: Dictionary, delta: float) -> void:
	fall["age"] += delta
	var share := clampf(float(fall["age"]) / WARN, 0.0, 1.0)
	if is_instance_valid(fall["rock"]):
		fall["rock"].global_position.y = fall["at"].y + ROCK * 0.4 + DROP * (1.0 - share * share)
	if is_instance_valid(fall["ring"]):
		fall["ring"].set_progress(share)
	if not fall["down"] and share >= 1.0:
		fall["down"] = true
		_land(fall)
	if fall["age"] >= WARN + REST:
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
			hits += 1
			_warden.deal_big_hit(rock_push(target.planar_velocity().normalized()))
		fall["ring"].queue_free()
	_rig.shatter_rock(fall["rock"])
	_fact(FACT, fall["at"])


func _drop_nodes(fall: Dictionary) -> void:
	for key in ["ring", "rock"]:
		if is_instance_valid(fall[key]):
			fall[key].queue_free()


func _fact(kind: String, at: Vector3) -> void:
	if _warden.fleet != null:
		_warden.fleet.events().world_fact.emit(kind, at)
