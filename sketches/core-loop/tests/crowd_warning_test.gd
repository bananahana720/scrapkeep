extends SceneTree
# smoke: timeout=300s fixed-fps=15
# slow: seven kinds of machine warn twice each, alone and in a crowd, in one game at 60 and 120 Hz
# In a crowd only the machines nearest to the ball take every step; the others think once in many. Each machine behind the
# first eight still warns for as long as one that stands there alone, from the first sign to the blow. So does a mortar
# crew that was bowled over in its pause and lay on the ground past the time it would have drawn.
# The mortar crew's warning was up to 0.37 s short there: its clock had run on before its first sign.
# PLANT --plant=late -> [60 Hz: behind 8 others lobber warns in full]: the first sign comes a quarter of a second late
# guards: src/combat/lobber.gd _step_attack

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Lobber := preload("res://src/combat/lobber.gd")

const AHEAD := 8
# Behind so many it stands in the middle rank, and no wish of its own gets it every step.
const HORDE := 27
# How far off each waits for its turn. All of them stand still or walk up, and warn on the way.
const KINDS := {"lobber": 30.0, "chaser": 12.0, "hooker": 16.0, "plated_brute": 12.0, "ramp_flipper": 10.0, "mag_trapper": 14.0, "anchor_crew": 16.0}
const WARNINGS := 2
const LIES_S := 3.0
const WAIT_S := 14.0
const RATES := {60: KINDS, 120: {"lobber": 30.0}}

var _t := T.new("crowd_warning_test")
var _game: Game
var _ball := Vector3.ZERO
var _whole_steps := 0
var _steps := 0


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


@warning_ignore_start("integer_division", "unsafe_method_access", "unsafe_property_access")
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
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	_game.world.director.paused = true
	for i in 30:
		await physics_frame
	_ball = _game.player.ball_position()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for kind: String in RATES[hz]:
			var alone: Array[float] = await _warned(kind, 0)
			var full: float = 0.0 if alone.is_empty() else alone.min()
			if kind == "lobber":
				full = Lobber.TELEGRAPH
			for ahead: int in [AHEAD, HORDE] if kind == "lobber" else [AHEAD]:
				var behind: Array[float] = await _warned(kind, ahead)
				var _ok := _t.check("%d Hz: behind %d others %s warns in full" % [hz, ahead, kind],
					not alone.is_empty() and not behind.is_empty() and behind.min() >= full - 2.5 / hz, "%s s, alone %.2f s, in full for %d of %d steps" % [behind, full, _whole_steps, _steps])
		var bowled: Array[float] = await _warned("lobber", 0, LIES_S)
		var _up := _t.check("%d Hz: a mortar crew that gets up again warns in full" % hz,
			not bowled.is_empty() and bowled.min() >= Lobber.TELEGRAPH - 2.5 / hz, "%s s" % [bowled])
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _ahead(metres: float) -> Vector3:
	var at: Vector3 = _ball + _game.ctx.heading() * metres
	return _game.ctx.terrain.drop_point(at.x, at.z, 2.1)


# Seconds from the first sign of each blow to the blow.
func _warned(kind: String, ahead: int, lies_s := 0.0) -> Array[float]:
	# Without its Warden the park would be over.
	for enemy: Enemy in get_nodes_in_group("enemy"):
		if enemy.kind != "warden":
			enemy.free()
	var others: Array[Enemy] = []
	for i in ahead:
		var other: Enemy = _game.combat.spawn_enemy("chaser", _ball + Vector3.UP * 9.0)
		other.process_mode = Node.PROCESS_MODE_DISABLED
		others.append(other)
	var unit: Enemy = _game.combat.spawn_enemy(kind, _ahead(float(KINDS[kind])))
	unit.hp = 1000000.0
	var took: Array[float] = []
	_whole_steps = 0
	_steps = 0
	var from := [-1]
	var _heard := unit.attack_phase.connect(func(facts: Dictionary) -> void:
		if facts.phase == "windup":
			from[0] = Engine.get_physics_frames()
			if ahead > 0 and T.plant_active("--plant=late"):
				from[0] += Engine.physics_ticks_per_second / 4
		elif facts.phase == "strike" and from[0] >= 0:
			took.append(snappedf(float(Engine.get_physics_frames() - int(from[0])) / Engine.physics_ticks_per_second, 0.001))
			from[0] = -1)
	for i in int(WAIT_S * Engine.physics_ticks_per_second):
		for k in others.size():
			others[k].global_position = _ball + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / ahead) * (2.0 + k % 3) + Vector3.UP * 7.0
		# The ball keeps its speed on the spot: for one that stands still the machines wait their turn.
		_game.player.reset_to(_ball, Vector3(0.0, 0.0, 14.0))
		if lies_s > 0.0 and i == Engine.physics_ticks_per_second:
			unit.knockdown(lies_s)
		await physics_frame
		if is_instance_valid(unit):
			_steps += 1
			_whole_steps += int(unit.lod_tier == Enemy.LodTier.NEAR)
		if took.size() >= WARNINGS or not is_instance_valid(unit):
			break
	return took
