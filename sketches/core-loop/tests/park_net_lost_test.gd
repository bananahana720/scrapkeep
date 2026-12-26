# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# When the net takes a ball and when it leaves one alone, at 60, 90 and 120 physics steps a second.
# Outside the play area, where no way leads back: a ball that climbs back slowly is left alone for as long as it gains
# height, and is fetched five seconds after it stops. One that rocks to and fro in a hollow is fetched in the end, one that
# rolls away or comes nearer too slowly for the wall ahead is fetched after five seconds, one fast enough is left alone.
# Asked of the rule alone, and again in the Dam in the running game on a floor and a ramp built for it beyond the wall.
# Under the park's ground: a ball kept rolling is fetched after five seconds and not before, and one that is back on the
# road after four and a half never. The camera's aim and the hull stay as they are.
# In the running game a ball that rolled against the road and fell comes back turned by a right angle at most.
# `-- --rate=60` asks one rate.
# PLANT --plant-old-rule -> [climbs back slowly is left alone]: five seconds count whatever the ball does
# PLANT --plant-short-memory -> [rocks in a hollow is fetched]: only the last look counts, so each swing is a gain
# PLANT --plant-any-move -> [rolls away is fetched]: every metre counts as nearer, away too
# PLANT --plant-on-road -> [under the ground is fetched]: the ball lies on the road
# PLANT --plant-late -> [back on the road in time is left alone]: it gets there after five and a half seconds
# PLANT --plant-nudge -> [aim stays], [hull stays]: the test turns the camera and takes hull as the ball goes back
# PLANT --plant-along -> [turned by a right angle at most]: measured from the road's own way

