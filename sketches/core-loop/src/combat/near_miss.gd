extends Node

const Threat := preload("res://src/combat/threat_grammar.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WayOut := preload("res://src/combat/way_out.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")

# How fast a body is taken to come down its lane until its run has been seen.
const BODY_MPS := 24.0
const PUSH_STEP := 2.0
const PUSH_PROBE := Vector2(10.0, 10.0)
# The ground's slope is taken over this far to each side of the ball. Further than AIR_M over it the ball flies.
const SLOPE_M := 0.5
const AIR_M := 1.6
# A ball that is led out of one mark rolls on this long before it answers another.
const LED_S := 0.2
# A machine beside the way comes this much closer while the warning runs.
const SHIFT_M := 1.0


class Watch:
	var node: Node
	var entered_at := INF
	var resolved := -1.0
	var done := false
	var has_run_body := false
	var is_wave := false
	var way := WayOut.new()
	var advised := false
	var front := INF
	var pace := BODY_MPS


var events
var ball: Callable
# Without it the ball counts as still.
var velocity: Callable
# How hard the keys push a ball that rolls so fast along and across a way (ball_rules.gd push_towards).
var push: Callable
# The level way the player steers.
var hand: Callable
# can_roll of way_out.gd for the ball. Without it the ground counts as open.
var rolls: Callable
# How the ground under the ball pulls it, level, in m/s2. Without it the ground counts as level.
var pull: Callable
# How many seconds the ball still flies, and how much of the keys' push it feels until then. Without it it is on the ground.
var flies: Callable
# ground_ahead of way_out.gd for the ball. Without it no drop is known.
var ground_on: Callable
# The ground's height at x, z. Without it the ground counts as level.
var ground: Callable
var grace := float(EventKinds.juice("near_miss").get("grace_ms", 250)) / 1000.0
var fired := 0

var _watch: Dictionary[Node, Watch] = {}
var _clock := 0.0
var _last_hit := -INF
var _hit_pending := false
var _standing := -1.0
var _escape := {}
var _pushed := {}
# The way last shown, and when.
var _led := Vector3.ZERO
var _led_at := -INF
# The way out each mark was allowed for.
var _granted: Dictionary[Node, Vector3] = {}


func setup(events_ref, ball_ref: Callable, velocity_ref := Callable(), push_ref := Callable(),
		rolls_ref := Callable(), hand_ref := Callable(),
		ground_ref := Callable()) -> void:
	name = "NearMiss"
	events = events_ref
	ball = ball_ref
	velocity = velocity_ref
	push = push_ref
	hand = hand_ref
	ground = ground_ref
	rolls = rolls_ref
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
	var lead_at := at
	var foot := Vector3.INF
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
		# Up a wall the ball touches the mark before its middle is over it. That shows the way out, and counts for nothing else.
		var touches := false
		if not inside and not w.is_wave and not w.done and w.resolved < 0.0:
			if foot == Vector3.INF:
				foot = _foot(at)
			touches = foot != at and node.contains(foot)
		if w.entered_at == INF and not inside and not w.is_wave and not touches:
			continue
		var d := {}
		if not w.done:
			if w.resolved < 0.0:
				d = node.descriptor()
				if _landed(node, at, d):
					if w.entered_at < INF or inside or w.is_wave:
						_resolve(w, inside, at)
				elif inside or touches or _ahead_of_front(node, at, d):
					if w.entered_at == INF and not touches:
						w.entered_at = _clock
					if not bool(d.get("air", false)):
						var ran := _run_of(node, at, d)
						if ran >= _standing:
							_standing = ran
							lead = w
							lead_d = d
							lead_at = foot if touches else at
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
				lead_at = at
		if w.has_run_body or d.has("front_m"):
			_time_front(w, d if not d.is_empty() else node.descriptor(), delta)
	if lead != null:
		_escape = _advise(lead, lead_d, lead_at)
		_led = _escape["dir"]
		_led_at = _clock
		_escape["run"] = _standing
		_escape["source"] = source_of(lead_d)
		# What the mark lies on, such as a deck the park's own heights do not know. Null where the mark names none.
		_escape["terrain"] = lead.node.get("terrain")


func _red_at(spot: Vector3, but: Node) -> bool:
	for node: Node in _watch:
		if node != but and not _watch[node].done and _watch[node].resolved < 0.0 and is_instance_valid(node) and node.contains(spot):
			return true
	return false


# Whether a blow into `mark`, `seconds` from now, leaves the ball a way out that ends in no other mark that is due then.
# A rolling ball is shown one way out at a time: while it is in a mark, no other comes down on it. A slow one is struck by
# turns (landing_book.gd), and there the ways have to agree.
func leaves_way(mark: Node, seconds: float) -> bool:
	var d: Dictionary = mark.descriptor()
	if not ball.is_valid() or not is_inside_tree() or bool(d.get("air", false)) or bool(d.get("aerial", false)) or not d.get("form", "") in ["lane", "radial"]:
		return true
	var others := get_tree().get_nodes_in_group(Threat.GROUP).filter(func(node: Node) -> bool:
		return node != mark and is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("contains") and node.has_method("descriptor"))
	var clear := func(from: Vector3, to: Vector3) -> bool:
		return (not rolls.is_valid() or rolls.call(from, to, SHIFT_M)) and not others.any(func(node: Node) -> bool: return node.contains(to))
	var at: Vector3 = ball.call()
	var rolling: Vector3 = velocity.call() if velocity.is_valid() else Vector3.ZERO
	var pushing := _pushes if push.is_valid() else push
	# Whoever follows the arrow of the mark the ball is in is still on that way for so long.
	var led: Vector3 = _escape.get("dir", Vector3.ZERO)
	if led != Vector3.ZERO and not LandingBook.slow():
		return false
	if led != Vector3.ZERO:
		var on := WayOut.pushed(at, rolling, led, minf(LED_S, seconds), pushing, hand.is_valid() and hand.call().length() > 0.1)
		if not rolls.is_valid() or rolls.call(at, on[0]):
			at = on[0]
			rolling = on[1]
			seconds -= LED_S
	var way := WayOut.new()
	_tell(way)
	if way.aloft < 0.0:
		return false
	way.led = led
	var found := way.opens(d, at, rolling, seconds, pushing, clear, LandingBook.open_side() if led == Vector3.ZERO else Vector3.ZERO)
	if found["open"] and found["out"] != Vector3.ZERO:
		_granted[mark] = found["out"]
		LandingBook.promise(found["out"], seconds + WayOut.LATE_S)
	return found["open"]


# What the ball's place does to the way it takes: the slope under it, and how long it still flies.
func _tell(way: WayOut) -> void:
	way.ground_on = ground_on
	way.slope = pull.call() if pull.is_valid() else Vector3.ZERO
	var flight: Vector2 = flies.call() if flies.is_valid() else Vector2(0.0, 1.0)
	way.aloft = flight.x
	way.air = flight.y


# Where the ball touches sloping ground, or `at` itself on level ground and in the air.
func _foot(at: Vector3) -> Vector3:
	if not ground.is_valid():
		return at
	var up := Vector3(float(ground.call(at.x - SLOPE_M, at.z)) - float(ground.call(at.x + SLOPE_M, at.z)), 2.0 * SLOPE_M,
		float(ground.call(at.x, at.z - SLOPE_M)) - float(ground.call(at.x, at.z + SLOPE_M))).normalized()
	var away := (at.y - float(ground.call(at.x, at.z))) * up.y
	if up.y > 0.999 or away <= 0.0 or away > AIR_M:
		return at
	return at - up * away


func _advise(w: Watch, d: Dictionary, at: Vector3) -> Dictionary:
	var rolling: Vector3 = velocity.call() if velocity.is_valid() else Vector3.ZERO
	if push.is_valid() and not w.advised and not _pushed.is_empty():
		# A part fitted since the last warning may have changed the drive.
		var known := _pushes(PUSH_PROBE.x, PUSH_PROBE.y)
		if float(push.call(PUSH_PROBE.x, PUSH_PROBE.y)) != known:
			_pushed.clear()
	_tell(w.way)
	if not w.advised:
		w.way.granted = _granted.get(w.node, Vector3.ZERO)
		w.way.red = func(spot: Vector3) -> bool: return _red_at(spot, w.node)
		if _clock - _led_at <= LED_S:
			w.way.led = _led
		w.way.keep(LandingBook.open_side(), d, at, rolling, _pushes if push.is_valid() else push, rolls)
	w.advised = true
	return w.way.pick(d, at, rolling, _seconds_left(w, at, d), _clock, _pushes if push.is_valid() else push,
		hand.call() if hand.is_valid() else Vector3.ZERO, rolls)


# The ball's rule for its push, asked once for each speed in steps of PUSH_STEP and remembered while its tuning stands.
func _pushes(along: float, across: float) -> float:
	var key := Vector2i(roundi(along / PUSH_STEP), roundi(across / PUSH_STEP))
	if not _pushed.has(key):
		_pushed[key] = float(push.call(key.x * PUSH_STEP, key.y * PUSH_STEP))
	return _pushed[key]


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
	_granted.erase(node)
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
