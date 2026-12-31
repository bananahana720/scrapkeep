extends RefCounted

# Ram, then answer. The machine that the ball rammed last, or that a blow wrecked close before it, rings for a moment.
# The first press after that, a shot, a slam or a dash, throws it where the player looks. On a beat of the music it flies
# faster, hits harder and goes through everything on its way. Off the beat it stops in the first machine it meets.
# Without a press its wreck flies where the ram sent it, as ever, and then rides before the ball until the ring ends.
# Two finds change the way it flies, not how hard it hits: it bounces off a wall once, or a throw on the beat comes back once.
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
# The finds that change a throw, by their effect in build/parts.gd.
const BOUNCES := "throw_bank"
const COMES_BACK := "throw_return"
# After a bounce it goes for a machine within this angle, for no wall is as even as a cushion.
const BANK_LINE := deg_to_rad(20.0)


# The machine that rings. One that lives has no wreck yet.
class Ring:
	var enemy: EnemyBase
	var id := 0
	var wreck := {}
	var left := 0.0
	# Whether it rides before the ball and is no obstacle for it.
	var held := false
	# Whether it came back once already.
	var back := false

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
	var bounced := false
	var back := false


# What combat does for a throw: strike(enemy, kind, force), wreck(enemy, way, speed) -> its hulk or {}, heft() -> float,
# meets(enemy) -> whether a thrown machine can hit it, tell(enemy, from, way, on_beat), find(effect) -> whether the run
# holds it, walled(enemy, at, normal, speed).
var strike: Callable
var wreck: Callable
var heft: Callable
var meets: Callable
var tell: Callable
var find: Callable
var walled: Callable
# () -> the way the player looks.
var looks: Callable
var player: PlayerBall
var ringing: Ring
var _flying := {}
# The thrown wrecks that still fly.
var sent: Array[Dictionary] = []
var _clock := 0.0
var _wall := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WALLS)


static func on() -> bool:
	return ChallengeDials.f("beat.answer") > 0.0


static func pin_damage(speed: float) -> float:
	return minf(Weapons.PIN_CAP, Weapons.PIN_BASE + Weapons.PIN_PER_SPEED * speed)


func clear() -> void:
	_let_go()
	_flying.clear()
	# Combat moves no wreck now, so none may hang in the air.
	for hulk in sent:
		breaks_up(hulk)
		hulk["left"] = 0.0
		# Nor may it come back when play goes on.
		var _over: bool = hulk.erase("thrown")
	sent.clear()


# A ram, told before it does its damage.
func rammed(enemy: EnemyBase) -> void:
	if not on() or not enemy.lets_through() or enemy.is_dead() or enemy.global_position.distance_to(player.ball_position()) > Tuning.RADIUS + enemy.radius + TOUCHES_M:
		return
	_ring(enemy, {})
	_keep()


func _keep() -> void:
	var enemy := ringing.enemy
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
	if not sent.is_empty():
		sent = sent.filter(func(hulk: Dictionary) -> bool: return hulk.has("whole"))
	for id: int in _flying.keys():
		var flight: Flight = _flying[id]
		if _clock > flight.until or not is_instance_id_valid(id):
			var _landed: bool = _flying.erase(id)
			if is_instance_id_valid(id):
				_live_comes_back(instance_from_id(id) as EnemyBase, flight)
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
	return _before(ringing.at())


func _before(at: Vector3) -> bool:
	var rolls := player.state.velocity.slide(Vector3.UP)
	return rolls.length() > ROLLS_MPS and (at - player.ball_position()).dot(rolls) > 0.0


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
	var target := _nearest_to(sight, player.ball_position(), NEAR_LINE, {ringing.id: true})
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
		flight.back = held.back
		flight.going = way * speed
		flight.until = _clock + FLIES_S
		_flying[held.id] = flight
	else:
		var _rode: bool = held.wreck.erase("rides")
		held.wreck["hit"] = {held.id: true}
		# A wreck flies in a straight line, so up or down a slope it needs the height of what it goes for.
		var climbs := _climb(to) if target != null else 0.0
		_send(held.wreck, (way + Vector3.UP * climbs) * speed, on_beat)
	tell.call(held.enemy if is_instance_valid(held.enemy) else null, from, way * speed, on_beat)


static func _climb(to: Vector3) -> float:
	return clampf(to.y / maxf(to.slide(Vector3.UP).length(), 1.0), -STEEPEST, STEEPEST)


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
		hulk["bounced"] = flight.bounced
		hulk["back"] = flight.back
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
		ringing.wreck["back"] = ringing.back


