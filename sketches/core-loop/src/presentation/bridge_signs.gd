extends Node3D

# What a rider in the canyon sees of the near half of the bridge without looking round: chips and dust trickle off the
# spans that still stand over the way ahead while it groans and falls, and the dust of its landing rolls past the ball
# from where it came down. Nothing here touches the ball.

const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")

# The beams the chips come off, under the floor of the trough.
const BEAMS_M := 1.7
# Each trickle: how far ahead of the ball, and how far to the side of the trough's middle.
const TRICKLES: Array[Vector2] = [Vector2(7.0, -3.5), Vector2(11.0, 3.0), Vector2(15.0, -0.5)]
# A chip takes about this long to come down to the ball's height, so it leaves the beam that much further ahead.
const CHIP_FALLS_S := 0.8
const TRICKLE_MOST_M := 30.0
# The front of the cloud after a time: this far in the end, most of it in the first seconds.
const CLOUD_REACH_M := 80.0
const CLOUD_SLOWS_S := 1.5
const CLOUD_FOR_S := 3.6
const CLOUD_UP_M := 1.5
# Beside the ball on both hands, so that it never lies over the way. The middle one stays behind.
const LANES_M: Array[float] = [-12.0, 0.0, 12.0]
const MIDDLE_BACK_M := 14.0
# The last puffs live this long after their place has stopped.
const FADES_S := 2.6

var _trough: Trough
var _trickles: Array[Node3D] = []
var _clouds: Array[Node3D] = []
var _idle_s: Dictionary[Node3D, float] = {}
var _way := Vector3.ZERO


func setup(of: Trough) -> void:
	name = "BridgeSigns"
	_trough = of
	for i in TRICKLES.size():
		_trickles.append(_anchor("dig_ledge"))
	for i in LANES_M.size():
		_clouds.append(_anchor("spill_bridge"))


# An idle anchor is hidden: a visible one takes a place from the few that may spray at once.
func _anchor(set_id: String) -> Node3D:
	var out := Anchor.make(set_id)
	add_child(out)
	out.set_level(0.0, true)
	out.visible = false
	_idle_s[out] = INF
	return out


# For one drawn frame. `landed_s` is how long the near half has lain at `lies`, or below 0. `ride` may be null.
func show_signs(ride: TroughRide, ball: Vector3, velocity: Vector3, looks: Vector3, lies: Vector3, landed_s: float, delta: float) -> void:
	var near := _trough.break_span - 1
	var live := ride != null and near >= 0 and ride.phase == TroughRide.RUNNING
	var going := live and landed_s < 0.0 and (ride.near_groans_s >= 0.0 or falls_below(ride))
	for i in _trickles.size():
		var from := _beam(ride, ball, velocity, looks, TRICKLES[i]) if going else Vector3.INF
		_show(_trickles[i], from != Vector3.INF, 1.0, from, delta)
	if landed_s < 0.0:
		_way = Vector3.ZERO
	elif _way == Vector3.ZERO:
		_way = (ball - lies).slide(Vector3.UP).normalized()
	for i in _clouds.size():
		var rolls := landed_s >= 0.0 and landed_s < CLOUD_FOR_S and _way != Vector3.ZERO
		_show(_clouds[i], rolls, 1.0 - landed_s / CLOUD_FOR_S, _cloud(i, ball, lies, landed_s) if rolls else Vector3.INF, delta)
		if rolls:
			_clouds[i].basis = Basis.looking_at(-_way, Vector3.UP)


# The near half is on its way down over a rider in the canyon.
func falls_below(ride: TroughRide) -> bool:
	return ride.fallen[_trough.break_span - 1] == 1 and ride.on_ground_line and ride.fallen[_trough.break_span] == 1


# Under a span that stands ahead of the ball the way the camera looks, or INF.
func _beam(ride: TroughRide, ball: Vector3, velocity: Vector3, looks: Vector3, place: Vector2) -> Vector3:
	var over := _trough.line
	var d := over.locate(ball).x
	var along := over.tangent(d)
	var way := 1.0 if looks.dot(along) >= 0.0 else -1.0
	var ahead := d + way * (place.x + maxf(velocity.dot(along) * way, 0.0) * CHIP_FALLS_S)
	var best := INF
	for i in range(_trough.break_span + 1, _trough.spans.size()):
		if ride.fallen[i] == 0:
			var at := clampf(ahead, _trough.spans[i].x + 1.0, _trough.spans[i].y - 1.0)
			best = at if absf(at - ahead) < absf(best - ahead) else best
	if best == INF:
		return Vector3.INF
	var from := over.at(best) + over.side(best) * place.y + Vector3.DOWN * BEAMS_M
	return from if from.distance_to(ball) < TRICKLE_MOST_M + absf(velocity.dot(along)) * CHIP_FALLS_S else Vector3.INF


func _cloud(i: int, ball: Vector3, lies: Vector3, late: float) -> Vector3:
	var front := CLOUD_REACH_M * (1.0 - exp(-late / CLOUD_SLOWS_S))
	var gap := (ball - lies).slide(Vector3.UP).length()
	if LANES_M[i] == 0.0:
		front = clampf(front - MIDDLE_BACK_M, 0.0, maxf(gap - MIDDLE_BACK_M, 0.0))
	var at := lies + _way * front + _way.cross(Vector3.UP) * LANES_M[i]
	at.y = lerpf(lies.y, ball.y, clampf(front / maxf(gap, 1.0), 0.0, 1.0)) + CLOUD_UP_M
	return at


func _show(anchor: Node3D, on: bool, level: float, at: Vector3, delta: float) -> void:
	_idle_s[anchor] = 0.0 if on else _idle_s[anchor] + delta
	if on:
		anchor.position = at
	if on or not anchor.paused:
		anchor.set_level(level if on else 0.0, not on)
	anchor.visible = _idle_s[anchor] < FADES_S


# Where chips leave the beams now.
func trickles() -> Array:
	return _trickles.filter(func(a): return not a.paused).map(func(a): return a.position)


# Where the cloud of the landing is now.
func clouds() -> Array:
	return _clouds.filter(func(a): return not a.paused).map(func(a): return a.position)
