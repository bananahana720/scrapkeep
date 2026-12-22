extends SceneTree
# The blast in the Pit, ridden by the real ball in the real park, headless. One line per ride.
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/pit_blast_rides.gd -- [--only=top] [--trace]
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
# name, where on the block at the first shot (x across, z forward from the back edge), speed, holds forward
const RIDES := [
	["top crest", 0.0, 3.0, 0.0, true], ["top middle", 0.0, 28.0, 0.0, true], ["top middle, no input", 0.0, 28.0, 0.0, false],
	["top crest", 0.0, 0.0, 14.0, true], ["top middle", 0.0, 14.0, 14.0, true],
	["top crest", 0.0, -12.0, 30.0, true], ["top middle", 0.0, 8.0, 30.0, true],
	["front near", 0.0, 63.0, 0.0, false], ["front near", 0.0, 60.0, 14.0, true], ["front near", 0.0, 60.0, 30.0, true],
	["far", 10.0, 182.0, 0.0, false], ["far", 10.0, 182.0, 14.0, true], ["far", 10.0, 182.0, 30.0, true],
]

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
	print("ride                   ball   in   out  peak  t_out  air  hurt  stuck  fastest solid")
	for ride: Array in RIDES:
		if only != "" and not String(ride[0]).begins_with(only):
			continue
		for heft: float in [LIGHT, HEAVY]:
			await _ride(ride, heft)
	game.free()
	quit()


func _ride(ride: Array, heft: float) -> void:
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	var blasts: PitBlast = game.world.blasts
	player.heft_of = func() -> float: return heft
	var fwd := blasts.world_of(FACE, Vector3(0, 0, 1)) - blasts.world_of(FACE, Vector3.ZERO)
	var speed: float = ride[3]
	player.source.hold = {}
	player.reset_to(Vector3(-300, -58.9, 108), Vector3.ZERO)
	blasts.crank(FACE)
	while blasts.fuse_left(FACE) > LEAD_S:
		await physics_frame
	var from := blasts.world_of(FACE, Vector3(ride[1], 0.0, ride[2])) - fwd * speed * LEAD_S
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	player.reset_to(from, fwd * speed)
	game.camera.snap(fwd)
	var hz := float(Engine.physics_ticks_per_second)
	var got := {"in": speed, "out": -1.0, "peak": 0.0, "t": 0.0, "air": 0, "ticks": 0, "slow": 0.0, "stuck": false, "solid": 0.0}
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
	print("%-22s %s %4.0f %5.1f %5.1f %6.1f %3d%%  %s  %s" % [ride[0], "light" if heft == LIGHT else "heavy", got["in"], got["out"],
		got["peak"], got["t"], 100 * got["air"] / maxi(1, got["ticks"]), "yes " if blasts.caught_ball(FACE) else "no  ",
		"STUCK" if got["stuck"] else "no"])
