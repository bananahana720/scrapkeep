extends RefCounted

# A slow ball books each attack by when it lands (LandingBook); a rolling one is
# paced by when attacks start.
const LandingBook := preload("res://src/combat/landing_book.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")

const START := 6
const PER_HEFT_CLASS := 1
const PER_WORLD := 2
const LATE := 12
const MIN_GAP := 0.2
const MAX_VOLLEY_JOIN := 2
const ATTACKING := "attack_budget"
const WAITING := "attack_budget_wait"
const OFF_META := "attack_budget_off"
const LAST_META := "attack_budget_last"
const VOLLEY_META := "attack_budget_volley"
const PACK_META := "pack_seq"
const CLOCKED_OUT_META := "clocked_out_until"
const HOLD_MOST_S := 3.0
# After a win: how wide the ball's way is kept, how far ahead of the ball, and how far off everybody goes in the end.
const WAY_M := 18.0
const WAY_MIDDLE_M := 2.5
const WAY_AHEAD_S := 1.6
const HOME_M := 50.0
# How long one that has left the waiting ring has to get its turn before it gives way to the next, and
# how long ago it may last have asked and still count as out there.
const COME_IN_S := 3.0
const COME_IN_LAPSE_S := 0.5
const ALLY_ATTACKING := "ally_attack_budget"
const ALLY_WAITING := "ally_attack_budget_wait"
const ALLY_LAST_META := "ally_attack_budget_last"
const ALLY_START := 2
const ALLY_LATE := 3
const ALLY_MIN_GAP := 0.25
const HEAD_META := "_attack_budget_head"
const ALLY_HEAD_META := "_attack_budget_ally_head"

static var _spatial_query := Callable()
static var _head_cache := {}
static var _volley_count := 0
static var _hold_until := -INF
static var _peace_until := -INF
static var _peace_while := Callable()
static var _way := PackedVector3Array()
static var _coming_in := {}


static func _reset() -> void:
	_spatial_query = Callable()
	_head_cache.clear()
	_volley_count = 0
	_hold_until = -INF
	_peace_until = -INF
	_peace_while = Callable()
	_way.clear()
	_coming_in.clear()
	LandingBook._reset()
	WaitingPlaces._reset()


static func reset_tree(tree: SceneTree) -> void:
	_head_cache.clear()
	_volley_count = 0
	_hold_until = -INF
	_peace_until = -INF
	_peace_while = Callable()
	_way.clear()
	_coming_in.clear()
	LandingBook._reset()
	WaitingPlaces._reset()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(ATTACKING):
		if is_instance_valid(node):
			node.remove_from_group(ATTACKING)
	for node in tree.get_nodes_in_group(WAITING):
		if is_instance_valid(node):
			node.remove_from_group(WAITING)
	if tree.root != null:
		for key in [LAST_META, VOLLEY_META, HEAD_META]:
			if tree.root.has_meta(key):
				tree.root.remove_meta(key)
	reset_ally(tree)


static func set_spatial_query(query: Callable) -> void:
	_spatial_query = query


static func clear_spatial_query() -> void:
	_spatial_query = Callable()


static func nearby_units(center: Vector3, radius: float, tree: SceneTree = null, group: String = "enemy") -> Array:
	if _spatial_query.is_valid():
		var hit = _spatial_query.call(center, radius, group)
		if hit is Array:
			return hit
	if tree == null:
		return []
	var out: Array = []
	var r_sq := radius * radius
	for node in tree.get_nodes_in_group(group):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var pos: Vector3 = (node as Node3D).global_position
		var dx := pos.x - center.x
		var dz := pos.z - center.z
		if dx * dx + dz * dz <= r_sq:
			out.append(node)
	return out


static func cap_at(heft_class: int, world: int) -> int:
	return mini(LATE, START + PER_HEFT_CLASS * maxi(0, heft_class - 1) + PER_WORLD * maxi(0, world - 1))


