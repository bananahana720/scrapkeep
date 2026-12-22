# smoke: solo timeout=180s
extends SceneTree

const Game := preload("res://src/game.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Flume := preload("res://src/combat/warden_reactor.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_warden_test")
var game
var writes := 0
var phases := []


func _initialize() -> void:
	_run.call_deferred()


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
	await physics_frame
	await physics_frame
	_sight_lines()
	_shares()
	var bulb := game.beacon.get_node("FresnelCore") as MeshInstance3D
	# The centre ride passes within a metre of this bulb at full charge.
	var clear_to := bulb.visibility_range_begin - bulb.visibility_range_begin_margin
	t.check("lit beacon clears the eight metre chase boom in both directions",
		clear_to >= 8.0 and bulb.visibility_range_begin_margin > 0.0 and bulb.visibility_range_begin <= 12.0)
	var w = game.flow.warden
	var d = w.mount_driver
	t.check("Dam row selects its own driver", d is Dam and w.chunks_left() == 3)
	var rig = game.ctx.terrain.park_rows(1).landmark.get_node("DamRig")
	rig.jam_gates(7.0)
	var p = game.player
	p.reset_to(game.ctx.terrain.drop_point(0, 570, 1.1))
	game.ctx.spawner.strike(w, "ram", 400.0)
	for i in 65:
		await physics_frame
	t.eq("dry impact leaves all three", w.chunks_left(), 3)
	t.check("external boiler reaches the parked winch", d.count.jammed and d.count.duration == 7.0)
	for tick in 4 * Engine.physics_ticks_per_second:
		if d.sheet_live():
			break
		await physics_frame
	t.check("door is open", d.sheet_live())
	await _marks(w, d)
	await _dry_blows(w, d)
	game.run.damage(1000000.0, "warden")
	await physics_frame
	game.flow.retry_stage()
	await physics_frame
	await physics_frame
	w = game.flow.warden
	var next = w.mount_driver
	t.check("death clears held water", next != d and not next.count.broken and not next.sheet_live() and w.chunks_left() == 3)
	# Recorded diagonal entry from the yard. The ball crosses the seam
	# between the left and middle lanes before it reaches the eye. One good blow has landed already.
	w.posture_model().piece = 0.5
	p.reset_to(game.ctx.terrain.drop_point(-15.24, 549.19, 1.05), Vector3(6.31, 3.22, 20.89))
	for i in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if w.chunks_left() == 2:
			break
	t.check("diagonal first ride follows the arrival", w.chunks_left() == 2, str(p.shown_position()))
	# Out of the powerhouse at speed: the drum is hauled into the ball's own way and the first piece goes.
	for flung in [[Vector3(20, 0, 573), 47.0], [Vector3(20, 0, 573), 29.0], [Vector3(70, 0, 552), 46.0], [Vector3(70, 0, 552), 35.0]]:
		game.flow.enter_stage(1, Vector3.ZERO, false)
		await physics_frame
		await physics_frame
		w = game.flow.warden
		var from: Vector3 = game.ctx.terrain.drop_point(flung[0].x, flung[0].z, 1.05)
		p.reset_to(from, Vector3(0 - from.x, 0, 578 - from.z).normalized() * flung[1])
		game.ctx.spawner.strike(w, "ram", 1.0)
		for i in Engine.physics_ticks_per_second * 3:
			await physics_frame
			if w.chunks_left() == 2:
				break
		t.check("flung at %d from %s takes a piece without water" % [flung[1], flung[0]], w.chunks_left() == 2, str([p.shown_position(), p.planar_velocity(), w.family_point_at()]))
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var other = game.flow.warden
	t.check("Flume keeps its own four chunks", other.mount_driver is Flume and other.chunks_left() == 4 and other.variant == "meltdown")
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	t.check("new stage resets the count", d != next and d.count.lane == 0 and not d.count.broken and d.count.phase == 1)
	p.body().velocity_setting.connect(func(): writes += 1)
	game.events.fight_phase_changed.connect(func(_fight, phase, total): phases.append([phase, total]))
	game.ctx.spawner.strike(w, "ram", 400.0)
	for i in 3:
		await _roll(w, d, i)
	t.eq("boiler after second chunk", phases, [[1, 3], [2, 3], [3, 3]])
	t.check("no draft on the last impact", not game.build.gates.visible and not game.flow.presenting_gates())
	for i in int(0.72 * Engine.physics_ticks_per_second):
		await physics_frame
	t.check("eye falls and opening stays empty", not game.build.gates.visible and game.build.gates.keep_clear_rects().is_empty())
	for i in int(0.14 * Engine.physics_ticks_per_second):
		await physics_frame
	t.check("choice returns after the quiet", game.flow.presenting_gates() and game.build.gates.visible)
	game.free()
	quit(t.verdict())


# What a blow takes, as a share of the piece it lands on.
func _shares() -> void:
	for speed in [8.0, 16.0, 24.0, 50.0]:
		t.check("off the hook at %d a blow takes half a piece at most" % speed, Dam.blow_share(speed, false, false) <= 0.5)
		t.check("two good throws of the water take a piece at %d" % speed, Dam.blow_share(speed, true, false) >= 0.5)
	t.eq("a fast throw of the water takes a whole one", Dam.blow_share(24.0, true, false), 1.0)
	t.eq("and so does the powerhouse's", Dam.blow_share(28.0, false, true), 1.0)


# A mark is honest when it lies where the ball will be, and fair when a brake or a jump gets the ball out.
func _marks(w, d) -> void:
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	d.count.phase = 2
	for speed in [14.0, 24.0, 30.0]:
		for answer in ["", "brake", "jump"]:
			var hits := [0]
			var count_hit := func(_amount, source): if source == "warden": hits[0] += 1
			game.events.player_hit.connect(count_hit)
			d.vent.clear()
			p.reset_to(game.ctx.terrain.drop_point(0, 400, 1.05), Vector3.BACK * speed)
			game.camera.yaw = PI
			await physics_frame
			d.vent.arm(game, game.ctx.terrain, d.vent.predict(p.shown_position(), p.planar_velocity()))
			p.source.hold = {"move": Vector2.UP * -1.0} if answer != "brake" else {"move": Vector2.UP, "brake_held": true}
			for tick in int(1.4 * hz):
				if answer == "jump" and tick == int(0.75 * hz):
					p.source.press["jump_pressed"] = true
				await physics_frame
				d.vent.cooldown = 3.0
			game.events.player_hit.disconnect(count_hit)
			t.eq("steam at %d m/s, %s" % [speed, answer if answer else "carrying on"], hits[0], 1 if answer == "" else 0)
	p.source.hold.clear()
	d.count.phase = 1


# A dry blow, the way a hook or a jump brings one, dents the drum and takes half the piece at most. The next one takes the rest.
func _dry_blows(w, d) -> void:
	var p = game.player
	for blow in 2:
		for tick in Engine.physics_ticks_per_second * 4:
			if not d.sheet_live():
				break
			await physics_frame
		var from: Vector3 = w.family_point_at() + Vector3(0, 0, -14)
		p.reset_to(from, Vector3.BACK * 26.0)
		for tick in Engine.physics_ticks_per_second:
			await physics_frame
			if w.chunks_left() < 3 or w.posture_model().piece < 1.0 - blow * 0.4:
				break
		if blow == 0:
			t.check("one dry blow leaves the piece hanging, half gone at most", w.chunks_left() == 3 and w.posture_model().piece >= 0.499
				and w.posture_model().piece < 1.0 and w.chunk_cracked(), str(w.posture_model().piece))
		else:
			t.check("the second takes it", w.chunks_left() == 2 or w.posture_model().piece < 0.1, str([w.chunks_left(), w.posture_model().piece]))


func _roll(w, d, i: int) -> void:
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	var label := "ride %d" % (i + 1)
	if i > 0:
		# The way that took the last piece is dry now.
		p.reset_to(game.ctx.terrain.drop_point(0, 532, 1.05), Vector3.BACK * 22.0)
		if i == 1:
			for tick in 3 * hz:
				await physics_frame
			t.check("straight at the turned drum takes nothing", w.chunks_left() == 2)
	for tick in hz * 14:
		if d.count.lamps() == 1 and d.count.time > 2.5:
			break
		await physics_frame
	var ahead: Vector3 = d.count.way()
	t.eq(label + " comes its own way", absf(ahead.x) > 0.5, i == 1)
	var line: Vector3 = d.foot(w) - ahead * d.count.RUN_UP
	if i == 2:
		line.x += d.count.swing(d.count.time + 2.7)
	p.reset_to(game.ctx.terrain.drop_point(line.x, line.z, 1.05))
	game.camera.yaw = atan2(-ahead.x, -ahead.z)
	p.source.hold = {"move": Vector2.UP * -1.0}
	# One good blow has landed already: a throw from a standing start takes the other half.
	w.posture_model().piece = 0.5
	writes = 0
	var peak := 0.0
	var arrival := 0.0
	var top: float = d.crest(w).y
	var start: int = w.chunks_left()
	var foot: Vector3 = d.foot(w)
	for tick in hz * 4:
		await physics_frame
		var at: Vector3 = p.shown_position()
		if (at - foot).dot(ahead) >= 0.0 and arrival == 0.0:
			arrival = p.planar_velocity().length()
		peak = maxf(peak, at.y)
		if not is_instance_valid(w) or w.chunks_left() < start:
			break
	p.source.hold.clear()
	t.check(label + " reaches water from rest", arrival >= 16.0, str(arrival))
	t.check(label + " lift without velocity writes", peak > top * 0.6 and writes == 0, str([peak, writes]))
	t.check(label + " costs one chunk", (not game.flow.sealed if i == 2 else w.chunks_left() == start - 1), str(p.shown_position()))


# A separate lens samples the three approaches without changing gameplay aim.
func _sight_lines() -> void:
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.fov = 75.0
	for lane in [-1, 0, 1]:
		var low := INF
		var visible := true
		for pitch in [-0.30, 0.0, 0.22]:
			for gap in range(12, 46):
				var height := 10.0 * pow(maxf(0.0, 1.0 - gap / 34.0), 2.0)
				var ball := Vector3(lane * 22.0, height + 1.0, 578.0 - gap)
				var drum := Vector3(ball.x, 16.0, 578.0)
				lens.rotation = Vector3(pitch, PI, 0)
				lens.global_position = ball + Vector3.UP * 0.8 + lens.basis.z * 8.0
				var eye := Winch.framed_eye(lens, ball, drum)
				var top := lens.unproject_position(ball + Vector3.UP).y
				var bottom := lens.unproject_position(ball - Vector3.UP).y
				var edge := lens.unproject_position(eye - Vector3.UP * 4.6).y
				low = minf(low, (top - edge) / (bottom - top))
				visible = visible and lens.is_position_in_frustum(eye)
		t.check("lane %d eye clear over 12–45 m" % lane, visible and low >= 0.5, str(low))
	lens.free()
