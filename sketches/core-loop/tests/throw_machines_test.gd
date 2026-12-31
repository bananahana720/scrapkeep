extends SceneTree
# guards: src/world/throw_line.gd faults rows_of _physics_process
# smoke: fixed-fps=120 timeout=360s (every wait is counted in physics ticks; the shares run at 60, 90 and 120 Hz)
# The real PlayerBall against the Pit's throwing machines on a flat floor, played by the stand-ins of throw_player.gd.
# (a) from the foot of the road over 15 entry angles: everybody gets two hits, and the whole line goes to the one who plays:
#     forward < look, forward < steer < timed, with the bounds in GOAL, and no machine turns the fourth throw;
# (b) no throw leaves the ball slower than it came, whoever plays and however badly timed. A boost of the player's own in the
#     tick after it is taken out again: with a key held against the roll it goes that way (Rules.boost_way) and costs speed.
# (c) from the foot of the truck ramp, straight down the pit and fast, with the bounds in RAMP_GOAL.
# `--part=goal|60|90|120|weight|nohelp|mash|ramp` runs one share, `--part=rampmore` prints the ramp at other rates,
#     weights and lanes, `--part=rampmiss` the way of a ball that passes the first machine, `--rows=<file>` another layout.
# PLANT --plant-help -> [the fourth throw is the player's alone], [no keys seldom finish]: (a) every hit gets the full help, the fourth throw too
# PLANT --plant-moved -> [steering finishes more], [two hits for forward]: (ramp) the second machine stands 10 m beside its place: W alone misses it, steering does not pay
# PLANT --plant-weak -> [buffer never costs speed]: every throw gives the ball 10 m/s too little
# Evidence limit: flat floor, no park, no feel. The stand-ins say what the rules allow, not what is fun.

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Machines := preload("res://src/world/throw_machines.gd")
const T := preload("res://tests/support/t.gd")
const ThrowPlayer := preload("res://tests/support/throw_player.gd")

# What a ball has when it leaves the road.
const GOAL_MPS := 17.0
# "two_forward": who only holds W still meets two machines. 12, not 14: above cruise W now turns the ball back to the view.
const GOAL := {"two": 14, "two_forward": 12, "none": 6, "forward": 4, "look": 3, "steer": 6, "timed": 12}
# The truck ramp points straight down the pit. What a ball has at this point was measured on the ramp's own shape.
const RAMP := Vector2(130.0, 100.0)
const RAMP_MPS := [25.0, 29.0, 34.0]
const RAMP_BESIDE := [-5.0, -3.0, 0.0, 3.0, 5.0]
const RAMP_FAR := 8.4
const RAMP_GOAL := {"two": 12, "none": 1, "forward": 0, "steer": 10, "timed": 14}
# The bench wall beside the line, and lanes that pass the first machine: at its ends, and up to 8 m beyond them.
const WALL_X := 151.0
# Known and open: at x 142 to 143 the narrow end of the first machine throws a ball into the wall, which all but
# stops it. No ball measured on the ramp gets there.
const MISS_X := [150.0, 147.0, 144.0, 143.0, 142.0, 119.0, 118.0, 117.0, 114.0, 111.0]
const MISS_S := 5.0
const FEW := [-12.0, -6.0, 0.0, 6.0, 12.0]
const MASSES := {"light": 3.0, "game": 6.0, "heavy": 24.0}
const RUN_S := 9.0
const QUIET_S := 2.6
const ROWS := "res://src/world/park/throws/park_pit.json"

