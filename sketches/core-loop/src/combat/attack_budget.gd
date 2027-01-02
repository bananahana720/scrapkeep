extends RefCounted

# A slow ball books each attack by when it lands (LandingBook); a rolling one is
# paced by when attacks start.
const LandingBook := preload("res://src/combat/landing_book.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")

const START := 6
const PER_HEFT_CLASS := 1
const PER_WORLD := 2
const LATE := 12
const MIN_GAP := 0.2
# Of these kinds no more than so many attack at once: a cutter's mark lies for two seconds, and four of them would never
# leave the floor clear.
const KIND_AT_ONCE := {"line_cutter": 2}
const MAX_VOLLEY_JOIN := 2
# With more machines than this in line, blows also fall between two beats.
const BEAT_LINE := 2
# So many blows may fall on one beat, whoever strikes.
const ON_ONE_BEAT := 2
# Two strikes this close are seen as one beat.
const SAME_BEAT_S := 0.1
const ATTACKING := "attack_budget"
const WAITING := "attack_budget_wait"
const OFF_META := "attack_budget_off"
const LAST_META := "attack_budget_last"
const VOLLEY_META := "attack_budget_volley"
const PACK_META := "pack_seq"
const CLOCKED_OUT_META := "clocked_out_until"
const ARRIVAL_META := "arrival_state"
const HOLD_MOST_S := 3.0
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
const NEXT_UP := 3
const HEAD_META := "_attack_budget_head"
const ALLY_HEAD_META := "_attack_budget_ally_head"

static var _spatial_query := Callable()
static var _head_cache := {}
static var _next := []
static var _next_frame := -1
static var _volley_count := 0
static var _hold_until := -INF
static var _peace_until := -INF
static var _warden_until := -INF
static var _coming_in := {}
# The tick each machine that was let go strikes on, by id.
static var _strikes := {}


static func _reset() -> void:
	_spatial_query = Callable()
	_head_cache.clear()
	_next = []
	_next_frame = -1
	_volley_count = 0
	_hold_until = -INF
	_peace_until = -INF
	_warden_until = -INF
	_coming_in.clear()
	MusicBeat.clear_waits()
	_strikes.clear()
	LandingBook._reset()
	WaitingPlaces._reset()


static func reset_tree(tree: SceneTree) -> void:
	_head_cache.clear()
	_next = []
	_next_frame = -1
	_volley_count = 0
	_hold_until = -INF
	_peace_until = -INF
	_warden_until = -INF
	_coming_in.clear()
	MusicBeat.clear_waits()
	_strikes.clear()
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


static func _kind_has_room(unit: Node, tree: SceneTree) -> bool:
	var kind := str(unit.get("kind"))
	if not KIND_AT_ONCE.has(kind):
		return true
	return at_the_ball(tree).keys().filter(func(id: int) -> bool:
		var other := instance_from_id(id)
		return other != unit and is_instance_valid(other) and str(other.get("kind")) == kind).size() < KIND_AT_ONCE[kind]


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
# damage books nothing. `strike` is the seconds to the moment the player sees it
# strike, where that is not when it hurts: a charge sets off, and arrives later.
# That moment falls on the beat.
static func ask(unit: Node, lead := 0.0, hurts := true, strike := -1.0) -> bool:
	if unit.is_in_group(ATTACKING):
		return true
	if clocked_out(unit) or OnTheHook.holds(unit) or _held(unit):
		withdraw(unit)
		return false
	if not unit.is_inside_tree() or _off(unit):
		return true
	# Two machines in one place look like one. A turn or a landing it has is kept: the wait is short, and a landing
	# given up leaves a hole in the beat of hits on a stopped ball.
	if unit.has_method("waits_to_part") and unit.waits_to_part():
		return false
	var tree := unit.get_tree()
	if not _kind_has_room(unit, tree):
		withdraw(unit)
		return false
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
	if not _on_beat(unit, tree, strike if strike >= 0.0 else lead):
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


