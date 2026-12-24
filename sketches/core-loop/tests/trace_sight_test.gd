extends SceneTree

# Rule: a ground trace is reported once per run, when it lay ahead of the ball for a second and the ball then came by,
# at any speed.

const TraceSight := preload("res://src/presentation/trace_sight.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

const ROWS := [
	{"id": "way", "kind": "track", "points": [[0, 100], [0, 180]]},
	{"id": "wait", "kind": "stop", "at": [60, 0], "yaw_deg": 0, "beside": "glove", "beside_at": [61, 0]},
]

var _t := T.new("trace_sight_test")
var _told: Array = []


class Terrain:
	func map_for(_stage: int) -> Dictionary:
		return {"park": {"trace_rows": ROWS}}


class Flow:
	var playing := true

	func in_play() -> bool:
		return playing


class Player:
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3(0, 0, 24)


class Lines:
	var calm := true

	func idle() -> bool:
		return calm


class Ctx:
	var events
	var lines := Lines.new()
	var terrain := Terrain.new()
	var flow := Flow.new()
	var player := Player.new()


func _initialize() -> void:
	var ctx := Ctx.new()
	ctx.events = GameEvents.new()
	ctx.events.moment_seen.connect(func(moment: String, detail: Dictionary): _told.append([moment, detail]))
	var sight := TraceSight.new()
	sight.setup(ctx)
	for mps in [6.0, 24.0, 40.0]:
		ctx.events.run_started.emit("")
		ctx.events.stage_entered.emit(1, false)
		_told.clear()
		_roll(sight, Vector2(3, 0), Vector2(3, 200), mps)
		_t.eq("told once at %d m/s" % mps, _told, [["trace_seen", {"by": "track", "beside": "", "id": "way"}]])
	ctx.events.stage_entered.emit(1, true)
	_roll(sight, Vector2(3, 0), Vector2(3, 200), 24.0)
	_t.eq("not again in the same run", _told.size(), 1)
	_told.clear()
	_roll(sight, Vector2(60, -60), Vector2(60, 20), 24.0)
	_t.eq("with what lies beside it", _told, [["trace_seen", {"by": "stop", "beside": "glove", "id": "wait"}]])

	for miss in [["too far beside the way", Vector2(75, -60), Vector2(75, 60)], ["only ever behind the ball", Vector2(62, 1), Vector2(62, 60)]]:
		ctx.events.run_started.emit("")
		ctx.events.stage_entered.emit(1, false)
		_told.clear()
		_roll(sight, miss[1], miss[2], 24.0)
		_t.eq(miss[0], _told, [])

	# Half a second with the trace ahead, a long pause, and then the ball is there.
	ctx.events.run_started.emit("")
	ctx.events.stage_entered.emit(1, false)
	_told.clear()
	for step in [[true, 25], [false, 500], [true, 5]]:
		ctx.flow.playing = step[0]
		ctx.player.at = Vector3(3, 0, 85)
		for tick in step[1]:
			sight._physics_process(0.02)
	ctx.player.at = Vector3(3, 0, 100)
	for tick in 10:
		sight._physics_process(0.02)
	_t.eq("a pause is not time in which it was seen", _told, [])
	# A thing has its place once it is in the tree.
	await process_frame
	_left(ctx, sight)
	sight.free()
	ctx.events.free()
	quit(_t.verdict())


# A thing that turns up during the run: once, in a moment when nobody has anything else to say.
func _left(ctx: Ctx, sight: TraceSight) -> void:
	var said := [["trace_seen", {"by": "lamp", "beside": "", "id": "lamp", "only": "lamp"}]]
	var lamp := Node3D.new()
	root.add_child(lamp)
	lamp.position = Vector3(300, 0, 100)
	var by := [Vector2(303, 0), Vector2(303, 104)]
	for calm in [true, false]:
		ctx.lines.calm = calm
		ctx.events.run_started.emit("")
		ctx.events.stage_entered.emit(1, false)
		_told.clear()
		_roll(sight, by[0], by[1], 24.0)
		_t.eq("nothing before it is there, calm %s" % calm, _told, [])
		ctx.events.trace_left.emit("lamp", lamp)
		_roll(sight, by[0], by[1], 24.0)
		_t.eq("rolled past, calm %s" % calm, _told, said if calm else [])
		_roll(sight, by[1], Vector2(303, 300), 24.0)
		ctx.lines.calm = true
		_roll(sight, Vector2(303, 300), Vector2(303, 400), 24.0)
		_t.eq("rolled on before it was calm, nothing is owed, calm %s" % calm, _told, said if calm else [])
		_roll(sight, Vector2(303, 200), by[1], 24.0)
		_t.eq("once in a run, calm %s" % calm, _told, said)
	ctx.lines.calm = true
	ctx.events.run_started.emit("")
	ctx.events.stage_entered.emit(1, false)
	_told.clear()
	ctx.events.trace_left.emit("lamp", lamp)
	_roll(sight, Vector2(303, -200), by[0], 24.0)
	lamp.position.x = 600.0
	_roll(sight, by[0], by[1], 24.0)
	_t.eq("it is where it is now, not where it was", _told, [])
	lamp.free()
	_roll(sight, Vector2(603, 0), Vector2(603, 104), 24.0)
	_t.eq("one that is gone is nothing", _told, [])


func _roll(sight: TraceSight, from: Vector2, to: Vector2, mps: float) -> void:
	var way := (to - from).normalized() * mps
	for k in int(from.distance_to(to) / mps * 10.0):
		sight.look(from + way * k * 0.1, way, 0.1)
