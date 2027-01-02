# smoke: fixed-fps=60
extends SceneTree

# A ball that rolls into ring_tube_1 from the side or the front changes hands where the tube's wall holds the lens metres
# from its place outside. Over a way that long the lens walks:
# - with the look along the roll it never jumps against the ball after the change, in its own directions
# - with that look, and with one far to a side, the ball is hidden no longer than by a lens that jumps
# - a ball that rolls out and is hidden behind the wall does not make the lens jump either
# Not asked: with the look to a side the lens still jumps where the wall would hide the ball on its walk. The longest of
# those is printed.
# The way out is asked on both beats: pictures come 60 a second and physics ticks 90, so a ball can cross on either of
# two, and the way the lens then has to go is not the same.
# Plants: a lens that does not walk through the mouth steps by metres, and one that stays where it was leaves the ball
# hidden behind the wall. A lens that does not hurry after a hidden ball steps by metres on the way out.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Chase := preload("res://src/movement/chase_camera.gd")

const TUBE := "ring_tube_1"
const TILT := -0.3
const ASIDE := -120.0
const AIMS: Array[Vector3] = [Vector3(-39, -97, 367), Vector3(-45, -93, 373)]
const RIDES := 48
const RIDE_S := 2.5
# Its own number: the longest step found is 1.36 m, and a looser camera has to be red here.
const STEP_MOST := 1.5
const STEP_PLANT := 3.0
const HIDDEN_MORE := 2
const BEAT_WAIT := 20
# Balls that come out with the look about where a filmed run had turned it. Rows as _all_round's.
const OUT: Array[Array] = [[1, 10.0, 18.0, 26.0], [1, 10.0, 19.0, 26.0]]
const OUT_LOOK := 120.0
const CHANGED_LEAST := 20
# A ball that was just put down has its lens far behind.
const SETTLED := 25
const NEAR_CHANGE := 20


class JumpLens extends Chase:
	func _walk_through_mouth(_ball: Vector3) -> void:
		pass


class StuckLens extends Chase:
	func _walk_through_mouth(ball: Vector3) -> void:
		if _room_eye.is_finite() and _room_seam != Vector3.ZERO:
			cam.global_position = ball + cam.global_basis * _room_eye


# Goes to its new place at once when the ball would be hidden on the way, though not at the end of it.
class AtOnceLens extends Chase:
	func _walk_through_mouth(ball: Vector3) -> void:
		var goal := cam.global_position
		var in_sight := _sees(goal, ball)
		super(ball)
		if in_sight and not _sees(cam.global_position, ball):
			_occ.room_lags = false
			cam.global_position = goal


# Keeps the longest step of the lens against the ball after a change, and the longest run of pictures without the ball.
class Watch extends Node:
	var lens: Chase
	var target: Player
	var tube: WaterTube
	var ground: Callable
	var changes := 0
	var step := 0.0
	var where := ""
	var hidden := 0
	var _eye := Vector3.INF
	var _own := Vector3.INF
	var _held := false
	var _since := NEAR_CHANGE
	var _picture := 0
	var _blind := 0

	func _process(_delta: float) -> void:
		var ball: Vector3 = target.shown_position()
		lens.cam.current = true
		lens.set_room(tube if tube.has_lens(ball) else null)
		lens.frame_pod(ground, Callable(), _eye)
		_eye = lens.cam.global_position - ball
		var own := lens.cam.global_basis.inverse() * _eye
		var held := lens.room() != null
		_picture += 1
		_since += 1
		if held != _held:
			_since = 0
			changes += 1
		_held = held
		if _picture > SETTLED and _since < NEAR_CHANGE:
			if own.distance_to(_own) > step:
				step = own.distance_to(_own)
				where = "%s %s, %d pictures after" % [ball.round(), "in" if held else "out", _since]
			var line := PhysicsRayQueryParameters3D.create(ball, ball + _eye, 1)
			_blind = 0 if lens.get_world_3d().direct_space_state.intersect_ray(line).is_empty() else _blind + 1
			hidden = maxi(hidden, _blind)
		_own = own


