# smoke: fixed-fps=60
extends SceneTree

# No ball stays under a low tube. Every 2 m along each tube of the Sinkhole, from both sides, a real ball is put as far in
# under the edge as it fits and is rolled in at three speeds, hands off and with the keys: pushed in with the jump, then
# pushed back out. It is also rolled along the tube into both ends of every low stretch. None of them ends under the low
# wall. Nothing of the rock that fills the space reaches into the bore. The named places let a ball out too.
# Nowhere under a bank or a low pipe is there room for a ball, counted on a grid, and no road of the park runs into the
# fill. Seen from above, the fill comes through the way in nowhere; planted: lifted by a metre and a half, it does.
# Balls that roll in from in front and through never touch the rock or the fill below the bore; planted: with the rock
# lifted by its distance from the bore, they do.
# A ball that rolls against that rock meets a wall, never a slope that throws it up: seen from every metre around it, what
# it touches first stands within UPRIGHT_DEG of upright.
# Of those named places only the ones in FILLED may have no room for a ball; how many had none is printed.
# With --plant-hollow nothing is filled.
# PLANT --plant-hollow
# With --plant-filled a block fills one more named place.
# PLANT --plant-filled
# `--tube ID`, `--speeds 0,5`, `--modes hands`, `--only-places` and `--only-room` cut the run down.

const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Augments := preload("res://src/movement/augments.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const EVERY_M := 2.0
const GRID_M := 0.75
const SPEEDS := [0.0, 5.0, 15.0, 25.0]
const OUT_S := 5.0
# The wall is low where less than this is free below it: a ball is 2.1 m thick.
const LOW_M := 2.5
const FROM_M := 9.0
const PUSH_S := 3.0
const JUMP_EVERY_S := 0.7
const MODES := ["hands", "keys"]
# Where a ball was seen or feared stuck by a ring mouth.
const PLACES := [Vector2(-45.0, 318.0), Vector2(-43.0, 318.0), Vector2(-43.0, 320.0), Vector2(-41.0, 320.0),
		Vector2(-46.0, 304.0), Vector2(-37.0, 328.0),
		Vector2(-44.9, 367.4), Vector2(-36.61, 366.39),
		Vector2(-39.0, 344.0), Vector2(-39.0, 346.0), Vector2(-39.0, 348.0)]
# The named places that rock or a bore fills: no ball fits in there, so none is let out of them.
const FILLED := [Vector2(-45.0, 318.0), Vector2(-43.0, 318.0), Vector2(-41.0, 320.0), Vector2(-46.0, 304.0),
		Vector2(-44.9, 367.4)]
const THROUGH_M := [-6.0, -3.0, 0.0, 3.0, 6.0]
const THROUGH_SPEEDS := [14.0, 24.0, 38.0]
const THROUGH_S := 10.0
const CELL_M := 0.5
const UPRIGHT_DEG := 12.0
const OPEN_M := 14.0
const ROLL_FROM_M := 8.0
const ROLL_SPEEDS := [5.0, 15.0]


var t := T.new("tube_skirt_test")
var world: Node3D
var terrain
var ball: PlayerBall
var tuning := Tuning.new()
var _tubes: Array[WaterTube] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")})
	terrain.build(world)
	terrain.use(1)
	var events := GameEvents.new()
	world.add_child(events)
	ball = PlayerBall.new()
	world.add_child(ball)
	ball.setup(tuning, events, Vector3(0.0, 500.0, 0.0))
	ball.set_process(false)
	ball.source = Intent.Scripted.new()
	var only := _arg("--tube")
	var speeds: Array = SPEEDS
	if _arg("--speeds") != "":
		speeds = Array(_arg("--speeds").split(",")).map(func(v: String) -> float: return v.to_float())
	var modes: Array = MODES if _arg("--modes") == "" else Array(_arg("--modes").split(","))
	for spec: Dictionary in terrain.map().contraptions:
		if spec["kind"] != WaterTube.KIND or (only != "" and spec["id"] != only):
			continue
		var tube := WaterTube.new()
		world.add_child(tube)
		tube.plan(spec, terrain.ground_callable(1))
		while not tube.planned():
			await physics_frame
		tube.build()
		_tubes.append(tube)
	if "--plant-hollow" in OS.get_cmdline_user_args():
		for tube in _tubes:
			if tube.has_node("Fill"):
				tube.get_node("Fill").free()
	await physics_frame
	await physics_frame
	var args := OS.get_cmdline_user_args()
	for tube in _tubes:
		_upright(tube)
		_room_under(tube)
		await _way_in(tube)
	_roads()
	for tube in _tubes:
		if "--only-places" in args or "--only-room" in args:
			break
		_bore(tube)
		await _through(tube)
		await _under(tube, speeds, modes)
	# The named places lie by the third ring tube.
	if (only == "" or only == "ring_tube_3") and "--only-room" not in args:
		await _places()
	for tube in _tubes:
		tube.free()
	ball.free()
	world.free()
	quit(t.verdict())


# Places of a 0.75 m grid where a ball would lie on the ground under a bank or a low pipe. Before the closed pipe
# everything over such a ball is bank or trough; further in only what is low is counted, so an open way under a high
# pipe is not.
func _room_under(tube: WaterTube) -> void:
	var way = tube.course
	var space := world.get_world_3d().direct_space_state
	var rect: Rect2 = way.bounds()
	var found := 0
	var some: Array[String] = []
	for j in ceili(rect.size.y / GRID_M):
		for i in ceili(rect.size.x / GRID_M):
			var x := rect.position.x + i * GRID_M
			var z := rect.position.y + j * GRID_M
			var floor_y: float = terrain.height(x, z)
			var at := Vector3(x, floor_y + Tuning.RADIUS + 0.05, z)
			var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * 7.0, Augments.WORLD_MASK))
			if up.is_empty() or (up.collider as Node).get_parent() != tube or way.contains(at):
				continue
			if way.locate(at).x >= way.throat() and (up.position as Vector3).y - floor_y >= LOW_M:
				continue
			if _free(at):
				found += 1
				if some.size() < 4:
					some.append(str(at.snappedf(0.1)))
				var place: Vector3 = way.locate(at)
				var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 3.0, Augments.WORLD_MASK))
				print("FITS %s %s s %.1f across %.1f, %.2f m free, on %s" % [tube.name, str(at.snappedf(0.1)), place.x,
						place.y, (up.position as Vector3).y - floor_y, "nothing" if down.is_empty() else str((down.collider as Node).name)])
	print("ROOM %s: %d places under a bank or low pipe where a ball fits %s" % [tube.name, found, str(some)])
	t.check("%s: no room for a ball under its bank or low pipe" % tube.name, found == 0, "%d, %s" % [found, str(some)])