func _send(hulk: Dictionary, velocity: Vector3, on_beat: bool) -> void:
	var mult: float = hulk.get_or_add("heft", hulk["mult"])
	hulk["vel"] = velocity
	hulk["bounced"] = false
	hulk["left"] = FLIES_S
	hulk["thrown"] = true
	hulk["whole"] = true
	sent.append(hulk)
	hulk["once"] = not on_beat
	hulk["mult"] = mult * (BEAT_HITS if on_beat else 1.0)


# The machine nearest to the line from `from` along `line`, if one stands within `within` of it and in reach.
func _nearest_to(line: Vector3, from: Vector3, within: float, but: Dictionary) -> Node3D:
	var best: Node3D = null
	var nearest := within
	var flat := line.slide(Vector3.UP)
	for other: Node3D in player.get_tree().get_nodes_in_group("enemy"):
		var to := (other.global_position - from).slide(Vector3.UP)
		if but.has(other.get_instance_id()) or to.length() > REACH_M or to.length() < 1.0 or not meets.call(other):
			continue
		var off := flat.angle_to(to)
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
	return hulk.has("thrown") and not _wall_before(hulk, delta).is_empty()


func _wall_before(hulk: Dictionary, delta: float) -> Dictionary:
	var speed: Vector3 = hulk["vel"]
	_wall.from = hulk["at"]
	_wall.to = _wall.from + speed * delta
	return player.get_world_3d().direct_space_state.intersect_ray(_wall)


# Whether a wreck that meets a wall flies on from it. Its bounce is as far as a throw, and never into the ground.
func bounces(hulk: Dictionary, delta: float) -> bool:
	if hulk["bounced"] or not _finds(BOUNCES):
		return false
	var wall := _wall_before(hulk, delta)
	var normal: Vector3 = wall["normal"]
	var speed: Vector3 = hulk["vel"]
	var at: Vector3 = hulk["at"]
	var met: Dictionary = hulk["hit"]
	if normal.slide(Vector3.UP).length() < absf(normal.y):
		return false
	var to := _off(speed, normal, at, met)
	hulk["vel"] = to * maxf(speed.slide(Vector3.UP).length(), LEAST_MPS)
	hulk["left"] = FLIES_S
	hulk["bounced"] = true
	walled.call(null, wall["position"], normal, speed.length())
	return true


# The same for a machine that lives. Its own body meets the wall and tells it.
func live_walled(body: Node3D, _at: Vector3, normal: Vector3, _speed: float) -> void:
	var enemy := body as EnemyBase
	var flight: Flight = _flying.get(enemy.get_instance_id()) if enemy != null else null
	if flight == null or flight.bounced or not _finds(BOUNCES):
		return
	var speed := maxf(flight.going.length(), LEAST_MPS)
	flight.bounced = true
	flight.until = _clock + FLIES_S
	flight.going = _off(flight.going, normal, enemy.global_position, {enemy.get_instance_id(): true}).slide(Vector3.UP).normalized() * speed
	enemy.redirect_knock(flight.going, speed, LIFT_MPS)


# The way off a wall: as a ball leaves a cushion, or on to a machine close to that line.
func _off(speed: Vector3, normal: Vector3, at: Vector3, met: Dictionary) -> Vector3:
	var way := speed.slide(Vector3.UP).bounce(normal.slide(Vector3.UP).normalized()).normalized()
	var target := _nearest_to(way, at, BANK_LINE, met)
	if target == null:
		return way
	var to := target.global_position - at
	return to.slide(Vector3.UP).normalized() + Vector3.UP * _climb(to)


# Whether a wreck whose flight is over comes back to the ball and rings again. Only a throw on the beat does, only once,
# and never while another one rings.
func comes_back(hulk: Dictionary) -> bool:
	if not hulk.has("thrown") or hulk["once"] or hulk.get("back", false) or not _calls_back(hulk["at"]):
		return false
	var _over: bool = hulk.erase("thrown")
	ringing = Ring.new()
	ringing.id = hulk["of"]
	ringing.wreck = hulk
	hulk["back"] = true
	hulk["whole"] = true
	hulk["rides"] = true
	hulk["mult"] = hulk["heft"]
	ringing.left = _until_here(hulk["at"])
	return true


func _live_comes_back(enemy: EnemyBase, flight: Flight) -> void:
	if enemy == null or enemy.is_dead() or not flight.on_beat or flight.back or not _calls_back(enemy.global_position):
		return
	_ring(enemy, {})
	_keep()
	ringing.back = true
	ringing.left = _until_here(enemy.global_position)


func _calls_back(from: Vector3) -> bool:
	return ringing == null and _finds(COMES_BACK) and _before(from) and from.distance_to(player.ball_position()) <= REACH_M


# It rings as long as ever once it is there.
func _until_here(from: Vector3) -> float:
	return MusicBeat.past_a_beat(RING_S + from.distance_to(player.ball_position()) / CATCH_UP_MPS)


func _finds(effect: String) -> bool:
	return find.is_valid() and find.call(effect)
