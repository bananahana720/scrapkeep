extends RefCounted

# The robot's hand for the game's main move: ram a machine, then throw it at the next one. It takes every kind that the game
# lets a ball throw (lets_through), big ones too. While a machine rings before the ball the robot looks at the next machine,
# and after its reaction time it presses fire. On the road to a big fight it also steers into machines that lie ahead.

const MachineThrow := preload("res://src/combat/machine_throw.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

const REACH_M := 60.0
const THROW_REACH_M := 30.0
# Nearer than this the thrown machine has no way to fly.
const THROW_CLEAR_M := 6.0
const LEVEL_M := 4.0
# A machine counts as ahead up to this angle beside the way to the goal.
const AHEAD := 0.35
# The big fight has the robot's whole attention from here on.
const FIGHT_CLEAR_M := 60.0
# One machine is not chased for longer than this, and then left alone for a while.
const CHASE_S := 6.0
const LEAVE_S := 12.0
# After this long on the road without one ram the robot drives on to its goal for a while, or many machines that it can't
# catch would keep it for good.
const DRY_S := 12.0
const REST_S := 20.0
const WALLS := 1

var rams := 0
var throws := 0

var _throw: MachineThrow
var _player: PlayerBall
var _chased := {}
var _dry := 0.0
var _rests_until := 0.0
var _left := {}
var _clock := 0.0
var _rings := 0
var _wait := 0.0


func _init(machine_throw: MachineThrow, player: PlayerBall) -> void:
	_throw = machine_throw
	_player = player


# Once a step. Counts the rams and says whether the press that throws is due now.
func due(delta: float, reaction: float) -> bool:
	_clock += delta
	if _throw.ringing == null:
		_rings = 0
		return false
	if _throw.ringing.id != _rings:
		_rings = _throw.ringing.id
		_wait = reaction
		rams += 1
		_dry = 0.0
	_wait -= delta
	if _wait > 0.0 or _wait <= -INF:
		return false
	_wait = -INF
	throws += 1
	return true


func rings() -> bool:
	return _throw.ringing != null


# A machine rings and the press that throws it is still to come.
func waits() -> bool:
	return rings() and _wait > -INF


# A point on the ball's own way.
func ahead() -> Vector3:
	return _player.ball_position() + _player.planar_velocity()


# The machine to throw at while one rings, or null.
func next() -> EnemyBase:
	return _nearest(Vector3.ZERO, THROW_REACH_M, THROW_CLEAR_M)


# The machine to ram on the way to `goal`, or null when the goal is near or nothing lies ahead.
func on_the_way(goal: Vector3, delta: float) -> EnemyBase:
	var way := (goal - _player.ball_position()).slide(Vector3.UP)
	if way.length() < FIGHT_CLEAR_M or _clock < _rests_until:
		return null
	var best := _nearest(way.normalized(), REACH_M, 0.0)
	if best == null or not _chases(best, delta):
		return null
	_dry += delta
	if _dry > DRY_S:
		_dry = 0.0
		_rests_until = _clock + REST_S
		return null
	return best


func _chases(enemy: EnemyBase, delta: float) -> bool:
	var id := enemy.get_instance_id()
	_chased[id] = float(_chased.get(id, 0.0)) + delta
	if float(_chased[id]) <= CHASE_S:
		return true
	_left[id] = _clock + LEAVE_S
	_chased[id] = 0.0
	return false


func _leaves(enemy: EnemyBase) -> bool:
	return float(_left.get(enemy.get_instance_id(), 0.0)) > _clock


# A robot that steers at a machine behind a wall pushes against that wall.
func _sees(enemy: EnemyBase) -> bool:
	var sight := PhysicsRayQueryParameters3D.create(_player.ball_position(), enemy.global_position + Vector3.UP, WALLS)
	return _player.get_world_3d().direct_space_state.intersect_ray(sight).is_empty()


func _nearest(way: Vector3, reach: float, clear: float) -> EnemyBase:
	var ball := _player.ball_position()
	var ringing := 0 if _throw.ringing == null else _throw.ringing.id
	var best: EnemyBase = null
	var nearest := reach
	for node: Node in _player.get_tree().get_nodes_in_group("enemy"):
		var enemy := node as EnemyBase
		if enemy == null or enemy.is_dead() or not enemy.lets_through() or enemy.get_instance_id() == ringing:
			continue
		var to := enemy.global_position - ball
		var far := to.length()
		if far > nearest or far < clear or absf(to.y) > LEVEL_M or _leaves(enemy):
			continue
		if way != Vector3.ZERO and to.slide(Vector3.UP).normalized().dot(way) < AHEAD:
			continue
		if not _sees(enemy):
			continue
		nearest = far
		best = enemy
	return best
