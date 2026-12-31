extends RefCounted

# Ram, then answer. The machine that the ball rammed last, or that a blow wrecked close before it, rings for a moment. The first press after the ram, a shot, a
# slam or a dash, throws it where the player looks. On a beat of the music it flies faster, hits harder and goes through
# everything on its way. Off the beat it stops in the first machine it meets. Without a press all goes as it always did.
# Nothing here touches the ball or the aim.
const Weapons := preload("res://src/combat/weapons.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# How long it rings at least. The ring ends just after a beat, so its last chance is a good one.
const RING_S := 1.2
# A throw from farther off than this would not read as the player's own.
const FAR_M := 24.0
# A machine wrecked this near before the rolling ball rings as a rammed one does.
const NEAR_M := 20.0
const BEFORE := 0.2
# m/s over the ball's own speed, off and on the beat.
const PLAIN_MPS := 6.0
const BEAT_MPS := 13.0
const LEAST_MPS := 18.0
const BEAT_HITS := 2.5
const LIFT_MPS := 2.0
# A wreck stays this many seconds in the air once it is thrown.
const FLIES_S := 1.1
# It goes for the machine nearest the line of sight, if one stands within this angle of it, or straight on.
const NEAR_LINE := deg_to_rad(9.0)
const REACH_M := 34.0
const STRAIGHT_M := 18.0
# Where a wreck that has run out rides: so far before the ball.
const GAP_M := 2.4
const OVER_M := 0.8
const CATCH_UP_S := 0.08
const CATCH_UP_MPS := 16.0
const WALLS := 1

var combat: Node
# The one that rings: {"enemy", "hulk", "left", "ring"}, or empty.
var ringing := {}
# Live machines in flight after a throw, by id: whether it was on the beat, and until when that counts.
var _flying := {}
var _clock := 0.0
var _wall := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WALLS)


func _init(of: Node) -> void:
	combat = of


func clear() -> void:
	ringing = {}
	_flying.clear()


# A ram that the machine lived through.
func rammed(enemy: EnemyBase) -> void:
	if enemy.lets_through() and not enemy.is_dead():
		_ring({"enemy": enemy, "hulk": {}})
		# It starts no blow of its own while the player has it.
		AttackBudget.clock_out(enemy, float(ringing["ring"]))
		if not enemy.died.is_connected(_ended):
			var _told := enemy.died.connect(_ended.bind(enemy).unbind(2), CONNECT_ONE_SHOT)


# Whether a machine that ends here is the player's to throw.
func takes(enemy: EnemyBase, ball: Vector3, rolls: Vector3) -> bool:
	if ChallengeDials.f("beat.answer") <= 0.0 or enemy == null or not enemy.lets_through() or _flying.has(enemy.get_instance_id()):
		return false
	var to := enemy.global_position - ball
	var way := rolls.slide(Vector3.UP)
	return to.length() <= NEAR_M and way.length() > 4.0 and to.slide(Vector3.UP).normalized().dot(way.normalized()) >= BEFORE


# A ram that wrecked it: `hulk` is what combat rolls on.
func wrecked(enemy: Node3D, hulk: Dictionary) -> void:
	_ring({"enemy": enemy, "hulk": hulk})


func _ring(held: Dictionary) -> void:
	_let_go()
	held["ring"] = MusicBeat.past_a_beat(RING_S)
	held["left"] = held["ring"]
	ringing = held


func _let_go() -> void:
	if not ringing.is_empty() and ringing.has("held"):
		_set_down(ringing["enemy"])
	if not ringing.is_empty() and (ringing["hulk"] as Dictionary).has("rides"):
		ringing["hulk"]["left"] = 0.0
		var _rode: bool = (ringing["hulk"] as Dictionary).erase("rides")
	ringing = {}


# Where the ringing machine is now.
func at() -> Vector3:
	if ringing.is_empty():
		return Vector3.INF
	var hulk: Dictionary = ringing["hulk"]
	return hulk["at"] if not hulk.is_empty() else (ringing["enemy"] as Node3D).global_position


