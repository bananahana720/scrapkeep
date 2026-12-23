extends SceneTree

# The dent and road cones where the ball last broke (src/presentation/death_cones.gd), on stand-in
# ground: real colliders in a headless run, so where things are put, not how they look.
const T := preload("res://tests/support/t.gd")
const DeathCones := preload("res://src/presentation/death_cones.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const BallState := preload("res://src/movement/ball_state.gd")

var t := T.new("death_cones_test")
var ground: Array[Node] = []
var tick := 1.0 / Engine.physics_ticks_per_second


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_counts()
	await _on_flat()
	await _where_it_can_stand()
	await _bowled()
	quit(t.verdict())


func _counts() -> void:
	var here := Vector3(10, 1, 10)
	var far := Vector3(60, 1, 10)
	var days := func(places: Array) -> int: return int(DeathCones.last_spot(places).get("days", 0))
	t.check("one day that ended there is one cone, each more one more, three at the most",
		days.call([here]) == 1 and days.call([here + Vector3(3, 0, 0), here]) == 2 and days.call([here, here, here, here, here]) == 3,
		"%d %d %d" % [days.call([here]), days.call([here, here]), days.call([here, here, here, here, here])])
	t.check("days that ended somewhere else do not count, and the last one is the spot",
		days.call([far, far, here]) == 1 and DeathCones.last_spot([far, here])["at"] == here and DeathCones.last_spot([]).is_empty(), "")


func _on_flat() -> void:
	await _floor([_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))])
	var at := Vector3(0, 1, 0)
	var one := _laid(Ctx.new(), [at])
	var three := _laid(Ctx.new(), [at, at, at])
	t.check("on open ground the dent is where the ball broke, on the ground",
		not one.dent.is_empty() and (one.dent["at"] as Vector3).distance_to(Vector3.ZERO) < 0.01, str(one.dent.get("at")))
	var feet := three.cones.map(func(cone: Dictionary) -> Vector3: return cone["pos"])
	var apart := feet.size() == 3
	for i in feet.size():
		apart = apart and absf(feet[i].y) < 0.01 and feet[i].length() > DeathCones.DENT_M * 0.5
		for j in i:
			apart = apart and feet[i].distance_to(feet[j]) > DeathCones.FOOT_M
	t.check("three days, three cones on the ground beside the dent and clear of each other", one.cones.size() == 1 and apart, str(feet))
	var again := _laid(Ctx.new(), [at, at, at])
	var other := Ctx.new()
	other.run.run_seed = 99
	var moved := _laid(other, [at, at, at])
	t.check("the same run seed lays them the same way, another seed another",
		_places(three) == _places(again) and _places(three) != _places(moved), "")
	for cones in [one, three, again, moved]:
		cones.free()


