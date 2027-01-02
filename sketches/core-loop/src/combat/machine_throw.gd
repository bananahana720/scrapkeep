extends RefCounted

# Ram, then answer. The machine that the ball rammed last, or that a blow wrecked close before it, rings for a moment.
# The first press after that, a shot, a slam or a dash, throws it where the player looks. On a beat of the music it flies
# faster, hits harder and goes through everything on its way. Off the beat it stops in the first machine it meets.
# Without a press its wreck flies where the ram sent it, as ever, and then rides before the ball until the ring ends.
# Another machine rammed or broken close by meanwhile joins it, up to MOST, and each one leaves less time. On the beat they all fly, side by
# side. Off the beat only the first does, and the others fall away.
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
# The most machines at once, whatever the dial beat.load says. With each one more the ring lasts RING_S through their number.
const MOST := 3
# Degrees between two machines of one throw, and how far beside the ball the second and the third ride.
const FAN := deg_to_rad(16.0)
const RIDES_OFF_M := 0.6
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
# One press, one answer: the gun is quiet for so long after a throw. Its shot would be there first, wreck the machine the
# throw goes for, and the throw would fly through an empty place.
const QUIET_S := 0.3
const BEAT_HITS := 2.5
# How much of a hit gets through armour that holds: thrown alone as with any blow, or as one of two or of three.
const BREAKS: Array[float] = [0.2, 0.45, 0.75]
# A press this soon after another one is no answer to the beat, or hammering a key would hit every beat.
const ALONE_S := 0.2
const LIFT_MPS := 2.0
const ASIDE_MPS := 14.0
const ASIDE_AHEAD := 0.6
# For as long as this a fast ball that is about to pass it rolls through it.
const ASIDE_S := 0.5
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
# The pilots that throw in their own way, core/class_def.gd. On the beat a throw skips from machine to machine. Or it is
# lobbed over the front row onto the machine looked at, and on the beat those close to it feel it too.
const SKIPS := "skips"
const LOBS := "lobs"
# Or the next shot after the throw bursts what flies, there and then. On the beat the blast takes more of those around it.
const BURSTS := "bursts"
const FETCHES := "fetches"
# Tally's on the beat plants a beacon where it first strikes, or where it has run out (throw_beacon.gd), and flies on.
const PLANTS := "plants"
# What Patch throws hangs on a wire, and the next shot pulls it home through whoever stands on the line to the ball. Pulled
# on the beat it rings again, as often as Tarn's.
const PULLS := "pulls"
const PULL_MPS := 45.0
# So near the ball it is home, and a wire tears after so long.
const HOME_M := 3.5
const PULL_S := 2.0
# It strikes what it passes so near, hull to hull.
const PULL_WIDE_M := 1.2
const BURST_M := 7.0
const BURST_FEW := 2
const BURST_MANY := 6
const BURST_MPS := 30.0
const SKIP_MOST := 3
const SKIP_M := 12.0
const LOB_MPS := 26.0
const LOB_S := Vector2(0.5, 1.0)
const LOB_M := 6.0
const LOB_MOST := 4
# A throw on the beat takes the moves of the ball along (world/park_table.gd). So many of the machines it hits fly on, each
# away from where it was struck, and go for a machine within this angle of that way.
const ON_LINE := deg_to_rad(20.0)
const ON_SHARE := 0.85
# Tarn's throw on the beat flies back after its first hit, or when it has run out. It comes down where the ball will be if
# it goes after the throw half-way. Who is there has it again for the next throw, who is not has lost it, and after so
# many times it is worn out.
const BACK_MPS := 30.0
const BACK_S := Vector2(0.7, 1.1)
const CATCH_M := 4.0
# The ground under the place is followed in so many steps, each so far up and down.
const GROUND_STEPS := 6
const GROUND_UP_M := 3.0
const GROUND_M := 15.0
const TURNS := deg_to_rad(35.0)
const WEARS_OUT := 3
# A throw from above came down on a machine, not beside it, when no more than this lies between.
const BESIDE_M := 1.0


# The machine that rings. One that lives has no wreck yet.
class Ring:
	var enemy: EnemyBase
	var id := 0
	var wreck := {}
	# Of several, the one before the ball counts for all.
	var left := 0.0
	# Whether it rides before the ball and is no obstacle for it.
	var held := false
	# Whether it came back once already.
	var back := false
	# How often it flew back to Tarn.
	var worn := 0
	# Whether it came back just now and is not before the ball yet.
	var joins := false
	# Where it rides: 0 before the ball, or -1 and 1 to the left and the right of it.
	var side := 0.0
	# When it began to ring.
	var since := 0.0

	func lives() -> bool:
		return is_instance_valid(enemy) and not enemy.is_dead()

	func at() -> Vector3:
		return enemy.global_position if wreck.is_empty() else wreck["at"]

	func radius() -> float:
		return enemy.radius if wreck.is_empty() else wreck["radius"]


# What one throw on the beat may still send on, shared by all that fly from it.
class Sends:
	var left := 0
	# Whether it had any to begin with.
	var any := false


# A machine on its way back to where the player can catch it.
class Return:
	var id := 0
	var wreck := {}
	var to := Vector3.ZERO
	# Where the mark of that place lies.
	var ground := Vector3.ZERO
	var left := 0.0
	var takes := 0.0
	var worn := 0
	# Patch's comes straight home and strikes. Whom it met since it was pulled, null for one of Tarn's.
	var pulled: Variant = null
	var on_beat := false
	var breaks := 0.0

	func lives() -> bool:
		var enemy := instance_from_id(id) as EnemyBase if is_instance_id_valid(id) else null
		return wreck.is_empty() and enemy != null and not enemy.is_dead()


# A machine that lives and was thrown.
class Flight:
	var on_beat := false
	var going := Vector3.ZERO
	var until := 0.0
	var bounced := false
	var back := false
	var sends: Sends
	# Whether it flies back to Tarn, and how often it has.
	var returns := false
	# Whether it plants a beacon where it ends.
	var plants := false
	var worn := 0
	var breaks := BREAKS[0]
	var met := {}
	# The machines of the same throw. It passes through them.
	var mates := {}
	# When a lobbed one is down, or 0.
	var lands := 0.0
	var lands_at := Vector3.ZERO


# What combat does for a throw: strike(enemy, kind, force), wreck(enemy, way, speed) -> its hulk or {}, heft() -> float,
# meets(enemy) -> whether a thrown machine can hit it, tell(enemy, from, way, on_beat), find(effect) -> whether the run
# holds it, walled(enemy, at, normal, speed), pin(victim, way, speed, mult), style() -> how this pilot throws.
var strike: Callable
var wreck: Callable
var heft: Callable
var meets: Callable
var tell: Callable
# (enemy, how many the ball carries now), for the second and the third.
var tell_load: Callable
var find: Callable
var walled: Callable
var pin: Callable
var style: Callable
# (at) -> what a burst looks like and does besides its hits.
var burst: Callable
# (from, to) the wire of Patch's in this step.
var wire: Callable
# Plants the beacon of a throw at a place.
var plant: Callable
# () -> how many machines the next throw on the beat would send on, and the same, spent. Without a table in the park nobody sets them.
var fly_on: Callable
var take_fly_on: Callable
# Whether the player holds a machine in a tool that throws it by the same press.
var hands_full := Callable()
# () -> the way the player looks.
var looks: Callable
var player: PlayerBall
var ringing: Ring
# The machines that ring with it. They share its time.
var _beside: Array[Ring] = []
var _flying := {}
# Machines that fall beside the ball's way, by id, and until when the ball rolls through each.
var _passing := {}
# Those on their way back.
var returning: Array[Return] = []
# Seconds since the press before.
var _quiet := ALONE_S
var _next_quiet := ALONE_S
# The thrown wrecks that still fly.
var sent: Array[Dictionary] = []
var _clock := 0.0
var _thrown_at := -INF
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


