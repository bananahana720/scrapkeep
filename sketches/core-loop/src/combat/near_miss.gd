extends Node

const Threat := preload("res://src/combat/threat_grammar.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")

var events
var ball: Callable
var grace := float(EventKinds.juice("near_miss").get("grace_ms", 250)) / 1000.0
var fired := 0

var _watch := {}
var _active_ids: Array[int] = []
var _last_group_count := -1
var _clock := 0.0
var _last_hit := -INF
var _hit_pending := false
var _standing := -1.0
var _escape := {}


func setup(events_ref, ball_ref: Callable) -> void:
	name = "NearMiss"
	events = events_ref
	ball = ball_ref
	events.player_hit.connect(func(_amount: float, _source: String): _hit_pending = true)


func _physics_process(delta: float) -> void:
	step(delta)


func standing_in() -> float:
	return _standing


func escape() -> Dictionary:
	return _escape


static func source_of(d: Dictionary) -> Vector3:
	return d.get("launch", d.get("centre", Vector3.ZERO))


static func way_out(d: Dictionary, at: Vector3) -> Vector3:
	return way_out_reach(d, at)["dir"]


static func way_out_reach(d: Dictionary, at: Vector3) -> Dictionary:
	var centre: Vector3 = d.get("centre", at)
	var flat := Vector3(at.x - centre.x, 0.0, at.z - centre.z)
	var best := INF
	var way := Vector3.ZERO
	match String(d.get("form", "")):
		"radial":
			var r := flat.length()
			var out := flat / r if r > 0.01 else Vector3(cos(float(d.get("a0", 0.0))), 0.0, sin(float(d.get("a0", 0.0))))
			best = float(d.get("r_out", 0.0)) - r
			way = out
			var r_in := float(d.get("r_in", 0.0))
			if r_in > 0.0 and r - r_in < best:
				best = r - r_in
				way = -out
			var a0 := float(d.get("a0", 0.0))
			var a1 := float(d.get("a1", TAU))
			if a1 - a0 < TAU - 0.01 and r > 0.01:
				var angle := atan2(flat.z, flat.x)
				for edge in [a0, a1]:
					var off := wrapf(angle - edge, -PI, PI)
					if absf(off) >= PI * 0.5:
						continue
					var across := r * absf(sin(off))
					if across < best:
						best = across
						var normal := Vector3(-sin(edge), 0.0, cos(edge))
						way = normal if off < 0.0 else -normal
		"lane":
			var dir: Vector3 = d.get("dir", Vector3.FORWARD)
			dir = Vector3(dir.x, 0.0, dir.z).normalized()
			var along := flat.dot(dir)
			var lateral := flat - dir * along
			var side := lateral.normalized() if lateral.length() > 0.01 else Vector3(-dir.z, 0.0, dir.x)
			best = float(d.get("half_width", 0.0)) - lateral.length()
			way = side
			if float(d.get("length", 0.0)) - along < best:
				best = float(d.get("length", 0.0)) - along
				way = dir
			if along + float(d.get("back", 0.0)) < best:
				best = along + float(d.get("back", 0.0))
				way = -dir
	if way.length_squared() <= 0.0:
		return {"dir": Vector3.ZERO, "metres": 0.0}
	return {"dir": way.normalized(), "metres": maxf(best, 0.0)}


static func _watch_reach_sq(d: Dictionary, is_wave: bool) -> float:
	if is_wave:
		return 2500.0
	var form := String(d.get("form", ""))
	if form == "radial":
		var r := float(d.get("r_out", 0.0)) + 4.0
		return r * r if r > 4.0 else 2500.0
	if form == "lane":
		var span := maxf(float(d.get("length", 0.0)), float(d.get("back", 0.0))) + float(d.get("half_width", 0.0)) + 4.0
		return span * span if span > 4.0 else 2500.0
	return 2500.0


var _horde_accum := 0.0


