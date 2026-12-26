# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_rig.gd"

# The posts of the Pit's swing frames (src/presentation/swing_frame.gd): a ball goes through one exactly as if it were not
# there, fast and slowly, and what it met flies apart. The frame leans on the other post with its solid. Without both the
# beam comes down, but not while somebody hangs from it, and a stage entered again has the frame standing.
# PLANT --plant-solid -> [a ball goes through a post as if it were not there]
# PLANT --plant-drops -> [the beam holds while somebody hangs from it]
# PLANT --plant-stiff -> [the solid of the beam leans with it]

const SwingFrame := preload("res://src/presentation/swing_frame.gd")

const PlayerBall := preload("res://src/movement/player_ball.gd")

const PIT := 3
const FROM_M := 12.0
const RATES := [60, 90, 120]
const SPEEDS := [40.0, 5.0]

var _hz := 90


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("swing_frame_test")
	for hz: int in RATES:
		_hz = hz
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			await _through(speed)
	Engine.physics_ticks_per_second = 90
	await _comes_down()
	g.free()
	quit(t.verdict())


func _frame() -> SwingFrame:
	return g.ctx.terrain.geometry_root(PIT).get_node("DigScenery/PitSwingGantries/swing_floor_approach")


func _foot(frame: SwingFrame, side: int) -> Vector3:
	var at := frame.global_transform * Vector3(SwingFrame.SIDES[side] * 11.5, 0.0, 0.0)
	at.y = g.ctx.terrain.floor_height(at.x, at.z)
	return at


# The path of a ball that rolls at the frame's left post.
func _roll(speed: float) -> Array:
	var foot := _foot(_frame(), 0)
	var from := foot + Vector3.BACK * FROM_M
	from.y = g.ctx.terrain.floor_height(from.x, from.z) + 1.2
	g.player.reset_to(from, Vector3.FORWARD * speed)
	var path := []
	for i in int(1.5 * FROM_M / speed * _hz):
		g.run.hp = 1000.0
		await physics_frame
		path.append([g.player.ball_position(), g.player.state.velocity])
	return path


func _through(speed: float) -> void:
	var name := "%.0f m/s, %d Hz: " % [speed, _hz]
	await _enter(PIT, true)
	for high: bool in [false, true]:
		g.ctx.destructibles.settle_broken(_frame().post_id(0, high))
	var open := await _roll(speed)
	await _enter(PIT, true)
	var frame := _frame()
	var low := frame.post_id(0, false)
	t.eq("the frame stands when a stage begins", [g.ctx.destructibles.state_of(low), frame.state, frame.shown().size()], ["intact", SwingFrame.STANDS, 2])
	if T.plant_active("--plant-solid"):
		_wall(frame)
	var path := await _roll(speed)
	var off := range(open.size()).map(func(i): return open[i][0].distance_to(path[i][0]))
	var slower := range(open.size()).map(func(i): return open[i][1].distance_to(path[i][1]))
	t.check("a ball goes through a post as if it were not there", off.max() < 0.01 and slower.max() < 0.05,
		name + "%.3f m and %.3f m/s apart" % [off.max(), slower.max()])
	var foot := _foot(frame, 0)
	var near := path.map(func(tick): return Vector2(tick[0].x - foot.x, tick[0].z - foot.z).length())
	t.check("the ball met the middle of the post", near.min() < 1.0, name + "%.2f m" % near.min())
	t.eq("what it met flies apart", g.ctx.destructibles.state_of(low), "shattered")
	t.check("a hook over the post is no part of what breaks", not g.ctx.destructibles.contains_point(frame.post_id(1, true), frame.global_transform * Vector3(11.5, 17.85, 0.0), PlayerBall.SHATTER_MARGIN))
	t.eq("the other post still stands", g.ctx.destructibles.state_of(frame.post_id(1, false)), "intact")
	t.eq("the frame leans on it", frame.state, SwingFrame.LEANS)


func _wall(frame: SwingFrame) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.8, 9.0, 1.8)
	body.add_child(shape)
	body.position = Vector3(-11.5, 4.5, 0.0)
	frame.add_child(body)
	g.events.stage_entered.connect(func(_stage: int, _retry: bool): body.queue_free(), CONNECT_ONE_SHOT)


func _comes_down() -> void:
	await _enter(PIT, true)
	var frame := _frame()
	var pieces = g.ctx.destructibles
	var body: StaticBody3D = g.ctx.terrain.geometry_root(PIT).get_node("PitSwingFrames/" + frame.name)
	var beside := _foot(frame, 1) + Vector3(0.0, 1.2, 25.0)
	beside.y = g.ctx.terrain.floor_height(beside.x, beside.z) + 1.2
	pieces.hit_piece(frame.post_id(0, false), "ram", 0.0, _foot(frame, 0), Vector3.FORWARD, 20.0)
	await _hold(beside, 90, 1.0, func(): return false)
	if T.plant_active("--plant-stiff"):
		body.transform = frame.transform
	var beam: Node3D = frame.shown().filter(func(part: Node3D) -> bool: return part.get_parent() != frame)[0]
	var end := Vector3(-13.0, 19.0, 0.0)
	var drawn := beam.global_transform * end
	t.check("the open end of the beam sinks a little", (frame.global_transform * end).y - drawn.y > 0.8, str(drawn))
	t.check("the solid of the beam leans with it", drawn.distance_to(body.global_transform * end) < 0.05, "%.2f m" % drawn.distance_to(body.global_transform * end))
	t.check("the lower post is gone and the upper one hangs", frame.shown().size() == 5 + _flying(frame), str(frame.shown()))

	var kit = g.player.kit
	kit.hooked = not T.plant_active("--plant-drops")
	kit.anchor = body.global_transform * Vector3(11.5, 17.8, 0.0)
	pieces.hit_piece(frame.post_id(1, true), "ram", 0.0, _foot(frame, 1) + Vector3.UP * 16.0, Vector3.FORWARD, 20.0)
	t.eq("a rope over a post is not let go when it breaks", kit.hooked, not T.plant_active("--plant-drops"))
	for i in 30:
		await physics_frame
	t.eq("the beam holds while somebody hangs from it", [frame.state, body.collision_layer], [SwingFrame.LEANS, 1])
	kit.hooked = false
	var took := await _hold(beside, 90, 3.0, func(): return frame.state == SwingFrame.DOWN)
	t.check("without both posts it comes down", took > 0.8 and took < 1.8, "%.2f s" % took)
	t.eq("and is heard and seen to break", pieces.state_of(frame.name + "_beam"), "shattered")
	t.eq("and holds no hook any more", body.collision_layer, 0)
	await _hold(beside, 90, SwingFrame.FLY_S + 0.5, func(): return false)
	t.eq("only the post nobody met is left", frame.shown().size(), 1)
	t.eq("and it still breaks", pieces.state_of(frame.post_id(1, false)), "intact")

	await _enter(PIT, true)
	t.eq("a stage entered again has the frame standing", [_frame().state, _frame().shown().size(), body.collision_layer, body.transform == _frame().transform],
		[SwingFrame.STANDS, 2, 1, true])
	t.check("with every post", [0, 1].all(func(side: int) -> bool: return [false, true].all(func(high: bool) -> bool:
		return g.ctx.destructibles.state_of(_frame().post_id(side, high)) == "intact")))


func _flying(frame: SwingFrame) -> int:
	return frame.shown().filter(func(part: Node3D) -> bool: return part.top_level).size()
