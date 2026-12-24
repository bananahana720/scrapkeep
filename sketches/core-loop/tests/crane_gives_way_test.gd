# smoke: solo timeout=360s (the ball's speed is read tick by tick)
extends SceneTree

# The gate crane's body never stops the ball. The running game and the real ball meet a standing crane on open
# ground and in the Flume's trough: head on, from behind, from the side, off centre and through the gap between
# its body and the box on its hook. Beside the same line with no crane the ball keeps nine tenths of its speed
# and keeps its line, comes out the far side, and one pass is one blow, box and body counted as one machine.
# The crane gives it nothing either: with it the ball never comes out further or faster than without it.
# On its own it runs every case at the game's 90 steps a second, and head on and from behind at 60 and 120;
# `-- --all` runs everything at every rate, `-- --speed=6` the rides at that speed alone.
# Plant: -- --plant-push (the ball is pushed 1 m/s on as it passes the crane).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SEED := 31
# Each case: which way the crane's front is turned from the ball, how far beside its middle the ball runs, and
# how far toward its front. In the last the ball goes between the body and the box, and touches neither.
const CASES := {
	"head on": [0.0, 0.0, 0.0],
	"from behind": [PI, 0.0, 0.0],
	"from the side": [PI * 0.5, 0.0, 0.0],
	"off centre": [0.0, 1.8, 0.0],
	"through the gap": [PI * 0.5, 0.0, 4.55],
}
const GAP := "through the gap"
const BOTH_ENDS := ["head on", "from behind"]
# Speed, the rate, and the cases it runs on its own.
const RUNS := [
	[6.0, 90, ["head on", "from the side"]],
	[15.0, 90, ["head on", "from behind", "from the side", "off centre", GAP]],
	[22.0, 90, ["head on", "from behind", "from the side", "off centre", GAP]],
	[30.0, 90, ["head on", "from behind", "from the side", "off centre", GAP]],
	[22.0, 60, BOTH_ENDS],
	[30.0, 120, BOTH_ENDS],
]
const RATES := [90, 60, 120]
const GOOD_MPS := 14.0
const KEEPS := 0.9
# A ball under this strikes nothing; one this fast has lost too little by the touch to be under a good ram.
const STRIKES_MPS := 10.0
# The ball's ram speed, a little under: a slower one that a slope brings up to it may strike.
const RAM_MPS := 7.6
const SURE_GOOD_MPS := 18.0
const TURNS_DEG := 10.0
const RUN_UP_M := 16.0
# Just beyond all that hangs from it. Further out the ground's own seams tell, not the crane.
const PAST_M := 10.0
# The longest a ride is watched: the slowest needs it to get past.
const RIDE_S := 9.0
# What two rides on the same line differ by with nothing to tell them apart.
const SAME_M := 0.5
const SAME_MPS := 0.5
# Flat ground with nothing on it, 45 m before and 25 m after, 6 m to each side.
const OPEN_AT := Vector2(210.0, 400.0)
const TROUGH_ON_M := 60.0
const PARK_M := 40.0
var _game
var _course
var _crane_node
var _struck := 0
var _struck_mps := INF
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
	# What building the Flume left there is stopped, and what it had already thrown comes down before the first ride.
	for enemy in get_nodes_in_group("enemy"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
	_game.player.struck.connect(_on_struck)
	var all := "--all" in OS.get_cmdline_user_args()
	var only := 0.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--speed="):
			only = float(argument.get_slice("=", 1))
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for i in 3:
			await physics_frame
		for row: Array in RUNS:
			var cases: Array = row[2]
			if only > 0.0 and not is_equal_approx(row[0], only):
				continue
			if all:
				cases = CASES.keys()
			elif row[1] != hz:
				continue
			for place in ["open ground", "in the trough"]:
				# What the ground alone takes on a line, which the ride with a crane on it is held against.
				var alone := {}
				# The first ride down the trough starts what runs in it, and is unlike every later one.
				if place == "in the trough":
					await _meet(hz, row[0], place, "head on", {})
				for case: String in cases:
					# The trough bends: a line through the gap on the flat is not one there.
					if case == GAP and place == "in the trough":
						continue
					# Off the middle, the line depends on which way the crane is turned.
					var key := [CASES[case][1], CASES[case][2], CASES[case][0] if CASES[case][2] != 0.0 else 0.0]
					if not alone.has(key):
						alone[key] = await _meet(hz, row[0], place, case, {})
					await _meet(hz, row[0], place, case, alone[key])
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


# One ride past. With nothing to be held against there is no crane.
func _meet(hz: int, speed: float, place: String, case: String, alone: Dictionary) -> Dictionary:
	var lane := _lane(place)
	var at: Vector3 = lane[0]
	var way: Vector3 = lane[1]
	var with_crane := not alone.is_empty()
	var name := "%d Hz, %.0f m/s, %s, %s: " % [hz, speed, place, case]
	var from := at - way * RUN_UP_M
	if place == "in the trough":
		from = _course.trough.line.at(_course.trough.mouth_m + TROUGH_ON_M - RUN_UP_M)
	var turn: float = atan2(way.x, way.z) + float(CASES[case][0])
	from += way.cross(Vector3.UP).normalized() * float(CASES[case][1]) + Basis(Vector3.UP, turn) * Vector3.FORWARD * float(CASES[case][2])
	var crane = await _crane(at, turn) if with_crane else null
	_game.player.reset_to(from + Vector3.UP * 1.05, way * speed)
	_game.camera.snap(way)
	# A stray left over from building the Flume, or thrown in there since, must not stand in for the crane, nor strike a
	# slow ball on its way. Switched off it still can, so it goes.
	for enemy in get_nodes_in_group("enemy"):
		if enemy != crane:
			enemy.remove_from_group("enemy")
			enemy.queue_free()
	_struck = 0
	_struck_mps = INF
	var entry := 0.0
	var least := INF
	var out := Vector3.ZERO
	var past := false
	var far := -INF
	var pushed := not "--plant-push" in OS.get_cmdline_user_args()
	for tick in int(RIDE_S * hz):
		# It stands without its own tick: until the first blow it is told the ball's speed afresh.
		if crane != null and _struck == 0:
			crane.judge_afresh()
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var v: Vector3 = _game.player.planar_velocity()
		var along := (ball - at).dot(way)
		far = maxf(far, along)
		if crane != null and not pushed and along > 0.0:
			pushed = true
			_game.player.reset_to(ball, _game.player.state.velocity + way)
		# The box on its hook hangs ahead of it: the measure starts before the ball can reach that.
		if entry == 0.0:
			if along > -10.0:
				entry = v.length()
			continue
		least = minf(least, v.length())
		if along > PAST_M:
			out = v
			past = true
			break
	_t.check(name + ("" if with_crane else "(without it) ") + "the ball comes out the far side", past)
	if crane != null:
		print("     %s%.1f m past its middle at %.1f m/s with it, %.1f m at %.1f m/s without it" % [name, far, out.length(), alone.far, alone.out.length()])
		var off := rad_to_deg(out.angle_to(alone.out))
		_t.check(name + "it keeps its speed (%.1f at the least, %.1f without it)" % [least, alone.least], least >= KEEPS * alone.least)
		_t.check(name + "it keeps its line (%.0f degrees off the ride without it)" % off, past and off <= TURNS_DEG)
		_t.check(name + "it comes out no further and no faster than without it", far <= alone.far + SAME_M and out.length() <= alone.out.length() + SAME_MPS)
		var blows := 1 if speed >= STRIKES_MPS and case != GAP else 0
		var good: bool = blows == 1 and speed >= SURE_GOOD_MPS
		var counted: bool = _struck == blows and crane.good_rams <= blows and (not good or crane.good_rams == 1)
		if speed < STRIKES_MPS:
			counted = _struck <= 1 and _struck_mps >= RAM_MPS
		_t.check(name + "one pass is one blow at most, and none under ram speed (%d, %d of them good)" % [_struck, crane.good_rams], counted)
		crane.free()
		_crane_node = null
	return {"least": least, "out": out, "far": far}


# Put down with the ball far off: the tick that moves it here sweeps its parts round at a great speed. Its
# front is its -Z.
func _crane(at: Vector3, turn: float) -> Node3D:
	_game.player.reset_to(_game.ctx.terrain.drop_point(OPEN_AT.x, OPEN_AT.y - PARK_M, 1.05), Vector3.ZERO)
	var rogue = _game.ctx.spawner.spawn_enemy("rogue_crane", at + Vector3.UP * 4.0)
	rogue.set_physics_process(false)
	rogue.meet(1)
	rogue.global_position = at + Vector3.UP * (rogue.half_height + 0.05)
	rogue.rotation.y = turn
	_crane_node = rogue
	for i in 2:
		await physics_frame
	return rogue


func _on_struck(enemy: Node3D, _kind: String, force: float) -> void:
	if enemy == _crane_node:
		_struck += 1
		_struck_mps = minf(_struck_mps, force)
