extends SceneTree

# Whatever way the ball takes into a park, it meets the machine that runs off (runner.gd), at 60 and 120 Hz.
# (a) on every way the machine is in the picture for two seconds, near and with nothing before it, and bolts from the ball;
# (b) it drives there: from tick to tick it never moves farther than a machine at its pace does, seen or not;
# (c) it still crosses in front of a ball that comes down the middle (runner_cross_test).
# Planted: a machine that waits at its first place is not met on the long way round the east side.
# smoke: solo timeout=900s

const Game := preload("res://src/game.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Runner := preload("res://src/world/runner.gd")
const RunnerRows := preload("res://src/world/runner_rows.gd")
const RunnerChase := preload("res://tests/support/runner_chase.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RATES := [60, 120]
const SEEN_S := 2.0
const AFTER_S := 4.0
const REACHED_M := 14.0
const TURNS_MPS := 3.0
const LATE_S := 20.0
const STEP_SLACK := 1.25
# By machine: the ways in, x and z. A ball rolls along `points` at `pace`. One with `each_s` was ridden like that: it is
# at the next point each time so many seconds have passed.
const WAYS := {
	"bench_cart": [
		{"name": "the long way round the east side", "each_s": 2.0, "planted": true, "points": [
			[12, -333], [29, -315], [18, -294], [-7, -284], [-23, -310], [-34, -316], [-46, -289], [-48, -265], [-8, -264], [32, -252],
			[55, -210], [75, -172], [101, -137], [142, -143], [173, -161], [183, -178], [154, -186], [135, -162], [128, -132], [126, -120],
			[132, -147], [130, -176], [143, -187], [125, -189], [97, -177], [84, -160], [103, -174], [106, -186], [116, -175], [132, -178],
			[156, -183], [183, -172], [201, -170], [213, -180], [210, -158], [213, -138], [210, -110], [206, -84], [202, -97], [206, -86],
			[203, -103], [228, -101], [228, -93], [218, -95], [205, -99], [199, -84], [202, -96], [213, -102], [227, -101], [221, -76],
			[218, -48], [219, -24], [245, -28], [241, -32], [220, -25], [200, -6], [197, 26], [199, 55], [196, 84], [188, 111],
			[179, 136], [168, 162], [153, 186]]},
		{"name": "down the middle", "pace": 14.0, "points": [[0, -300], [0, 40]]},
		{"name": "down the west side", "pace": 16.0, "points": [[-40, -290], [-110, -230], [-180, -170], [-200, -60], [-190, 0], [-170, 110]]},
		{"name": "straight down the east side", "pace": 20.0, "points": [[40, -290], [120, -230], [170, -170], [180, -60], [180, 0], [190, 110]]},
	],
	"deck_bucket": [
		{"name": "down the middle", "pace": 14.0, "points": [[0, -120], [0, 110]]},
		{"name": "along the west edge", "pace": 14.0, "points": [[-20, -120], [-130, -105], [-145, 0], [-135, 110]]},
		{"name": "along the east edge", "pace": 14.0, "points": [[20, -118], [80, -100], [95, -40], [130, 20], [115, 110]]},
		{"name": "slantwise over the deck", "pace": 14.0, "points": [[40, -120], [-100, -60], [40, 30], [80, 90], [0, 105], [-80, 60]]},
	],
}

var _t := preload("res://tests/support/t.gd").new("runner_meet_test")
var _game
var _rider: RunnerChase


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_rider = RunnerChase.new(_game)
	_rider.boosts = false
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.force_warden = true
	_game.ctx.calm = true
	var hz := Engine.physics_ticks_per_second
	for stage in range(1, ParkDefs.COUNT + 1):
		for row: Dictionary in RunnerRows.of(String(ParkDefs.DEFS[stage - 1].get("map", ""))):
			for way: Dictionary in WAYS[row.id]:
				for rate: int in RATES:
					Engine.physics_ticks_per_second = rate
					await _met(row, stage, way)
				if way.has("planted"):
					var stood := await _ride(row, stage, way, false)
					_t.check("planted: one that waits at its first place is not met on %s" % way.name, stood.seen == 0.0 and stood.bolts == INF,
						"%.1f s in the picture" % stood.seen)
	_t.check("machines were met", _t.checks > 0)
	Engine.physics_ticks_per_second = hz
	_game.free()
	quit(_t.verdict())


func _met(row: Dictionary, stage: int, way: Dictionary) -> void:
	var out := await _ride(row, stage, way, true)
	var label := "%s, %s, at %d Hz" % [row.id, way.name, Engine.physics_ticks_per_second]
	_t.check(label + ": it comes into the picture", out.seen >= SEEN_S, "%.1f s of it" % out.seen)
	_t.check(label + ": it bolts from the ball", out.bolts < INF, "never nearer than %.0f m" % out.nearest)
	_t.check(label + ": it drove there", out.jump <= STEP_SLACK, "%.2f of a step at most" % out.jump)
	print("  %s: first seen %.0f m off after %.1f s, bolts %.0f m off after %.1f s, %.1f s in the picture, nearest %.0f m, came to point %d of %d%s" % [
		label, out.first_m, out.first_s, out.bolts_m, out.bolts, out.seen, out.nearest, out.reached, way.points.size() - 1, ", some of it on a cable" if out.rode else ""])


func _ride(row: Dictionary, stage: int, way: Dictionary, seeks: bool) -> Dictionary:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	_game.run.stage_time = Runner.PARK_S
	var runner: Runner = _game.world.get_node("Runner_" + String(row.id))
	runner.seeks = seeks
	var points: Array = way.points.map(func(at: Array): return Vector2(at[0], at[1]))
	var tick := 1.0 / Engine.physics_ticks_per_second
	var out := {"seen": 0.0, "first_m": INF, "first_s": INF, "bolts": INF, "bolts_m": INF, "nearest": INF, "jump": 0.0, "reached": 0, "rode": false}
	var clock := 0.0
	_rider.place(points[0], points[1], way.get("pace", 14.0))
	while clock < _limit(way, points) and clock < out.bolts + AFTER_S:
		var before := runner.global_position
		if way.has("each_s"):
			_carry(points, clock / float(way.each_s))
			out.reached = int(clock / float(way.each_s))
		else:
			if out.reached == points.size() - 1:
				break
			if _rider.at().distance_to(points[out.reached + 1]) < REACHED_M:
				out.reached += 1
				continue
			_rider.steer(points[out.reached + 1], way.pace)
			# A player turns the camera with the ball.
			var rolls: Vector3 = _game.player.planar_velocity()
			if rolls.length() > TURNS_MPS:
				_game.camera.snap(rolls.normalized())
		await physics_frame
		clock += tick
		out.rode = out.rode or _game.ctx.carry.carried()
		var moved := runner.global_position - before
		if runner.rams == 0:
			out.jump = maxf(out.jump, Vector2(moved.x, moved.z).length() / (Runner.PACE[0] * tick))
		var off := runner.global_position.distance_to(_game.player.ball_position())
		out.nearest = minf(out.nearest, off)
		if _rider.sees(runner):
			out.seen += tick
			if out.first_s == INF:
				out.first_s = clock
				out.first_m = off
		if runner.state == Runner.RUNNING and out.bolts == INF:
			out.bolts = clock
			out.bolts_m = off
	_game.player.source.hold = {}
	return out


func _limit(way: Dictionary, points: Array) -> float:
	if way.has("each_s"):
		return (points.size() - 1) * float(way.each_s)
	var long := 0.0
	for i in range(1, points.size()):
		long += points[i].distance_to(points[i - 1])
	return long / float(way.pace) + LATE_S


# The ball as it was then: on the ground between two points, and the camera looks where it goes.
func _carry(points: Array, at: float) -> void:
	var from := mini(int(at), points.size() - 2)
	var leg: Vector2 = points[from + 1] - points[from]
	var spot: Vector2 = points[from] + leg * (at - from)
	var heading := Vector3(leg.x, 0.0, leg.y)
	_game.player.reset_to(_game.ctx.terrain.drop_point(spot.x, spot.y, Tuning.RADIUS + 0.2), heading)
	_game.camera.snap(heading.normalized())
