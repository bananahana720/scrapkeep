extends RefCounted

# Ram, then answer. The machine that the ball rammed last, or that a blow wrecked close before it, rings for a moment.
# The first press after that, a shot, a slam or a dash, throws it where the player looks. On a beat of the music it flies
# faster, hits harder and goes through everything on its way. Off the beat it stops in the first machine it meets.
# Without a press its wreck flies where the ram sent it, as ever, and then rides before the ball until the ring ends.
# Nothing here touches the ball or the aim.
const Weapons := preload("res://src/combat/weapons.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# How long it rings at least. The ring ends just after a beat, so its last chance is a good one.
const RING_S := 1.2
# A throw from farther off than this would not read as the player's own.
const FAR_M := 24.0
# A machine wrecked this near before the rolling ball rings as a rammed one does.
const NEAR_M := 20.0
const BEFORE := 0.2
const ROLLS_MPS := 3.0
# A blow that counts as a ram but came from farther than this, such as a blast, rings nothing.
const TOUCHES_M := 3.0
# m/s over the ball's own speed, off and on the beat.
const PLAIN_MPS := 6.0
const BEAT_MPS := 13.0
const LEAST_MPS := 18.0
const BEAT_HITS := 2.5
const LIFT_MPS := 2.0
const ASIDE_MPS := 14.0
const ASIDE_AHEAD := 0.6
# A wreck stays this many seconds in the air once it is thrown.
const FLIES_S := 1.1
# It goes for the machine nearest the line of sight, if one stands within this angle of it, or straight on.
const NEAR_LINE := deg_to_rad(9.0)
const REACH_M := 34.0
const STRAIGHT_M := 18.0
const STEEPEST := 0.6
# Where a wreck that has run out rides: so far before the ball.
const GAP_M := 2.4
const OVER_M := 0.8
const CATCH_UP_S := 0.08
const CATCH_UP_MPS := 16.0
const WALLS := 1


# The machine that rings. One that lives has no wreck yet.
class Ring:
	var enemy: EnemyBase
	var id := 0
	var wreck := {}
	var left := 0.0
	# Whether it rides before the ball and is no obstacle for it.
	var held := false

	func lives() -> bool:
		return is_instance_valid(enemy) and not enemy.is_dead()

	func at() -> Vector3:
		return enemy.global_position if wreck.is_empty() else wreck["at"]

	func radius() -> float:
		return enemy.radius if wreck.is_empty() else wreck["radius"]


# A machine that lives and was thrown.
class Flight:
	var on_beat := false
	var going := Vector3.ZERO
	var until := 0.0


# What combat does for a throw: strike(enemy, kind, force), wreck(enemy, way, speed) -> its hulk or {}, heft() -> float,
# meets(enemy) -> whether a thrown machine can hit it, tell(enemy, from, way, on_beat).
var strike: Callable
var wreck: Callable
var heft: Callable
var meets: Callable
var tell: Callable
# () -> the way the player looks.
var looks: Callable
var player: PlayerBall
var ringing: Ring
var _flying := {}
var _sent: Array[Dictionary] = []
var _clock := 0.0
var _wall := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WALLS)


static func on() -> bool:
	return ChallengeDials.f("beat.answer") > 0.0


static func pin_damage(speed: float) -> float:
	return minf(Weapons.PIN_CAP, Weapons.PIN_BASE + Weapons.PIN_PER_SPEED * speed)


## Where the machines that live and were thrown flew in this step: from, to.
func flown(delta: float) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for id: int in _flying:
		var enemy := instance_from_id(id) as EnemyBase
		if enemy != null:
			out.append(PackedVector3Array([enemy.global_position - enemy.velocity * delta, enemy.global_position]))
	return out


func clear() -> void:
	_let_go()
	_flying.clear()
	# Combat moves no wreck now, so none may hang in the air.
	for hulk in _sent:
		breaks_up(hulk)
	_sent.clear()


