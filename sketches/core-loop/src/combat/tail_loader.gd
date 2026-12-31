extends "res://src/combat/creature_counter.gd"
# The low belt loader of a mine. It fights with its back to the ball: two claws rake rock onto the pan at its nose, a
# belt carries it up the long tail, and the tail throws it off behind, onto the ball and onto whoever of its own stands
# there. Going round the back, as with most machines, is the wrong way. Its nose is open: a ram there jams the belt.

const HP := 62.0
const WARN := 1.25
# The rock is in the air for the last part of the warning, so it lands as the mark is full.
const FLIGHT := 0.35
const LEAD := 0.55
const LEAD_MOST := 7.0
# The mark begins behind the tail. Under the tail nothing falls.
const TAIL_CLEAR := 2.8
const FAN_RADIUS := 11.0
const FAN_HALF_DEG := 21.0
const FAN_REACH := 3.0
const ROCK_DAMAGE := 12.0
const ROCK_SHOVE := 8.0
const PACK_DAMAGE := 34.0
const PACK_THROW := 11.0
# It throws only at what its tail points at, and it turns slowly: whoever is quick gets round to the nose.
const AIM_DEG := 24.0
const HALF_TURN_S := 1.7
# The ball is at the nose when it stands this far round, as the cosine of the angle from straight behind.
const NOSE := 0.45
const JAM_STUN := 2.4
# Where the three heaps come down: share of the fan's length, and degrees off its middle.
const HEAPS := [Vector2(0.38, -9.0), Vector2(0.66, 10.0), Vector2(0.92, -3.0)]
const ARC := 2.6
const SINK_S := 0.45
const RELOAD_S := 0.8

var throws := 0
var jams := 0
var buried := 0
var _rocks: Array[MeshInstance3D] = []
var _heading := Vector3.FORWARD
var _from := Vector3.ZERO
var _thrown := -1.0
var _marked := Vector3.ZERO
var _loaded := 1.0


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 5
	weight = 1.9
	walk_speed = 4.4
	keep_near = 7.0
	keep_far = 13.0
	attack_range = 14.5
	warn_seconds = WARN
	live_seconds = 0.15
	rest_seconds = 2.2
	recovery_seconds = 1.8
	# A knock from behind does not stop the belt. Only the nose does.
	interruptible = false


func _build_tool() -> void:
	_crew.free()
	_crew = null
	machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
	for i in HEAPS.size():
		var rock: MeshInstance3D = machine.shot()
		rock.name = "Rock%d" % i
		rock.top_level = true
		rock.visible = false
		add_child(rock)
		_rocks.append(rock)


func _turn_body(yaw: float, half_turn_seconds: float) -> void:
	super(yaw, maxf(half_turn_seconds, HALF_TURN_S))


func _wants_attack(to_ball: Vector3) -> bool:
	return super(to_ball) and to_ball.length() > TAIL_CLEAR and _behind(to_ball) >= cos(deg_to_rad(AIM_DEG))


# 1 when the ball is where its tail points, -1 when it is straight before its nose.
func _behind(to_ball: Vector3) -> float:
	var out := global_basis.orthonormalized().z
	return Vector2(out.x, out.z).normalized().dot(Vector2(to_ball.x, to_ball.z).normalized())


func _commit(_to_ball: Vector3) -> Node3D:
	var aim: Vector3 = _ball() + (target.planar_velocity() * LEAD).limit_length(LEAD_MOST) - global_position
	aim.y = 0.0
	_heading = aim.normalized() if aim.length() > 0.5 else global_basis.orthonormalized().z
	_facing(_heading)
	_thrown = -1.0
	machine.throw_at(1.0 - FLIGHT / warn_seconds)
	machine.show_load(1.0)
	_loaded = 1.0
	_marked = global_position + _heading * grown(TAIL_CLEAR)
	return _seat_strike(Telegraph.wedge(world_root, terrain, Threat.Type.INSTANT, _marked, _heading, grown(FAN_RADIUS), FAN_HALF_DEG, FAN_REACH))