static func _on_beat(unit: Node, tree: SceneTree, strike: float) -> bool:
	var now := LandingBook.now()
	var at := now + LandingBook.ticks(strike)
	var near := 0
	for id: int in _strikes.keys():
		var other: float = _strikes[id]
		if other < now:
			var _over: bool = _strikes.erase(id)
		elif id != unit.get_instance_id() and absf(other - at) <= LandingBook.ticks(SAME_BEAT_S):
			near += 1
	if not MusicBeat.may_start(unit.get_instance_id(), strike, now, 2 if tree.get_node_count_in_group(WAITING) > BEAT_LINE else 1, near >= ON_ONE_BEAT):
		return false
	_strikes[unit.get_instance_id()] = at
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
	# A thrower the camera has not found yet is clocked out. It must not book: it drops the booking on its next step and
	# books again, so its blow never comes and its place is never free.
	if (clocked_out(unit) or _held(unit)) and not unit.is_in_group(ATTACKING):
		withdraw(unit)
		return false
	if LandingBook.slow():
		return _ask_slow(unit, unit.get_tree(), lead)
	if not unit.is_in_group(ATTACKING):
		withdraw(unit)
		if not _fight_room(unit, unit.get_tree()) or not _on_beat(unit, unit.get_tree(), lead):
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
	if _yields(unit):
		LandingBook.cancel(unit, LandingBook.ELITE)
		return false
	if _held(unit) and LandingBook.entry_of(unit, LandingBook.ELITE).is_empty():
		return false
	if not _fight_room(unit, unit.get_tree()):
		return false
	if not LandingBook.slow():
		if not _on_beat(unit, unit.get_tree(), lead):
			return false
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
			# `unit` joined this frame and stands before the cached head in the tree.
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


# Its turn is among the next ones, or its landing is booked. A booking is kept to a twentieth of a second, a beat of the
# music passes as fast, and whoever misses one holds up all behind it: until its blow such a machine must not wait for the
# crowd's turn. More than the first, as the one behind it has to be ready when its own turn comes.
static func is_next(unit: Node) -> bool:
	return LandingBook.has_booked(unit) or unit.is_in_group(WAITING) and unit in _next_up(unit.get_tree())


static func _next_up(tree: SceneTree) -> Array:
	var frame := Engine.get_physics_frames()
	if _next_frame != frame:
		_next_frame = frame
		var line := tree.get_nodes_in_group(WAITING).map(func(unit: Node) -> Array: return _ticket_for(unit, WAITING))
		line.sort_custom(_before)
		_next = line.slice(0, NEXT_UP).map(func(ticket: Array) -> Node: return ticket[1])
	return _next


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
	return [int(unit.get_meta(group, 0)), unit]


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


# The ball stands where a Warden is about to strike: no machine of his crowd starts anything new, so there is one thing
# to get out of. What is under way goes on. It is said again on every tick that it holds, and ends with the last.
static func yield_to_warden() -> void:
	_warden_until = LandingBook.now() + 2


# A fight is over: no attack starts, not of those who never ask for a turn either, and none lands. Everybody keeps moving.
# It ends by itself, or with the stage.
static func make_peace(seconds: float) -> void:
	_peace_until = maxf(_peace_until, LandingBook.now() + LandingBook.ticks(seconds))


static func end_peace() -> void:
	_peace_until = -INF


static func at_peace() -> bool:
	return LandingBook.now() < _peace_until


static func _held(unit: Node) -> bool:
	return at_peace() or _yields(unit) or LandingBook.now() < _hold_until and not _off(unit)


static func _yields(unit: Node) -> bool:
	return LandingBook.now() < _warden_until and not _off(unit)


static func clock_out(unit: Node, seconds: float) -> void:
	var until := Engine.get_physics_frames() + ceili(seconds * Engine.physics_ticks_per_second)
	unit.set_meta(CLOCKED_OUT_META, maxi(until, int(unit.get_meta(CLOCKED_OUT_META, 0))))


# Also out: one that the player has neither seen nor heard yet (enemy.gd, _step_arrival), however rarely it is stepped.
static func clocked_out(unit: Node) -> bool:
	return String(unit.get_meta(ARRIVAL_META, "")) == "entering" or Engine.get_physics_frames() < int(unit.get_meta(CLOCKED_OUT_META, 0))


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


# Who asked first goes first. Of two that asked on one tick, the first in the tree.
static func _before(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and b[1].is_greater_than(a[1]))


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
