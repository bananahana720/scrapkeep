extends SceneTree
# The blast in the Pit, ridden by the real ball in the real park, headless. One line per ride.
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/pit_blast_rides.gd -- [--only=top] [--trace]
# --hz=N: how many steps a second the game counts, 90 without it. Give --fixed-fps the same number.
# --plain: nobody cranks. The ball rolls over the block and off its front edge, and the block has to stay.
# top: on the block when it goes. front: on the bench before the face. far: on the main line, 150 m off.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PitBlast := preload("res://src/world/pit_blast.gd")

const STAGE := 3
const FACE := "west_face"
const LIGHT := 1.0
const HEAVY := 3.2
const LEAD_S := 1.0
const WATCH_S := 9.0
## Beyond the foot of the slope, on the flat of the bench: where the speed out is read.
const OUT_M := 12.0
## On the bench behind the block, clear of the wall, while the siren runs.
const WAIT_AT := Vector3(-290, -58.9, 108)
## Ahead of the ramp that leads up to the rail.
const RAIL_FROM_Z := -90.0
const RAIL_X := -262.5
const BESIDE_X := -274.0
# name, where on the block at the first shot (x across, z forward from the back edge), speed, holds forward
const RIDES := [
	["top crest", 0.0, 3.0, 0.0, true], ["top middle", 0.0, 28.0, 0.0, true], ["top middle, no input", 0.0, 28.0, 0.0, false],
	["top crest", 0.0, 0.0, 14.0, true], ["top middle", 0.0, 14.0, 14.0, true],
	["top crest", 0.0, -8.0, 30.0, true], ["top middle", 0.0, 8.0, 30.0, true],
	["front near", 0.0, 63.0, 0.0, false], ["front near", 0.0, 60.0, 14.0, true], ["front near", 0.0, 60.0, 30.0, true],
	["far", 10.0, 182.0, 0.0, false], ["far", 10.0, 182.0, 14.0, true], ["far", 10.0, 182.0, 30.0, true],
]

# Whoever stays: name, x across, z forward, y above the block's top, speed, way (x across, z forward)
const STAYS := [
	["at the crank", 0.0, 0.0, 0.0, 0.0, Vector3(0, 0, 1)], ["middle of the block", 0.0, 28.0, 0.0, 0.0, Vector3(0, 0, 1)],
	["front edge", 0.0, 55.0, 0.0, 0.0, Vector3(0, 0, 1)], ["foot of the face", 0.0, 59.0, -20.0, 0.0, Vector3(0, 0, 1)],
	["foot, by the corner", 28.0, 59.0, -20.0, 0.0, Vector3(0, 0, 1)],
	["across at 15", 15.0, 28.0, 0.0, 15.0, Vector3(-1, 0, 0)], ["across at 30", 30.0, 28.0, 0.0, 30.0, Vector3(-1, 0, 0)],
]

# Nobody cranks: name, x across, z forward at the start, speed, way (x across, z forward)
const PLAINS := [
	["over the front edge", 0.0, 0.0, 14.0, Vector3(0, 0, 1)], ["over the front edge", 0.0, 0.0, 30.0, Vector3(0, 0, 1)],
	["across the block", 26.0, 28.0, 14.0, Vector3(-1, 0, 0)], ["at rest on the block", 0.0, 28.0, 0.0, Vector3(0, 0, 1)],
]
const PLAIN_S := 12.0

var game
var player
var trace := false


func _initialize() -> void:
	_run()


