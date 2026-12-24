extends Node

# Lets the double beat fall. It comes to the ball and never makes it wait: a place it frees is due
# when the ball is about to arrive, so that the second blow lands FREE_AHEAD_S before it does.
const BeatRows := preload("res://src/world/beat_rows.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")

const FREE_AHEAD_S := 0.45
const FREE_AHEAD_SPREAD_S := 0.25
const MIN_CLOSING_MPS := 6.0
const PASS_M := 14.0
# Between two places that come only in some runs, and between two beats at one that still owes the player.
const REST_S := 60.0
# Between any two beats but the opening one, unless a row names its own `rest_s`.
const APART_S := 6.0
const SLOW_NEAR_M := 24.0
const SEEN_M := 90.0
const SEEN_EDGE := 0.08
const OWN_BODY_M := 5.0
const SEEN_KEY := "beat.freed."

var ctx
var fallen: Array[Dictionary] = []
var rows: Array = []
var clock_s := 0.0
var last_s := -REST_S
var some_s := -REST_S
var _fight := false
var owed_s := {}
# What this player has seen in any run is kept outside the world: `seen_before(key)` tells, `saw(key)` keeps it.
var seen_before := func(_key: String) -> bool: return true
var saw := func(_key: String) -> void: pass


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "BeatWatch"
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.flow_changed.connect(_on_flow_changed)
	ctx.events.warden_engaged.connect(func(_stage: int): _fight = true)
	ctx.events.beacon_unsealed.connect(func(_stage: int): _fight = false)
	ctx.deep_beat.freed.connect(_on_freed)
	ctx.deep_beat.struck.connect(_on_struck)


func _notification(what: int) -> void:
	if ctx == null:
		return
	if what == NOTIFICATION_PAUSED:
		ctx.deep_beat.hold()
	elif what == NOTIFICATION_UNPAUSED:
		ctx.deep_beat.go_on()


# No blow follows the player to a boss, the summary or the title.
func _on_flow_changed(_state: String) -> void:
	if not ctx.flow.in_stage():
		ctx.deep_beat.drop()


func _on_stage_entered(stage: int, _retry: bool) -> void:
	clock_s = 0.0
	last_s = -REST_S
	some_s = -REST_S
	_fight = false
	fallen.clear()
	owed_s.clear()
	ctx.deep_beat.drop()
	var map = ctx.terrain.map()
	var in_park: bool = map != null and "park" in map and map.park is Dictionary
	rows = roll(String(map.park.get("map", "")) if in_park else "", int(ctx.run.run_seed), stage, owed)


# The run's number decides which places the beat comes to, so the same run hears the same beats.
static func roll(map_id: String, run_seed: int, stage: int, still_owed := Callable()) -> Array:
	return BeatRows.of(map_id).filter(func(row: Dictionary) -> bool:
		if row.get("always", false) or (still_owed.is_valid() and still_owed.call(row)):
			return true
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("deep_beat:%d:%d:%s" % [run_seed, stage, row["id"]])
		return rng.randf() < BeatRows.CHANCE)


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	# A win that is played through still belongs to the player.
	if not ctx.flow.hands_on() and not ctx.deep_beat.in_scene:
		ctx.deep_beat.drop()
		return
	ctx.deep_beat.step(delta, Engine.time_scale)
	# At a boss, and after it, nothing falls by itself, but the boss may ask for it.
	if not ctx.flow.in_stage() or ctx.player == null or ctx.player.frozen():
		return
	clock_s += delta
	if rows.is_empty() or _fight or ctx.deep_beat.falling() or ctx.deep_beat.is_loose():
		return
	var ball: Vector3 = ctx.player.shown_position()
	var velocity: Vector3 = ctx.player.state.velocity
	for row: Dictionary in rows:
		if not due(row, Vector2(ball.x, ball.z), Vector2(velocity.x, velocity.z)):
			continue
		if owed(row):
			owed_s[row["id"]] = clock_s
		else:
			rows.erase(row)
		if not row.has("after_s"):
			last_s = clock_s
		if not sure(row):
			some_s = clock_s
		ctx.deep_beat.fall(String(row["id"]), ball)
		fallen.append({"id": row["id"], "s": clock_s, "ball": ball, "speed": velocity.length()})
		return


func due(row: Dictionary, ball: Vector2, velocity: Vector2) -> bool:
	if row.has("after_s"):
		return clock_s >= float(row["after_s"])
	var must := sure(row)
	if clock_s - last_s < float(row.get("rest_s", APART_S)) or (not must and clock_s - some_s < REST_S):
		return false
	if owed(row) and clock_s - float(owed_s.get(row["id"], -REST_S)) < REST_S:
		return false
	var to: Vector2 = row["at"] - ball
	if row.has("near_m"):
		return to.length() <= float(row["near_m"])
	var first_in: float = ctx.deep_beat.upcoming()["in_s"]
	return due_on_arrival(to, velocity, first_in) or (must and due_at_last(to, velocity, first_in))


# Whether the beat comes here in every run, and to a slow ball too.
func sure(row: Dictionary) -> bool:
	return row.get("always", false) or owed(row)


# Whether this player has yet to see the beat free something here.
func owed(row: Dictionary) -> bool:
	return row.get("until_seen", false) and not seen_before.call(SEEN_KEY + String(row["id"]))


# The player has felt it only once both blows have landed.
func _on_struck(blow: int, _beat: Dictionary) -> void:
	if blow == 2:
		ctx.events.moment_seen.emit("beat_felt", {})


# What came loose gets no second beat in this stage, seen or not. It stays owed until the player saw it.
func _on_freed(place: String, at: Vector3) -> void:
	rows = rows.filter(func(row: Dictionary): return row["id"] != place)
	if in_full_view(get_viewport().get_camera_3d(), at):
		saw.call(SEEN_KEY + place)


# Near enough, well inside the picture, and nothing between the eye and the place but the place itself.
static func in_full_view(camera: Camera3D, at: Vector3) -> bool:
	if camera == null or camera.is_position_behind(at) or camera.global_position.distance_to(at) > SEEN_M:
		return false
	var share := camera.unproject_position(at) / camera.get_viewport().get_visible_rect().size
	if not Rect2(0, 0, 1, 1).grow(-SEEN_EDGE).has_point(share):
		return false
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, at, 1))
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(at) < OWN_BODY_M


# For a place that comes in every run: the ball creeps up to it, or came round a corner and is nearly there.
static func due_at_last(to: Vector2, velocity: Vector2, first_in_s: float) -> bool:
	var speed := velocity.length()
	if speed < MIN_CLOSING_MPS:
		return to.length() <= SLOW_NEAR_M
	var ahead := to.dot(velocity / speed) / speed - first_in_s - DeepBeat.GAP_S
	return to.length() <= PASS_M and ahead < FREE_AHEAD_S - FREE_AHEAD_SPREAD_S


# True when a beat asked for now frees the place just before a ball `to` away gets there.
static func due_on_arrival(to: Vector2, velocity: Vector2, first_in_s: float) -> bool:
	var speed := velocity.length()
	if speed < MIN_CLOSING_MPS or absf(to.cross(velocity / speed)) > PASS_M:
		return false
	var ahead := to.dot(velocity / speed) / speed - first_in_s - DeepBeat.GAP_S
	return absf(ahead - FREE_AHEAD_S) <= FREE_AHEAD_SPREAD_S
