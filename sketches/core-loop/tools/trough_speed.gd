extends SceneTree
# Rides the whole Flume trough at one speed on three lanes with the flood behind the ball. Prints every place where the ball
# loses more than a tenth of its speed along the trough in half a second: metres along, speed before and after, metres
# climbed meanwhile, share of the time W was held, bodies touched, blows; and where the gate crane stands when it is near.
# MPS=22 is the speed; from 30 on W is held all the way. CALM=1 takes the enemies out. Needs --fixed-fps 90.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const WINDOW_S := 0.5
const LANES_UP := [-0.35, 0.0, 0.35]
const LANES_BELOW := [-8.0, -4.0, 0.0, 4.0, 8.0]
const LOOKS_S := 1.0
const PUT_ON_M := 14.0
var g
var hz := 90
var blows := []


func _initialize() -> void:
	_run()


func _run() -> void:
	var mps := float(OS.get_environment("MPS"))
	hz = Engine.physics_ticks_per_second
	for below: bool in [false]:
		g = Game.new()
		g.test_mode = true
		g.table = "park"
		root.add_child(g)
		while g.flow == null:
			await physics_frame
		g.ctx.rng.seed = 31
		g.player.source = Intent.Scripted.new()
		g.events.bumped.connect(func(at: Vector3, n: Vector3, v: float) -> void: blows.append("blow %.0f m/s from %s" % [v, str(n.snappedf(0.1))]))
		g.events.player_hit.connect(func(amount: float, source: String) -> void: blows.append("hit %.0f by %s" % [amount, source]))
		g.flow.press_start()
		g.flow.choose_class(0)
		for lane: float in LANES_BELOW if below else LANES_UP:
			await _ride(mps, lane, below)
		g.free()
		await physics_frame
	quit(0)


func _ride(mps: float, lane: float, below: bool) -> void:
	g.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	g.run.set_max_hp(99999.0)
	var course = g.world.activities.site("surge_run").course
	while not course.ready_to_ride():
		await physics_frame
	var tr = course.trough
	var m = course.model
	if below:
		g.player.reset_to(Vector3(230.0, 1.05, 480.0), Vector3.ZERO)
		for i in tr.break_span + 1:
			course.bring_down(i)
		for i in 7 * hz:
			g.player.reset_to(Vector3(230.0, 1.05, 480.0), Vector3.ZERO)
			await physics_frame
	var line = tr.ground_line if below else tr.line
	var from: float = tr.mouth_m - 40.0
	_put(line, from, mps)
	var name := "%s %.0f m/s lane %.2f" % ["BELOW" if below else "TROUGH", mps, lane]
	var past := []
	var event := {}
	var seen := {}
	var out := 0
	var losses := 0
	var stuck := 0
	var frame := 0
	var end := 0.0
	while frame < 110 * hz:
		frame += 1
		var ball: Vector3 = g.player.shown_position()
		var on: Vector3 = line.locate(ball)
		end = on.x
		if on.x > line.total - 8.0 or m.finished() and on.x > line.total - 30.0:
			break
		if OS.get_environment("CALM") == "1":
			for enemy in get_nodes_in_group("enemy"):
				enemy.queue_free()
		var speed: float = g.player.state.velocity.length()
		var there: float = minf(on.x + maxf(speed, 12.0) * LOOKS_S, line.total)
		var off: float = lane if below else tr.half_width(there) * lane
		if on.x < tr.mouth_m + tr.mouth_len_m:
			off = 0.0
		var looks: Vector3 = line.at(there) + line.side(there) * off - ball
		g.camera.yaw = rotate_toward(g.camera.yaw, atan2(-looks.x, -looks.z), deg_to_rad(240.0) / hz)
		var gas := mps >= 30.0 or speed < mps
		g.player.source.hold = {"move": Vector2(0, 1) if gas else Vector2.ZERO}
		blows.clear()
		await physics_frame
		speed = absf(g.player.state.velocity.dot(line.tangent(on.x)))
		for enemy in get_nodes_in_group("enemy"):
			if "act" in enemy and enemy.global_position.distance_to(ball) < 7.0 and frame % 9 == 0:
				var e: Vector3 = line.locate(enemy.global_position)
				print("FISHER %s: act %d weight %.1f at %.0f m, side %.1f, %.1f up; ball at %.0f, side %.1f, %.1f m/s" % [name, enemy.act, enemy.weight, e.x, e.y, e.z, on.x, on.y, speed])
		past.append({"v": speed, "y": g.player.ball_position().y, "gas": gas, "d": on.x, "touch": _touches(g.player.ball_position()), "blows": blows.duplicate()})
		if past.size() > int(WINDOW_S * hz) + 1:
			past.pop_front()
		var top := 0
		for k in past.size():
			if past[k].v > past[top].v:
				top = k
		if speed < past[top].v * 0.9 and past[top].v > 6.0:
			if event.is_empty():
				event = {"d": past[top].d, "v": past[top].v, "y": past[top].y, "low": speed, "low_y": past[-1].y, "side": on.y, "up": on.z, "gas": 0, "ticks": 0, "sharp": 0.0}
				seen = {}
				for p: Dictionary in past.slice(top):
					_note(seen, p)
			_note(seen, past[-1])
			event.gas += int(gas)
			event.ticks += 1
			if speed < event.low:
				event.low = speed
				event.low_y = past[-1].y
		elif not event.is_empty():
			losses += 1
			_say(name, event, seen, on.x)
			event = {}
		if past.size() > 1 and not event.is_empty():
			event.sharp = maxf(event.sharp, past[-2].v - past[-1].v)
		# Out of the way, or held up: put on further along, so that one ride finds every place.
		if on.x > tr.mouth_m + tr.mouth_len_m and absf(on.y) > (40.0 if below else tr.half_width(on.x) + 1.2) or on.x > tr.mouth_m + tr.mouth_len_m and on.z < -1.5:
			out += 1
		else:
			out = 0
		stuck = stuck + 1 if speed < 3.0 else 0
		if out > hz / 4 or stuck > 2 * hz:
			if not event.is_empty():
				losses += 1
				_say(name, event, seen, on.x)
				event = {}
			print("BRAKE %s: %s at %.0f m, side %.1f, %.1f up, %.1f m/s, put on again" % [name, "OUT" if out > hz / 4 else "STUCK", on.x, on.y, on.z, speed])
			out = 0
			stuck = 0
			past.clear()
			_put(line, on.x + PUT_ON_M, mps)
	print("BRAKE %s: END at %.0f of %.0f m after %.1f s, %d losses, fallen %s" % [name, end, line.total, float(frame) / hz, losses, str(Array(m.fallen))])


