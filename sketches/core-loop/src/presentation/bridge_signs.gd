extends Node3D

# What a rider in the canyon sees of the near half of the bridge without looking round: while it groans and falls, chips
# and dust come off the cross beams of the trestle that still stands over the way ahead. Nothing here touches the ball.

const Trough := preload("res://src/world/trough.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")

# The beams across a trestle: the first is this far under the line the ball rolls on, and the next follow at this distance.
const CAP_M := 1.7
const BEAM_EVERY_M := 8.1
# It comes off the lowest beam that is this far over the ball. The floor of the trough itself is above the picture.
const OVER_M := 3.0
# Each place: what falls there, how large, and off which trestle ahead.
const FALLS := [["dig_ledge", 1.6, 0], ["dig_ledge", 1.6, 1], ["spill_bridge", 0.8, 0]]
# The first trestle is this far ahead, and this many seconds of rolling more: what falls must be down before the ball is there.
const AHEAD_M := 5.0
const LEAD_S := 0.5
const MOST_M := 48.0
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
		_places.append(place)
		_idle_s.append(INF)


# The first chips start at the beam, not halfway down.
func _ready() -> void:
	for place in _places:
		for emitter: GPUParticles3D in place.emitters:
			emitter.preprocess = 0.0


# For one drawn frame. `falls`: the near half is on its way down over a rider in the canyon. `ride` may be null.
func show_signs(ride: TroughRide, falls: bool, ball: Vector3, velocity: Vector3, looks: Vector3, delta: float) -> void:
	var groans := ride != null and ride.near_groans_s >= 0.0 and ride.fallen[_trough.break_span - 1] == 0
	var beams: Array[Transform3D] = []
	if ride != null and ride.phase == TroughRide.RUNNING and (falls or groans):
		beams = _beams(ride, ball, velocity, looks)
	for i in _places.size():
		var on: bool = beams.size() > FALLS[i][2]
		_idle_s[i] = 0.0 if on else _idle_s[i] + delta
		if on:
			_places[i].transform = _hung(beams[FALLS[i][2]], FALLS[i][0], FALLS[i][1])
		if on == _places[i].paused:
			_places[i].set_level(1.0 if on else 0.0, not on)
		_places[i].visible = _idle_s[i] < FADES_S


# Along the beam. What an anchor throws goes along its z axis, and what it lets fall goes down the world's y axis.
func _hung(beam: Transform3D, set_id: String, size: float) -> Transform3D:
	var turned := beam.basis * Basis(Vector3.RIGHT, PI * 0.5) if set_id == "spill_bridge" else beam.basis
	return Transform3D(turned.scaled(Vector3.ONE * size), beam.origin)


# The middles of the beams across the standing trestles ahead of the ball the way the camera looks, the nearest first.
func _beams(ride: TroughRide, ball: Vector3, velocity: Vector3, looks: Vector3) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var over := _trough.line
	var d := over.locate(ball).x
	var along := over.tangent(d)
	var way := 1.0 if looks.dot(along) >= 0.0 else -1.0
	var from := AHEAD_M + maxf(velocity.dot(along) * way, 0.0) * LEAD_S
	for i in range(_trough.break_span + 1, _trough.spans.size()):
		if ride.fallen[i] != 0:
			continue
		for bent: Dictionary in _trough.bents(_trough.spans[i].x, _trough.spans[i].y, TroughCourse.BENTS_PER_SPAN):
			if (bent.d - d) * way < from or bent.at.distance_to(ball) > MOST_M:
				continue
			var under := CAP_M + BEAM_EVERY_M * maxf(floorf((bent.at.y - ball.y - OVER_M - CAP_M) / BEAM_EVERY_M), 0.0)
			out.append(Transform3D(Basis(bent.side, Vector3.UP, bent.side.cross(Vector3.UP)), bent.at + Vector3.DOWN * under))
	out.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return a.origin.distance_to(ball) < b.origin.distance_to(ball))
	return out


# Where chips and dust leave the beams now, the nearest first.
func trickles() -> Array:
	return _places.filter(func(a: Node3D) -> bool: return not a.paused).map(func(a: Node3D) -> Vector3: return a.position)