const Activities := preload("res://src/world/activities.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const T := preload("res://tests/support/t.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

const RATES := [60, 90, 120]
const DAM := "res://assets/park/park_dam/graph.bin"
# On the flat ground beyond the Dam's east wall, which is 32 m high and has a way on its top.
const FOOT := Vector3(372.0, 101.0, 660.0)
# The picture closes before the ball goes back.
const DARK_S := 0.4
const SLACK_S := 0.6
const UNDER_M := 5.0
const TURNED_DEG := 90.1
const FLOOR := Vector3(440.0, 0.0, 660.0)
const FLOOR_SIZE := Vector3(200.0, 1.0, 60.0)
const RAMP_DEG := 15.0
const RAMP_M := 60.0
const SLOW := 1.5

var _t := T.new("park_net_lost_test")
var _hz := 90
var _game
var _player
var _terrain
var _backs := 0


# Five seconds outside, whatever the ball does there.
class OldRule extends SafeGround:
	func _way_left(_ball: Vector3) -> Vector2:
		return Vector2.ZERO


# What the ball gained before is forgotten at every look.
class ShortMemory extends SafeGround:
	var _last := Vector2.INF

	func _way_left(ball: Vector3) -> Vector2:
		var left := super(ball)
		_least = _last
		_last = left
		return left


class AnyMove extends SafeGround:
	func _way_left(ball: Vector3) -> Vector2:
		var left := super(ball)
		return Vector2(-left.x, 0.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			_hz = int(arg.trim_prefix("--rate="))
			Engine.physics_ticks_per_second = _hz
			_rule()
			await _in_the_game()
			quit(_t.verdict())
			return
	var jobs := RATES.map(func(hz: int) -> Dictionary:
		return {"script": "res://tests/park_net_lost_test.gd", "fps": hz, "args": ["--rate=%d" % hz] + Array(OS.get_cmdline_user_args())})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 800.0, RATES.size()):
		for line in String(result["log"]).split("\n"):
			if "[lost]" in line or "-> " in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("%d Hz: the net takes only a lost ball" % RATES[i], result["code"] == 0 and not result["timed_out"])
		i += 1
	quit(_t.verdict())


func _rule() -> void:
	var climb := func(s: float) -> Vector3: return FOOT + Vector3(-SLOW * minf(s, 20.0), 0.4 * SLOW * minf(s, 20.0), 0.0)
	var stops := _until_lost(climb)
	_t.check("%d Hz: a ball that climbs back slowly is left alone" % _hz, stops >= 20.0, "%.1f s" % stops)
	_t.check("%d Hz: and is lost five seconds after it stops" % _hz, stops <= 26.0, "%.1f s" % stops)
	var rocks := _until_lost(func(s: float) -> Vector3: return FOOT + Vector3(6.0 * cos(s * TAU / 4.0), 3.0 * absf(cos(s * TAU / 4.0)), 0.0))
	_t.check("%d Hz: one that rocks in a hollow is fetched in the end" % _hz, rocks <= 12.0, "%.1f s" % rocks)
	var away := _until_lost(func(s: float) -> Vector3: return FOOT + Vector3(8.0 * s, 0.0, 0.0))
	_t.check("%d Hz: one that rolls away is fetched after five seconds" % _hz, absf(away - SafeGround.STRAYED_S) < 0.1, "%.1f s" % away)
	var slow := _until_lost(func(s: float) -> Vector3: return FOOT + Vector3(200.0 - 5.0 * s, 0.0, 0.0))
	_t.check("%d Hz: one too slow for the wall ahead is fetched after five seconds" % _hz, absf(slow - SafeGround.STRAYED_S) < 0.1, "%.1f s" % slow)
	var fast := _until_lost(func(s: float) -> Vector3: return FOOT + Vector3(300.0 - 45.0 * minf(s, 6.0), 0.0, 0.0))
	_t.check("%d Hz: one fast enough for it is left alone till it stops" % _hz, fast >= 6.0 + 4.0, "%.1f s" % fast)


# After how long the rule calls a ball on this path lost, a minute at most.
func _until_lost(path: Callable) -> float:
	var made: GDScript = SafeGround
	for plant: Array in [["--plant-old-rule", OldRule], ["--plant-short-memory", ShortMemory], ["--plant-any-move", AnyMove]]:
		if T.plant_active(plant[0]):
			made = plant[1]
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var r: Array = park["play_rect"]
	var keeper = made.new(Activities.shared_graph(DAM), Rect2(r[0], r[1], r[2], r[3]), Vector2.ZERO, Vector3.BACK, func(_at: Vector2, _way: Vector3) -> bool: return true)
	var ticks := 0
	while not keeper.strayed() and ticks < 60 * _hz:
		var at: Vector3 = path.call(float(ticks) / _hz)
		keeper.roll(1.0 / _hz, at, (path.call(float(ticks + 1) / _hz) - at) * _hz, true)
		ticks += 1
	return float(ticks) / _hz


func _in_the_game() -> void:
	var whole := WholePark.new(self, "park_net_lost_%d" % _hz)
	if not _t.check("%d Hz: the Dam stands" % _hz, await whole.enter(1)):
		whole.close()
		return
	_game = whole.game
	_player = _game.player
	_terrain = whole.terrain
	_player.source = Intent.Scripted.new()
	_game.flow.fall.back.connect(func(_shown: bool) -> void:
		_backs += 1
		if T.plant_active("--plant-nudge"):
			_game.camera.yaw += 0.1
			_game.run.hp -= 1.0)
	for speed: float in [4.0, 10.0, 20.0]:
		await _under(speed)
	await _in_time()
	for speed: float in [8.0, 18.0, 30.0]:
		await _against(speed)
	await _beyond_the_wall()
	whole.close()
	for i in 4:
		await physics_frame


func _under(speed: float) -> void:
	await _ride(18.0, false)
	var here: Vector3 = _player.ball_position()
	var under := not T.plant_active("--plant-on-road")
	var slab := _solid(Vector3(here.x, _terrain.floor_height(here.x, here.z) - UNDER_M - 0.5, here.z), Vector3(60.0, 1.0, 60.0), 0.0)
	if under:
		_player.body().teleport(Vector3(here.x, _terrain.floor_height(here.x, here.z) - UNDER_M + 1.1, here.z), Vector3.ZERO)
	await physics_frame
	var name := "%d Hz: a ball kept rolling at %.0f m/s under the ground" % [_hz, speed]
	var seen := await _watch(name, 9.0, func(s: float) -> Vector3: return Vector3(cos(s * TAU / 1.5), 0.0, sin(s * TAU / 1.5)) * speed)
	_t.check(name + " is fetched after five seconds and not before", seen["s"] >= SafeGround.STRAYED_S and seen["s"] <= SafeGround.STRAYED_S + DARK_S, "%.2f s" % seen["s"])
	slab.free()


func _in_time() -> void:
	await _ride(18.0, false)
	var road: Vector3 = _player.ball_position()
	var slab := _solid(Vector3(road.x, _terrain.floor_height(road.x, road.z) - UNDER_M - 0.5, road.z), Vector3(60.0, 1.0, 60.0), 0.0)
	_player.body().teleport(Vector3(road.x, _terrain.floor_height(road.x, road.z) - UNDER_M + 1.1, road.z), Vector3.ZERO)
	_backs = 0
	for i in roundi((5.5 if T.plant_active("--plant-late") else 4.5) * _hz):
		await physics_frame
	_player.reset_to(_terrain.drop_point(road.x, road.z, 1.1))
	slab.free()
	for i in 6 * _hz:
		await physics_frame
	_t.check("%d Hz: a ball under the ground that is back on the road in time is left alone" % _hz, _backs == 0, "fetched %d times" % _backs)


# A ball rolls down the road, turns, rolls against it and falls deep below the floor.
func _against(speed: float) -> void:
	await _ride(18.0, false)
	var way := await _ride(speed, true)
	var here: Vector3 = _player.ball_position()
	_player.body().teleport(Vector3(here.x, _terrain.floor_height(here.x, here.z) - 14.5, here.z), way * speed + Vector3.DOWN * 25.0)
	var name := "%d Hz: a ball that rolled against the road at %.0f m/s and fell" % [_hz, speed]
	var seen := await _watch(name, 3.0, Callable())
	var back: Vector3 = seen["velocity"]
	var turn := rad_to_deg((-way if T.plant_active("--plant-along") else way).angle_to(back.normalized()))
	print("[lost] %s: back after %.2f s at %.1f m/s, turned %.0f degrees, %.1f m off" % [name, seen["s"], back.length(), turn, seen["at"].distance_to(here)])
	_t.check(name + " is turned by a right angle at most", seen["s"] >= 0.0 and turn <= TURNED_DEG, "%.0f degrees" % turn)
	_t.check(name + " has its speed", absf(back.length() - maxf(speed, SafeGround.SPEED_MIN)) < 1.5, "%.1f m/s" % back.length())


func _beyond_the_wall() -> void:
	var top := -INF
	for x in range(-100, 101, 5):
		for z in range(-30, 31, 5):
			top = maxf(top, _terrain.height(FLOOR.x + x, FLOOR.z + z))
	var floor_y := top + 1.0
	var wall: float = _terrain.height(_terrain.map().play_rect.end.x, FLOOR.z)
	print("[lost] the floor beyond the wall lies at %.1f m, the play area's edge at %.1f m" % [floor_y, wall])
	var parts := [_solid(Vector3(FLOOR.x, floor_y - 0.5, FLOOR.z), FLOOR_SIZE, 0.0)]
	var up := deg_to_rad(RAMP_DEG)
	var foot := Vector3(FLOOR.x - 40.0, floor_y, FLOOR.z)
	parts.append(_solid(foot + Vector3(-cos(up), sin(up), 0.0) * RAMP_M * 0.5 + Vector3(-sin(up), -cos(up), 0.0) * 0.5, Vector3(RAMP_M, 1.0, 30.0), -RAMP_DEG))
	parts.append(_solid(foot + Vector3(cos(up), sin(up), 0.0) * RAMP_M * 0.5 + Vector3(sin(up), -cos(up), 0.0) * 0.5, Vector3(RAMP_M, 1.0, 30.0), RAMP_DEG))
	var on := foot + Vector3.UP * 1.2
	var climb_s := 25.0
	await _ride(18.0, false)
	_player.reset_to(on, Vector3.ZERO)
	var name := "%d Hz: beyond the wall, a ball that climbs back slowly" % _hz
	var seen := await _watch(name, 40.0, func(s: float) -> Vector3: return Vector3(-cos(up), sin(up), 0.0) * SLOW if s < climb_s else Vector3.ZERO)
	_t.check(name + " is left alone", seen["s"] < 0.0 or seen["s"] >= climb_s, "%.1f s" % seen["s"])
	_t.check(name + " and then stops is fetched", seen["s"] > 0.0 and seen["s"] <= climb_s + SafeGround.STRAYED_S + DARK_S + SLACK_S, "%.1f s" % seen["s"])
	await _ride(18.0, false)
	_player.reset_to(on + Vector3(30.0, 30.0 * tan(up), 0.0), Vector3.ZERO)
	name = "%d Hz: beyond the wall, a ball that rocks in a hollow" % _hz
	seen = await _watch(name, 30.0, Callable())
	_t.check(name + " is fetched in the end", seen["s"] > 0.0, "%.1f s" % seen["s"])
	for part: Node in parts.slice(1):
		part.free()
	await _ride(18.0, false)
	_player.reset_to(on, Vector3.RIGHT * 12.0)
	name = "%d Hz: beyond the wall, a ball that rolls away" % _hz
	seen = await _watch(name, 9.0, func(_s: float) -> Vector3: return Vector3.RIGHT * 12.0)
	_t.check(name + " is fetched after five seconds", seen["s"] >= SafeGround.STRAYED_S and seen["s"] <= SafeGround.STRAYED_S + DARK_S + SLACK_S, "%.1f s" % seen["s"])
	parts[0].free()


func _solid(at: Vector3, size: Vector3, tilt_deg: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.rotation_degrees.z = tilt_deg
	root.add_child(body)
	body.global_position = at
	return body


# Drives the ball down the road from the stage's start for six seconds, or back up it for three. Gives the way it last
# rolled on the ground.
func _ride(speed: float, back: bool) -> Vector3:
	var graph = Activities.shared_graph(DAM)
	var spawn: Vector2 = _terrain.map().spawn
	var goal := ParkGraph.lattice_index(spawn.x, spawn.y)
	var sign := -1.0 if back else 1.0
	if back:
		goal = graph.nearest(_player.ball_position())
	else:
		_player.reset_to(_terrain.drop_point(spawn.x, spawn.y, 1.1))
	var rolled := Vector3.FORWARD
	for i in roundi((3.0 if back else 6.0) * _hz):
		var ball: Vector3 = _player.ball_position()
		while Vector2(graph.px[goal] - ball.x, graph.pz[goal] - ball.z).length() < 8.0:
			var next := -1
			var best: float = graph.d_land[goal] * sign
			for e in range(graph.off[goal], graph.off[goal + 1]):
				var to: int = graph.to[e]
				if graph.ride[e] < 0 and graph.node_flags[to] & ParkGraph.OPEN and is_finite(graph.d_land[to]) and graph.d_land[to] * sign < best:
					best = graph.d_land[to] * sign
					next = to
			if next < 0:
				break
			goal = next
		var way := Vector3(graph.px[goal] - ball.x, 0.0, graph.pz[goal] - ball.z).normalized()
		_player.body().linear_velocity = Vector3(way.x * speed, _player.body().linear_velocity.y, way.z * speed)
		await physics_frame
		var v: Vector3 = _player.state.velocity
		if _player.state.on_floor():
			rolled = Vector3(v.x, 0.0, v.z).normalized()
	return rolled


# Keeps the ball at the velocity asked until it is fetched. The time is -1 when it was not.
func _watch(name: String, seconds: float, drive: Callable) -> Dictionary:
	_backs = 0
	var yaw: float = _game.camera.yaw
	var pitch: float = _game.camera.pitch
	var hull: float = _game.run.hp
	var turned := 0.0
	var lost_hull := 0.0
	var out := {"s": -1.0, "velocity": Vector3.ZERO, "at": Vector3.ZERO}
	for i in roundi(seconds * _hz):
		if drive.is_valid():
			var v: Vector3 = drive.call(float(i) / _hz)
			_player.body().linear_velocity = v if absf(v.y) > 0.0 else Vector3(v.x, _player.body().linear_velocity.y, v.z)
		await physics_frame
		turned = maxf(turned, absf(angle_difference(yaw, _game.camera.yaw)) + absf(pitch - _game.camera.pitch))
		lost_hull = maxf(lost_hull, hull - _game.run.hp)
		if _backs > 0:
			var v: Vector3 = _player.body().linear_velocity
			out = {"s": float(i) / _hz, "velocity": Vector3(v.x, 0.0, v.z), "at": _player.ball_position()}
			break
	print("[lost] %s: %s, aim turned %.2f degrees, hull lost %.1f" % [name, "fetched after %.2f s" % out["s"] if _backs > 0 else "not fetched", rad_to_deg(turned), lost_hull])
	_t.check(name + ", the aim stays", turned < 0.001, "%.2f degrees" % rad_to_deg(turned))
	_t.check(name + ", the hull stays", lost_hull <= 0.0, "%.1f" % lost_hull)
	return out
