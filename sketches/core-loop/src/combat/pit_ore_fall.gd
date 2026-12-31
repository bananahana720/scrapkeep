extends RefCounted

# The first piece teaches the shadow. From the second piece on, one rock leads the ball.
# While the first piece stands no rock lands on a ramp: a player who is still finding out what the skip is for is not
# thrown off the way to it.
# While the Warden is open the rocks land beside the ball's way to it, never on it.
# From the second piece on the roof calls a phrase, the same one every time for the pieces that are left: where the ball
# is going and one side of it, then the other side, then both sides at once (hold the line). The second call always
# has a load that hangs on its rope for a moment: shoot it there and the rest of the phrase stays up.
# When he shuts again the roof comes down round him. The way straight on is free, staying is not.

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
# The quiet between two phrases, and how much longer it is once the hanging load is shot.
const GAP := {Hoist.Phase.SKIP: 6.0, Hoist.Phase.SWARM: 4.4, Hoist.Phase.PROP: 2.8}
const EARNED := 3.0
# Calls: seconds to the next one, then what falls.
const AHEAD := 1
const LEFT := 2
const RIGHT := 4
const HUNG := 8
const TWO_WAY := [[1.25, AHEAD | LEFT], [0.0, HUNG | RIGHT]]
const HOLD_LINE := [[1.0, AHEAD | LEFT], [1.0, HUNG | RIGHT], [1.2, LEFT | RIGHT], [0.0, AHEAD]]
const LAST := [[0.8, AHEAD | LEFT], [0.8, HUNG | RIGHT], [0.8, LEFT | RIGHT], [0.8, AHEAD | LEFT], [0.0, AHEAD]]
# A hanging load drops to HANGS_AT, jerks and swings on its rope there, and lets go. The shares are of its warning.
const HUNG_WARN := 1.5
const HANGS_AT := 9.0
const HANGS_FROM := 0.24
const HANGS_TO := 0.62
const JERK := 1.6
const SWING := 0.35
# A short pendulum under the pull this game falls with: about 1.4 s there and back.
const SWAY := 7.0
const TILT := 0.06
const TIP := 0.5
# A rope that lets go is up and out of the picture this soon.
const WHIP_S := 0.9
# How near to a hanging load a shot has to pass.
const SHOT_REACH := 3.0
# The three loads round a Warden that has shut stand this far from him.
const ROUND_HIM := 7.5
const FACT := "hoist_ore"
const CREAK := "hoist_creak"
const TWANG := "hoist_ore_hung"

var falls: Array = []
var landed := 0
var hits := 0
var shot_down := 0

var _rig
var _warden
var _wait := 4.0
var _side := 1.0
var _taught := false
var _call := 0
# How many pieces the Warden has left. The fight says so.
var pieces := 4
var _was_open := false
var _opened_late := false
var _warning := Look.ore_warning()


func _init(rig, warden) -> void:
	_rig = rig
	_warden = warden


# A slam brings the next phrase early, once the ball has had time to leave the skip. A phrase under way keeps its beat.
func shake() -> void:
	if _call == 0:
		_wait = minf(_wait, WARN)


func step(delta: float, active: bool, phase: int) -> void:
	for fall: Dictionary in falls.duplicate():
		_step_fall(fall, delta)
	if not active or not GAP.has(phase):
		_call = 0
		return
	_read_guard(phase)
	_wait -= delta
	if _wait <= 0.0:
		_loose(phase)


func clear() -> void:
	for fall: Dictionary in falls:
		_drop_nodes(fall)
	falls.clear()
	_call = 0


# The load that hangs within a player's reach, or an empty dictionary.
func hanging() -> Dictionary:
	for fall: Dictionary in falls:
		if fall["hung"] and not fall["down"]:
			return {"at": fall["rock"].global_position, "age": fall["age"]}
	return {}


# Whether the roof is in the middle of a phrase or something of it is still on its way down.
func calling() -> bool:
	return _call > 0 or falls.any(func(fall: Dictionary) -> bool: return not fall["down"])


# A player's shot from one point to another. One that passes the hanging load, or bursts under it, breaks it up there.
func shot(_weapon: String, from: Vector3, to: Vector3) -> void:
	for fall: Dictionary in falls:
		if not fall["hung"] or fall["down"]:
			continue
		var load_at: Vector3 = fall["rock"].global_position
		var near := Geometry3D.get_closest_point_to_segment(load_at, from, to).distance_to(load_at) <= SHOT_REACH
		if near or to.distance_to(fall["at"]) <= RADIUS:
			shot_down += 1
			_break_up(fall)
			_call = 0
			_wait = GAP[Hoist.Phase.SWARM] + EARNED
			return


