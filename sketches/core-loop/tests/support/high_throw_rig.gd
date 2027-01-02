extends SceneTree

# A game in which the arches at the end of a park throw the ball, for high_throw_test.gd and high_throw_end_test.gd.
# Runs at 60 Hz. Another rate: --rate=90, with --fixed-fps to match. Some parts alone: --only=slam --only=land

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# The ticks around the launch and the cut.
const SLACK_S := 0.06
const SLACK_MPS := 0.5
const PACE := 24.0
const UP := 8.4

var _t: T
var _game: Game
var _hz := 60
# How fast the arches threw the ball along the ground.
var _thrown := 0.0


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _suite() -> String:
	return ""


func _parts() -> Dictionary:
	return {}


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
func _run() -> void:
	_t = T.new(_suite())
	if _t.refused:
		return
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			_hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--only="):
			only.append(arg.trim_prefix("--only="))
	Engine.physics_ticks_per_second = _hz
	var dir := "user://%s/" % _suite()
	DirAccess.make_dir_recursive_absolute(dir)
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + file)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = dir + "run.json"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.events.launched.connect(func(velocity: Vector3) -> void: _thrown = _flat(velocity))
	var parts := _parts()
	for part: String in parts:
		if only.is_empty() or part in only:
			await parts[part].call()
	_game.free()
	quit(_t.verdict())


# A won park with the ball in the middle arch, which takes it.
func _throw(stage: int, pace := PACE) -> bool:
	_game.player.source.hold = {}
	if _game.run.stage != stage or _game.flow.state != _game.flow.STAGE:
		# The boss's hall a case before this one ended in is left behind.
		_game.flow.in_arena = false
		_game.flow.boss_active = false
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _ticks(3)
	_game.flow.unseal()
	for i in 10 * _hz:
		if not _game.build.gates.offers.is_empty():
			var near := _arch()
			_game.player.reset_to(near.at - near.facing * 25.0, Vector3.ZERO)
			if _game.build.gates.armed(0):
				break
		await physics_frame
	var arch := _arch()
	_game.camera.snap(arch.facing)
	_game.player.reset_to(_game.ctx.terrain.drop_point(arch.at.x, arch.at.z, _game.player.Tuning.RADIUS + 0.05), arch.facing * pace)
	await physics_frame
	_game.build.gates.take(_game.build.gates.offers.size() >> 1)
	return _t.check("park %d: the arches take the ball, and no second one waits for it" % stage,
		_game.flow.state == _game.flow.LAUNCH and _game.flow.leaving() and _game.build.gates.offers.is_empty(), _game.flow.state_name())


func _arch() -> Dictionary:
	var offers: Array = _game.build.gates.offers
	return offers[offers.size() >> 1]


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _gone(stage: int) -> bool:
	return _game.run.stage != stage or _game.flow.state != _game.flow.LAUNCH


# Steps until the park is left, and what was seen in them: the seconds, whether the ball was on the way in every one, when the
# pilot spoke, the lowest and the slowest it was.
# What is held down is let go after `keeps` seconds.
func _until_out(stage: int, keeps := INF) -> Dictionary:
	var flats := PackedFloat32Array([_flat(_game.player.state.velocity)])
	var out := {"s": 0.0, "always": true, "scale": true, "told": INF, "low": INF, "brakes": 0.0, "inside": true, "landed": false}
	while not _gone(stage) and flats.size() < 8 * _hz:
		var at: Vector3 = _game.player.ball_position()
		out.always = out.always and _game.flow.on_the_way()
		out.scale = out.scale and Engine.time_scale == 1.0
		out.inside = out.inside and _game.ctx.terrain.contains(at)
		# It may still touch the ground it is thrown from.
		out.landed = out.landed or flats.size() > 3 and _game.player.state.grounded
		out.low = minf(out.low, at.y)
		if _pilot_speaks():
			out.told = minf(out.told, float(flats.size()) / _hz)
		if float(flats.size()) / _hz > keeps:
			_game.player.source.hold = {}
		await physics_frame
		if not _gone(stage):
			flats.append(_flat(_game.player.state.velocity))
			out.brakes = maxf(out.brakes, (flats[-2] - flats[-1]) * _hz)
	out.slowest = Array(flats).min()
	out.s = float(flats.size()) / _hz
	return out


func _pilot_speaks() -> bool:
	var bubble: Object = _game.get_node("Workshop").bubble
	return bubble.visible and bubble.mood == "call"


func _saved() -> Vector3:
	var v: Array = _game.flow.store.load().get("entry_velocity", [0.0, 0.0, 0.0])
	return Vector3(v[0], v[1], v[2])


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# The next place is entered as fast along the ground as the arches threw the ball, or faster where it `landed` on a slope. A park may ask for more than the ball has; a boss's place has
# an entrance of its own, so there the run that was saved for it is read.
func _enters_well(label: String, stage: int, landed := false) -> void:
	var flat := _thrown
	var saved := _saved()
	if _game.flow.state != _game.flow.BOSS:
		flat = _flat(_game.flow.arrival_velocity(stage + 1, Vector3(flat, 0.0, 0.0)))
		var entered: Vector3 = _game.run.snapshot_value("entry_velocity")
		_t.check(label + ": the next park is entered as it is saved", entered.is_equal_approx(saved), "%.2v, saved %.2v" % [entered, saved])
	_t.check(label + ": the ball is as fast along the ground as it was thrown, and rises as after a short launch",
		_flat(saved) > flat - SLACK_MPS and (landed or _flat(saved) < flat + SLACK_MPS) and is_equal_approx(saved.y, UP), "%.2v, thrown at %.2f m/s" % [saved, flat])


func _nothing_left(label: String) -> void:
	_t.check(label + ": nothing is left of the throw", not _game.flow.on_the_way() and not _game.flow.leaving() and not _game.world.launch.flying(),
		_game.flow.state_name())
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
