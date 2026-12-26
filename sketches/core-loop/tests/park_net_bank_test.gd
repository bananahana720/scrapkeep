# smoke: solo timeout=600s fixed-fps=60
extends SceneTree

# The rock banks in front of a water tube are thin skins over the bare ground, and a ball set on that ground lies under
# the skin. Real balls are lost at such banks: they come back where half of eight ways lead 15 m off. One that then ran
# into something is steered on from there by eight players with the stick alone, each beginning with another way, and all
# of them get away. Then every place round the bank where the net finds room is tried in eight ways: none holds a ball.
# `-- --tubes=ring_tube_2` asks some tubes, `--rate=120` sets how many physics steps a second has.
# Evidence limit: the park with its tubes and nothing else the game adds, no fight.
# PLANT --plant-open -> [holds a ball]: every place round the bank is tried, with room or without

const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

# By park and tube.
const BANKS := {"park_sinkhole": {
	"ring_tube_1": [Vector2(-45, 350)],
	"ring_tube_2": [Vector2(43, 328), Vector2(36, 312)],
	"ring_tube_3": [Vector2(-43, 319), Vector2(-37, 328)],
}}
const WAYS := 8
const SPEED := 16.0
const LOOKS := 6
const LIFT_M := 6.0
const ROUND_M := 9
const STEP_M := 3
const ROLL_S := 2.5
const AWAY_M := 8.0
# A way is free only if the ball gets this far on it, not just off a wall.
const FREE_M := 15.0
# A player who tries one way after the other with the stick alone gets this far within this time.
const OUT_M := 30.0
const OUT_S := 30.0
const TURNS := 8
# More balls than this that got nowhere are not steered, they count as held.
const STEERED := 4
const AT_ONCE := 240

var _t := T.new("park_net_bank_test")
var _terrain
var _world: Node3D


func _initialize() -> void:
	var rate := _arg("--rate=")
	if not rate.is_empty():
		Engine.physics_ticks_per_second = int(rate)
	_run.call_deferred()


func _arg(flag: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag)
	return ""


func _run() -> void:
	print("[bank] physics at %d a second" % Engine.physics_ticks_per_second)
	for id: String in BANKS:
		await _park(id)
	quit(_t.verdict())


func _park(id: String) -> void:
	var table := GDScript.new()
	table.source_code = "extends RefCounted\nconst DEFS := [{\"map\": \"%s\", \"stage\": 1, \"world\": 1}]\n" % id
	table.reload()
	_terrain = Terrain.new(table)
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	_terrain.build(_world)
	_terrain.use(1)
	while not _terrain.is_ready(1) or not _terrain.rows_ready(1):
		await physics_frame
	_terrain.finish_scatter(1)
	for spec: Dictionary in _terrain.map().contraptions:
		if spec["kind"] == WaterTube.KIND:
			var tube := WaterTube.new()
			_world.add_child(tube)
			tube.plan(spec, _terrain.ground_callable(1))
			while not tube.planned():
				await physics_frame
			tube.build()
	for i in 4:
		await physics_frame
	for tube: String in BANKS[id]:
		if _arg("--tubes=").is_empty() or tube in _arg("--tubes=").split(","):
			for bank: Vector2 in BANKS[id][tube]:
				await _lost_at(bank)
				await _round(bank)


# Where a ball lies there, on the highest thing up to LIFT_M over the ground.
func _lying(on: Vector2) -> Vector3:
	var from: Vector3 = _terrain.drop_point(on.x, on.y, LIFT_M)
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	query.transform.origin = from
	query.motion = Vector3.DOWN * LIFT_M * 1.5
	return from + query.motion * root.get_world_3d().direct_space_state.cast_motion(query)[0]


# A net from before the question has no answer and takes every place.
func _room(at: Vector2) -> bool:
	return not _terrain.has_method("has_room") or _terrain.has_room(at)