func step(delta: float) -> void:
	_clock += delta
	if _hit_pending:
		_hit_pending = false
		_last_hit = _clock
	if not is_inside_tree() or not ball.is_valid():
		_standing = -1.0
		_escape = {}
		return
	var root_node = get_tree().root
	if root_node != null and bool(root_node.get_meta("horde_active", false)):
		_horde_accum += delta
		if (Engine.get_physics_frames() & 1) != 0:
			return
		delta = _horde_accum
		_horde_accum = 0.0
	else:
		_horde_accum = 0.0
	_standing = -1.0
	_escape = {}
	var at: Vector3 = ball.call()
	var group_count := get_tree().get_node_count_in_group(Threat.GROUP)
	if group_count != _last_group_count or (Engine.get_physics_frames() % 24) == 0:
		_last_group_count = group_count
		for node in get_tree().get_nodes_in_group(Threat.GROUP):
			var id := node.get_instance_id()
			if not _watch.has(id) and node.has_method("contains") and node.has_method("descriptor"):
				var wd: Dictionary = node.descriptor()
				var is_w := _front_wave(node, wd)
				var offset := Vector3.ZERO
				if node is Node3D:
					var c = wd.get("centre", null)
					if c is Vector3:
						offset = (c as Vector3) - (node as Node3D).global_position
				_watch[id] = {"node": node, "entered": false, "resolved": -1.0, "done": false, "has_run_body": node.has_method("run_body"), "is_wave": is_w, "max_r2": _watch_reach_sq(wd, is_w), "offset": offset}
				_active_ids.append(id)
				node.tree_exiting.connect(_on_exiting.bind(id), CONNECT_ONE_SHOT)
	var write := 0
	for idx in _active_ids.size():
		var id: int = _active_ids[idx]
		var w = _watch.get(id)
		if w == null:
			continue
		var node: Node = w["node"]
		if not is_instance_valid(node):
			_watch.erase(id)
			continue
		var w_done: bool = w["done"]
		var w_run_body: bool = w["has_run_body"]
		if w_done and not w_run_body:
			continue
		_active_ids[write] = id
		write += 1
		if node is Node3D and ((node as Node3D).global_position + (w["offset"] as Vector3)).distance_squared_to(at) > float(w.get("max_r2", 2500.0)) and not w["entered"]:
			continue
		var inside: bool = node.contains(at)
		var is_wave: bool = w["is_wave"]
		if not w_done and not w["entered"] and not inside and not is_wave:
			continue
		var d := {}
		if not w_done:
			if w["resolved"] < 0.0:
				d = node.descriptor()
				if _landed(node, at, d):
					_resolve(id, inside, at)
				elif inside or _ahead_of_front(node, at, d):
					if not w["entered"]:
						w["entered_at"] = _clock
					w["entered"] = true
					if not bool(d.get("air", false)):
						var ran := _run_of(node, at, d)
						if ran >= _standing:
							_standing = ran
							_escape = way_out_reach(d, at)
							_escape["run"] = ran
							_escape["source"] = source_of(d)
			elif _last_hit >= w["resolved"]:
				w["done"] = true
			elif not inside:
				_fire(id, at)
			elif _clock - w["resolved"] > grace:
				w["done"] = true
		if inside and w_run_body:
			if d.is_empty():
				d = node.descriptor()
			if d.has("body_m") and bool(d.get("live", false)) and not _body_arrived(at, d):
				_standing = maxf(_standing, 1.0)
				_escape = way_out_reach(d, at)
				_escape["run"] = 1.0
				_escape["source"] = source_of(d)
	if write < _active_ids.size():
		_active_ids.resize(write)


func _hold_body_runs(at: Vector3) -> void:
	for id in _watch.keys():
		var node: Node = _watch[id]["node"]
		if not is_instance_valid(node) or not node.has_method("run_body"):
			continue
		var d: Dictionary = node.descriptor()
		if not (d.has("body_m") and bool(d.get("live", false))) or not node.contains(at):
			continue
		if _body_arrived(at, d):
			continue
		_standing = maxf(_standing, 1.0)
		_escape = way_out_reach(d, at)
		_escape["run"] = 1.0
		_escape["source"] = source_of(d)


