extends SceneTree
# smoke: fixed-fps=30 timeout=120s

# Kest's blink carries the ball 8 m in one tick, further than the things of a park believe a ball can roll. It still went all
# the way: a blink into a lit shot of the table makes it, and so does one across its edge that starts and ends outside, one through the hoop of a cable rides it, one through an open cache
# takes its part and one through a hook touches it, each exactly once, as a fast roll does. A blink beside them counts for
# nothing, and neither does a ball that something else puts down behind them, also in the tick of a blink or right after it.
# The real pilot presses the real key at the real things of the first park. Only the cache is a copy on the dam's level rim, open at
# both ends. In the other parks: blink_counts_parks_test.

const Activities := preload("res://src/world/activities.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const BlinkCross := preload("res://tests/support/blink_cross.gd")
const Continued := preload("res://tests/support/continued_run.gd")
const CableHoop := preload("res://src/world/cable_hoop.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const World := preload("res://src/world/world.gd")

const SHOT := "lane_west"
const CABLE := "ledge_cable"
const CACHE := "rim_cache"
# A name of its own keeps the blocks that dress the rim away from the lane.
const OWN := "blink_counts_test"
const HIGH_M := 1.3
# A way across the mouth of a shot so far from its middle is 6 m long, less than a blink.
const EDGE_M := 5.2
const AWAY := Vector3(0.0, 30.0, 60.0)
# Beside the part itself, which is taken from all round.
const LANE_ASIDE_M := 2.5
const STILL := 0.03

var _t := T.new("blink_counts_test")
var _c: Continued
var _game: Game
var _world: World
var _cross: BlinkCross
var _count := 0
var _cache: Activities.Site


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "blink_counts_test")
	# No fight in the Warden's yard, where the hooks would go up.
	var _first := _c.booted.connect(func(game: Game) -> void: game.ctx.calm = true)
	await _c.start(1, BlinkCross.KEST)
	_game = _c.game
	_world = _game.world
	_cross = BlinkCross.new(self, _t, _game.player, _game.camera, _game.events)
	await _shot()
	await _cable()
	await _hook()
	await _through_cache()
	_cache = null
	_cross = null
	_world = null
	_game = null
	_c.close()
	for i in 3:
		await process_frame
	quit(_t.verdict())


func _place(name: String, at: Vector3, way: Vector3) -> BlinkCross.Place:
	var out := BlinkCross.Place.new()
	out.name = name
	out.at = at
	out.way = way.slide(Vector3.UP).normalized()
	out.away = at + AWAY
	out.count = func() -> int: return _count
	return out


func _ground(at: Vector3) -> Vector3:
	var terrain: Terrain = _world.terrain
	return Vector3(at.x, terrain.height(at.x, at.z) + HIGH_M, at.z)


# The ball blinks from outside into the mouth and is still in it after.
func _shot() -> void:
	var tables := _world.find_children("ParkTable*", "", true, false)
	if not _t.check("the park has its table", tables.size() == 1):
		return
	var table: ParkTable = tables[0]
	var at := Vector3.INF
	for shot in table.shots():
		if shot.id == SHOT:
			at = shot.at
	var events: GameEvents = _game.events
	var _heard := events.table_shot.connect(func(id: String, _at: Vector3, _mult: int) -> void: _count += int(id == SHOT))
	var place := _place("a lit shot", _ground(at) + Vector3.LEFT * ParkTable.REACH_M, Vector3.RIGHT)
	place.before_m = 3.5
	place.beside_m = ParkTable.REACH_M * 2.0
	place.ready = func() -> void: var _pay := table.rules.end()
	for hz: int in [60, 120]:
		place.roll_m = ParkTable.PLACED_MPS / hz
		await _cross.all_ways(place, hz)
	var edge := _place("the edge of a lit shot", _ground(at) + Vector3.BACK * EDGE_M, Vector3.RIGHT)
	edge.roll_m = ParkTable.PLACED_MPS / 90.0
	edge.beside_m = ParkTable.REACH_M
	edge.ready = place.ready
	await _cross.all_ways(edge, 90)


func _cable() -> void:
	var row := {}
	var terrain: Terrain = _world.terrain
	for one: Dictionary in terrain.map().get("contraptions"):
		if one.get("id", "") == CABLE:
			row = one
	var from: Vector3 = row["from"]
	var to: Vector3 = row["to"]
	var radius: float = row["radius"]
	var events: GameEvents = _game.events
	var _heard := events.world_fact.connect(func(kind: String, _at: Vector3) -> void: _count += int(kind == "ride_grapple_line"))
	var place := _place("the hoop of a cable", from, to - from)
	place.roll_m = CableHoop.MOVED_M
	place.beside_m = radius + 3.0
	place.ready = func() -> void: _world.ride = null
	await _cross.all_ways(place, 90)
	_world.ride = null


func _hook() -> void:
	var rack: HookRacks.Rack = await _c.selling()
	if not _t.check("a rack has its pieces down", rack != null):
		return
	var hook: HookRacks.Hook = rack.hooks.back()
	var events: GameEvents = _game.events
	var _heard := events.world_fact.connect(func(kind: String, _at: Vector3) -> void: _count += int(kind == HookRacks.HELD))
	var place := _place("a hook", _ground(hook.at()), -rack.global_basis.z)
	place.roll_m = HookRacks.SWEEP_MAX_M
	place.beside_m = 12.0
	# A hook that was hit swings out of the way for a while.
	place.ready = func() -> void:
		for i in 8 * Engine.physics_ticks_per_second:
			await physics_frame
			if hook.open and hook.hoist <= 0.0 and hook.tilt.length() < STILL and hook.spin.length() < STILL:
				break
	await _cross.all_ways(place, 90)


func _through_cache() -> void:
	var events: GameEvents = _game.events
	var _heard := events.part_gained.connect(func(_id: String, source: String) -> void: _count += int(source == "activity_cache"))
	await _pack_cache()
	if not _t.check("the cache stands open at both ends", _cache != null and _cache.done and _cache.pickup != null):
		return
	var lane := _cache.global_transform
	var place := _place("an open cache", _ground(lane * Vector3(LANE_ASIDE_M, 0.0, -Activities.PEDESTAL_BACK)), -lane.basis.z)
	place.roll_m = Activities.WALL_DEPTH * 0.5
	place.beside_m = Activities.WALL_HALF_W * 2.0
	place.ready = func() -> void:
		if _cache.pickup == null:
			await _pack_cache()
	await _cross.all_ways(place, 90)


# The cache anew with its part, and a slam that opens it.
func _pack_cache() -> void:
	var activities: Activities = _world.activities
	var terrain: Terrain = _world.terrain
	var map := terrain.map()
	var spec := {}
	for one: Dictionary in map.get("activity_sites"):
		if one.get("row", "") in [CACHE, OWN]:
			spec = one.duplicate(true)
	spec["row"] = OWN
	spec["through"] = true
	var given: ParkGiven = _game.ctx.given
	given.begin()
	map.set("activity_sites", [spec])
	activities.rebuild_stage_sites()
	activities.finish_build()
	_cache = null
	for one: Activities.Site in activities.sites:
		if one.row_id == OWN:
			_cache = one
	if _cache == null:
		return
	var ball: PlayerBall = _game.player
	ball.reset_to(_cache.to_global(Vector3(0.0, 2.0, 30.0)))
	await _cross.ticks(2)
	var events: GameEvents = _game.events
	events.slammed.emit(_cache.to_global(Vector3(0.0, 0.0, 3.0)), 2.0, 1.0)
	await _cross.ticks(2)
