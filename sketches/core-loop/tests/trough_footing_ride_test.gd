# smoke: solo timeout=600s (the ball's speed is read tick by tick)
extends SceneTree

# PLANT --plant-blocks -> [span 1 at 25 m/s: the ball keeps its speed]
# The real ball rolls across the blocks under the Flume's trough after a span and its legs are down, from both sides, at 15
# and at 25 m/s. In every span it is the block on the evenest ground with a clear way. Then along the Flume's
# first trough, between the pairs of legs on the evenest ground, where a sill lay across the ball's way.
# (a) in no single step does it lose more than 5 % of its speed;
# (b) nor in all, without what the slope itself takes, and the block does not throw it off the ground.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SEED := 31
const SPEEDS: Array[float] = [15.0, 25.0]
const KEEPS := 0.95
const THROWN_MPS := 2.0
const RUN_M := 10.0
const NEAR_M := 2.6
const PAST_M := 3.0
const UNEVEN_M := 0.6
const FALL_S := 9.0
const RIDE_S := 3.0
const SPANS_LEAST := 3
# The last corners of a drawn block are its top.
const BLOCK_VERTS := 36
const TOP_VERTS := 6
const PAIRS := 3
const AWAY := Vector3(230.0, 1.05, 480.0)
# A block as it was: this high out of the ground, and solid.
const OLD_BLOCK_M := Vector3(1.8, 0.55, 1.7)
const OLD_SILL_M := Vector3(1.4, 0.68, 17.6)

var _game
var _course
var _t := preload("res://tests/support/t.gd").new("trough_footing_ride_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await _boot()
	var trough = _course.trough
	var spans := range(trough.spans.size()).filter(func(i: int) -> bool: return i != trough.break_span and i != trough.break_span - 1)
	for i: int in spans:
		_course.bring_down(i)
	for tick in int(FALL_S * Engine.physics_ticks_per_second):
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame
	var ridden := 0
	for i: int in spans:
		var block := _evenest(i)
		if block.is_empty():
			print("span %d: no block with a clear way on even ground" % (i + 1))
			continue
		ridden += 1
		await _both_ways("span %d" % (i + 1), "a footing", block, OLD_BLOCK_M)
	_t.check("at least %d spans have such a block" % SPANS_LEAST, ridden >= SPANS_LEAST, "%d" % ridden)
	var pairs := _even_pairs()
	for i in pairs.size():
		await _both_ways("first trough, pair %d" % (i + 1), "the ground between two legs", pairs[i], OLD_SILL_M)
	_t.check("the first trough has %d pairs of legs to ride through" % PAIRS, pairs.size() == PAIRS, "%d" % pairs.size())
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _both_ways(label: String, over: String, block: Dictionary, old: Vector3) -> void:
	if "--plant-blocks" in OS.get_cmdline_user_args():
		await _plant(block, old)
	for mps: float in SPEEDS:
		var said := []
		var good := true
		for way: Vector3 in [block.side, -block.side]:
			var ride: Dictionary = await _across(block.foot, way, mps)
			good = good and ride.step >= KEEPS and ride.all >= KEEPS and ride.thrown <= THROWN_MPS and ride.past >= PAST_M
			said.append("worst step keeps %.1f %%, all in all %.1f %%, off the ground at %.1f m/s, %.1f m past" % [ride.step * 100.0, ride.all * 100.0, ride.thrown, ride.past])
		_t.check("%s at %.0f m/s: the ball keeps its speed across %s" % [label, mps, over], good, "at (%.0f, %.0f): %s" % [block.foot.x, block.foot.z, " | ".join(said)])


# The places in the middle between two legs, evenest first, and the way along the trough there.
func _even_pairs() -> Array:
	var out := []
	for stand: Dictionary in _game.ctx.root.get_node("FlumeChute").stands:
		var middle: Vector3 = stand.place.origin
		var foot := Vector3(middle.x, _high(middle), middle.z)
		var way: Vector3 = stand.side.cross(Vector3.UP).normalized()
		var uneven := _uneven(foot, way)
		if uneven < UNEVEN_M and _clear(foot, way) and _clear(foot, -way):
			out.append({"foot": foot, "side": way, "uneven": uneven})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.uneven < b.uneven)
	return out.slice(0, PAIRS)


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	_course = _game.world.activities.site("surge_run").course
	while not _course.ready_to_ride():
		await physics_frame


