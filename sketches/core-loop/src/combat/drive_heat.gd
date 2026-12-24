extends "res://src/combat/own_light.gd"

# What Rivet's Juggernaut Drive shows. The ball is the weapon: pressure and heat run off the front and the sides of its
# shell, a bow wave of thrown ground runs out on both sides, the ground it has torn glows behind it and cools, and the
# landing is one low ring of thrown ground and sparks.

const SHELL := 1.55
const STREAKS := 10
# Along a streak: from beside the nose, round the shell, to past the widest place.
const NOSE := 0.35
const FLANK := 1.95
const BENDS := 6
const TAIL := Vector2(1.6, 0.5)
const STREAK_WIDTH := 0.15
const FLOW := 9.0
# Seconds the pressure takes to build and to let go once the ride no longer asks for it.
const BUILD := 0.12
const HELD := 0.1
const TORN_LIFE := 1.0
const TORN_STEP := 1.0
const TORN_CAP := 40
const TORN_HALF := 0.7
const TORN_WIDTH := 0.3
# Ground farther under the ball than this is not torn by it.
const TORN_UNDER := 3.0
const WAVE_LIFE := 0.45
const WAVE_WIDTH := 0.32
const RING_OUT := 0.25
const RING_WIDTH := 0.42
# Ground that steps more than this between two points is broken there, not bridged.
const GROUND_JUMP := 3.0
const ROUGH := 0.25
const LOW := Vector3.UP * 0.12

var _ride := {}
var _torn: Array = []
var _waves: Array = []
var _rings: Array = []
var _clock := 0.0


func _init() -> void:
	super._init()
	name = "DriveHeat"


# The ride pushes on, asked every physics step. `floor_at` is the ground under the ball, `reach` how far it rams.
# Here and below a point of ground is Vector3.INF where there is none, and nothing is drawn there.
func press(layer: String, shape: Dictionary, heading: Vector3, reach: float, floor_at: Vector3) -> void:
	shapes[layer] = shape
	if _ride.is_empty():
		_ride = {"age": 0.0, "power": 0.0}
	_ride.merge({"heading": heading, "reach": reach, "floor": floor_at, "since": 0.0}, true)
	var ball: Vector3 = shape["origin"]
	if floor_at.is_finite() and ball.y - floor_at.y < TORN_UNDER and (_torn.is_empty() or _torn[-1]["at"].distance_to(floor_at) >= TORN_STEP):
		_torn.append({"at": floor_at, "side": heading.cross(Vector3.UP).normalized() * TORN_HALF, "age": 0.0, "index": _torn[-1]["index"] + 1 if not _torn.is_empty() else 0})
		if _torn.size() > TORN_CAP:
			_torn.pop_front()
	set_process(true)


# The bow wave: ground thrown from beside the ball outwards. `rows` holds one pair for each side and step ahead,
# where the wave starts and where it ends.
func wave(layer: String, shape: Dictionary, rows: Array) -> void:
	shapes[layer] = shape
	_waves.append({"rows": rows, "age": 0.0, "heat": _flash()})
	for side in rows:
		for pair in side:
			if not (pair[0].is_finite() and pair[1].is_finite()):
				continue
			_throw(pair[0].lerp(pair[1], 0.4), (pair[1] - pair[0]).normalized() + Vector3.UP * 0.6, 1, true)
	set_process(true)


# The landing. `edge` are the points on the ground it reaches, all the way round.
func ring(layer: String, shape: Dictionary, edge: Array) -> void:
	shapes[layer] = shape
	var at: Vector3 = shape["origin"]
	_rings.append({"at": at, "edge": edge, "age": 0.0, "heat": _flash()})
	for i in edge.size():
		if not edge[i].is_finite():
			continue
		var out := Vector3(edge[i].x - at.x, 0.0, edge[i].z - at.z).normalized() + Vector3.UP * 0.5
		var from: Vector3 = Vector3(at.x, edge[i].y, at.z).lerp(edge[i], 0.5)
		_throw(from, out, 1, i % 2 == 0)
	set_process(true)


func clear() -> void:
	_ride = {}
	_torn.clear()
	_waves.clear()
	_rings.clear()
	super.clear()


func lit() -> bool:
	return not (_ride.is_empty() and _torn.is_empty() and _waves.is_empty() and _rings.is_empty()) or super.lit()


func _age(delta: float) -> void:
	super._age(delta)
	_clock += delta
	_torn = _older(_torn, delta, TORN_LIFE)
	_waves = _older(_waves, delta, WAVE_LIFE)
	_rings = _older(_rings, delta, RING_OUT + SEAM_LIFE)
	if _ride.is_empty():
		return
	_ride["since"] += delta
	_ride["power"] = move_toward(_ride["power"], 1.0 if _ride["since"] <= HELD else 0.0, delta / BUILD)
	if _ride["since"] > HELD and _ride["power"] <= 0.0:
		_ride = {}