## The machine at this place of the load, 0 for the one before the ball, or null.
func carried(place: int) -> Ring:
	if place == 0 or ringing == null:
		return ringing
	return _beside[place - 1] if place <= _beside.size() else null


## Whether the player has it or threw it just now.
func has(id: int) -> bool:
	return carries(id) or _flying.has(id)


func carries(id: int) -> bool:
	return _ring_of(id) != null


static func _room() -> int:
	return clampi(int(ChallengeDials.f("beat.load")), 1, MOST)


func _all() -> Array[Ring]:
	var all: Array[Ring] = []
	if ringing != null:
		all.append(ringing)
		all.append_array(_beside)
	return all


func _ring_of(id: int) -> Ring:
	for ring in _all():
		if ring.id == id:
			return ring
	return null


func clear() -> void:
	# None rolls off: combat ends here.
	for ring in _all():
		_falls(ring)
	_beside.clear()
	ringing = null
	_past_aside(true)
	_thrown_at = -INF
	_flying.clear()
	for one in returning:
		_lost(one)
	returning.clear()
	# Combat moves no wreck now, so none may hang in the air.
	for hulk in sent:
		var _stays: bool = hulk.erase("returns")
		var _plants: bool = hulk.erase("plants")
		breaks_up(hulk)
		hulk["left"] = 0.0
		# Nor may it come back when play goes on.
		var _over: bool = hulk.erase("thrown")
		var _down: bool = hulk.erase("lob")
	sent.clear()


# A ram, told before it does its damage.
func rammed(enemy: EnemyBase) -> void:
	if not on() or not enemy.lets_through() or enemy.is_dead() or enemy.global_position.distance_to(player.ball_position()) > Tuning.RADIUS + enemy.radius + TOUCHES_M:
		return
	# What touches the ball on its way back to it is there.
	var back := _returns_of(enemy)
	if back != null:
		_arrives(back)
		return
	if _has_room_for(enemy):
		_joins(enemy, {})
	elif ringing == null or _room() == 1 or _is_far(ringing) or (_beside.is_empty() and ringing.id == enemy.get_instance_id()):
		_ring(enemy, {})
		_keep(ringing)


func _has_room_for(enemy: EnemyBase) -> bool:
	return ringing != null and not _is_far(ringing) and _beside.size() + 1 + _due() < _room() and _ring_of(enemy.get_instance_id()) == null


# How many were pulled on the beat and come home to be thrown again: their places are kept.
func _due() -> int:
	return returning.filter(func(one: Return) -> bool: return one.on_beat).size()


# One that is still on its way back cannot be thrown yet, so the next one that the ball rams takes its place.
func _is_far(ring: Ring) -> bool:
	return (ring.wreck.is_empty() and not ring.lives()) or ring.at().distance_to(player.ball_position()) > FAR_M


# One more for the same throw. The ring starts anew, but it is shorter for each machine: still a beat or two.
func _joins(enemy: EnemyBase, hulk: Dictionary) -> void:
	var one := Ring.new()
	# As in _ring: what joins the player's throw stays for it, also if a machine on its way broke it.
	one.since = ringing.since
	one.enemy = enemy
	one.id = enemy.get_instance_id()
	one.side = -_beside[0].side if not _beside.is_empty() else _side_of(enemy.global_position)
	if not hulk.is_empty():
		one.wreck = hulk
		hulk["whole"] = true
	_beside.append(one)
	_renews()
	tell_load.call(enemy, _beside.size() + 1)


func _side_of(at: Vector3) -> float:
	var side := player.state.velocity.slide(Vector3.UP).cross(Vector3.UP)
	return 1.0 if (at - player.ball_position()).dot(side) >= 0.0 else -1.0


func _keep(ring: Ring) -> void:
	var enemy := ring.enemy
	enemy.keeps_body = true
	# It starts no blow of its own while the player has it.
	AttackBudget.clock_out(enemy, ringing.left)
	if not enemy.died.is_connected(_ended):
		var _told := enemy.died.connect(_ended.bind(enemy).unbind(2), CONNECT_ONE_SHOT)


# Whether a machine that ends here is the player's to throw.
func takes(enemy: EnemyBase) -> bool:
	if not on() or enemy == null or not enemy.lets_through() or enemy.body_stays():
		return false
	# One that Patch pulls home comes on as a wreck, wherever a blow breaks it. Until it is there, nothing takes its place.
	var back := _returns_of(enemy)
	if back != null and back.pulled != null:
		return true
	if ringing == null and _due() >= _room():
		return false
	var to := enemy.global_position - player.ball_position()
	# What falls to a blow never takes the place of what the player carries. It joins, if there is room.
	if _room() > 1 and ringing != null and _ring_of(enemy.get_instance_id()) == null and not _has_room_for(enemy):
		return false
	var way := player.state.velocity.slide(Vector3.UP)
	return to.length() <= NEAR_M and way.length() > ROLLS_MPS and to.slide(Vector3.UP).normalized().dot(way.normalized()) >= BEFORE


# `hulk` is what combat rolls on of a wrecked machine.
func wrecked(enemy: EnemyBase, hulk: Dictionary) -> void:
	if not on() or enemy == null or not enemy.lets_through() or enemy.body_stays():
		return
	# One that a blow wrecks on its way back comes as a wreck.
	var back := _returns_of(enemy)
	if back != null and back.wreck.is_empty():
		back.wreck = hulk
		_rides_back(back)
		return
	var ring := _ring_of(enemy.get_instance_id())
	if ring != null and not _beside.is_empty():
		_is_wreck(ring, hulk)
	elif _has_room_for(enemy) and enemy.global_position.distance_to(player.ball_position()) <= NEAR_M:
		_joins(enemy, hulk)
	elif ringing == null or ring != null or _room() == 1:
		_ring(enemy, hulk)


# A machine of a load that ends: its wreck takes its place, and the time runs on.
func _is_wreck(ring: Ring, hulk: Dictionary) -> void:
	if ring.held and ring.wreck.is_empty():
		_set_down(ring)
	ring.held = false
	ring.wreck = hulk
	hulk["whole"] = true
	hulk["back"] = ring.back


func _ring(enemy: EnemyBase, hulk: Dictionary) -> void:
	# The player has had something to throw since the first of them: the same machine, or one whose place this one takes.
	var since := ringing.since if ringing != null else _clock
	var worn := ringing.worn if ringing != null and ringing.id == enemy.get_instance_id() else 0
	_let_go()
	ringing = Ring.new()
	ringing.since = since
	ringing.worn = worn
	ringing.enemy = enemy
	ringing.id = enemy.get_instance_id()
	ringing.wreck = hulk
	if not hulk.is_empty():
		hulk["whole"] = true
	ringing.left = MusicBeat.past_a_beat(RING_S)


