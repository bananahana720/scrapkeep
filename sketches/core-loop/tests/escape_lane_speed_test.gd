extends SceneTree
# smoke: timeout=120s fixed-fps=90
# PLANT --plant-push-again -> [a stopped ball gets the lane's speed and never more, 90 Hz]
# PLANT --plant-deaf-lane -> [a ball whose player brakes rolls as if there were no lane, 90 Hz]

# The escape rail's lane gives a slowed ball its speed back: once, never more than it held, at 60, 90 and 120 Hz, with
# the real ball. A ball that
# rolls back out of the lane, across it at that speed or faster along it is left alone, and so is one whose player brakes or steers against it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const Companion := preload("res://src/core/companion.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const HOLD := 24.0
const HIGH := Vector3(0.0, 400.0, 0.0)
const WAY := Vector3.RIGHT
const OVER := 0.5
# The lane tops up what the air takes from a ball at its own speed.
const SAME := 0.15
const TICKS := 14

var t := T.new("escape_lane_speed_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var original := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		for row: Array in [["a stopped ball", Vector3.ZERO], ["a slowed ball", WAY * 9.0], ["a ball going slowly across", Vector3.BACK * 6.0]]:
			var got := await _ride(row[1])
			t.check("%s gets the lane's speed and never more, %d Hz" % [row[0], hz], got["most"] <= HOLD + OVER and got["most"] >= HOLD * 0.75, str(got))
		for row: Array in [["going back", -WAY * 9.0], ["across at full speed", Vector3.BACK * HOLD], ["faster than the lane", WAY * 40.0]]:
			var free := await _ride(row[1], false)
			var got := await _ride(row[1])
			t.check("a ball %s rolls as if there were no lane, %d Hz" % [row[0], hz],
				absf(got["least"] - free["least"]) < SAME and absf(got["most"] - free["most"]) < SAME, "%s, without %s" % [got, free])
		for row: Array in [["brakes", {"brake_held": true}], ["steers against it", {"move": _held(-WAY)}]]:
			var free := await _ride(WAY * 14.0, false, row[1])
			var got := await _ride(WAY * 14.0, true, row[1])
			t.check("a ball whose player %s rolls as if there were no lane, %d Hz" % [row[0], hz],
				absf(got["least"] - free["least"]) < SAME and absf(got["most"] - free["most"]) < SAME, "%s, without %s" % [got, free])
		var along := await _ride(WAY * 14.0, true, {"move": _held(WAY)})
		t.check("one who steers along it still gets its speed, %d Hz" % hz, along["most"] >= HOLD * 0.75, str(along))
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(t.verdict())


# The stick that points `way` with the camera as it stands.
func _held(way: Vector3) -> Vector2:
	var best := Vector2.ZERO
	var most := -INF
	for i in 16:
		var move := Vector2.RIGHT.rotated(TAU * i / 16.0)
		var level: Vector3 = Rules.level_way({"move": move}, _game.player.drive_basis)
		if level.dot(way) > most:
			most = level.dot(way)
			best = move
	return best


# The ball is in the air at the start of a fresh lane, or of none, at `velocity`, with `keys` held.
func _ride(velocity: Vector3, lane := true, keys := {}) -> Dictionary:
	var player = _game.player
	var combat = _game.combat
	combat.escape_lane = {}
	player.reset_to(HIGH)
	await physics_frame
	player.body().set_velocity_now(velocity)
	await physics_frame
	await physics_frame
	if lane:
		combat.escape_lane = {"from": player.ball_position(), "dir": WAY, "length": 60.0, "half_width": 30.0,
			"friction": Companion.ESCAPE_LANE_FRICTION, "hold": HOLD, "until": INF}
	var out := {"most": 0.0, "least": INF}
	_game.player.source.hold = {} if lane and T.plant_active("--plant-deaf-lane") else keys
	for i in TICKS:
		if lane and T.plant_active("--plant-push-again"):
			combat.escape_lane["given"] = Vector3.ZERO
		await physics_frame
		var speed: float = player.planar_velocity().length()
		out["most"] = snappedf(maxf(out["most"], speed), 0.01)
		out["least"] = snappedf(minf(out["least"], speed), 0.01)
	combat.escape_lane = {}
	_game.player.source.hold = {}
	return out