func step(delta: float, pressed: bool, looks: Vector3, ball: Vector3, rolls: Vector3) -> void:
	_clock += delta
	for id: int in _flying.keys():
		if _clock > float(_flying[id]["until"]) or not is_instance_id_valid(id):
			var _landed: bool = _flying.erase(id)
	if ringing.is_empty():
		return
	ringing["left"] -= delta
	var hulk: Dictionary = ringing["hulk"]
	var lives: bool = is_instance_valid(ringing["enemy"]) and not ringing["enemy"].is_dead()
	if ringing["left"] <= 0.0 or (hulk.is_empty() and not lives):
		_let_go()
		return
	if pressed and at().distance_to(ball) <= FAR_M:
		_throw(looks, ball, rolls)
		return
	if hulk.is_empty():
		_ride_alive(ringing["enemy"], delta, looks, ball, rolls)
	elif hulk.has("rides") or float(hulk["left"]) <= delta * 2.0 or (hulk["vel"] as Vector3).length() <= Weapons.PIN_MIN_SPEED + 1.0:
		_ride(hulk, delta, looks, ball, rolls)


func _set_down(body: Variant) -> void:
	if is_instance_valid(body):
		(body as EnemyBase).clear_field_velocity()
	combat.ctx.player.put_down(body)


# One that lives rides too, once its own flight is slower than the ball. It is no obstacle meanwhile.
func _ride_alive(enemy: EnemyBase, delta: float, looks: Vector3, ball: Vector3, rolls: Vector3) -> void:
	if not ringing.has("held"):
		if enemy.knocked_speed() > rolls.length() or enemy.is_big_body():
			return
		ringing["held"] = true
		enemy.end_throw()
		combat.ctx.player.hold_ahead(enemy)
	var speed := _along(enemy.global_position, enemy.radius, delta, looks, ball, rolls)
	enemy.apply_field_velocity(speed, 0.0, 0.0, 0.05)
	enemy.velocity.y = clampf((ball.y + OVER_M - enemy.global_position.y) / CATCH_UP_S, -CATCH_UP_MPS, CATCH_UP_MPS)


# The speed that brings something at `from` to its place before the ball, and keeps it there.
func _along(from: Vector3, wide: float, delta: float, looks: Vector3, ball: Vector3, rolls: Vector3) -> Vector3:
	var way := rolls.slide(Vector3.UP)
	way = way.normalized() if way.length() > 2.0 else looks.slide(Vector3.UP).normalized()
	var place := ball + rolls * delta + way * (Tuning.RADIUS + wide + GAP_M) + Vector3.UP * OVER_M
	return rolls + ((place - from) / CATCH_UP_S).limit_length(CATCH_UP_MPS)


# Combat moves it by its velocity. It hits nothing while it rides.
func _ride(hulk: Dictionary, delta: float, looks: Vector3, ball: Vector3, rolls: Vector3) -> void:
	hulk["rides"] = true
	hulk["left"] = 1.0
	hulk["vel"] = _along(hulk["at"], float(hulk["radius"]), delta, looks, ball, rolls)


func _throw(looks: Vector3, ball: Vector3, rolls: Vector3) -> void:
	var held := ringing
	var from := at()
	var on_beat := MusicBeat.on_time()
	var target := _aimed_at(looks, ball, held["enemy"])
	var to := (target.global_position if target != null else ball + looks.slide(Vector3.UP).normalized() * STRAIGHT_M) - from
	var way := to.slide(Vector3.UP).normalized()
	var speed := maxf(LEAST_MPS, rolls.slide(Vector3.UP).length() + (BEAT_MPS if on_beat else PLAIN_MPS))
	var hulk: Dictionary = held["hulk"]
	ringing = {}
	if hulk.is_empty():
		var enemy: EnemyBase = held["enemy"]
		if held.has("held"):
			_set_down(enemy)
		enemy.redirect_knock(way, speed, LIFT_MPS)
		_flying[enemy.get_instance_id()] = {"beat": on_beat, "going": way * speed, "until": _clock + FLIES_S}
	else:
		var _rode: bool = hulk.erase("rides")
		hulk["hit"] = {(held["enemy"] as Node3D).get_instance_id(): true} if is_instance_valid(held["enemy"]) else {}
		# A wreck flies in a straight line, so up or down a slope it needs the height of what it goes for.
		var climbs := clampf(to.y / maxf(to.slide(Vector3.UP).length(), 1.0), -0.6, 0.6) if target != null else 0.0
		_send(hulk, (way + Vector3.UP * climbs) * speed, on_beat)
	combat.ctx.events.machine_thrown.emit(held["enemy"] if is_instance_valid(held["enemy"]) else null, from, way * speed, on_beat)


