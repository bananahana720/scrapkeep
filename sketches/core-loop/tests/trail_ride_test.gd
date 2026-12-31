extends SceneTree

@warning_ignore_start("return_value_discarded")

# Rules of riding a track (trail_ride.gd): whoever joins at its start and keeps the speed to its end has ridden it, at any
# physics rate. Too slow, too long away, joined late or against its way is not a ride. The best try and the rank stay in
# the profile, and a ridden park's part hangs among the first three hooks.

const TrailRide := preload("res://src/presentation/trail_ride.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const Trail := preload("res://src/core/trail.gd")
const Context := preload("res://src/core/context.gd")
const Profile := preload("res://src/core/profile.gd")
const Terrain := preload("res://src/world/terrain.gd")
const RunState := preload("res://src/core/run_state.gd")
const MorningCard := preload("res://src/ui/morning_card.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Parts := preload("res://src/build/parts.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "park_dam"
const ROWS := [{"id": "way", "kind": "track", "points": [[0, 0], [0, 100]]}, {"id": "ring", "kind": "circle", "points": [[0, 0], [9, 9], [0, 18]]}]

var _t := T.new("trail_ride_test")
var _told: Array = []


class Bare extends Terrain:
	func map_for(_stage: int) -> RefCounted:
		return RefCounted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ctx := _context()
	var ride := TrailRide.new()
	ride.setup(ctx)
	ride.ended.connect(func(_park: String, far: float, rank: int) -> void: _told.append([snappedf(far, 0.1), rank]))
	ride.watch(PARK, ROWS)
	for hz: int in [60, 90, 120]:
		for want: Array in [[26.0, 1], [34.0, 2], [42.0, 3]]:
			_t.eq("ridden at %d m/s and %d Hz" % [want[0], hz], _roll(ride, hz, [[Vector2(4, -30), want[0]], [Vector2(4, 130), 0]]), [[1.0, want[1]]])
		_t.eq("the slowest moment gives the rank at %d Hz" % hz,
			_roll(ride, hz, [[Vector2(4, -30), 42.0], [Vector2(4, 50), 26.0], [Vector2(4, 60), 42.0], [Vector2(4, 130), 0]]), [[1.0, 1]])
		_t.eq("a hook out and back is still a ride at %d Hz" % hz,
			_roll(ride, hz, [[Vector2(0, -30), 34.0], [Vector2(0, 40), 34.0], [Vector2(18, 55), 34.0], [Vector2(0, 72), 34.0], [Vector2(0, 130), 0]]), [[1.0, 2]])
		_t.eq("and a wide one, 30 m farther along, at %d Hz" % hz,
			_roll(ride, hz, [[Vector2(0, -30), 34.0], [Vector2(0, 40), 34.0], [Vector2(18, 52), 34.0], [Vector2(18, 68), 34.0], [Vector2(0, 80), 34.0], [Vector2(0, 130), 0]]), [[1.0, 2]])
		_t.eq("too slow half way ends it there at %d Hz" % hz, _roll(ride, hz, [[Vector2(0, -30), 26.0], [Vector2(0, 50), 10.0], [Vector2(0, 130), 0]]), [[0.5, 0]])
		_t.eq("away too long ends it where the ball left at %d Hz" % hz,
			_roll(ride, hz, [[Vector2(0, -30), 26.0], [Vector2(0, 50), 26.0], [Vector2(90, 60), 0]]), [[0.5, 0]])
	_t.eq("joined late is no ride", _roll(ride, 60, [[Vector2(30, 40), 26.0], [Vector2(0, 45), 26.0], [Vector2(0, 130), 0]]), [])
	_t.eq("nor is the way back", _roll(ride, 60, [[Vector2(0, 130), 26.0], [Vector2(0, -30), 0]]), [])
	_told.clear()
	ride.step(Vector2(0, 2), Vector2(0, 26), 1.0 / 60.0)
	ride.step(Vector2(0, 99), Vector2(0, 26), 1.0 / 60.0)
	_t.eq("nor being set down at its end", _told, [])
	_t.eq("nor a plain roll", _roll(ride, 60, [[Vector2(0, -30), 20.0], [Vector2(0, 130), 0]]), [])
	ride.watch("park_slag_bowl", ROWS)
	_t.eq("nor a place without a row", _roll(ride, 60, [[Vector2(0, -30), 26.0], [Vector2(0, 130), 0]]), [])
	ride.free()
	ctx.events.free()
	_kept()
	_gift()
	_own_track()
	_t.eq("every row is a park of the run and a part that does something new", Trail.parts().keys().filter(func(park: String) -> bool:
		return not FileAccess.file_exists("res://src/world/park/%s.json" % park) or not Parts.has(Trail.parts()[park])), [])
	for park: String in Trail.parts():
		var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % park))["trace_rows"]
		_t.check("%s has a track to ride" % park, rows.any(func(row: Dictionary) -> bool: return row["kind"] == "track"))
	quit(_t.verdict())