var _t := T.new("throw_machines_test")
var _world: Node3D
var _player
var _source := Intent.Scripted.new()
var _machines
var _rows: Array
var _least := {}
var _last_bend := 0.0
# What the player's own boost gave the ball since the last look at it.
var _own_boost := Vector3.ZERO
var _quiet_s := QUIET_S
var _trail := ""
var _part := ""
var _start := ThrowPlayer.ROAD
var _heading := ThrowPlayer.ROAD_DEG


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var file := ROWS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			_part = arg.trim_prefix("--part=")
		elif arg.begins_with("--rows="):
			file = arg.trim_prefix("--rows=")
		elif arg.begins_with("--from="):
			var from := arg.trim_prefix("--from=").split_floats(",")
			_start = Vector2(from[0], from[1])
			_heading = from[2]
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
	@warning_ignore("unsafe_property_access")
	var kick: float = FeelTuning.live().boost_impulse
	@warning_ignore("return_value_discarded")
	events.boosted.connect(func(way: Vector3) -> void: _own_boost += way * kick)
	_player.source = _source
	if T.plant_active("--plant-moved"):
		_rows[1]["at"][1] -= 10.0
	_machines = Machines.new()
	_world.add_child(_machines)
	_machines.setup(_rows, func(_x: float, _z: float) -> float: return 0.0, 26.0)
	_machines.full_help = T.plant_active("--plant-help")
	var wide := range(-14, 15, 2)
	if _asked("goal"):
		var got := {}
		got["none"] = await _table(90, "game", "none", [GOAL_MPS], wide)
		for who in ["forward", "look", "steer", "timed"]:
			got[who] = await _table(90, "game", who, [GOAL_MPS], wide)
			_t.check("two hits for %s" % who, got[who][2] >= GOAL["two_forward" if who == "forward" else "two"], "%d of 15" % got[who][2])
		_t.check("no keys seldom finish", got["none"][4] <= GOAL["none"], "%d of 15" % got["none"][4])
		_t.check("holding W seldom finishes", got["forward"][4] <= GOAL["forward"], "%d of 15" % got["forward"][4])
		_t.check("turning only the view finishes some", got["look"][4] >= GOAL["look"] and got["look"][4] > got["forward"][4], "%d of 15" % got["look"][4])
		_t.check("steering finishes more", got["steer"][4] >= GOAL["steer"] and got["steer"][4] > got["forward"][4], "%d of 15" % got["steer"][4])
		_t.check("timing finishes most", got["timed"][4] >= GOAL["timed"] and got["timed"][4] > got["steer"][4], "%d of 15" % got["timed"][4])
		_t.check("the fourth throw is the player's alone", _last_bend < 0.001, "bent by up to %.1f deg" % rad_to_deg(_last_bend))
	for rate in [60, 90, 120]:
		if _asked(str(rate)):
			for who in ["none", "forward", "steer", "timed"]:
				await _table(rate, "game", who, [14.0, 17.0, 26.0], FEW)
	if _asked("weight"):
		for mass in ["light", "heavy"]:
			for who in ["forward", "steer", "timed"]:
				await _table(90, mass, who, [GOAL_MPS], wide)
	if _asked("mash"):
		await _table(90, "game", "mash", [14.0, 26.0, 35.0, 45.0], FEW)
		await _table(90, "game", "timed", [45.0], FEW)
	if _part.begins_with("ramp"):
		_wall()
	if _part == "ramp":
		var got := {}
		for who in ["none", "forward", "look", "steer", "timed"]:
			got[who] = await _ramp(90, "game", who, RAMP_BESIDE)
		var of := RAMP_BESIDE.size() * RAMP_MPS.size()
		_t.check("down the ramp W alone hits twice", got["forward"][2] >= RAMP_GOAL["two"], "%d of %d" % [got["forward"][2], of])
		_t.check("down the ramp W alone never finishes", got["forward"][4] <= RAMP_GOAL["forward"], "%d of %d" % [got["forward"][4], of])
		_t.check("down the ramp no keys, no line", got["none"][4] <= RAMP_GOAL["none"], "%d of %d" % [got["none"][4], of])
		_t.check("down the ramp steering pays", got["steer"][4] >= RAMP_GOAL["steer"], "%d of %d" % [got["steer"][4], of])
		_t.check("down the ramp timing pays more", got["timed"][4] >= RAMP_GOAL["timed"] and got["timed"][4] > got["steer"][4], "%d of %d" % [got["timed"][4], of])
	if _part == "rampmore":
		for who in ["none", "forward", "look", "steer", "timed"]:
			for rate in [60, 120]:
				await _ramp(rate, "game", who, RAMP_BESIDE)
			for mass in ["light", "heavy"]:
				await _ramp(90, mass, who, RAMP_BESIDE)
			# The worst that came down it: far aside, and aimed outward.
			await _ramp(90, "game", who, [RAMP_FAR], 3.0)
			await _ramp(90, "game", who, [-RAMP_FAR], -3.0)
	if _part == "rampmiss":
		_quiet_s = MISS_S
		for who in ["none", "forward", "steer"]:
			await _ramp(90, "game", who, MISS_X.map(func(x): return x - RAMP.x))
	if _asked("nohelp"):
		_machines.help = 0.0
		for who in ["none", "forward", "steer", "timed"]:
			await _table(90, "game", who, [GOAL_MPS], wide)
	for id in _least:
		_t.check("%s never costs speed" % id, _least[id] > 0.0, "least gain %.2f m/s" % _least[id])
	quit(_t.verdict())


