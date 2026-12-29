extends SceneTree

# A player who only holds forward from a park's start gets to that park's first ways. GOALS names them, a park a row.
# (a) from the arrival, as the game drops the ball in, each place is reached in its time at 60, 90 and 120 Hz;
# (b) and with the heading 4 degrees off to either side.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

# Each place: where on the ground plan, how near counts, and within how many seconds of the arrival. `above_y` is for
# a way that stands over the ground, where rolling past underneath is a miss.
const GOALS := {
	# The canal.
	"park_dam": [{"at": [128, -300], "radius_m": 23, "in_s": 8}],
	# The first trough: inside its mouth, and still in it past the edge of the mesa.
	"park_flume": [{"at": [-404, -580], "radius_m": 7, "above_y": 107, "in_s": 8},
		{"at": [-340, -552], "radius_m": 8, "above_y": 100, "in_s": 12.1}],
	# Round the first bend, off the rock on its left.
	"park_sinkhole": [{"at": [-182, -502], "radius_m": 9, "in_s": 7}],
}
const RATES := [60, 90, 120]
const OFF_DEG := [-4.0, 4.0]


# W, and nothing else.
class Forward extends Intent.Source:
	func poll(out) -> void:
		out.clear()
		out.move = Vector2(0.0, 1.0)


var t := T.new("park_start_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(999999.0)
	var was := Engine.physics_ticks_per_second
	var named := 0
	for stage in range(1, game.ctx.stages.COUNT + 1):
		var map := String(game.ctx.stages.of(stage).get("map", ""))
		var file := "res://src/world/park/%s.json" % map
		if map == "" or not FileAccess.file_exists(file):
			continue
		var park: Dictionary = ParkSchema.read_file(file).data
		if not GOALS.has(map):
			continue
		named += 1
		for hz: int in RATES:
			await _case(game, stage, map, park, hz, 0.0)
		for off: float in OFF_DEG:
			await _case(game, stage, map, park, 90, off)
	Engine.physics_ticks_per_second = was
	t.eq("every park with a place to reach was played", named, GOALS.size())
	game.free()
	quit(t.verdict())


func _case(game, stage: int, map: String, park: Dictionary, hz: int, off_deg: float) -> void:
	Engine.physics_ticks_per_second = hz
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	var waited := 0
	while waited < 3000 and not (game.ctx.terrain.rows_ready(stage) and game.ctx.terrain.is_ready(stage) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 10:
		await physics_frame
	var goals: Array = GOALS[map]
	var run_s := 0.0
	for goal: Dictionary in goals:
		run_s = maxf(run_s, float(goal.in_s))
	# The arrival: dropped from the park's own height, carried on at its own speed along its own heading.
	var arrives: Dictionary = park.get("arrives", {})
	var heading: Vector3 = game.ctx.terrain.entry_heading(stage).rotated(Vector3.UP, deg_to_rad(off_deg))
	var drop: Vector3 = game.ctx.terrain.spawn_point(stage) + Vector3.UP * float(arrives.get("drop_m", game.flow.ENTRY_LIFT))
	game.player.reset_to(drop, heading * game.ctx.tuning.f("cruise") * float(arrives.get("speed_cruise", 0.0)))
	game.ctx.camera.snap(heading)
	game.player.source = Forward.new()
	var nearest := []
	var there := []
	var reached := []
	for goal in goals:
		nearest.append(INF)
		there.append(Vector3.ZERO)
		reached.append(-1.0)
	for tick in int(run_s * hz):
		await physics_frame
		var p: Vector3 = game.player.shown_position()
		for i in goals.size():
			var goal: Dictionary = goals[i]
			if reached[i] >= 0.0 or float(tick) / hz > float(goal.in_s) or (goal.has("above_y") and p.y < float(goal.above_y)):
				continue
			var gap := Vector2(p.x, p.z).distance_to(Vector2(float(goal.at[0]), float(goal.at[1])))
			if gap < nearest[i]:
				nearest[i] = gap
				there[i] = p
			if gap <= float(goal.radius_m):
				reached[i] = float(tick) / hz
	for i in goals.size():
		var goal: Dictionary = goals[i]
		var label := "%s (%d, %d) at %d Hz, %+d degrees" % [map, int(goal.at[0]), int(goal.at[1]), hz, int(off_deg)]
		t.check("%s: %s" % ["(a)" if off_deg == 0.0 else "(b)", label], reached[i] >= 0.0,
			"there at %.1f s" % reached[i] if reached[i] >= 0.0 else "%.1f m short, at (%.0f, %.1f, %.0f); ball ended %s" % [
				nearest[i], there[i].x, there[i].y, there[i].z, game.player.shown_position()])