# In front of a return tube's closed bore a ball rolls on the banks and the water, never on the fill below them.
func _way_in(tube: WaterTube) -> void:
	var fill: Node3D = tube.get_node_or_null("Fill")
	if fill == null or tube.course.return_m <= 0.0:
		return
	var through := _fill_on_top(tube)
	t.check("%s: the fill comes through its way in nowhere" % tube.name, through == 0, "%d places" % through)
	fill.position.y += 1.5
	await physics_frame
	await physics_frame
	var lifted := _fill_on_top(tube)
	t.check("PLANTED: %s, a fill lifted by 1.5 m does" % tube.name, lifted > 0, "%d places" % lifted)
	fill.position.y -= 1.5
	await physics_frame
	await physics_frame


func _fill_on_top(tube: WaterTube) -> int:
	var way = tube.course
	var space := world.get_world_3d().direct_space_state
	var found := 0
	for s: float in WaterTube.Course.stations(-way.mouth_m - way.apron_m, way.throat()):
		var f: Transform3D = way.frame(s)
		var across: float = -way.mouth.x - WaterTube.APRON_FLANK_M
		while across <= way.mouth.x + WaterTube.APRON_FLANK_M:
			var from: Vector3 = f.origin + f.basis.x * across + Vector3.UP * way.mouth.y
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, Augments.WORLD_MASK))
			found += int(not hit.is_empty() and hit.collider.name == "Fill")
			across += 0.5
	return found


