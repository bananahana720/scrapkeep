extends "res://src/combat/crew_machine.gd"
# A blaster's cart with three kegs of powder in a rack. It drops its gate, a keg rolls out to where the ball is going, and
# the T handle at its back climbs: when it is pushed home, the keg goes off. Ram the keg first and it flies where you
# were rolling, and goes off among whoever is there. Break the cart with kegs on it, and they all come down around it.

const PowderKeg := preload("res://src/combat/powder_keg.gd")

const WALK := 4.6
const HP := 74.0
const WARN := 1.7
# The gate falls, then the keg rolls so long. It lies still for the rest of the warning.
const GATE_S := 0.22
const ROLL_S := 0.80
const LEAD := 0.7
const LEAD_MOST := 6.0
# It stops this far short of the ball, and never nearer to the cart than this.
const SHORT_M := 1.7
const NEAREST := 5.0
const RADIUS := 4.6
const DAMAGE := 14.0
const SHOVE := 11.0
const PACK_DAMAGE := 34.0
const PACK_THROW := 12.0
# A ball as fast as this sends the keg off. Slower, it only rolls through it.
const SEND_SPEED := 5.0
# It leaves faster than the ball that hit it.
const SENT_FASTER := 1.35
const SENT_S := Vector2(0.28, 0.75)
const SENT_M := Vector2(8.0, 22.0)
const SENT_DAMAGE := 58.0
# It comes down on a machine that stands this near to its way.
const FINDS_M := 3.5
const CUT_STUN := 1.6
const SPILL_RADIUS := 4.0
const SPILL_DAMAGE := 30.0
const SPILL_M := 2.2
const SPILL_S := 0.7
# The rack: how far a keg rolls to the next place, how fast, and how deep the tub is it is lifted out of.
# The gate falls so far, and the handle climbs so high and is pushed home so late, that it is down as the keg goes off.
const GATE_DOWN := -1.82
const GATE_SHUTS_S := 0.5
const HANDLE_M := 0.90
const HANDLE_UP := Vector2(0.12, 0.72)
const PUSH_S := 0.14
const CLICKS := 7.0
const PLACES := ["Keg", "KegMid", "KegBack"]
const PLACE_M := 1.03
const RACK_WAY := Vector3(0.0, -0.2588, -0.9659)
const TUB_M := 1.15
const FEEDS_MPS := 1.7
const FEEDS_AFTER := 0.5
const LIFTS_EVERY := 3.2

var kegs_out := 0
var sent := 0
var spilled := 0
var keg: PowderKeg
var _full: Array[bool] = [true, true, true]
# How far each keg still is from its place, and how far it has turned.
var _short: Array[float] = [0.0, 0.0, 0.0]
var _turned: Array[float] = [0.0, 0.0, 0.0]
var _lift := 0.0
var _idle_s := 0.0
var _heading := Vector3.FORWARD
var _goal := Vector3.ZERO
var _leaves := Vector3.ZERO
var _sputter := 0.0
var _gate := 0.0
var _handle := 0.0


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 6
	weight = 2.0
	walk_speed = WALK
	keep_near = 9.0
	keep_far = 14.0
	attack_range = 16.0
	warn_seconds = WARN
	live_seconds = 0.12
	rest_seconds = 1.5
	recovery_seconds = 1.4
	interruptible = false


func _wants_attack(to_ball: Vector3) -> bool:
	return _full[0] and _short[0] <= 0.0 and super(to_ball)


func _commit(_to_ball: Vector3) -> Node3D:
	_heading = _aim(LEAD, LEAD_MOST)
	_facing(_heading)
	var away := clampf(((_ball() - global_position) * Vector3(1.0, 0.0, 1.0)).length() - SHORT_M, NEAREST, attack_range)
	_goal = global_position + _heading * away
	_sputter = 0.0
	return _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, _goal, grown(RADIUS), PowderKeg.REACH))


