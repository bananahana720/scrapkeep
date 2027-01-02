extends RefCounted

# What Tally throws on the beat plants a copper beacon where it strikes, or where it has run out. For a moment it draws the
# machines near it together. A ball that rolls over it is thrown on along its own way, and those that stand round it then ring as
# if it had rammed them: the next press throws them, up to as many as the ball can carry.
const TallyKit := preload("res://src/combat/tally_kit.gd")
const Effects := preload("res://src/combat/effects.gd")
const Palette := preload("res://src/core/palette.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const STANDS_S := 4.0
# A ball right behind its throw would take it before it has drawn anyone.
const WARMS_S := 0.3
const DRAWS_M := 16.0
const DRAWS_MPS := 16.0
# How soon they slow down before it: so many metres a second for each metre that is left.
const EASES := 4.0
const HOLDS_S := 0.05
# They come to stand round it, not in one another.
const CLOSE_M := 2.0
const TAKES_M := 4.5
const TAPS_M := 8.0

var player: PlayerBall
var effects: Effects
var tally: TallyKit
# Whether the player carries or threw it: that one it leaves alone.
var spares := Callable()
var taps := Callable()
var _at := Vector3.ZERO
var _left := 0.0
var _tick := 0.0
var _drawn: Array[int] = []


func stands() -> bool:
	return _left > 0.0


func place() -> Vector3:
	return _at


func plant(at: Vector3) -> void:
	_at = at
	_left = STANDS_S
	_note()
	_tick = Weapons.GATHER_TICK
	tally.mark_thrown(_at, TAKES_M, STANDS_S)
	effects.ring(_at, DRAWS_M, Palette.COPPER)


func clear() -> void:
	if _left > 0.0:
		_left = 0.0
		tally.unmark_thrown()


func step(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		tally.unmark_thrown()
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = Weapons.GATHER_TICK
		_note()
	_lead()
	var ball := player.ball_position()
	if STANDS_S - _left < WARMS_S or ball.slide(Vector3.UP).distance_to(_at.slide(Vector3.UP)) > TAKES_M or absf(ball.y - _at.y) > Weapons.TRACK_HEIGHT:
		return
	if player.planar_velocity().length() < 1.0:
		return
	player.push_on(Weapons.TRACK_PUSH)
	effects.ring(_at, TAPS_M, Palette.ARC)
	clear()
	# The nearest first.
	var near := _round(TAPS_M)
	near.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool: return _far(a) < _far(b))
	var rings: Array[EnemyBase] = taps.call(near)
	for enemy in rings:
		effects.arc(_at + Vector3.UP, enemy.global_position + Vector3.UP, Palette.ARC)


# Whom it draws. Looked up now and then only, for a horde is large.
func _note() -> void:
	_drawn.clear()
	for enemy in _round(DRAWS_M):
		_drawn.append(enemy.get_instance_id())


# They are led, not struck: nobody is hurt by it, and a light one comes as fast as a heavy one.
func _lead() -> void:
	for id in _drawn:
		var enemy := instance_from_id(id) as EnemyBase if is_instance_id_valid(id) else null
		if enemy == null or enemy.is_dead() or enemy.is_knocked() or spares.call(id):
			continue
		var inward := (_at - enemy.global_position).slide(Vector3.UP)
		var far := inward.length()
		if far > CLOSE_M:
			enemy.apply_field_velocity(inward / far * minf((far - CLOSE_M) * EASES, DRAWS_MPS), 0.0, 0.0, HOLDS_S)


# The machines that near. Not those that are too heavy to be moved, nor the scraps of a swarm, nor those
# on another floor, nor what the player carries or threw.
func _round(reach: float) -> Array[EnemyBase]:
	var near: Array[EnemyBase] = []
	for one: Node3D in player.get_tree().get_nodes_in_group("enemy"):
		var enemy := one as EnemyBase
		if enemy != null and not enemy.is_dead() and enemy.lets_through() and enemy.get("swarm") == null and absf(enemy.global_position.y - _at.y) <= Weapons.TRACK_HEIGHT \
			and not spares.call(enemy.get_instance_id()) and _far(enemy) <= reach:
			near.append(enemy)
	return near


func _far(enemy: EnemyBase) -> float:
	return (_at - enemy.global_position).slide(Vector3.UP).length()
