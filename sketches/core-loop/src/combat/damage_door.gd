extends RefCounted

const EnemyBase := preload("res://src/combat/enemy.gd")
const ORDER := ["armour", "caps", "crit", "announce", "plates", "health", "execute", "events"]
const EVENTS := ["hit", "deflect", "kill"]
const HOOK_CAP := 4
const _EMPTY_TRACE: Array = []

var trace_on := false
var traces: Array = []

var stages: Array[Callable] = []
var _hooks := {}
var _depth := 0


func _init(methods: Dictionary) -> void:
	for stage in ORDER:
		stages.append(methods[stage])
	stages.make_read_only()
	for event in EVENTS:
		_hooks[event] = {}


func in_pass() -> bool:
	return _depth > 0


# Keep the current event stable if one of its callbacks changes the next subscription.
func hook(event: String, name: String, fn: Callable) -> bool:
	if not _hooks.has(event) or not fn.is_valid():
		return false
	var rows: Dictionary = _hooks[event]
	if rows.size() >= HOOK_CAP or rows.has(name):
		return false
	_hooks[event] = rows.merged({name: fn})
	return true


func unhook(event: String, name: String) -> bool:
	if not _hooks.has(event) or not _hooks[event].has(name):
		return false
	var next: Dictionary = _hooks[event].duplicate()
	next.erase(name)
	_hooks[event] = next
	return true


func hooks(event: String) -> Array:
	return _hooks.get(event, {}).keys()


func pass_hit(hit: Dictionary) -> Dictionary:
	_depth += 1
	var recording := trace_on
	var trace: Array = [] if recording else _EMPTY_TRACE
	for fn: Callable in stages:
		if recording:
			trace.append(String(fn.get_method()).trim_prefix("_door_"))
		fn.call(hit)
	for event in EVENTS:
		var rows: Dictionary = _hooks[event]
		if rows.is_empty() or not _raised(hit, event):
			continue
		for name in rows:
			if recording:
				trace.append("hook:%s:%s" % [event, name])
			(rows[name] as Callable).call(hit)
	if recording:
		traces.append(trace)
	_depth -= 1
	return hit


func _raised(hit: Dictionary, event: String) -> bool:
	match event:
		"deflect":
			var res = hit.get("result")
			return not (res is Dictionary and bool((res as Dictionary).get("full", true)))
		"kill":
			return bool(hit.get("killed", false))
	return true


static func health(enemy: Node3D, amount: float, hp_before: float) -> float:
	var removed: float = enemy.take_damage(amount)
	if is_instance_valid(enemy):
		removed = maxf(removed, hp_before - maxf(0.0, hp_of(enemy)))
	return removed


static func hp_of(enemy) -> float:
	if not is_instance_valid(enemy):
		return 0.0
	var eb := enemy as EnemyBase
	if eb != null:
		return eb.hp
	var v = enemy.get("hp")
	return float(v) if v != null else 0.0


static func dead(enemy) -> bool:
	if not is_instance_valid(enemy):
		return true
	var eb := enemy as EnemyBase
	if eb != null:
		return eb.is_dead()
	return enemy.has_method("is_dead") and enemy.is_dead()


# Whether a blow can land on this body. A stake, a hanging load or a mast holds a line and nothing more.
static func takes_blows(body: Variant) -> bool:
	if dead(body):
		return false
	var node: Node = body
	return node.has_method("knock")