func _combat() -> Node:
	var crews: Node = fleet
	if crews == null:
		return null
	var made: Node = crews.get("combat")
	return made


func _new_keg() -> PowderKeg:
	var made := PowderKeg.new()
	add_child(made)
	made.dress(body.shot(), terrain, _combat(), body_size)
	return made


# The gate is down: the front keg is off the rack.
func _let_go() -> void:
	keg = _new_keg()
	_leaves = body.load_at().origin
	_full[0] = false
	kegs_out += 1


# How far along its way it is, from 0 to 1, and how high over the ground. It comes off the ramp fast and runs out.
func _roll_keg() -> void:
	var u := clampf((_t - GATE_S) / ROLL_S, 0.0, 1.0)
	var run := 1.0 - (1.0 - u) * (1.0 - u)
	var at := _leaves.lerp(_goal, run)
	var ground := keg.lying(at)
	# It falls off the ramp, and hops once.
	var fall := clampf(u / 0.32, 0.0, 1.0)
	at.y = lerpf(_leaves.y, ground.y, fall * fall) if u < 0.32 else ground.y + 0.34 * maxf(0.0, sin(clampf((u - 0.32) / 0.26, 0.0, 1.0) * PI))
	var gone := ((_goal - _leaves) * Vector3(1.0, 0.0, 1.0)).length() * run
	var facing := Basis(Vector3.UP.cross(_heading).normalized(), Vector3.UP, _heading)
	keg.roll(at, facing, gone / (PowderKeg.RADIUS * body_size))
	keg.wire_to(global_position)


func _try_send() -> void:
	var player: Node = _player()
	if player == null:
		return
	var ball := _real_ball()
	var speed: Vector3 = player.call(&"planar_velocity")
	if speed.length() < SEND_SPEED or ball.distance_to(keg.global_position) > Tuning.RADIUS + PowderKeg.HALF * body_size:
		return
	var to := _where_sent(speed)
	sent += 1
	var _joined := keg.hit_crew.connect(_tell_sent)
	var takes := (to - keg.global_position).length() / (speed.length() * SENT_FASTER)
	keg.send(world_root, to, clampf(takes, SENT_S.x, SENT_S.y), grown(RADIUS), SENT_DAMAGE)
	keg = null
	broken_by = "sent"
	_stagger()
	stun_left = maxf(stun_left, CUT_STUN)


# It flies the way the ball rolls, as far as the ball is fast, and comes down on the first machine in that way.
func _where_sent(speed: Vector3) -> Vector3:
	var from := keg.global_position
	var way := speed.normalized()
	var far := clampf(speed.length() * 0.8, SENT_M.x, SENT_M.y)
	var nearest := far + FINDS_M
	var to := from + way * far
	var crew := _crew_near(from + way * far * 0.5, nearest * 0.5 + FINDS_M)
	crew.append(self)
	for foe in crew:
		var off := (foe.global_position - from) * Vector3(1.0, 0.0, 1.0)
		var along := off.dot(way)
		if along > 0.0 and along < nearest and (off - way * along).length() < FINDS_M:
			nearest = along
			to = foe.global_position
	return to


func _tell_sent(at: Vector3) -> void:
	_discover("keg_back", at)


func _go_live() -> void:
	_handle = 0.0
	var mark := _mark()
	if keg == null or mark == null:
		return
	PowderKeg.show_blast(_combat(), mark.center, mark.radius, Palette.HAZARD)
	var ball := _real_ball()
	if _player() != null and mark.contains(ball):
		var out := ((ball - mark.center) * Vector3(1.0, 0.0, 1.0)).normalized()
		hit_player.emit(DAMAGE, out * SHOVE + Vector3.UP * 5.0)
	for foe in _crew_near(mark.center, mark.radius):
		if mark.contains(foe.global_position):
			_hit_crew(foe, PACK_DAMAGE, (foe.global_position - mark.center).normalized() + Vector3.UP * 0.4, PACK_THROW)
	_drop_keg()


