# smoke: solo timeout=360s (the ball's speed is read tick by tick)
extends SceneTree

# The gate crane's body never stops the ball. The running game and the real ball meet a standing crane on open
# ground and in the Flume's trough, head on at its front and at its side: the ball keeps four fifths of its speed
# and its line, comes out the far side, and a ram still counts once. On its own each speed runs at one rate
# (15 m/s at 60, 22 at 90, 30 at 120, a graze at 90); `-- --all` runs every speed at every rate.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SEED := 31
# Speed, and the rate it runs at on its own. The first is under a good ram.
const RUNS := [[6.0, 90], [15.0, 60], [22.0, 90], [30.0, 120]]
const RATES := [60, 90, 120]
const GOOD_MPS := 14.0
const KEEPS := 0.8
const TURNS_DEG := 10.0
const RUN_UP_M := 16.0
const PAST_M := 6.0
const AFTER_S := 0.5
const OPEN_AT := Vector2(230.0, 480.0)
const TROUGH_ON_M := 60.0
const PARK_M := 40.0
# The crane's front is turned to the ball, or its side is.
const FACINGS := {"front": 0.0, "side": PI * 0.5}

var _game
var _course
var _struck := 0
var _t := preload("res://tests/support/t.gd").new("crane_gives_way_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	# The Flume's trough is a place of the stage: a calm game leaves it out, so calm comes after it is built.
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	_course = _game.world.activities.site("surge_run").course
	while not _course.ready_to_ride():
		await physics_frame
	_game.ctx.calm = true
	var all := "--all" in OS.get_cmdline_user_args()
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for i in 3:
			await physics_frame
		for row: Array in RUNS:
			if not all and row[1] != hz:
				continue
			for place in ["open ground", "in the trough"]:
				await _meet(hz, row[0], place, "")
				for facing: String in FACINGS:
					await _meet(hz, row[0], place, facing)
	Engine.physics_ticks_per_second = usual
	_game.free()
	await physics_frame
	quit(_t.verdict())


# Where the crane stands and the way the ball comes at it, both on the floor.
func _lane(place: String) -> Array:
	if place == "open ground":
		var at: Vector3 = _game.ctx.terrain.drop_point(OPEN_AT.x, OPEN_AT.y, 0.0)
		return [at, Vector3.BACK]
	var d: float = _course.trough.mouth_m + TROUGH_ON_M
	var way: Vector3 = _course.trough.line.tangent(d) * Vector3(1.0, 0.0, 1.0)
	return [_course.trough.line.at(d), way.normalized()]


# One ride past. Without a facing there is no crane: what the ground alone takes.
func _meet(hz: int, speed: float, place: String, facing: String) -> void:
	var lane := _lane(place)
	var at: Vector3 = lane[0]
	var way: Vector3 = lane[1]
	var name := "%d Hz, %.0f m/s, %s, %s: " % [hz, speed, place, facing if facing != "" else "no crane"]
	var from := at - way * RUN_UP_M
	if place == "in the trough":
		from = _course.trough.line.at(_course.trough.mouth_m + TROUGH_ON_M - RUN_UP_M)
	var crane = await _crane(at, way, facing) if facing != "" else null
	_game.player.reset_to(from + Vector3.UP * 1.05, way * speed)
	_game.camera.snap(way)
	_struck = 0
	var heading := way
	var entry := 0.0
	var least := INF
	var turned := 0.0
	var after := 0.0
	var past := false
	for tick in int(4.0 * hz):
		if crane != null:
			crane.judge_afresh()
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var v: Vector3 = _game.player.planar_velocity()
		var along := (ball - at).dot(way)
		# The box on its hook hangs ahead of it: the measure starts before the ball can reach that.
		if entry == 0.0:
			if along > -10.0:
				entry = v.length()
				heading = v.normalized()
			continue
		if along <= PAST_M or after < AFTER_S:
			least = minf(least, v.length())
			turned = maxf(turned, rad_to_deg(heading.angle_to(v.normalized())))
		if along > PAST_M:
			past = true
			after += 1.0 / hz
			if after >= AFTER_S:
				break
	var kept := least / maxf(entry, 0.01)
	_t.check(name + "the ball comes out the far side", past)
	_t.check(name + "it keeps its speed (%.1f of %.1f m/s)" % [least, entry], kept >= KEEPS)
	_t.check(name + "it keeps its line (%.0f degrees off)" % turned, turned <= TURNS_DEG)
	if crane != null:
		var rams := 1 if speed >= GOOD_MPS else 0
		_t.check(name + "a ram counts as before, once (%d good, %d strikes)" % [crane.good_rams, _struck], crane.good_rams == rams and _struck <= 1 and (speed < GOOD_MPS or _struck == 1))
		crane.free()


# Put down with the ball far off: the tick that moves it here sweeps its parts round at a great speed.
func _crane(at: Vector3, way: Vector3, facing: String) -> Node3D:
	_game.player.reset_to(_game.ctx.terrain.drop_point(OPEN_AT.x, OPEN_AT.y + PARK_M, 1.05), Vector3.ZERO)
	var rogue = _game.ctx.spawner.spawn_enemy("rogue_crane", at + Vector3.UP * 4.0)
	rogue.set_physics_process(false)
	rogue.meet(1)
	rogue.global_position = at + Vector3.UP * (rogue.half_height + 0.05)
	# Its front is its -Z: turned against the way the ball comes, or across it.
	rogue.rotation.y = atan2(way.x, way.z) + float(FACINGS[facing])
	_game.player.struck.connect(_on_struck.bind(rogue))
	for i in 2:
		await physics_frame
	return rogue


func _on_struck(enemy: Node3D, _kind: String, _force: float, rogue: Node3D) -> void:
	_struck += int(enemy == rogue)