func _let_go() -> void:
	var many := not _beside.is_empty()
	for ring in _all():
		_falls(ring, many)
	_beside.clear()
	ringing = null


# One that is over leaves the others. The next one moves up before the ball.
func _drop(ring: Ring) -> void:
	_falls(ring)
	_leaves(ring)


func _leaves(ring: Ring) -> void:
	if ring != ringing:
		_beside.erase(ring)
	elif _beside.is_empty():
		ringing = null
	else:
		var next: Ring = _beside.pop_front()
		next.side = 0.0
		next.left = ringing.left
		ringing = next


# A wreck that was one of several rolls off to its side and still hits what stands there, or a player who only rams would
# lose by carrying them.
func _falls(ring: Ring, rolls_off := false) -> void:
	if ring.held:
		if is_instance_valid(ring.enemy):
			ring.enemy.clear_field_velocity()
			_passing[ring.id] = _clock + ASIDE_S
			player.roll_past(ring.enemy)
		_make_way(ring)
	if is_instance_valid(ring.enemy):
		ring.enemy.keeps_body = false
	if ring.wreck.has("rides"):
		ring.wreck["left"] = Weapons.HULK_SECONDS if rolls_off else 0.0
		if rolls_off:
			ring.wreck["vel"] = _aside(ring.wreck["at"]) * ASIDE_MPS
			# What an earlier throw gave it is over.
			for given: String in ["sends", "breaks"]:
				var _had: bool = ring.wreck.erase(given)
		var _rode: bool = ring.wreck.erase("rides")
	var _whole: bool = ring.wreck.erase("whole")


func step(delta: float) -> void:
	_clock += delta
	_past_aside()
	# The press of this step counts from the next one on.
	_quiet = _next_quiet + delta
	_next_quiet = 0.0 if player.struck_out else _quiet
	if not sent.is_empty():
		sent = sent.filter(func(hulk: Dictionary) -> bool: return hulk.has("whole"))
	for id: int in _flying.keys():
		# One that landed a moment ago may have wrecked this one.
		var flight: Flight = _flying.get(id)
		if flight == null:
			continue
		if flight.lands > 0.0 and _clock >= flight.lands and is_instance_id_valid(id):
			_live_lands(instance_from_id(id) as EnemyBase, flight)
		elif _clock > flight.until or not is_instance_id_valid(id):
			var _landed: bool = _flying.erase(id)
			if is_instance_id_valid(id):
				_live_comes_back(instance_from_id(id) as EnemyBase, flight)
	_bring_back(delta)
	if _style() == PULLS:
		_show_wires()
	if player.intent.fire_pressed and (_style() == BURSTS and _burst_all() or _style() == PULLS and _pull_all()):
		# The same press starts no charge and throws nothing else.
		_thrown_at = _clock
		return
	if ringing == null:
		return
	# The press belongs to what the claw holds. A machine that was hit with it does not take it away.
	if hands_full.is_valid() and hands_full.call():
		_let_go()
		return
	ringing.left -= delta
	var line: Vector3 = looks.call()
	for ring in _all():
		if ring.wreck.is_empty() and not ring.lives():
			_drop(ring)
	if ringing == null:
		return
	if ringing.left <= 0.0:
		_let_go()
	elif player.struck_out and not _is_far(ringing):
		_throw(line)
	else:
		for ring in _all():
			if ring.wreck.is_empty():
				_ride_alive(ring, delta, line)
			else:
				_ride(ring, delta, line)


# Whether the ball rolls toward it. A ball that a heavy machine threw back must not have it pulled through itself.
func _ahead(ring: Ring) -> bool:
	return _before(ring.at())


func _before(at: Vector3) -> bool:
	var rolls := player.state.velocity.slide(Vector3.UP)
	return rolls.length() > ROLLS_MPS and (at - player.ball_position()).dot(rolls) > 0.0


# Whether the ball is about to run past a wreck that flies slower than it rolls.
func _caught_up(ring: Ring, flies: Vector3) -> bool:
	var rolls := player.state.velocity.slide(Vector3.UP)
	var way := rolls.normalized()
	return flies.dot(way) < rolls.length() and (ring.at() - player.ball_position()).dot(way) < Tuning.RADIUS + ring.radius() + GAP_M


# One that nobody threw falls beside the ball's way, or the ball would ram it a second time.
func _make_way(held: Ring) -> void:
	if not is_instance_valid(held.enemy) or held.enemy.is_dead():
		return
	held.enemy.redirect_knock(_aside(held.enemy.global_position), ASIDE_MPS, LIFT_MPS)


func _aside(at: Vector3) -> Vector3:
	var rolls := player.state.velocity.slide(Vector3.UP).normalized()
	return (rolls.cross(Vector3.UP) * _side_of(at) + rolls * ASIDE_AHEAD).normalized()


# What fell aside is solid again once the ball is past it.
func _past_aside(all := false) -> void:
	for id: int in _passing.keys():
		var enemy := instance_from_id(id) as EnemyBase if is_instance_id_valid(id) else null
		if all or enemy == null or _clock >= _passing[id] or not _before(enemy.global_position):
			var _gone: bool = _passing.erase(id)
			player.rolled_past(id)


func _set_down(held: Ring) -> void:
	if is_instance_valid(held.enemy):
		held.enemy.clear_field_velocity()
		player.put_down(held.enemy)


# One that lives rides too, once its own flight is slower than the ball. It is no obstacle meanwhile.
func _ride_alive(ring: Ring, delta: float, sight: Vector3) -> void:
	var enemy := ring.enemy
	if not ring.held:
		if enemy.knocked_speed() > player.state.velocity.length() or enemy.is_big_body() or not _ahead(ring):
			return
		ring.held = true
		var _rides_again: bool = _passing.erase(ring.id)
		enemy.end_throw()
		# What it was about to do is off.
		enemy.knockdown(ringing.left, Vector3.UP, 0.01)
		player.take_along(enemy)
	elif not _ahead(ring):
		_set_down(ring)
		ring.held = false
		return
	enemy.apply_field_velocity(_along(ring, delta, sight), 0.0, 0.0, 0.05)
	enemy.velocity.y = clampf((player.ball_position().y + OVER_M - enemy.global_position.y) / CATCH_UP_S, -CATCH_UP_MPS, CATCH_UP_MPS)


# A wreck rides once its own flight has run out or the ball has caught up with it. Combat moves it by its velocity, and it
# hits nothing meanwhile. Its body stays whole until it is thrown and hits, or the ring ends.
func _ride(ring: Ring, delta: float, sight: Vector3) -> void:
	var hulk := ring.wreck
	var speed: Vector3 = hulk["vel"]
	var left: float = hulk["left"]
	if not hulk.has("rides") and left > delta * 2.0 and speed.length() > Weapons.PIN_MIN_SPEED + 1.0 and not _caught_up(ring, speed):
		return
	var ahead := _ahead(ring)
	if ahead:
		ring.joins = false
	if ring.joins:
		# It keeps beside a ball that stands or is past it.
		hulk["left"] = 1.0
		hulk["vel"] = player.state.velocity
	elif not ahead:
		_drop(ring)
	else:
		hulk["rides"] = true
		hulk["left"] = 1.0
		hulk["vel"] = _along(ring, delta, sight)