# Opening him stops the phrase and takes away what would still land on the way to him.
func _read_guard(phase: int) -> void:
	var open := _open()
	if open and not _was_open:
		_call = 0
		_opened_late = phase != Hoist.Phase.SKIP
		var ball := _ball()
		for fall: Dictionary in falls:
			var at: Vector3 = fall["at"]
			var off := Geometry3D.get_closest_point_to_segment(at, ball, _warden.global_position) - at
			if not fall["down"] and off.slide(Vector3.UP).length() < RADIUS + 1.0:
				_break_up(fall)
	elif _was_open and not open and _opened_late:
		_come_down_round_him()
		_call = 0
		_wait = maxf(GAP[phase], LEAD + 1.0)
	_was_open = open


func _come_down_round_him() -> void:
	var middle: Vector3 = _rig.global_position
	for k in 3:
		var at := middle - _heading().rotated(Vector3.UP, TAU * k / 3.0) * ROUND_HIM
		if _unmarked(at):
			_mark(at, LEAD)
	_creak(middle)


func _open() -> bool:
	return _warden.staggered()


func _ball() -> Vector3:
	return _warden.target.ball_position()


func _run() -> Vector3:
	return _warden.target.planar_velocity()


func _heading() -> Vector3:
	var run := _run()
	return run.normalized() if run.length() > 0.01 else Vector3.FORWARD


func _phrase(phase: int) -> Array:
	if phase == Hoist.Phase.PROP:
		return LAST
	return TWO_WAY if pieces > 2 else HOLD_LINE


func _loose(phase: int) -> void:
	var ball := _ball()
	var run := _run()
	_wait = GAP[phase]
	_side = -_side
	if _open():
		var warn := WARN if phase == Hoist.Phase.SKIP else LEAD
		_beside_the_way(ball, run.length() * warn, phase, warn)
		return
	if phase == Hoist.Phase.SKIP:
		_first_piece(ball, run)
		return
	var phrase := _phrase(phase)
	var falling: int = phrase[_call][1]
	var aim := ball + run * LEAD
	if _call == 0 and not _unmarked(aim):
		_wait = RETRY
		return
	if falling & AHEAD and _unmarked(aim):
		_mark(aim, LEAD)
	elif falling & HUNG:
		var under := ball + run * HUNG_WARN
		if _unmarked(under):
			_mark(under, HUNG_WARN, true)
			_twang(under)
	var across := _heading().cross(Vector3.UP) * BESIDE
	for side: Array in [[LEFT, -1.0], [RIGHT, 1.0]]:
		var beside: Vector3 = aim + across * side[1]
		if falling & side[0] and _unmarked(beside):
			_mark(beside, LEAD)
			# The side that closes is the side that creaks.
			_creak(beside)
	_taught = true
	_call += 1
	if _call < phrase.size():
		_wait = phrase[_call - 1][0]
	else:
		_call = 0


func _first_piece(ball: Vector3, run: Vector3) -> void:
	var aim := ball + run * WARN
	# The very first load drops on the ball, to teach the shadow. Every one after it drops where the ball is going.
	var first := _place(aim if _taught else ball, Hoist.Phase.SKIP)
	# One place, one red mark: a rock waits for the mark that is there to go.
	if not _unmarked(first):
		_wait = RETRY
		return
	_mark(first, WARN)
	_taught = true
	var across := _heading().cross(Vector3.UP) * BESIDE * _side
	for spot: Vector3 in [aim + across, aim - across]:
		var beside := _place(spot, Hoist.Phase.SKIP)
		if _unmarked(beside):
			_mark(beside, WARN)
			break
	_creak(ball)


func _creak(at: Vector3) -> void:
	if _warden.fleet != null:
		_warden.fleet.events().world_fact.emit(CREAK, at)


func _twang(at: Vector3) -> void:
	if _warden.fleet != null:
		_warden.fleet.events().world_fact.emit(TWANG, at)


func _boom(at: Vector3) -> void:
	if _warden.fleet != null:
		_warden.fleet.events().world_fact.emit(FACT, at)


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
	_creak(ball)


func _place(at: Vector3, phase: int) -> Vector3:
	return _rig.beside_ramps(at, OFF_RAMP) if phase == Hoist.Phase.SKIP else at


func _unmarked(at: Vector3) -> bool:
	for mark in _rig.get_tree().get_nodes_in_group(Threat.GROUP):
		if mark is Telegraph and not mark.is_queued_for_deletion() and mark.gap_to(at) < RADIUS:
			return false
	return true


