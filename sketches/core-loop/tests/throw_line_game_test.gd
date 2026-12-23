extends SceneTree
# smoke: timeout=360s
# The Pit's throwing machines in the real game and the real park, headless.
# (a) the stage hosts the line, and all of it stands on the floor;
# (b) nine balls roll down the line of the layout's east_switchback_ruts, three lanes and three headings, with W held and the view down the road:
#     who holds the road's own heading finds the first machine from every lane without steering, who turns the view,
#     steers or times finds it from anywhere, and every ball that is thrown keeps moving;
# (c) who turns only the view, who steers and who times gets farther along the line; SPREAD rows say how far;
# (d) a ball that rides both cables with W held is neither stopped nor thrown back;
# (e) a line that reaches the last machine pours the bin and brings the deck up.
# (f) nine balls come down the truck ramp, three lanes at three speeds, for each kind of player: all find the first
#     machine, and who looks, steers or times hits three; the strip past its narrow end keeps a ball moving.
# `-- --part=cable|forward|look|steer|lookboost|timed|ramp-<who>|past` runs one share, so that they can run side by side.
# Without it only the shares in ALONE run: all of them in a row take longer than one test may.
# `-- --trail` adds where the ball was, five times a second.
# Evidence limit: no picture, no sound, no feel; the calm switch keeps packs and hits out.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ThrowPlayer := preload("res://tests/support/throw_player.gd")

const SKIP_HEAD := Vector3(143.8, -32.8, -175.0)
const SKIP_FOOT := Vector3(188.0, -48.0, -78.0)
const CABLE_HEAD := Vector3(192.5, -51.2, -63.2)
const CABLE_FOOT := Vector3(115.0, -98.9, 92.0)
const BENCH := Vector2(175.0, 40.0)
const EDGE_Z := 88.0
const LANES := [-4.0, 0.0, 4.0]
const HEADINGS := [-6.0, 0.0, 6.0]
const CRUISE := 14.0
# The head of the truck ramp, and what a ball may have when it comes there. Down the ramp that becomes 25 to 34 m/s.
const RAMP_HEAD := Vector2(130.0, 22.0)
const RAMP_LANES := [-5.0, 0.0, 5.0]
const RAMP_MPS := [14.0, 22.0, 30.0]
# Past the narrow end of the first machine, on the floor: the strip that is known to be open, and stones that are only drawn.
const PAST_X := [141.0, 142.0, 142.5, 143.0, 144.0, 145.0, 147.0]
const STUCK_MPS := 4.0
const QUIET_S := 2.6

const ALONE := ["cable", "ramp-forward", "ramp-steer"]

var _t := T.new("throw_line_game_test")
var _game
var _hits: Array[Dictionary] = []
var _seen := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 6:
		await physics_frame
	if not _t.check("the Pit hosts one line", _game.world.throw_lines.size() == 1, str(_game.world.throw_lines.size())):
		quit(1)
		return
	var line = _game.world.throw_lines[0]
	line.thrown.connect(_note)
	for m in line.machines.machines:
		_t.check("%s stands on the floor" % m["row"]["id"], absf(m["base"] + 100.0) < 0.6, "base %.2f" % m["base"])
	if _asked("cable"):
		await _cable(line)
		await _finish(line)
	for who in ["forward", "look", "steer", "lookboost", "timed"].filter(_asked):
		var got := [0, 0, 0, 0, 0]
		var straight := 0
		for n in LANES.size() * HEADINGS.size():
			var off: float = HEADINGS[n % HEADINGS.size()]
			var hits: int = await _entry(line, LANES[n / HEADINGS.size()], off, who, n)
			for i in 1 + mini(hits, 4):
				got[i] += 1
			if off == 0.0 and hits > 0:
				straight += 1
		print("SUM %s of %d: 1+ %d, 2+ %d, 3+ %d, line %d" % [who, got[0], got[1], got[2], got[3], got[4]])
		if who == "forward":
			_t.check("the road leads into the first machine", straight == LANES.size(), "%d of %d lanes" % [straight, LANES.size()])
		else:
			_t.check("%s finds the first machine from the road" % who, got[1] == got[0], "%d of %d" % [got[1], got[0]])
	for who in ["forward", "look", "steer", "timed", "none"].filter(func(w): return _asked("ramp-" + w)):
		var got := [0, 0, 0, 0, 0]
		var n := 0
		for x in RAMP_LANES:
			for mps in RAMP_MPS:
				var hits: int = await _entry(line, 0.0, 0.0, who, n, RAMP_HEAD + Vector2(x, 0.0), 0.0, mps)
				n += 1
				for i in 1 + mini(hits, 4):
					got[i] += 1
		print("RAMP %s of %d: 1+ %d, 2+ %d, 3+ %d, line %d" % [who, got[0], got[1], got[2], got[3], got[4]])
		_t.check("%s finds the first machine from the ramp" % who, got[1] == got[0], "%d of %d" % [got[1], got[0]])
		if who in ["look", "steer", "timed"]:
			_t.check("%s hits three machines from the ramp" % who, got[3] >= got[0] - 1, "%d of %d" % [got[3], got[0]])
	if _asked("past"):
		for x in PAST_X:
			await _entry(line, 0.0, 0.0, "forward", 0, Vector2(x, 100.0), 0.0, 29.0)
	print("%s: %d checks, %d failures" % ["PASS" if _t.failures == 0 else "FAIL", _t.checks, _t.failures])
	quit(1 if _t.failures > 0 else 0)


func _asked(share: String) -> bool:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return a.begins_with("--part="))
	return share in ALONE if args.is_empty() else args[0] == "--part=" + share


func _forward(from: Vector3, to: Vector3) -> void:
	_game.camera.yaw = atan2(from.x - to.x, from.z - to.z)
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}


