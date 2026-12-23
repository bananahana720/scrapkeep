extends Node

const Threat := preload("res://src/combat/threat_grammar.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WayOut := preload("res://src/combat/way_out.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# How fast a body is taken to come down its lane until its run has been seen.
const BODY_MPS := 24.0
# The least speed a ball is taken to leave at, so it is never thought to come out too late.
const LEAVES_MPS := 12.0


class Watch:
	var node: Node
	var entered_at := INF
	var resolved := -1.0
	var done := false
	var has_run_body := false
	var is_wave := false
	var way := WayOut.new()
	var front := INF
	var pace := BODY_MPS


var events
var ball: Callable
# The ball's velocity, and floor_at_end of way_out.gd for it. Without them the ball counts as still
# and the ground as open.
var velocity: Callable
var floor_to: Callable
var cruise: Callable
var grace := float(EventKinds.juice("near_miss").get("grace_ms", 250)) / 1000.0
var fired := 0

var _watch: Dictionary[Node, Watch] = {}
var _clock := 0.0
var _last_hit := -INF
var _hit_pending := false
var _standing := -1.0
var _escape := {}


func setup(events_ref, ball_ref: Callable, velocity_ref := Callable(), floor_ref := Callable(),
		cruise_ref := Callable()) -> void:
	name = "NearMiss"
	events = events_ref
	ball = ball_ref
	velocity = velocity_ref
	floor_to = floor_ref
	cruise = cruise_ref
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
	return WayOut.nearest(d, at)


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
	var lead: Watch = null
	var lead_d := {}
	# One warning can replace another between ticks without changing the count.
	for node in get_tree().get_nodes_in_group(Threat.GROUP):
		if not is_instance_valid(node):
			continue
		var w: Watch = _watch.get(node)
		if w == null:
			if not node.has_method("contains") or not node.has_method("descriptor"):
				continue
			w = Watch.new()
			w.node = node
			var descriptor: Dictionary = node.descriptor()
			w.is_wave = _front_wave(node, descriptor)
			w.has_run_body = descriptor.get("form") == "lane" and node.has_method("run_body")
			_watch[node] = w
			node.tree_exiting.connect(_on_exiting.bind(w), CONNECT_ONE_SHOT)
		if w.done and not w.has_run_body:
			continue
		var inside: bool = node.contains(at)
		if w.entered_at == INF and not inside and not w.is_wave:
			continue
		var d := {}
		if not w.done:
			if w.resolved < 0.0:
				d = node.descriptor()
				if _landed(node, at, d):
					_resolve(w, inside, at)
				elif inside or _ahead_of_front(node, at, d):
					if w.entered_at == INF:
						w.entered_at = _clock
					if not bool(d.get("air", false)):
						var ran := _run_of(node, at, d)
						if ran >= _standing:
							_standing = ran
							lead = w
							lead_d = d
			elif _last_hit >= w.resolved:
				w.done = true
			elif not inside:
				_fire(w, at)
			elif _clock - w.resolved > grace:
				w.done = true
		if inside and w.has_run_body:
			if d.is_empty():
				d = node.descriptor()
			if d.has("body_m") and bool(d.get("live", false)) and not _body_arrived(at, d):
				_standing = maxf(_standing, 1.0)
				lead = w
				lead_d = d
		if w.has_run_body or d.has("front_m"):
			_time_front(w, d if not d.is_empty() else node.descriptor(), delta)
	if lead != null:
		_escape = _advise(lead, lead_d, at)
		_escape["run"] = _standing
		_escape["source"] = source_of(lead_d)


func _advise(w: Watch, d: Dictionary, at: Vector3) -> Dictionary:
	var rolling: Vector3 = velocity.call() if velocity.is_valid() else Vector3.ZERO
	var left := _seconds_left(w, at, d)
	return w.way.pick(d, at, rolling, left, _clock, _is_open.bind(w.node, at, maxf(rolling.length(), LEAVES_MPS), left),
		float(cruise.call()) if cruise.is_valid() else INF).duplicate()


# The way ends on ground the ball can roll to, outside every warning that is still there when it comes.
func _is_open(spot: Vector3, own: Node, at: Vector3, pace: float, left: float) -> bool:
	var arrives := minf(Vector2(spot.x - at.x, spot.z - at.z).length() / pace, left)
	if floor_to.is_valid():
		var floor_y: float = floor_to.call(at, spot)
		if floor_y == INF:
			return false
		spot.y = floor_y + Tuning.RADIUS
	for node in get_tree().get_nodes_in_group(Threat.GROUP):
		if node != own and is_instance_valid(node) and node.has_method("contains") and node.has_method("descriptor") and _threatens(node, spot, arrives):
			return false
	return true


static func _threatens(node: Node, spot: Vector3, arrives: float) -> bool:
	if node.has_method("seconds_until_over") and node.seconds_until_over() < arrives:
		return false
	if not node.contains(spot):
		return node.get("type") == Threat.Type.WAVE and _ahead_of_front(node, spot)
	var d: Dictionary = node.descriptor()
	if bool(d.get("air", false)):
		return false
	if not bool(d.get("live", false)):
		return true
	var along := _lane_along(spot, d)
	return along > float(d.get("front_m", -INF)) and along > float(d.get("body_m", -INF)) - float(d.get("body_reach", 0.0))


static func _front_of(d: Dictionary) -> float:
	return float(d.get("front_m", d.get("body_m", INF)))


static func _time_front(w: Watch, d: Dictionary, delta: float) -> void:
	var front := _front_of(d)
	if bool(d.get("live", false)) and w.front < front and delta > 0.0:
		w.pace = (front - w.front) / delta
	w.front = front


# Until the blow reaches the ball: the rest of the warning, then the way its front has to come.
static func _seconds_left(w: Watch, at: Vector3, d: Dictionary) -> float:
	var node := w.node
	var left := 0.0
	if node.has_method("seconds_until_live"):
		left = node.seconds_until_live()
	elif node.has_method("remaining_warn"):
		left = node.remaining_warn()
	if w.is_wave:
		return left + maxf(_flat_from(node, at, d) - maxf(node.front_radius(), 0.0), 0.0) / maxf(float(node.speed), 0.1)
	if _front_of(d) < INF:
		return left + maxf(_lane_along(at, d) - _front_of(d), 0.0) / w.pace
	return left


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


func _resolve(w: Watch, inside: bool, at: Vector3) -> void:
	if w.entered_at == INF:
		w.done = true
		return
	if _runs_front(w.node) and _last_hit >= w.entered_at:
		w.done = true
		return
	w.resolved = _clock
	if not inside:
		_fire(w, at)


func _on_exiting(w: Watch) -> void:
	var node := w.node
	_watch.erase(node)
	if not w.done and w.resolved < 0.0 and w.entered_at < INF and node.is_in_group(Threat.GROUP) and ball.is_valid():
		var at: Vector3 = ball.call()
		if _landed(node, at):
			_resolve(w, node.contains(at), at)


func _fire(w: Watch, at: Vector3) -> void:
	var node := w.node
	var kind: String = node.threat_kind() if is_instance_valid(node) and node.has_method("threat_kind") else "threat_instant"
	w.done = true
	fired += 1
	events.near_miss.emit(kind, at)