func _mark(at: Vector3, warn: float, hung := false) -> void:
	var up: float = _rig.ground.height(at.x, at.z)
	var ring: Node3D = Telegraph.secondary_ring(_rig.get_parent(), _rig.ground, Threat.Type.INSTANT, Vector3(at.x, up, at.z), RADIUS, warn)
	ring.struck_by = _warden.kind
	ring.tall = true  # The rock falls from above.
	var cue := Look.view(_warning, null, Vector3.UP * 3.0)
	cue.name = "OreWarning"
	cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(cue)
	var rock: Node3D = _rig.make_load(hung)
	rock.global_position = Vector3(at.x, up + DROP, at.z)
	falls.append({"hung": hung, "at": Vector3(at.x, up, at.z), "age": 0.0, "warn": warn, "ring": ring, "cue": cue, "rock": rock, "down": false})


func _step_fall(fall: Dictionary, delta: float) -> void:
	fall["age"] += delta
	var share := clampf(float(fall["age"]) / fall["warn"], 0.0, 1.0)
	if is_instance_valid(fall["rock"]):
		fall["rock"].global_position.y = fall["at"].y + SITS + _height(share, fall["hung"])
	if is_instance_valid(fall["ring"]):
		fall["ring"].set_progress(share)
		fall["cue"].position.y = lerpf(3.0, 1.0, share)
		fall["cue"].visible = share < 0.85
	if fall["hung"]:
		_swing(fall, share)
	if not fall["down"] and share >= 1.0:
		fall["down"] = true
		_land(fall)
	if fall["age"] >= fall["warn"] + REST:
		_drop_nodes(fall)
		falls.erase(fall)


static func _height(share: float, hung: bool) -> float:
	if not hung:
		return DROP * (1.0 - share * share)
	if share < HANGS_FROM:
		var run := share / HANGS_FROM
		return lerpf(DROP, HANGS_AT, run * run)
	var since := (share - HANGS_FROM) / (HANGS_TO - HANGS_FROM)
	# The rope goes taut: down past its place, up over it, and still.
	var jerk := -JERK * sin(since * TAU) * exp(-3.0 * since) if since < 1.0 else 0.0
	var let_go := maxf(0.0, (share - HANGS_TO) / (1.0 - HANGS_TO))
	return HANGS_AT * (1.0 - let_go * let_go) + jerk


# The load swings on its rope, then tips over as it falls.
func _swing(fall: Dictionary, share: float) -> void:
	if fall["down"] or not is_instance_valid(fall["rock"]):
		return
	var since := maxf(0.0, share - HANGS_FROM)
	var rock: Node3D = fall["rock"]
	var at: Vector3 = fall["at"]
	rock.global_position.x = at.x + SWING * sin(since * SWAY)
	rock.rotation = Vector3(0.0, 0.0, TILT * sin(since * SWAY) + TIP * maxf(0.0, share - HANGS_TO) / (1.0 - HANGS_TO))
	if share >= HANGS_TO:
		_free_rope(rock)


func _free_rope(rock: Node3D) -> void:
	var rope := rock.get_node_or_null("Rope") as Node3D
	if rope == null:
		return
	rope.reparent(rock.get_parent())
	var whip := rope.create_tween()
	var up := whip.tween_property(rope, "position:y", rope.position.y + Look.HANG_ROPE, WHIP_S)
	var _eased := up.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var _gone := whip.tween_callback(rope.queue_free)


# Broken up in the air: it lands nowhere and its mark goes with it.
func _break_up(fall: Dictionary) -> void:
	fall["down"] = true
	_burst(fall)
	_boom(fall["rock"].global_position)


# A boulder pushes along the ball's own line, never against it.
static func rock_push(dir: Vector3) -> Vector3:
	return dir * SHOVE


func _land(fall: Dictionary) -> void:
	landed += 1
	var ring: Telegraph = fall["ring"]
	if ring.contains(_ball()) and _warden.deal_big_hit(rock_push(_run().normalized())):
		hits += 1
	_burst(fall)
	_boom(fall["at"])


# The mark goes and the load breaks up where it is.
func _burst(fall: Dictionary) -> void:
	_drop(fall, "ring")
	_free_rope(fall["rock"])
	_rig.shatter_rock(fall["rock"])


func _drop_nodes(fall: Dictionary) -> void:
	_drop(fall, "ring")
	_drop(fall, "rock")


func _drop(fall: Dictionary, key: String) -> void:
	if is_instance_valid(fall[key]):
		fall[key].queue_free()