func _put(line, d: float, mps: float) -> void:
	var at: Vector3 = line.at(d)
	at.y = maxf(at.y, g.ctx.terrain.height(at.x, at.z) if line.at(d).y - g.ctx.terrain.height(at.x, at.z) < 3.0 else at.y) + 1.05
	g.player.reset_to(at, line.tangent(d) * mps)
	g.camera.snap(line.tangent(d))


func _note(seen: Dictionary, p: Dictionary) -> void:
	for who: String in p.touch + p.blows:
		seen[who] = seen.get(who, 0) + 1


# `should` is the speed the climb alone would leave it, so what is lost beyond it is somebody's doing.
func _say(name: String, e: Dictionary, seen: Dictionary, until: float) -> void:
	var should := sqrt(maxf(e.v * e.v - 2.0 * 26.0 * 0.714 * maxf(e.low_y - e.y, 0.0), 0.0))
	print("BRAKE %s: LOSS %.0f to %.0f m, side %.1f, %.1f up: %.1f to %.1f m/s, climb %.1f m leaves %.1f, most in one tick %.1f, W %d%%, %s" % [name, e.d, until, e.side, e.up, e.v, e.low, e.low_y - e.y, should, e.sharp, 100 * e.gas / maxi(e.ticks, 1), str(seen)])


func _touches(ball: Vector3) -> Array:
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = SphereShape3D.new()
	ask.shape.radius = 1.12
	ask.transform.origin = ball
	var out := []
	for touch in root.get_world_3d().direct_space_state.intersect_shape(ask, 6):
		if touch.collider.name == "RigidBall":
			continue
		var who: String = str(touch.collider.name)
		if touch.collider.get_script() != null:
			who = touch.collider.get_script().resource_path.get_file()
		out.append(who)
	return out