func _lost_at(bank: Vector2) -> void:
	var rows := []
	var asked_before := WholePark.asked(_terrain)
	for k in WAYS:
		var way := Vector2.from_angle(k * TAU / WAYS)
		_terrain.use(1)
		for look in LOOKS:
			var on := bank + way * SPEED * SafeGround.LOOK_EVERY_S * (look - LOOKS + 2)
			_terrain.rolled(SafeGround.LOOK_EVERY_S, _lying(on), Vector3(way.x, 0.0, way.y) * SPEED, true)
		var back: Dictionary = _terrain.way_back(Vector3(bank.x, -200.0, bank.y), Vector3.ZERO)
		rows.append({"at": back["at"], "velocity": back["velocity"], "way": k})
	var asks := WholePark.asked(_terrain) - asked_before
	var ends := await _roll(rows)
	var held := []
	var from_place := await _free_ways(rows.map(func(row: Dictionary) -> Vector3: return row["at"]))
	var from_end := await _free_ways(ends.map(func(end: Dictionary) -> Vector3: return end["at"]))
	var short := range(rows.size()).filter(func(i: int) -> bool: return ends[i]["far"] < AWAY_M)
	var steered := {}
	for i: int in short.slice(0, STEERED):
		steered[i] = await _steered(ends[i]["at"])
	for i in rows.size():
		var off := Vector2(rows[i]["at"].x, rows[i]["at"].z).distance_to(bank)
		print("[bank] %s, lost while rolling way %d: back at %s, %.1f m off, sent %s, got %.1f m far, ends at %s with %.1f m/s, touches %s; free ways %d there, %d at the end%s"
			% [bank, i, rows[i]["at"].snappedf(0.1), off, rows[i]["velocity"].snappedf(0.1), ends[i]["far"], ends[i]["at"].snappedf(0.1), ends[i]["speed"], _touching(ends[i]["at"]), from_place[i], from_end[i],
				", steered from there: least %.0f m, slowest after %.1f s" % steered[i] if i in steered else ""])
		if from_place[i] < WAYS / 2 or i in short and (not i in steered or steered[i][0] < OUT_M):
			held.append(rows[i]["at"])
	var here: Vector3 = _lying(bank)
	print("[bank] %s: ground %.2f, a ball on the highest thing lies %.2f m over it, room %s"
		% [bank, _terrain.height(bank.x, bank.y), here.y - Tuning.RADIUS - _terrain.height(bank.x, bank.y), _room(bank)])
	_t.check("%s: the net asked for room, and looked" % bank, asks > 0, "%d times" % asks)
	_t.check("%s: a ball lost there comes back and rolls away" % bank, held.is_empty(), str(held))


func _round(bank: Vector2) -> void:
	var rows := []
	var shut := 0
	var over := 0.0
	for x in range(-ROUND_M, ROUND_M + 1, STEP_M):
		for z in range(-ROUND_M, ROUND_M + 1, STEP_M):
			var spot := bank + Vector2(x, z)
			over = maxf(over, _lying(spot).y - Tuning.RADIUS - _terrain.height(spot.x, spot.y))
			if not _room(spot):
				shut += 1
				if not T.plant_active("--plant-open"):
					continue
			for k in WAYS:
				rows.append({"at": _terrain.drop_point(spot.x, spot.y), "velocity": Vector3.FORWARD.rotated(Vector3.UP, k * TAU / WAYS) * SafeGround.SPEED_MIN})
	var ends := (await _roll(rows)).map(func(end: Dictionary) -> float: return end["far"])
	var held := []
	var least := WAYS
	for i in range(0, rows.size(), WAYS):
		var free := ends.slice(i, i + WAYS).filter(func(far: float) -> bool: return far >= FREE_M).size()
		least = mini(least, free)
		if free == 0:
			held.append(rows[i]["at"])
	_t.check("%s: a bank stands there" % bank, over > 0.5, "%.2f m over the ground, %d places without room" % [over, shut])
	print("[bank] %s: %d places round it with a ball, %d without room, at least %d of %d ways free, held at %s"
		% [bank, rows.size() / WAYS, shut, least, WAYS, held.map(func(at: Vector3) -> Vector3: return at.snappedf(0.1))])
	_t.check("%s: no place with room holds a ball" % bank, not rows.is_empty() and held.is_empty(), str(held))