func _run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		if arg.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--hz="))
		trace = trace or arg == "--trace"
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	if "--stay" in OS.get_cmdline_user_args():
		_row("place                ball   s below 2 m/s   s in rock   comes out at (x, z)   m/s   height over ground")
		for stay: Array in STAYS:
			for heft: float in [LIGHT, HEAVY]:
				await _stay(stay, heft)
		game.free()
		quit()
		return
	if "--plain" in OS.get_cmdline_user_args():
		_row("nobody cranks          ball   m/s in   slowest in the first 1.5 s   lowest over ground   block whole   health lost   ends at (x, y, z)")
		for plain: Array in PLAINS:
			for heft: float in [LIGHT, HEAVY]:
				await _plain(plain, heft)
		game.free()
		quit()
		return
	if "--rail" in OS.get_cmdline_user_args():
		_row("rail entered at   hands          m/s at its end   over ground at z 30 (m)        nearest to the crank (m)   s to there   m/s there   cranked   slowest m/s in the 2 s after")
		for speed: float in [14.0, 26.0]:
			for steer: bool in [false, true]:
				await _rail(speed, steer)
		_row("")
		_row("z       on the rail at 14              beside it at 14              on the rail at 26              beside it at 26")
		var lines: Array = []
		for speed: float in [14.0, 26.0]:
			for x: float in [RAIL_X, BESIDE_X]:
				lines.append(await _along(speed, x))
		for k in 16:
			_row("%4d    %s     %s     %s     %s" % [int(RAIL_FROM_Z) + k * 10, lines[0][k], lines[1][k], lines[2][k], lines[3][k]])
		game.free()
		quit()
		return
	_row("ride                   ball   in   out  peak  t_out  air  hurt  stuck  caught (worst loss in 0.15 s)")
	for ride: Array in RIDES:
		if only != "" and not String(ride[0]).begins_with(only):
			continue
		for heft: float in [LIGHT, HEAVY]:
			await _ride(ride, heft)
	game.free()
	quit()


# The runner reads the lines that start with a bar.
func _row(text: String) -> void:
	print("| " + text)


func _ride(ride: Array, heft: float) -> void:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	var blasts: PitBlast = game.world.blasts
	player.heft_of = func() -> float: return heft
	var fwd := blasts.world_of(FACE, Vector3(0, 0, 1)) - blasts.world_of(FACE, Vector3.ZERO)
	var speed: float = ride[3]
	player.source.hold = {}
	player.reset_to(WAIT_AT, Vector3.ZERO)
	blasts.crank(FACE)
	while blasts.fuse_left(FACE) > LEAD_S:
		await physics_frame
	var from := blasts.world_of(FACE, Vector3(ride[1], 0.0, ride[2])) - fwd * speed * LEAD_S
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	player.reset_to(from, fwd * speed)
	game.camera.snap(fwd)
	var hz := float(Engine.physics_ticks_per_second)
	var got := {"in": speed, "out": -1.0, "peak": 0.0, "t": 0.0, "air": 0, "ticks": 0, "slow": 0.0, "stuck": false, "loss": 0.0}
	var past: Array[float] = []
	for i in roundi((LEAD_S + WATCH_S) * hz):
		player.source.hold = {"move": Vector2(0, 1)} if ride[4] else {}
		await physics_frame
		var v: Vector3 = player.body().linear_velocity
		var ball: Vector3 = player.shown_position()
		var p := blasts.local_of(FACE, ball)
		var clock := i / hz - LEAD_S
		if clock < 0.0:
			got["in"] = Vector2(v.x, v.z).length()
			continue
		got["ticks"] += 1
		got["air"] += 0 if player.state.grounded else 1
		got["peak"] = maxf(got["peak"], v.length())
		got["slow"] = got["slow"] + 1.0 / hz if v.length() < 1.0 else 0.0
		# Caught on an edge: more than a fifth of the speed along the ground gone at once.
		past.append(Vector2(v.x, v.z).length())
		if past.size() > roundi(0.15 * hz):
			var before: float = past.pop_front()
			if before > 5.0 and p.z > -5.0 and p.z < 57.0 + OUT_M and absf(p.x) < 31.0:
				got["loss"] = maxf(got["loss"], 1.0 - past[-1] / before)
		if ride[4] and got["slow"] > 1.5 or ball.y < game.ctx.terrain.height(ball.x, ball.z) - 0.5:
			got["stuck"] = true
		if trace and i % 15 == 0:
			print("   t %5.2f  z %6.1f  y %6.2f  v %5.1f  vy %6.1f  %s phase %d" % [clock, p.z, p.y, v.length(), v.y,
				"ground" if player.state.grounded else "air", blasts.phase_of(FACE)])
		if p.z > 57.0 + OUT_M and not String(ride[0]).begins_with("far"):
			got["out"] = Vector2(v.x, v.z).length()
			got["t"] = clock
			if not String(ride[0]).begins_with("front") or blasts.phase_of(FACE) == PitBlast.Phase.DOWN:
				break
	if got["out"] < 0.0:
		var v: Vector3 = player.body().linear_velocity
		got["out"] = Vector2(v.x, v.z).length()
		got["t"] = WATCH_S
	_row("%-22s %s %4.0f %5.1f %5.1f %6.1f %3d%%  %s  %-5s  %s %2.0f%%" % [ride[0], "light" if heft == LIGHT else "heavy", got["in"], got["out"],
		got["peak"], got["t"], 100 * got["air"] / maxi(1, got["ticks"]), "yes " if blasts.caught_ball(FACE) else "no  ",
		"STUCK" if got["stuck"] else "no", "CAUGHT" if got["loss"] > 0.2 else "no", 100.0 * got["loss"]])