static func cap_for(unit: Node) -> int:
	var root = unit.get("world_root")
	if root == null or not is_instance_valid(root):
		return START
	var world_node = root.get_node_or_null("World")
	var director = world_node.get("director") if world_node != null else null
	if director == null:
		return START
	var crowd = director.get("crowd")
	return mini(cap_at(int(director.heft_class), int(director.world)), int(crowd.get("attackers", LATE)) if crowd is Dictionary else LATE)


static func attackers(tree: SceneTree) -> int:
	return tree.get_nodes_in_group(ATTACKING).size()


# Everybody small who is attacking, has a hit booked or a shot in the air.
static func at_the_ball(tree: SceneTree) -> Dictionary:
	var out := {}
	for node in tree.get_nodes_in_group(ATTACKING):
		out[node.get_instance_id()] = true
	for id in LandingBook.coming_from():
		out[id] = true
	# A shell can land a tick or two after the time booked for it: it counts until it is down.
	for shot in tree.get_nodes_in_group("enemy_shot"):
		var by = shot.get("lobber")
		if is_instance_valid(by) and not shot.returned:
			out[by.get_instance_id()] = true
	return out


# Beside an awake Warden or boss only a few small machines attack at once.
# Whoever already does may follow up with a second blow.
static func _fight_room(unit: Node, tree: SceneTree) -> bool:
	var cap := LandingBook.fight_cap()
	if cap <= 0:
		return true
	var busy := at_the_ball(tree)
	return busy.has(unit.get_instance_id()) or busy.size() < cap


# Whether a machine may leave the waiting ring to get near the ball: one that cuts ahead of it, or has
# to be close to strike. Ask each step while it wants to. Beside an awake Warden or boss no more are out
# at once than there are turns free, so the others do not all run at the same spot behind them.
static func may_come_in(unit: Node) -> bool:
	if not unit.is_inside_tree() or _off(unit):
		return true
	var tree := unit.get_tree()
	var free := cap_for(unit) - attackers(tree)
	var cap := LandingBook.fight_cap()
	if cap <= 0:
		return free > 0
	var busy := at_the_ball(tree)
	var id := unit.get_instance_id()
	if busy.has(id):
		return true
	free = mini(free, cap - busy.size())
	var now := Engine.get_physics_frames()
	var span := ceili(COME_IN_S * Engine.physics_ticks_per_second)
	var lapse := ceili(COME_IN_LAPSE_S * Engine.physics_ticks_per_second)
	for other in _coming_in.keys():
		if busy.has(other) or now - int(_coming_in[other].seen) > lapse:
			_coming_in.erase(other)
	var mine: Dictionary = _coming_in.get(id, {})
	# One that had its time and got no turn stays out of the way as long again.
	if not mine.is_empty():
		mine.seen = now
		if now - int(mine.since) >= span * 2:
			_coming_in.erase(id)
			mine = {}
		elif now - int(mine.since) >= span:
			return false
	var ahead := 0
	for other in _coming_in:
		if other == id:
			break
		ahead += int(now - int(_coming_in[other].since) < span)
	if ahead >= free:
		return false
	if mine.is_empty():
		_coming_in[id] = {"since": now, "seen": now}
	return true


