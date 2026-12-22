extends SceneTree
# The real PlayerBall against the Pit's throwing machines on a flat floor, played by stand-ins:
#   none     no key at all
#   forward  holds W, looks where the cable let go, never turns
#   steer    turns toward the next machine 0.2 s after each hit
#   timed    steers, and boosts around each touch, 0.12 s early to 0.08 s late, aiming up to 4 degrees off
#   mash     steers, and hammers the boost key all the way
# (a) at 26 m/s over 15 entry angles: everybody gets two hits, and the whole line goes to the one who plays:
#     forward < steer < timed, with the bounds in GOAL, and no machine turns the fourth throw;
# (b) no throw leaves the ball slower than it came, whoever plays and however badly timed.
# `--part=goal|60|90|120|weight|nohelp|mash` runs one share, `--rows=<file>` another layout.
# PLANT --plant-help -> (a) every hit gets the full help, the fourth throw too
# Evidence limit: flat floor, no park, no feel. The stand-ins say what the rules allow, not what is fun.

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Machines := preload("res://src/world/throw_machines.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(111.0, 100.0)
const HEADING_DEG := -26.5
const GOAL_MPS := 26.0
const GOAL := {"two": 14, "forward": 4, "steer": 6, "timed": 12}
const FEW := [-12.0, -6.0, 0.0, 6.0, 12.0]
const MASSES := {"light": 3.0, "game": 6.0, "heavy": 24.0}
const RUN_S := 9.0
const QUIET_S := 2.6
const REACT_S := 0.2
const LEADS := [0.12, 0.05, 0.0, -0.05, -0.08]
const AIM_OFF := [-4.0, 2.0, 0.0, 3.0, -2.0]
const ROWS := "res://src/world/park/throws/park_pit.json"

var _t := T.new("throw_machines_test")
var _world: Node3D
var _player
var _source := Intent.Scripted.new()
var _machines
var _rows: Array
var _least := {}
var _last_bend := 0.0
var _part := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var file := ROWS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			_part = arg.trim_prefix("--part=")
		elif arg.begins_with("--rows="):
			file = arg.trim_prefix("--rows=")
	_rows = JSON.parse_string(FileAccess.get_file_as_string(file))["throw_rows"][0]["machines"]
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
	_machines.setup(_rows, func(_x: float, _z: float) -> float: return 0.0, 26.0)
	_machines.full_help = T.plant_active("--plant-help")
	var wide := range(-14, 15, 2)
	if _asked("goal"):
		var got := {}
		for who in ["forward", "steer", "timed"]:
			got[who] = await _table(90, "game", who, [GOAL_MPS], wide)
			_t.check("two hits for %s" % who, got[who][2] >= GOAL["two"], "%d of 15" % got[who][2])
		_t.check("holding W seldom finishes", got["forward"][4] <= GOAL["forward"], "%d of 15" % got["forward"][4])
		_t.check("steering finishes more", got["steer"][4] >= GOAL["steer"] and got["steer"][4] > got["forward"][4], "%d of 15" % got["steer"][4])
		_t.check("timing finishes most", got["timed"][4] >= GOAL["timed"] and got["timed"][4] > got["steer"][4], "%d of 15" % got["timed"][4])
		_t.check("the fourth throw is the player's alone", _last_bend < 0.001, "bent by up to %.1f deg" % rad_to_deg(_last_bend))
	for rate in [60, 90, 120]:
		if _asked(str(rate)):
			for who in ["none", "forward", "steer", "timed"]:
				await _table(rate, "game", who, [14.0, 26.0, 35.0], FEW)
	if _asked("weight"):
		for mass in ["light", "heavy"]:
			for who in ["forward", "steer", "timed"]:
				await _table(90, mass, who, [GOAL_MPS], wide)
	if _asked("mash"):
		await _table(90, "game", "mash", [14.0, 26.0, 35.0, 45.0], FEW)
		await _table(90, "game", "timed", [45.0], FEW)
	if _asked("nohelp"):
		_machines.help = 0.0
		for who in ["none", "forward", "steer", "timed"]:
			await _table(90, "game", who, [GOAL_MPS], wide)
	for id in _least:
		_t.check("%s never costs speed" % id, _least[id] > 0.0, "least gain %.2f m/s" % _least[id])
	print("%s: %d checks, %d failures" % ["PASS" if _t.failures == 0 else "FAIL", _t.checks, _t.failures])
	quit(1 if _t.failures > 0 else 0)


func _asked(part: String) -> bool:
	return _part in ["", part]


# How many entries got at least so many hits. The fourth counts only as the last machine of the line, met in order.
func _table(rate: int, mass: String, who: String, speeds: Array, angles: Array) -> Array:
	Engine.physics_ticks_per_second = rate
	_player.active_body().mass = MASSES[mass]
	var reached := [0, 0, 0, 0, 0]
	var tag := "" if _machines.help > 0.0 else "NOHELP "
	var n := 0
	for speed in speeds:
		for angle in angles:
			var hits: Array = await _shot(speed, angle, who, n)
			n += 1
			var got := mini(hits.size(), 3)
			if hits.size() >= 4 and range(4).all(func(i): return hits[i].id == _rows[i]["id"]):
				got = 4
			for i in got + 1:
				reached[i] += 1
			var line := ""
			for h in hits:
				_least[h.id] = minf(_least.get(h.id, INF), h.left - h.came)
				if h.level == 3:
					_last_bend = maxf(_last_bend, absf(h.bend))
				line += " %s%s(%.0f>%.0f t%.2f off%+.0f bend%+.0f)" % [h.id, "*" if h.timed else "", h.came, h.left, h.tick / float(rate),
					rad_to_deg(h.off), rad_to_deg(h.bend)]
			print("ROW %s%d %s %s v%.0f a%+.0f n%d%s" % [tag, rate, mass, who, speed, angle, hits.size(), line])
	print("SUM %s%d %s %s of %d: 1+ %d, 2+ %d, 3+ %d, line %d" % [tag, rate, mass, who, reached[0], reached[1], reached[2], reached[3], reached[4]])
	return reached


# The entry angle turns the ball's line about the point where the cable lets go.
func _shot(speed: float, angle: float, who: String, n: int) -> Array:
	_machines.reset()
	var heading := deg_to_rad(HEADING_DEG + angle)
	var look := deg_to_rad(HEADING_DEG)
	_player.drive_basis = Basis.looking_at(Vector3(sin(look), 0.0, cos(look)))
	_source.hold = {"move": Vector2(0.0, 1.0)} if who != "none" else {}
	_player.reset_to(Vector3(START.x, 1.0, START.y), Vector3(sin(heading), 0.0, cos(heading)) * speed)
	await physics_frame
	var hits := []
	var quiet := 0.0
	var tick := 1.0 / Engine.physics_ticks_per_second
	var pressed_for := -1
	var next_mash := 0.0
	for i in int(RUN_S / tick):
		var v: Vector3 = _player.state.velocity
		var at: Vector3 = _player.ball_position()
		if not hits.is_empty() and i == hits[-1]["tick"] + 1:
			hits[-1]["left"] = v.length()
		var aim: Vector3 = _player.held_heading()
		var hit: Dictionary = _machines.step(tick, at, v, aim if aim.length() > 0.1 else -_player.drive_basis.z, _player.intent.shift_pressed)
		quiet += tick
		if not hit.is_empty():
			if hit.has("late"):
				hits[-1]["timed"] = true
				_least["late"] = minf(_least.get("late", INF), hit["velocity"].length() - v.length())
			else:
				hit["came"] = v.length()
				hit["left"] = v.length()
				hit["tick"] = i
				hits.append(hit)
				quiet = 0.0
			_player.add_velocity(hit["velocity"] - v)
		elif quiet > QUIET_S or (hits.size() >= 4 and quiet > 0.2):
			break
		if who in ["steer", "timed", "mash"]:
			var k := mini(hits.size(), _rows.size())
			var since := quiet if not hits.is_empty() else INF
			var way := _toward(at, v, _spot(k)) if since > REACT_S else Vector3.ZERO
			if who == "timed":
				# Around the touch the keys point where the ball shall go next.
				var lead: float = LEADS[(n + k) % LEADS.size()]
				var last: float = LEADS[(n + k - 1) % LEADS.size()] if k > 0 else 0.0
				if k > 0 and since < 0.12 and last <= 0.0 and pressed_for < k:
					way = _aimed(at, _spot(k), n + k)
					# A key set now is read on the next tick.
					if since + tick * 1.5 >= -last:
						_source.press = {"shift_pressed": true}
						pressed_for = k
				elif k < _rows.size() and _due(k, at, v, maxf(lead, 0.0) + 0.1):
					way = _aimed(at, _spot(k + 1), n + k + 1)
					if lead > 0.0 and pressed_for < k + 1 and _due(k, at, v, lead):
						_source.press = {"shift_pressed": true}
						pressed_for = k + 1
			elif who == "mash" and i * tick >= next_mash:
				next_mash += 0.25
				_source.press = {"shift_pressed": true}
			if way != Vector3.ZERO:
				var local: Vector3 = _player.drive_basis.inverse() * way
				_source.hold = {"move": Vector2(local.x, -local.z)}
		await physics_frame
	return hits


func _spot(k: int) -> Vector3:
	return _machines.strike_point(k) if k < _rows.size() else Vector3(0.0, 1.0, 255.0)


func _due(k: int, at: Vector3, v: Vector3, seconds: float) -> bool:
	return not Machines.touch(_machines.machines[k], at, v, seconds).is_empty()


func _aimed(at: Vector3, to: Vector3, n: int) -> Vector3:
	return Vector3(to.x - at.x, 0.0, to.z - at.z).normalized().rotated(Vector3.UP, deg_to_rad(AIM_OFF[n % AIM_OFF.size()]))


# Pushes against the drift, as a player does: across the line while it is off, along it once it is on.
func _toward(at: Vector3, v: Vector3, to: Vector3) -> Vector3:
	var want := Vector3(to.x - at.x, 0.0, to.z - at.z).normalized()
	var flat := Vector3(v.x, 0.0, v.z).normalized()
	var off := flat.signed_angle_to(want, Vector3.UP)
	if absf(off) < deg_to_rad(1.5) or absf(off) > PI * 0.6:
		return want
	return (want * 0.3 + flat.rotated(Vector3.UP, signf(off) * PI * 0.5)).normalized()