var t := T.new("tube_side_lens_test")
var world: Node3D
var terrain: Terrain


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d: Dictionary) -> bool: return d["map"] == "park_sinkhole")})
	await terrain.build(world)
	terrain.use(1)
	var tube := WaterTube.new()
	world.add_child(tube)
	var rows: Array = terrain.map().get("contraptions")
	tube.plan(rows.filter(func(c: Dictionary) -> bool: return c["id"] == TUBE)[0], terrain.ground_callable(1))
	while not tube.planned():
		await physics_frame
	tube.build()
	await physics_frame
	var walks := func() -> Chase: return Chase.new()
	var jumps := func() -> Chase: return JumpLens.new()
	var walked := await _watch(tube, 0.0, walks)
	var jumped := await _watch(tube, 0.0, jumps)
	var changed := walked.filter(func(r: Dictionary) -> bool: return r.changes > 0)
	_check("many of the balls go in or out", changed.size() >= CHANGED_LEAST, "%d of %d" % [changed.size(), walked.size()])
	_check("the lens does not jump when it changes hands", _longest(walked).step <= STEP_MOST, str(_longest(walked)))
	_check("plant: without the walk it steps by metres", _longest(jumped).step >= STEP_PLANT, str(_longest(jumped)))
	_check("the walk hides no ball longer", _hidden_more(walked, jumped) <= HIDDEN_MORE, "%d pictures more" % _hidden_more(walked, jumped))
	var aside := await _watch(tube, ASIDE, walks)
	var aside_jumped := await _watch(tube, ASIDE, jumps)
	var aside_stuck := await _watch(tube, ASIDE, func() -> Chase: return StuckLens.new())
	print("not asked, look %d degrees to a side: %s" % [ASIDE, _longest(aside)])
	_check("nor with the look to a side", _hidden_more(aside, aside_jumped) <= HIDDEN_MORE, "%d pictures more" % _hidden_more(aside, aside_jumped))
	_check("plant: a lens that stays where it was does", _hidden_more(aside_stuck, aside_jumped) > HIDDEN_MORE, "%d pictures more" % _hidden_more(aside_stuck, aside_jumped))
	for beat in 2:
		var out := await _watch(tube, OUT_LOOK, walks, OUT, beat)
		var out_jumped := await _watch(tube, OUT_LOOK, jumps, OUT, beat)
		var out_at_once := await _watch(tube, OUT_LOOK, func() -> Chase: return AtOnceLens.new(), OUT, beat)
		var on := "beat %d: " % beat
		_check(on + "nor on the way out past the wall", _longest(out).step <= STEP_MOST, str(_longest(out)))
		_check(on + "and hides the ball no longer there", _hidden_more(out, out_jumped) <= HIDDEN_MORE, "%d pictures more" % _hidden_more(out, out_jumped))
		_check(on + "plant: a lens that goes at once does", out_at_once.all(func(r: Dictionary) -> bool: return r.step >= STEP_PLANT), str(out_at_once.map(func(r: Dictionary) -> float: return r.step)))
	quit(t.verdict())


func _check(label: String, ok: bool, detail: String) -> void:
	var _passed := t.check(label, ok, detail)


func _longest(rows: Array[Dictionary]) -> Dictionary:
	return rows.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return b if b.step > a.step else a)


func _hidden_more(rows: Array[Dictionary], than: Array[Dictionary]) -> int:
	var most := -1000
	for k in rows.size():
		most = maxi(most, int(rows[k].hidden) - int(than[k].hidden))
	return most


# A start: the aim, the way in twelfths of a turn, the metres before the aim and the speed.
func _all_round() -> Array[Array]:
	var starts: Array[Array] = []
	for k: int in RIDES:
		starts.append([k % 2, floorf(k * 0.5) * 0.5, 14.0 + 3.0 * (k % 5), 20.0 + 6.0 * (k % 3)])
	return starts


# A beat of 0 or 1 puts the balls down on that one of the two, -1 wherever the clock stands.
func _watch(tube: WaterTube, look: float, make: Callable, starts := _all_round(), beat := -1) -> Array[Dictionary]:
	var rides: Array[Dictionary] = []
	if beat >= 0:
		# Frames take two ticks and one tick in turn.
		await process_frame
		var ticks := -1
		var waited := 0
		while ticks != beat + 1:
			if waited > BEAT_WAIT:
				_check("beat %d comes" % beat, false, "not in %d pictures: start it with --fixed-fps 60" % BEAT_WAIT)
				break
			waited += 1
			var before := Engine.get_physics_frames()
			await process_frame
			ticks = Engine.get_physics_frames() - before
	for k: int in starts.size():
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * float(starts[k][1]) / 12.0)
		var from := AIMS[int(starts[k][0])] - way * float(starts[k][2]) + Vector3.UP * 4.0
		var events := Events.new()
		world.add_child(events)
		var ball := Player.new()
		world.add_child(ball)
		ball.setup(Tuning.new(), events, from)
		ball.source = Intent.Scripted.new()
		ball.set_process(false)
		ball.reset_to(from, way * float(starts[k][3]))
		ball.body().collision_layer = 0
		var lens: Chase = make.call()
		world.add_child(lens)
		lens.setup(ball, Tuning.new())
		lens.snap(way.rotated(Vector3.UP, deg_to_rad(look)), TILT)
		var watch := Watch.new()
		watch.lens = lens
		watch.target = ball
		watch.tube = tube
		watch.ground = terrain.floor_height
		world.add_child(watch)
		rides.append({"k": k, "ball": ball, "events": events, "watch": watch})
	for tick in int(RIDE_S * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			var ball: Player = ride.ball
			var at := ball.ball_position()
			ball.add_external_accel(tube.push(at, ball.state.velocity) + tube.steer(at, ball.state.velocity, ball.held_heading()))
			if tube.steers(at):
				ball.steered_by_ground()
	var out: Array[Dictionary] = []
	for ride in rides:
		var watch: Watch = ride.watch
		out.append({"k": ride.k, "changes": watch.changes, "step": snappedf(watch.step, 0.01), "where": watch.where, "hidden": watch.hidden})
		watch.lens.free()
		watch.free()
		var ball: Player = ride.ball
		var events: Events = ride.events
		ball.queue_free()
		events.queue_free()
	await physics_frame
	return out
