# smoke: timeout=480s fixed-fps=90 (every wait is counted in physics frames)
extends SceneTree

# The machines a newcomer meets first never hit a ball that stands on its brakes and leaves as soon as it has seen the
# mark, also where a wall or running water shuts most ways: there the blow warns longer, or it does not begin. In the
# open every blow begins, with its own warning. `--plant-short` lets every blow begin with its own warning everywhere,
# `--plant-dry` hides the running water from them.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const T := preload("res://tests/support/t.gd")
const SEEN_S := 0.35
const WAYS := 24
# How far past the mark the way has to be free.
const SPARE_M := 1.0
const FURTHEST_M := 14.0
const FAST_WATER := 5.0
# A ball that is still this slow after this long is held: it takes another way.
const HELD_S := 0.2
const HELD_SPEED := 2.5
const OTHER_WAY := 0.7
const OFF_M := 14.0
const SETTLE_S := 0.7
const CASE_S := 8.0
const KINDS := ["plated_brute", "ramp_flipper", "reactor_relic", "mag_trapper"]
const PLACES := {"in the open": Vector2(169, 481), "beside the wall": Vector2(101, 491), "by the hall door": Vector2(100.8, 542)}

var game
var works
var t := T.new("narrow_place_test")
var hits := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.trim_prefix("--hz="))
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	works = get_first_node_in_group(PipeWorks.GROUP)
	if T.plant_active("--plant-dry"):
		works.remove_from_group(PipeWorks.GROUP)
	var longer := 0
	for place: String in PLACES:
		for kind: String in KINDS:
			var began := 0
			for toward: Vector3 in [Vector3.FORWARD, Vector3.LEFT, Vector3.BACK]:
				var met := await _case(kind, PLACES[place], toward)
				t.eq("%s %s: nobody is hit" % [kind, place], hits.size(), 0)
				began += int(met["began"])
				if place == "in the open":
					t.eq("%s %s keeps its own warning" % [kind, place], met["longer"], false)
				longer += int(met["longer"])
			if place != "by the hall door":
				t.check("%s %s begins its blow" % [kind, place], began > 0, "%d times in 3" % began)
	t.check("beside the wall a blow warns longer", longer > 0, "%d did" % longer)
	_clear()
	game.free()
	quit(t.verdict())


func _clear() -> void:
	for group in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			if is_instance_valid(node):
				node.free()
	hits.clear()


# One machine and one ball on its brakes. When a mark lies on it the ball sees it, takes the shortest free way and brakes
# again once it is out.
func _case(kind: String, place: Vector2, toward: Vector3) -> Dictionary:
	_clear()
	var rate := Engine.physics_ticks_per_second
	var spot: Vector3 = game.ctx.terrain.drop_point(place.x, place.y, 1.02)
	game.run.set_max_hp(99999.0)
	game.player.reset_to(spot)
	game.player.source.hold = {"brake_held": true}
	var ranks: Array = PackMuster.form([kind], game.ctx.stages.world_of(1), 1)
	var from: Vector3 = game.ctx.terrain.drop_point(spot.x + toward.x * OFF_M, spot.z + toward.z * OFF_M, 2.4)
	var foe: Node3D = game.ctx.spawner.spawn_enemy(kind, from) if ranks.is_empty() else game.ctx.spawner.muster(ranks[0], from, "", Vector3.INF, 1.0, 0)
	foe.hit_player.connect(func(amount: float, _shove: Vector3): hits.append(amount))
	var own: float = foe.warn_seconds
	if T.plant_active("--plant-short"):
		foe.spec = foe.spec.duplicate()
		foe.spec["fixed_warning"] = true
	var met := {"began": false, "longer": false}
	var seen := 0
	var held := 0
	var tried := []
	var way := Vector3.ZERO
	for frame in int(CASE_S * rate):
		foe.hp = 1.0e6
		var at: Vector3 = game.player.shown_position()
		var over := get_nodes_in_group("telegraph").filter(func(one: Node) -> bool: return one.is_hostile() and one.contains(at))
		if over.is_empty():
			seen = 0
			held = 0
			tried.clear()
			way = Vector3.ZERO
			if met["began"] and foe.telegraph() == null:
				break
		elif frame > int(SETTLE_S * rate):
			met["began"] = true
			met["longer"] = met["longer"] or foe.warn_seconds > own + 0.01
			seen += 1
			var slow: bool = seen > int((SEEN_S + HELD_S) * rate) and game.player.planar_velocity().length() < HELD_SPEED
			held = held + 1 if slow else 0
			if seen == int(SEEN_S * rate) or held > int(HELD_S * rate):
				way = _way(at, over[0], tried)
				tried.append(way)
				held = 0
		game.camera.snap(Vector3.FORWARD)
		game.player.source.hold = {"move": Vector2(way.x, -way.z)} if way != Vector3.ZERO else {"brake_held": true}
		await physics_frame
		if hits.size() > 0:
			break
	return met


# The shortest way out of the mark that the ball can roll, not one of those it has tried.
func _way(at: Vector3, mark: Node3D, tried: Array) -> Vector3:
	var best := INF
	var pick := Vector3.ZERO
	for n in WAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * n / WAYS)
		var metres := 0.0
		while metres < FURTHEST_M and mark.contains(at + way * metres):
			metres += 0.25
		if metres < best and not tried.any(func(old: Vector3) -> bool: return way.dot(old) > OTHER_WAY) and _rolls(at, way, metres + SPARE_M):
			best = metres
			pick = way
	return pick


# Metre by metre over the floor: no wall, no drop, no water that runs another way.
func _rolls(at: Vector3, way: Vector3, metres: float) -> bool:
	var space := root.world_3d.direct_space_state
	var mine := [game.player.body().get_rid()]
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = SphereShape3D.new()
	body.shape.radius = 0.85
	body.exclude = mine
	var from := at
	for step in range(1, ceili(metres) + 1):
		var next := at + way * minf(step, metres)
		next.y = from.y
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(next, next + Vector3.DOWN * 2.2, 1, mine))
		if floor_hit.is_empty():
			return false
		if floor_hit["position"].y + 1.0 - from.y > 0.35:
			return false
		next.y = floor_hit["position"].y + 1.0 / maxf(floor_hit["normal"].y, 0.5)
		body.transform.origin = from + Vector3.UP * 0.05
		body.motion = next - from
		var water: Vector3 = works.current(next)
		if space.cast_motion(body)[0] < 1.0 or (water.length() > FAST_WATER and way.dot(water.normalized()) < 0.3):
			return false
		from = next
	return true