func _ended(enemy: EnemyBase) -> void:
	if _flying.has(enemy.get_instance_id()):
		_flies_on(enemy)
	elif not ringing.is_empty() and is_same(ringing["enemy"], enemy) and (ringing["hulk"] as Dictionary).is_empty():
		_wreck_rides()


# A thrown machine that ends in the air, by its own hit or by a shot of the player's, flies on as a wreck.
func _flies_on(enemy: EnemyBase) -> void:
	var flight: Dictionary = _flying[enemy.get_instance_id()]
	var _gone: bool = _flying.erase(enemy.get_instance_id())
	var going: Vector3 = flight["going"]
	var hulk: Dictionary = combat.bowl_hulk(enemy, going, going.length())
	if not hulk.is_empty():
		_send(hulk, going, flight["beat"])


# So does one that ends while it rings: its wreck rings on.
func _wreck_rides() -> void:
	var enemy: EnemyBase = ringing["enemy"]
	if ringing.has("held"):
		combat.ctx.player.put_down(enemy)
		var _held: bool = ringing.erase("held")
	var going := enemy.velocity.slide(Vector3.UP)
	var hulk: Dictionary = combat.bowl_hulk(enemy, going, maxf(going.length(), Weapons.PIN_MIN_SPEED + 1.0))
	if hulk.is_empty():
		ringing = {}
	else:
		ringing["hulk"] = hulk


func _send(hulk: Dictionary, velocity: Vector3, on_beat: bool) -> void:
	hulk["vel"] = velocity
	hulk["left"] = FLIES_S
	hulk["thrown"] = true
	hulk["once"] = not on_beat
	hulk["mult"] = float(hulk["mult"]) * (BEAT_HITS if on_beat else 1.0)


func _aimed_at(looks: Vector3, ball: Vector3, but: Variant) -> Node3D:
	var best: Node3D = null
	var nearest := NEAR_LINE
	var line := looks.slide(Vector3.UP)
	for other: Node3D in combat.get_tree().get_nodes_in_group("enemy"):
		if is_same(other, but) or not combat._pinnable(other) or other.get("weight") == null:
			continue
		var to := (other.global_position - ball).slide(Vector3.UP)
		if to.length() > REACH_M or to.length() < 1.0:
			continue
		var off := line.angle_to(to)
		if off < nearest:
			nearest = off
			best = other
	return best


# How hard this live machine hits another, times as hard as one that was only knocked.
func hits(carrier: Node3D) -> float:
	if not _flying.has(carrier.get_instance_id()):
		return 1.0
	return combat.heft() * (BEAT_HITS if bool((_flying.get(carrier.get_instance_id(), {}) as Dictionary).get("beat", false)) else 1.0)


# A thrown machine pays for what it meets as much as that does. A plain throw is spent there. On the beat it flies on,
# as a wreck if that was its end.
func has_hit(carrier: Node3D, speed: float) -> void:
	var id := carrier.get_instance_id()
	if not _flying.has(id):
		return
	var mult := hits(carrier)
	var on_beat: bool = _flying[id]["beat"]
	_flying[id]["going"] = (carrier as EnemyBase).velocity.slide(Vector3.UP).normalized() * speed
	if not on_beat:
		# Its wreck stays where it broke.
		var _done: bool = _flying.erase(id)
	combat.strike(carrier, "pin", combat.pin_damage(speed) * mult)
	if not on_beat:
		(carrier as EnemyBase).end_throw()


# Whether a thrown wreck meets a wall in this step.
func meets_wall(hulk: Dictionary, delta: float) -> bool:
	if not hulk.has("thrown"):
		return false
	_wall.from = hulk["at"]
	_wall.to = _wall.from + (hulk["vel"] as Vector3) * delta
	return not combat.ctx.player.get_world_3d().direct_space_state.intersect_ray(_wall).is_empty()