# A ram, told before it does its damage.
func rammed(enemy: EnemyBase) -> void:
	if not on() or not enemy.lets_through() or enemy.is_dead() or enemy.global_position.distance_to(player.ball_position()) > Tuning.RADIUS + enemy.radius + TOUCHES_M:
		return
	_ring(enemy, {})
	enemy.keeps_body = true
	# It starts no blow of its own while the player has it.
	AttackBudget.clock_out(enemy, ringing.left)
	if not enemy.died.is_connected(_ended):
		var _told := enemy.died.connect(_ended.bind(enemy).unbind(2), CONNECT_ONE_SHOT)


# Whether a machine that ends here is the player's to throw.
func takes(enemy: EnemyBase) -> bool:
	if not on() or enemy == null or not enemy.lets_through() or enemy.body_stays():
		return false
	var to := enemy.global_position - player.ball_position()
	var way := player.state.velocity.slide(Vector3.UP)
	return to.length() <= NEAR_M and way.length() > ROLLS_MPS and to.slide(Vector3.UP).normalized().dot(way.normalized()) >= BEFORE


# `hulk` is what combat rolls on of a wrecked machine.
func wrecked(enemy: EnemyBase, hulk: Dictionary) -> void:
	if on() and enemy != null and enemy.lets_through() and not enemy.body_stays():
		_ring(enemy, hulk)


func _ring(enemy: EnemyBase, hulk: Dictionary) -> void:
	_let_go()
	ringing = Ring.new()
	ringing.enemy = enemy
	ringing.id = enemy.get_instance_id()
	ringing.wreck = hulk
	if not hulk.is_empty():
		hulk["whole"] = true
	ringing.left = MusicBeat.past_a_beat(RING_S)


func _let_go() -> void:
	if ringing == null:
		return
	if ringing.held:
		_set_down(ringing)
		_make_way(ringing)
	if is_instance_valid(ringing.enemy):
		ringing.enemy.keeps_body = false
	if ringing.wreck.has("rides"):
		ringing.wreck["left"] = 0.0
		var _rode: bool = ringing.wreck.erase("rides")
	var _whole: bool = ringing.wreck.erase("whole")
	ringing = null


func step(delta: float) -> void:
	_clock += delta
	if not _sent.is_empty():
		_sent = _sent.filter(func(hulk: Dictionary) -> bool: return hulk.has("whole"))
	for id: int in _flying.keys():
		var flight: Flight = _flying[id]
		if _clock > flight.until or not is_instance_id_valid(id):
			var _landed: bool = _flying.erase(id)
	if ringing == null:
		return
	ringing.left -= delta
	var line: Vector3 = looks.call()
	if ringing.left <= 0.0 or (ringing.wreck.is_empty() and not ringing.lives()):
		_let_go()
	elif player.struck_out and ringing.at().distance_to(player.ball_position()) <= FAR_M:
		_throw(line)
	elif ringing.wreck.is_empty():
		_ride_alive(delta, line)
	else:
		_ride(delta, line)


# Whether the ball rolls toward it. A ball that a heavy machine threw back must not have it pulled through itself.
func _ahead() -> bool:
	var rolls := player.state.velocity.slide(Vector3.UP)
	return rolls.length() > ROLLS_MPS and (ringing.at() - player.ball_position()).dot(rolls) > 0.0


# Whether the ball is about to run past a wreck that flies slower than it rolls.
func _caught_up(flies: Vector3) -> bool:
	var rolls := player.state.velocity.slide(Vector3.UP)
	var way := rolls.normalized()
	return flies.dot(way) < rolls.length() and (ringing.at() - player.ball_position()).dot(way) < Tuning.RADIUS + ringing.radius() + GAP_M


# One that nobody threw falls beside the ball's way, or the ball would ram it a second time.
func _make_way(held: Ring) -> void:
	if not is_instance_valid(held.enemy) or held.enemy.is_dead():
		return
	var rolls := player.state.velocity.slide(Vector3.UP).normalized()
	var side := rolls.cross(Vector3.UP)
	var off := held.enemy.global_position - player.ball_position()
	held.enemy.redirect_knock((side if off.dot(side) >= 0.0 else -side) + rolls * ASIDE_AHEAD, ASIDE_MPS, LIFT_MPS)


