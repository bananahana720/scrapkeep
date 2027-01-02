extends RefCounted

# How one machine jumps out of a charging ball's way. It leans first, and the
# lean shows which way it will go. Then it hops, turning once round to keep the
# ball in sight, and lands off balance. It stays open until the ball has come at
# it once more: whoever turns round gets it for free.
# A slow ball is never dodged. This only decides, the machine moves itself.
const BallSense := preload("res://src/combat/ball_sense.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

enum Phase { NONE, LEAN, HOP, OPEN }

const FAST_MPS := 11.0
const LEAN_S := 0.4
const HOP_S := 0.36
const OPEN_S := 2.5
# A ball already on its way when that is over still gets its chance.
const OPEN_MORE_S := 1.0
const SWAY_S := 0.8
const RISE_S := 0.4
# This near and this soon counts as coming at it.
const CAME_M := 3.0
const CAME_S := 1.0
# Air between the ball and the machine below which the jump was too close to land well.
const CLOSE_M := 1.0
# A ball that would pass this near still counts as coming.
const GRAZE_M := 0.6
# Lower than this it rolls, higher it flies over.
const OVERHEAD_M := 2.4
# After standing open it gathers itself this long before it winds up. With a
# chaser's wind-up its next blow shows for 0.9 s.
const GATHER_S := 0.3
const REST_S := 4.0
# One of a pack at a time, and then nobody for a while: most rams have to hit.
const PACK_REST_S := 9.0
const DROP_M := 2.0
# From here on it lets its own attack be and watches the ball come.
const WATCH_S := 2.2
# Air it wants between itself and a ball that rolls straight on.
const CLEAR_M := 0.25
# Seconds it is out of the way before the ball would touch it, and the metres it
# hops. Early leaves the player time to follow, short lands close and stumbles.
const WAYS := [
	{"spare": 0.45, "metres": 4.2},
	{"spare": 0.4, "metres": 3.0},
	{"spare": 0.12, "metres": 4.0},
	{"spare": 0.12, "metres": 2.7},
]

static var _rng := RandomNumberGenerator.new()
# Per pack: when it may dodge again, in physics ticks.
static var _pack_from := {}

var phase := Phase.NONE
var gather := GATHER_S
var way := Vector3.ZERO
var metres := 0.0
var spin := 1.0
var nearest := INF
var _left := 0.0
var _rest := 0.0
var _next := -1
var _last := -1
var _gone := false
var _came := false


# Another try at a stage gets other answers, so nobody learns them by heart.
static func begin_stage(run_seed: int, stage: int, retries := 0) -> void:
	_rng.seed = hash([run_seed, stage, retries, "side_step"])
	_pack_from.clear()


static func reset_for_tests() -> void:
	_rng = RandomNumberGenerator.new()
	_pack_from = {}


func reset() -> void:
	phase = Phase.NONE
	_left = 0.0
	_rest = 0.0
	_next = -1
	_last = -1


func rest(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)


# The fast ball that comes straight at it, near enough to jump from and when it is its turn, else null.
func _ball_for_it(unit: Node3D, target: Variant, radius: float) -> BallSense.Pass:
	if _rest > 0.0 or target.planar_velocity().length() < FAST_MPS:
		return null
	var ball := BallSense.of(target, unit.global_position, radius)
	if not ball.coming() or ball.gap > GRAZE_M or ball.above > OVERHEAD_M or ball.seconds > WATCH_S or not _pack_ready(unit):
		return null
	return ball


# It is jumping, or a ball comes that it may jump from: that takes every step, also in a crowd.
func busy(unit: Node3D, target: Variant, radius: float) -> bool:
	return phase != Phase.NONE or _ball_for_it(unit, target, radius) != null


# True while a fast ball comes straight at it and it means to jump. It stands and
# watches then, and `phase` turns to LEAN in the tick it makes up its mind. Ask
# only while nothing else keeps the machine busy.
func watches(unit: Node3D, target, radius: float) -> bool:
	var ball := _ball_for_it(unit, target, radius)
	if ball == null:
		return false
	if _next < 0:
		_next = next_way()
	var way_out: Dictionary = WAYS[_next]
	var arrives := ball.touch if ball.hits() else ball.seconds
	var clear := LEAN_S + HOP_S * clampf((CLEAR_M - ball.gap) / float(way_out.metres), 0.0, 1.0)
	# Too late to get out of the way: a ball from round the corner simply hits.
	if arrives < clear:
		return false
	if arrives <= clear + float(way_out.spare):
		_start(unit, ball)
	return true


func _start(unit: Node3D, ball: BallSense.Pass) -> void:
	way = ball.away if ball.side != 0 else ball.away * (1.0 if _rng.randf() < 0.5 else -1.0)
	metres = WAYS[_next].metres
	if _falls_off(unit, way * metres) and not _falls_off(unit, -way * metres):
		way = -way
	spin = 1.0 if _rng.randf() < 0.5 else -1.0
	take(_next)
	nearest = INF
	phase = Phase.LEAN
	_left = LEAN_S
	_pack_from[_pack(unit)] = Engine.get_physics_frames() + roundi(PACK_REST_S * Engine.physics_ticks_per_second)


# One step on. True when it goes over into the next phase.
func step(unit: Node3D, target, radius: float, delta: float) -> bool:
	var ball := BallSense.of(target, unit.global_position, radius)
	if phase == Phase.HOP:
		nearest = minf(nearest, (target.ball_position() - unit.global_position).length() - radius - BallSense.Tuning.RADIUS)
	_left -= delta
	if phase == Phase.OPEN:
		return _stands_open(target, ball)
	if _left > 0.0:
		return false
	if phase == Phase.LEAN:
		phase = Phase.HOP
		_left = HOP_S
	elif phase == Phase.HOP:
		# The ball may still be on its way: what counts is how near it will have come.
		if ball.coming():
			nearest = minf(nearest, ball.gap)
		land()
	return true


func _stands_open(target, ball: BallSense.Pass) -> bool:
	var coming: bool = ball.coming() and target.planar_velocity().length() > BallSense.STILL
	_gone = _gone or not coming
	_came = _came or (_gone and coming and ball.gap < CAME_M and ball.seconds < CAME_S)
	var over: bool = _left <= 0.0 and not (_came and coming and _left > -OPEN_MORE_S)
	if not over and not (_came and not coming):
		return false
	stop()
	return true


func land(bumped := false) -> void:
	phase = Phase.OPEN
	_left = OPEN_S
	_gone = false
	_came = false
	if bumped:
		nearest = 0.0


func stop() -> void:
	if phase != Phase.NONE:
		_rest = REST_S
	phase = Phase.NONE


func stumbled() -> bool:
	return nearest < CLOSE_M


func speed() -> float:
	return metres / HOP_S


# What the body shows now, by name: "open" while it reels ("stumble" when it was
# clipped), "crouch" while it waits, nothing as it gets up.
func pose_name() -> String:
	match phase:
		Phase.LEAN:
			return "lean"
		Phase.HOP:
			return "hop"
		Phase.OPEN:
			if share() < 1.0:
				return "stumble" if stumbled() else "open"
			return "crouch" if crouch() >= 1.0 else ""
		Phase.NONE:
			pass
	return ""


# 0 to 1 through the lean, the hop, and the sway after landing.
func share() -> float:
	match phase:
		Phase.LEAN:
			return clampf(1.0 - _left / LEAN_S, 0.0, 1.0)
		Phase.HOP:
			return clampf(1.0 - _left / HOP_S, 0.0, 1.0)
		Phase.NONE, Phase.OPEN:
			pass
	return clampf((OPEN_S - _left) / SWAY_S, 0.0, 1.0)


# 1 while it crouches there open, down to 0 as it gets up again.
func crouch() -> float:
	return clampf(_left / RISE_S, 0.0, 1.0)


# The same way twice in a row reads as a machine, not as somebody.
func next_way() -> int:
	var pick := _rng.randi_range(0, WAYS.size() - 1 if _last < 0 else WAYS.size() - 2)
	return pick + 1 if _last >= 0 and pick >= _last else pick


func plan(pick: int) -> void:
	_next = pick


func take(pick: int) -> void:
	_last = pick
	_next = -1


static func _pack(unit: Node3D) -> int:
	return int(unit.get_meta(AttackBudget.PACK_META, -1))


static func _pack_ready(unit: Node3D) -> bool:
	if Engine.get_physics_frames() >= int(_pack_from.get(_pack(unit), 0)):
		return true
	# Alone there is nobody left to hit instead, so only its own rest counts.
	for other in unit.get_tree().get_nodes_in_group("enemy"):
		if other != unit and other is Node3D and _pack(other) == _pack(unit) and not other.is_dead():
			return false
	return true


static func _falls_off(unit: Node3D, over: Vector3) -> bool:
	var terrain = unit.get("terrain")
	if terrain == null:
		return false
	var at := unit.global_position
	return terrain.height(at.x, at.z) - terrain.height(at.x + over.x, at.z + over.z) > DROP_M