func _asked(part: String) -> bool:
	return _part in ["", part]


func _wall() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20.0, 20.0, 160.0)
	body.add_child(shape)
	body.position = Vector3(WALL_X + 10.0, 10.0, 164.0)
	_world.add_child(body)


# Every speed from every lane beside the middle of the ramp.
func _ramp(rate: int, mass: String, who: String, beside: Array, off := 0.0) -> Array:
	var all := [0, 0, 0, 0, 0]
	_heading = 0.0
	for x in beside:
		_start = RAMP + Vector2(x, 0.0)
		var got: Array = await _table(rate, mass, who, RAMP_MPS, [off])
		for i in all.size():
			all[i] += got[i]
	_start = ThrowPlayer.ROAD
	_heading = ThrowPlayer.ROAD_DEG
	print("RAMP %d %s %s of %d: 1+ %d, 2+ %d, 3+ %d, line %d" % [rate, mass, who, all[0], all[1], all[2], all[3], all[4]])
	return all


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
			print("ROW %s%d %s %s x%.0f v%.0f a%+.0f n%d%s%s" % [tag, rate, mass, who, _start.x, speed, angle, hits.size(), line, " |" + _trail if _trail != "" else ""])
	print("SUM %s%d %s %s of %d: 1+ %d, 2+ %d, 3+ %d, line %d" % [tag, rate, mass, who, reached[0], reached[1], reached[2], reached[3], reached[4]])
	return reached


# The entry angle turns the ball's line about the point where the road runs out.
func _shot(speed: float, angle: float, who: String, n: int) -> Array:
	_machines.reset()
	var heading := deg_to_rad(_heading + angle)
	var look := deg_to_rad(_heading)
	_player.drive_basis = Basis.looking_at(Vector3(sin(look), 0.0, cos(look)))
	var hands := ThrowPlayer.new(who, _source, _machines, n)
	hands.facing = look
	_player.reset_to(Vector3(_start.x, 1.0, _start.y), Vector3(sin(heading), 0.0, cos(heading)) * speed)
	await physics_frame
	var hits := []
	var quiet := 0.0
	var tick := 1.0 / Engine.physics_ticks_per_second
	_trail = ""
	for i in int(RUN_S / tick):
		var v: Vector3 = _player.state.velocity
		var at: Vector3 = _player.ball_position()
		if _part == "rampmiss" and i % int(0.5 / tick) == 0:
			_trail += " %.0f,%.0f/%.0f" % [at.x, at.z, v.length()]
		if not hits.is_empty() and i == hits[-1]["tick"] + 1:
			hits[-1]["left"] = (v - _own_boost).length()
		_own_boost = Vector3.ZERO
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
			var thrown: Vector3 = hit["velocity"]
			_player.add_velocity(thrown - v - (thrown.normalized() * 10.0 if T.plant_active("--plant-weak") else Vector3.ZERO))
		elif quiet > _quiet_s or (hits.size() >= 4 and quiet > 0.2):
			break
		hands.play(tick, at, v, _player.drive_basis, hits.size(), quiet)
		_player.drive_basis = Basis.looking_at(Vector3(sin(hands.facing), 0.0, cos(hands.facing)))
		await physics_frame
	return hits