# No road of the park's rock runs where a ball would now meet the fill and nothing else.
func _roads() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var lines: Array = []
	for rock: Dictionary in park.rock_rows:
		for road: Dictionary in rock.get("roads", []):
			if road.has("points"):
				lines.append(road.points)
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = Augments.WORLD_MASK
	var shut: Array[String] = []
	var tried := 0
	for line: Array in lines:
		for k in line.size() - 1:
			var from := Vector2(line[k][0], line[k][1])
			var to := Vector2(line[k + 1][0], line[k + 1][1])
			for n in ceili(from.distance_to(to)):
				var spot := from.move_toward(to, n)
				probe.transform = Transform3D(Basis.IDENTITY, Vector3(spot.x, terrain.height(spot.x, spot.y) + Tuning.RADIUS + 0.05, spot.y))
				var met := world.get_world_3d().direct_space_state.intersect_shape(probe, 8)
				tried += 1
				if not met.is_empty() and met.all(func(hit: Dictionary) -> bool: return hit.collider.name == "Fill"):
					shut.append(str(spot.round()))
	print("ROADS %d places tried, %d shut by the fill %s" % [tried, shut.size(), str(shut.slice(0, 6))])
	t.check("no road runs into the fill", shut.is_empty(), str(shut.slice(0, 6)))


func _arg(name: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""


func _bore(tube: WaterTube) -> void:
	var way = tube.course
	var space := world.get_world_3d().direct_space_state
	var found: Array[String] = []
	for s: float in WaterTube.Course.stations(0.0, way.total - way.return_m):
		var middle: Vector3 = way.frame(s).origin + Vector3(0.0, way.lift(s), 0.0)
		for point: Vector3 in way.ring(s, -0.3):
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(middle, point, Augments.WORLD_MASK))
			if not hit.is_empty() and found.size() < 5:
				found.append("s %.0f at %s" % [s, str(Vector3i((hit.position as Vector3).round()))])
	t.check("%s: nothing solid in the bore" % tube.name, found.is_empty(), str(found))


func _through(tube: WaterTube) -> void:
	var skirt: Node3D = tube.get_node_or_null("Skirt")
	if skirt == null or tube.course.return_m <= 0.0:
		return
	var met: Array[String] = await _met(tube)
	t.check("%s: a ball on its way through touches only the bore and the banks" % tube.name, met.is_empty(), str(met.slice(0, 4)))
	skirt.position.y += WaterTube.SKIRT_CLEAR
	await physics_frame
	await physics_frame
	var planted: Array[String] = await _met(tube)
	t.check("PLANTED: %s, the rock flush with the bore is touched" % tube.name, not planted.is_empty(), str(planted.slice(0, 2)))
	skirt.position.y -= WaterTube.SKIRT_CLEAR
	await physics_frame
	await physics_frame


# Where balls let go in front of the banks touch the rock or the fill while they are in the bore, and what it took.
func _met(tube: WaterTube) -> Array[String]:
	var way = tube.course
	var found: Array[String] = []
	var hz := Engine.physics_ticks_per_second
	ball.source.hold = {}
	for across: float in THROUGH_M:
		for speed: float in THROUGH_SPEEDS:
			var from: Vector3 = way.frame(-way.mouth_m - way.apron_m - 4.0).origin + way.first.x * across
			from.y = _ground(from) + Tuning.RADIUS + 0.3
			ball.reset_to(from, way.first.z * speed)
			var was := speed
			for tick in int(hz * THROUGH_S):
				await physics_frame
				var at := ball.ball_position()
				var velocity: Vector3 = ball.state.velocity
				ball.add_external_accel(tube.push(at, velocity, Vector3.ZERO))
				var s: float = way.locate(at).x
				if s >= way.total - 0.5:
					break
				if way.contains(at):
					var state := PhysicsServer3D.body_get_direct_state(ball.body().get_rid())
					for i in state.get_contact_count():
						var other := state.get_contact_collider_object(i) as Node
						if other != null and other.get_parent() == tube and other.name in ["Skirt", "Fill"]:
							found.append("%s at s %.1f, %d m/s in at %.0f m: %.1f to %.1f m/s" % [other.name, s, int(speed), across, was, velocity.length()])
				was = velocity.length()
	return found


# Level rays from both sides at the heights where a ball on the ground touches a slope or a wall.
func _upright(tube: WaterTube) -> void:
	if not tube.has_node("Skirt"):
		return
	var way = tube.course
	var space := world.get_world_3d().direct_space_state
	var met := 0
	var slopes: Array[String] = []
	var s: float = way.throat()
	while s <= way.straight:
		var f: Transform3D = way.frame(s)
		for turn: float in [-1.0, 1.0]:
			for high: float in [0.25, 0.6, 0.95]:
				var to: Vector3 = f.origin
				to.y = _ground(to) + high
				var from: Vector3 = to + f.basis.x * turn * OPEN_M
				from.y = to.y
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Augments.WORLD_MASK))
				if hit.is_empty() or hit.collider.name != "Skirt":
					continue
				met += 1
				var lean := rad_to_deg(asin(clampf(absf(hit.normal.y), 0.0, 1.0)))
				if lean > UPRIGHT_DEG:
					slopes.append("%.0f degrees at %s" % [lean, hit.position.snappedf(0.1)])
		s += 1.0
	t.check("%s: the rock under it stands upright" % tube.name, met >= 30 and slopes.is_empty(), "%d looks, %d slopes, %s" % [met, slopes.size(), slopes.slice(0, 4)])


