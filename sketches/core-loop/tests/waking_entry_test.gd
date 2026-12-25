# smoke: timeout=600s
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

# Whoever comes in meets the machine. It comes up ahead of the view and stands in the
# picture before two seconds are over, though nobody steers the view. Its first bite follows five
# to seven seconds later, and after nine seconds at the latest for whoever looks elsewhere.
# --plant-near-seat puts it beside the way in.
#
# Evidence limit: sixteen ways in look where the ball flies, eight look aside of it, headless. A free
# line from the eye to its face counts as seen; what else is in the picture is for the film.

const WAYS := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]

var t := T.new("waking_entry_test")
var game
var boss
var hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_seats()
	_first_floor()
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	boss = Harness.module(game, 2)
	game.events.player_hit.connect(func(_amount: float, _source: String): hits += 1)
	var announced: Array = []
	var hear := func(phase: int, _name: String): announced.append(phase)
	game.events.boss_phase_changed.connect(hear)
	var soon := 0
	var rows: Array = []
	for way: Vector3 in WAYS:
		for speed in [8.0, 14.0, 20.0, 28.0]:
			var row := await _come_in(way * speed, way)
			rows.append(row)
			soon += int(row.seen >= 0.0 and row.seen <= 2.0)
			print("ENTRY %s %2.0f m/s: in the picture after %.2f s, %.0f m away (%.0f at the nearest while it rose), first mark after %.2f s"
				% [way, speed, row.seen, row.away, row.nearest, row.mark])
	game.events.boss_phase_changed.disconnect(hear)
	t.check("every way in announces the first phase, once", announced.size() == 16 and announced.all(func(phase): return phase == 1), str(announced))
	t.check("it is in the picture within two seconds, nobody steering", soon >= 14, "%d of 16" % soon)
	t.check("it never comes up nearer than 35 m", rows.all(func(row): return row.nearest >= 35.0))
	t.check("the first mark is 5 to 7 s after it stands there", rows.all(func(row): return row.after >= 5.0 and row.after <= 7.0),
		str(rows.map(func(row): return snappedf(row.after, 0.01))))
	t.check("the first attack is always the bite, and nothing hits before it", rows.all(func(row): return row.id == "waking_bite" and row.hits == 0))
	# The same way in without the machine: ball and view must do exactly the same.
	var same := true
	var told := ""
	for i in WAYS.size():
		var bare := await _come_in(WAYS[i] * 28.0, WAYS[i], false, true)
		var row: Dictionary = rows[i * 4 + 3]
		same = same and absf(bare.speed - row.speed) < 0.05 and absf(angle_difference(bare.yaw, row.yaw)) < 0.001
		told += "%.2f/%.2f m/s, %.4f/%.4f  " % [row.speed, bare.speed, row.yaw, bare.yaw]
	t.check("it touches neither the ball's speed nor the view", same, told)
	# A kept run is taken up with the view it was left with, whatever way the ball flies.
	var aside: Array = []
	for i in 8:
		var way: Vector3 = WAYS[i % 4]
		var row := await _come_in(way * 14.0, way.rotated(Vector3.UP, (1.36 if i < 4 else -1.36)))
		aside.append(row)
	t.check("looking 78 degrees aside of the ball's way shows it just as soon", aside.all(func(row): return row.seen >= 0.0 and row.seen <= 2.0),
		str(aside.map(func(row): return snappedf(row.seen, 0.01))))
	t.check("and it keeps its 35 m there too", aside.all(func(row): return row.nearest >= 35.0),
		str(aside.map(func(row): return snappedf(row.nearest, 0.1))))
	for off in [PI * 0.5, PI]:
		var away := await _come_in(Vector3.FORWARD * 14.0, Vector3.FORWARD, false, false, off)
		t.check("whoever looks %.0f degrees away gets the arrow, and the bite by the ninth second" % rad_to_deg(off),
			away.arrow and away.mark > 5.0 and away.mark <= 9.1, "arrow %s, mark after %.2f s" % [away.arrow, away.mark])
	var still := await _come_in(Vector3.ZERO, Vector3.FORWARD)
	t.check("a ball that hardly rolls meets it ahead of the view", still.seen >= 0.0 and still.seen <= 2.0, "%.2f s" % still.seen)
	var again := await _come_in(Vector3.RIGHT * 14.0, Vector3.RIGHT, true)
	t.check("after a lost fight it comes in the same way", again.seen >= 0.0 and again.seen <= 2.0 and absf(again.mark - rows[5].mark) < 0.1 and again.id == "waking_bite",
		"%.2f s, mark %.2f s against %.2f s" % [again.seen, again.mark, rows[5].mark])
	t.check("every check was reached", t.checks == 22, "%d of 22" % t.checks)
	game.free()
	quit(t.verdict())


