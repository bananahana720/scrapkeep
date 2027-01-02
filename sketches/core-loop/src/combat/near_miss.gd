extends Node

const Threat := preload("res://src/combat/threat_grammar.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WayOut := preload("res://src/combat/way_out.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# How fast a body is taken to come down its lane until its run has been seen.
const BODY_MPS := 24.0
const PUSH_STEP := 2.0
const PUSH_PROBE := Vector2(10.0, 10.0)
# The ground's slope is taken over this far to each side of the ball. Further than AIR_M over it the ball flies.
const SLOPE_M := 0.5
const AIR_M := 1.6
# On the line of a held pull the ball leaves a mark the way the line lets it go, when that brings it out within this far.
const HELD_M := 8.0
const HELD_STEP := 0.5
# A mark the ball is not in yet shows at the ball this long before its blow, when the roll ends inside it. Further ahead a
# straight roll says little. Once shown it stays over a gap of LED_HOLD_S.
const LED_S := 1.6
const LED_HOLD_S := 0.12
# Before this share of its warning the pace of a mark is a guess (telegraph.gd seconds_until_hit).
const PACE_KNOWN := 0.1
# The ball has to have this much open ground behind the place it is sent to. It is sent no further to the side than
# ASIDE_MOST_M. ASIDE_MPS2 is how hard it steers where nobody says.
const ASIDE_M := 6.0
const ASIDE_MOST_M := 12.0
const ASIDE_MPS2 := 12.0


class Watch:
	var node: Node
	var seen_at := 0.0
	# The side to steer to before the ball is in the mark. It stays while the roll leads there.
	var aside := Vector3.ZERO
	var aside_at := -INF
	var entered_at := INF
	# When the ball was last in the mark.
	var inside_at := INF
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
# ground_ahead of way_out.gd for the ball. Without it no drop is known.
var ground_on: Callable
# The ground's height at x, z. Without it the ground counts as level.
var ground: Callable
# The ball's whole velocity, and how hard it falls. Without it the ball is taken to roll on the level.
var moving: Callable
# Whether the ball lies on something. Without it the ball is taken to lie on the ground alone.
var rests: Callable
var falls := 0.0
# The way a held pull lets the ball go, zero while the ball is on none.
var line: Callable
var grace := float(EventKinds.juice("near_miss").get("grace_ms", 250)) / 1000.0
var fired := 0
# How long before the last near miss struck the ball had left its mark: 0 for a blow that all but hit.
var last_left_s := 0.0

var _watch: Dictionary[Node, Watch] = {}
var _clock := 0.0
var _last_hit := -INF
var _hit_pending := false
var _standing := -1.0
var _escape := {}
var _led := {}
var _led_at := -INF
var _pushed := {}


func setup(events_ref, ball_ref: Callable, velocity_ref := Callable(), push_ref := Callable(),
		rolls_ref := Callable(), hand_ref := Callable(),
		ground_ref := Callable(), line_ref := Callable()) -> void:
	name = "NearMiss"
	events = events_ref
	ball = ball_ref
	velocity = velocity_ref
	push = push_ref
	hand = hand_ref
	ground = ground_ref
	line = line_ref
	rolls = rolls_ref
	events.player_hit.connect(func(_amount: float, _source: String): _hit_pending = true)


func _physics_process(delta: float) -> void:
	step(delta)


func standing_in() -> float:
	return _standing


func escape() -> Dictionary:
	return _escape


# What the picture shows at the ball: how far the blow has come (run) and where it comes from (source). Out of the
# warning the ball stands in, with the way out (dir), else out of the one its roll leads into. Empty while there is none.
func at_ball() -> Dictionary:
	return _escape if _standing >= 0.0 else _led


# room_past of way_out.gd for the ball.
func room_past(d: Dictionary, at: Vector3, rolling: Vector3, out: Vector3) -> float:
	var way := WayOut.new()
	way.ground_on = ground_on
	return way.room_past(d, at, rolling, out, push)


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
		_led = {}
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
	var course := _course()
	var led := {}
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
			w.seen_at = _clock
			var descriptor: Dictionary = node.descriptor()
			w.is_wave = _front_wave(node, descriptor)
			w.has_run_body = descriptor.get("form") == "lane" and node.has_method("run_body")
			_watch[node] = w
			node.tree_exiting.connect(_on_exiting.bind(w), CONNECT_ONE_SHOT)
		if w.done and not w.has_run_body:
			continue
		var inside: bool = node.contains(at)
		if inside:
			w.inside_at = _clock
		# Up a wall the ball touches the mark before its middle is over it. That shows the way out, and counts for nothing else.
		var touches := false
		if not inside and not w.is_wave and not w.done and w.resolved < 0.0:
			if foot == Vector3.INF:
				foot = _foot(at)
			touches = foot != at and node.contains(foot)
			if not touches and lead == null:
				led = _sooner(led, _leads_into(w, course))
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
	if not led.is_empty():
		var met_by: Watch = led["watch"]
		if lead == null:
			met_by.aside = _aside(met_by, led, course, at)
			led["dir"] = met_by.aside
		_led = led
		_led_at = _clock
	elif _clock - _led_at > LED_HOLD_S:
		_led = {}
	if lead != null:
		_escape = _advise(lead, lead_d, lead_at)
		_escape.merge(_along_line(lead.node, lead_at), true)
		_escape["run"] = _standing
		_escape["source"] = source_of(lead_d)
		# What the mark lies on, such as a deck the park's own heights do not know. Null where the mark names none.
		_escape["terrain"] = lead.node.get("terrain")
		# In this same tick, so that the pack never holds open another side than the arrow shows.
		var out: Vector3 = _escape.get("dir", Vector3.ZERO)
		LandingBook.lead_out(out)


static func _sooner(one: Dictionary, other: Dictionary) -> Dictionary:
	return one if other.is_empty() or (not one.is_empty() and float(one["run"]) >= float(other["run"])) else other


# The one answer to "will the ball be in this mark as its blow lands", if nobody steers: for the sign at the ball and for
# what is heard. Empty where not, where the blow is further off than `within_s`, and while nobody knows when it comes.
# Else how far off it is (left), where the ball is then (source), and how far its warning has run (run).
# Whoever knows the seconds until the blow says so with `known_s`.
func will_meet(mark: Node, within_s := LED_S, known_s := -1.0) -> Dictionary:
	if not ball.is_valid() or not mark.has_method("contains") or not mark.has_method("descriptor"):
		return {}
	var w: Watch = _watch.get(mark)
	var left := known_s
	if left < 0.0:
		if not mark.has_method("seconds_until_hit"):
			return {}
		left = float(mark.call(&"seconds_until_hit", _clock - w.seen_at if w != null else 0.0))
	if left > within_s:
		return {}
	var at: Vector3 = ball.call()
	var course := _course()
	var d: Dictionary = mark.call(&"descriptor")
	if bool(d.get("air", false)) or bool(d.get("live", false)):
		return {}
	# A mark that is only driven by its progress says nothing of its time yet.
	if known_s < 0.0 and float(d.get("progress", 0.0)) <= PACE_KNOWN and float(mark.get("warn_seconds")) <= 0.0:
		return {}
	if _front_of(d) < INF:
		left += maxf(_lane_along(_rolled(at, course, left), d) - _front_of(d), 0.0) / (w.pace if w != null else BODY_MPS)
	if left > within_s:
		return {}
	var then := _rolled(at, course, left)
	var inside: bool = mark.call(&"contains", then)
	return {"run": _run_of(mark, at, d), "source": then, "left": left} if inside else {}


func _course() -> Vector3:
	if moving.is_valid():
		return moving.call()
	return velocity.call() if velocity.is_valid() else Vector3.ZERO


# The mark that a moving ball will meet.
func _leads_into(w: Watch, course: Vector3) -> Dictionary:
	if Vector2(course.x, course.z).length() < 1.0 and absf(course.y) < 1.0:
		return {}
	var met := will_meet(w.node)
	if met.is_empty():
		w.aside = Vector3.ZERO
		w.aside_at = -INF
	else:
		met["watch"] = w
	return met


# The side of its course to steer to, so that the ball is past the mark and not in it. Zero where neither side brings it
# out in time over open ground, where it flies as the sign comes up, and while a pull holds it. The side that was told stays
# while it is open.
func _aside(w: Watch, met: Dictionary, course: Vector3, at: Vector3) -> Vector3:
	var flat := Vector3(course.x, 0.0, course.z)
	if flat.length() < 1.0 or (line.is_valid() and line.call() != Vector3.ZERO):
		return Vector3.ZERO
	if w.aside == Vector3.ZERO and rests.is_valid() and not bool(rests.call()):
		return Vector3.ZERO
	var side := flat.normalized().cross(Vector3.UP)
	# The ground is felt with many rays, so not in every tick.
	if _clock - w.aside_at < WayOut.EVERY_S - 0.0001:
		return side * signf(w.aside.dot(side))
	w.aside_at = _clock
	var left: float = met["left"]
	var drive := float(push.call(0.0, flat.length())) if push.is_valid() else ASIDE_MPS2
	var can := minf(0.5 * drive * left * left, ASIDE_MOST_M)
	var best := Vector3.ZERO
	var least := INF
	for way: Vector3 in [side, -side]:
		var told := w.aside != Vector3.ZERO and way.dot(w.aside) > 0.0
		var metres := _out_after(w.node, met["source"], way, ASIDE_MOST_M if told else can)
		if metres < INF and _open(at, met["source"] + way * metres, way):
			if told:
				return way
			if metres < least:
				least = metres
				best = way
	return best


# How far to one side of `then` the mark ends, INF when that is more than `most`.
func _out_after(mark: Node, then: Vector3, way: Vector3, most: float) -> float:
	var metres := HELD_STEP
	var lies := ground.is_valid() and then.y - float(ground.call(then.x, then.z)) - Tuning.RADIUS < AIR_M
	while metres <= most:
		var spot := then + way * metres
		if lies:
			spot.y = float(ground.call(spot.x, spot.z)) + Tuning.RADIUS
		var inside: bool = mark.call(&"contains", spot)
		if not inside:
			return metres
		metres += HELD_STEP
	return INF


# Whether the ball can roll to a place, with no rock and no drop on the way or ASIDE_M further to that side.
func _open(from: Vector3, goal: Vector3, side: Vector3) -> bool:
	if rolls.is_valid() and not bool(rolls.call(from, goal)):
		return false
	if not ground_on.is_valid():
		return true
	var way: Array[Vector3] = [from, goal, goal + side * ASIDE_M]
	return float(ground_on.call(way)) >= (goal - from).slide(Vector3.UP).length() + ASIDE_M


# Where the ball is `seconds` from now if nobody steers: on the ground, or over it when it flies or the ground drops away.
func _rolled(at: Vector3, course: Vector3, seconds: float) -> Vector3:
	var then := at + course * seconds
	if not ground.is_valid():
		then.y = at.y
		return then
	# It lies on a deck that the ground's heights do not know, and goes on along it.
	if rests.is_valid() and bool(rests.call()) and at.y - Tuning.RADIUS - float(ground.call(at.x, at.z)) > AIR_M:
		return then
	then.y = maxf(then.y - 0.5 * falls * seconds * seconds, float(ground.call(then.x, then.z)) + Tuning.RADIUS)
	return then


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
	if not w.advised:
		w.way.ground_on = ground_on
		w.way.keep(LandingBook.open_side(), d, at, rolling, _pushes if push.is_valid() else push, rolls)
	w.advised = true
	return w.way.pick(d, at, rolling, _seconds_left(w, at, d), _clock, _pushes if push.is_valid() else push,
		hand.call() if hand.is_valid() else Vector3.ZERO, rolls)


# A line forbids the nearest way out, and an arrow that points there reads as the way to pull. So on the line the way out is
# the way the pull asks for. Empty while there is no such way.
func _along_line(mark: Node, at: Vector3) -> Dictionary:
	var way: Vector3 = line.call() if line.is_valid() else Vector3.ZERO
	if way == Vector3.ZERO:
		return {}
	for i in range(1, roundi(HELD_M / HELD_STEP) + 1):
		var inside: bool = mark.call(&"contains", at + way * HELD_STEP * i)
		if not inside:
			return {"dir": way, "metres": HELD_STEP * i}
	return {}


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
	if not w.done and w.resolved < 0.0 and w.entered_at < INF and node.is_in_group(Threat.GROUP) and ball.is_valid():
		var at: Vector3 = ball.call()
		if _landed(node, at):
			_resolve(w, node.contains(at), at)


func _fire(w: Watch, at: Vector3) -> void:
	var node := w.node
	var kind: String = node.threat_kind() if is_instance_valid(node) and node.has_method("threat_kind") else "threat_instant"
	w.done = true
	last_left_s = maxf(0.0, w.resolved - w.inside_at) if w.inside_at < INF else 0.0
	fired += 1
	events.near_miss.emit(kind, at)