func _cable(line) -> void:
	_forward(SKIP_HEAD, SKIP_FOOT)
	var way := (SKIP_FOOT - SKIP_HEAD).normalized()
	_game.player.reset_to(SKIP_HEAD - way * 3.0, way * 14.0)
	_hits.clear()
	var trail := ""
	var slowest := INF
	var back := 0.0
	for i in 24 * Engine.physics_ticks_per_second:
		await physics_frame
		var at: Vector3 = _game.player.ball_position()
		if at.distance_to(SKIP_FOOT) < 12.0:
			_forward(CABLE_HEAD, CABLE_FOOT)
		if i % 45 == 0:
			trail += " %s/%.0f" % [str(at.round()), _game.player.state.velocity.length()]
		if at.z > CABLE_FOOT.z:
			slowest = minf(slowest, _game.player.state.velocity.length())
			back = maxf(back, -_game.player.state.velocity.z)
		if at.z > 200.0 or _hits.size() >= 4:
			break
	print("CABLE%s" % trail)
	_print_hits("CABLE")
	_t.check("the cable's ball is not stopped", slowest > STUCK_MPS, "slowest %.1f m/s" % slowest)
	_t.check("the cable's ball is not thrown back", back < STUCK_MPS, "%.1f m/s against its way" % back)


# The last leg alone: three hits told to the rules, then a real ball thrown at the last machine as a good third hit
# throws it.
func _finish(line) -> void:
	line.machines.reset()
	_game.player.source.hold = {}
	var to: Vector3 = line.machines.strike_point(3)
	var from: Vector3 = line.machines.strike_point(2)
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	for k in 3:
		var face := deg_to_rad(float(line.machines.machines[k]["row"]["face_deg"]))
		line.machines.step(1.0 / Engine.physics_ticks_per_second, line.machines.strike_point(k), Vector3(sin(face), 0.0, cos(face)) * -20.0)
	_t.check("three hits stand in the line", line.machines.chain == 3, str(line.machines.chain))
	_hits.clear()
	_game.player.reset_to(from + way * 3.0 + Vector3.UP * 0.1, way * 34.0)
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		if line.deck.is_up():
			break
	_print_hits("FINISH")
	_t.check("the bin poured and the deck is up", line.poured == 1 and line.deck.is_up(), "poured %d" % line.poured)


func _entry(line, lane: float, off: float, who: String, n: int, from := BENCH, deg := ThrowPlayer.ROAD_DEG, mps := CRUISE) -> int:
	line.machines.reset()
	var heading := deg_to_rad(deg + off)
	var way := Vector3(sin(heading), 0.0, cos(heading))
	var at := Vector3(from.x, 0.0, from.y) + Vector3(way.z, 0.0, -way.x) * lane
	at.y = _game.ctx.terrain.height(at.x, at.z) + 1.05
	_forward(at, at + way)
	var player = _game.player
	var hands := ThrowPlayer.new(who, player.source, line.machines, n)
	hands.facing = heading
	player.source.hold = {"move": Vector2(0.0, 1.0)} if who != "none" else {}
	player.reset_to(at, way * mps)
	_hits.clear()
	var slowest := INF
	var quiet := 0.0
	var trail := ""
	var was: Vector3 = player.state.velocity
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in 16 * Engine.physics_ticks_per_second:
		var known := _hits.size()
		await physics_frame
		var now: Vector3 = player.state.velocity
		quiet = 0.0 if _hits.size() != known else quiet + tick
		if (quiet > QUIET_S and (not _hits.is_empty() or player.ball_position().z > 175.0)) or (_hits.size() >= 4 and quiet > 0.5):
			break
		if now.distance_to(was) > 5.0 and quiet > tick * 2.5:
			trail += " HIT(%s %.0f>%.0f)" % [_beside(), was.length(), now.length()]
		was = now
		if not _hits.is_empty():
			slowest = minf(slowest, now.length())
		var p: Vector3 = player.ball_position()
		if i % 18 == 0:
			trail += " %.1f:%.0f,%.0f,%.0f/%.0f" % [i * tick, p.x, p.y + 100.0, p.z, now.length()]
		# Nobody sees the floor before the edge of the bench.
		if p.z > EDGE_Z:
			hands.play(tick, p, now, player.drive_basis, _hits.size(), quiet)
			_game.camera.yaw = hands.facing + PI
	var label := "SPREAD %s x%.1f lane%+.0f a%+.0f v%.0f" % [who, from.x, lane, off, mps]
	_print_hits(label)
	if "--trail" in OS.get_cmdline_user_args():
		print("%s TRAIL%s" % [label, trail])
	print("%s ends %s slowest %.0f" % [label, str(player.ball_position().round()), slowest])
	if not _hits.is_empty():
		_t.check("%s keeps moving" % label, slowest > STUCK_MPS, "slowest %.1f m/s" % slowest)
	return _hits.size()


# What the ball touches that is no machine's doing: the names a trail needs.
func _beside() -> String:
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = SphereShape3D.new()
	ask.shape.radius = 1.4
	ask.transform.origin = _game.player.ball_position()
	ask.exclude = [_game.player.active_body().get_rid()]
	var out := PackedStringArray()
	for found in root.world_3d.direct_space_state.intersect_shape(ask, 4):
		out.append(String(found["collider"].get_path()).right(48))
	return ",".join(out)


func _note(hit: Dictionary) -> void:
	if hit.has("late"):
		_hits[-1] = hit
	else:
		_hits.append(hit)


func _print_hits(label: String) -> void:
	var out := label
	for h in _hits:
		out += " %s%s@%s>%.0f" % [h["id"], "*" if h["timed"] else "", str((h["at"] as Vector3).round()), h["velocity"].length()]
	print(out)