static func _body_arrived(at: Vector3, d: Dictionary) -> bool:
	var along := _lane_along(at, d)
	var body := float(d["body_m"])
	if along <= body:
		return true
	var dir: Vector3 = d.get("dir", Vector3.FORWARD)
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var c: Vector3 = d["centre"]
	var from_body := Vector3(at.x - c.x, 0.0, at.z - c.z) - flat * body
	return from_body.length() <= float(d["body_reach"])


static func _landed(node: Node, at: Vector3, d := {}) -> bool:
	if d.is_empty():
		d = node.descriptor()
	if _front_wave(node, d):
		return node.is_spent() or node.front_radius() - Threat.WAVE_EDGE > _flat_from(node, at, d)
	if d.has("front_m") and bool(d.get("live", false)):
		return float(d["front_m"]) >= _lane_along(at, d)
	return bool(d.get("live", false)) or float(d.get("progress", 0.0)) >= 1.0


static func _lane_along(at: Vector3, d: Dictionary) -> float:
	var dir: Vector3 = d.get("dir", Vector3.FORWARD)
	var c: Vector3 = d["centre"]
	return Vector3(at.x - c.x, 0.0, at.z - c.z).dot(Vector3(dir.x, 0.0, dir.z).normalized())


static func _front_wave(node: Node, d := {}) -> bool:
	if not (node.has_method("front_radius") and node.has_method("is_spent")):
		return false
	return int((d if not d.is_empty() else node.descriptor()).get("type", -1)) == Threat.Type.WAVE


static func _run_of(node: Node, at: Vector3, d: Dictionary) -> float:
	var progress := clampf(float(d.get("progress", 0.0)), 0.0, 1.0)
	if not _front_wave(node, d):
		return progress
	var front: float = node.front_radius()
	if front < 0.0:
		return 0.5 * progress
	return 0.5 + 0.5 * clampf(front / maxf(_flat_from(node, at, d), 0.01), 0.0, 1.0)


static func _flat_from(node: Node, at: Vector3, d := {}) -> float:
	var centre: Vector3 = (d if not d.is_empty() else node.descriptor())["centre"]
	return Vector2(at.x - centre.x, at.z - centre.z).length()


static func _runs_front(node: Node) -> bool:
	return _front_wave(node) or node.descriptor().has("front_m")


static func _ahead_of_front(node: Node, at: Vector3, d := {}) -> bool:
	if d.is_empty():
		d = node.descriptor()
	if not _front_wave(node, d):
		return false
	var flat := _flat_from(node, at, d)
	if flat > float(d.get("r_out", 0.0)) or node.front_radius() - Threat.WAVE_EDGE > flat:
		return false
	var terrain = node.get("terrain")
	var ground: float = node.ground_under(terrain, at) if terrain != null else float(d["centre"].y)
	var above := at.y - ground
	return above <= float(d.get("reach", 0.0)) and above >= -2.0


func _resolve(id: int, inside: bool, at: Vector3) -> void:
	var w: Dictionary = _watch[id]
	if not w["entered"]:
		w["done"] = true
		return
	if _runs_front(w["node"]) and _last_hit >= float(w.get("entered_at", INF)):
		w["done"] = true
		return
	w["resolved"] = _clock
	if not inside:
		_fire(id, at)


func _on_exiting(id: int) -> void:
	if not _watch.has(id):
		return
	var w: Dictionary = _watch[id]
	var node: Node = w["node"]
	if not w["done"] and w["resolved"] < 0.0 and w["entered"] and is_instance_valid(node) and ball.is_valid() \
			and _landed(node, ball.call()):
		var at: Vector3 = ball.call()
		_resolve(id, node.contains(at), at)
	_watch.erase(id)


func _fire(id: int, at: Vector3) -> void:
	var node: Node = _watch[id]["node"]
	var kind: String = node.threat_kind() if is_instance_valid(node) and node.has_method("threat_kind") else "threat_instant"
	_watch[id]["done"] = true
	fired += 1
	events.near_miss.emit(kind, at)