func _go_live() -> void:
	throws += 1
	var fan := telegraph()
	if fan == null:
		return
	for i in _rocks.size():
		machine.burst("timber_dust", _heap(i) + Vector3.UP * 0.4)
	_bury(fan)
	var ball := _real_ball()
	if _player() != null and fan.contains(ball):
		hit_player.emit(ROCK_DAMAGE, _heading * ROCK_SHOVE + Vector3.UP * 3.0)


# What it throws falls on everyone.
func _bury(fan: Node3D) -> void:
	var before := buried
	for other: Node3D in AttackBudget.nearby_units(_marked + _heading * grown(FAN_RADIUS) * 0.5, grown(FAN_RADIUS), get_tree(), "enemy"):
		if other == self or not is_instance_valid(other) or other.is_dead() or not fan.contains(other.global_position):
			continue
		buried += 1
		other.knock(_heading + Vector3.UP * 0.35, PACK_THROW)
		if fleet != null and fleet.combat != null:
			fleet.combat.strike(other, "shell", PACK_DAMAGE)
	if buried > before and fleet != null:
		fleet.discover("belt_throw", _marked)


func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	note_player_bait(kind_hit)
	if phase == Phase.WARN and kind_hit in ["ram", "slam"] and _behind(_flat_to_ball()) <= -NOSE:
		_jam()


# Hit on the open nose while the belt runs: the load falls back on it and it stands there with its claws open.
func _jam() -> void:
	jams += 1
	broken_by = "jammed"
	_loaded = 0.0
	machine.show_load(0.0)
	machine.burst("crack_debris", global_position - global_basis.orthonormalized().z * 1.6 + Vector3.UP, 16)
	if fleet != null:
		fleet.discover("belt_throw", global_position)
	_stagger()
	stun_left = maxf(stun_left, JAM_STUN)
	_rest = maxf(_rest, JAM_STUN)


func _heap(i: int) -> Vector3:
	var way := _heading.rotated(Vector3.UP, deg_to_rad(HEAPS[i].y))
	var at := _marked + way * grown(FAN_RADIUS) * float(HEAPS[i].x)
	return Vector3(at.x, Telegraph.ground_under(terrain, at), at.z)


func _pose() -> void:
	var delta := get_physics_process_delta_time()
	if phase == Phase.WARN and _thrown < 0.0 and _t >= warn_seconds - FLIGHT:
		_thrown = 0.0
		_from = machine.mouth()
		_loaded = 0.0
		machine.show_load(0.0)
	elif _thrown >= 0.0:
		_thrown += delta
		if _thrown > FLIGHT + SINK_S:
			_thrown = -1.0
			for rock in _rocks:
				rock.visible = false
	elif phase == Phase.ROAM and _loaded < 1.0 and not stunned() and not recovering():
		_loaded = minf(1.0, _loaded + delta / RELOAD_S)
		machine.show_load(_loaded)
	if _thrown >= 0.0:
		_fly()


# Only a picture on its way to where it hurts. It touches nothing.
func _fly() -> void:
	var u := clampf(_thrown / FLIGHT, 0.0, 1.0)
	var sunk := clampf((_thrown - FLIGHT) / SINK_S, 0.0, 1.0)
	var motion := _creature_motion()
	for i in _rocks.size():
		var at := _from.lerp(_heap(i), u) + Vector3.UP * (ARC * 4.0 * u * (1.0 - u) + 0.35 * u - 0.9 * sunk * sunk)
		var turn := Basis.from_euler(Vector3(5.0 + i, 2.0 * i, 3.0 - i) * u * motion)
		_rocks[i].visible = true
		_rocks[i].global_transform = Transform3D(turn.scaled(Vector3.ONE * (0.8 + 0.12 * i) * body_size), at)


func _reset_tool_for_pool() -> void:
	_thrown = -1.0
	_loaded = 1.0
	for rock in _rocks:
		rock.visible = false
