extends SceneTree
# guards: src/world/contraptions.gd _drop_wall _turn_open _stand_unsealed

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# The lockers behind a valve's door and behind a cracked wall: the game is closed and continued. One that was emptied
# stands open and empty and never pays again, one that was opened keeps its part, one that was shut is shut.

const STAGE := 2

var _t := T.new("sealed_cache_continue_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "sealed_cache_continue_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(STAGE)
	var sealed: Array = await _sealed()
	_t.check("the Flume has a valve and a wall with a locker", sealed.size() >= 2 and sealed.any(_is_valve) and sealed.any(func(d) -> bool: return not _is_valve(d)), str(sealed.map(_id)))
	_c.game.flow.keep_now()
	_t.check("Continue goes on before anything is opened", await _c.again())
	sealed = await _sealed()
	_t.eq("and every locker is shut", sealed.filter(_open).map(_id), [])

	# The valve's locker is emptied, the wall's part is left lying.
	for d in sealed:
		await _smash(d)
		if not _t.check("%s opens" % _id(d), _open(d) and d.cache_site.pickup != null):
			quit(_t.verdict())
			return
	var emptied: String = _id(sealed.filter(_is_valve)[0])
	var left: String = _id(sealed.filter(func(d) -> bool: return not _is_valve(d))[0])
	var site = _named(sealed, emptied).cache_site
	await _take(site)
	_t.check("%s gives its part" % emptied, site.pickup_taken)
	var lies: Vector3 = _named(sealed, left).cache_site.pickup.global_position
	var part: String = _named(sealed, left).cache_site.pickup_part
	var parts: Array = _c.game.run.parts.duplicate()
	_c.game.flow.keep_now()

	for turn in ["Continue", "a second Continue"]:
		_t.check("%s goes on" % turn, await _c.again())
		sealed = await _sealed()
		_t.eq("%s: the parts are those of before" % turn, _c.game.run.parts, parts)
		_t.eq("%s: every opened locker stands open" % turn, sealed.filter(_open).size(), sealed.size())
		_t.check("%s: %s is empty" % [turn, emptied], _named(sealed, emptied).cache_site.done and _named(sealed, emptied).cache_site.pickup == null)
		var again: Node3D = _named(sealed, left).cache_site.pickup
		_t.check("%s: %s still holds its part" % [turn, left], again != null and again.global_position.distance_to(lies) < 0.1 and _named(sealed, left).cache_site.pickup_part == part)
		await _smash(_named(sealed, emptied))
		_t.check("%s: %s pays nothing more" % [turn, emptied], _named(sealed, emptied).cache_site.pickup == null and _c.game.run.parts == parts, str(_c.game.run.parts))
	if _named(sealed, left).cache_site.pickup != null:
		await _take(_named(sealed, left).cache_site)
	_t.eq("the part that waited is taken once", _c.game.run.parts.size(), parts.size() + 1)

	# A try again after a death is a new visit: everything is shut.
	_c.game.flow.retry_stage()
	sealed = await _sealed()
	_t.eq("a retry shuts them all", sealed.filter(_open).map(_id), [])
	_c.close()
	await _one_piece()
	quit(_t.verdict())


# A park gives one piece for the companion: with the first locker, and with no other after Continue or a retry.
func _one_piece() -> void:
	await _c.start(STAGE)
	var sealed: Array = await _sealed()
	var first: String = _id(sealed[0])
	var other: String = _id(sealed[1])
	var before := _pieces()
	await _smash(sealed[0])
	_t.eq("%s gives the companion a piece" % first, _pieces(), before + 1)
	_c.game.flow.keep_now()
	_t.check("Continue goes on with one locker open", await _c.again())
	sealed = await _sealed()
	await _smash(_named(sealed, other))
	_t.check("%s opens after Continue" % other, _open(_named(sealed, other)))
	_t.eq("and gives no second piece", _pieces(), before + 1)
	_c.game.flow.retry_stage()
	_c.game.flow.keep_now()
	_t.check("Continue goes on after a retry", await _c.again())
	sealed = await _sealed()
	await _smash(_named(sealed, other))
	_t.check("%s opens again" % other, _open(_named(sealed, other)))
	_t.eq("and the park has still given one piece", _pieces(), before + 1)
	_c.close()


func _pieces() -> int:
	return _c.game.run.companion.get("owned", []).size()


func _is_valve(d: Dictionary) -> bool:
	return d.spec.kind == "valve"


func _id(d: Dictionary) -> String:
	return d.spec.id


func _open(d: Dictionary) -> bool:
	return bool(d.open if _is_valve(d) else d.broken)


func _named(rows: Array, id: String) -> Dictionary:
	return rows.filter(func(d) -> bool: return _id(d) == id)[0]


# Every valve and wall with a locker, once the machines of the park stand.
func _sealed() -> Array:
	await _c.built()
	var world = _c.game.world
	for i in 1200:
		if world.contraptions.has(STAGE):
			break
		await process_frame
	await _c.ticks(3)
	var machines = world.contraptions[STAGE]
	return (machines.valves + machines.walls).filter(func(d) -> bool: return d.has("cache_site") and is_instance_valid(d.cache_site))


# At speed into the wheel or the wall, and then well away while the door goes down.
func _smash(d: Dictionary) -> void:
	var game = _c.game
	var speed: float = game.ctx.tuning.f("cruise") * 1.5
	for way: float in [1.0, -1.0]:
		if _is_valve(d):
			game.player.reset_to(d.at + Vector3(way * 1.5, 0.0, 0.0), Vector3(-way * speed, 0.0, 0.0))
		else:
			var along := Basis(Vector3.UP, float(d.spec.turn)).z * way
			game.player.reset_to((d.home as Vector3) + along * 3.0, -along * speed)
		await _c.ticks(2)
		if _open(d):
			break
	await _c.roll_to((d.home if d.has("home") else d.at) + Vector3(0.0, 60.0, 0.0), ceili(Engine.physics_ticks_per_second * 0.8))


func _take(site) -> void:
	var at: Vector3 = site.pickup.global_position
	await _c.roll_to(at + Vector3(0.0, 40.0, 0.0), 3)
	await _c.roll_to(at + Vector3.UP, 4)