func _where_it_can_stand() -> void:
	# A plank tipped 40 degrees under the death, with level ground seven metres along.
	var steep := _box(Vector3(0, 0, 0), Vector3(12, 0.4, 12))
	steep.rotation.z = deg_to_rad(40.0)
	await _floor([steep, _box(Vector3(10, -0.5, 0), Vector3(8, 1, 12))])
	var found := _laid(Ctx.new(), [Vector3(1, 3, 0)])
	t.check("never on a slope too steep for a cone: the nearest level ground instead",
		not found.dent.is_empty() and (found.dent["up"] as Vector3).y >= DeathCones.FLAT_UP
			and found.cones.all(func(cone: Dictionary) -> bool: return (cone["basis"] as Basis).y.y >= DeathCones.FLAT_UP)
			and (found.dent["at"] as Vector3).x > 5.0, str(found.dent.get("at")))
	found.free()

	# Water on the near side of x = 4.
	await _floor([_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))])
	var ctx := Ctx.new()
	ctx.terrain._map.water_below_x = 4.0
	var dry := _laid(ctx, [Vector3(0, 1, 0)])
	t.check("never in water: the dent and the cones go to the dry side",
		not dry.dent.is_empty() and (dry.dent["at"] as Vector3).x >= 4.0
			and dry.cones.all(func(cone: Dictionary) -> bool: return (cone["pos"] as Vector3).x >= 4.0), str(dry.dent.get("at")))
	ctx.terrain._map.water_below_x = 40.0
	var none := _laid(ctx, [Vector3(0, 1, 0)])
	t.check("with no good ground within 12 m there is nothing", none.dent.is_empty() and none.get_child_count() == 0, str(none.dent))
	dry.free()
	none.free()

	# A shaft of level ground walled in by rock, with more level ground outside the wall.
	await _floor([_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80)), _box(Vector3(2.5, 3, 0), Vector3(1, 6, 12))])
	var walled := _laid(Ctx.new(), [Vector3(1.4, 1, 0)])
	t.check("never inside rock or through it: the crew stays on the ball's side of a wall",
		not walled.dent.is_empty() and (walled.dent["at"] as Vector3).x < 2.0
			and walled.cones.all(func(cone: Dictionary) -> bool: return (cone["pos"] as Vector3).x < 2.0),
		"%s %s" % [walled.dent.get("at"), _places(walled).map(func(xf: Transform3D) -> Vector3: return xf.origin)])
	walled.free()

	# A narrow beam over nothing: no foot fits on it.
	await _floor([_box(Vector3(0, -0.5, 0), Vector3(40, 1, 0.3))])
	var beam := _laid(Ctx.new(), [Vector3(0, 1, 0)])
	t.check("never half in the air: a beam narrower than a cone's foot gets nothing", beam.dent.is_empty(), str(beam.dent.get("at")))
	beam.free()


func _bowled() -> void:
	await _floor([_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))])
	var ctx := Ctx.new()
	var cones := _laid(ctx, [Vector3(0, 1, 0)])
	var home: Vector3 = cones.cones[0]["pos"]
	var kicked := []
	cones.prop_kicked.connect(func(_at: Vector3, mode: String, _speed: float, _tags: Array): kicked.append(mode))
	ctx.player.at = home + Vector3(-0.5, 1.0, 0.0)
	ctx.player.state.velocity = Vector3(14, 0, 0)
	cones._process(tick)
	ctx.player.at = Vector3(1e6, 0, 1e6)
	for i in Engine.physics_ticks_per_second * 4:
		cones._process(tick)
	var rest: Vector3 = cones.kicks.base_of(0).origin
	t.check("a ball rolling through bowls a cone over, and it lies where it was thrown",
		kicked == ["fly"] and rest.x - home.x > 2.0, "%s, %.1f m on" % [kicked, rest.x - home.x])
	cones.free()


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	return body


func _floor(bodies: Array) -> void:
	for body in ground:
		body.free()
	ground.assign(bodies)
	for body in bodies:
		root.add_child(body)
	for i in 3:
		await physics_frame


func _laid(ctx: Ctx, places: Array) -> DeathCones:
	var cones := DeathCones.new()
	root.add_child(cones)
	cones.setup(ctx)
	cones.set_process(false)
	cones.seek(places, "dam")
	for i in 40:
		cones._process(tick)
	return cones


func _places(cones: DeathCones) -> Array:
	return cones.cones.map(func(cone: Dictionary) -> Transform3D: return Transform3D(cone["basis"], cone["pos"]))


class Flow extends RefCounted:
	func in_stage() -> bool:
		return true


class Player extends RefCounted:
	var at := Vector3(1e6, 0, 1e6)
	var state := BallState.new()

	func shown_position() -> Vector3:
		return at

	func frozen() -> bool:
		return false


class Map extends RefCounted:
	var park := {"map": "dam"}
	var water_below_x := -1e9

	func material_at(x: float, _z: float) -> String:
		return "water" if x < water_below_x else "rock"


class Terrain extends RefCounted:
	var flood = null
	var _map := Map.new()

	func map():
		return _map

	func top_surface(x: float, z: float) -> Dictionary:
		return {"point": Vector3(x, 0.0, z), "normal": Vector3.UP}


class Ctx extends RefCounted:
	var events := GameEvents.new()
	var run := RunState.new()
	var flow := Flow.new()
	var player := Player.new()
	var terrain := Terrain.new()
	var profile = null
