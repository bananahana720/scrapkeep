extends SceneTree
# The real PlayerBall against the machines on a flat floor: chain length and speed after each hit over
# entry speed, entry angle, ball weight and tick rate. `--part=60` (or 90, 120, weight, nohelp) runs one share of it. Evidence limit: flat floor, no park, no feel.

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Machines := preload("res://src/world/throw_machines.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(111.0, 100.0)
const HEADING_DEG := -26.5
const SPEEDS := [14.0, 26.0, 35.0]
const ANGLES := [-12.0, -6.0, 0.0, 6.0, 12.0]
const MASSES := {"light": 3.0, "game": 6.0, "heavy": 24.0}
const RATES := [60, 90, 120]
const RUN_S := 9.0
const QUIET_S := 3.5
const HOLDS := ["none", "forward", "steer"]
const ROWS := "res://src/world/park/throws/park_pit.json"

var _t := T.new("throw_machines_test")
var _world: Node3D
var _player
var _source := Intent.Scripted.new()
var _machines
var _least := {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1600.0, 2.0, 1600.0)
	body.add_child(shape)
	body.position.y = -1.0
	_world.add_child(body)
	var events := GameEvents.new()
	_world.add_child(events)
	_player = PlayerBall.new()
	_world.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3(0.0, 1.0, -300.0))
	_player.source = _source
	_machines = Machines.new()
	_world.add_child(_machines)
	_machines.setup(JSON.parse_string(FileAccess.get_file_as_string(ROWS))["throw_rows"][0]["machines"], func(_x: float, _z: float) -> float: return 0.0, 26.0)
	var part := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
	for rate in RATES:
		if part in ["", str(rate)]:
			for hold in HOLDS:
				await _table(rate, "game", hold)
	for mass in ["light", "heavy"]:
		if part in ["", "weight"]:
			for hold in HOLDS:
				await _table(90, mass, hold)
	if part in ["", "nohelp"]:
		_machines.help = 0.0
		for hold in HOLDS:
			await _table(90, "game", hold)
	for id in _least:
		_t.check("%s never costs speed" % id, _least[id] > 0.0, "least gain %.2f m/s" % _least[id])
	quit(1 if _t.failures > 0 else 0)


func _table(rate: int, mass: String, hold: String) -> void:
	Engine.physics_ticks_per_second = rate
	_player.active_body().mass = MASSES[mass]
	var reached := [0, 0, 0, 0, 0]
	for speed in SPEEDS:
		for angle in ANGLES:
			var hits: Array = await _shot(speed, angle, hold)
			for i in mini(hits.size(), 4) + 1:
				reached[i] += 1
			var line := ""
			for h in hits:
				_least[h.id] = minf(_least.get(h.id, INF), h.left - h.came)
				line += " %s(%.0f>%.0f low%.0f t%.2f off%+.0f bend%+.0f)" % [h.id, h.came, h.left, h.get("low", 0.0),
					h.tick / float(rate), rad_to_deg(h.off), rad_to_deg(h.bend)]
			print("ROW " + ("" if _machines.help > 0.0 else "NOHELP ") + "%d %s %s v%.0f a%+.0f n%d%s" % [rate, mass, hold, speed, angle, hits.size(), line])
	print("SUM " + ("" if _machines.help > 0.0 else "NOHELP ") + "%d %s %s of %d: 1+ %d, 2+ %d, 3+ %d, 4+ %d" % [rate, mass, hold, reached[0], reached[1], reached[2], reached[3], reached[4]])


# The entry angle turns the ball's line about the point where the cable lets go.
func _shot(speed: float, angle: float, hold: String) -> Array:
	_machines.reset()
	var heading := deg_to_rad(HEADING_DEG + angle)
	var dir := Vector3(sin(heading), 0.0, cos(heading))
	var look := deg_to_rad(HEADING_DEG)
	_player.drive_basis = Basis.looking_at(Vector3(sin(look), 0.0, cos(look)))
	_source.hold = {"move": Vector2(0.0, 1.0)} if hold == "forward" else {}
	_player.reset_to(Vector3(START.x, 1.0, START.y), dir * speed)
	await physics_frame
	var hits := []
	var quiet := 0.0
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in int(RUN_S / tick):
		var v: Vector3 = _player.state.velocity
		var at: Vector3 = _player.ball_position()
		if not hits.is_empty():
			if i == hits[-1]["tick"] + 1:
				hits[-1]["left"] = v.length()
			hits[-1]["low"] = minf(hits[-1].get("low", INF), v.length()) if i > hits[-1]["tick"] + 1 else INF
		var hit: Dictionary = _machines.step(tick, at, v)
		quiet += tick
		if not hit.is_empty():
			hit["came"] = v.length()
			hit["left"] = v.length()
			hit["tick"] = i
			hits.append(hit)
			quiet = 0.0
			_player.add_velocity(hit["velocity"] - v)
		elif quiet > QUIET_S:
			break
		if hold == "steer":
			var to: Vector3 = (hits[-1]["aim"] if not hits.is_empty() else Vector3(100.4, 1.0, 118.0)) - at
			var local: Vector3 = _player.drive_basis.inverse() * Vector3(to.x, 0.0, to.z)
			_source.hold = {"move": Vector2(local.x, -local.z).normalized()} if to.is_finite() else {}
		await physics_frame
	return hits