func _draw() -> void:
	for i in range(1, _torn.size()):
		_draw_torn(_torn[i - 1], _torn[i])
	for wave in _waves:
		_draw_wave(wave)
	for ring in _rings:
		_draw_ring(ring)
	if not _ride.is_empty() and ball_at.is_valid():
		_draw_press(ball_at.call())
	super._draw()


func _draw_press(ball: Vector3) -> void:
	var ahead: Vector3 = _ride["heading"]
	var side := ahead.cross(Vector3.UP).normalized()
	var over := side.cross(ahead).normalized()
	var power: float = _ride["power"]
	var clock := 0.0 if MotionPrefs.reduced_motion else _clock
	for i in STREAKS:
		# From low on one flank over the top to low on the other: under the ball is the ground.
		var turn := lerpf(-0.35, PI + 0.35, float(i) / (STREAKS - 1))
		var out := side * cos(turn) + over * sin(turn)
		var last := Vector3.ZERO
		for k in BENDS + 2:
			var share := float(k) / (BENDS + 1)
			var angle := lerpf(NOSE, FLANK, minf(1.0, float(k) / BENDS))
			var at := ball + ahead * cos(angle) * SHELL + out * sin(angle) * SHELL
			if k > BENDS:
				at += out * TAIL.y - ahead * TAIL.x
			if k > 0:
				var flow := 0.55 + 0.45 * sin(share * 6.0 - clock * FLOW + i * 1.7)
				_ribbon(last, at, STREAK_WIDTH * (1.3 - share), power * flow * (1.0 - share * 0.8), share)
			last = at
	if not _ride["floor"].is_finite() or ball.y - _ride["floor"].y > TORN_UNDER:
		return
	# The ground it pushes aside, low, out to where the ride still rams.
	for way in [-1.0, 1.0]:
		var last := Vector3.ZERO
		for k in 6:
			var share := k / 5.0
			# Swept back like the wake of a boat, and thrown up a little on the way.
			var at: Vector3 = Vector3(ball.x, _ride["floor"].y, ball.z) + ahead * lerpf(1.2, -3.2, share * share) + side * way * lerpf(1.1, _ride["reach"], sqrt(share)) + LOW + Vector3.UP * 0.25 * sin(share * PI)
			if k > 0:
				_ground_line(last, at, 0.24 * (1.0 - share * 0.6), power * (1.0 - share) * 0.8, 0.3 + 0.7 * share)
			last = at


func _draw_torn(a: Dictionary, b: Dictionary) -> void:
	if int(b["index"]) != int(a["index"]) + 1 or a["at"].distance_to(b["at"]) > TORN_STEP * 3.0:
		return
	# Ground is torn, not ruled: it is uneven from the first moment.
	var cold: float = lerpf(ROUGH, 1.0, clampf(b["age"] / TORN_LIFE, 0.0, 1.0))
	for way in [-1.0, 1.0]:
		var hot := _uneven(cold, int(b["index"]) * 2 + int(way))
		_ground_line(a["at"] + a["side"] * way + LOW, b["at"] + b["side"] * way + LOW, TORN_WIDTH * (0.35 + 0.65 * hot), hot, cold)


func _draw_wave(wave: Dictionary) -> void:
	var t: float = wave["age"] / WAVE_LIFE
	var gone := 1.0 if MotionPrefs.reduced_motion else 1.0 - (1.0 - t) * (1.0 - t)
	for side in wave["rows"]:
		for i in range(1, side.size()):
			if not (side[i - 1] + side[i]).all(func(point): return point.is_finite()):
				continue
			var a: Vector3 = side[i - 1][0].lerp(side[i - 1][1], gone) + LOW
			var b: Vector3 = side[i][0].lerp(side[i][1], gone) + LOW
			if absf(a.y - b.y) > GROUND_JUMP:
				continue
			var hot := _uneven(lerpf(ROUGH, 1.0, t), i)
			_ground_line(a, b, WAVE_WIDTH * (0.4 + 0.6 * hot), hot * wave["heat"], t)


func _draw_ring(ring: Dictionary) -> void:
	var edge: Array = ring["edge"]
	var at: Vector3 = ring["at"]
	var age: float = ring["age"]
	var t := 1.0 if MotionPrefs.reduced_motion else clampf(age / RING_OUT, 0.0, 1.0)
	var out := 1.0 - (1.0 - t) * (1.0 - t)
	var cold := clampf((age - RING_OUT) / SEAM_LIFE, 0.0, 1.0)
	for i in edge.size():
		var a: Vector3 = edge[i]
		var b: Vector3 = edge[(i + 1) % edge.size()]
		if not a.is_finite() or not b.is_finite() or absf(a.distance_to(at) - b.distance_to(at)) > GROUND_JUMP:
			continue
		var hot := _uneven(cold, i)
		_ground_line(Vector3(at.x, a.y, at.z).lerp(a, out) + LOW, Vector3(at.x, b.y, at.z).lerp(b, out) + LOW, RING_WIDTH * (0.35 + 0.65 * hot), hot * ring["heat"], cold)