func _set_down(held: Ring) -> void:
	if is_instance_valid(held.enemy):
		held.enemy.clear_field_velocity()
		player.put_down(held.enemy)


# One that lives rides too, once its own flight is slower than the ball. It is no obstacle meanwhile.
func _ride_alive(delta: float, sight: Vector3) -> void:
	var enemy := ringing.enemy
	if not ringing.held:
		if enemy.knocked_speed() > player.state.velocity.length() or enemy.is_big_body() or not _ahead():
			return
		ringing.held = true
		enemy.end_throw()
		# What it was about to do is off.
		enemy.knockdown(ringing.left, Vector3.UP, 0.01)
		player.hold_ahead(enemy)
	elif not _ahead():
		_set_down(ringing)
		ringing.held = false
		return
	enemy.apply_field_velocity(_along(delta, sight), 0.0, 0.0, 0.05)
	enemy.velocity.y = clampf((player.ball_position().y + OVER_M - enemy.global_position.y) / CATCH_UP_S, -CATCH_UP_MPS, CATCH_UP_MPS)


# A wreck rides once its own flight has run out or the ball has caught up with it. Combat moves it by its velocity, and it
# hits nothing meanwhile. Its body stays whole until it is thrown and hits, or the ring ends.
func _ride(delta: float, sight: Vector3) -> void:
	var hulk := ringing.wreck
	var speed: Vector3 = hulk["vel"]
	var left: float = hulk["left"]
	if not hulk.has("rides") and left > delta * 2.0 and speed.length() > Weapons.PIN_MIN_SPEED + 1.0 and not _caught_up(speed):
		return
	if not _ahead():
		_let_go()
	else:
		hulk["rides"] = true
		hulk["left"] = 1.0
		hulk["vel"] = _along(delta, sight)


# The speed that brings the ringing machine to its place before the ball, and keeps it there.
func _along(delta: float, sight: Vector3) -> Vector3:
	var rolls := player.state.velocity
	var way := rolls.slide(Vector3.UP)
	way = way.normalized() if way.length() > ROLLS_MPS else sight.slide(Vector3.UP).normalized()
	var place := player.ball_position() + rolls * delta + way * (Tuning.RADIUS + ringing.radius() + GAP_M) + Vector3.UP * OVER_M
	return rolls + ((place - ringing.at()) / CATCH_UP_S).limit_length(CATCH_UP_MPS)


func _throw(sight: Vector3) -> void:
	var held := ringing
	var from := held.at()
	var on_beat := MusicBeat.on_time()
	var target := _aimed_at(sight)
	var to := (target.global_position if target != null else player.ball_position() + sight.slide(Vector3.UP).normalized() * STRAIGHT_M) - from
	var way := to.slide(Vector3.UP).normalized()
	var speed := maxf(LEAST_MPS, player.state.velocity.slide(Vector3.UP).length() + (BEAT_MPS if on_beat else PLAIN_MPS))
	ringing = null
	if held.wreck.is_empty():
		if held.held:
			_set_down(held)
		held.enemy.redirect_knock(way, speed, LIFT_MPS)
		var flight := Flight.new()
		flight.on_beat = on_beat
		flight.going = way * speed
		flight.until = _clock + FLIES_S
		_flying[held.id] = flight
	else:
		var _rode: bool = held.wreck.erase("rides")
		held.wreck["hit"] = {held.id: true}
		# A wreck flies in a straight line, so up or down a slope it needs the height of what it goes for.
		var climbs := clampf(to.y / maxf(to.slide(Vector3.UP).length(), 1.0), -STEEPEST, STEEPEST) if target != null else 0.0
		_send(held.wreck, (way + Vector3.UP * climbs) * speed, on_beat)
	tell.call(held.enemy if is_instance_valid(held.enemy) else null, from, way * speed, on_beat)


