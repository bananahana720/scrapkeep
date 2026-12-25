extends RefCounted

# What goes on in Camp while the ball waits by the stove for a park that is not there yet: the old crane turns its
# load, the stove's door swings, the lamps miss a beat, the pilot shifts in the seat and looks where something moves.
# One thing after another, each once before any comes again, with uneven rests. The lens drifts round the ball.
# All of it stands in Camp already, so nothing is read, made or compiled for it.

const REST_S := [1.6, 4.2]
const ACTS := {"crane": 9.0, "door": 4.0, "lamps": 1.8, "shift": 2.6}
# Where the pilot looks, as the ball sees it.
const LOOKS := {"crane": Vector3(0.75, 0.25, -1.0), "door": Vector3(1.0, -0.1, -0.7), "lamps": Vector3(-0.3, 0.45, -1.0), "shift": Vector3(-0.5, 0.0, -1.0)}
const NOTICES_S := 0.35
# The boom stays over its heap: this far to either side, and at least so far in one go, in radians.
const BOOM_MOST := 0.55
const BOOM_LEAST := 0.35
# The load on its rope: how fast it swings, how soon it comes to rest, how much of the boom's jerk it takes.
const LOAD_RATE := 1.4
const LOAD_REST := 0.07
const LOAD_TAKES := 2.2
const DIPS := [[0.0, 1.0], [0.42, 0.55]]
const DIP_IN_S := 0.09
const DIP_OUT := 5.0
const ROCK := 0.05
const ROCK_RATE := 5.2
const ROCK_REST := 1.5
const CLIP := "phew"
const IDLE := "idle_loop"
# The lens: how far round the ball and how much nearer, and how long it takes to set off. It stays on the side from
# which the crane is in the picture, and goes there first.
const ROUND := 0.19
const ASIDE := 0.09
const NEARER := 0.26
const SETS_OFF_S := 9.0

# How far the ball leans to the side, in radians.
var rock := 0.0

var _hub
var _boom: Node3D
var _load: Node3D
var _live
var _animator: AnimationPlayer
var _rng := RandomNumberGenerator.new()
var _bag: Array[String] = []
var _act := ""
var _last := ""
var _t := 0.0
var _rest := 1.2
var _waited := 0.0
var _turned := 0.0
var _turns := [0.0, 0.0]
var _boom_speed := 0.0
var _swing := 0.0
var _swing_speed := 0.0


# `live` moves the pilot's head and may be null, `animator` too.
func _init(hub, live, animator: AnimationPlayer, day: int) -> void:
	_hub = hub
	_boom = hub.yard.boom()
	_load = _boom.get_node("Load") if _boom != null else null
	_live = live
	_animator = animator
	_rng.seed = day
	if animator != null and animator.has_animation(IDLE):
		animator.play(IDLE, 0.3)


func act() -> String:
	return _act


# How far off the stove thinks the ball is. It swings its door for one that comes near.
func far_from_stove() -> float:
	return 0.0 if _act == "door" else INF


func step(delta: float) -> void:
	_waited += delta
	_t += delta
	if _act == "":
		if _t >= _rest:
			_begin(_draw())
	elif _t >= float(ACTS[_act]):
		_act = ""
		_t = 0.0
		_rest = _rng.randf_range(REST_S[0], REST_S[1])
	_step_crane(delta)
	_hub.lamps.dip = _dip() if _act == "lamps" else 0.0
	rock = ROCK * sin(_t * ROCK_RATE) * exp(-_t * ROCK_REST) if _act == "shift" else 0.0
	if _live != null:
		var looks: Vector3 = LOOKS[_act] if _act != "" and _t > NOTICES_S else Vector3.FORWARD
		_live.step_motion(delta, Vector3.ZERO, 0.0, looks.normalized())


# Where the lens stands that would stand at `eye`, both from the ball.
func drift(eye: Vector3) -> Vector3:
	var off := smoothstep(0.0, SETS_OFF_S, _waited)
	var round_it := -ASIDE - ROUND * (0.75 * sin(_waited * 0.115) + 0.25 * sin(_waited * 0.047 + 0.6))
	var nearer := NEARER * (0.5 - 0.5 * cos(_waited * 0.083))
	return eye.rotated(Vector3.UP, round_it * off) * (1.0 - nearer * off)


# Everything hangs as it did.
func leave() -> void:
	_act = ""
	rock = 0.0
	_hub.lamps.dip = 0.0
	if _boom != null:
		_boom.basis = Basis.IDENTITY
		_load.basis = Basis.IDENTITY


func _draw() -> String:
	if _bag.is_empty():
		_bag.assign(ACTS.keys())
		if _boom == null:
			_bag.erase("crane")
		for k in range(_bag.size() - 1, 0, -1):
			var other := _rng.randi_range(0, k)
			var kept := _bag[k]
			_bag[k] = _bag[other]
			_bag[other] = kept
		if _bag.back() == _last:
			_bag.reverse()
	return _bag.pop_back()


func _begin(next: String) -> void:
	_act = next
	_last = next
	_t = 0.0
	if next == "crane":
		var to := _rng.randf_range(-BOOM_MOST, BOOM_MOST)
		if absf(to - _turned) < BOOM_LEAST:
			to = _turned - BOOM_LEAST * signf(_turned if _turned != 0.0 else to)
		_turns = [_turned, to]
	elif next == "shift" and _animator != null and _animator.has_animation(CLIP) and _animator.has_animation(IDLE):
		_animator.play(CLIP, 0.2)
		_animator.queue(IDLE)


func _step_crane(delta: float) -> void:
	if _boom == null or delta <= 0.0:
		return
	var was := _turned
	if _act == "crane":
		_turned = lerpf(_turns[0], _turns[1], smoothstep(0.0, float(ACTS.crane) - 1.5, _t))
	var speed := (_turned - was) / delta
	_swing_speed -= (speed - _boom_speed) * LOAD_TAKES + (_swing * LOAD_RATE * LOAD_RATE + _swing_speed * 2.0 * LOAD_REST * LOAD_RATE) * delta
	_swing += _swing_speed * delta
	_boom_speed = speed
	_boom.basis = Basis(Vector3.UP, _turned)
	_load.basis = Basis(Vector3.BACK, _swing)


func _dip() -> float:
	var out := 0.0
	for row: Array in DIPS:
		var since: float = _t - float(row[0])
		if since > 0.0:
			out = maxf(out, float(row[1]) * minf(since / DIP_IN_S, exp(-(since - DIP_IN_S) * DIP_OUT)))
	return out
