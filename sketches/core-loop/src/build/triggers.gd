extends RefCounted


enum Kind { ON_HIT, ON_KILL, ON_SMASH, ON_REBOUND, ON_VAULT, ON_CHARGE_RELEASE, ON_CLOAK_BREAK, ON_LAND,
	ON_SPEED_TIER_UP, ON_PICKUP, ON_DAMAGE_TAKEN, TIMED, ON_ELEMENT_REACT, ON_FUSION, ON_GRAPPLE_RELEASE }

const NAMES := ["on_hit", "on_kill", "on_smash", "on_rebound", "on_vault", "on_charge_release", "on_cloak_break",
	"on_land", "on_speed_tier_up", "on_pickup", "on_damage_taken", "timed",
	"on_element_react", "on_fusion", "on_grapple_release"]
const PASSIVE := ""
const CHAIN_TYPES := ["domino", "element_react", "fusion_chain"]
const MAX_CHAIN_DEPTH := 3
const MAX_EVENTS_PER_PASS := 16
const PROC_DECAY_BASE := 0.5

const DISCRETE_PROC := 1.0
const STRIKE_PROC := {
	"stomp": 1.0, "ram": 1.0, "slam": 1.0, "shell": 1.0, "ring": 1.0, "line": 1.0,
	"arc": 0.6, "turret": 0.5, "pin": 0.5, "runner": 0.4, "synergy": 0.5, "fusion": 0.5,
}
const UNKNOWN_STRIKE_PROC := 0.5
const SPREAD := 0.6180339887


static func name_of(kind: int) -> String:
	return NAMES[kind] if kind >= 0 and kind < NAMES.size() else ""


static func kind_of(trigger_name: String) -> int:
	return NAMES.find(trigger_name)


static func is_trigger(trigger_name: String) -> bool:
	return trigger_name == PASSIVE or NAMES.has(trigger_name)


static func icon(trigger_name: String) -> String:
	return "trg_" + trigger_name if NAMES.has(trigger_name) else ""


static func strike_proc(strike_kind: String) -> float:
	return STRIKE_PROC.get(strike_kind, UNKNOWN_STRIKE_PROC)


static func proc_decay(depth: int) -> float:
	if depth <= 0:
		return 1.0
	if depth <= 8:
		return 1.0 / float(1 << depth)
	return pow(PROC_DECAY_BASE, float(depth))


static func chain_bit(proc_type: String) -> int:
	var i := CHAIN_TYPES.find(proc_type)
	return (1 << i) if i >= 0 else 0


static func chain_allows(mask: int, bit: int) -> bool:
	return bit != 0 and (mask & bit) == 0


static func chain_add(mask: int, bit: int) -> int:
	return mask | bit


static func roll(draw: float, commitment_index: int, item_index: int) -> float:
	return fposmod(draw + SPREAD * float(1 + item_index + 7 * commitment_index), 1.0)


class Commitment:
	extends RefCounted

	var kind := 0
	var source := ""
	var raw_proc := 1.0
	var base_proc := 1.0
	var at := Vector3.ZERO
	var enemy: Node3D = null
	var amount := 0.0
	var index := 0
	var depth := 0
	var part_id := ""
	var context: Dictionary = {}

	func _init(kind_value: int = 0, source_value: String = "", proc: float = 1.0, where: Vector3 = Vector3.ZERO,
			target: Node3D = null, size: float = 0.0, chain_depth: int = 0, origin_part: String = "",
			extra_context: Dictionary = {}) -> void:
		assert(kind_value >= 0 and kind_value < NAMES.size(), "unknown trigger kind: %d" % kind_value)
		kind = kind_value
		source = source_value
		raw_proc = proc
		depth = maxi(0, chain_depth)
		base_proc = proc * ((1.0 / float(1 << depth)) if depth <= 8 else pow(PROC_DECAY_BASE, float(depth)))
		at = where
		enemy = target
		amount = size
		part_id = origin_part
		context = extra_context


