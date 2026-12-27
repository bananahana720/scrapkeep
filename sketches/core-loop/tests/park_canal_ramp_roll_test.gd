extends SceneTree
# smoke: timeout=300s fixed-fps=60
# Two jump ramps of the Flume that were moved. main_canal_kicker stood on the canal's sloping side with a level front
# edge: at one end that edge was 1.03 m over the ground, so a ball at 15 m/s was stopped by a solid lower than itself.
# tally_field_kicker lay inside the rock that was put over it.
# (a) The front edge lies flush: read by rays from above, the ramp stands at most FLUSH_M over the ground, plus its own
#     rise, over its whole width.
# (b) A ball that comes from the front, straight or up to 30 degrees aside, at 15 and 30 m/s and 60, 90 and 120 Hz,
#     keeps KEEP of its speed over the front edge. The climb is not a loss: speed is read with the height put back in.
# (c) A ball that jumps off the high bank by the trestle hollow, straight or 10 degrees aside, comes down DROP_M or
#     more below and rolls on: AFTER_S after it lands it still makes AFTER_MPS. A jump against a steep bank fails
#     this. All speeds and turns at the game's 90 Hz; at 60 and 120 Hz three speeds, straight.
# Evidence limit: a scripted ball with no one steering it; no look or feel claim. A ball whose centre passes beside the
# ramp and clips its flank is not rolled here.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 2
const PARK := "res://src/world/park/park_flume.json"
const ROWS := ["main_canal_kicker", "tally_field_kicker"]
const FLUSH_M := 0.10
const KEEP := 0.95
const RATES := [60, 90, 120]
const SPEEDS := [15.0, 30.0]
const TURNS_DEG := [-30.0, 0.0, 30.0]
# Shares of the ramp's width.
const ASIDE := [-0.375, 0.0, 0.375]
const DROP_M := {"tally_field_kicker": 15.0}
const JUMP_SPEEDS := [22.0, 26.0, 30.0, 37.0, 45.0]
const JUMP_TURNS_DEG := [-10.0, 0.0, 10.0]
const AFTER_S := 1.0
const AFTER_MPS := 15.0
const RUN_M := 8.0
# Speed before is read this long before now, so a stop spread over a few ticks still counts as one.
const WINDOW_S := 0.1

var t := T.new("park_canal_ramp_roll_test")
var game
var source := Intent.Scripted.new()
var ramp := ""
var mid := Vector3.ZERO
var along := Vector3.ZERO
var across := Vector3.ZERO
var size := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	var waited := 0
	while waited < 6000 and not (terrain.rows_ready(STAGE) and terrain.is_ready(STAGE) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 30:
		await physics_frame
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var found := 0
	for row: Dictionary in park["park_rows"]:
		if row["id"] in ROWS:
			found += 1
			ramp = row["id"]
			var yaw := deg_to_rad(float(row["yaw_deg"]))
			along = Vector3(sin(yaw), 0.0, cos(yaw))
			across = Vector3(cos(yaw), 0.0, -sin(yaw))
			mid = Vector3(row["at"][0], 0.0, row["at"][1])
			size = Vector3(row["size"][0], row["size"][1], row["size"][2])
			_edge()
			for hz: int in RATES:
				Engine.physics_ticks_per_second = hz
				await _rolls(hz)
				await _jump(hz)
	t.check("the Flume has the ramps", found == ROWS.size(), "%d of %d" % [found, ROWS.size()])
	quit(t.verdict())


func _edge() -> void:
	var space := game.player.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var worst := 0.0
	var seen := 0
	for ahead: float in [0.1, 0.3, 0.6, 1.0]:
		for step in range(-9, 10):
			var at := mid + along * (ahead - size.x * 0.5) + across * (size.z * 0.049 * step)
			var ground := float(game.ctx.terrain.height(at.x, at.z))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, ground + 8.0, at.z), Vector3(at.x, ground - 1.0, at.z)))
			if hit.is_empty():
				continue
			seen += 1
			worst = maxf(worst, hit["position"].y - ground - ahead * size.y / size.x)
	t.check(ramp + ": rays reach the front edge", seen > 60, "%d of 76" % seen)
	t.check(ramp + ": the front edge lies flush over its whole width", worst <= FLUSH_M, "%.2f m over the ground" % worst)


func _rolls(hz: int) -> void:
	for turn: float in TURNS_DEG:
		for share: float in ASIDE:
			for speed: float in SPEEDS:
				var aside := share * size.z
				var kept := await _roll(along.rotated(Vector3.UP, deg_to_rad(turn)), aside, speed)
				t.check("%s: %d Hz, %.0f m/s, %.0f degrees, %.1f m aside keeps its speed" % [ramp, hz, speed, turn, aside], kept >= KEEP,
					"%.1f%% kept" % (kept * 100.0))


# Where a ball that rolls up the middle comes down, and how fast it still is after that.
func _jump(hz: int) -> void:
	if not DROP_M.has(ramp):
		return
	var lip := mid + along * size.x * 0.5
	var start := float(game.ctx.terrain.height(lip.x, lip.z))
	var game_rate := hz == 90
	for turn: float in (JUMP_TURNS_DEG if game_rate else [0.0]):
		for speed: float in (JUMP_SPEEDS if game_rate else [22.0, 30.0, 45.0]):
			await _roll(along.rotated(Vector3.UP, deg_to_rad(turn)), 0.0, speed)
			var far := 0.0
			var ground := 0.0
			for tick in 5 * hz:
				await physics_frame
				var ball: Vector3 = game.player.shown_position()
				far = (ball - mid).dot(along)
				ground = float(game.ctx.terrain.height(ball.x, ball.z))
				if far > size.x * 0.5 + 2.0 and ball.y - ground < Tuning.RADIUS + 0.15:
					break
			for tick in int(AFTER_S * hz):
				await physics_frame
			var after: float = game.player.state.velocity.length()
			var what := "%s: %d Hz, %.0f m/s, %.0f degrees" % [ramp, hz, speed, turn]
			t.check(what + ", the jump leads down", start - ground >= float(DROP_M[ramp]), "%.1f m down, %.0f m far" % [start - ground, far])
			t.check(what + ", the ball rolls on after it lands", after >= AFTER_MPS, "%.1f m/s" % after)


# The least share of its speed that the ball keeps within WINDOW_S on its way over the front edge.
func _roll(heading: Vector3, aside: float, speed: float) -> float:
	var player = game.player
	var ground := Callable(game.ctx.terrain, "height")
	var from := mid - along * (size.x * 0.5) + across * aside - heading * RUN_M
	var here := float(ground.call(from.x, from.z))
	var slope := float(ground.call(from.x + heading.x, from.z + heading.z)) - here
	source.hold = {}
	player.reset_to(Vector3(from.x, here + Tuning.RADIUS * 1.03, from.z), Vector3(heading.x, slope, heading.z).normalized() * speed)
	var gravity: float = player.tuning.f("gravity")
	var back := int(ceil(WINDOW_S * Engine.physics_ticks_per_second))
	var past: Array[Vector2] = []
	var kept := 1.0
	for tick in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		var ball: Vector3 = player.shown_position()
		var v: float = player.state.velocity.length()
		past.append(Vector2(v, ball.y))
		if (ball - from).dot(heading) > RUN_M + 4.0:
			break
		if past.size() > back and tick > back + 2:
			var before := past[past.size() - 1 - back]
			var now := sqrt(maxf(0.0, v * v + 2.0 * gravity * (ball.y - before.y)))
			kept = minf(kept, now / maxf(before.x, 0.1))
	return kept
