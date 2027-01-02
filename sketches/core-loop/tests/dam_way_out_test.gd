# smoke: solo fixed-fps=15 timeout=240s
extends SceneTree
# guards: src/presentation/pipe_look.gd dress _sinks

# The return wall of the Dam's yard serves the fight. As the Warden falls it sinks, so that a ball that rolls through the
# arch behind it keeps its speed, and a ball that lay on it or beside it is left to its own weight.
# PLANT --plant-stays -> [60 Hz: a ball that takes the arch at once keeps its speed], [90 Hz: a ball that takes the arch at once keeps its speed], [120 Hz: a ball that takes the arch at once keeps its speed]: the wall stands again
# PLANT --plant-hangs -> [the dust of the wall lies on the yard's ground]: one of its points hangs in the air
const Game := preload("res://src/game.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const Intent := preload("res://src/movement/intent.gd")
const SinkDust := preload("res://src/presentation/sink_dust.gd")
const T := preload("res://tests/support/t.gd")
const WALL := "return_wall"
# Through the left arch, from 14 m before the place where the wall crossed the way.
const FROM := Vector2(-22.0, 592.0)
const TO := Vector2(-13.0, 566.0)
# On open ground a ball this fast slows to 18.5 m/s along the way, so the 0.9 below leaves a wall no more than 5 %.
const MPS := 19.9
# No push of a fall or a slope is stronger than this, in m/s2.
const WEIGHT := 40.0
# The wall is drawn this high, and a ball 5 m before it is there after this long.
const DRAWN_M := 9.6
const NEAR_S := 5.0 / MPS
const DUST_OFF_M := 0.15
const DUST_GAP_M := 1.5
var t := T.new("dam_way_out_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _begin(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	game.ctx.given.begin()
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _ticks(3)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _row() -> Dictionary:
	return game.world.pipe_works.plan()[0].filter(func(row: Dictionary) -> bool: return row["id"] == WALL)[0]


func _win() -> void:
	game.flow.unseal()
	if T.plant_active("--plant-stays"):
		var works := PipeWorks.new()
		game.add_child(works)
		works.build([_row()], game.player, game.run, Callable(game.ctx.terrain, "height"))


# The highest place of the wall a ball can lie at, and one on the ground right beside it.
func _beside(aside: float) -> Vector3:
	var path: Array = PipeSweep.frames(_row())
	@warning_ignore("integer_division")
	var frame = path[path.size() / 2]
	var out: Vector3 = frame.up
	out.y = 0.0
	var at: Vector3 = frame.at + out.normalized() * aside
	return game.ctx.terrain.drop_point(at.x, at.z, 1.05)


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	_leaves_dust()
	for hz: int in [60, 90, 120]:
		await _rolls_out(hz)
		await _lies(hz)
	game.free()
	quit(t.verdict())


# The yard is not flat: its dust lies on the ground between the corners of the wall too.
func _leaves_dust() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	var foot := SinkDust.foot(_row(), game.ctx.terrain.height)
	if T.plant_active("--plant-hangs"):
		foot[foot.size() - 3].y += 0.5
	var off := 0.0
	var gap := 0.0
	for i in foot.size():
		off = maxf(off, absf(foot[i].y - game.ctx.terrain.height(foot[i].x, foot[i].z)))
		gap = maxf(gap, foot[i].distance_to(foot[maxi(i - 1, 0)]))
	t.check("the dust of the wall lies on the yard's ground", off <= DUST_OFF_M, "%.2f m off" % off)
	t.check("and leaves no gap", gap <= DUST_GAP_M, "%.1f m" % gap)


func _rolls_out(hz: int) -> void:
	await _begin(hz)
	t.check("%d Hz: in the fight the wall stands" % hz, game.world.pipe_works.stands(WALL))
	var drawn: Node3D = game.world.pipe_works.get_node("PipeLook/" + WALL)
	var stood := drawn.position.y
	_win()
	# At once, before the wreck lies.
	var way := (TO - FROM).normalized()
	game.player.reset_to(game.ctx.terrain.drop_point(FROM.x, FROM.y, 1.05), Vector3(way.x, 0.0, way.y) * MPS)
	var slowest := INF
	var sunk := 0.0
	for i in int(1.6 * hz):
		await physics_frame
		if i == int(NEAR_S * hz):
			sunk = stood - drawn.position.y if is_instance_valid(drawn) else INF
		slowest = minf(slowest, game.player.planar_velocity().length())
	t.check("%d Hz: a ball that takes the arch at once keeps its speed" % hz, slowest >= MPS * 0.9, "%.1f of %.1f m/s" % [slowest, MPS])
	t.check("%d Hz: a ball that was 5 m away meets no drawn wall" % hz, sunk >= DRAWN_M, "%.1f m down" % sunk)
	await _ticks(hz)
	t.check("%d Hz: soon nothing of the wall is drawn either" % hz, not game.world.pipe_works.has_node("PipeLook/" + WALL))


func _lies(hz: int) -> void:
	for aside: float in [0.0, 3.0, -3.0]:
		await _begin(hz)
		game.player.reset_to(_beside(aside))
		if aside == 0.0:
			game.player.reset_to(_beside(0.0) + Vector3.UP * 6.0)
		await _ticks(hz)
		_win()
		var last: Vector3 = game.player.state.velocity
		var push := 0.0
		var low := INF
		for i in 2 * hz:
			await physics_frame
			var ball: Vector3 = game.player.shown_position()
			var now: Vector3 = game.player.state.velocity
			push = maxf(push, now.length() * hz - last.length() * hz)
			last = now
			low = minf(low, ball.y - game.ctx.terrain.height(ball.x, ball.z))
		t.check("%d Hz, %.0f m beside it: it gains no more than its own weight gives it" % [hz, aside], push <= WEIGHT, "%.1f m/s2" % push)
		t.check("%d Hz, %.0f m beside it: nor buried" % [hz, aside], low > 0.5, "%.2f m" % low)