# A ball nobody steers, from the first shot until eight seconds later.
func _stay(stay: Array, heft: float) -> void:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	var blasts: PitBlast = game.world.blasts
	player.heft_of = func() -> float: return heft
	player.source.hold = {}
	player.reset_to(WAIT_AT, Vector3.ZERO)
	blasts.crank(FACE)
	while blasts.fuse_left(FACE) > LEAD_S:
		await physics_frame
	var zero := blasts.world_of(FACE, Vector3.ZERO)
	var way := blasts.world_of(FACE, stay[5]) - zero
	# Rolling across, the ball is over the given place when the rock starts to move.
	var spot := blasts.local_of(FACE, blasts.post_of(FACE)) if stay[0] == "at the crank" else Vector3(stay[1], 0.0, stay[2])
	var from := blasts.world_of(FACE, Vector3(spot.x, stay[3], spot.z)) - way * float(stay[4]) * (LEAD_S + PitBlast.SLIDE_AT_S) * 0.5
	from.y = zero.y + float(stay[3]) + 1.05
	player.reset_to(from, way * float(stay[4]))
	var hz := float(Engine.physics_ticks_per_second)
	var slow := 0.0
	var inside := 0.0
	for i in roundi((LEAD_S + 8.0) * hz):
		await physics_frame
		if i / hz < LEAD_S:
			continue
		var ball: Vector3 = player.shown_position()
		slow += 1.0 / hz if player.body().linear_velocity.length() < 2.0 else 0.0
		inside += 1.0 / hz if blasts.in_rock(FACE, ball) else 0.0
		if trace and i % 15 == 0:
			print("   t %5.2f  %s  v %5.1f" % [i / hz - LEAD_S, blasts.local_of(FACE, ball).round(), player.body().linear_velocity.length()])
	var at: Vector3 = player.shown_position()
	_row("%-20s %s %8.1f %12.2f        (%6.1f, %6.1f) %10.1f %8.2f" % [stay[0], "light" if heft == LIGHT else "heavy", slow, inside,
		at.x, at.z, player.body().linear_velocity.length(), at.y - game.ctx.terrain.height(at.x, at.z)])


func _plain(plain: Array, heft: float) -> void:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	var blasts: PitBlast = game.world.blasts
	player.heft_of = func() -> float: return heft
	player.source.hold = {}
	var zero := blasts.world_of(FACE, Vector3.ZERO)
	var from := blasts.world_of(FACE, Vector3(plain[1], 0.0, plain[2]))
	from.y = maxf(zero.y, game.ctx.terrain.height(from.x, from.z)) + 1.05
	player.reset_to(from, (blasts.world_of(FACE, plain[4]) - zero) * float(plain[3]))
	var health: float = game.run.hp
	var hz := float(Engine.physics_ticks_per_second)
	var slowest := INF
	var lowest := INF
	var whole := true
	for i in roundi(PLAIN_S * hz):
		await physics_frame
		var ball: Vector3 = player.shown_position()
		if i / hz < 1.5:
			slowest = minf(slowest, player.body().linear_velocity.length())
		lowest = minf(lowest, ball.y - game.ctx.terrain.height(ball.x, ball.z))
		whole = whole and blasts.phase_of(FACE) == PitBlast.Phase.WHOLE
	_row("%-22s %s %5.0f %18.1f %24.2f %17s %13.1f   %s" % [plain[0], "light" if heft == LIGHT else "heavy", plain[3], slowest, lowest,
		"yes" if whole else "NO", health - float(game.run.hp), player.shown_position().round()])