# `lead` is the seconds from starting this attack to the earliest it can hurt.
# A slow ball gets a landing time booked first, and true only once it is time to
# start; keep asking with the latest lead until then. An attack that does no
# damage books nothing.
static func ask(unit: Node, lead := 0.0, hurts := true) -> bool:
	if unit.is_in_group(ATTACKING):
		return true
	if clocked_out(unit) or OnTheHook.holds(unit) or _held(unit):
		withdraw(unit)
		return false
	if not unit.is_inside_tree() or _off(unit):
		return true
	var tree := unit.get_tree()
	if LandingBook.slow() and hurts:
		return _ask_slow(unit, tree, lead)
	_drop_reservation(unit)
	_queue(unit)
	if cap_for(unit) - attackers(tree) <= 0 or not _fight_room(unit, tree):
		return false
	var joins := _joins_volley(unit, tree)
	if not joins:
		if not _gap_open(tree):
			return false
		if not _is_head(unit, tree, WAITING, HEAD_META):
			return false
	unit.remove_from_group(WAITING)
	_invalidate_head(tree, HEAD_META, unit)
	unit.add_to_group(ATTACKING)
	var volley := volley_of(unit)
	if joins:
		_volley_count += 1
	else:
		_volley_count = 1
	tree.root.set_meta(LAST_META, Engine.get_physics_frames())
	tree.root.set_meta(VOLLEY_META, volley)
	if hurts:
		LandingBook.claim(unit as Node3D, lead)
	return true


static func _ask_slow(unit: Node, tree: SceneTree, lead: float) -> bool:
	if LandingBook.entry_of(unit).is_empty():
		if LandingBook.in_exit((unit as Node3D).global_position):
			withdraw(unit)
			return false
		_queue(unit)
		if LandingBook.pending() >= _slow_cap(unit) or not _fight_room(unit, tree) or not _is_head(unit, tree, WAITING, HEAD_META):
			return false
		unit.remove_from_group(WAITING)
		_invalidate_head(tree, HEAD_META, unit)
		LandingBook.reserve(unit as Node3D, lead)
	if not LandingBook.due(unit, lead) or not LandingBook.keeps_gap(unit as Node3D, lead):
		return false
	unit.add_to_group(ATTACKING)
	_stamp(unit, tree)
	return true


static func _slow_cap(unit: Node) -> int:
	return int(LandingBook.row().attackers) if LandingBook.stopped() else cap_for(unit)


static func _stamp(unit: Node, tree: SceneTree) -> void:
	tree.root.set_meta(LAST_META, Engine.get_physics_frames())
	tree.root.set_meta(VOLLEY_META, volley_of(unit))
	_volley_count = 1


# For attacks a rolling ball never paced (a mortar shell, a swarm's dive): only
# a slow ball makes them wait for a booked landing.
static func ask_if_slow(unit: Node, lead: float) -> bool:
	if OnTheHook.holds(unit):
		withdraw(unit)
		return false
	if not unit.is_inside_tree() or _off(unit):
		return true
	if _held(unit) and not unit.is_in_group(ATTACKING):
		withdraw(unit)
		return false
	if LandingBook.slow():
		return _ask_slow(unit, unit.get_tree(), lead)
	if not unit.is_in_group(ATTACKING):
		withdraw(unit)
		if not _fight_room(unit, unit.get_tree()):
			return false
		LandingBook.claim(unit as Node3D, lead)
	return true


# A second blow from an attack already under way: a tether's whip, a trap's flip.
static func ask_follow_up(unit: Node, lead: float) -> bool:
	if at_peace() or clocked_out(unit) or OnTheHook.holds(unit):
		return false
	if not unit.is_inside_tree() or _off(unit):
		return true
	var tree := unit.get_tree()
	var body := unit as Node3D
	if not _fight_room(unit, tree):
		return false
	if not LandingBook.slow():
		if not (_gap_open(tree) or _joins_volley(unit, tree)):
			return false
		LandingBook.claim(body, lead, LandingBook.FOLLOW_UP)
	else:
		if LandingBook.entry_of(unit, LandingBook.FOLLOW_UP).is_empty():
			LandingBook.reserve(body, lead, LandingBook.FOLLOW_UP)
		if not LandingBook.due(unit, lead, LandingBook.FOLLOW_UP):
			return false
	_stamp(unit, tree)
	return true


