# smoke: fixed-fps=60 timeout=400s (five wins at world one's boss, each watched to the newcomer's line)
extends SceneTree
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "unsafe_cast")

# The first win over Brindle brings Tarn, and the player meets him with the ball: a plate comes down ahead of the
# ball while the gates wait, somebody knocks under it, and the ball knocks it away. The ball keeps its speed and the
# player keeps the controls. A plate left alone, a gate taken first and a picture that keeps still all lead to the same
# meeting. Then the card, then the next world. A second win brings no plate.

const Game := preload("res://src/game.gd")
const Arrival := preload("res://src/presentation/tarn_arrival.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://tarn_arrival_test/"
const RUN_UP_M := 12.0
const RUN_UP_MS := 18.0
const GATE_RUN_UP_M := 4.0
const GATE_MS := 8.0

var _t := T.new("tarn_arrival_test")
var _game: Game
# Whether the scene stood ready before the win.
var _ready := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# --only=rammed, left, gate, still or again runs that part alone.
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	for how: String in ["rammed", "left", "gate"]:
		if only in ["", how]:
			await _case(how, false)
	if only in ["", "still"]:
		await _case("rammed", true)
	if only in ["", "again"]:
		await _no_second_plate()
	quit(_t.verdict())


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await physics_frame
	return bool(done.call())


func _win(known: bool, still := false) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = DIR + "run.json"
	root.add_child(_game)
	Harness.install(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _frames(2)
	if known:
		_game.ctx.profile.earn("brindle_routed", 1)
	Harness.start_run(_game)
	await _frames(5)
	_game.flow.enter_stage(_game.ctx.stages.last_of(1), Vector3.ZERO, false)
	Harness.enter(_game, Vector3(0.0, 0.0, 16.0))
	await _frames(2)
	Harness.put_ball(_game, Harness.ground_spot(_game.boss, 0.0, 0.0, 1.0))
	await _frames(120)
	_game.boss.jump_to_phase(2)
	await _frames(2)
	_ready = _game.presentation.flourish_cues._arrival != null
	_game.camera.reduced_motion = still
	Harness.defeat(_game)
	await _frames(1)


func _arrival() -> Arrival:
	return _game.boss.arena.get_node_or_null("TarnArrival") as Arrival if is_instance_valid(_game.boss.arena) else null


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _take_gate() -> void:
	var offer: Dictionary = _game.boss.arena.get_node("BrindleCobaltGates").offers[0]
	_roll(offer["at"], offer["facing"], GATE_MS, GATE_RUN_UP_M)


func _roll(at: Vector3, toward: Vector3, speed: float, run_up := RUN_UP_M) -> void:
	var way := _flat(toward).normalized()
	var spot: Vector3 = at - way * run_up
	spot.y = float(_game.boss.arena.ground(spot)) + 1.0
	_game.player.reset_to(spot, way * speed)
	_game.player.body().global_position = spot


func _case(how: String, still: bool) -> void:
	await _win(false, still)
	var label := how + (", still picture" if still else "")
	_t.check("%s: everything for it is read during the fight, not in the winning moment" % label, _ready)
	var arrival := _arrival()
	if not _t.check("%s: a first win has somebody waiting in the wreck" % label, arrival != null):
		_game.free()
		return
	_t.check("%s: a plate lies ahead of the ball and is knocked on from below" % label,
		await _until(func() -> bool: return arrival.state == Arrival.KNOCKING, 8.0), "state %d" % arrival.state)
	var plate: Node3D = arrival.get_node("Plate")
	var spot := plate.global_position
	_t.check("%s: between the ball and the gates" % label, _flat(spot - _game.player.shown_position()).length() > 5.0
		and _game.flow.choice_open(), str(spot))
	_t.check("%s: nobody to be seen yet" % label, arrival.show_of == null)
	if still:
		var moved := 0.0
		for i in 90:
			await physics_frame
			moved = maxf(moved, plate.global_position.distance_to(spot))
		_t.check("%s: the plate lies still" % label, moved < 0.001 and arrival.state == Arrival.KNOCKING, "%.3f m" % moved)
	var kept := 1.0
	match how:
		"rammed":
			_roll(spot, Vector3(1.0, 0.0, 0.3), RUN_UP_MS)
			var before: float = RUN_UP_MS
			while arrival.state == Arrival.KNOCKING and arrival._t < Arrival.PATIENCE_S - 0.2:
				before = _flat(_game.player.state.velocity).length()
				await physics_frame
			await _frames(4)
			kept = _flat(_game.player.state.velocity).length() / maxf(before, 0.1)
			_t.check("%s: the ball meets it well before it is lifted from below" % label, arrival.state == Arrival.OUT and arrival._t < 0.5)
			_t.check("%s: and loses no speed to it" % label, kept > 0.95, "%.3f of it kept" % kept)
			_t.check("%s: while the gates still wait" % label, _game.flow.choice_open())
		"gate":
			# A gate has to arm first.
			await _frames(90)
			_take_gate()
			await _until(func() -> bool: return not _game.flow.choice_open(), 3.0)
	_t.check("%s: out comes Tarn" % label, await _until(func() -> bool: return arrival.show_of != null, Arrival.PATIENCE_S + 1.0))
	if arrival.show_of == null:
		_game.free()
		return
	_t.check("%s: in his own body" % label, arrival.show_of.who == "tarn" and arrival.show_of.find_child("Pilot*", true, false) != null)
	_t.check("%s: the controls stay with the player" % label, bool(_game.flow.hands_on()) and not bool(_game.player.frozen()) and is_equal_approx(Engine.time_scale, 1.0))
	_t.check("%s: and he is drawn on his feet near the ball" % label,
		await _until(func() -> bool: return arrival.show_of != null and arrival.show_of.run.state == arrival.show_of.FreedRun.RUN, 2.5)
		and _flat(arrival.show_of.global_position - _game.player.shown_position()).length() < 14.0)
	if how != "gate":
		_t.check("%s: a gate is then taken" % label, _game.flow.choice_open())
		_take_gate()
	var flourish: Node = _game.presentation.flourish
	_t.check("%s: his card comes after it" % label, await _until(func() -> bool: return flourish.playing and flourish.id == "tarn_sign_on", 20.0),
		"%s, choice open %s, played %s" % [_game.flow.state_name(), _game.flow.choice_open(), flourish.played])
	_t.check("%s: and the next world after that" % label, await _until(func() -> bool: return int(_game.run.world) == 2 or _game.flow.state_name() == "transit", 40.0), _game.flow.state_name())
	var profile: Resource = ClassDef.by_id("tarn")
	_t.check("%s: he can be chosen from now on" % label, bool(profile.choosable_by(_game.ctx.profile)))
	_game.free()
	await _frames(2)


func _no_second_plate() -> void:
	await _win(true)
	_t.check("again: a later win brings no plate", _game.flow.state_name() == "victory" and _arrival() == null and not _ready)
	_game.free()
