extends SceneTree

# The tick and the double beat at the two places of the high parks that a beat frees, with the rows as they are,
# in runs that draw them. The ball rolls there under its own steam. The first late tick of the run is wound to be
# due on the way, and must stay away until the beat has fallen.
# Plant, must turn this red: --plant-blind (nobody puts the late tick off).
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const BeatRows := preload("res://src/world/beat_rows.gd")
const BeatWatch := preload("res://src/world/beat_watch.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 90.0
const ROLL_MPS := 18.0
const FROM_M := 62.0
const LATE_IN_S := 1.6
const PLACES := [
	{"stage": 5, "map": "park_islands", "id": "tram_halt"},
	{"stage": 6, "map": "park_crown", "id": "yard_thrower"},
]

var t := T.new("work_tick_places_test")
var g


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = int(HZ)
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	for place: Dictionary in PLACES:
		await _roll_to(place)
	g.free()
	quit(t.verdict())


func _roll_to(place: Dictionary) -> void:
	var run_seed := 1
	while not BeatWatch.roll(place["map"], run_seed, place["stage"]).any(func(row): return row["id"] == place["id"]):
		run_seed += 1
	g.run.run_seed = run_seed
	g.flow.enter_stage(place["stage"], Vector3.ZERO, false)
	await physics_frame
	var beats = g.world.beat_watch
	var tick: WorkTick = g.ctx.work_tick
	var frames := 0
	while (beats.clock_s < 5.0 or g.ctx.deep_beat.falling() or g.ctx.deep_beat.is_loose()) and frames < HZ * 20.0:
		await physics_frame
		frames += 1
	var at: Vector2 = BeatRows.of(place["map"]).filter(func(row): return row["id"] == place["id"])[0]["at"]
	var twin := WorkTick.new()
	twin.start(run_seed, place["stage"])
	var late_s := 0.0
	while not twin.holding():
		twin.step(1.0 / HZ)
		late_s += 1.0 / HZ
	tick.start(run_seed, place["stage"])
	tick.step(late_s - LATE_IN_S)
	g.player.source.hold = {"move": Vector2(0, 1)}
	g.player.reset_to(g.world.terrain.drop_point(at.x, at.y - FROM_M, 1.0), Vector3(0.0, 0.0, ROLL_MPS))
	g.camera.snap(Vector3.BACK)
	if T.plant_active("--plant-blind"):
		g.world.tick_watch.set_physics_process(false)
	var said := {"beat": "", "holds": 0, "gap_m": 0.0, "mps": 0.0, "ticks": 0}
	var on_fall := func(beat: Dictionary):
		said["beat"] = beat["place"]
		said["gap_m"] = at.distance_to(Vector2(beat["from"].x, beat["from"].z))
		said["mps"] = g.player.state.velocity.length()
	var on_hold := func(_turn: int): said["holds"] += 1
	var on_tick := func(_turn: int, _late: bool): said["ticks"] += 1
	g.ctx.deep_beat.falls.connect(on_fall)
	tick.held.connect(on_hold)
	tick.struck.connect(on_tick)
	var i := 0
	while (said["beat"] == "" or g.ctx.deep_beat.falling()) and i < HZ * 8.0:
		await physics_frame
		i += 1
		if T.plant_active("--plant-blind"):
			tick.step(1.0 / HZ, g.ctx.deep_beat.falling())
	g.world.tick_watch.set_physics_process(true)
	said["after_s"] = i / HZ
	t.eq("%s: a beat falls by itself to a ball that rolls there" % place["id"], said["beat"], place["id"])
	t.check("%s: the tick runs and none comes late on the way" % place["id"], said["holds"] == 0 and said["ticks"] >= 3, str(said))
	g.ctx.deep_beat.falls.disconnect(on_fall)
	tick.held.disconnect(on_hold)
	tick.struck.disconnect(on_tick)
	g.player.source.hold = {}
