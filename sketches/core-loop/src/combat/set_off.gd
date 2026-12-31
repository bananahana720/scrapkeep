extends Node3D

# Hit a machine fast, and its blow goes off where you knocked it, into its own pack. Whoever that blow meets goes off
# too, in its turn. One that winds up sets off more, the later you hit it, and gives way: the ball keeps its speed.
# What will happen is drawn before the ball gets there, and what was drawn is what happens: both come out of plan().
# Nothing here touches the ball, and nothing it sets off can hurt it.

const Rows := preload("res://src/combat/set_off_rows.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Blow := preload("res://src/combat/set_off_blow.gd")
const Marks := preload("res://src/combat/set_off_marks.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const Context := preload("res://src/core/context.gd")
const ExceptionHold := preload("res://src/movement/exception_hold.gd")
const Contact := preload("res://src/movement/contact.gd")

const BY_THE_BALL := ["ram", "stomp", "slam"]
const BALL_RADIUS := 1.05
# The ball meets nobody farther off than this in its next steps.
const NEAR_BY_M := 8.0
# The drawing looks this far along the ball's way.
const AHEAD_S := 0.9
const AHEAD_M := 5.0
const LOOK_AHEAD_M := 14.0
const HIGH_M := 4.0
# So many blows land or end in one step at most. The rest follow in the next: a beaten machine costs time.
const MOST_A_STEP := 1
const STEEP := 0.6
const FALL := 30.0
const DOWN_M := 8.0
const ONTO_LANE_S := 0.12
# Whoever has walked so far off its place since the drawing is not met any more.
const STRAYS_M := 3.0
# A chain takes a step more here and there than was reckoned.
const SHOCK_S := 0.3
# Whoever goes off next stays about where it was drawn.
const HELD_THROW := 5.0
# A blow never starts right at the machine it came from.
const NEAREST_M := 0.4
# The notes of a chain, in half tones: a blues scale going up.
const SCALE := [0, 3, 5, 6, 7, 10, 12, 15, 17]
const NOTE := "panel_note"


# Who gives way to the ball. It hangs on the player and outlives the rule: a body turns solid again once it is clear of
# the ball and never on a clock, for a body that turns solid round the ball would throw it.
class Leave extends Node:
	var exceptions: ExceptionHold
	var closing := false
	# Body id -> its body, and whether its blow still goes on.
	var _bodies := {}
	var _needed := {}

	func keep(body: PhysicsBody3D) -> void:
		var id := body.get_instance_id()
		_needed[id] = true
		# Somebody else's hold serves as well, until they let go.
		if exceptions.holding(body) and not exceptions.lent(body) and not exceptions.releasing(body):
			return
		exceptions.hold(body)
		_bodies[id] = body

	func let(body: PhysicsBody3D) -> void:
		@warning_ignore("return_value_discarded")
		_needed.erase(body.get_instance_id())

	func _physics_process(_delta: float) -> void:
		for id: int in _bodies.keys():
			var body: Variant = _bodies[id]
			if is_instance_valid(body):
				if _needed.has(id) or not exceptions.clear_of(body):
					continue
				exceptions.release(body)
			@warning_ignore("return_value_discarded")
			_bodies.erase(id)
			@warning_ignore("return_value_discarded")
			_needed.erase(id)
		if closing and _bodies.is_empty():
			queue_free()


signal went_off(kind: String, link: int)
signal was_met(enemy: EnemyBase, link: int)

var ctx: Context
# Tallies, for the tests and the computer player.
var chains := 0
var longest := 0
var blows := 0
var met := 0

var _blows: Array[Blow] = []
# Machine id -> its Blow, from the moment it is due until it is over.
var _held := {}
# Machine id -> how far its wind-up was at the last look.
var _loaded := {}
var _pool: Array[EnemyBase] = []
var _look := 0.0
var _shown: Array[Blow] = []
var _marks: Marks
# Blows of the chains that run which are over already: it counts the notes.
var _finished := 0
var _room := 0
# What was drawn for the machine the ball is ramming in this very step.
var _drawn: Array[Blow] = []
var _leave: Leave


func setup(ctx_ref: Context) -> void:
	ctx = ctx_ref
	name = "SetOff"
	_leave = Leave.new()
	_leave.exceptions = ctx.player.exceptions
	ctx.player.add_child(_leave)
	_marks = Marks.new()
	add_child(_marks)
	SignalLifetime.listen(self, ctx.events.enemy_struck, _on_struck)
	SignalLifetime.listen(self, ctx.events.stage_entered, func(_stage: int, _retry: bool) -> void: _let_all_go())
	SignalLifetime.listen(self, ctx.events.stage_content_cleared, func(_reason: String) -> void: _let_all_go())


func _exit_tree() -> void:
	_let_all_go()
	_leave.closing = true


func live() -> bool:
	@warning_ignore("unsafe_method_access")
	return ctx.flow != null and ctx.flow.in_play() and ctx.player != null


func busy() -> int:
	return _blows.size()


# Whether `enemy` has been set off and its blow is not over yet.
func holds(enemy: EnemyBase) -> bool:
	return _blow_of(enemy) != null


# A machine out of the pool is another one, though its id is the same.
func _blow_of(enemy: EnemyBase) -> Blow:
	var one: Blow = _held.get(enemy.get_instance_id())
	return one if one != null and one.epoch == enemy.spawn_epoch else null


# Machine id -> share of its wind-up, for whoever is winding up near the ball.
func loaded() -> Dictionary:
	return _loaded


# --- What would happen.

# How far the wind-up of `enemy` is, 0 to 1, or -1 when it is not winding up. The blow itself is no wind-up any more.
static func wound(enemy: EnemyBase) -> float:
	if not enemy.winding_up():
		return -1.0
	var phase: String = enemy.attack_phase_now()
	if phase != "" and phase != EnemyBase.PHASE_WINDUP:
		return -1.0
	var mark := enemy.telegraph()
	var progress: float = float(mark.get("progress")) if is_instance_valid(mark) else enemy.attack_progress()
	return progress if progress < 1.0 else -1.0


static func may_go_off(enemy: EnemyBase) -> bool:
	return not enemy.is_dead() and not Rows.row(enemy.kind).is_empty() and enemy.fight() != "posture"


# `progress`: below 0 for one that does not wind up.
static func links_for(progress: float, tier := 0) -> int:
	if progress < 0.0:
		return Rows.FAST_LINKS[tier]
	return Rows.LINKS.y if late(progress) else Rows.LINKS.x


# The last part of the wind-up, when a hit is worth the most.
static func late(progress: float) -> bool:
	return progress >= Rows.LATE


func _links(enemy: EnemyBase) -> int:
	return links_for(wound(enemy), ctx.player.speed_tier())


# Where a ball at `ball` that rolls along `way` knocks a machine at `at`: half where it rolls, half where it touches.
static func knocked_way(ball: Vector3, way: Vector3, at: Vector3) -> Vector3:
	var out := Vector3(at.x - ball.x, 0.0, at.z - ball.z).normalized()
	var on := Vector3(way.x, 0.0, way.z).normalized()
	var both := out + on
	return both.normalized() if both.length() > 0.1 else (out if out != Vector3.ZERO else Vector3.FORWARD)


# The whole chain that starts with `first` going off along `dir`, `links` blows at most. `pool` is all it can meet.
func plan(first: EnemyBase, dir: Vector3, links: int, pool: Array[EnemyBase], is_late := false) -> Array[Blow]:
	var out: Array[Blow] = []
	var taken := {first.get_instance_id(): true}
	out.append(_blow(first, _toward_next(first, dir, pool, taken, Rows.TURNS_DEG if is_late else Rows.FIRST_TURNS_DEG, dir, is_late), 0, is_late))
	var i := 0
	while i < out.size():
		var one := out[i]
		i += 1
		_meet(one, pool, taken)
		for hit: Dictionary in one.hits:
			if out.size() >= links:
				break
			if not may_go_off(hit.enemy) or holds(hit.enemy):
				continue
			var next := _blow(hit.enemy, _onward(one, hit, pool, taken, dir, is_late), one.link + 1, is_late)
			hit.next = next
			out.append(next)
	return out


static func _row(kind: String, is_late: bool) -> Dictionary:
	return Rows.late_row(kind) if is_late else Rows.row(kind)


func _blow(enemy: EnemyBase, dir: Vector3, link: int, is_late: bool) -> Blow:
	var one := Blow.new()
	one.enemy = enemy
	one.epoch = enemy.spawn_epoch
	one.form = Rows.form(enemy.kind)
	one.row = _row(enemy.kind, is_late)
	one.from = enemy.global_position
	one.dir = dir
	one.link = link
	one.length = float(one.row.length)
	if one.length > 0.0:
		_cut_at_wall(one)
		@warning_ignore("unsafe_method_access")
		one.rise = ctx.terrain.ground_below(one.end_point()) + enemy.half_height - one.from.y
	one.ends = float(one.row.radius) / float(one.row.speed) if one.form == "burst" else maxf(one.length, 2.0) / float(one.row.speed)
	return one


func _cut_at_wall(one: Blow) -> void:
	var from := one.from + Vector3.UP * 0.5
	var end := one.end_point()
	@warning_ignore("unsafe_method_access")
	end.y = maxf(ctx.terrain.ground_below(end) + 1.0, one.from.y - HIGH_M)
	# A slope on the way is no wall, but one may stand behind it.
	for i in 3:
		var hit := _ray(from, end)
		if hit.is_empty():
			return
		if absf(hit.normal.y) <= STEEP:
			one.walled = true
			one.length = maxf(1.0, Vector2(hit.position.x - one.from.x, hit.position.z - one.from.z).length() - one.enemy.radius)
			return
		from = hit.position + Vector3.UP * 1.0
		end.y = maxf(end.y, from.y)


# No wall stands between. A slope is no wall.
func _open(from: Vector3, to: Vector3) -> bool:
	var hit := _ray(from + Vector3.UP * 0.5, to + Vector3.UP * 0.5)
	return hit.is_empty() or absf(hit.normal.y) > STEEP


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


# Writes down whom it meets and when, and takes them: nobody is met twice in one chain.
func _meet(one: Blow, pool: Array[EnemyBase], taken: Dictionary) -> void:
	var speed := float(one.row.speed)
	var middle := one.end_point() if one.form == "lob" else one.from
	for enemy in pool:
		if not is_instance_valid(enemy) or taken.has(enemy.get_instance_id()):
			continue
		var to: Vector3 = enemy.global_position - middle
		var lies := middle.y if one.row.has("radius") else one.height(to.dot(one.dir))
		var at := -1.0
		if absf(enemy.global_position.y - lies) > HIGH_M:
			continue
		to.y = 0.0
		if one.row.has("radius"):
			if to.length() <= float(one.row.radius) + enemy.radius * 0.5:
				if not _open(middle, enemy.global_position):
					continue
				at = one.ends if one.form == "lob" else to.length() / speed
		else:
			var along := to.dot(one.dir)
			var aside := absf(to.cross(one.dir).y)
			if along > NEAREST_M and along <= one.length + enemy.radius + 0.5 and aside <= float(one.row.wide) * 0.5 + enemy.radius:
				at = minf(along / speed, one.ends)
		if at >= 0.0:
			taken[enemy.get_instance_id()] = true
			one.hits.append({"enemy": enemy, "id": enemy.get_instance_id(), "epoch": enemy.spawn_epoch, "at": at, "stood": enemy.global_position, "next": null})
	one.hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	for i in range(1, one.hits.size()):
		one.hits[i].at = maxf(one.hits[i].at, float(one.hits[i - 1].at) + Rows.APART_S)
	if not one.hits.is_empty():
		one.ends = maxf(one.ends, float(one.hits[-1].at))


# A machine that is met goes off away from what met it, and turns a little to reach the next one.
func _onward(one: Blow, hit: Dictionary, pool: Array[EnemyBase], taken: Dictionary, on: Vector3, is_late: bool) -> Vector3:
	var enemy: EnemyBase = hit.enemy
	var ring := one.ring_middle()
	var out: Vector3 = enemy.global_position - (ring if ring.is_finite() else one.from)
	out.y = 0.0
	var dir := out.normalized() if out.length() > 0.5 else one.dir
	if not ring.is_finite():
		var aside := one.dir.cross(Vector3.UP) * signf(out.dot(one.dir.cross(Vector3.UP)))
		dir = (one.dir + aside * 0.6).normalized()
	return _toward_next(enemy, dir, pool, taken, Rows.LATE_TURNS_DEG if is_late else Rows.TURNS_DEG, on, is_late)


# Whoever goes off turns a little, to where its blow meets the most, and among those to the nearest. `on` is where the ball
# knocked the first one: a way that leads on there comes first, for there the player looks.
func _toward_next(enemy: EnemyBase, dir: Vector3, pool: Array[EnemyBase], taken: Dictionary, turns_deg: float, on: Vector3, is_late: bool) -> Vector3:
	var row := _row(enemy.kind, is_late)
	var others: Array[EnemyBase] = []
	for other in pool:
		if is_instance_valid(other) and other != enemy and not taken.has(other.get_instance_id()):
			others.append(other)
	var best := dir
	var most := 0.0
	var turns := cos(deg_to_rad(turns_deg))
	for other in others:
		var to := other.global_position - enemy.global_position
		to.y = 0.0
		var far := to.length()
		if far < 2.0 or to.dot(dir) < turns * far:
			continue
		var way := to / far
		var worth := 1.0 / (1.0 + absf(far - (float(row.length) if row.has("radius") else 0.0))) + Rows.AHEAD_WORTH * way.dot(on)
		for one in others:
			worth += float(_would_meet(enemy.global_position, way, row, one))
		if worth > most:
			most = worth
			best = way
	return best


# Whether a blow of this kind from `from` along `way` reaches `other`. Walls are left to the plan itself.
static func _would_meet(from: Vector3, way: Vector3, row: Dictionary, other: EnemyBase) -> bool:
	var to := other.global_position - from
	to.y = 0.0
	if row.has("radius"):
		return (to - way * float(row.length)).length() <= float(row.radius) + other.radius * 0.5
	var along := to.dot(way)
	return along > NEAREST_M and along <= float(row.length) + other.radius and absf(to.cross(way).y) <= float(row.wide) * 0.5 + other.radius


# --- What happens.

func _on_struck(struck: Node3D, kind: String, _force: float) -> void:
	if not is_instance_valid(struck) or not struck is EnemyBase or not live():
		return
	var enemy: EnemyBase = struck
	if kind in BY_THE_BALL and may_go_off(enemy) and not holds(enemy):
		if not _drawn.is_empty() and _drawn[0].enemy == enemy:
			_start(_drawn)
			_drawn = []
		elif not _shown.is_empty() and _shown[0].enemy == enemy and _shown[0].alive():
			_start(_shown)
		else:
			var links := _links(enemy)
			if links > 0:
				set_off(enemy, knocked_way(ctx.player.ball_position(), ctx.player.planar_velocity(), enemy.global_position), links, late(wound(enemy)))
	# It lives until its own blow is over. What would have beaten it before that, it owes.
	var one := _blow_of(enemy)
	if one != null:
		@warning_ignore("unsafe_method_access")
		var result: Dictionary = ctx.spawner.pending_strike_result(enemy)
		var dealt := float(result.get("dealt", 0.0))
		if not result.get("absorbed", false) and dealt >= enemy.hp:
			one.owed += dealt + 1.0 - enemy.hp
			enemy.hp = dealt + 1.0


func set_off(first: EnemyBase, dir: Vector3, links: int, is_late := false) -> void:
	if holds(first):
		return
	_gather()
	_start(plan(first, dir, links, _pool, is_late))


func _start(chain: Array[Blow]) -> void:
	chain[0].wait = 0.0
	# What was shown may count on somebody who is taken now.
	_shown = []
	var begins := {chain[0]: 0.0}
	for one in chain:
		_held[one.enemy.get_instance_id()] = one
		_leave.keep(one.enemy)
		one.enemy.staggers_unmarked = true
		for hit: Dictionary in one.hits:
			var at: float = begins[one] + hit.at
			# It stops where it was drawn until the blow comes: what was shown is what happens.
			var named: EnemyBase = hit.enemy
			named.knockdown(at + SHOCK_S, one.dir, 0.0)
			if hit.next != null:
				begins[hit.next] = at + Rows.BEAT_S
	_blows.append_array(chain)
	chains += 1


func _physics_process(delta: float) -> void:
	if live():
		step(delta)
	elif not _blows.is_empty() or not _shown.is_empty() or not _loaded.is_empty():
		_let_all_go()


func step(delta: float) -> void:
	_room = MOST_A_STEP
	# Whoever waits for its turn gives way as well.
	for one in _blows:
		if one.alive():
			_leave.keep(one.enemy)
	for one: Blow in _blows.duplicate():
		if one.clock < 0.0:
			one.wait -= delta
			if one.wait <= 0.0:
				_begin(one)
		else:
			_step(one, delta)
	_look -= delta
	if _look <= 0.0:
		_look = Rows.LOOK_S
		_look_round()
	_roll_through(delta)
	_marks.show_all(_blows, _shown, _loaded, _pool, ctx.terrain, ctx.player.ball_position(), delta)


# The ball rams a machine that winds up without being slowed by it: the machine gives way.
func _roll_through(delta: float) -> void:
	if not ctx.player.rolls_to_ram():
		return
	var ball: Vector3 = ctx.player.ball_position()
	var way: Vector3 = ctx.player.planar_velocity()
	var on := way.normalized()
	for enemy in _pool:
		if not is_instance_valid(enemy):
			continue
		var to: Vector3 = enemy.global_position - ball
		var along := to.dot(on)
		if along <= 0.0 or along > NEAR_BY_M or absf(to.y) > enemy.half_height + BALL_RADIUS:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var beside := flat - on * along
		if beside.length() >= BALL_RADIUS + _reaches(enemy, -beside.normalized()):
			continue
		if flat.length() - BALL_RADIUS - _reaches(enemy, -flat.normalized()) > (way.length() + enemy.velocity.length()) * delta * 1.5:
			continue
		if holds(enemy) or not may_go_off(enemy) or wound(enemy) < 0.0:
			continue
		# What was drawn is what happens. Whoever began since the last look is planned now.
		_drawn = _shown if not _shown.is_empty() and _shown[0].enemy == enemy and _shown[0].alive() \
			else plan(enemy, knocked_way(_touches_at(enemy, way), way, enemy.global_position), links_for(wound(enemy)), _pool, late(wound(enemy)))
		_shown = []
		_leave.keep(enemy)
		ctx.player.ram_in_passing(enemy, -Vector3(to.x, 0.0, to.z).normalized())
		_drawn = []
		if is_instance_valid(enemy) and not holds(enemy):
			_leave.let(enemy)
		return


# How far its solids reach from its middle along `dir`, which lies flat. Many a machine is wider than its radius.
static func _reaches(enemy: EnemyBase, dir: Vector3) -> float:
	var most := 0.0
	for id in enemy.get_shape_owners():
		if enemy.is_shape_owner_disabled(id):
			continue
		var at: Transform3D = Transform3D(enemy.global_basis) * enemy.shape_owner_get_transform(id)
		for i in enemy.shape_owner_get_shape_count(id):
			var shape: Shape3D = enemy.shape_owner_get_shape(id, i)
			var out := 0.0
			if shape is BoxShape3D:
				var half: Vector3 = (shape as BoxShape3D).size * 0.5
				out = absf(at.basis.x.dot(dir)) * half.x + absf(at.basis.y.dot(dir)) * half.y + absf(at.basis.z.dot(dir)) * half.z
			elif shape.get("radius") != null:
				out = float(shape.get("radius")) * at.basis.x.length()
			most = maxf(most, at.origin.dot(dir) + out)
	return most


func _begin(one: Blow) -> void:
	if not one.alive():
		_drop(one)
		return
	one.clock = 0.0
	blows += 1
	longest = maxi(longest, one.link + 1)
	# The lane stays the one that was drawn. It slides onto it from where it stands now.
	one.off = one.enemy.global_position - one.from
	one.off.y = 0.0
	one.enemy.knockdown(one.ends + 0.4, one.dir, 0.0)
	_sound(NOTE, 2.0, pow(2.0, SCALE[mini(_nth(), SCALE.size() - 1)] / 12.0))
	went_off.emit(one.enemy.kind, one.link)


func _nth() -> int:
	return _blows.filter(func(one: Blow) -> bool: return one.clock >= 0.0).size() - 1 + _finished


func _step(one: Blow, delta: float) -> void:
	one.clock += delta
	if one.alive() and one.form in ["dash", "charge"]:
		_carry(one, delta)
	while _room > 0 and one.met < one.hits.size() and float(one.hits[one.met].at) <= one.clock:
		_room -= 1
		_land(one, one.hits[one.met])
		one.met += 1
	if one.clock >= one.ends and one.met == one.hits.size() and _room > 0:
		_room -= 1
		_finish(one)


# The machine flies along its lane, over the ground.
func _carry(one: Blow, delta: float) -> void:
	var enemy := one.enemy
	var to := one.from + one.dir * minf(one.clock * float(one.row.speed), one.length)
	to += one.off * maxf(0.0, 1.0 - one.clock / ONTO_LANE_S)
	one.climb -= FALL * delta
	# Rock or a deck, whichever is under it.
	var under := _ray(Vector3(to.x, enemy.global_position.y + 1.5, to.z), Vector3(to.x, enemy.global_position.y - DOWN_M, to.z))
	@warning_ignore("unsafe_method_access")
	var low: float = (under.position.y if not under.is_empty() else ctx.terrain.ground_below(to)) + enemy.half_height
	to.y = enemy.global_position.y + one.climb * delta
	if to.y <= low:
		to.y = low
		one.climb = 0.0
	var lean := Basis(Vector3.UP.cross(one.dir).normalized(), 0.35)
	enemy.hang(to, lean.scaled(Vector3.ONE * enemy.body_size), delta)


func _land(one: Blow, hit: Dictionary) -> void:
	# Whoever is gone by now is no machine any more, so the type comes after the question.
	var enemy: EnemyBase = hit.enemy if is_instance_valid(hit.enemy) else null
	if enemy == null or enemy.is_dead() or enemy.spawn_epoch != hit.epoch or _got_away(one, hit):
		if hit.next != null:
			_drop(hit.next)
		return
	met += 1
	was_met.emit(enemy, one.link)
	_marks.struck(enemy)
	var ring := one.ring_middle()
	var away: Vector3 = enemy.global_position - (ring if ring.is_finite() else one.from)
	away.y = 0.0
	if not ring.is_finite():
		# To its side of the lane, so the lane stays open for the blow behind it.
		away = one.dir * 0.6 + one.dir.cross(Vector3.UP) * (1.0 if away.dot(one.dir.cross(Vector3.UP)) >= 0.0 else -1.0)
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	ctx.spawner.effects.spark(enemy.global_position, Marks.TEAL)
	@warning_ignore("unsafe_method_access")
	ctx.spawner.wreck_hit(enemy, away.normalized(), float(one.row.throw) if hit.next == null else HELD_THROW, float(one.row.damage))
	if hit.next != null:
		hit.next.wait = Rows.BEAT_S


# A ring meets whoever is still inside it. A lane meets whoever still stands about where it was drawn.
func _got_away(one: Blow, hit: Dictionary) -> bool:
	var enemy: EnemyBase = hit.enemy
	var ring := one.ring_middle()
	if ring.is_finite():
		var out := enemy.global_position - ring
		return Vector2(out.x, out.z).length() > float(one.row.radius) + enemy.radius
	return enemy.global_position.distance_to(hit.stood) > STRAYS_M


func _finish(one: Blow) -> void:
	@warning_ignore("return_value_discarded")
	_blows.erase(one)
	_finished += 1
	var at := one.end_point() if one.form != "burst" else one.from
	if one.row.has("radius"):
		@warning_ignore("unsafe_method_access", "unsafe_property_access")
		ctx.spawner.effects.shockwave(at, float(one.row.radius), Marks.TEAL)
		_sound("slam_boom", -4.0, 1.2)
	elif one.walled:
		@warning_ignore("unsafe_method_access", "unsafe_property_access")
		ctx.spawner.effects.spark(at, Marks.TEAL)
		_sound("chain_crash", -2.0, 0.8)
	_release(one)
	if one.alive():
		if one.form in ["dash", "charge"]:
			one.enemy.knock(one.dir, 9.0 * float(one.enemy.weight))
		@warning_ignore("unsafe_method_access")
		ctx.spawner.strike(one.enemy, "pin", maxf(one.owed, float(one.row.spent)))
	if _blows.is_empty():
		_finished = 0


# It never went off: it gets what it took meanwhile, and goes on.
func _drop(one: Blow) -> void:
	@warning_ignore("return_value_discarded")
	_blows.erase(one)
	_release(one)
	for hit: Dictionary in one.hits:
		if hit.next != null:
			_drop(hit.next)
	if one.alive() and one.owed > 0.0:
		@warning_ignore("unsafe_method_access")
		ctx.spawner.strike(one.enemy, "pin", one.owed)


func _release(one: Blow) -> void:
	if not is_instance_valid(one.enemy):
		return
	if _held.get(one.enemy.get_instance_id()) == one:
		@warning_ignore("return_value_discarded")
		_held.erase(one.enemy.get_instance_id())
	# The ball's leave to pass belongs to the body, whoever lives in it now.
	_leave.let(one.enemy)
	one.enemy.staggers_unmarked = false
	if one.enemy.is_inside_tree() and one.enemy.spawn_epoch == one.epoch and one.enemy.hangs and one.clock >= 0.0:
		one.enemy.unhang(one.dir * 6.0)
		one.enemy.scale = Vector3.ONE * one.enemy.body_size


func _let_all_go() -> void:
	for one in _blows:
		_release(one)
	_blows.clear()
	_held.clear()
	_loaded.clear()
	_shown.clear()
	_pool.clear()
	_finished = 0
	_marks.clear()


# --- What the player is shown.

func _gather() -> void:
	_pool.clear()
	var middle: Vector3 = ctx.player.ball_position() + ctx.player.planar_velocity().limit_length(LOOK_AHEAD_M)
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	for enemy: Node in ctx.spawner.spatial_hash.query_radius(middle, Rows.LOOK_M, 0.0):
		if enemy is EnemyBase and (enemy as EnemyBase).fight() != "posture":
			_pool.append(enemy)
			if _pool.size() >= Rows.LOOK_MOST:
				return


func _look_round() -> void:
	_gather()
	_loaded.clear()
	for enemy in _pool:
		if may_go_off(enemy) and not holds(enemy):
			var progress := wound(enemy)
			if progress >= 0.0:
				_loaded[enemy.get_instance_id()] = progress
	_shown.clear()
	var next := _in_the_way()
	if next != null:
		var way: Vector3 = ctx.player.planar_velocity()
		_shown = plan(next, knocked_way(_touches_at(next, way), way, next.global_position), _links(next), _pool, late(wound(next)))


# The machine that winds up and that the ball hits next if it rolls on as it does.
func _in_the_way() -> EnemyBase:
	var ball: Vector3 = ctx.player.ball_position()
	var way: Vector3 = ctx.player.planar_velocity()
	if not ctx.player.rolls_to_ram():
		return null
	var on := way.normalized()
	var best: EnemyBase = null
	var nearest := way.length() * AHEAD_S + AHEAD_M
	for enemy in _pool:
		if holds(enemy) or not may_go_off(enemy) or _links(enemy) == 0:
			continue
		var to: Vector3 = enemy.global_position - ball
		to.y = 0.0
		var along := to.dot(on)
		if along > 0.0 and along < nearest and absf(to.cross(on).y) < enemy.radius + BALL_RADIUS:
			nearest = along
			best = enemy
	return best


# Where the ball is when it touches `enemy`.
func _touches_at(enemy: EnemyBase, way: Vector3) -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	var on := way.normalized()
	var to: Vector3 = enemy.global_position - ball
	to.y = 0.0
	var aside := absf(to.cross(on).y)
	var reach: float = enemy.radius + BALL_RADIUS
	return ball + on * maxf(0.0, to.dot(on) - sqrt(maxf(0.0, reach * reach - aside * aside)))


func shown() -> Array[Blow]:
	return _shown


func _sound(id: String, db: float, pitch: float) -> void:
	@warning_ignore("unsafe_method_access")
	var audio: Variant = ctx.root.audio()
	if audio != null:
		@warning_ignore("unsafe_method_access")
		audio.play("slammed", db, pitch, "SFX", id)