# Its place and the way across the trough there, or nothing.
func _evenest(i: int) -> Dictionary:
	var out := {}
	var least := UNEVEN_M
	var view := _course.get_node_or_null("Footings_Span%d" % (i + 1)) as MeshInstance3D
	if view == null:
		return out
	for s in view.mesh.get_surface_count():
		if view.mesh.surface_get_name(s) != "stone":
			continue
		var drawn: PackedVector3Array = view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for first in range(0, drawn.size(), BLOCK_VERTS):
			var middle := Vector3.ZERO
			for k in TOP_VERTS:
				middle += view.global_transform * drawn[first + BLOCK_VERTS - 1 - k] / TOP_VERTS
			var foot := Vector3(middle.x, _high(middle), middle.z)
			var line = _course.trough.line
			var side: Vector3 = (line.side(line.locate(foot).x) * Vector3(1.0, 0.0, 1.0)).normalized()
			var uneven := _uneven(foot, side)
			if uneven < least and _clear(foot, side) and _clear(foot, -side):
				least = uneven
				out = {"foot": foot, "side": side}
	return out


# How far the ground leaves a straight line near the block, or a third of how far it climbs, whichever is more.
func _uneven(foot: Vector3, way: Vector3) -> float:
	var a := _high(foot - way * 5.0)
	var b := _high(foot + way * 5.0)
	var worst := absf(b - a) / 3.0
	for k in 21:
		worst = maxf(worst, absf(_high(foot + way * (k * 0.5 - 5.0)) - lerpf(a, b, k / 20.0)))
	return worst


# Nothing but the ground and the blocks touches a ball on this way.
func _clear(foot: Vector3, way: Vector3) -> bool:
	var ask := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS * 0.95
	ask.shape = ball
	for k in int((RUN_M + PAST_M * 2.0) * 2.0):
		ask.transform.origin = _on_ground(foot + way * (k * 0.5 - RUN_M)) + Vector3.UP * 0.1
		for hit: Dictionary in _game.player.get_world_3d().direct_space_state.intersect_shape(ask, 8):
			var title := String(hit.collider.name)
			if not title.begins_with("Tile") and not title.begins_with("Footings") and hit.collider != _game.player.body():
				return false
	return true


func _across(foot: Vector3, way: Vector3, mps: float) -> Dictionary:
	var start := _on_ground(foot - way * RUN_M)
	var heading := (_on_ground(foot - way * (RUN_M - 1.0)) - start).normalized()
	for k in 3:
		_game.player.reset_to(start, Vector3.ZERO)
		await physics_frame
	_game.player.reset_to(start, heading * mps)
	var out := {"step": 1.0, "all": 0.0, "thrown": 0.0, "past": -RUN_M}
	var was := 0.0
	var came := 0.0
	var energy := 0.0
	for tick in int(RIDE_S * Engine.physics_ticks_per_second):
		for enemy in get_nodes_in_group("enemy"):
			enemy.queue_free()
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var velocity: Vector3 = _game.player.state.velocity
		var speed := velocity.length()
		var holds: float = speed * speed + 2.0 * _game.player.tuning.f("gravity") * ball.y
		out.past = (ball - foot).dot(way)
		if out.past < -NEAR_M:
			came = speed
			energy = holds
		else:
			out.step = minf(out.step, speed / maxf(was, 0.1))
			out.thrown = maxf(out.thrown, velocity.dot(_up(ball)))
			out.all = sqrt(maxf(came * came + holds - energy, 0.0)) / maxf(came, 0.1)
		was = speed
		if out.past > PAST_M:
			break
	return out


func _plant(block: Dictionary, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Footings_Planted"
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	_course.add_child(body)
	body.global_transform = Transform3D(Basis(block.side, Vector3.UP, block.side.cross(Vector3.UP)), block.foot + Vector3.UP * size.y * 0.5)
	await physics_frame


func _high(at: Vector3) -> float:
	return _game.ctx.terrain.height(at.x, at.z)


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _high(at) + Tuning.RADIUS + 0.05, at.z)


func _up(at: Vector3) -> Vector3:
	return Vector3(_high(at + Vector3.LEFT * 0.5) - _high(at + Vector3.RIGHT * 0.5), 1.0, _high(at + Vector3.FORWARD * 0.5) - _high(at + Vector3.BACK * 0.5)).normalized()
