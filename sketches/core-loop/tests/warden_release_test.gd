# smoke: fixed-fps=15 (every wait is counted in physics frames; none reads the wall clock)
extends SceneTree

# Two of three jobs wake the Warden and its yard brings it down (src/world/warden_release.gd), played on the test park
# in the place of stage 2. Asleep it hangs out of reach and is no part of the fight: a ball that comes too early at
# 48 m/s rolls through the yard exactly as it does with no Warden there. Any two jobs wake it, in any order, each by
# any of its ways; each sets its own outlet running and pays. Awake it lights up and turns to the ball, and hangs for
# as long as the ball stays out of the yard. Then it comes down, at the same pace at 60, 90 and 120 Hz and never onto a
# ball: it stops close above one that rests there, shows its place on the ground, gives way to one that comes back, and
# lands when the ball has gone. The third job still counts after the fight, a stage entered again starts dry, and a park without the row has
# its Warden as ever.
# Evidence limit: the rules and the wiring, on grey stand-ins. How it reads from far off is for a drawn run.

const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const WardenRelease := preload("res://src/world/warden_release.gd")

const STAGE := 2
const EARLY_MPS := 48.0

var t: T
var g
var hurt := 0


func _initialize() -> void:
	t = T.new("warden_release_test")
	if t.refused:
		return
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	seed(5)
	_rows()
	_lines()
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.terrain.maps[STAGE - 1] = ParkMap.new()
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.events.player_hit.connect(func(_amount: float, _source: String): hurt += 1)
	await physics_frame
	await _enter(1)
	# Every script is loaded now: tools/stay_faults.mjs takes a planted fault out again at this line.
	print("READY")
	t.check("a park without the row has its Warden in the fight", _work() == null and not g.flow.warden_held() and not g.world.warden_asleep()
		and g.flow.warden.is_in_group("enemy") and g.flow.warden.collision_layer != 0)
	await _early()
	await _marker()
	await _any_two()
	await _elsewhere()
	await _down()
	await _under()
	await _after()
	g.free()
	quit(t.verdict())


func _enter(stage: int, live := true) -> void:
	g.ctx.calm = not live
	g.flow.enter_stage(stage, Vector3.ZERO, true)
	g.ctx.calm = true
	for i in 3:
		await physics_frame


