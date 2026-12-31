# smoke: fixed-fps=60 timeout=120s
# slow: 29 s are the start of the whole game, which alone has the park, its track and a run together
extends SceneTree

@warning_ignore_start("return_value_discarded")

# In the game itself the ball is set down at a track's start, and a finished ride is lit, kept and told.

const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const Context := preload("res://src/core/context.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Progress := preload("res://src/core/progress.gd")
const TrailRide := preload("res://src/presentation/trail_ride.gd")
const Trail := preload("res://src/core/trail.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("trail_ride_game_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	var flow: Flow = game.flow
	var ctx: Context = game.ctx
	var player: Player = game.player
	var presentation: Node = game.presentation
	var ground: Callable = Callable(ctx.terrain, "height")
	var profile: Trail.Profile = ctx.profile
	Trail.keep(profile, "park_pit", "way", 1.0, 1)
	flow.press_start()
	flow.choose_class(0)
	ctx.calm = true
	_t.eq("a new run hangs the part of the park ridden last", ctx.run.start_pick_options()[0], Trail.parts()["park_pit"])
	var written: Dictionary = ctx.run.snapshot_value("start_pick")
	var saved: Array = written["options"]
	_t.eq("and Continue would hang the same", saved[0], Trail.parts()["park_pit"])
	_t.eq("and that one is the newest no longer", profile.camp_get(Trail.NEWEST), "")
	var ride: TrailRide = presentation.find_child("TrailRide", true, false)
	if ride == null:
		_t.check("the game watches tracks at all", false)
		quit(_t.verdict())
		return
	_t.check("the game watches the tracks of its first park", ride.places().size() == 2)
	if ride.places().size() != 2:
		quit(_t.verdict())
		return
	var told: Array = []
	ctx.events.moment_seen.connect(func(moment: String, detail: Dictionary) -> void:
		if moment == "trail_ridden":
			told.append(detail["id"]))
	while not flow.in_play() or paused:
		await physics_frame
	var from: Vector2 = ride.places()[1][0]
	player.reset_to(Vector3(from.x, float(str(ground.call(from.x, from.y))) + 1.0, from.y), Vector3(0.0, 0.0, 34.0))
	await physics_frame
	await physics_frame
	_t.check("a ball at speed on its first metres rides it", ride.rides(1))
	ride.set_physics_process(false)
	_roll_way(ride, 1)
	_t.eq("a finished ride is told once", told, ["dam_slot_track"])
	var kept: Dictionary = Trail.kept(profile).get("park_dam", {})
	_t.eq("and kept with its track", kept.get("track"), "dam_slot_track")
	var progress: Progress = ctx.progress
	_t.check("it waits to be written to disk", progress.has_pending_io())
	_t.check("its line is lit and the other is not", ride.lit(1) > 10 and ride.lit(0) == 0)
	ctx.events.stage_entered.emit(1, true)
	_t.check("it still lies there afterwards, and no other", ride.lit(1) > 10 and ride.lit(0) == 0)
	_t.eq("a run that comes back to its first park does not use up the new part", profile.camp_get(Trail.NEWEST), "park_dam")
	game.queue_free()
	await process_frame
	quit(_t.verdict())


func _roll_way(ride: TrailRide, index: int) -> void:
	var way: PackedVector2Array = ride.places()[index]
	for k: int in way.size() - 1:
		ride.step(way[k + 1], (way[k + 1] - way[k]).normalized() * 34.0, way[k].distance_to(way[k + 1]) / 34.0)