# The speed that brings the ringing machine to its place before the ball, and keeps it there.
func _along(ring: Ring, delta: float, sight: Vector3) -> Vector3:
	var rolls := player.state.velocity
	var way := rolls.slide(Vector3.UP)
	way = way.normalized() if way.length() > ROLLS_MPS else sight.slide(Vector3.UP).normalized()
	var before := (Tuning.RADIUS + ring.radius() + GAP_M) * (1.0 if ring.side == 0.0 else 0.5)
	var beside := way.cross(Vector3.UP) * ring.side * (Tuning.RADIUS + ring.radius() + RIDES_OFF_M)
	var place := player.ball_position() + rolls * delta + way * before + beside + Vector3.UP * OVER_M
	return rolls + ((place - ring.at()) / CATCH_UP_S).limit_length(CATCH_UP_MPS)


## The press that threw a machine fires nothing for a moment. Held for longer, it counts as a press of the gun from then on.
## A second press is meant for the gun and ends the quiet at once.
## A throw by any other move leaves the gun alone, or a charge under way would go off or be lost.
func quiet_the_gun() -> void:
	if _thrown_at == -INF:
		return
	var again := player.intent.fire_pressed and _clock > _thrown_at
	if _clock - _thrown_at < QUIET_S and not again:
		player.hold_fire()
		return
	_thrown_at = -INF
	if player.intent.fire_held:
		player.intent.fire_pressed = true


# The first one goes where the player looks. On the beat the others fly to its left and its right, each at a machine of
# its own. But if the one that the player looks at would outlive the first, as many go for it as it takes. Off the beat
# they fall away.
func _throw(sight: Vector3) -> void:
	if player.intent.fire_pressed and ChallengeDials.f("beat.throw_alone") > 0.0:
		_thrown_at = _clock
	var on_beat := _hits_the_beat()
	var all := _all()
	var taken := {}
	for ring in all:
		taken[ring.id] = true
	var mates := taken.duplicate()
	var sends := Sends.new()
	if on_beat and take_fly_on.is_valid():
		sends.left = take_fly_on.call()
		sends.any = sends.left > 0
	ringing = null
	_beside.clear()
	var tough: EnemyBase = null
	var lives := 0.0
	var weighs: float = heft.call()
	var hit := pin_damage(_mps(on_beat)) * BEAT_HITS * weighs
	var share := BREAKS[all.size() - 1] if on_beat else BREAKS[0]
	for ring in all:
		if ring.side == 0.0 or on_beat:
			var at := _send_off(ring, sight.rotated(Vector3.UP, -FAN * ring.side), on_beat, taken, mates, sends, share, tough if lives > 0.0 else null)
			if ring.side == 0.0 and at is EnemyBase:
				tough = at
				lives = tough.hp
				if tough.plating_now() > hit:
					lives /= share
			lives -= hit
		else:
			_falls(ring, true)


# Gives back the machine that it goes for, or null.
func _send_off(held: Ring, sight: Vector3, on_beat: bool, taken: Dictionary, mates: Dictionary, sends: Sends, share: float, all_at: Node3D) -> Node3D:
	var from := held.at()
	var target := all_at if all_at != null else _nearest_to(sight, player.ball_position(), NEAR_LINE, taken, from)
	if target != null:
		taken[target.get_instance_id()] = true
	var to := (target.global_position if target != null else player.ball_position() + sight.slide(Vector3.UP).normalized() * STRAIGHT_M) - from
	var way := to.slide(Vector3.UP).normalized()
	var speed := _mps(on_beat)
	var lob_s := _lob_takes(to) if target != null and _style() == LOBS else 0.0
	if target != null and lob_s == 0.0:
		to = _will_be(target, from, speed) - from
		way = to.slide(Vector3.UP).normalized()
	if held.wreck.is_empty():
		if held.held:
			_set_down(held)
		var thrown := speed if lob_s == 0.0 else to.slide(Vector3.UP).length() / lob_s + EnemyBase.KNOCK_DECAY * lob_s * 0.5
		held.enemy.redirect_knock(way, thrown, LIFT_MPS if lob_s == 0.0 else to.y / lob_s + EnemyBase.GRAVITY * lob_s * 0.5)
		var flight := Flight.new()
		flight.on_beat = on_beat
		flight.back = held.back
		flight.returns = held.side == 0.0 and on_beat and _style() == FETCHES
		flight.plants = held.side == 0.0 and on_beat and _style() == PLANTS
		flight.worn = held.worn
		flight.sends = sends
		flight.breaks = share
		flight.mates = mates
		flight.going = way * speed
		flight.until = _clock + maxf(FLIES_S, lob_s + CATCH_UP_S)
		flight.lands = _clock + lob_s if lob_s > 0.0 else 0.0
		flight.lands_at = target.global_position if target != null else Vector3.ZERO
		_flying[held.id] = flight
	else:
		var _rode: bool = held.wreck.erase("rides")
		held.wreck["hit"] = mates.duplicate()
		# A wreck flies in a straight line, so up or down a slope it needs the height of what it goes for.
		var climbs := _climb(to) if target != null else 0.0
		_send(held.wreck, (way + Vector3.UP * climbs) * speed, on_beat)
		held.wreck["sends"] = sends
		held.wreck["returns"] = held.side == 0.0 and on_beat and _style() == FETCHES
		held.wreck["plants"] = held.side == 0.0 and on_beat and _style() == PLANTS
		held.wreck["worn"] = held.worn
		held.wreck["breaks"] = share
		if lob_s > 0.0:
			_lob(held.wreck, from, target.global_position, lob_s, speed)
	tell.call(held.enemy if is_instance_valid(held.enemy) else null, from, way * speed, on_beat)
	return target


func _mps(on_beat: bool) -> float:
	return maxf(LEAST_MPS, player.state.velocity.slide(Vector3.UP).length() + (BEAT_MPS if on_beat else PLAIN_MPS))


static func _climb(to: Vector3) -> float:
	return clampf(to.y / maxf(to.slide(Vector3.UP).length(), 1.0), -STEEPEST, STEEPEST)


func _ended(enemy: EnemyBase) -> void:
	var id := enemy.get_instance_id()
	if _flying.has(id):
		_flies_on(enemy, _flying[id])
		return
	var ring := _ring_of(id)
	if ring != null and ring.wreck.is_empty():
		_wreck_rides(ring)


# A thrown machine that ends in the air, by its own hit or by a shot of the player's, flies on as a wreck.
func _flies_on(enemy: EnemyBase, flight: Flight) -> void:
	var _gone: bool = _flying.erase(enemy.get_instance_id())
	var hulk: Dictionary = wreck.call(enemy, flight.going, flight.going.length())
	if not hulk.is_empty():
		_send(hulk, flight.going, flight.on_beat)
		hulk["bounced"] = flight.bounced
		hulk["back"] = flight.back
		hulk["sends"] = flight.sends
		hulk["returns"] = flight.returns
		hulk["plants"] = flight.plants
		hulk["worn"] = flight.worn
		if flight.until == -INF:
			hulk["left"] = 0.0
		hulk["breaks"] = flight.breaks
		var met: Dictionary = hulk["hit"]
		met.merge(flight.mates)
		if _style() == SKIPS or (flight.sends != null and flight.sends.any):
			# Its wreck does not hit the same ones again.
			met.merge(flight.met)
		if _style() == SKIPS:
			hulk["skips"] = flight.met.size()
		if flight.lands > _clock:
			_lob(hulk, hulk["at"], flight.lands_at, flight.lands - _clock, flight.going.length())
		if enemy.body_stays():
			hulk["returns"] = false
			breaks_up(hulk)


