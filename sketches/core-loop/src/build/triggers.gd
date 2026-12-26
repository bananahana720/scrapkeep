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
		set_depth(chain_depth)
		at = where
		enemy = target
		amount = size
		part_id = origin_part
		context = extra_context

	static func proc_decay(steps: int) -> float:
		return pow(PROC_DECAY_BASE, maxi(steps, 0))

	func set_depth(value: int) -> void:
		depth = maxi(0, value)
		base_proc = raw_proc * proc_decay(depth)


class Bus:
	extends RefCounted

	var max_chain_depth := MAX_CHAIN_DEPTH
	var max_events_per_pass := MAX_EVENTS_PER_PASS
	# Those before `_next` have had their turn. They are thrown out seldom and many at once: to copy the list for every
	# few that leave it costs a crowded fight more than all its machines.
	const THROW_OUT := 1024
	var pending: Array[Commitment] = []
	var _next := 0
	var in_pass := false
	var passes := 0
	var fired := {}
	var refused := 0
	var depth_capped := 0
	var budget_capped := 0
	var duplicate_refused := 0
	var max_depth_seen := 0
	var max_events_seen := 0
	var last_pass_events := 0
	var _queue: Array[Commitment] = []
	var _kinds_by_part: Dictionary[String, int] = {}
	var _active_depth := 0
	var _pass_events := 0
	var _cancelled := false

	func _available(part: String, kind: int) -> bool:
		return (int(_kinds_by_part.get(part, 0)) & (1 << kind)) == 0

	func claim(part: String, kind: int) -> bool:
		if _cancelled:
			return false
		if part == "" or not in_pass:
			return true
		var bit := 1 << kind
		var kinds: int = _kinds_by_part.get(part, 0)
		if kinds & bit:
			return false
		_kinds_by_part[part] = kinds | bit
		return true

	func _refuse_duplicate() -> bool:
		refused += 1
		duplicate_refused += 1
		return false

	func _reserve(c: Commitment) -> bool:
		if _cancelled or c == null:
			return false
		var next_depth := maxi(c.depth, _active_depth + 1)
		if next_depth > max_chain_depth:
			refused += 1
			depth_capped += 1
			return false
		if _pass_events >= max_events_per_pass:
			refused += 1
			budget_capped += 1
			return false
		if c.part_id != "" and not _available(c.part_id, c.kind):
			return _refuse_duplicate()
		c.set_depth(next_depth)
		c.index = _pass_events
		_pass_events += 1
		return true

	func post(c: Commitment) -> bool:
		if c == null:
			return false
		if not in_pass:
			pending.append(c)
			return true
		if not _reserve(c):
			return false
		_queue.append(c)
		return true

	func _accept(c: Commitment) -> bool:
		if _cancelled:
			return false
		if not claim(c.part_id, c.kind):
			return _refuse_duplicate()
		_active_depth = c.depth
		max_depth_seen = maxi(max_depth_seen, c.depth)
		fired[c.kind] = fired.get(c.kind, 0) + 1
		return true

	func run_inline(c: Commitment, body: Callable) -> bool:
		var parent_depth := _active_depth
		if not in_pass or not _reserve(c) or not _accept(c):
			return false
		body.call(c.base_proc)
		_active_depth = 0 if _cancelled else parent_depth
		return true

	func run_one(root: Commitment, resolver: Callable, rng: RandomNumberGenerator) -> void:
		if root == null or in_pass:
			return
		if root.depth > max_chain_depth:
			refused += 1
			depth_capped += 1
			last_pass_events = 0
			return
		var draw := rng.randf()
		in_pass = true
		passes += 1
		_pass_events = 1
		root.index = 0
		_queue.append(root)
		var head := 0
		while head < _queue.size():
			var c := _queue[head]
			head += 1
			if _accept(c):
				resolver.call(c, draw)
		last_pass_events = _pass_events
		max_events_seen = maxi(max_events_seen, _pass_events)
		_clear_pass()

	func run(resolver: Callable, rng: RandomNumberGenerator, max_roots := 0) -> void:
		if in_pass:
			return
		var n := mini(max_roots, waiting()) if max_roots > 0 else waiting()
		for i in n:
			if _next >= pending.size():
				break
			_next += 1
			run_one(pending[_next - 1], resolver, rng)
		if _next >= pending.size():
			pending.clear()
			_next = 0
		elif _next >= THROW_OUT and _next * 2 >= pending.size():
			pending = pending.slice(_next)
			_next = 0

	func waiting() -> int:
		return pending.size() - _next

	func leaked() -> bool:
		return not in_pass and (not _kinds_by_part.is_empty() or not _queue.is_empty()
				or _cancelled or _pass_events != 0 or _active_depth != 0)

	func is_cancelled() -> bool:
		return _cancelled

	func _clear_pass(cancelling := false) -> void:
		_queue.clear()
		_kinds_by_part.clear()
		_active_depth = 0
		_pass_events = 0
		in_pass = cancelling
		_cancelled = cancelling

	func clear() -> void:
		pending.clear()
		_next = 0
		# A callback that clears the pass must unwind before a new root can start.
		_clear_pass(in_pass)

	func reset_stats() -> void:
		clear()
		passes = 0
		fired.clear()
		refused = 0
		depth_capped = 0
		budget_capped = 0
		duplicate_refused = 0
		max_events_seen = 0
		max_depth_seen = 0
		last_pass_events = 0
