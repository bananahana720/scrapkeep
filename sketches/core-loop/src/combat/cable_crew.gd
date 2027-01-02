extends "res://src/combat/creature_counter.gd"

# A crew that shoots a line down a lane, and the ball wins the pull. A rolling ball tears the machine off its
# feet and drags it behind through its own pack until the line breaks: every machine it hits is bowled over.
# A standing or slow ball is jerked once and hurt, and the jerk takes no speed off a slow one that still rolls.
# The line never changes how a rolling ball moves.
# The line takes its time down the lane: it gets a ball only where its head is, never one behind it or still ahead.

const SpeedTier := preload("res://src/movement/speed_tier.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const Flail := preload("res://src/combat/flail.gd")
const CableView := preload("res://src/combat/cable_view.gd")
const MachineDin := preload("res://src/combat/machine_din.gd")

# From the machine to the end of the lane.
const BITE_S := 0.4
# From the middle of the head of the line to the middle of a ball that it touches.
const HEAD_REACH := Tuning.RADIUS + 0.6
const JERK_DAMAGE := 8.0
const JERK_ON := 9.0
const JERK_UP := 4.0
# A ball slower than this counts as standing: it is thrown towards the crew whichever way it creeps.
const CREEP := 1.5
const TOW_S := 3.5
const GET_UP_S := 1.3
const STAND_S := 0.35
# The line is wound in to this length while it tows, so the machine swings where the player sees it.
const TOW_LENGTH := 6.5
const WIND_IN := 14.0
const TEAR_UP := 8.0
const TAUT := 9.0
# Stuck behind something, the line breaks once it is stretched this far.
const STRETCH := 7.0
const KEEP_OFF := 2.6
const SCRAPE := 7.0
const HOP_EVERY := 6.0
const HOP := 4.0
const BOUNCE := 0.45
const BOUNCE_FROM := 4.0
const LYING := 1.2
const HIT_COST := 0.12

var lane_length := 20.0
var lane_width := 2.4
var anchor_at := Vector3.UP
var jerked := 0
var towed := 0
var bowled := 0

var _tow_left := 0.0
var _worn_out := false
var _down_left := 0.0
var _length := 0.0
var _tow_v := Vector3.ZERO
var _ran := 0.0
var _bitten := false
var _head_m := 0.0
var _hit_at := {}
var _tow_clock := 0.0
var _line: CableView
var _din := MachineDin.new(self)


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	if _line == null:
		_line = _new_line()
		add_child(_line)
	_reset_tow()


func _new_line() -> CableView:
	return CableView.new(self)


func anchor() -> Vector3:
	return global_position + global_basis.orthonormalized() * anchor_at * body_size


# Where its line is drawn from.
func line_from() -> Vector3:
	return anchor()


# How much of the lane the head of the line has behind it.
func flown() -> float:
	return clampf(_t / BITE_S, 0.0, 1.0) if phase == Phase.LIVE else 1.0


func towing() -> bool:
	return _tow_left > 0.0


# On the line, or on the floor after it broke.
func torn_off() -> bool:
	return _tow_left > 0.0 or _down_left > 0.0


# Where the ball will be when the head of the line is there. Only a rolling ball is led: it wins when it is caught.
func _lead_aim(to_ball: Vector3) -> Vector3:
	if _player() == null or _player().speed_tier() < SpeedTier.CRUISE:
		return to_ball
	var motion: Vector3 = _player().planar_velocity()
	var now := _flat_way(_real_ball() - global_position)
	var aim := now + motion * (warn_seconds + BITE_S * 0.5)
	for i in 3:
		aim = now + motion * (warn_seconds + BITE_S * minf(1.0, aim.length() / lane_length))
	return aim


func _wants_attack(to_ball: Vector3) -> bool:
	var aim := _lead_aim(to_ball)
	return to_ball.length() <= attack_range and aim.length() <= lane_length and aim.length() > KEEP_OFF


func _commit(to_ball: Vector3) -> Node3D:
	_bitten = false
	var aim := _lead_aim(to_ball)
	_facing(aim)
	var lane := _commit_lane(Threat.Type.LANE, global_position, aim, lane_length, lane_width) as Telegraph
	lane.body_mps = lane_length / BITE_S
	lane.run_body(0.0, HEAD_REACH)
	return lane


func _go_live() -> void:
	_head_m = 0.0
	var lane := telegraph() as Telegraph
	if lane != null:
		_line.cast(lane.dir, lane_length)
	_bite()


func _live(_delta: float) -> bool:
	return not _bitten and not _bite() and _t < BITE_S


func _bite() -> bool:
	var player = _player()
	var lane := telegraph() as Telegraph
	if lane == null:
		return false
	var was := _head_m
	_head_m = flown() * lane_length
	lane.run_body(_head_m, HEAD_REACH)
	if player == null:
		return false
	var along := (_real_ball() - lane.center).dot(lane.dir)
	if along > _head_m + HEAD_REACH or along < minf(was, _head_m - HEAD_REACH) or not lane.contains(_real_ball()):
		return false
	if player.has_method("in_set_piece") and player.in_set_piece():
		return false
	_bitten = true
	if player.speed_tier() < SpeedTier.CRUISE:
		_jerk(player)
	else:
		_tear_off(player)
	return true


func _jerk(player) -> void:
	jerked += 1
	_line.tie(player)
	_line.snap()
	hit_player.emit(JERK_DAMAGE, Vector3.ZERO)
	var pull := _flat_way(_jerk_to() - _real_ball()).normalized() * JERK_ON
	var roll: Vector3 = player.planar_velocity()
	if roll.length() > CREEP:
		pull -= roll.normalized() * minf(pull.dot(roll.normalized()), 0.0)
	player.crowd_control(String(row["mechanic"]), (pull + Vector3.UP * JERK_UP) / maxf(get_physics_process_delta_time(), 0.001), false)


# Where a jerked ball is thrown.
func _jerk_to() -> Vector3:
	return global_position


func take_in_tow() -> void:
	_tear_off(_player())
	_end()


func _tear_off(player) -> void:
	towed += 1
	_tow_left = TOW_S
	_down_left = GET_UP_S
	soa_dirty = true
	_length = maxf(TOW_LENGTH, global_position.distance_to(_real_ball()))
	_tow_v = player.state.velocity * 0.5 + Vector3.UP * TEAR_UP
	_ran = 0.0
	_hit_at.clear()
	_line.tie(player)
	_din.clank("tow_clank")
	open_ring_out()
	_on_torn_off()


func _on_torn_off() -> void:
	pass


func _on_end() -> void:
	if phase == Phase.LIVE and not _bitten:
		broken_by = "missed"
		_line.snap()
	if torn_off():
		recover_left = _tow_left + _down_left
		_aim_yaw = INF


func _move_body(delta: float, desired: Vector3) -> void:
	if not torn_off():
		super(delta, desired)
		return
	_tow_clock += delta
	_knock = Vector3.ZERO
	if towing():
		_tow_left -= delta
		_din.rattle("tow_rattle", delta)
		_pull_along(delta)
	else:
		_down_left -= delta
		collision_layer = 0
		set_collision_layer_value(3, true)
	_fall(delta)
	_pose_torn_off()
	if _down_left <= 0.0:
		_stand_up()
	if not _rings_out(false):
		_rescue()


func _moves_own_way() -> bool:
	return phase != Phase.ROAM or torn_off()


func _step_counter(delta: float, tick_dt: float) -> void:
	super(delta, tick_dt)
	if towing():
		if machine != null:
			machine.panic(delta, _creature_motion())
		elif _eye != null:
			_eye.panic(delta, _creature_motion())


func _pull_along(delta: float) -> void:
	var player = _player()
	var out: Vector3 = global_position - player.ball_position()
	var far := maxf(out.length(), 0.01)
	_length = move_toward(_length, TOW_LENGTH, WIND_IN * delta)
	if not towing() or far > _length + STRETCH:
		_break_line()
		return
	# Nothing rolls against a machine that is swinging through the air.
	collision_layer = 0
	var way := out / far
	var ball_v: Vector3 = player.state.velocity
	if far > _length:
		var most := ball_v.dot(way) - (far - _length) * TAUT
		_tow_v += way * minf(0.0, most - _tow_v.dot(way))
	elif far < KEEP_OFF:
		_tow_v += way * maxf(0.0, ball_v.dot(way) + 1.0 - _tow_v.dot(way))
	_bowl_over(player)


func _break_line() -> void:
	_tow_left = 0.0
	recover_left = _down_left
	_line.snap()
	if _worn_out:
		take_damage(hp)


# On the line it holds together, whatever strikes it. It falls apart when the line breaks.
func take_damage(amount: float) -> float:
	if towing() and amount >= hp:
		_worn_out = true
		amount = maxf(hp - 1.0, 0.0)
	return super(amount)


func _fall(delta: float) -> void:
	_tow_v.y -= GRAVITY * delta
	if is_on_floor():
		var flat := Vector3(_tow_v.x, 0.0, _tow_v.z)
		_ran += flat.length() * delta
		flat = flat.move_toward(Vector3.ZERO, SCRAPE * delta * (1.0 if towing() else 3.0))
		_tow_v = Vector3(flat.x, _tow_v.y, flat.z)
		if towing() and _ran >= HOP_EVERY:
			_ran = 0.0
			_tow_v.y = HOP
	var fell := -_tow_v.y
	var was_down := is_on_floor()
	velocity = _tow_v
	_sweep()
	_tow_v = velocity
	if is_on_floor() and not was_down and fell > BOUNCE_FROM:
		_tow_v.y = fell * BOUNCE
		_clatter()


func _clatter() -> void:
	if fleet != null and fleet.combat != null and _creature_motion() > 0.0 and drawn_near():
		fleet.combat.effects.spark(global_position + Vector3.DOWN * half_height * 0.5, Palette.SODIUM)


# Face down behind the line, rolling from side to side, and back on its feet at the end.
func _pose_torn_off() -> void:
	var lie := clampf(_down_left / STAND_S, 0.0, 1.0) * minf(1.0, _tow_clock * 6.0)
	var to_ball := _flat_way(_real_ball() - global_position)
	if towing() and to_ball.length() > 0.5:
		rotation.y = _facing_yaw(to_ball)
	rotation.x = LYING * lie
	rotation.z = 0.7 * sin(_tow_clock * 7.0) * lie * (1.0 if towing() else 0.0)


func _stand_up() -> void:
	_down_left = 0.0
	_worn_out = false
	_tow_clock = 0.0
	rotation = Vector3(0.0, rotation.y, 0.0)
	_tow_v = Vector3.ZERO


func _bowl_over(player) -> void:
	var combat = fleet.combat if fleet != null else null
	if combat == null:
		return
	var scale := maxf(Flail.MIN_SPEED_SCALE, _tow_v.length() / player.tuning.tier_cruise())
	for other in AttackBudget.nearby_units(global_position, 6.0, get_tree(), "enemy"):
		if other == self or DamageDoor.dead(other) or not Flail.touching(self, other):
			continue
		var id: int = other.get_instance_id()
		if _tow_clock - float(_hit_at.get(id, -INF)) < Flail.HIT_GAP:
			continue
		_hit_at[id] = _tow_clock
		bowled += 1
		combat.flail_hit(other, Flail.BASE_DAMAGE * scale, global_position, Flail.KNOCK * scale)
		last_damage_source = "flail"
		take_damage(max_hp * HIT_COST)


func _die() -> void:
	super()
	if _line != null:
		_line.snap()


func _reset_tow() -> void:
	_tow_left = 0.0
	_down_left = 0.0
	_worn_out = false
	_tow_clock = 0.0
	_bitten = false
	_hit_at.clear()
	if _line != null:
		_line.hide_line()


func reset_for_pool() -> void:
	_reset_tow()
	super()


static func _flat_way(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