func _ended(enemy: EnemyBase) -> void:
	var id := enemy.get_instance_id()
	if _flying.has(id):
		_flies_on(enemy, _flying[id])
	elif ringing != null and ringing.id == id and ringing.wreck.is_empty():
		_wreck_rides()


# A thrown machine that ends in the air, by its own hit or by a shot of the player's, flies on as a wreck.
func _flies_on(enemy: EnemyBase, flight: Flight) -> void:
	var _gone: bool = _flying.erase(enemy.get_instance_id())
	var hulk: Dictionary = wreck.call(enemy, flight.going, flight.going.length())
	if not hulk.is_empty():
		_send(hulk, flight.going, flight.on_beat)
		if enemy.body_stays():
			breaks_up(hulk)


# So does one that ends while it rings: its wreck rings on.
func _wreck_rides() -> void:
	if ringing.held:
		player.put_down(ringing.enemy)
		ringing.held = false
	if ringing.enemy.body_stays():
		# It lies down by itself. Only alive can it be thrown.
		ringing = null
		return
	var going := ringing.enemy.velocity.slide(Vector3.UP)
	if going.length() < 0.1:
		going = player.state.velocity.slide(Vector3.UP)
	ringing.wreck = wreck.call(ringing.enemy, going, maxf(going.length(), Weapons.PIN_MIN_SPEED + 1.0))
	if ringing.wreck.is_empty():
		ringing = null
	else:
		ringing.wreck["whole"] = true


func _send(hulk: Dictionary, velocity: Vector3, on_beat: bool) -> void:
	var mult: float = hulk["mult"]
	hulk["vel"] = velocity
	hulk["left"] = FLIES_S
	hulk["thrown"] = true
	hulk["whole"] = true
	_sent.append(hulk)
	hulk["once"] = not on_beat
	hulk["mult"] = mult * (BEAT_HITS if on_beat else 1.0)


func _aimed_at(sight: Vector3) -> Node3D:
	var best: Node3D = null
	var nearest := NEAR_LINE
	var line := sight.slide(Vector3.UP)
	for other: Node3D in player.get_tree().get_nodes_in_group("enemy"):
		var to := (other.global_position - player.ball_position()).slide(Vector3.UP)
		if other.get_instance_id() == ringing.id or to.length() > REACH_M or to.length() < 1.0 or not meets.call(other):
			continue
		var off := line.angle_to(to)
		if off < nearest:
			nearest = off
			best = other
	return best


# How hard this live machine hits another, times as hard as one that was only knocked.
func hits(carrier: Node3D) -> float:
	var flight: Flight = _flying.get(carrier.get_instance_id())
	if flight == null:
		return 1.0
	var weighs: float = heft.call()
	return weighs * (BEAT_HITS if flight.on_beat else 1.0)


# A thrown machine pays for what it meets as much as that does. A plain throw is spent there. On the beat it flies on,
# as a wreck if that was its end.
func has_hit(carrier: Node3D, speed: float) -> void:
	var id := carrier.get_instance_id()
	var flight: Flight = _flying.get(id)
	var enemy := carrier as EnemyBase
	if flight == null or enemy == null:
		return
	var force := pin_damage(speed) * hits(carrier)
	flight.going = enemy.velocity.slide(Vector3.UP).normalized() * speed
	if not flight.on_beat:
		# Its wreck stays where it broke.
		var _done: bool = _flying.erase(id)
	strike.call(enemy, "pin", force)
	if not flight.on_beat and is_instance_valid(enemy):
		enemy.end_throw()


# The wreck is done, and its body breaks up where it is.
func breaks_up(hulk: Dictionary) -> void:
	var _whole: bool = hulk.erase("whole")


# Whether a thrown wreck meets a wall in this step.
func meets_wall(hulk: Dictionary, delta: float) -> bool:
	if not hulk.has("thrown"):
		return false
	var speed: Vector3 = hulk["vel"]
	_wall.from = hulk["at"]
	_wall.to = _wall.from + speed * delta
	return not player.get_world_3d().direct_space_state.intersect_ray(_wall).is_empty()
