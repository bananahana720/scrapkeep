extends SceneTree

# The steering table: how tight each pair of keys turns the real ball, and what it costs.
#   godot --headless --fixed-fps 90 --script res://tools/steer_table.gd -- [--hz=90] [--quick] [--old-steer] [--json=<file>]
# Every row starts at the named speed, straight ahead along -Z, keys held for one second.
#   view held    the camera keeps looking where the ball first went, as a hand off the mouse leaves it
#   view turned  the camera looks along the travel on every tick, as a hand that follows with the mouse
# Radius is the ground covered divided by the angle turned in that second. On the bank D is uphill,
# and "none" shows how far the slope alone turns the ball. "sprint ends" presses the keys as a sprint
# runs out, and "water tube" is ground that turns the ball itself, without what the tube adds.

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const KEYS := {"none": Vector2.ZERO, "W": Vector2(0, 1), "D": Vector2(1, 0), "W+A": Vector2(-1, 1), "W+D": Vector2(1, 1),
	"S": Vector2(0, -1), "S+A": Vector2(-1, -1), "S+D": Vector2(1, -1), "W+halfD": Vector2(0.5, 1), "W+D+brake": Vector2(1, 1),
	"W+D, sprint ends": Vector2(1, 1), "W+D, water tube": Vector2(1, 1)}
const SPEEDS := [10.0, 12.0, 14.0, 16.0, 18.0, 20.0, 25.0, 30.0, 40.0]
const BANK_DEG := 25.0
const BANK_AT := Vector3(0.0, 500.0, 0.0)
const SETTLE_S := 1.0 / 15.0

var _player
var _source := Intent.Scripted.new()
var _queue := []
var _row := {}
var _rows := []
var _tick := 0
var _hz := 90
var _settle := 0
var _json := ""
var _quick := false
var _old := false


func _initialize() -> void:
	for arg in AppShell.cli_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.get_slice("=", 1))
		elif arg == "--old-steer":
			_old = true
		elif arg == "--quick":
			_quick = true
		elif arg.begins_with("--json="):
			_json = arg.get_slice("=", 1)
	Engine.physics_ticks_per_second = _hz
	_settle = roundi(SETTLE_S * _hz)
	var world := Node3D.new()
	root.add_child(world)
	_plane(world, Vector3.ZERO, 0.0)
	_plane(world, BANK_AT, BANK_DEG)
	var events := GameEvents.new()
	world.add_child(events)
	_player = PlayerBall.new()
	world.add_child(_player)
	var tuning := Tuning.new()
	if _old:
		tuning.set_option("steer_at_speed", "off")
	_player.setup(tuning, events, Vector3(0, 1.02, 0))
	_player.source = _source
	for ground in ["flat", "bank"] if _quick else ["flat", "bank", "air"]:
		for view in ["held", "turned"]:
			for keys in ["none", "W", "D", "W+A", "W+D", "W+D+brake", "W+D, sprint ends", "W+D, water tube"] if _quick else KEYS.keys():
				for speed in SPEEDS:
					_queue.append({"ground": ground, "view": view, "keys": keys, "from": speed})


func _plane(world: Node3D, at: Vector3, tilt: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 400)
	shape.shape = box
	body.add_child(shape)
	body.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(tilt)), at)
	body.position -= body.basis.y
	world.add_child(body)


func _begin(row: Dictionary) -> void:
	_row = row
	_tick = 0
	var at := Vector3(0, 1.02, 0)
	if row["ground"] == "bank":
		at = BANK_AT + Basis(Vector3.BACK, deg_to_rad(BANK_DEG)).y * 1.02
	elif row["ground"] == "air":
		at = Vector3(0, 200, 0)
	_source.hold = {}
	_player.drive_basis = Basis.IDENTITY
	_player.reset_to(at, Vector3(0, 0, -float(row["from"])))


func _physics_process(_delta: float) -> bool:
	if _row.is_empty():
		if _queue.is_empty():
			_finish()
			return true
		_begin(_queue.pop_front())
		return false
	var v: Vector3 = _player.state.velocity
	var flat := Vector3(v.x, 0, v.z)
	if String(_row["keys"]).ends_with("water tube"):
		_player.steered_by_ground()
	_tick += 1
	if _tick < _settle:
		return false
	if _tick == _settle:
		_row.merge({"v0": flat.length(), "arc": 0.0, "turn": 0.0, "dir": flat, "most": 0.0})
		_source.hold = {"move": KEYS[_row["keys"]], "brake_held": String(_row["keys"]).ends_with("brake")}
		if String(_row["keys"]).ends_with("sprint ends"):
			_player.state.steer_boost = Augments.SPRINT_CRUISE
		return false
	_row["arc"] += flat.length() / _hz
	_row["turn"] += (_row["dir"] as Vector3).signed_angle_to(flat, Vector3.DOWN) if flat.length() > 0.1 else 0.0
	_row["dir"] = flat
	if _row["view"] == "turned" and flat.length() > 0.5:
		_player.drive_basis = Basis.looking_at(flat)
	if _tick >= _settle + _hz:
		_row["v1"] = flat.length()
		_row["deg"] = rad_to_deg(_row["turn"])
		_row["radius"] = _row["arc"] / absf(_row["turn"]) if absf(_row["turn"]) > 0.002 else INF
		_rows.append(_row)
		_row = {}
	return false


func _finish() -> void:
	for ground in ["flat", "bank", "air"]:
		for view in ["held", "turned"]:
			print("\n%s, view %s: radius m / degrees turned / speed after 1 s" % [ground, view])
			print("| keys | " + " | ".join(SPEEDS.map(func(s): return "%d" % s)) + " |")
			print("|---" .repeat(SPEEDS.size() + 1) + "|")
			for keys in KEYS:
				var cells := []
				for r in _rows:
					if r["ground"] == ground and r["view"] == view and r["keys"] == keys:
						cells.append("%s / %+.0f° / %.1f" % ["∞" if r["radius"] > 9999.0 else "%.0f" % r["radius"], r["deg"], r["v1"]])
				if not cells.is_empty():
					print("| %s | %s |" % [keys, " | ".join(cells)])
	if _json != "":
		var file := FileAccess.open(_json, FileAccess.WRITE)
		for r in _rows:
			r.erase("dir")
		file.store_string(JSON.stringify(_rows, " "))
	quit(0)
