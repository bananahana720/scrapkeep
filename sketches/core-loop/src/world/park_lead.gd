extends Node

# Shows a newcomer the park before its Warden: tells the flow where the goal lamp stands. core/park_first.gd chooses;
# this module knows what a park has to offer and how far away it is.

const ParkFirst := preload("res://src/core/park_first.gd")
const GoalStops := preload("res://src/core/goal_stops.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RoadWithin := preload("res://src/world/road_within.gd")
const Activities := preload("res://src/world/activities.gd")

# The activity sites a ball can use without stopping.
const SITES := ["enemy_camp", "elite_arena", "cracked_cache", "hauler_bounty"]
# A ball that just rolls along is this fast. A cache that asks for more, shows the road its back, or stops the ball at
# a back wall that never opens, is left out.
const ROLL_MPS := 25.0
const FRONT_M := 15.0
# How much longer than the straight line the road to the next thing may be, looked at only this near.
const ROUND_SHARE := 1.6
const ROUND_M := 20.0
const ROUND_NEAR_M := 300.0
# A stop this near when the lamp moves on is one the ball has as good as reached: it leads nowhere.
const AT_STOP_M := 20.0
# This far above all ground a ball without a road below it goes by the nearest one, looked for only this near: past the
# middle of a gap it is nearer to what comes than to what it left.
const SKY_M := 20.0
const SKY_ROAD_M := 48.0

var ctx
var _choice: ParkFirst
var _graph: Activities.ParkGraph
# The second part of a job of two, once the first is done. It leads until it is done, and the choice waits.
var _part := {}
var _half := ""
# The park's stops round its rock, as far as this ball has come: its layout's, or its row's own. The flow drops its own once the Warden is in sight,
# but rock can still stand before a thing of the park.
var _stops := GoalStops.new()
var _left_behind_s := 0.0
# The road the lamp reckons from where none begins under the ball: the last one below it, or over open sky the nearest.
var _road_at := Vector2.INF
# Nothing has been looked at in this stay yet.
var _fresh := true


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "ParkLead"
	ctx.events.stage_entered.connect(_on_stage_entered)


# {"kind", "at", "site"} of the thing the lamp shows before the Warden, or {} when the Warden has it.
# `site` is null for what is no activity.
func leading() -> Dictionary:
	if _choice == null or not _asks():
		return {}
	return _part if not _part.is_empty() else _choice.leading()


# Whether this place may take the goal line. One the lamp has led to and left has had its turn, though its crew is awake.
func may_speak(site: Node3D) -> bool:
	return _choice == null or not _choice.has_left(_key(site.id, site.get_instance_id()))


func _on_stage_entered(stage: int, _retry := false) -> void:
	var map_id := String(ctx.stages.of(stage).get("map", ""))
	begin(map_id, LockRows.park_first(map_id))


# A stay in this park under these limits.
func begin(map_id: String, row: Dictionary) -> void:
	_graph = Activities.shared_graph(Activities.graph_path(map_id)) if not row.is_empty() else null
	_choice = ParkFirst.new(row) if _graph != null else null
	_part = {}
	_half = ""
	_stops = GoalStops.new(row.get("stops", ctx.terrain.map().goal_stops) if _choice != null else [])
	_left_behind_s = 0.0
	_fresh = true
	_road_at = Vector2.INF
	ctx.flow.lead_to(Vector3.INF, _choice != null)


func _physics_process(delta: float) -> void:
	if _choice == null or not _choice.due(delta):
		return
	_part = {}
	if not _asks():
		ctx.flow.lead_to(Vector3.INF, true)
		return
	var player: PlayerBall = ctx.player
	var ball := player.shown_position()
	var warden_m: float = ball.distance_to(ctx.flow.warden.global_position)
	var left: float = _graph.d_landmark(_on_road(ball))
	var part: Dictionary = ctx.flow.gate.second_part() if ctx.flow.gate != null else {}
	var met: bool = _choice.meet(warden_m)
	var open := offers()
	_fetch_first(part, open)
	if is_finite(left):
		if _fresh:
			_fresh = false
			_fetch_left_over(open, left)
		_pass_stops(ball, left)
		if part.is_empty() or _fetching():
			var was: String = _choice.leading().get("key", "")
			_choice.look({"at": ball, "velocity": player.planar_velocity(), "steers": player.drive_heading(), "left": left,
				"warden_m": warden_m, "fight": _fight_on(), "waits": not part.is_empty(),
				"behind_rock": _behind_rock.bind(_on_road(ball))}, open)
			if was != "" and was != _choice.leading().get("key", "") and _stops.at().is_finite() \
					and _stops.at().distance_to(_ground(ball)) < AT_STOP_M:
				_stops.skip()
	if not part.is_empty() and not met and not _fetching():
		_part = {"kind": part.kind, "key": "part:" + part.kind, "at": part.at, "site": null, "left": _graph.d_landmark(_ground(part.at))}
	var stop := _stop_before(leading())
	ctx.flow.lead_to(_stop_at() if stop else leading().get("at", Vector3.INF), _part.is_empty(), stop and _stops.wants_mast())


# Half of a job of two has just been won: its prize is fetched before anything else leads.
func _fetch_first(part: Dictionary, open: Array) -> void:
	var half := String(part.get("kind", ""))
	if half != _half:
		var won := String(part.get("after", "")) if _half == "" else _half
		for offer in open:
			if offer.kind == "prize" and offer.site.id == won:
				_choice.stay_with(offer)
	_half = half


# A run that is continued may have closed between a win and its prize: the nearest such prize leads first.
func _fetch_left_over(open: Array, left: float) -> void:
	var prizes := open.filter(func(offer): return offer.kind == "prize" and offer.site.id in SITES and is_finite(offer.road))
	if not prizes.is_empty():
		_choice.fetch(prizes.reduce(func(best, offer): return offer if offer.road < best.road else best), left)


func _fetching() -> bool:
	return _choice.leading().get("kind", "") == "prize"


# Whether there is a Warden to show something before, in a park that stands complete.
func _asks() -> bool:
	var world = ctx.root.world
	return ctx.flow.state == ctx.flow.STAGE and ctx.flow.sealed and is_instance_valid(ctx.flow.warden) \
		and not ctx.flow.warden_held() and world != null and world.activities != null and world.activities.is_built()


# The one place that says a fight is running.
func _fight_on() -> bool:
	return ctx.flow.big_fight_on() or (ctx.flow.gate != null and ctx.flow.gate.lock_active())


# Not far, but by road a long way round. A guard comes down to the ball. The first thing of a stay, and the Islands', may lie farther
# off than this; there the row's `aside_m` rules most of it out.
func _behind_rock(offer: Dictionary, from: Vector2) -> bool:
	var straight := from.distance_to(_ground(offer.at))
	if offer.kind == "guard" or straight > ROUND_NEAR_M:
		return false
	return not RoadWithin.holds(_graph, from, _ground(offer.at), straight * ROUND_SHARE + ROUND_M)


# A stop is done when the ball has been in its box, and dropped when the ball has rolled past it by another way.
func _pass_stops(ball: Vector3, left: float) -> void:
	_stops.pass_by(_ground(ball))
	var limits := LockRows.STOP_PASS
	var behind: bool = _stops.at().is_finite() and _graph.d_landmark(_stops.at()) > left + limits.pass_m
	_left_behind_s = _left_behind_s + ParkFirst.LOOK_S if behind else 0.0
	if _left_behind_s >= limits.pass_s:
		_left_behind_s = 0.0
		_stops.skip()


# Where rock stands in between, the park's own stop on the way comes first. It is no thing of its own.
func _stop_before(lead: Dictionary) -> bool:
	return not lead.is_empty() and _stops.at().is_finite() and _graph.d_landmark(_stops.at()) > lead.left


func _stop_at() -> Vector3:
	var at := _stops.at()
	return Vector3(at.x, _height(at), at.y)


# Everything here that the lamp may show, as core/park_first.gd wants it told.
func offers() -> Array:
	var world = ctx.root.world
	var ball: Vector3 = ctx.player.shown_position()
	var road_at := _on_road(ball)
	var from: float = _graph.d_spawn(road_at)
	var left: float = _graph.d_landmark(road_at)
	var warden: Vector3 = ctx.flow.warden.global_position
	var out := []
	for site in world.activities.on_offer():
		if site.id not in SITES or site.failed or site.has_meta("room") or site.has_meta("door"):
			continue
		if site.id == "hauler_bounty" and (not is_instance_valid(site.brute) or site.brute.is_dead()):
			continue
		if site.wall != null and not (site.rule.get("through", false) and not site.rule.has("boost_only") and world.activities.ram_bar() <= ROLL_MPS and _faces_road(site)):
			continue
		var place := _offer(site.id, site.get_instance_id(), site.global_position, site)
		@warning_ignore("unsafe_method_access")
		place.begun = world.activities.is_begun(site)
		out.append(place)
	for site in world.activities.unclaimed():
		var prize := _offer("prize", site.get_instance_id(), site.pickup.global_position, site)
		prize.key = _key(site.id, site.get_instance_id())
		prize.spent = true
		out.append(prize)
	for cage in world.rescue.waiting():
		out.append(_offer("cage", cage.quest, cage.at))
	for guard in world.guards():
		var at: Vector3 = guard.offer_at()
		if at.is_finite():
			var post := _offer("guard", guard.name, at)
			@warning_ignore("unsafe_method_access")
			post.begun = guard.is_begun()
			out.append(post)
	for offer in out:
		var there := _ground(offer.at)
		offer.left = _graph.d_landmark(there)
		var gone: float = absf(_graph.d_spawn(there) - from)
		offer.road = maxf(ball.distance_to(offer.at), maxf(absf(offer.left - left), gone if is_finite(gone) else 0.0))
		offer.warden_m = warden.distance_to(offer.at)
	return out


func _height(at: Vector2) -> float:
	return ctx.terrain.height(at.x, at.y)


func _nearest_road(here: Vector2) -> Vector2:
	var best := _road_at
	var best_m := SKY_ROAD_M
	for node: int in _graph.disc_nodes(here, SKY_ROAD_M):
		var away := here.distance_to(Vector2(_graph.px[node], _graph.pz[node]))
		if away < best_m and is_finite(_graph.d_landmark_node(node)):
			best = Vector2(_graph.px[node], _graph.pz[node])
			best_m = away
	return best


func _on_road(ball: Vector3) -> Vector2:
	var here := _ground(ball)
	if is_finite(_graph.d_landmark(here)):
		_road_at = here
	elif ball.y - _height(here) > SKY_M:
		_road_at = _nearest_road(here)
	return _road_at if _road_at.is_finite() else here


# Whether the road from the arrival comes to the front wall before it comes to the back.
func _faces_road(site: Node3D) -> bool:
	var out := site.global_basis.z.slide(Vector3.UP).normalized() * FRONT_M
	return _graph.d_spawn(_ground(site.global_position + out)) < _graph.d_spawn(_ground(site.global_position - out))


static func _offer(kind: String, key: Variant, at: Vector3, site: Variant = null) -> Dictionary:
	return {"kind": kind, "key": _key(kind, key), "at": at, "site": site}


static func _key(kind: String, key: Variant) -> String:
	return "%s:%s" % [kind, key]


static func _ground(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
