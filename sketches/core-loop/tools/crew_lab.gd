extends "res://tools/crew_film.gd"

# Does it pay to lead Tally's crew (combat/tally_crew.gd)? A crowd of the same size and helpers at the same times, for three who play:
# "leads" rolls to where the crowd stands between the ball and a helper and calls on the beat, "ignores" only rams, "mashes" rams and
# presses both calls all the time. All ram alike when they have no better idea.
# --crew=1 --seeds=3 --seconds=40 --crowd=8
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const LINE_M := 2.4
const GIVES_S := 6.0
const CALL_GAP_S := 0.3
const BEHIND_M := 9.0
const WAYS: Array[String] = ["ignores", "mashes", "leads"]
const KINDS: Array[String] = ["chaser", "chaser", "chaser", "hooker", "lobber"]

var _rng := RandomNumberGenerator.new()
var _beaten := 0
var _hurt := 0.0
var _called := 0.0


func _play() -> void:
	_game.events.enemy_killed.connect(func(_enemy: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> void: _beaten += 1)

	_game.events.player_hit.connect(func(amount: float, _source_name: String) -> void: _hurt += amount)
	var sums := {}
	for way in WAYS:
		sums[way] = 0
	for seed_of in int(_args.get("--seeds", "3")):
		for way in WAYS:
			if _args.has("--way") and way != _args["--way"]:
				continue
			sums[way] += await _round(way, seed_of + int(_args.get("--from", "1")))
	print("LAB crew %s: %s" % [_args["--crew"], sums])


func _foes() -> Array:
	return get_nodes_in_group("enemy").filter(func(foe: Node3D) -> bool: return is_instance_valid(foe) and not foe.is_dead() and not foe.is_queued_for_deletion())


func _round(way: String, seed_of: int) -> int:
	var crew: Object = _game.combat.crew
	var helpers: AllyHusk = _game.combat.ally_husks
	for foe in get_nodes_in_group("enemy"):
		foe.queue_free()
	helpers.reset()
	crew.clear()
	_rng.seed = seed_of
	seed(seed_of)
	_game.player.reset_to(_spot(FROM.x, FROM.y, 1.0))
	for i in 20:
		await physics_frame
	_beaten = 0
	_hurt = 0.0
	crew.calls = 0
	crew.struck = 0
	crew.homes = 0
	crew.calls_on_beat = 0
	var step := 1.0 / Engine.physics_ticks_per_second
	var clock := 0.0
	var gives := 1.0
	var rolled := 0.0
	while clock < float(_args.get("--seconds", "40")):
		await physics_frame
		clock += step
		_since += step
		_called += step
		_game.run.set_max_hp(99999.0)
		rolled += _game.player.planar_velocity().length() * step
		var foes := _foes()
		if foes.size() < int(_args.get("--crowd", "8")):
			_joins()
		gives -= step
		if gives <= 0.0 and crew.on():
			gives = GIVES_S
			var at := _around(18.0)
			crew.raise({"kind": "chaser", "elite": false, "radius": 1.0, "half_height": 1.2}, at)
		_plays(way, foes, helpers, crew)
	print("ROUND %s seed %d: beaten %d, hurt %.0f, calls %d (%d on the beat), struck %d, home %d, %.1f m/s" % [way, seed_of, _beaten, _hurt, crew.calls, crew.calls_on_beat, crew.struck, crew.homes, rolled / clock])
	return _beaten


func _around(far: float) -> Vector3:
	var at: Vector3 = _game.player.ball_position() + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * far
	return _spot(at.x, at.z, 0.0)


func _joins() -> void:
	var at := _around(26.0)
	var _foe: Node3D = _game.combat.spawn_enemy(KINDS[_rng.randi() % KINDS.size()], at + Vector3.UP)


func _plays(way: String, foes: Array, helpers: AllyHusk, crew: Object) -> void:
	_source.press = {}
	_source.hold = {}
	if foes.is_empty():
		return
	var here: Vector3 = _game.player.ball_position()
	var nearest: Node3D = foes[0]
	for foe: Node3D in foes:
		if foe.global_position.distance_to(here) < nearest.global_position.distance_to(here):
			nearest = foe
	var goal := nearest.global_position
	var throws: Object = _game.combat.machine_throw
	var on_beat := MusicBeat.on_time()
	if throws.ringing != null:
		_eyes(here, goal)
		if on_beat:
			_source.press["fire_pressed"] = true
	elif way == "mashes":
		_eyes(here, goal)
		_source.press["fire_pressed"] = true
		_source.press["harpoon_pressed"] = true
	elif way == "leads":
		var waiting := helpers.husks.filter(func(unit: Node3D) -> bool: return crew.is_ready(unit))
		if not waiting.is_empty():
			goal = _leads(waiting, foes, here, goal, on_beat)
	var push := (goal - here).slide(Vector3.UP).normalized()
	var yaw: Basis = _game.camera.yaw_basis()
	_source.hold["move"] = Vector2(push.dot(yaw.x), push.dot(-yaw.z))


func _eyes(here: Vector3, at: Vector3) -> void:
	_game.camera.snap((at - here).slide(Vector3.UP).normalized())


# Where it rolls. It calls when two or more stand on the line.
func _leads(waiting: Array, foes: Array, here: Vector3, goal: Vector3, on_beat: bool) -> Vector3:
	var home := 0
	var most := 0
	var best: Node3D = null
	for unit: Node3D in waiting:
		home += _on_line(foes, unit.global_position, here)
	for foe: Node3D in foes:
		var many := 0
		for unit: Node3D in waiting:
			many += _on_line(foes, unit.global_position, foe.global_position)
		if many > most:
			most = many
			best = foe
	if on_beat and _called > CALL_GAP_S and maxi(home + 1, most) >= 2:
		_called = 0.0
		if home + 1 >= most:
			_source.press["harpoon_pressed"] = true
		else:
			_eyes(here, best.global_position)
			_source.press["fire_pressed"] = true
	var helper: Vector3 = waiting[0].global_position
	var middle := Vector3.ZERO
	for foe: Node3D in foes:
		middle += foe.global_position / foes.size()
	var place := middle + (middle - helper).slide(Vector3.UP).normalized() * BEHIND_M
	return place if place.distance_to(here) > 4.0 else goal


func _on_line(foes: Array, from: Vector3, to: Vector3) -> int:
	return foes.filter(func(foe: Node3D) -> bool:
		var at := Geometry3D.get_closest_point_to_segment(foe.global_position.slide(Vector3.UP), from.slide(Vector3.UP), to.slide(Vector3.UP))
		return at.distance_to(foe.global_position.slide(Vector3.UP)) < LINE_M and at.distance_to(from.slide(Vector3.UP)) > 1.0).size()