func _drop_keg() -> void:
	if keg != null:
		keg.queue_free()
		keg = null


func _on_end() -> void:
	_drop_keg()


func _pose() -> void:
	if phase == Phase.WARN and _t >= GATE_S:
		if keg == null:
			_let_go()
		_roll_keg()
		_sputter -= passed
		if _sputter <= 0.0:
			_sputter = 0.12
			body.burst("fuse_sputter", keg.global_position + Vector3.UP * 0.5 * body_size)
		_try_send()
	_work_gate_and_handle()
	_idle_s = _idle_s + passed if phase == Phase.ROAM and not stunned() else 0.0
	_feed()


func _work_gate_and_handle() -> void:
	if phase == Phase.WARN:
		# It drops like a flap, and bounces once on its hinge.
		var fall := _t / GATE_S
		_gate = fall * fall if fall < 1.0 else 1.0 - 0.16 * maxf(0.0, sin((fall - 1.0) * PI)) * float(fall < 2.0)
		var rise := clampf((_warn_progress() - HANDLE_UP.x) / (HANDLE_UP.y - HANDLE_UP.x), 0.0, 1.0) * CLICKS
		var climbed := (floorf(rise) + smoothstep(0.0, 0.6, rise - floorf(rise))) / CLICKS
		var push := clampf(1.0 - (warn_seconds - _t) / PUSH_S, 0.0, 1.0)
		_handle = HANDLE_M * climbed * (1.0 - push * push)
	else:
		_handle = move_toward(_handle, 0.0, passed * 5.0)
		if _idle_s > 0.1:
			_gate = move_toward(_gate, 0.0, passed / GATE_SHUTS_S)
	body.turn_part("Gate", GATE_DOWN * _gate)
	body.slide_part("Handle", Vector3.UP * _handle)


# Each keg rolls down into the place before it, and a new one is lifted out of the tub into the last.
func _feed() -> void:
	if _idle_s > FEEDS_AFTER:
		for i in 2:
			if not _full[i] and _full[i + 1] and _short[i + 1] <= 0.0:
				_full[i] = true
				_full[i + 1] = false
				_short[i] = PLACE_M
				_turned[i] = _turned[i + 1]
		_lift = _lift + passed if not _full[2] else 0.0
		if _lift >= LIFTS_EVERY:
			_lift = 0.0
			_full[2] = true
			_short[2] = TUB_M
	for i in PLACES.size():
		var part: String = PLACES[i]
		var step := minf(_short[i], FEEDS_MPS * passed)
		_short[i] -= step
		if i < 2:
			_turned[i] = fposmod(_turned[i] - step / PowderKeg.RADIUS, TAU)
			body.slide_part(part, -RACK_WAY * _short[i])
		else:
			body.slide_part(part, Vector3.DOWN * _short[i])
		body.turn_part(part, _turned[i])
		if i > 0:
			body.lend("Part_" + part, not _full[i])
	body.show_load(1.0 if _full[0] else 0.0)


# Kegs on a broken cart are nobody's any more. They fall around it and go off, one after the other.
func _die() -> void:
	var left := _full.count(true) + int(keg != null)
	_drop_keg()
	# Only the ones that go off are drawn, not two more among its wreck.
	body.show_load(0.0)
	for i: int in [1, 2]:
		body.lend("Part_" + PLACES[i], true)
	for i in left:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / left + rotation.y) * SPILL_M
		var spill := _new_keg()
		spill.roll(global_position + Vector3.UP * 0.8 + out * 0.25, global_basis.orthonormalized(), 0.0)
		spill.send(world_root, global_position + out, SPILL_S + 0.12 * i, grown(SPILL_RADIUS), SPILL_DAMAGE, had_hand())
		spilled += 1
	super()


func _reset_tool_for_pool() -> void:
	_drop_keg()
	_full = [true, true, true]
	_short = [0.0, 0.0, 0.0]
	_lift = 0.0
	_idle_s = 0.0
	_gate = 0.0
	_handle = 0.0