# Down the conveyor rail to its end at z 60 and on: forward only, or steering at the crank. Hands off once it is cranked.
func _rail(speed: float, steer: bool) -> void:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	var blasts: PitBlast = game.world.blasts
	player.heft_of = func() -> float: return LIGHT
	var crank := blasts.post_of(FACE)
	var after := INF
	player.reset_to(Vector3(RAIL_X, game.ctx.terrain.height(RAIL_X, RAIL_FROM_Z) + 1.05, RAIL_FROM_Z), Vector3(0, 0, speed))
	game.camera.snap(Vector3(0, 0, 1))
	var hz := float(Engine.physics_ticks_per_second)
	var end_speed := -1.0
	# The rail falls from 3 m to the ground at z 60. Over z 30 a ball on it is 1.75 m up, one beside it 1 m.
	var up := -1.0
	var near := INF
	var near_s := 0.0
	var near_mps := 0.0
	var left := 0.0
	var cranked := false
	for i in roundi(30.0 * hz):
		var ball: Vector3 = player.shown_position()
		var v: Vector3 = player.body().linear_velocity
		var way := Vector3(0, 0, 1)
		if up < 0.0 and ball.z >= 30.0:
			up = ball.y - game.ctx.terrain.height(ball.x, ball.z)
		if ball.z >= 60.0:
			if end_speed < 0.0:
				end_speed = v.length()
			left += 1.0 / hz
			if steer:
				way = Vector3(crank.x - ball.x, 0, crank.z - ball.z).normalized()
			var gap := Vector2(ball.x - crank.x, ball.z - crank.z).length()
			if gap < near:
				near = gap
				near_s = left
				near_mps = v.length()
			elif left < near_s + 2.0:
				after = minf(after, v.length())
		cranked = cranked or blasts.phase_of(FACE) != PitBlast.Phase.WHOLE
		if cranked:
			way = Vector3.ZERO
		var basis: Basis = player.drive_basis
		player.source.hold = {"move": Vector2(way.dot(basis.x), -way.dot(basis.z)).limit_length(1.0)}
		await physics_frame
		if trace and (i % 30 == 0 or left > 0.0 and left < near_s + 2.0 and i % 6 == 0):
			print("   after the rail %4.2f s  (%6.1f, %5.1f)  vx %5.1f  vz %5.1f  v %4.1f  crank %4.1f m off  holds (%4.1f, %4.1f)" % [left, ball.x, ball.z,
				v.x, v.z, v.length(), Vector2(ball.x - crank.x, ball.z - crank.z).length(), way.x, way.z])
		if left > 6.0:
			break
	_row("%4.0f m/s          %-14s %8.1f %22.2f %22.1f %18.1f %11.1f     %-4s %14.1f" % [speed, "steers at it" if steer else "forward only", end_speed, up, near, near_s, near_mps,
		"yes" if cranked else "no", after])


# The speed every ten metres north to south, forward held: on the rail, and beside it on the open bench.
func _along(speed: float, x: float) -> Array[String]:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	player.heft_of = func() -> float: return LIGHT
	player.reset_to(Vector3(x, game.ctx.terrain.height(x, RAIL_FROM_Z) + 1.05, RAIL_FROM_Z), Vector3(0, 0, speed))
	game.camera.snap(Vector3(0, 0, 1))
	var marks: Array[String] = []
	var next := RAIL_FROM_Z
	var air := 0
	for i in roundi(20.0 * Engine.physics_ticks_per_second):
		var ball: Vector3 = player.shown_position()
		air += 0 if player.state.grounded else 1
		if ball.z >= next:
			marks.append("%5.1f m/s %4.1f up %2d air" % [player.body().linear_velocity.length(), ball.y - game.ctx.terrain.height(ball.x, ball.z), air])
			air = 0
			next += 10.0
		if next > 60.0:
			break
		var basis: Basis = player.drive_basis
		player.source.hold = {"move": Vector2(Vector3.BACK.dot(basis.x), -Vector3.BACK.dot(basis.z)).limit_length(1.0)}
		await physics_frame
	while marks.size() < 16:
		marks.append("never got here")
	return marks