# An elite affix's own strike, which runs beside whatever its host is doing.
static func ask_elite(unit: Node, lead: float) -> bool:
	if clocked_out(unit) or OnTheHook.holds(unit):
		return false
	if not unit.is_inside_tree() or _off(unit):
		return true
	if _held(unit) and LandingBook.entry_of(unit, LandingBook.ELITE).is_empty():
		return false
	if not _fight_room(unit, unit.get_tree()):
		return false
	if not LandingBook.slow():
		LandingBook.claim(unit as Node3D, lead, LandingBook.ELITE)
		return true
	if LandingBook.entry_of(unit, LandingBook.ELITE).is_empty():
		LandingBook.reserve(unit as Node3D, lead, LandingBook.ELITE)
	return LandingBook.due(unit, lead, LandingBook.ELITE)


# A machine too big to be made to wait: the pack books around its blow.
static func claim(unit: Node3D, lead: float) -> void:
	LandingBook.claim(unit, lead, LandingBook.MAIN, true)


# The attack has left the attacker and lands on its own.
static func loose(unit: Node) -> void:
	LandingBook.loose(unit)
	release(unit)


static func forget(unit: Node) -> void:
	LandingBook.cancel(unit, LandingBook.ELITE)
	release(unit)
	withdraw(unit)


static func _is_head(unit: Node, tree: SceneTree, group: String, meta_key: String) -> bool:
	if tree == null or tree.root == null:
		return true
	var frame := Engine.get_physics_frames()
	var root_id := tree.root.get_instance_id()
	var mine := _ticket_for(unit, group)
	var cached = _head_cache.get(meta_key)
	if cached is Array and cached.size() == 3 and int(cached[0]) == root_id and int(cached[1]) == frame:
		var head = instance_from_id(int(cached[2]))
		if head != null and is_instance_valid(head) and head.is_in_group(group):
			if head == unit:
				return true
			var head_ticket := _ticket_for(head, group)
			if _before(head_ticket, mine):
				return false
			# `unit` joined this frame with a lower instance id than the cached head.
			_head_cache[meta_key] = [root_id, frame, unit.get_instance_id()]
			return true
	var best: Node = unit
	var best_ticket := mine
	for other in tree.get_nodes_in_group(group):
		if other == unit or not is_instance_valid(other):
			continue
		var ticket := _ticket_for(other, group)
		if _before(ticket, best_ticket):
			best = other
			best_ticket = ticket
	_head_cache[meta_key] = [root_id, frame, best.get_instance_id()]
	return best == unit


static func _invalidate_head(tree: SceneTree, meta_key: String, unit: Node = null) -> void:
	if tree == null or tree.root == null or not _head_cache.has(meta_key):
		return
	if unit == null:
		_head_cache.erase(meta_key)
		return
	var cached = _head_cache.get(meta_key)
	if cached is Array and cached.size() == 3 and int(cached[0]) == tree.root.get_instance_id() and int(cached[2]) == unit.get_instance_id():
		_head_cache.erase(meta_key)


static func _ticket_for(unit: Node, group: String) -> Array:
	return [int(unit.get_meta(group, 0)), unit.get_instance_id()]


static func volley_of(unit: Node) -> Array:
	var pack := int(unit.get_meta(PACK_META, -1))
	return [pack, String(unit.get("kind"))] if pack >= 0 else [-1, unit.get_instance_id()]


static func _joins_volley(unit: Node, tree: SceneTree) -> bool:
	return not _gap_open(tree) and _volley_count < MAX_VOLLEY_JOIN and int(unit.get_meta(PACK_META, -1)) >= 0 \
		and tree.root.get_meta(VOLLEY_META, []) == volley_of(unit)


static func withdraw(unit: Node) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	_drop_reservation(unit)
	if unit.is_in_group(WAITING):
		if unit.is_inside_tree():
			_invalidate_head(unit.get_tree(), HEAD_META, unit)
		unit.remove_from_group(WAITING)


static func _drop_reservation(unit: Node) -> void:
	if not unit.is_in_group(ATTACKING):
		LandingBook.cancel(unit)


