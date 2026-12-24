# smoke: timeout=240s (the real Pit, headless)
extends SceneTree

# The haul skip's place in the real Pit (assets/park/park_pit/sites.json), stepped by hand: a ball far to
# the side does not start its fight, one that stands off its floor gets no mark, no piece and no rush, and
# neither it nor its lane ever leaves that floor.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")

const HZ := 90
const SPILLS_OVER := 0.6
const CLEAR_M := 25.0
# The ball's way through the machines on the east side of the floor.
const RUN := [Vector2(130, 60), Vector2(130, 119), Vector2(100, 119), Vector2(119, 145), Vector2(88, 152), Vector2(66, 205), Vector2(52, 240)]

var t := T.new("rogue_pit_floor_test")
var game
var row := {}


func _initialize() -> void:
	await _open()
	row = RogueDirector.read_sites("park_pit").rogue_places[0]
	_row_is_clear()
	_starts()
	_leaves_alone("in the machines' run", Vector2(66, 205), Vector3.ZERO)
	_leaves_alone("driving through the machines' run", Vector2(66, 205), Vector3(-6, 0, 14))
	_leaves_alone("just off its floor", Vector2(28, 150), Vector3.ZERO)
	_leaves_alone("a run-up off its floor", Vector2(37, 150), Vector3.ZERO)
	_keeps_in()
	_holds_the_hoist()
	game.free()
	quit(t.verdict())


func _open() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break


func _rogue(at: Vector2) -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_skip", game.ctx.terrain.drop_point(at.x, at.y, 2.6))
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.take_place(row)
	return rogue


func _step(rogue: Node3D, ball: Vector2, velocity := Vector3.ZERO) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(ball.x, ball.y, 1.05), velocity)
	rogue.step_sim(1.0 / HZ)
	for thing in rogue.things():
		thing.step_sim(1.0 / HZ)


func _forget(rogue: Node3D) -> void:
	for thing in rogue.things():
		thing.free()
	rogue.free()


func _to_run(at: Vector2) -> float:
	var least := INF
	for i in RUN.size() - 1:
		least = minf(least, at.distance_to(Geometry2D.get_closest_point_to_segment(at, RUN[i], RUN[i + 1])))
	return least


func _row_is_clear() -> void:
	var least := INF
	for x in row.keeps_x:
		for z in [row.starts_past_z, row.ends_past_z]:
			least = minf(least, _to_run(Vector2(x, z)))
	t.check("its floor lies clear of the machines' run", least >= CLEAR_M + 10.0, "%.0f m at the nearest corner" % least)


func _starts() -> void:
	var rogue := _rogue(Vector2(row.runs_to[0], row.runs_to[1]))
	for i in 2 * HZ:
		_step(rogue, Vector2(100, 119), Vector3(0, 0, 10))
	t.check("a ball at (100, 119) does not start it", not rogue.started)
	for i in HZ:
		_step(rogue, Vector2(0, 119), Vector3(0, 0, 10))
	t.check("one on its floor does", rogue.started)
	_forget(rogue)


func _leaves_alone(where: String, spot: Vector2, velocity: Vector3) -> void:
	var rogue := _rogue(Vector2(0, 160))
	rogue.begin_act(rogue.Act.RUN)
	var marks := 0
	var widest := -INF
	for i in 12 * HZ:
		_step(rogue, spot, velocity)
		marks += 1 if rogue.telegraph() != null else 0
		widest = maxf(widest, rogue.global_position.x)
	t.check("a ball %s gets no mark, no piece and no rush" % where, marks == 0 and rogue.lying() == 0 and rogue.attacks == 0, "%d ticks of a mark, %d pieces" % [marks, rogue.lying()])
	t.check("and it stays on its floor", widest <= float(row.keeps_x[1]) + SPILLS_OVER, "x %.1f at the most" % widest)
	if velocity == Vector3.ZERO:
		var to: Vector3 = (game.player.ball_position() - rogue.global_position) * Vector3(1, 0, 1)
		t.check("it waits at the edge, turned to the ball", Vector2(rogue.velocity.x, rogue.velocity.z).length() < 0.5 and (-rogue.global_basis.z).dot(to.normalized()) > 0.95, "%.1f m off, %.1f m/s" % [to.length(), Vector2(rogue.velocity.x, rogue.velocity.z).length()])
	var waited := 0
	while rogue.telegraph() == null and waited < 12 * HZ:
		_step(rogue, Vector2(5, 150))
		waited += 1
	t.check("it fights on as soon as the ball is back", waited <= 6 * HZ, "a mark after %.1f s" % (float(waited) / HZ))
	_forget(rogue)


# Just off its floor the ball has left it after 5 s, and it holds the hoist back no longer. Back sooner, the
# fight goes on, and so does the time it may hold it.
func _holds_the_hoist() -> void:
	var rogue := _rogue(Vector2(0, 150))
	rogue.begin_act(rogue.Act.RUN)
	rogue.holds_warden()
	for i in 4 * HZ:
		_step(rogue, Vector2(28, 150))
	var before: float = rogue.held_s
	var holds: bool = rogue.holds_warden()
	for i in HZ:
		_step(rogue, Vector2(5, 150))
	t.check("a ball back on its floor after 4 s finds the hoist still held, on the same clock", holds and rogue.holds_warden() and before > 3.9 and rogue.held_s > before + 0.9, "%.1f s, then %.1f s" % [before, rogue.held_s])
	var left := 0
	while rogue.holds_warden() and left < 10 * HZ:
		_step(rogue, Vector2(28, 150))
		left += 1
	t.check("one that stays off it is let go after 5 s", absf(float(left) / HZ - 5.0) < 0.1, "%.2f s" % (float(left) / HZ))
	_forget(rogue)


# The ball stands on the floor, close to its edge.
func _keeps_in() -> void:
	var rogue := _rogue(Vector2(0, 150))
	rogue.begin_act(rogue.Act.RUN)
	var out := -INF
	var lanes := 0
	var blows := []
	rogue.hit_player.connect(func(_amount: float, _shove: Vector3): blows.append(true))
	for i in 25 * HZ:
		_step(rogue, Vector2(16, 150))
		out = maxf(out, rogue.global_position.x)
		var mark = rogue.telegraph()
		if mark != null and rogue.act == rogue.Act.SEES:
			lanes += 1
			out = maxf(out, mark.center.x + mark.dir.x * mark.length)
	t.check("neither it nor its lane leaves the floor", lanes > 0 and out <= float(row.keeps_x[1]) + SPILLS_OVER, "x %.1f at the most" % out)
	t.check("and a ball that stands there is hit all the same", blows.size() >= 3, "%d times in 25 s" % blows.size())
	_forget(rogue)