func _under(tube: WaterTube, speeds: Array, modes: Array) -> void:
	var way = tube.course
	var trials := 0
	var no_room := 0
	var held: Array[String] = []
	var was_low := false
	var s: float = way.throat()
	while s <= way.straight + 8.0:
		var f: Transform3D = way.frame(s)
		var side := f.basis.x
		var low := _low(way, s)
		var tries: Array[Dictionary] = []
		if low:
			for turn: float in [-1.0, 1.0]:
				for speed: float in speeds:
					tries.append({"s": s, "turn": turn, "out": way.half(s).x + FROM_M if speed > 0.0 else 0.0,
							"way": -side * turn, "speed": speed, "label": "s %.0f side %+d" % [s, int(turn)]})
		# An end of a low stretch: roll into it along the tube from the open side.
		if low != was_low and s > way.throat():
			var open_s := s + (4.0 if was_low else -EVERY_M - 4.0)
			var along: Vector3 = way.frame(open_s).basis.z * (-1.0 if was_low else 1.0)
			for turn: float in [-1.0, 1.0]:
				for across: float in [1.0, 3.5]:
					for speed: float in speeds:
						if speed > 0.0:
							tries.append({"s": open_s, "turn": turn, "out": across, "way": along, "speed": speed,
									"label": "along into the end at s %.0f, %.1f m %+d" % [s, across, int(turn)]})
		was_low = low
		for one in tries:
			for mode: String in modes:
				var from := _room(way, one.s, one.turn, one.out)
				if from == Vector3.INF:
					no_room += 1
					continue
				trials += 1
				var end := await _trial(way, from, one.way * one.speed, one.way, mode)
				if _trapped(way, end):
					held.append("%s at %d m/s, %s, ends %s" % [one.label, int(one.speed), mode, str(end.snappedf(0.1))])
		s += EVERY_M
	print("UNDER %s: %d balls, %d with no room, %d still under" % [tube.name, trials, no_room, held.size()])
	for line in held.slice(0, 12):
		print("HELD %s %s" % [tube.name, line])
	t.check("%s: balls were tried" % tube.name, trials > 40 or not spec_is_low(tube), str(trials))
	t.check("%s: no ball stays under the tube" % tube.name, held.is_empty(), "%d of %d, %s" % [held.size(), trials, str(held.slice(0, 4))])


# From each named place a ball gets away on every one of eight keys, and no ball that rolls there is caught. A place with
# no room for a ball, or a hollow shut in under a tube, holds nobody.
func _places() -> void:
	if T.plant_active("--plant-filled"):
		var block := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4.0, 20.0, 4.0)
		shape.shape = box
		block.add_child(shape)
		block.position = Vector3(-39.0, terrain.height(-39.0, 344.0), 344.0)
		world.add_child(block)
		await physics_frame
	var filled: Array[Vector2] = []
	for place: Vector2 in PLACES:
		var rolled: Vector2i = await _rolled_in(place)
		print("ROLLED %s: %d balls reached it, %d caught" % [str(place), rolled.x, rolled.y])
		t.check("no ball that rolls to %s is caught" % str(place), rolled.y == 0, str(rolled))
		var at := _set_down(place)
		if at == Vector3.INF:
			print("PLACE %s: no room for a ball there, rock or bore fills it" % str(place))
			filled.append(place)
			continue
		var open := _open(at)
		t.check("the place %s is not a closed room a ball fits in" % str(place), open, str(at.snappedf(0.1)))
		if not open:
			continue
		var got := await _ways_out(at)
		if got < 8:
			await _touches(at)
		print("PLACE %s: %d of 8 pushed balls got away, set %.1f m over the ground" % [str(place), got,
				at.y - _ground(at) - Tuning.RADIUS])
		t.check("the place %s lets a ball out" % str(place), got == 8, "%d of 8" % got)
	print("PLACES: %d of %d have no room for a ball and were not tried: %s" % [filled.size(), PLACES.size(), str(filled)])
	t.check("no further named place is filled", filled.all(func(place: Vector2) -> bool: return place in FILLED), str(filled))