class Bus:
	extends RefCounted

	var max_chain_depth := MAX_CHAIN_DEPTH
	var max_events_per_pass := MAX_EVENTS_PER_PASS
	var pending: Array[Commitment] = []
	var queue: Array[Commitment] = []
	var part_guards := {}
	var _guard_pool := {}
	var in_pass := false
	var passes := 0
	var fired := {}
	var refused := 0
	var depth_capped := 0
	var budget_capped := 0
	var duplicate_refused := 0
	var max_same_kind := 0
	var max_depth_seen := 0
	var last_pass_events := 0
	var _pass_counts := {}
	var _count := 0
	var _active_depth := 0
	var _pass_events := 0

	func active_depth() -> int:
		return _active_depth

	func can_fire(part: String, kind: int) -> bool:
		if part == "" or not in_pass:
			return true
		var kind_guards = part_guards.get(kind)
		return kind_guards == null or not (kind_guards as Dictionary).has(part)

	func mark_fired(part: String, kind: int) -> void:
		if part != "" and in_pass:
			var kind_guards = part_guards.get(kind)
			if kind_guards == null:
				var pooled_d: Dictionary = _guard_pool.get(kind, {})
				pooled_d[part] = true
				part_guards[kind] = pooled_d
				_guard_pool[kind] = pooled_d
			else:
				(kind_guards as Dictionary)[part] = true

	func try_guard(part: String, kind: int) -> bool:
		if not can_fire(part, kind):
			refused += 1
			duplicate_refused += 1
			return false
		mark_fired(part, kind)
		return true

	static func _decay(d: int) -> float:
		if d <= 0:
			return 1.0
		if d <= 8:
			return 1.0 / float(1 << d)
		return pow(PROC_DECAY_BASE, float(d))

	func post(c: Commitment) -> bool:
		if not in_pass:
			c.base_proc = c.raw_proc * _decay(c.depth)
			pending.append(c)
			return true
		var next_depth := c.depth if c.depth > _active_depth else _active_depth + 1
		if next_depth > max_chain_depth:
			refused += 1
			depth_capped += 1
			return false
		if _pass_events >= max_events_per_pass:
			refused += 1
			budget_capped += 1
			return false
		if c.part_id != "":
			var kind_guards = part_guards.get(c.kind)
			if kind_guards != null and (kind_guards as Dictionary).has(c.part_id):
				refused += 1
				duplicate_refused += 1
				return false
		c.depth = next_depth
		c.base_proc = c.raw_proc * _decay(next_depth)
		c.index = _count
		_count += 1
		_pass_events += 1
		queue.append(c)
		return true

	func run_one(root: Commitment, resolver: Callable, rng: RandomNumberGenerator) -> void:
		if root == null:
			return
		_pass(root, resolver, rng.randf())


	func run(resolver: Callable, rng: RandomNumberGenerator, max_roots := 0, max_total_events := 0) -> void:
		if pending.is_empty():
			return
		var roots: Array
		if max_roots > 0 and pending.size() > max_roots:
			roots = pending.slice(0, max_roots)
			pending = pending.slice(max_roots)
		else:
			roots = pending
			pending = []
		var total_events := 0
		for i in roots.size():
			_pass(roots[i], resolver, rng.randf())
			total_events += last_pass_events
			if max_total_events > 0 and total_events >= max_total_events and i + 1 < roots.size():
				var rem: Array[Commitment] = []
				for j in range(i + 1, roots.size()):
					rem.append(roots[j])
				if not pending.is_empty():
					rem.append_array(pending)
				pending = rem
				break

	func _pass(root: Commitment, resolver: Callable, draw: float) -> void:
		in_pass = true
		passes += 1
		part_guards.clear()
		_pass_counts.clear()
		_count = 1
		_pass_events = 1
		_active_depth = root.depth
		root.index = 0
		root.base_proc = root.raw_proc * _decay(root.depth)
		max_depth_seen = maxi(max_depth_seen, root.depth)
		queue.clear()
		queue.append(root)
		var q_head := 0
		while q_head < queue.size():
			var c: Commitment = queue[q_head]
			q_head += 1
			_active_depth = c.depth
			max_depth_seen = maxi(max_depth_seen, c.depth)
			if c.part_id != "":
				var kind_guards = part_guards.get(c.kind)
				if kind_guards != null and (kind_guards as Dictionary).has(c.part_id):
					refused += 1
					duplicate_refused += 1
					continue
				if kind_guards == null:
					var pooled_d: Dictionary = _guard_pool.get(c.kind, {})
					pooled_d[c.part_id] = true
					part_guards[c.kind] = pooled_d
					_guard_pool[c.kind] = pooled_d
				else:
					(kind_guards as Dictionary)[c.part_id] = true
			var n: int = _pass_counts.get(c.kind, 0) + 1
			_pass_counts[c.kind] = n
			max_same_kind = maxi(max_same_kind, n)
			fired[c.kind] = fired.get(c.kind, 0) + 1
			resolver.call(c, draw)
		queue.clear()
		last_pass_events = _pass_events
		for k in part_guards:
			(part_guards[k] as Dictionary).clear()
		part_guards.clear()
		_active_depth = 0
		in_pass = false

	func leaked() -> bool:
		return not in_pass and not part_guards.is_empty()

	func clear() -> void:
		pending.clear()
		queue.clear()
		part_guards = {}
		_pass_counts = {}
		_count = 0
		_active_depth = 0
		_pass_events = 0
		in_pass = false

	func reset_stats() -> void:
		clear()
		passes = 0
		fired = {}
		refused = 0
		depth_capped = 0
		budget_capped = 0
		duplicate_refused = 0
		max_same_kind = 0
		max_depth_seen = 0
		last_pass_events = 0