# The seats alone: from any place on the rim, in any way across the floor, one lies ahead.
func _seats() -> void:
	var worst := 0.0
	var nearest := INF
	for i in 72:
		var way := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 72.0)
		var f := Floors.new()
		f.arrive(-way * 26.0, way * 14.0, way)
		worst = maxf(worst, absf((f.seat + way * 26.0).signed_angle_to(way, Vector3.UP)))
		nearest = minf(nearest, f.seat.distance_to(-way * 26.0))
	t.check("a seat lies ahead of every way in", rad_to_deg(worst) < 12.0 and nearest >= Floors.SEAT_AWAY, "%.1f degrees off at most, %.0f m at the nearest" % [rad_to_deg(worst), nearest])


# The first floor cannot fall on the way in: rolling over a bolt while coming in cracks nothing,
# and even a leaf slammed at once holds until the machine has bitten. --plant-open-early fails it.
func _first_floor() -> void:
	for hz in [60, 90, 120]:
		var f := Floors.new()
		var bolt := f.target(2)
		f.leaves[5] = Floors.TORN
		f.arrive(-bolt, bolt.normalized() * 20.0, bolt)
		for i in roundi(1.1 * hz):
			f.tick(1.0 / hz, bolt)
		t.check("landing on a bolt cracks nothing at %d Hz" % hz, not f.strike(bolt, false, 24.0) and f.leaves[2] == Floors.WHOLE)
		t.check("a slam cracks it at once at %d Hz" % hz, f.strike(bolt, true, 0.0) and f.leaves[2] == Floors.CRACK)
		if T.plant_active("--plant-open-early"):
			f.landed = 0.0
		var early := false
		var bitten := -1.0
		for i in 12 * hz:
			f.last_struck = -1
			f.lockout = 0.0
			if f.landed < 0.0 or T.plant_active("--plant-open-early") and bitten < 0.0:
				early = early or f.ready(2)
			if f.tick(1.0 / hz, bolt) == "bite" and bitten < 0.0:
				bitten = f.age
			elif bitten >= 0.0 and f.ready(2):
				break
		t.check("the floor holds until the machine has bitten, and not long after at %d Hz" % hz,
			not early and bitten > 0.0 and f.age - bitten < 2.0 and f.strike(bolt, true, 0.0) and f.opening == 2,
			"bitten at %.1f s, ready at %.1f s, early %s" % [bitten, f.age, early])


func _come_in(velocity: Vector3, look: Vector3, lost := false, bare := false, turned := 0.0) -> Dictionary:
	game.flow.enter_stage(game.ctx.stages.last_of(2), Vector3.ZERO, false)
	await physics_frame
	game.ctx.camera.snap(look)
	game.flow.enter_boss(velocity)
	if lost:
		for i in Engine.physics_ticks_per_second:
			await physics_frame
		boss.exit_arena()
		game.ctx.camera.snap(look)
		boss.enter_arena(velocity)
	# The seat is taken. Whoever turns away now does not take it along.
	if turned != 0.0:
		game.ctx.camera.snap(look.rotated(Vector3.UP, turned))
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	hits = 0
	if bare:
		boss.floors.seat = Vector3.INF
	if T.plant_active("--plant-near-seat"):
		boss.floors.seat = velocity.normalized().rotated(Vector3.UP, 2.6) * Floors.ENTRY_RADIUS
	var hz := float(Engine.physics_ticks_per_second)
	var out := {"seen": -1.0, "away": 0.0, "nearest": INF, "mark": INF, "after": 0.0, "id": "", "arrow": false, "hits": 0,
		"speed": 0.0, "yaw": 0.0}
	for i in int(10.0 * hz):
		await physics_frame
		var now := (i + 1) / hz
		var ball: Vector3 = game.player.shown_position()
		var face: Vector3 = boss.whereabouts()
		var apart := ((face - ball) * Vector3(1, 0, 1)).length()
		if boss.floors.risen() < 1.0:
			out.nearest = minf(out.nearest, apart)
			out.speed = game.player.planar_velocity().length()
			out.yaw = game.ctx.camera.yaw
		elif bare:
			break
		if out.seen < 0.0 and boss.in_picture() and _free_line(face):
			out.seen = now
			out.away = apart
		out.arrow = out.arrow or now > 2.0 and _arrow()
		if boss.blow() != null:
			out.mark = now
			out.id = boss.blow().attack_id
			out.after = now - maxf(out.seen, Floors.RISE_SECONDS)
			out.hits = hits
			break
	return out


func _free_line(face: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(root.get_camera_3d().global_position, face)
	ray.exclude = [game.player.active_body().get_rid()]
	return root.world_3d.direct_space_state.intersect_ray(ray).is_empty()


func _arrow() -> bool:
	return game.hud.edge_markers.markers(root.get_visible_rect().size).any(func(mark): return mark.has("dir"))