# So does one that ends while it rings: its wreck rings on.
func _wreck_rides(ring: Ring) -> void:
	if ring.held:
		player.put_down(ring.enemy)
		ring.held = false
	if ring.enemy.body_stays():
		# It lies down by itself. Only alive can it be thrown.
		_leaves(ring)
		return
	var going := ring.enemy.velocity.slide(Vector3.UP)
	if going.length() < 0.1:
		going = player.state.velocity.slide(Vector3.UP)
	ring.wreck = wreck.call(ring.enemy, going, maxf(going.length(), Weapons.PIN_MIN_SPEED + 1.0))
	if ring.wreck.is_empty():
		_leaves(ring)
	else:
		ring.wreck["whole"] = true
		ring.wreck["back"] = ring.back


func _send(hulk: Dictionary, velocity: Vector3, on_beat: bool) -> void:
	var mult: float = hulk.get_or_add("heft", hulk["mult"])
	hulk["vel"] = velocity
	hulk["bounced"] = false
	hulk["skips"] = 0
	hulk["left"] = FLIES_S
	hulk["thrown"] = true
	hulk["whole"] = true
	sent.append(hulk)
	hulk["once"] = not on_beat
	hulk["mult"] = mult * (BEAT_HITS if on_beat else 1.0)


func sends_next() -> int:
	return fly_on.call() if fly_on.is_valid() else 0


# A thrown machine, alive or as the wreck `hulk`, has just hit `victim`. While its throw still has some to send, that one
# flies on nearly as hard, and may send on the next.
func sends_on(carrier: Node3D, hulk: Dictionary, victim: Node3D, to: Vector3, speed: float) -> void:
	var flight: Flight = _flying.get(carrier.get_instance_id()) if carrier != null else null
	if flight != null and flight.plants:
		flight.plants = false
		plant.call(victim.global_position)
	elif flight == null and hulk.get("plants", false):
		var _planted: bool = hulk.erase("plants")
		plant.call(victim.global_position)
	if flight != null and flight.returns:
		flight.until = -INF
	elif flight == null and hulk.get("returns", false):
		hulk["left"] = 0.0
	_spend(flight.sends if flight != null else hulk.get("sends"), carrier.get_instance_id() if carrier != null else int(hulk.get("of", 0)), victim, to, speed)


func _spend(sends: Sends, by: int, victim: Node3D, to: Vector3, speed: float) -> void:
	var enemy := victim as EnemyBase
	if sends == null or sends.left <= 0 or enemy == null or not enemy.lets_through() or to.slide(Vector3.UP).length() < 0.01:
		return
	var ring := _ring_of(enemy.get_instance_id())
	if ring != null:
		# One that rang before this hit is the player's own next throw. One that it wrecked just now flies.
		if ring.since < _clock:
			return
		_leaves(ring)
	sends.left -= 1
	_send_on(enemy, by, to, speed, sends)


func _send_on(enemy: EnemyBase, by: int, to: Vector3, speed: float, sends: Sends) -> void:
	var id := enemy.get_instance_id()
	var at := enemy.global_position
	var way := to.slide(Vector3.UP).normalized()
	var not_these := {}
	not_these[id] = true
	not_these[by] = true
	var target := _nearest_to(way, at, ON_LINE, not_these, at)
	var climbs := 0.0
	if target != null:
		var line := _will_be(target, at, maxf(LEAST_MPS, speed * ON_SHARE)) - at
		way = line.slide(Vector3.UP).normalized()
		climbs = _climb(line)
	var mps := maxf(LEAST_MPS, speed * ON_SHARE)
	if not enemy.is_dead():
		enemy.redirect_knock(way, mps, LIFT_MPS)
		var flight := Flight.new()
		flight.on_beat = true
		flight.back = true
		flight.sends = sends
		flight.going = way * mps
		flight.until = _clock + FLIES_S
		flight.met[by] = true
		_flying[id] = flight
		if not enemy.died.is_connected(_ended):
			var _told := enemy.died.connect(_ended.bind(enemy).unbind(2), CONNECT_ONE_SHOT)
		return
	var hulk: Dictionary = wreck.call(enemy, way, mps)
	if not hulk.is_empty():
		var _rode: bool = hulk.erase("rides")
		_send(hulk, (way + Vector3.UP * climbs) * mps, true)
		hulk["sends"] = sends
		hulk["back"] = true
		var met: Dictionary = hulk["hit"]
		met[id] = true
		met[by] = true


# The machine nearest to the line from `from` along `line`, if one stands within `within` of it and in reach.
# With `flies_from` only one that a throw from there reaches, with no wall or step before it.
func _nearest_to(line: Vector3, from: Vector3, within: float, but: Dictionary, flies_from := Vector3.INF) -> Node3D:
	var best: Node3D = null
	var nearest := within
	var flat := line.slide(Vector3.UP)
	for other: Node3D in player.get_tree().get_nodes_in_group("enemy"):
		var to := (other.global_position - from).slide(Vector3.UP)
		if but.has(other.get_instance_id()) or to.length() > REACH_M or to.length() < 1.0 or not meets.call(other):
			continue
		var off := flat.angle_to(to)
		if off < nearest and (flies_from == Vector3.INF or _style() == LOBS or not leads() or _is_open(flies_from, other.global_position)):
			nearest = off
			best = other
	return best


static func leads() -> bool:
	return ChallengeDials.f("beat.leads") > 0.0


# Where a machine that walks on stands when a throw from `from` gets there.
func _will_be(target: Node3D, from: Vector3, speed: float) -> Vector3:
	var at := target.global_position
	var walker := target as CharacterBody3D
	if walker == null or not leads():
		return at
	# What was thrown slows down on its way.
	var left := speed * speed - 2.0 * EnemyBase.KNOCK_DECAY * at.distance_to(from)
	var takes_s := (speed - sqrt(left)) / EnemyBase.KNOCK_DECAY if left > 0.0 else FLIES_S
	takes_s = minf(takes_s, FLIES_S)
	var goes := walker.velocity.slide(Vector3.UP)
	var knocked := target as EnemyBase
	if knocked == null or not knocked.is_knocked():
		return at + goes * takes_s
	takes_s = minf(takes_s, goes.length() / EnemyBase.KNOCK_DECAY)
	return at + goes * takes_s - goes.normalized() * EnemyBase.KNOCK_DECAY * takes_s * takes_s * 0.5


# How hard this live machine hits another, times as hard as one that was only knocked.
func hits(carrier: Node3D) -> float:
	var flight: Flight = _flying.get(carrier.get_instance_id())
	if flight == null:
		return 1.0
	var weighs: float = heft.call()
	return weighs * (BEAT_HITS if flight.on_beat else 1.0)


# How much of its hit gets through armour that holds: for a wreck, and for one that lives.
static func breaks_of(hulk: Dictionary) -> float:
	return hulk.get("breaks", BREAKS[0])


func breaks(carrier: Node3D) -> float:
	var flight: Flight = _flying.get(carrier.get_instance_id())
	return flight.breaks if flight != null else BREAKS[0]