# What a ball left at a place rests on, for the reading of a red.
func _touches(at: Vector3) -> void:
	ball.reset_to(at)
	for tick in Engine.physics_ticks_per_second * 2:
		await physics_frame
	var rests := ball.shown_position()
	var found: Array[String] = []
	var space := world.get_world_3d().direct_space_state
	for k in 26:
		var way := Vector3(k % 3 - 1, floori(k / 3.0) % 3 - 1, floori(k / 9.0) - 1).normalized()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(rests, rests + way * (Tuning.RADIUS + 0.15), Augments.WORLD_MASK))
		if not hit.is_empty():
			var body: Node = hit.collider
			var line := "%s/%s normal %s" % [body.get_parent().name, body.name, str((hit.normal as Vector3).snappedf(0.1))]
			if not found.has(line):
				found.append(line)
	print("TOUCH ball rests at %s, %.1f m over the ground: %s" % [str(rests.snappedf(0.1)), rests.y - _ground(rests) - Tuning.RADIUS, str(found)])


# On the highest thing under a spot that is below the pipe, never under a bank's thin skin. INF if a ball does not fit
# there, in the open or above it.
func _set_down(place: Vector2) -> Vector3:
	var floor_y := _ground(Vector3(place.x, 0.0, place.y))
	var from := Vector3(place.x, floor_y + 8.0, place.y)
	for one: WaterTube in _tubes:
		var at: Vector3 = one.course.locate(Vector3(place.x, floor_y, place.y))
		if at.x > one.course.throat() and at.x < one.course.total - one.course.return_m \
				and absf(at.y) < one.course.half(at.x).x:
			for point: Vector3 in one.course.ring(at.x):
				if point.y < from.y and Vector2(point.x - place.x, point.z - place.y).length() < 1.5:
					from.y = maxf(point.y - 0.05, floor_y + 0.1)
	var space := world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 12.0, Augments.WORLD_MASK))
	var rests: float = maxf(floor_y, (hit.position as Vector3).y if not hit.is_empty() else floor_y)
	var lift := 0.05
	while lift < 1.5:
		var at := Vector3(place.x, rests + Tuning.RADIUS + lift, place.y)
		if _free(at) and not _tubes.any(func(one: WaterTube) -> bool: return one.course.contains(at)):
			return at
		lift += 0.1
	return Vector3.INF


# Balls rolled at a named place from all round it, hands off. `reached` is how many came within 1.5 m, `caught` how many
# came to rest there and could not be pushed away again.
func _rolled_in(place: Vector2) -> Vector2i:
	var found := Vector2i.ZERO
	var spot := Vector3(place.x, 0.0, place.y)
	for k in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
		var start := _set_down(Vector2(place.x, place.y) - Vector2(way.x, way.z) * ROLL_FROM_M)
		if start == Vector3.INF:
			continue
		for speed: float in ROLL_SPEEDS:
			ball.source.hold = {}
			ball.reset_to(start, way * speed)
			var near := false
			var at := start
			for tick in int(Engine.physics_ticks_per_second * OUT_S):
				await physics_frame
				at = ball.shown_position()
				near = near or Vector2(at.x - spot.x, at.z - spot.z).length() < 1.5
			if not near:
				continue
			found.x += 1
			if Vector2(at.x - spot.x, at.z - spot.z).length() < 2.5 and await _ways_out(at) == 0:
				found.y += 1
	return found


# On how many of eight keys a ball at `at` gets five metres away, pushed back the other way if the first push meets a wall.
func _ways_out(at: Vector3) -> int:
	var got := 0
	for k in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
		ball.reset_to(at)
		var most := 0.0
		for way_now: Vector3 in [way, -way]:
			for tick in int(Engine.physics_ticks_per_second * PUSH_S):
				_keys(way_now, tick)
				await physics_frame
				var off := ball.shown_position() - at
				most = maxf(most, Vector2(off.x, off.z).length())
			if most >= 5.0:
				break
		if most >= 5.0:
			got += 1
	ball.source.hold = {}
	return got


