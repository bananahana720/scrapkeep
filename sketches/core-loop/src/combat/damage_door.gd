extends RefCounted

const EnemyBase := preload("res://src/combat/enemy.gd")
const ORDER := ["armour", "caps", "crit", "announce", "plates", "health", "execute", "events"]
const EVENTS := ["hit", "deflect", "kill"]
const HOOK_CAP := 4
const _EMPTY_TRACE: Array = []

var trace_on := false
var traces: Array = []

var _hooks := {"hit": [], "deflect": [], "kill": []}
var _hook_snapshots := {"hit": [], "deflect": [], "kill": []}
var _has_hooks := false
var _depth := 0


func in_pass() -> bool:
	return _depth > 0


func hook(event: String, name: String, fn: Callable) -> bool:
	if not _hooks.has(event) or hooks(event).has(name):
		return false
	if (_hooks[event] as Array).size() >= HOOK_CAP:
		return false
	_hooks[event].append([name, fn])
	_hook_snapshots[event] = (_hooks[event] as Array).duplicate()
	_has_hooks = true
	return true


func unhook(event: String, name: String) -> bool:
	if not _hooks.has(event):
		return false
	var rows: Array = _hooks[event]
	for i in rows.size():
		if rows[i][0] == name:
			rows.remove_at(i)
			_hook_snapshots[event] = rows.duplicate()
			_has_hooks = not (_hooks["hit"] as Array).is_empty() or not (_hooks["deflect"] as Array).is_empty() or not (_hooks["kill"] as Array).is_empty()
			return true
	return false


func hooks(event: String) -> Array:
	var names := []
	for row in _hooks.get(event, []):
		names.append(row[0])
	return names


func pass_hit_ordered(hit: Dictionary, ordered_stages: Array) -> Dictionary:
	_depth += 1
	if not trace_on:
		for fn_raw in ordered_stages:
			(fn_raw as Callable).call(hit)
		if _has_hooks:
			for event in EVENTS:
				var rows: Array = _hook_snapshots[event]
				if rows.is_empty() or not _raised(hit, event):
					continue
				for row in rows:
					(row[1] as Callable).call(hit)
		_depth -= 1
		return hit
	var trace: Array = []
	for i in ORDER.size():
		var fn: Callable = ordered_stages[i] as Callable if i < ordered_stages.size() else Callable()
		if not fn.is_valid():
			push_error("damage door: missing stage %s" % ORDER[i])
			trace.append("missing:%s" % ORDER[i])
			continue
		trace.append(ORDER[i])
		fn.call(hit)
	if _has_hooks:
		for event in EVENTS:
			var rows: Array = _hook_snapshots[event]
			if rows.is_empty() or not _raised(hit, event):
				continue
			for row in rows:
				trace.append("hook:%s:%s" % [event, row[0]])
				(row[1] as Callable).call(hit)
	traces.append(trace)
	_depth -= 1
	return hit


func pass_hit(hit: Dictionary, stages: Dictionary) -> Dictionary:
	_depth += 1
	var trace: Array = [] if trace_on else _EMPTY_TRACE
	for stage in ORDER:
		var fn: Callable = stages.get(stage, Callable())
		if not fn.is_valid():
			push_error("damage door: missing stage %s" % stage)
			if trace_on:
				trace.append("missing:%s" % stage)
			continue
		if trace_on:
			trace.append(stage)
		fn.call(hit)
	if _has_hooks or trace_on:
		for event in EVENTS:
			var rows: Array = _hook_snapshots[event]
			if rows.is_empty() or not _raised(hit, event):
				continue
			for row in rows:
				if trace_on:
					trace.append("hook:%s:%s" % [event, row[0]])
				(row[1] as Callable).call(hit)
	if trace_on:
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
