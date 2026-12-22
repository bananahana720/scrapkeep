extends SceneTree

# Plays one yard row without a picture and prints what happened. Use: node scripts/yard.mjs <row>
# A simple driver rolls the ball: "ram" straight at them again and again, "past" two metres beside them,
# "circle" round the pack, "still" not at all.

const Game := preload("res://src/game.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const DRIVES := ["ram", "past", "circle", "still"]
const RUN_UP := 26.0
const BESIDE := 2.6
const ROUND := 16.0
const BOOST_AT := 20.0
const BOOST_GAP := 1.6

var _game
var _yard
var _drive := "ram"
var _left := 30.0
var _source := Intent.Scripted.new()
var _target: Node3D
var _back := false
var _boost_in := 0.0


func _initialize() -> void:
	SimClock.ticks = true
	var asked := {}
	for arg in OS.get_cmdline_user_args():
		asked[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	_drive = asked.get("yard-drive", _drive)
	_left = float(asked.get("yard-seconds", _left))
	if not _drive in DRIVES:
		printerr("yard: no drive '%s'. There are: %s" % [_drive, ", ".join(DRIVES)])
		quit(2)
		return
	seed(int(asked.get("yard-seed", 1)))
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(delta: float) -> bool:
	if _yard == null:
		# The game puts the yard in once it is ready to be played.
		_yard = _game.get_node_or_null("Yard") if _game != null else null
		if _yard != null:
			_game.player.source = _source
		return false
	if _yard.pack.is_empty():
		return false
	_left -= delta
	var alive: Array = _yard.pack.filter(func(e): return is_instance_valid(e) and not e.is_dead())
	if _left <= 0.0 or alive.is_empty():
		_finish(alive.size())
		return true
	_boost_in -= delta
	_roll(alive)
	return false


func _roll(alive: Array) -> void:
	var ball: Vector3 = _game.player.ball_position()
	match _drive:
		"still":
			_source.hold = {}
		"circle":
			var out := Vector3(ball.x - YardMap.MIDDLE.x, 0.0, ball.z - YardMap.MIDDLE.y)
			var on := out.normalized().rotated(Vector3.UP, 0.7) * ROUND
			_steer(Vector3(YardMap.MIDDLE.x + on.x, 0.0, YardMap.MIDDLE.y + on.z) - ball)
		_:
			_charge(ball, alive)


# Straight at the nearest one, on past it for a run-up, round, and at it again.
func _charge(ball: Vector3, alive: Array) -> void:
	if not is_instance_valid(_target) or _target.is_dead():
		alive.sort_custom(func(a, b): return a.global_position.distance_squared_to(ball) < b.global_position.distance_squared_to(ball))
		_target = alive[0]
	var to := _target.global_position - ball
	to.y = 0.0
	if _back and to.length() > RUN_UP:
		_back = false
	elif not _back and to.length() < 3.5:
		_back = true
	if _back:
		var v: Vector3 = _game.player.planar_velocity()
		_steer(v if v.length() > 2.0 else -to)
		return
	if _drive == "past":
		to += to.normalized().cross(Vector3.UP) * BESIDE
	_steer(to)
	if to.length() < RUN_UP and _boost_in <= 0.0 and _game.player.planar_velocity().length() < BOOST_AT:
		_boost_in = BOOST_GAP
		_source.press["shift_pressed"] = true


func _steer(way: Vector3) -> void:
	way = way.normalized()
	var basis: Basis = _game.camera.yaw_basis()
	_source.hold = {"move": Vector2(way.dot(basis.x), way.dot(-basis.z))}


func _finish(standing: int) -> void:
	print("yard        %s, seed %d, drive %s: %d of %d still stand" % [_yard.row_id, _yard.run_seed, _drive, standing, _yard.row["kinds"].size()])
	var counts: Array = _yard.tally.keys().map(func(k): return "%s %d" % [k, _yard.tally[k]])
	print("yard        " + ", ".join(counts))
	quit(0)
