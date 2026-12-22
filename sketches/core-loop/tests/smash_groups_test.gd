extends SceneTree

# The groups of things to smash on the Islands' middle deck: eight warp frames take nothing off a fast ball, and once
# they are gone the net loom stands still and the floor in front of it opens for good. The net throws you back out of
# the hole, spilt dye is slick, and a retry finds everything whole. At 60, 90 and 120 Hz.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const SmashGroups := preload("res://src/world/smash_groups.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const RATES := [60, 90, 120]
const FRAMES := "loom_frames"
const DYE := "loom_dye"
const SLOT := "loom_slot"
const NEST := "loom_nets"

var _t := T.new("smash_groups_test")
var _g
var _hz := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
	if _hz == 0:
		_compare.call_deferred()
	else:
		_play.call_deferred()


func _compare() -> void:
	var known := SmashGroups.PIECES.keys()
	_t.check("the row rules and the groups know the same pieces", known == ParkSchema.SMASH_PIECES, str(known))
	var base := OS.get_user_data_dir().path_join("smash-groups-%d" % OS.get_process_id())
	var jobs := RATES.map(func(hz: int) -> Dictionary:
		return {"script": "res://tests/smash_groups_test.gd", "home": base.path_join(str(hz)), "args": ["--hz=%d" % hz]})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 240.0):
		for line in String(result["log"]).split("\n"):
			if "-> FAIL" in line or "SCRIPT ERROR" in line or line.begins_with("SMASH "):
				print("%d Hz %s" % [RATES[i], line])
		_t.check("%d Hz child" % RATES[i], result["code"] == 0 and not result["timed_out"])
		i += 1
	ChildRuns.remove_tree(base)
	quit(_t.verdict())


func _play() -> void:
	seed(1)
	Engine.physics_ticks_per_second = _hz
	StageLocks.active = false
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	await _enter(false)
	var groups = _g.world.smash_groups
	_t.check("all eight frames stand", groups.left_in(FRAMES) == 8)
	_t.check("nothing was refused its place", _g.ctx.destructibles.refusals().is_empty(), str(_g.ctx.destructibles.refusals()))
	_lies_flush()

	var over := await _roll(Vector2(6, 52), Vector2(1, 0), 40.0, 64.0)
	var solid := await _roll(Vector2(9, 24), Vector2(1, 0), 40.0, 64.0)
	_t.check("the lid carries a ball across without a step", over["reached"] and over["kept"] > solid["kept"] - 0.01 and over["high"] < 0.12, "%s against %s" % [over, solid])

	var beside := await _roll(Vector2(66, -74), Vector2(0, 1), 50.0, 100.0)
	var through := await _roll(Vector2(0, -74), Vector2(0, 1), 50.0, 100.0)
	print("SMASH beside the frames ", beside, " through them ", through)
	_t.check("a fast ball goes through all eight", groups.left_in(FRAMES) == 0, "%d left" % groups.left_in(FRAMES))
	_t.check("and keeps its speed", through["reached"] and through["kept"] > beside["kept"] - 0.03, "%s against %s" % [through, beside])
	_t.check("the net loom stands still", not _g.world.director.home_live(NEST))
	_t.check("the floor in front of it is open", groups.is_open(SLOT))

	var back := await _drop(Vector2(38, 52))
	print("SMASH out of the hole ", back)
	_t.check("the net throws a ball back out of the hole onto the deck", back["out"] and back["seconds"] < 12.0, str(back))

	var dry := await _roll(Vector2(-40, 36), Vector2(0, 1), 18.0, 36.0)
	var wet := await _roll(Vector2(-7, 25), Vector2(0, 1), 18.0, 45.0)
	print("SMASH dry ", dry, " wet ", wet)
	_t.check("a vat gives way", groups.left_in(DYE) < 5)
	_t.check("the dye is slick", wet["speed"] > dry["speed"] + 3.0, "%.1f against %.1f m/s" % [wet["speed"], dry["speed"]])

	await _enter(true)
	groups = _g.world.smash_groups
	_t.check("a retry finds everything whole", groups.left_in(FRAMES) == 8 and groups.left_in(DYE) == 5 and not groups.is_open(SLOT))
	_t.check("and dry", _g.world.contraptions[STAGE].glazes.all(func(g: Dictionary) -> bool: return not g.has("spilt")))
	for i in 3:
		await _roll(Vector2(38, 30), Vector2(0, 1), 36.0, 44.0)
	_t.check("ramming the loom itself breaks it", _g.ctx.destructibles.state_of("camp_" + NEST) == "shattered")
	_t.check("and opens the floor too", groups.is_open(SLOT))
	quit(_t.verdict())


func _enter(retry: bool) -> void:
	_g.flow.enter_stage(STAGE, Vector3.ZERO, retry)
	for i in 240:
		await physics_frame
	_g.run.set_max_hp(99999.0)


# Out where the lid ends it lies under the deck, and two metres out from the hole it is level with it.
func _lies_flush() -> void:
	for row: Dictionary in _g.ctx.terrain.map().park["park_rows"]:
		if row["id"] != SLOT:
			continue
		var f := ParkStamps.frame(row)
		var faces := SmashGroups.lid_faces(f, Callable(_g.ctx.terrain, "height"))
		var under := -INF
		var level := 0.0
		for p in faces:
			var out: float = maxf(absf(p.x - f["at"].x) - f["width"] * 0.5, absf(p.z - f["at"].y) - f["length"] * 0.5)
			var gap: float = p.y - _g.ctx.terrain.height(p.x, p.z)
			if out > 6.0:
				under = maxf(under, gap)
			elif out > 1.99:
				level = maxf(level, absf(gap))
		_t.check("the lid ends under the deck", under < -0.03, "%.2f m" % under)
		_t.check("and is level with it at the edge", level < 0.1, "%.2f m" % level)


func _roll(from: Vector2, way2: Vector2, v: float, metres: float) -> Dictionary:
	var way := Vector3(way2.x, 0.0, way2.y)
	_g.world.ride = null
	_g.player.source.hold = {}
	_g.player.reset_to(Vector3(from.x, _g.ctx.terrain.height(from.x, from.y) + 1.05, from.y), way * v)
	_g.camera.snap(way)
	var clock := 0.0
	var high := 0.0
	var start: float = _g.player.ball_position().y
	while clock < metres / v * 1.8:
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		var velocity: Vector3 = _g.player.state.velocity
		high = maxf(high, ball.y - start)
		if (Vector2(ball.x, ball.z) - from).dot(way2) >= metres:
			var speed := Vector2(velocity.x, velocity.z).dot(way2)
			return {"reached": true, "kept": speed / v, "speed": speed, "high": high}
	return {"reached": false, "kept": 0.0, "speed": 0.0, "high": high}


func _drop(at: Vector2) -> Dictionary:
	var deck: float = _g.ctx.terrain.height(at.x - 20.0, at.y)
	_g.player.reset_to(Vector3(at.x, deck + 1.0, at.y), Vector3.ZERO)
	_g.camera.snap(Vector3(-1, 0, 0))
	var clock := 0.0
	var low := deck
	while clock < 14.0:
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		low = minf(low, ball.y)
		if low < deck - 30.0 and _g.player.state.grounded and ball.y > deck - 4.0:
			return {"out": true, "seconds": clock, "low": low}
	return {"out": false, "seconds": clock, "low": low, "at": _g.player.ball_position()}
