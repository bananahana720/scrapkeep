extends SceneTree

# How far a look and a held key bend a flight: the sail (Space held under an open sky) and the bare fall.
#   godot --headless --fixed-fps 90 --script res://tools/sail_table.gd -- [--hz=90] [--sail-turn=<m/s2>]
# Every ball flies along -Z at the named speed. The view stands still, turned right by the named
# angle. Every case flies at once, far from the others, and is read after 2, 2.5 and 4 seconds.

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const KEYS := {"none": Vector2.ZERO, "W": Vector2(0, 1), "W+A": Vector2(-1, 1), "W+D": Vector2(1, 1), "D": Vector2(1, 0), "S": Vector2(0, -1)}
const SPEEDS := [14.0, 25.0, 40.0]
const VIEWS := [0, 35, 45, 90]
const READ_AT := [2.0, 2.5, 4.0]

var _balls := []
var _hz := 90
var _turn := -1.0
var _tick := 0


func _initialize() -> void:
	for arg in AppShell.cli_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.get_slice("=", 1))
		elif arg.begins_with("--sail-turn="):
			_turn = float(arg.get_slice("=", 1))
	Engine.physics_ticks_per_second = _hz
	for sail in [true, false]:
		for speed in SPEEDS:
			for view in VIEWS:
				for keys in KEYS:
					_ball({"sail": sail, "speed": speed, "view": view, "keys": keys})


func _ball(row: Dictionary) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	var player := PlayerBall.new()
	world.add_child(player)
	var from := Vector3(400.0 * _balls.size(), 3000.0, 0.0)
	var tuning := Tuning.new()
	if _turn >= 0.0:
		tuning.set_value("sail_turn", _turn)
	player.setup(tuning, events, from)
	var source := Intent.Scripted.new()
	source.hold = {"move": KEYS[row["keys"]], "jump_held": row["sail"]}
	player.source = source
	player.kit.open_sky = row["sail"]
	player.drive_basis = Basis(Vector3.UP, -deg_to_rad(row["view"]))
	player.reset_to(from, Vector3(0, -0.5, -float(row["speed"])))
	player.state.air_actions = 0
	row.merge({"player": player, "from": from, "seen": []})
	_balls.append(row)


func _physics_process(_delta: float) -> bool:
	_tick += 1
	for at in READ_AT:
		if _tick == roundi(at * _hz) + 1:
			for ball in _balls:
				var v: Vector3 = ball["player"].state.velocity
				var gone: Vector3 = ball["player"].ball_position() - ball["from"]
				ball["seen"].append("%+.0f / %.0f / %+.0f° / %.1f / %.0f" % [gone.x, -gone.z, rad_to_deg(Vector2(0, -1).angle_to(Vector2(v.x, v.z))),
					Vector2(v.x, v.z).length(), -gone.y])
	if _tick <= roundi(READ_AT[-1] * _hz) + 1:
		return false
	print("right m / forward m / heading / flat speed / fallen m")
	for sail in [true, false]:
		for speed in SPEEDS:
			print("\n%s from %.0f m/s" % ["sail" if sail else "bare fall", speed])
			print("| view | keys | after 2 s | after 2.5 s | after 4 s |\n|---|---|---|---|---|")
			for ball in _balls:
				if ball["sail"] == sail and ball["speed"] == speed:
					print("| %d° right | %s | %s |" % [ball["view"], ball["keys"], " | ".join(ball["seen"])])
	quit(0)
	return true