func _kept() -> void:
	var store := _blank()
	_t.eq("nothing kept, nothing closed", Trail.marks(store).filter(func(m: Array) -> bool: return m[0] > 0.0 or m[1] > 0), [])
	Trail.keep(store, PARK, "way", 0.6, 0)
	Trail.keep(store, PARK, "way", 0.4, 0)
	_t.eq("the best try is", Trail.marks(store)[0], [0.6, 0])
	Trail.keep(store, PARK, "way", 1.0, 2)
	Trail.keep(store, PARK, "way", 1.0, 1)
	Trail.keep(store, PARK, "other", 0.9, 0)
	_t.eq("with the track it was", Trail.kept(store)[PARK]["track"], "way")
	_t.eq("and the best rank", Trail.marks(store)[0], [1.0, 2])
	store.camp_set(Trail.KEY, {PARK: "bent", "park_pit": {"far": 9.0, "rank": 40.0}, "elsewhere": {"far": 1.0, "rank": 1.0}})
	_t.eq("a damaged save reads as what is left of it", Trail.kept(store), {"park_pit": {"far": 1.0, "rank": 3, "track": ""}})
	_t.eq("one mark a park", Trail.marks(store).size(), Trail.parts().size())
	_t.eq("the card has no such row unless told", MorningCard.ledger_rows({"cogs": 3})[-1][0], "Kept")
	_t.eq("and one when it is", MorningCard.ledger_rows({"cogs": 3, "trail": Trail.marks(store)})[-1][0], "Trail")


func _gift() -> void:
	var store := _blank()
	_t.eq("no part before a ride", Trail.gift(store, 7, []), "")
	Trail.keep(store, "park_dam", "way", 1.0, 1)
	Trail.keep(store, "park_pit", "way", 1.0, 1)
	_t.eq("the newest comes first", Trail.gift(store, 0, []), Trail.parts()["park_pit"])
	store.camp_set(Trail.NEWEST, "")
	var later := range(4).map(func(run_seed: int) -> String: return Trail.gift(store, run_seed, []))
	_t.check("later runs hang one after the other", later[0] != later[1] and later[0] == later[2])
	_t.check("never one that hangs there already", Trail.gift(store, 0, [later[0]]) == later[1])
	var ctx := _context()
	var run := ctx.run
	run.run_seed_override = 5
	run.begin(ClassDef.all()[0])
	var before: Array = run.start_pick_options()
	run.hold_in_start_pick("double_feed")
	run.hold_in_start_pick("frost_vane", 0)
	_t.eq("a park's own gift and this one hang side by side", run.start_pick_options(), ["frost_vane", before[1], "double_feed"])
	Trail.keep(ctx.profile, "park_dam", "way", 1.0, 1)
	run.begin(ClassDef.all()[0])
	Trail.begin(ctx.profile, run)
	_t.eq("a new run begins with the ridden park's part on its first hook", run.start_pick_options()[0], Trail.parts()["park_dam"])
	_t.eq("and it is the newest no longer", (ctx.profile as Profile).camp_get(Trail.NEWEST), "")
	ctx.events.free()
	var mine := _blank()
	var other := _blank()
	Trail.keep(mine, "park_dam", "way", 0.3, 0)
	Trail.keep(other, "park_dam", "way", 1.0, 2)
	Trail.keep(other, "park_pit", "way", 0.5, 0)
	Trail.keep(mine, "park_flume", "way", 1.0, 1)
	Trail.keep(other, "park_flume", "way", 1.0, 3)
	for pair: Array in [[mine, other], [other, mine]]:
		var both := _blank()
		both.set_camp(Profile.merge(_doc_of(pair[0]), _doc_of(pair[1]))["camp"])
		_t.eq("two copies of a save keep the better ride of each park", Trail.marks(both).slice(0, 3), [[1.0, 2], [1.0, 3], [0.5, 0]])


func _doc_of(store: Profile) -> Dictionary:
	return {"options": [], "achievements": {}, "stats": {}, "equipped": {}, "camp": store.camp()}


func _own_track() -> void:
	var home := Node3D.new()
	var tiles := GroundTraces.own_track(home, [[0, 0], [0, 100]], 2.6, Color.WHITE, func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z),
		func(at: Vector3) -> String: return "" if at.z > 80.0 else "planks", 1)
	var laid := tiles.filter(func(tile: Decal) -> bool: return tile != null)
	_t.eq("the player's own track lies on one side of the old one", laid.filter(func(tile: Decal) -> bool: return absf(tile.position.x - 2.6) > 0.1).size(), 0)
	_t.check("and only where the ground takes a mark", laid.size() == 20 and tiles.size() == 25)
	home.free()


func _blank() -> Profile:
	return Profile.new("user://trail_ride_test/none.json")


func _context() -> Context:
	var ctx := Context.new()
	ctx.events = GameEvents.new()
	ctx.run = RunState.new()
	ctx.profile = _blank()
	ctx.terrain = Bare.new()
	return ctx


# Rolls from place to place, each leg at its own speed, and gives what was told.
func _roll(ride: TrailRide, hz: int, legs: Array) -> Array:
	_told.clear()
	for k in legs.size() - 1:
		var from: Vector2 = legs[k][0]
		var way: Vector2 = legs[k + 1][0] - from
		var velocity: Vector2 = way.normalized() * float(legs[k][1])
		for tick in int(way.length() / velocity.length() * hz):
			ride.step(from + velocity * (tick + 1.0) / hz, velocity, 1.0 / hz)
	return _told.duplicate()
