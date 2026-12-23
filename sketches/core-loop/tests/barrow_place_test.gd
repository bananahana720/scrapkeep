extends SceneTree

# Where the Dam lets the wheelbarrow race the ball (ambient.json): the empty stretch of canal below the timbers, over the
# park's own ground, dry and with the flood the broken timbers let go. All of it comes to rest at the side, so that the first
# hanging machine beyond is seen from the end of the race, and what one may do on the way stays free.

const T := preload("res://tests/support/t.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const BarrowRace := preload("res://src/presentation/barrow_race.gd")
const BarrowShow := preload("res://src/presentation/barrow_show.gd")
const SurgeTank := preload("res://src/world/surge_tank.gd")
const Flood := preload("res://src/world/stoplog_flood.gd")
const LAYOUT := "res://src/world/park/park_dam.json"
const GROUND := "res://assets/park/park_dam/ground.bin"
const SIDE := 801
const GRID_M := 2.0

# It keeps to its own side of the canal, and nothing of it lies further in or further on than this.
const LANE := Vector2(130.0, 146.0)
const REST_X := 134.0
const REST_Z := 216.0
const FREE_M := 8.0

var _t := T.new("barrow_place_test")
var _heights := PackedFloat32Array()
var _layout: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var file := FileAccess.open_compressed(GROUND, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	_heights = file.get_buffer(SIDE * SIDE * 4).to_float32_array()
	_what_stands_there()
	for hz: int in [60, 90, 120]:
		for lane: float in [122.0, 126.0, 130.0]:
			for pace: float in [12.0, 16.0, 22.0, 30.0]:
				for wet in [false, true]:
					_race(hz, lane, pace, wet)
		for drift: float in [134.0, 136.0, 138.0, 140.0]:
			for pace: float in [22.0, 26.0, 30.0]:
				_rolls_on_through(hz, drift, pace)
	quit(_t.verdict())


# Whoever has won and drifts over to the barrow's side goes on through without touching anything of it.
func _rolls_on_through(hz: int, drift: float, pace: float) -> void:
	var show := BarrowShow.new()
	show.open = func(_path: String) -> AudioStream: return AudioStreamGenerator.new()
	root.add_child(show)
	show.setup(AmbientKinds.barrow("park_dam"), 7, _height)
	var ball := Vector3(127.0, 0.0, 84.0)
	var gate: float = AmbientKinds.barrow("park_dam")["way"][1][1]
	var barrow := INF
	var load_ := INF
	while ball.z < 240.0:
		var aside := clampf((drift - ball.x) * 3.0, -9.0, 9.0) if ball.z > gate + 1.0 else 0.0
		var v := Vector3(aside, 0.0, sqrt(pace * pace - aside * aside))
		ball += v / hz
		ball.y = _height(ball.x, ball.z) + 1.0
		show.step(1.0 / hz, ball, v)
		if ball.z < gate:
			continue
		barrow = minf(barrow, Vector2(show.race.pos.x - ball.x, show.race.pos.z - ball.z).length())
		for thing: Node3D in show.load_out():
			# In the air over it is not touched.
			if not show.race.loaded and thing.position.y - ball.y < 1.6:
				load_ = minf(load_, Vector2(thing.position.x - ball.x, thing.position.z - ball.z).length())
	var what := "the winner drifts to x %d, %d m/s, %d Hz" % [drift, pace, hz]
	_t.check(what + ": clear of the barrow", barrow > 1.9, "%.2f m" % barrow)
	_t.check(what + ": and of all it threw out", load_ > 1.6, "%.2f m" % load_)
	for at: Vector3 in show.load_out().map(func(thing: Node3D) -> Vector3: return thing.position) + [show.race.pos]:
		_t.check(what + ": and it still lies at the side", at.x >= REST_X and at.z <= REST_Z, str(at))
	show.free()


func _height(x: float, z: float) -> float:
	var fx := (x + 800.0) / GRID_M
	var fz := (z + 800.0) / GRID_M
	var i := int(fx)
	var k := int(fz)
	var row := func(at: int) -> float: return lerpf(_heights[at * SIDE + i], _heights[at * SIDE + i + 1], fx - i)
	return lerpf(row.call(k), row.call(k + 1), fz - k)


# How far it is from the tank that waits beside the canal, and its chocks.
func _off_the_tank(at: Vector3) -> float:
	var stands: Array = _layout["tank_rows"][0]["run"][0]
	var half := Vector2(SurgeTank.CHOCKS * SurgeTank.CHOCK_STEP_M * 0.5, SurgeTank.RADIUS_M)
	return Vector2(maxf(absf(at.x - stands[0]) - half.x, 0.0), maxf(absf(at.z - stands[1]) - half.y, 0.0)).length()


# The chase camera at speed: 7.7 m behind the ball, 4 m above it, 0.3 rad down.
func _seen(at: Vector3, ball: Vector3) -> bool:
	var eye := Transform3D(Basis.from_euler(Vector3(-0.3, PI, 0.0)), ball + Vector3(0.0, 4.0, -7.7)).affine_inverse() * at
	var on := Vector2(eye.x, eye.y) / -eye.z / tan(deg_to_rad(37.5))
	return eye.z < -1.0 and absf(on.x) < 16.0 / 9.0 and absf(on.y) < 1.0


func _what_stands_there() -> void:
	var way: Array = AmbientKinds.barrow("park_dam")["way"]
	for row: Dictionary in _layout["destructible_rows"] + _layout["ring_rows"]:
		var at := Vector2(row["at"][0], row["at"][-1])
		if absf(at.x - 128.0) > 16.0 or at.y < way[0][1] or at.y > way[1][1]:
			continue
		for float_row: Dictionary in AmbientKinds.floats_in("park_dam"):
			var off := at.distance_to(Vector2(float_row["at"][0], float_row["at"][1]))
			_t.check("%s keeps clear of %s" % [float_row["id"], row["id"]], off >= FREE_M, "%.1f m" % off)
		if row.has("size"):
			_t.check("the barrow's lane passes %s" % row["id"], at.x + row["size"][0] * 0.5 + 2.0 < LANE.x, str(at))
	var hung: Dictionary = _layout["hung_rows"][0]
	_t.check("the first hanging machine is well beyond it", hung["at"][1] - REST_Z > 30.0, str(hung["at"]))


func _race(hz: int, lane: float, pace: float, wet: bool) -> void:
	var row: Dictionary = _layout["stoplog_rows"][0]
	var pond: Array = row["pond"]
	var flood := Flood.new(row["run"], 16.0, Rect2(pond[0], pond[1], pond[2], pond[3]), row["level"], 5.0, _height)
	var show := BarrowShow.new()
	show.open = func(_path: String) -> AudioStream: return AudioStreamGenerator.new()
	root.add_child(show)
	show.setup(AmbientKinds.barrow("park_dam"), 7, _height, func(at: Vector3) -> float: return flood.surface(at))
	var race := show.race
	var ball := Vector3(lane, 0.0, 84.0)
	var told := []
	var lane_seen := Vector2(INF, -INF)
	var under := INF
	var near := INF
	var end_seen := 0.0
	var tank := INF
	for i in hz * 22:
		ball.z += pace / hz
		ball.y = _height(ball.x, ball.z) + 1.0
		if wet and ball.z > row["at"][1]:
			flood.release()
			flood.step(1.0 / hz)
		show.step(1.0 / hz, ball, Vector3.BACK * pace)
		for thing in show.happened:
			told.append(thing[0])
		show.happened.clear()
		lane_seen = Vector2(minf(lane_seen.x, race.pos.x), maxf(lane_seen.y, race.pos.x))
		under = minf(under, race.pos.y - _height(race.pos.x, race.pos.z))
		if race.wet:
			under = minf(under, race.pos.y + BarrowRace.DRAUGHT_M + 0.05 - flood.surface(race.pos))
		tank = minf(tank, _off_the_tank(race.pos))
		if race.state == BarrowRace.RACE:
			near = minf(near, race.pos.distance_to(ball - Vector3.UP))
		var show_off: Array = show.load_out() if race.state == BarrowRace.BEATEN else [show] if race.state == BarrowRace.LAP else []
		var spots := show_off.map(func(thing: Node3D) -> Vector3: return race.pos if thing == show else thing.position)
		end_seen += 1.0 / hz if spots.filter(_seen.bind(ball)).size() * 2 >= maxi(spots.size(), 1) else 0.0
	var what := "%s, ball at x %d, %d m/s, %d Hz" % ["flood" if wet else "dry", lane, pace, hz]
	_t.check(what + ": there is a race, and it ends", told.has("start") and (told.has("beaten") or told.has("falls")), str(told))
	_t.check(what + ": the barrow keeps to its side", lane_seen.x >= LANE.x and lane_seen.y <= LANE.y, str(lane_seen))
	_t.check(what + ": and off the ball", near > 3.0, "%.1f m" % near)
	_t.check(what + ": never in the ground or under water", under > -0.01, "%.2f m" % under)
	_t.eq(what + ": it splashes when there is water", told.has("splash"), wet)
	if lane >= 126.0 and pace <= 22.0:
		_t.check(what + ": how it ends is in the picture", end_seen >= 0.8, "%.2f s" % end_seen)
	var lying: Array = [race.pos]
	if not race.loaded:
		_t.check(what + ": what it threw out lies still", show.settled())
		lying += show.load_out().map(func(thing: Node3D) -> Vector3: return thing.position)
	_t.check(what + ": it never runs into the tank on its chocks", tank > 1.0, "%.1f m" % tank)
	for at: Vector3 in lying:
		_t.check(what + ": nor lies in it", _off_the_tank(at) > 0.4, "%.1f m" % _off_the_tank(at))
		_t.check(what + ": at rest at the side, short of the hanging machine", at.x >= REST_X and at.z <= REST_Z, str(at))
	show.free()