# For a moment that deserves a look: nobody starts anything new. What is under way goes on. It ends by
# itself, and asking again while it holds does not make it longer. Wardens, the Drop Hammer, Rogues and bosses never
# ask, so it does not hold them. None of them stands close enough to a cage to matter there.
static func hold_new(seconds: float) -> void:
	if LandingBook.now() >= _hold_until:
		_hold_until = LandingBook.now() + LandingBook.ticks(minf(seconds, HOLD_MOST_S))


# A fight is over: no attack starts, not of those who never ask for a turn either, and none lands. Everybody keeps moving.
# It ends by itself, or with the stage.
static func make_peace(seconds: float) -> void:
	_peace_until = maxf(_peace_until, LandingBook.now() + LandingBook.ticks(seconds))


# The same for as long as `asked` says yes, however long that is.
static func keep_peace_while(asked: Callable) -> void:
	_peace_while = asked


static func at_peace() -> bool:
	return LandingBook.now() < _peace_until or _peace_while.is_valid() and _peace_while.call()


# While the peace holds the way is the pilot's: from the lens over the ball to where it will be in a moment.
static func keep_way(lens: Vector3, ball: Vector3, velocity: Vector3) -> void:
	_way = PackedVector3Array([lens, ball, ball + velocity * WAY_AHEAD_S])


# How a machine at `at` gets out of that way, flat. Its length is how far it still has to go, zero for one that stands
# clear or while there is no peace. One right in the middle keeps to the side it is `going` to.
static func way_out(at: Vector3, going := Vector3.ZERO) -> Vector3:
	if _way.is_empty() or not at_peace():
		return Vector3.ZERO
	var flat := Vector3(at.x, 0.0, at.z)
	var nearest := Vector3.INF
	for i in 2:
		var a := _way[i] * Vector3(1, 0, 1)
		var b := _way[i + 1] * Vector3(1, 0, 1)
		var spot := Geometry3D.get_closest_point_to_segment(flat, a, b)
		if spot.distance_squared_to(flat) < nearest.distance_squared_to(flat):
			nearest = spot
	var out := flat - nearest
	var far := out.length()
	if far >= WAY_M:
		return Vector3.ZERO
	if far < WAY_MIDDLE_M and going != Vector3.ZERO:
		out = going
	elif far < 0.5:
		out = (_way[2] - _way[1]).cross(Vector3.UP) * Vector3(1, 0, 1)
	return (out.normalized() if out.length_squared() > 0.01 else Vector3.BACK) * (WAY_M - far)


# The same from the ball itself, for whoever has time to walk: nobody keeps standing about.
static func way_home(at: Vector3) -> Vector3:
	if _way.is_empty() or not at_peace():
		return Vector3.ZERO
	var out := (at - _way[1]) * Vector3(1, 0, 1)
	return out.normalized() * maxf(0.0, HOME_M - out.length())


static func _held(unit: Node) -> bool:
	return at_peace() or LandingBook.now() < _hold_until and not _off(unit)


static func clock_out(unit: Node, seconds: float) -> void:
	var until := Engine.get_physics_frames() + ceili(seconds * Engine.physics_ticks_per_second)
	unit.set_meta(CLOCKED_OUT_META, maxi(until, int(unit.get_meta(CLOCKED_OUT_META, 0))))


static func clocked_out(unit: Node) -> bool:
	return Engine.get_physics_frames() < int(unit.get_meta(CLOCKED_OUT_META, 0))


# The attack is over or broken off: whatever had not landed never will.
static func release(unit: Node) -> void:
	if unit.is_in_group(ATTACKING):
		unit.remove_from_group(ATTACKING)
	LandingBook.cancel(unit)
	LandingBook.cancel(unit, LandingBook.FOLLOW_UP)


static func gap_frames() -> int:
	return ceili(MIN_GAP * Engine.physics_ticks_per_second / Engine.time_scale - 0.0001)