# A thrown machine pays for what it meets as much as that does. A plain throw is spent there. On the beat it flies on,
# as a wreck if that was its end. True when it skips, for then it is on another way.
func has_hit(carrier: Node3D, victim: Node3D, speed: float) -> bool:
	var id := carrier.get_instance_id()
	var flight: Flight = _flying.get(id)
	var enemy := carrier as EnemyBase
	if flight == null or enemy == null:
		return false
	var force := pin_damage(speed) * hits(carrier)
	flight.going = enemy.velocity.slide(Vector3.UP).normalized() * speed
	flight.met[victim.get_instance_id()] = true
	var skips := flight.on_beat and _style() == SKIPS
	var spent := not flight.on_beat or (skips and flight.met.size() >= SKIP_MOST)
	if skips and not spent:
		flight.going = _skip_from(enemy.global_position, flight.going, flight.met.merged(flight.mates).merged({id: true}))
	if spent:
		# Its wreck stays where it broke.
		var _done: bool = _flying.erase(id)
	strike.call(enemy, "pin", force)
	if not is_instance_valid(enemy) or enemy.is_dead():
		return skips
	if spent:
		enemy.end_throw()
	elif skips:
		flight.until = _clock + FLIES_S
		enemy.redirect_knock(flight.going, flight.going.length(), LIFT_MPS)
	return skips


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
	if hulk.get("plants", false):
		var _planted: bool = hulk.erase("plants")
		plant.call(hulk["at"])
	if hulk.get("returns", false):
		var _spent: bool = hulk.erase("returns")
		return _turns_back(int(hulk["of"]), hulk, hulk["at"], int(hulk["worn"]))
	if not hulk.has("thrown") or hulk["once"] or hulk.get("back", false) or not _calls_back(hulk["at"]):
		return false
	var _over: bool = hulk.erase("thrown")
	ringing = Ring.new()
	ringing.since = _clock
	ringing.id = hulk["of"]
	ringing.wreck = hulk
	hulk["back"] = true
	hulk["whole"] = true
	hulk["rides"] = true
	hulk["mult"] = hulk["heft"]
	ringing.left = _until_here(hulk["at"])
	return true


func _live_comes_back(enemy: EnemyBase, flight: Flight) -> void:
	if enemy != null and not enemy.is_dead() and flight.plants:
		plant.call(enemy.global_position)
	if enemy != null and not enemy.is_dead() and flight.returns:
		var _comes := _turns_back(enemy.get_instance_id(), {}, enemy.global_position, flight.worn)
		return
	if enemy == null or enemy.is_dead() or not flight.on_beat or flight.back or not _calls_back(enemy.global_position):
		return
	_ring(enemy, {})
	_keep(ringing)
	ringing.back = true
	ringing.left = _until_here(enemy.global_position)


func _turns_back(id: int, hulk: Dictionary, at: Vector3, worn: int) -> bool:
	var far := at.distance_to(player.ball_position())
	if worn >= WEARS_OUT or far > REACH_M * 1.5 or not _is_open(at, player.ball_position()):
		return false
	var one := Return.new()
	one.id = id
	one.wreck = hulk
	one.worn = worn + 1
	one.left = clampf(far / BACK_MPS, BACK_S.x, BACK_S.y)
	one.takes = one.left
	one.to = _half_way(at, one.left)
	one.ground = _ground_at(one.to)
	_rides_back(one)
	returning.append(one)
	return true


# A wreck hits nothing on its way back.
func _rides_back(one: Return) -> void:
	if one.wreck.is_empty():
		return
	var _over: bool = one.wreck.erase("thrown")
	one.wreck["whole"] = true
	one.wreck["rides"] = true
	one.wreck["left"] = one.left + 1.0
	one.wreck["mult"] = one.wreck.get("heft", one.wreck["mult"])


## Those that Tally's beacon drew together ring as if the ball had rammed them, as many as it can carry.
func taps(near: Array[EnemyBase]) -> Array[EnemyBase]:
	var rings: Array[EnemyBase] = []
	for enemy in near:
		if not on() or enemy.is_dead() or not enemy.lets_through() or carries(enemy.get_instance_id()):
			continue
		if _has_room_for(enemy):
			_joins(enemy, {})
			rings.append(enemy)
		elif ringing == null:
			_ring(enemy, {})
			_keep(ringing)
			rings.append(enemy)
	return rings


func _returns_of(enemy: EnemyBase) -> Return:
	for one in returning:
		if one.id == enemy.get_instance_id():
			return one
	return null


func _arrives(one: Return) -> void:
	returning.erase(one)
	if one.pulled != null:
		_is_home(one)
		return
	if player.ball_position().slide(Vector3.UP).distance_to(one.to.slide(Vector3.UP)) <= CATCH_M and (ringing == null or _beside.size() + 1 < _room()):
		_caught(one)
	else:
		_lost(one)


# Where the ball is by then if it turns half-way toward where the throw struck. Straight on, if a wall stands there.
func _half_way(struck: Vector3, takes_s: float) -> Vector3:
	var ball := player.ball_position()
	var rolls := player.state.velocity.slide(Vector3.UP)
	var aside := rolls.signed_angle_to((struck - ball).slide(Vector3.UP), Vector3.UP)
	var to := ball + rolls.rotated(Vector3.UP, clampf(aside * 0.5, -TURNS, TURNS)) * takes_s
	return to if _is_open(ball, to) and _is_open(struck, to) else ball + rolls * takes_s


# The ground at a place, followed from under the ball: so a hill on the way counts, and a roof over it does not.
func _ground_at(place: Vector3) -> Vector3:
	var ball := player.ball_position()
	var ground := ball + Vector3.DOWN * Tuning.RADIUS
	for n in range(0, GROUND_STEPS + 1):
		var over := ball.lerp(place, float(n) / GROUND_STEPS)
		_wall.from = Vector3(over.x, ground.y + GROUND_UP_M, over.z)
		_wall.to = _wall.from + Vector3.DOWN * GROUND_M
		var under := player.get_world_3d().direct_space_state.intersect_ray(_wall)
		ground = under["position"] if not under.is_empty() else Vector3(over.x, ground.y, over.z)
	return ground


## Where a machine comes back to Tarn and how much of its way is done, or null if none does.
func coming() -> Return:
	return returning[0] if not returning.is_empty() and returning[0].pulled == null else null


func _bring_back(delta: float) -> void:
	for one: Return in returning.duplicate():
		if one.wreck.is_empty() and not one.lives():
			returning.erase(one)
			continue
		one.left -= delta
		var enemy := instance_from_id(one.id) as EnemyBase if one.wreck.is_empty() else null
		var at: Vector3 = enemy.global_position if enemy != null else one.wreck["at"]
		if one.pulled != null:
			_comes_home(one, enemy, at, delta)
			continue
		if one.left <= 0.0:
			_arrives(one)
			continue
		var flies := (Vector3(one.to.x, player.ball_position().y + OVER_M, one.to.z) - at) / maxf(one.left, delta)
		if enemy != null:
			enemy.knockdown(one.left, Vector3.UP, 0.01)
			enemy.apply_field_velocity(flies, 0.0, 0.0, 0.05)
			enemy.velocity.y = flies.y
		else:
			one.wreck["vel"] = flies


func _caught(one: Return) -> void:
	var ring := Ring.new()
	ring.id = one.id
	ring.worn = one.worn
	ring.wreck = one.wreck
	ring.joins = true
	ring.since = ringing.since if ringing != null else _clock
	if one.wreck.is_empty():
		ring.enemy = instance_from_id(one.id)
		ring.enemy.clear_field_velocity()
	if ringing == null:
		ringing = ring
	else:
		ring.side = -_beside[0].side if not _beside.is_empty() else 1.0
		_beside.append(ring)
	_renews()


