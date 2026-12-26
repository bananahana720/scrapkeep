# smoke: solo fixed-fps=90 timeout=600s
extends SceneTree

# On the way to a Warden the goal's lantern, or its arrow, is on the screen whichever way the camera looks. In every park:
# (a) with no rogue out, with it near, with it far off, and once it has gone;
# (b) at the start, right before a stop on the way, and in the first park where players lost it.
# --stage=N plays one park only, --hz=N one rate.
# PLANT --plant-rogue-fights -> [park_dam 90 Hz, at the start, rogue near: the goal is shown on every side]
# PLANT --plant-stops-fade -> [park_flume 90 Hz, before a stop, no rogue: the goal is shown on every side]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := 6
const HEALTH := 1.0e6
const RUN_SEED := 1
const BUILT_S := 30.0
const FOE_S := 5.0
const TURNS := 8
# As long as the lamp may take to come back once the lantern on its mast has left the picture.
const LOOK_S := 0.35
const NEAR := Vector3(25.0, 3.0, 0.0)
const FAR := Vector3(0.0, 60.0, -400.0)
# Far enough that the stop is not reached yet, near enough that a lamp over the machine itself would fade.
const BEFORE_STOP_M := 34.0
const STRONG := 0.5
# The channel, the hillside behind the start and the way down from it.
const LOST := {1: [Vector3(125, 100, 60), Vector3(140, 137, -334), Vector3(145, 161, -470), Vector3(119, 119, -142)]}

var _t := T.new("lantern_beside_rogue_test")
var _game
var _here := Vector3.ZERO


func _initialize() -> void:
	_bend("--plant-rogue-fights", "is_instance_valid(foe) and not _is_rogue(foe))", "is_instance_valid(foe))")
	_bend("--plant-stops-fade", " or lit.stop else", " else")
	_run.call_deferred()


func _bend(plant: String, from: String, to: String) -> void:
	if not T.plant_active(plant):
		return
	var marks: GDScript = load("res://src/ui/edge_markers.gd")
	var bent := marks.source_code.replace(from, to)
	assert(bent != marks.source_code)
	marks.source_code = bent
	marks.reload()


func _asked(name: String, all: Array) -> Array:
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--%s=" % name):
			return [int(arg.get_slice("=", 1))]
	return all


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.run_seed_override = RUN_SEED
	_game.run.run_seed = RUN_SEED
	var usual := Engine.physics_ticks_per_second
	for hz in _asked("hz", [90]):
		Engine.physics_ticks_per_second = hz
		for stage in _asked("stage", range(1, PARKS + 1)):
			await _park(stage, "%d Hz" % hz)
	Engine.physics_ticks_per_second = usual
	_game.free()
	quit(_t.verdict())


func _until(done: Callable, s: float) -> bool:
	for i in ceili(s * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await physics_frame
	return done.call()


func _park(stage: int, rate: String) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	_game.run.set_max_hp(HEALTH)
	_game.run.hp = HEALTH
	await _until(func() -> bool: return _game.ctx.terrain.rows_ready(stage) and _game.world.activities.is_built() and _game.flow.in_play(), BUILT_S)
	ClearScreen.now(_game)
	_game.world.rogue_plan = {}
	var tag := "%s %s, " % [String(_game.ctx.terrain.map().park.map), rate]
	if not _t.check(tag + "(premise) the way to a Warden has begun", _game.flow.sealed and is_instance_valid(_game.flow.warden)):
		return
	_here = _game.player.shown_position()
	await _all_round(tag + "at the start, ")
	for spot in LOST.get(stage, []):
		_here = spot
		await _all_round(tag + "at %s, " % spot)
	var stop: Vector3 = _game.flow.goal_stop()
	if stop.is_finite():
		var back := (_here - stop).slide(Vector3.UP).normalized() * BEFORE_STOP_M
		_here = _game.ctx.terrain.drop_point(stop.x + back.x, stop.z + back.z, Tuning.RADIUS + 0.05)
		await _all_round(tag + "before a stop, ")


func _all_round(tag: String) -> void:
	await _looks(tag + "no rogue: ", null, Vector3.ZERO)
	# It stands where it is held and touches nothing: this is about signs, and the ball stays whole.
	var rogue: CollisionObject3D = _game.ctx.spawner.spawn_enemy("rogue_skip", _here + NEAR)
	rogue.collision_layer = 0
	rogue.set_physics_process(false)
	_game.world.rogue = rogue
	_t.check(tag + "(premise) the rogue is out", await _until(func() -> bool: return _hold(rogue, NEAR) and _game.hud.edge_markers.foe == rogue, FOE_S))
	await _looks(tag + "rogue near: ", rogue, NEAR)
	await _looks(tag + "rogue far: ", rogue, FAR)
	_game.world.rogue = null
	rogue.queue_free()
	await _looks(tag + "rogue gone: ", null, Vector3.ZERO)


func _hold(rogue, off: Vector3) -> bool:
	_game.player.reset_to(_here, Vector3.ZERO)
	if rogue != null:
		rogue.global_position = _here + off
	return true


func _looks(name: String, rogue, off: Vector3) -> void:
	var without: Array[String] = []
	for turn in TURNS:
		_game.camera.snap(Vector3.BACK.rotated(Vector3.UP, TAU * turn / TURNS))
		for i in ceili(LOOK_S * Engine.physics_ticks_per_second):
			_hold(rogue, off)
			await physics_frame
		if not _goal_shown():
			without.append("%d: %s" % [turn, _game.hud.edge_markers.shown()])
	_t.check(name + "the goal is shown on every side", without.is_empty() and _game.flow.state_name() == "stage", "%d of %d without; %s" % [without.size(), TURNS, "; ".join(without.slice(0, 2))])


# The lamp in the picture, the lantern with its arrow at the edge, or the lantern itself on its mast.
func _goal_shown() -> bool:
	var marks = _game.hud.edge_markers
	if not marks.is_visible_in_tree():
		return false
	if marks.shown().any(func(mark): return mark.get("strength", 0.0) > STRONG or (mark.has("dir") and not mark.has("head") and not mark.has("job_step"))):
		return true
	return _game.world.goal_mast.seen(root.get_camera_3d(), 0.0)
