extends SceneTree

# The tick and the double beat at the two places of the high parks that a beat frees, with the rows as they are,
# in runs that draw them. The ball rolls there under its own steam. The first late tick of the run is wound to be
# due on the way, and must stay away until the beat has fallen.
# The thrower's yard gets one beat in a stage, and so does the tram halt once the beat has freed the car. After that
# a late tick is never held back there.
# At the tram halt the ball may knock the car loose itself before the second blow. Then the beat has freed nothing
# and falls there again after a rest. A ball that stays gets its late tick in that rest, but not right before the beat.
# PLANT --plant-blind -> [tram_halt: the tick runs and none comes late on the way]: nobody puts the late tick off. OPEN: the Crown's yard (yard_thrower) has to turn red too and stays green
# PLANT --plant-wary -> [tram_halt: long before the next beat could fall, a late tick may come to a ball that stays]: the rest is forgotten
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const BeatRows := preload("res://src/world/beat_rows.gd")
const BeatWatch := preload("res://src/world/beat_watch.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const LateSight := preload("res://src/world/late_sight.gd")
const TramCar := preload("res://src/world/tram_car.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 90.0
const ROLL_MPS := 18.0
const FROM_M := 62.0
const LATE_IN_S := 1.6
# `ball_first`: the ball takes the car along before the beat can free it.
const PLACES := [
	{"stage": 5, "map": "park_islands", "id": "tram_halt", "ball_first": true},
	{"stage": 5, "map": "park_islands", "id": "tram_halt"},
	{"stage": 6, "map": "park_crown", "id": "yard_thrower"},
]

var t := T.new("work_tick_places_test")
var g


# The player always sees the machine, so only the beat keeps a late tick away.
class AllEyes extends LateSight:
	func step(_delta: float, _ctx, _camera: Camera3D) -> bool:
		return true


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
	g.world.tick_watch.sight = AllEyes.new()
	for place: Dictionary in PLACES:
		var ended = await _roll_to(place)
		t.check("%s: played to its end" % place["id"], ended == true)
	g.free()
	quit(t.verdict())


func _roll_to(place: Dictionary) -> bool:
	var ball_first: bool = place.get("ball_first", false)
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
	var said := {"beat": "", "freed": [], "fell_s": 0.0, "holds": 0, "gap_m": 0.0, "mps": 0.0, "ticks": 0}
	var on_fall := func(beat: Dictionary):
		said["beat"] = beat["place"]
		said["fell_s"] = beats.clock_s
		said["gap_m"] = at.distance_to(Vector2(beat["from"].x, beat["from"].z))
		said["mps"] = g.player.state.velocity.length()
	var on_freed := func(freed: String, _at: Vector3): said["freed"].append(freed)
	var on_hold := func(_turn: int): said["holds"] += 1
	var on_tick := func(_turn: int, _late: bool): said["ticks"] += 1
	g.ctx.deep_beat.falls.connect(on_fall)
	g.ctx.deep_beat.freed.connect(on_freed)
	tick.held.connect(on_hold)
	tick.struck.connect(on_tick)
	var i := 0
	while (said["beat"] == "" or g.ctx.deep_beat.falling()) and i < HZ * 8.0:
		if ball_first and said["beat"] != "":
			var car := _car()
			if not car.loose():
				g.player.reset_to(car.where())
		await physics_frame
		i += 1
		if T.plant_active("--plant-blind"):
			tick.step(1.0 / HZ, g.ctx.deep_beat.falling())
	g.world.tick_watch.set_physics_process(true)
	said["after_s"] = i / HZ
	t.eq("%s: a beat falls by itself to a ball that rolls there" % place["id"], said["beat"], place["id"])
	t.check("%s: the tick runs and none comes late on the way" % place["id"], said["holds"] == 0 and said["ticks"] >= 3, str(said))
	if place["id"] == "tram_halt":
		t.eq("tram_halt: %s" % ("the ball was first and the beat frees nothing" if ball_first else "the beat frees the car"),
			said["freed"], [] if ball_first else ["tram_halt"])
	await _stay(place["id"], at, said["fell_s"], ball_first)
	g.ctx.deep_beat.falls.disconnect(on_fall)
	g.ctx.deep_beat.freed.disconnect(on_freed)
	tick.held.disconnect(on_hold)
	tick.struck.disconnect(on_tick)
	g.player.source.hold = {}
	return true


func _car() -> TramCar:
	return g.world.contraptions[g.run.stage].cables.filter(func(cable: Dictionary): return cable["car"] != null)[0]["car"]


# `comes_again`: the beat freed nothing here, so another one falls after its rest.
func _stay(id: String, at: Vector2, fell_s: float, comes_again: bool) -> void:
	var beats = g.world.beat_watch
	g.player.source.hold = {}
	g.player.reset_to(g.world.terrain.drop_point(at.x, at.y - 10.0, 1.0))
	await physics_frame
	if T.plant_active("--plant-wary"):
		beats.owed_s.clear()
	var rows: Array = beats.rows.map(func(row: Dictionary): return row["id"])
	t.check("%s: %s" % [id, "a beat will come again" if comes_again else "no beat comes again"],
		rows.has(id) == comes_again, str(rows))
	t.check("%s: long before the next beat could fall, a late tick may come to a ball that stays" % id, not g.world.tick_watch.beat_may_come())
	beats.clock_s = fell_s + BeatWatch.REST_S - 1.0
	t.check("%s: a second before that, %s" % [id, "none may" if comes_again else "one still may"], g.world.tick_watch.beat_may_come() == comes_again)