func _wait(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame


# The game's own tick rate is the project's to choose, so every wait here is in seconds.
func _ticks(seconds: float) -> int:
	return ceili(seconds * Engine.physics_ticks_per_second)


func _work() -> Node3D:
	for child in g.world.get_children():
		if child is WardenRelease and not child.is_queued_for_deletion():
			return child
	return null


func _rows() -> void:
	var park: Dictionary = ParkSchema.read_file(ParkMap.FIXTURE).data
	t.eq("the test park loads clean", ParkSchema.describe(ParkSchema.validate(park)), "")
	for plant in [
		["more jobs than there are", "release", "range", func(p): p.release.need = 4],
		["no job at all", "release", "range", func(p): p.release.need = 0],
		["a yard without the stand", "release", "yard", func(p): p.release.yard = [200, 0, 10, 10]],
		["a Warden in reach", "release", "reach", func(p): p.release.hang[1] = 40],
		["a Warden that drops at once", "release", "range", func(p): p.release.down_s = 0],
		["jobs that bring nobody", "release", "missing", func(p): p.erase("release")],
		["a job nobody can do", "drums", "missing", func(p): p.job_rows[0].ways = []],
		["a piece that is not there", "drums", "reference", func(p): p.job_rows[0].ways[0].id = "nothing"],
		["a wheel that is not there", "wheel", "reference", func(p): p.job_rows[2].ways[0].id = "tube_wall"],
		["a line with one end", "channel", "range", func(p): p.job_rows[1].ways[0].to = p.job_rows[1].ways[0].from],
		["a way nobody knows", "wheel", "enum", func(p): p.job_rows[2].ways[0].on = "wish"],
	]:
		var bad: Dictionary = park.duplicate(true)
		plant[3].call(bad)
		t.check("%s fails as %s" % [plant[0], plant[2]],
			ParkSchema.validate(bad).any(func(e): return e.id == plant[1] and e.rule == plant[2]))


func _lines() -> void:
	var way := {"from": [0, 10, -5], "to": [0, 10, 5], "high_m": 6}
	var step := EARLY_MPS / 60.0
	t.check("a ball at 48 m/s cannot slip through between two ticks", WardenRelease.passed(way, Vector3(-step * 0.5, 11, 0), Vector3(step * 0.5, 11, 0)))
	t.check("over it is not through it", not WardenRelease.passed(way, Vector3(-1, 17, 0), Vector3(1, 17, 0)))
	t.check("under its floor is not through it", not WardenRelease.passed(way, Vector3(-1, 7, 0), Vector3(1, 7, 0)))
	t.check("beside it is not through it", not WardenRelease.passed(way, Vector3(-1, 11, 6), Vector3(1, 11, 6)))


# Roll into the yard at speed from its open side and note where the ball is on every tick.
func _roll_in(live: bool, seconds := 1.5) -> Array:
	await _enter(STAGE, live)
	_send_in()
	var path := []
	for i in _ticks(seconds):
		await physics_frame
		path.append(g.player.ball_position())
	return path


func _send_in() -> void:
	var at: Vector3 = g.ctx.terrain.beacon_point(STAGE)
	var from := Vector3(at.x, 0.0, at.z - 60.0)
	from.y = g.ctx.terrain.height(from.x, from.z) + 1.2
	g.player.reset_to(from, Vector3(0, 0, EARLY_MPS))


func _early() -> void:
	var open: Array = await _roll_in(false)
	hurt = 0
	var early: Array = await _roll_in(true)
	var off := range(open.size()).map(func(i): return open[i].distance_to(early[i]))
	t.check("too early at 48 m/s the yard is as open as with no Warden at all", off.max() < 0.02, "%.3f m apart" % off.max())
	t.check("and the ball crossed the yard", open[0].z < 520.0 and early.any(func(p): return p.z > 570.0), str(early[-1]))
	var warden = g.flow.warden
	t.check("nothing woke and nothing hit", not g.flow.engaged() and hurt == 0 and g.flow.warden_integrity() == 1.0)
	t.eq("the Warden hangs where the row says", warden.global_position, Vector3(0, 92, 590))
	t.check("and is no part of the fight", not warden.is_in_group("enemy") and warden.collision_layer == 0
		and g.ctx.spawner.nearest_enemy(warden.global_position, 5.0) == null)
	_shell(warden)
	t.check("nothing of the outlets is solid", _work().find_children("*", "CollisionObject3D", true, false).is_empty())


# A body the Warden carries, as the one that keeps the camera out of it, goes aside and comes back with it.
func _shell(warden: Node3D) -> void:
	var left := warden.find_children("*", "CollisionObject3D", true, false).filter(func(body): return body.collision_layer != 0)
	t.eq("no body it carries is left standing for the camera", left.size(), 0)
	g.ctx.spawner.bring_back(warden)
	var shell := ChaseCamera.camera_body()
	warden.add_child(shell)
	g.ctx.spawner.set_aside(warden)
	t.eq("a sleeping Warden does not hold the camera off", shell.collision_layer, 0)
	g.ctx.spawner.bring_back(warden)
	t.eq("a waking one does again", shell.collision_layer, ChaseCamera.CAMERA_BODY_BIT)
	g.ctx.spawner.set_aside(warden)
	shell.free()
	warden.get_node("CameraShell").free()
	warden.fit_camera_shell()
	var late: CollisionObject3D = warden.get_node("CameraShell")
	t.eq("nor does one it is given while it sleeps", late.collision_layer, 0)
	g.ctx.spawner.bring_back(warden)
	t.eq("and that one comes back with it", late.collision_layer, ChaseCamera.CAMERA_BODY_BIT)
	g.ctx.spawner.set_aside(warden)


func _smash(piece: String) -> void:
	var pieces = g.ctx.destructibles
	pieces.hit_piece(piece, "slam", 9999.0, pieces.bounds_of(piece).get_center(), Vector3.FORWARD, 40.0)


func _marks() -> Array:
	return g.hud.edge_markers.targets().filter(func(row): return row.kind in ["route_opened", "warden_engaged", "beacon_charge_changed"])


func _marker() -> void:
	await _enter(STAGE)
	var work := _work()
	t.eq("one mark for the jobs and none for the Warden", _marks().map(func(row): return row.kind), ["route_opened"])
	var drum: Vector3 = g.ctx.destructibles.bounds_of("job_drum_west").get_center()
	t.eq("while it sleeps the goal line says nothing of the Warden", g.hud.objective_reading().words, "")
	t.eq("the nearest open job is the one that is marked", work.open_job_at(drum + Vector3.LEFT * 10.0), drum)
	var wheel: Vector3 = work.open_job_at(Vector3(-190, 0, 200))
	t.check("another one near by takes it over", Vector2(wheel.x, wheel.z).is_equal_approx(Vector2(-190, 210)), str(wheel))
	await _do("wheel")
	t.check("a finished job is marked no more", work.open_job_at(Vector3(-190, 0, 200)) != wheel)
	t.check("half way between two the marker stays put", _steady(work))
	await _do("drums")
	t.eq("nor any job once the Warden is awake", work.open_job_at(drum), Vector3.INF)
	t.eq("awake, it is the Warden that is marked", _marks().map(func(row): return row.kind), ["warden_engaged"])
	t.eq("and the goal line names it", g.hud.objective_reading().id, "find_warden")


# Rock the ball across the middle line between the drums and the channel: the mark must not change with it.
func _steady(work: Node3D) -> bool:
	var a: Vector3 = work.open_job_at(Vector3(-60, 0, -180))
	var b := Vector3(-190, 0, -300)
	var middle := (Vector3(a.x, 0, a.z) + b) * 0.5
	var along := (b - Vector3(a.x, 0, a.z)).normalized()
	for i in 20:
		if work.open_job_at(middle + along * (3.0 if i % 2 == 0 else -3.0)) != a:
			return false
	return true


# Finish a job the way a ball does.
func _do(job: String) -> void:
	match job:
		"drums":
			_smash("job_drum_west")
		"channel":
			var way: Dictionary = g.ctx.terrain.map().park.job_rows[1].ways[0]
			var mid := Vector3(way.from[0], 0.0, (way.from[2] + way.to[2]) * 0.5)
			mid.y = g.ctx.terrain.height(mid.x, mid.z) + 1.2
			g.player.reset_to(mid + Vector3.LEFT * 3.0, Vector3.RIGHT * EARLY_MPS)
		"wheel":
			var at := Vector3(-190, 0, 210)
			at.y = g.ctx.terrain.height(at.x, at.z) + 1.2
			g.player.reset_to(at + Vector3.LEFT * 2.0, Vector3.RIGHT * EARLY_MPS)
	await _wait(0.2)


func _any_two() -> void:
	for order in [["drums", "channel", "wheel"], ["channel", "wheel", "drums"], ["wheel", "drums", "channel"]]:
		await _enter(STAGE)
		var work := _work()
		t.eq("it starts dry: %s" % str(order), [work.finished.size(), g.flow.warden_held()], [0, true])
		await _do(order[0])
		t.eq("%s sets its own outlet running" % order[0], Array(work.finished), [order[0]])
		t.check("one job leaves it hanging", g.flow.warden_held() and not work.is_awake())
		await _do(order[1])
		t.check("%s and %s wake it" % [order[0], order[1]], work.is_awake(), str(work.finished))
		await _do(order[2])
		t.eq("the third still sets its own running", Array(work.finished), order)
		await _wait(2.5)
		t.check("all three run", order.all(func(id): return work.running(id) == 1.0))
	await _enter(STAGE)
	await _do("drums")
	_smash("job_drum_east")
	await _wait(0.1)
	t.eq("the other drum is the same job", _work().finished.size(), 1)


func _far_off() -> void:
	var at := Vector3(200, 0, -500)
	at.y = g.ctx.terrain.height(at.x, at.z) + 1.2
	g.player.reset_to(at, Vector3.ZERO)
	await physics_frame


func _to_corner() -> void:
	g.player.reset_to(Vector3(-50, g.ctx.terrain.height(-50, 490) + 1.2, 490), Vector3.ZERO)


# The second job far away, a minute of rolling elsewhere, then the yard at 48 m/s.
func _elsewhere() -> void:
	var open: Array = await _roll_in(false, 3.4)
	await _enter(STAGE)
	await _do("drums")
	t.check("asleep its lamps are out and the world says it sleeps", _work().lit() == 0.0 and g.world.warden_asleep())
	await _do("wheel")
	var hung := true
	var leg := _ticks(4.0)
	for i in 15 * leg:
		if i % leg == 0:
			var from := Vector3(-300.0 + (i / leg) * 40.0, 0.0, -100.0)
			from.y = g.ctx.terrain.height(from.x, from.z) + 1.2
			g.player.reset_to(from, Vector3(14, 0, 0))
		await physics_frame
		hung = hung and g.flow.warden.global_position == Vector3(0, 92, 590)
	t.check("awake but still up, the world says it sleeps no more", not g.world.warden_asleep())
	t.check("a minute of rolling elsewhere and it still hangs", hung and g.flow.warden_held() and not g.flow.engaged())
	var ball: Vector3 = g.player.shown_position()
	var to := Vector3(ball.x, 0, ball.z - 590.0).normalized()
	t.check("awake it is lit and looks at the ball", _work().lit() == 1.0 and _work().facing().dot(to) > 0.98, str(_work().facing()))
	hurt = 0
	_send_in()
	var nearest := INF
	var off := 0.0
	for i in open.size():
		await physics_frame
		var at: Vector3 = g.player.ball_position()
		nearest = minf(nearest, at.distance_to(g.flow.warden.global_position))
		if g.flow.warden_held():
			off = maxf(off, at.distance_to(open[i]))
	t.check("then the yard at 48 m/s brings it down", g.flow.warden.global_position.y < 60.0, str(g.flow.warden.global_position))
	t.check("and it misses the ball and leaves its path alone", off < 0.02 and hurt == 0 and nearest > g.flow.warden.radius + 1.0,
		"%.3f m off, %.1f m near" % [off, nearest])


# The third job after the Warden has fallen.
func _after() -> void:
	await _enter(STAGE)
	await _do("drums")
	await _do("wheel")
	g.flow.unseal()
	await _far_off()
	# Counted between the two signals its pay stands between, so no other panel in the park can be taken for it.
	var panels: Array[int] = []
	var count := func(): panels.append(g.build.scrap.panel_value())
	var on_fact := func(kind: String, _at: Vector3):
		if kind == "route_opened":
			count.call()
	var on_done := func(_id: String): count.call()
	g.events.world_fact.connect(on_fact)
	_work().job_finished.connect(on_done)
	await _do("channel")
	g.events.world_fact.disconnect(on_fact)
	t.eq("after the fight the third job still counts", _work().finished.size(), 3)
	t.check("and pays", panels.size() == 2 and panels[1] == panels[0] + 1, "panels in the park before and after its pay: %s" % str(panels))
	await _wait(2.5)
	t.eq("and all three outlets run", ["drums", "channel", "wheel"].map(func(id): return _work().running(id)), [1.0, 1.0, 1.0])


func _down() -> void:
	var hz := Engine.physics_ticks_per_second
	var waits := []
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		await _enter(STAGE)
		await _do("wheel")
		await _far_off()
		_smash("job_drum_west")
		for i in 3:
			await physics_frame
		t.check("the second job alone leaves it hanging at %d Hz" % rate, _work().is_awake() and g.flow.warden.global_position.y == 92.0)
		_to_corner()
		await physics_frame
		var ticks := 0
		var biggest := 0.0
		var last: Vector3 = g.flow.warden.global_position
		while g.flow.warden_held() and ticks < rate * 6:
			await physics_frame
			ticks += 1
			biggest = maxf(biggest, last.distance_to(g.flow.warden.global_position) * rate)
			last = g.flow.warden.global_position
		waits.append(float(ticks) / rate)
		t.check("it comes down without a jump at %d Hz" % rate, biggest < 60.0, "%.0f m/s" % biggest)
		await physics_frame
		await physics_frame
		t.check("and stands in the fight at %d Hz" % rate, g.flow.warden.is_in_group("enemy") and g.flow.warden.is_physics_processing()
			and g.flow.warden.global_position.distance_to(last) < 4.0, str(g.flow.warden.global_position))
	t.check("the way down is the same at every rate", waits.max() - waits.min() <= 1.5 / 60.0, str(waits))
	Engine.physics_ticks_per_second = hz
	g.events.enemy_struck.emit(g.flow.warden, "ram", 1.0)
	t.check("from then on a hit wakes it", g.flow.engaged())


func _under() -> void:
	var hz := Engine.physics_ticks_per_second
	var lands := []
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		lands.append(await _rests(rate))
		await _comes_back(rate)
		await _back_to_stay(rate)
		await _in_the_air(rate)
		await _over(rate)
	Engine.physics_ticks_per_second = hz
	t.check("the rest of the way down is the same at every rate", lands.max() - lands.min() <= 3.0 / 60.0, str(lands))


# Two jobs done and the Warden's stand on the ground of the yard, as in a real park: here the layout has it far below.
func _awake() -> Node3D:
	await _enter(STAGE)
	await _do("drums")
	await _do("wheel")
	var warden: Node3D = g.flow.warden
	warden.home.y = g.ctx.terrain.height(warden.home.x, warden.home.z) + warden.half_height
	return warden


func _spot(warden: Node3D) -> Vector3:
	return Vector3(warden.home.x, g.ctx.terrain.height(warden.home.x, warden.home.z) + 1.2, warden.home.z)


# The open air between the top of the ball and the lowest thing you see of the Warden.
func _gap(warden: Node3D) -> float:
	return warden.global_position.y - warden.foot_drop() - g.player.shown_position().y - 1.0


# From the hang to where it lets the ball come under it once more: half a metre above its stand.
func _nearly_down(warden: Node3D, rate: int) -> bool:
	_to_corner()
	for i in 5 * rate:
		if warden.global_position.y < warden.home.y + 0.5:
			break
		await physics_frame
	return g.flow.warden_held() and warden.global_position.y < warden.home.y + 0.5


# Ticks until it stands in the fight, in seconds.
func _until_down(rate: int) -> float:
	var ticks := 0
	while g.flow.warden_held() and ticks < 5 * rate:
		await physics_frame
		ticks += 1
	return float(ticks) / rate


# A ball that rests under it for longer than the whole way takes, and then rolls out.
func _rests(rate: int) -> float:
	var warden := await _awake()
	var spot := _spot(warden)
	hurt = 0
	var nearest := INF
	for i in 5 * rate:
		g.player.reset_to(spot, Vector3.ZERO)
		await physics_frame
		nearest = minf(nearest, _gap(warden))
	t.check("it does not come down on a ball at %d Hz" % rate, g.flow.warden_held() and nearest > 1.0 and hurt == 0, "%.2f m between them" % nearest)
	t.check("it stops close above the ball, in plain sight, at %d Hz" % rate, _gap(warden) < 2.2, "%.2f m between them" % _gap(warden))
	t.check("the ground shows its place while it waits at %d Hz" % rate, _work().mark() == 1.0 and _marked_ground(warden),
		"%.2f, %s" % [_work().mark(), _work().find_children("Footprint*", "MeshInstance3D", true, false)])
	_to_corner()
	var took := await _until_down(rate)
	t.check("and lands as soon as the ball has gone at %d Hz" % rate, not g.flow.warden_held() and took < 1.5, "%.2f s" % took)
	for i in rate:
		await physics_frame
	t.eq("then the mark is gone at %d Hz" % rate, _work().mark(), 0.0)
	return took


# The mark is drawn, lies on the ground all round and is wider than the Warden.
func _marked_ground(warden: Node3D) -> bool:
	var views := _work().find_children("Footprint*", "MeshInstance3D", true, false)
	for view in views:
		if not view.is_visible_in_tree() or view.get_aabb().size.x < warden.radius * 2.0:
			return false
		for point in view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var at: Vector3 = view.global_transform * point
			if absf(at.y - g.ctx.terrain.height(at.x, at.z)) > 0.5:
				return false
	return views.size() == 2


# A ball at 48 m/s that comes back through the place in the last moment of the landing.
func _comes_back(rate: int) -> void:
	var ticks := int(0.45 * rate)
	await _enter(STAGE, false)
	var hang: Array = g.ctx.terrain.map().park.release.hang
	var from := Vector3(hang[0], 0.0, hang[2] - 16.0)
	from.y = g.ctx.terrain.height(from.x, from.z) + 1.2
	g.player.reset_to(from, Vector3(0, 0, EARLY_MPS))
	var open := []
	for i in ticks:
		await physics_frame
		open.append(g.player.ball_position())
	var warden := await _awake()
	var down := await _nearly_down(warden, rate)
	hurt = 0
	g.player.reset_to(from, Vector3(0, 0, EARLY_MPS))
	var off := 0.0
	var gap := INF
	var crossed := false
	for i in ticks:
		await physics_frame
		var ball: Vector3 = g.player.ball_position()
		off = maxf(off, ball.distance_to(open[i]))
		if Vector2(ball.x - warden.home.x, ball.z - warden.home.z).length() < warden.radius + 1.0:
			crossed = true
			gap = minf(gap, _gap(warden))
	t.check("a ball back at 48 m/s as it lands rolls through as if it were not there at %d Hz" % rate, down and crossed and off < 0.02 and hurt == 0,
		"%.3f m off, down %s, crossed %s" % [off, down, crossed])
	t.check("and it has made room before the ball is there at %d Hz" % rate, g.flow.warden_held() and gap > 0.0, "%.2f m between them" % gap)
	_to_corner()
	await _until_down(rate)
	t.check("then it lands at %d Hz" % rate, not g.flow.warden_held())


# The same with a ball that stays there.
func _back_to_stay(rate: int) -> void:
	var warden := await _awake()
	var down := await _nearly_down(warden, rate)
	var spot := _spot(warden)
	for i in int(1.5 * rate):
		g.player.reset_to(spot, Vector3.ZERO)
		await physics_frame
	t.check("a ball back to stay lifts it off again at %d Hz" % rate, down and g.flow.warden_held() and _gap(warden) > 1.0 and _gap(warden) < 2.2,
		"%.2f m between them, down %s" % [_gap(warden), down])


# A ball held in the air on the Warden's way down.
func _in_the_air(rate: int) -> void:
	var warden := await _awake()
	var at: Vector3 = warden.home.lerp(warden.global_position, 0.5)
	var gap := INF
	for i in 5 * rate:
		g.player.reset_to(at, Vector3.ZERO)
		await physics_frame
		gap = minf(gap, _gap(warden))
	t.check("it waits over a ball half way down at %d Hz" % rate, g.flow.warden_held() and gap > 1.0, "%.2f m between them" % gap)
	_to_corner()
	await _until_down(rate)
	t.check("and comes down once that ball is clear at %d Hz" % rate, not g.flow.warden_held())


# A ball high over it is not in its way.
func _over(rate: int) -> void:
	var warden := await _awake()
	var at: Vector3 = warden.home.lerp(warden.global_position, 1.3)
	for i in 4 * rate:
		g.player.reset_to(at, Vector3.ZERO)
		await physics_frame
	t.check("a ball over it does not hold it up at %d Hz" % rate, not g.flow.warden_held(), str(warden.global_position))
