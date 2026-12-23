extends RefCounted

# How one machine jumps out of a charging ball's way. It leans first, and the
# lean shows which way it will go. Then it hops, turning once round to keep the
# ball in sight, and lands off balance. It stays open until a fast ball has come at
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
# Whoever has not said for this long that it means to jump has thought better of it.
const MEANS_S := 0.2
const DROP_M := 2.0
# From here on it lets its own attack be and watches the ball come.
const WATCH_S := 2.2
# Air it wants between itself and a ball that rolls straight on.
const CLEAR_M := 0.25
# A ball aimed this near its middle leaves the side to chance. Further out it takes the short way.
const EITHER_WAY_M := 0.5
# Seconds it is out of the way before the ball would touch it, and the metres it
# hops. Early leaves the player time to follow, short lands close and stumbles.
const WAYS := [
	{"spare": 0.45, "metres": 4.2},
	{"spare": 0.4, "metres": 3.0},
	{"spare": 0.12, "metres": 4.0},
	{"spare": 0.12, "metres": 2.7},
]

# What it hops when a short one would not get it clear on the side it picked.
const FAR_M := 4.2

static var _rng := RandomNumberGenerator.new()
# Per pack: when it may dodge again, in physics ticks.
static var _pack_from := {}
# Who of a pack means to jump, and when it last said so.
static var _pack_means := {}

var phase := Phase.NONE
var gather := GATHER_S
var way := Vector3.ZERO
var metres := 0.0
var spin := 1.0
var nearest := INF
var _left := 0.0
var _rest := 0.0
var _next := -1
# Where chance sends it, as the ball sees it: 1 right, -1 left.
var _luck := 1.0
var _last := -1
var _gone := false
var _came := false


# Another try at a stage gets other answers, so nobody learns them by heart.
static func begin_stage(run_seed: int, stage: int, retries := 0) -> void:
	_rng.seed = hash([run_seed, stage, retries, "side_step"])
	_pack_from.clear()
	_pack_means.clear()


static func reset_for_tests() -> void:
	_rng = RandomNumberGenerator.new()
	_pack_from = {}
	_pack_means = {}


func reset() -> void:
	phase = Phase.NONE
	_left = 0.0
	_rest = 0.0
	_next = -1
	_last = -1


func rest(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)


# Whether it will jump out of this ball's way sooner or later. Only one of a pack does: the first to say so,
# as long as it keeps asking. The others in the ball's path are free to strike.
func means_to(unit: Node3D, target, radius: float) -> bool:
	if _rest > 0.0 or target.planar_velocity().length() < FAST_MPS or not _pack_ready(unit):
		return false
	var ball := BallSense.of(target, unit.global_position, radius)
	return ball.coming() and ball.gap <= GRAZE_M and ball.above <= OVERHEAD_M and _speaks_for_pack(unit)


static func _speaks_for_pack(unit: Node3D) -> bool:
	var pack := _pack(unit)
	if pack < 0:
		return true
	var id := unit.get_instance_id()
	var now := Engine.get_physics_frames()
	var said: Dictionary = _pack_means.get(pack, {})
	if not said.is_empty() and said.id != id and now - int(said.at) <= roundi(MEANS_S * Engine.physics_ticks_per_second):
		return false
	_pack_means[pack] = {"id": id, "at": now}
	return true


# True while a fast ball comes straight at it and it means to jump. It stands and
# watches then, and `phase` turns to LEAN in the tick it makes up its mind. Ask
# only while nothing else keeps the machine busy.
func watches(unit: Node3D, target, radius: float) -> bool:
	if not means_to(unit, target, radius):
		return false
	var ball := BallSense.of(target, unit.global_position, radius)
	if ball.seconds > WATCH_S:
		return false
	if _next < 0:
		plan(next_way(), 1.0 if _rng.randf() < 0.5 else -1.0)
	var beside := ball.gap + radius + BallSense.Tuning.RADIUS
	var out := _side(unit, ball, beside)
	var need := CLEAR_M - ball.gap + (0.0 if out.dot(ball.away) > 0.0 else 2.0 * beside)
	var way_out: Dictionary = WAYS[_next]
	var far: float = way_out.metres if need < float(way_out.metres) else FAR_M
	var arrives := ball.touch if ball.hits() else ball.seconds
	var clear := LEAN_S + HOP_S * clampf(need / far, 0.0, 1.0)
	# Too late to get out of the way: a ball from round the corner simply hits.
	if arrives < clear:
		return false
	if arrives <= clear + float(way_out.spare):
		_start(unit, out, far)
	return true


func _side(unit: Node3D, ball: BallSense.Pass, beside: float) -> Vector3:
	var out := ball.away
	if beside < EITHER_WAY_M:
		out *= _luck * (1.0 if ball.side >= 0 else -1.0)
	if _falls_off(unit, out * FAR_M) and not _falls_off(unit, -out * FAR_M):
		return -out
	return out


func _start(unit: Node3D, out: Vector3, far: float) -> void:
	way = out
	metres = far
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
	var fast: bool = target.planar_velocity().length() >= FAST_MPS
	_came = _came or (_gone and coming and fast and ball.gap < CAME_M and ball.seconds < CAME_S)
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
	return ""


# 0 to 1 through the lean, the hop, and the sway after landing.
func share() -> float:
	match phase:
		Phase.LEAN:
			return clampf(1.0 - _left / LEAN_S, 0.0, 1.0)
		Phase.HOP:
			return clampf(1.0 - _left / HOP_S, 0.0, 1.0)
	return clampf((OPEN_S - _left) / SWAY_S, 0.0, 1.0)


# 1 while it crouches there open, down to 0 as it gets up again.
func crouch() -> float:
	return clampf(_left / RISE_S, 0.0, 1.0)


# The same way twice in a row reads as a machine, not as somebody.
func next_way() -> int:
	var pick := _rng.randi_range(0, WAYS.size() - 1 if _last < 0 else WAYS.size() - 2)
	return pick + 1 if _last >= 0 and pick >= _last else pick


func plan(pick: int, luck := 1.0) -> void:
	_next = pick
	_luck = luck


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
