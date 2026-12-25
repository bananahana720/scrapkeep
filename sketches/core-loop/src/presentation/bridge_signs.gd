extends Node3D

# What a rider in the canyon sees of the near half of the bridge without looking round: while it groans and falls, chips
# and dust come off the beams that still stand over the way ahead. Nothing here touches the ball.

const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")

# The beams it comes off, under the floor of the trough.
const BEAMS_M := 1.7
# Each place: what falls there, how large, how far ahead of the ball, and how far to the side of the trough's middle.
const FALLS := [["dig_ledge", 2.2, 6.0, -3.5], ["dig_ledge", 2.2, 11.0, 3.0], ["spill_bridge", 0.8, 9.0, 0.0]]
# A fast ball is under it sooner, so it starts this much of a second further ahead.
const LEAD_S := 0.3
const MOST_M := 30.0
# What has come off stays this long to be seen.
const FADES_S := 1.8

var _trough: Trough
var _places: Array[Node3D] = []
var _idle_s: Array[float] = []


# An idle anchor is hidden: a visible one takes a place from the few that may spray at once.
func setup(of: Trough) -> void:
	name = "BridgeSigns"
	_trough = of
	for row: Array in FALLS:
		var place := Anchor.make(row[0])
		add_child(place)
		place.set_level(0.0, true)
		place.visible = false
		# What an anchor throws goes along its z axis, and what it lets fall goes down its y axis.
		if row[0] == "spill_bridge":
			place.basis = Basis(Vector3.RIGHT, PI * 0.5)
		place.scale = Vector3.ONE * float(row[1])
		_places.append(place)
		_idle_s.append(INF)


# For one drawn frame. `falls`: the near half is on its way down over a rider in the canyon. `ride` may be null.
func show_signs(ride: TroughRide, falls: bool, ball: Vector3, velocity: Vector3, looks: Vector3, delta: float) -> void:
	var going := ride != null and ride.phase == TroughRide.RUNNING and (falls or ride.near_groans_s >= 0.0)
	for i in _places.size():
		var at := _beam(ride, ball, velocity, looks, FALLS[i][2], FALLS[i][3]) if going else Vector3.INF
		var on := at != Vector3.INF
		_idle_s[i] = 0.0 if on else _idle_s[i] + delta
		if on:
			_places[i].position = at
		if on == _places[i].paused:
			_places[i].set_level(1.0 if on else 0.0, not on)
		_places[i].visible = _idle_s[i] < FADES_S


# Under a span that stands ahead of the ball the way the camera looks, or INF.
func _beam(ride: TroughRide, ball: Vector3, velocity: Vector3, looks: Vector3, ahead_m: float, side_m: float) -> Vector3:
	var over := _trough.line
	var d := over.locate(ball).x
	var along := over.tangent(d)
	var way := 1.0 if looks.dot(along) >= 0.0 else -1.0
	var ahead := d + way * (ahead_m + maxf(velocity.dot(along) * way, 0.0) * LEAD_S)
	var best := INF
	for i in range(_trough.break_span + 1, _trough.spans.size()):
		if ride.fallen[i] == 0:
			var at := clampf(ahead, _trough.spans[i].x + 1.0, _trough.spans[i].y - 1.0)
			best = at if absf(at - ahead) < absf(best - ahead) else best
	if best == INF:
		return Vector3.INF
	var from := over.at(best) + over.side(best) * side_m + Vector3.DOWN * BEAMS_M
	return from if from.distance_to(ball) < MOST_M else Vector3.INF


# Where chips and dust leave the beams now.
func trickles() -> Array:
	return _places.filter(func(a): return not a.paused).map(func(a): return a.position)