# In how many of eight ways a ball gets away from each place.
func _free_ways(places: Array) -> Array:
	var rows := []
	for at: Vector3 in places:
		for k in WAYS:
			rows.append({"at": at, "velocity": Vector3.FORWARD.rotated(Vector3.UP, k * TAU / WAYS) * SafeGround.SPEED_MIN})
	var ends := await _roll(rows)
	return range(places.size()).map(func(i: int) -> int:
		return ends.slice(i * WAYS, (i + 1) * WAYS).filter(func(end: Dictionary) -> bool: return end["far"] >= FREE_M).size())


# Eight players from one place, stick only, each way held for a while and then the next. Returns how far the worst of them
# got, up to OUT_M, and when the last one was that far.
func _steered(from: Vector3) -> Array:
	var balls := range(WAYS).map(func(_k: int): return _ball({"at": from, "velocity": Vector3.ZERO}))
	var far := []
	far.resize(WAYS)
	far.fill(0.0)
	var last := 0.0
	var turn := OUT_S * Engine.physics_ticks_per_second / TURNS
	for tick in int(OUT_S * Engine.physics_ticks_per_second):
		for k in WAYS:
			balls[k].source.hold = {"move": Vector2.from_angle((k + int(tick / turn)) * TAU / WAYS)}
		await physics_frame
		for k in WAYS:
			var now: Vector3 = balls[k].ball_position()
			var was: float = far[k]
			far[k] = maxf(was, Vector2(now.x - from.x, now.z - from.z).length())
			if was < OUT_M and far[k] >= OUT_M:
				last = float(tick) / Engine.physics_ticks_per_second
		if far.min() >= OUT_M:
			break
	for ball in balls:
		ball.queue_free()
	return [far.min(), last if far.min() >= OUT_M else OUT_S]


# What a ball there touches or nearly touches.
func _touching(at: Vector3) -> Array:
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS + 0.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	query.transform.origin = at
	return root.get_world_3d().direct_space_state.intersect_shape(query, 8).map(func(hit: Dictionary) -> String:
		return "%s/%s" % [hit["collider"].get_parent().name, hit["collider"].name])


# How far each ball gets from where it was set down, at the farthest, and where and how fast it is in the end.
func _roll(rows: Array) -> Array:
	var out := []
	for first in range(0, rows.size(), AT_ONCE):
		var some := rows.slice(first, first + AT_ONCE)
		var balls := some.map(_ball)
		var far := []
		far.resize(balls.size())
		far.fill(0.0)
		for tick in int(ROLL_S * Engine.physics_ticks_per_second):
			await physics_frame
			for i in balls.size():
				var now: Vector3 = balls[i].ball_position()
				far[i] = maxf(far[i], Vector2(now.x - some[i]["at"].x, now.z - some[i]["at"].z).length())
		for i in balls.size():
			out.append({"far": far[i], "at": balls[i].ball_position(), "speed": balls[i].state.velocity.length()})
			balls[i].queue_free()
	return out


func _ball(row: Dictionary):
	var ball := PlayerBall.new()
	var events := GameEvents.new()
	ball.add_child(events)
	_world.add_child(ball)
	ball.source = Intent.Scripted.new()
	ball.setup(Tuning.new(), events, _terrain.spawn_point(1))
	ball.drive_basis = Basis.IDENTITY
	ball.set_process(false)
	ball.active_body().collision_layer = 0
	ball.reset_to(row["at"], row["velocity"])
	return ball