# What joins a load gives all of it time again.
func _renews() -> void:
	ringing.left = MusicBeat.past_a_beat(RING_S / (_beside.size() + 1))
	for ring in _all():
		if ring.lives():
			_keep(ring)
			if ring.held:
				ring.enemy.knockdown(ringing.left, Vector3.UP, 0.01)


func _lost(one: Return) -> void:
	if one.lives():
		(instance_from_id(one.id) as EnemyBase).clear_field_velocity()
	elif not one.wreck.is_empty():
		one.wreck["left"] = 0.0
		var _rode: bool = one.wreck.erase("rides")
		breaks_up(one.wreck)


func _calls_back(from: Vector3) -> bool:
	return ringing == null and _finds(COMES_BACK) and _before(from) and from.distance_to(player.ball_position()) <= REACH_M


# It rings as long as ever once it is there.
func _until_here(from: Vector3) -> float:
	return MusicBeat.past_a_beat(RING_S + from.distance_to(player.ball_position()) / CATCH_UP_MPS)


func _finds(effect: String) -> bool:
	return find.is_valid() and find.call(effect)


func _style() -> String:
	return style.call() if style.is_valid() else ""


# The way to the nearest machine that it has not met, or straight on.
func _skip_from(at: Vector3, going: Vector3, met: Dictionary) -> Vector3:
	var best: Node3D = null
	var nearest := SKIP_M
	for other: Node3D in player.get_tree().get_nodes_in_group("enemy"):
		var off := other.global_position.distance_to(at)
		if off < nearest and not met.has(other.get_instance_id()) and _feels(other):
			nearest = off
			best = other
	if best == null:
		return going
	var to := best.global_position - at
	return (to.slide(Vector3.UP).normalized() + Vector3.UP * _climb(to)) * maxf(going.slide(Vector3.UP).length(), LEAST_MPS)


# Whether a wreck that just hit goes on to another machine. After the third it is done.
func skips_on(hulk: Dictionary) -> bool:
	if not hulk.has("thrown") or hulk["once"] or _style() != SKIPS:
		return false
	var met: Dictionary = hulk["hit"]
	var speed: Vector3 = hulk["vel"]
	hulk["skips"] += 1
	if hulk["skips"] >= SKIP_MOST:
		hulk["left"] = 0.0
		return false
	hulk["vel"] = _skip_from(hulk["at"], speed, met)
	hulk["left"] = FLIES_S
	return true


# How long a lob is in the air. Down a slope it must have the time to fall that far.
static func _lob_takes(to: Vector3) -> float:
	var falls := sqrt(maxf(0.0, -to.y) * 2.0 / EnemyBase.GRAVITY) + 0.15
	return maxf(clampf(to.length() / LOB_MPS, LOB_S.x, LOB_S.y), falls)


static func _lob(hulk: Dictionary, from: Vector3, to: Vector3, lasts: float, speed: float) -> void:
	hulk["lob"] = {"from": from, "to": to, "lasts": lasts, "since": 0.0, "mps": speed}


# Whether a wreck is in the air over everybody's heads. It comes down where the machine stood that it was thrown at, or on
# what stands in the way.
func lobs(hulk: Dictionary, delta: float) -> bool:
	if not hulk.has("lob"):
		return false
	var lob: Dictionary = hulk["lob"]
	var from: Vector3 = lob["from"]
	var to: Vector3 = lob["to"]
	var lasts: float = lob["lasts"]
	lob["since"] = minf(lob["since"] + delta, lasts)
	var share: float = lob["since"] / lasts
	var at := from.lerp(to, share) + Vector3.UP * (EnemyBase.GRAVITY * lasts * lasts * 0.5 * share * (1.0 - share))
	var was: Vector3 = hulk["at"]
	hulk["vel"] = (at - was) / delta
	var wall := _wall_before(hulk, delta)
	if not wall.is_empty() and share < 1.0:
		# Just off its face, or what stands behind it would feel the blow.
		var face: Vector3 = wall["position"]
		var normal: Vector3 = wall["normal"]
		at = face + normal * 0.1
	hulk["at"] = at
	hulk["left"] = FLIES_S
	if share >= 1.0 or not wall.is_empty():
		var _down: bool = hulk.erase("lob")
		_lands(at, lob["mps"], hulk["heft"], not hulk["once"], hulk["hit"], hulk.get("breaks", BREAKS[0]), hulk.get("sends"), int(hulk.get("of", 0)), to - from)
		hulk["left"] = 0.0
	return true


## True while it flies because the player threw it, and not because something knocked it loose.
func is_thrown(carrier: Node3D) -> bool:
	return _flying.has(carrier.get_instance_id())


func is_aloft(carrier: Node3D) -> bool:
	var flight: Flight = _flying.get(carrier.get_instance_id())
	return flight != null and flight.lands > 0.0


func _live_lands(enemy: EnemyBase, flight: Flight) -> void:
	var _landed: bool = _flying.erase(enemy.get_instance_id())
	var speed := flight.going.length()
	var weighs: float = heft.call()
	# Its body comes to rest beside the one it fell on.
	var at := enemy.global_position
	# Those of the same throw come down beside it.
	var met := flight.mates.merged({enemy.get_instance_id(): true})
	_lands(flight.lands_at if _is_down_at(at, flight.lands_at) else at, speed, weighs, flight.on_beat, met, flight.breaks, flight.sends, enemy.get_instance_id(), flight.going)
	enemy.end_throw()
	strike.call(enemy, "pin", pin_damage(speed) * weighs)
	if is_instance_valid(enemy):
		_live_comes_back(enemy, flight)


## What the next shot of Kest's would burst or of Patch's pull home, this place of it, or null. Nobody else's shot does.
func to_burst(place: int) -> Ring:
	return flying(place) if _style() in [BURSTS, PULLS] else null


## This place of what was thrown and still flies, or null.
func flying(place: int) -> Ring:
	var at := place
	for id: int in _flying:
		var enemy := instance_from_id(id) as EnemyBase if is_instance_id_valid(id) else null
		if enemy != null and not enemy.is_dead():
			if at == 0:
				var lives := Ring.new()
				lives.enemy = enemy
				return lives
			at -= 1
	for hulk in sent:
		if hulk.has("thrown") and float(hulk["left"]) > 0.0:
			if at == 0:
				var flies := Ring.new()
				flies.wreck = hulk
				return flies
			at -= 1
	return null


func _show_wires() -> void:
	var place := 0
	while true:
		var flies := flying(place)
		if flies == null:
			break
		wire.call(player.ball_position(), flies.at())
		place += 1
	for one in returning:
		if one.lives():
			wire.call(player.ball_position(), (instance_from_id(one.id) as EnemyBase).global_position)
		elif not one.wreck.is_empty():
			wire.call(player.ball_position(), one.wreck["at"])