func _free(at: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS - 0.03
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = Augments.WORLD_MASK
	probe.transform = Transform3D(Basis.IDENTITY, at)
	return world.get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty()


# Whether a ball could get from here to open ground, step by step over what lies there.
func _open(from: Vector3) -> bool:
	var todo: Array[Vector3] = [from]
	var seen := {Vector2i.ZERO: true}
	while not todo.is_empty():
		var at: Vector3 = todo.pop_back()
		if Vector2(at.x - from.x, at.z - from.z).length() > OPEN_M:
			return true
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var cell := Vector2i(roundi((at.x - from.x) / CELL_M), roundi((at.z - from.z) / CELL_M)) + step
			if seen.has(cell):
				continue
			var x := from.x + cell.x * CELL_M
			var z := from.z + cell.y * CELL_M
			for rise: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var next := Vector3(x, maxf(at.y + rise, _ground(Vector3(x, 0.0, z)) + Tuning.RADIUS + 0.05), z)
				if _free(next):
					seen[cell] = true
					todo.append(next)
					break
	return false


func _keys(way: Vector3, tick: int) -> void:
	ball.drive_basis = Basis.looking_at(way)
	ball.source.hold = {"move": Vector2(0, 1)}
	if tick % int(Engine.physics_ticks_per_second * JUMP_EVERY_S) == 0:
		ball.source.press = {"jump_pressed": true, "jump_held": true}


# Only a tube that comes back over itself lies low.
func spec_is_low(tube: WaterTube) -> bool:
	return tube.spec.has("return_m")


func _low(way, s: float) -> bool:
	var floor_y := _ground(way.frame(s).origin)
	var low := INF
	for point: Vector3 in way.ring(s):
		low = minf(low, point.y - floor_y)
	return low < LOW_M


# Still in the space under a low wall: within the tube's width, below its middle and where the wall is low.
func _trapped(way, at: Vector3) -> bool:
	var place: Vector3 = way.locate(at)
	var s := place.x
	if s < way.throat() - 2.0 or s > way.straight + 8.0:
		return false
	var f: Transform3D = way.frame(s)
	return absf((at - f.origin).dot(f.basis.x)) < way.half(s).x and at.y < f.origin.y and _low(way, s) \
		and not way.contains(at)


func _ground(at: Vector3) -> float:
	return terrain.height(at.x, at.z)


# Where a ball rests `out` metres or more to one side of the middle line with nothing in it: from there outward in
# small steps, so at 0 it is put as far under as it goes. INF if there is no such place.
func _room(way, s: float, turn: float, out: float) -> Vector3:
	var f: Transform3D = way.frame(s)
	var space := world.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = Augments.WORLD_MASK
	var bottom := INF
	for point: Vector3 in way.ring(s):
		bottom = minf(bottom, point.y)
	var across := out
	while across < way.half(s).x + FROM_M + 4.0:
		var flat := f.origin + f.basis.x * across * turn
		var floor_y := _ground(flat)
		var from := Vector3(flat.x, maxf(bottom - 0.05, floor_y + 0.2), flat.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, Augments.WORLD_MASK))
		var rests: float = maxf(floor_y, (hit.position as Vector3).y if not hit.is_empty() else floor_y)
		var lift := 0.05
		while lift < 0.8:
			var at := Vector3(flat.x, rests + Tuning.RADIUS + lift, flat.z)
			probe.transform = Transform3D(Basis.IDENTITY, at)
			# Never in the bore: the ball starts outside the tube.
			if not way.contains(at) and space.intersect_shape(probe, 1).is_empty():
				return at
			lift += 0.1
		across += 0.25
	return Vector3.INF


# Where a ball ends. Hands off it is left for OUT_S; with the keys it is pushed on the way it came for PUSH_S and then
# back the other way. One that is under the tube by then may only be rolling past, so it gets as long again to leave.
func _trial(way, from: Vector3, velocity: Vector3, heading: Vector3, mode: String) -> Vector3:
	ball.source.hold = {}
	ball.source.press = {}
	ball.reset_to(from, velocity)
	var hz := Engine.physics_ticks_per_second
	var at := from
	for tick in int(hz * OUT_S * 2.0):
		if tick >= hz * OUT_S and not _trapped(way, at):
			break
		if mode == "keys":
			_keys(heading if tick < hz * PUSH_S else -heading, tick)
		await physics_frame
		at = ball.shown_position()
		var f: Transform3D = way.frame(way.locate(at).x)
		# Well away and past the first second, there is no way back.
		if mode == "hands" and tick > hz and absf((at - f.origin).dot(f.basis.x)) > way.half(way.locate(at).x).x + 5.0:
			break
	ball.source.hold = {}
	return at
