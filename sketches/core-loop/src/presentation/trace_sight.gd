extends Node

# Says once per run, with events.moment_seen, that the player rolled past a ground trace (the rows "trace_rows"): it lay
# ahead of the ball long enough to be noticed, and then close by. How fast the ball is does not matter.
# A thing that turns up later (events.trace_left) counts the same way, but only in a moment when nobody speaks or waits to:
# what others still have to say goes first, and a ball that has rolled on by then hears nothing of it.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")

const AHEAD_M := 40.0
const AHEAD_COS := 0.7
const AHEAD_S := 1.0
const PAST_M := 12.0
const ROLLING_MPS := 1.0
const LOOK_EVERY_S := 0.1
# A line of points is asked at places this far apart.
const STEP_M := 4.0

var _ctx
var _traces: Array[Dictionary] = []
var _seen := {}
var _heading := Vector2.ZERO
var _wait := 0.0


func setup(ctx) -> void:
	name = "TraceSight"
	_ctx = ctx
	ctx.events.run_started.connect(func(_class_id: String): _seen.clear())
	ctx.events.stage_entered.connect(func(stage: int, _retry: bool):
		var map = ctx.terrain.map_for(stage)
		watch(map.park.get("trace_rows", []) if "park" in map else []))
	ctx.events.trace_left.connect(func(id: String, thing: Node3D):
		_traces.append({"id": id, "kind": id, "beside": "", "spots": PackedVector2Array(), "ahead_s": 0.0, "thing": thing}))


func watch(rows: Array) -> void:
	_traces.clear()
	_heading = Vector2.ZERO
	for row: Dictionary in rows:
		var spots := PackedVector2Array()
		if row.has("points"):
			var way := GroundTraces.way(row["points"])
			for k in ceili(way.get_baked_length() / STEP_M) + 1:
				spots.append(way.sample_baked(k * STEP_M))
		else:
			spots.append(Vector2(row["at"][0], row["at"][1]))
		_traces.append({"id": row["id"], "kind": row["kind"], "beside": row.get("beside", ""), "spots": spots, "ahead_s": 0.0})


func _physics_process(delta: float) -> void:
	if _traces.is_empty() or not _ctx.flow.in_play():
		# A pause is no time in which the ball had the trace ahead of it.
		_wait = 0.0
		return
	_wait += delta
	if _wait < LOOK_EVERY_S:
		return
	var at: Vector3 = _ctx.player.shown_position()
	var speed: Vector3 = _ctx.player.planar_velocity()
	look(Vector2(at.x, at.z), Vector2(speed.x, speed.z), _wait)
	_wait = 0.0


# The ball is `at` this place with this speed, and `spent` seconds went by.
func look(at: Vector2, speed: Vector2, spent: float) -> void:
	if speed.length() > ROLLING_MPS:
		_heading = speed.normalized()
	for trace in _traces:
		if _seen.has(trace.id):
			continue
		if trace.has("thing"):
			if not is_instance_valid(trace.thing):
				continue
			trace.spots = PackedVector2Array([Vector2(trace.thing.global_position.x, trace.thing.global_position.z)])
		var near := INF
		var ahead := false
		for spot: Vector2 in trace.spots:
			var far := at.distance_to(spot)
			near = minf(near, far)
			ahead = ahead or (far < AHEAD_M and _heading.dot(at.direction_to(spot)) > AHEAD_COS)
		if ahead:
			trace.ahead_s += spent
		if near < PAST_M and trace.ahead_s >= AHEAD_S and (not trace.has("thing") or _ctx.lines != null and _ctx.lines.idle()):
			_seen[trace.id] = true
			var detail := {"by": trace.kind, "beside": trace.beside, "id": trace.id}
			_ctx.events.moment_seen.emit("trace_seen", detail.merged({"only": trace.id}) if trace.has("thing") else detail)