# Pulls home every machine of the player's that flies. Whether there was one.
func _pull_all() -> bool:
	var any := false
	# Whom one of them has struck (true), and they themselves (false), none of this press strikes again.
	var met := {}
	for id: int in _flying.keys():
		var flight: Flight = _flying[id]
		var enemy := instance_from_id(id) as EnemyBase if is_instance_id_valid(id) else null
		if enemy == null or enemy.is_dead():
			continue
		any = true
		var _done: bool = _flying.erase(id)
		enemy.end_throw()
		_pulls(id, {}, flight.worn, met, flight.breaks)
	for hulk: Dictionary in sent.duplicate():
		if not hulk.has("thrown") or float(hulk["left"]) <= 0.0:
			continue
		any = true
		sent.erase(hulk)
		_pulls(int(hulk["of"]), hulk, int(hulk.get("worn", 0)), met, breaks_of(hulk))
	return any


# Whether the press of this step is on the beat. One of many quick ones is not.
func _hits_the_beat() -> bool:
	return MusicBeat.on_time() and (_quiet > ALONE_S or _room() == 1)


func _pulls(id: int, hulk: Dictionary, worn: int, met: Dictionary, breaks_by: float) -> void:
	var one := Return.new()
	met[id] = false
	one.id = id
	one.wreck = hulk
	one.worn = worn + 1
	one.left = PULL_S
	one.takes = PULL_S
	one.pulled = met
	one.on_beat = _hits_the_beat()
	one.breaks = breaks_by
	_rides_back(one)
	returning.append(one)


# Only what was pulled on the beat can be thrown again, and only if that press struck somebody.
func _is_home(one: Return) -> void:
	var struck: Dictionary = one.pulled
	if one.on_beat and true in struck.values() and one.worn <= WEARS_OUT and on() and (ringing == null or _beside.size() + 1 < _room()):
		_caught(one)
	else:
		_lost(one)


# One step of the way home. It goes for where the ball is now, so the ball draws the line, and strikes each on it once.
func _comes_home(one: Return, enemy: EnemyBase, at: Vector3, delta: float) -> void:
	var to := player.ball_position() + Vector3.UP * OVER_M - at
	if to.length() <= HOME_M:
		_arrives(one)
		return
	if one.left <= 0.0 or not _is_open(player.ball_position(), at):
		returning.erase(one)
		_lost(one)
		return
	var flies := to.normalized() * PULL_MPS
	if enemy != null:
		enemy.knockdown(one.left, Vector3.UP, 0.01)
		enemy.lead_through_air(flies, 0.05)
	else:
		one.wreck["vel"] = flies
	var met: Dictionary = one.pulled
	var weighs: float = heft.call()
	for other: Node3D in _around(at, PULL_WIDE_M + PULL_MPS * delta + 1.5, met):
		var near := Geometry3D.get_closest_point_to_segment(other.global_position, at, at + flies * delta)
		if near.distance_to(other.global_position) > PULL_WIDE_M + float(other.get("radius")) or carries(other.get_instance_id()):
			continue
		met[other.get_instance_id()] = true
		pin.call(other, flies, PULL_MPS, weighs * (BEAT_HITS if one.on_beat else 1.0), one.breaks)


# Bursts every machine of the player's that flies. Whether there was one.
func _burst_all() -> bool:
	var on_beat := MusicBeat.on_time()
	var any := false
	# Nobody feels two bursts of one press, and what rides before the ball feels none: it is the next throw.
	var spared := {}
	for ring in _all():
		if ring.lives():
			spared[ring.enemy.get_instance_id()] = true
	for id: int in _flying.keys():
		# The burst before may have wrecked this one. Then it is among the wrecks below.
		var flight: Flight = _flying.get(id)
		var enemy := instance_from_id(id) as EnemyBase if is_instance_id_valid(id) else null
		if flight == null or enemy == null or enemy.is_dead():
			continue
		any = true
		var _done: bool = _flying.erase(id)
		_bursts(enemy.global_position, on_beat, flight.met.merged(flight.mates).merged({id: true}), spared, flight.breaks)
		enemy.end_throw()
		var weighs: float = heft.call()
		strike.call(enemy, "pin", pin_damage(BURST_MPS) * weighs * BEAT_HITS)
	for hulk: Dictionary in sent.duplicate():
		if not hulk.has("thrown") or float(hulk["left"]) <= 0.0:
			continue
		any = true
		var met: Dictionary = hulk["hit"]
		_bursts(hulk["at"], on_beat, met, spared, breaks_of(hulk))
		hulk["left"] = 0.0
		var _over: bool = hulk.erase("thrown")
		breaks_up(hulk)
	return any


func _bursts(at: Vector3, on_beat: bool, met: Dictionary, spared: Dictionary, breaks_by: float) -> void:
	var weighs: float = heft.call()
	for other: Node3D in _around(at, BURST_M, met.merged(spared)).slice(0, BURST_MANY if on_beat else BURST_FEW):
		spared[other.get_instance_id()] = true
		pin.call(other, other.global_position - at, BURST_MPS, weighs * (BEAT_HITS if on_beat else 1.0), breaks_by)
	burst.call(at, on_beat)


# The machines within `reach` that nothing hides from there, the nearest first.
func _around(at: Vector3, reach: float, met: Dictionary) -> Array[Node3D]:
	var near: Array[Node3D] = []
	for other: Node3D in player.get_tree().get_nodes_in_group("enemy"):
		if not met.has(other.get_instance_id()) and other.global_position.distance_to(at) <= reach and _feels(other) and _is_open(at, other.global_position):
			near.append(other)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(at) < b.global_position.distance_to(at))
	return near


# What a lobbed machine does where it lands. Off the beat only the nearest one feels it.
func _lands(at: Vector3, speed: float, weighs: float, on_beat: bool, met: Dictionary, breaks_by: float, sends: Sends, by: int, came: Vector3) -> void:
	for other: Node3D in _around(at, LOB_M, met).slice(0, LOB_MOST if on_beat else 1):
		pin.call(other, other.global_position - at, speed, weighs * (BEAT_HITS if on_beat else 1.0), breaks_by)
		if is_instance_valid(other):
			# The one that it came down on goes on the way of the throw, those beside it away from there.
			var aside := (other.global_position - at).slide(Vector3.UP)
			_spend(sends, by, other, aside if aside.length() > BESIDE_M else came, speed)
	walled.call(null, at, Vector3.UP, speed)


func _is_down_at(at: Vector3, place: Vector3) -> bool:
	if at.slide(Vector3.UP).distance_to(place.slide(Vector3.UP)) >= LOB_M:
		return false
	# Not past a wall that it slid into.
	return _is_open(at, place)


func _is_open(from: Vector3, to: Vector3) -> bool:
	# High enough that a bump in the ground is no wall.
	_wall.from = from + Vector3.UP * OVER_M * 2.0
	_wall.to = to + Vector3.UP * OVER_M * 2.0
	return player.get_world_3d().direct_space_state.intersect_ray(_wall).is_empty()


# What a thrown wreck passes by, no lob and no skip goes for either.
func _feels(other: Node3D) -> bool:
	if not meets.call(other) or other.get("swarm") != null:
		return false
	return not other.has_method("fight") or other.call("fight") != "posture"


# A live one that skips is thrown anew at every machine, and must not meet the same one twice. Machines of one throw do
# not hit each other.
func has_met(carrier: Node3D, victim: Node3D) -> bool:
	# On its way back to Tarn it hits nobody.
	if returning.any(func(one: Return) -> bool: return one.id == carrier.get_instance_id()):
		return true
	var flight: Flight = _flying.get(carrier.get_instance_id())
	return flight != null and (flight.met.has(victim.get_instance_id()) or flight.mates.has(victim.get_instance_id()))