static func _off(unit: Node) -> bool:
	var root = unit.get("world_root")
	return root != null and is_instance_valid(root) and root.has_meta(OFF_META)


static func _gap_open(tree: SceneTree) -> bool:
	if not tree.root.has_meta(LAST_META):
		return true
	return Engine.get_physics_frames() - int(tree.root.get_meta(LAST_META)) >= gap_frames()


static func _queue(unit: Node) -> void:
	if not unit.is_in_group(WAITING):
		unit.set_meta(WAITING, Engine.get_physics_frames())
		unit.add_to_group(WAITING)


static func _ticket(unit: Node) -> Array:
	return [int(unit.get_meta(WAITING, 0)), unit.get_instance_id()]


static func _before(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])


static func ally_cap_at(heft_class: int) -> int:
	return ALLY_LATE if heft_class >= 5 else ALLY_START


static func ally_attackers(tree: SceneTree) -> int:
	return tree.get_nodes_in_group(ALLY_ATTACKING).size() if tree != null else 0


static func ask_ally(unit: Node, heft_class := 1) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if unit.is_in_group(ALLY_ATTACKING):
		return true
	if not unit.is_inside_tree() or _off(unit):
		return true
	var tree := unit.get_tree()
	_queue_ally(unit)
	if ally_cap_at(heft_class) - ally_attackers(tree) <= 0:
		return false
	if not _ally_gap_open(tree):
		return false
	if not _is_head(unit, tree, ALLY_WAITING, ALLY_HEAD_META):
		return false
	unit.remove_from_group(ALLY_WAITING)
	_invalidate_head(tree, ALLY_HEAD_META, unit)
	unit.add_to_group(ALLY_ATTACKING)
	tree.root.set_meta(ALLY_LAST_META, Engine.get_physics_frames())
	return true


static func withdraw_ally(unit: Node) -> void:
	if unit != null and is_instance_valid(unit) and unit.is_in_group(ALLY_WAITING):
		if unit.is_inside_tree():
			_invalidate_head(unit.get_tree(), ALLY_HEAD_META, unit)
		unit.remove_from_group(ALLY_WAITING)


static func release_ally(unit: Node) -> void:
	if unit != null and is_instance_valid(unit) and unit.is_in_group(ALLY_ATTACKING):
		unit.remove_from_group(ALLY_ATTACKING)


static func reset_ally(tree: SceneTree) -> void:
	if tree == null:
		return
	for node in tree.get_nodes_in_group(ALLY_ATTACKING):
		if is_instance_valid(node):
			node.remove_from_group(ALLY_ATTACKING)
	for node in tree.get_nodes_in_group(ALLY_WAITING):
		if is_instance_valid(node):
			node.remove_from_group(ALLY_WAITING)
	_head_cache.erase(ALLY_HEAD_META)
	if tree.root != null and tree.root.has_meta(ALLY_LAST_META):
		tree.root.remove_meta(ALLY_LAST_META)
	if tree.root != null and tree.root.has_meta(ALLY_HEAD_META):
		tree.root.remove_meta(ALLY_HEAD_META)


static func ally_gap_frames() -> int:
	return ceili(ALLY_MIN_GAP * Engine.physics_ticks_per_second / Engine.time_scale - 0.0001)


static func _ally_gap_open(tree: SceneTree) -> bool:
	if tree == null or tree.root == null or not tree.root.has_meta(ALLY_LAST_META):
		return true
	return Engine.get_physics_frames() - int(tree.root.get_meta(ALLY_LAST_META)) >= ally_gap_frames()


static func _queue_ally(unit: Node) -> void:
	if not unit.is_in_group(ALLY_WAITING):
		unit.set_meta(ALLY_WAITING, Engine.get_physics_frames())
		unit.add_to_group(ALLY_WAITING)


static func _ally_ticket(unit: Node) -> Array:
	return [int(unit.get_meta(ALLY_WAITING, 0)), unit.get_instance_id()]
