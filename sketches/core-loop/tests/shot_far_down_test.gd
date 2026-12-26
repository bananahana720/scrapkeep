# smoke: fixed-fps=90
extends SceneTree

# A shot pushes a machine and jolts it. Far down the crowd (behind the eight that matter most) it keeps its cheap step
# all the same, and it is pushed as far and jolted as clearly as one close by. Close by it still gets every step whole.
# PLANT --plant-awake -> [60 Hz: far down the crowd a shot leaves it its cheap step]: a pushed machine takes every step whole
# PLANT --plant-rare-look -> [60 Hz: far down the crowd the jolt shows]: its picture moves only when it thinks
# PLANT --plant-rare-walk -> [60 Hz: both are pushed as far]: it walks only in every tenth step

const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")

const RATES := [60, 90, 120]
const CLOSE := 5
const FAR := 12
const SHOTS := ["arc", "runner", "turret"]
const WATCH_S := 0.8
# A jolt is looked at in every third step, so its very top may fall between two looks.
const SHOWN := 0.6
# So much of its push a close one takes whole: it is asked whether it needs that in every fifth step only.
const WHOLE_SHARE := 0.5
const SAME_M := 0.02


class Runner:
	extends Enemy
	var rare_look := false
	var thoughts := 0

	func start(player, stand: Node3D) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		add_child(shape)
		_setup_common(player, null, stand, func(): return true)

	func _physics_process(delta: float) -> void:
		var dt := should_step_lod(delta)
		if dt > 0.0:
			thoughts += 1
			_move(dt, Vector3.ZERO)

	func _update_reaction(delta: float) -> void:
		if not rare_look or delta > 0.07:
			super(delta)


var _t := T.new("shot_far_down_test")
var _words := OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stand := Node3D.new()
	root.add_child(stand)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	stand.add_child(floor_body)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for shot: String in SHOTS:
			await _both(stand, hz, shot)
	stand.free()
	quit(_t.verdict())


# The same shot at the same place on one that is close to the top of the crowd and on one far down.
func _both(stand: Node3D, hz: int, shot: String) -> void:
	var close := await _shoot(stand, hz, shot, CLOSE)
	var far := await _shoot(stand, hz, shot, FAR)
	var what := "%s, close %s, far down %s" % [shot, close, far]
	_t.check("%d Hz: close by a pushed machine gets every step whole" % hz, close.whole >= int(close.steps * WHOLE_SHARE), what)
	_t.check("%d Hz: far down the crowd a shot leaves it its cheap step" % hz, far.whole == 0 and far.thoughts < close.thoughts, what)
	_t.check("%d Hz: both are pushed as far" % hz, close.pushed > 0.2 and absf(close.pushed - far.pushed) < SAME_M, what)
	_t.check("%d Hz: close by the jolt shows" % hz, close.lean > 6.0, what)
	_t.check("%d Hz: far down the crowd the jolt shows" % hz, far.lean > close.lean * SHOWN, what)
	_t.check("%d Hz: both stand upright again afterwards" % hz, close.left < 1.0 and far.left < 1.0, what)
	_t.check("%d Hz: the jolt lasts as long on both" % hz, absf(close.lasted - far.lasted) < 6.0 / hz, what)


func _shoot(stand: Node3D, hz: int, shot: String, rank: int) -> Dictionary:
	var dt := 1.0 / hz
	var runner := Runner.new()
	runner.position = Vector3(0.0, 0.51, 0.0)
	runner.start(self, stand)
	stand.add_child(runner)
	for tick in 20:
		await physics_frame
	runner.set_lod_horde_context(rank, true)
	for tick in 20:
		await physics_frame
		runner.step_near_due(dt, Engine.get_physics_frames())
	runner.rare_look = rank == FAR and "--plant-rare-look" in _words
	if "--plant-awake" in _words:
		runner.set_lod_horde_context(CLOSE, true)
	var from := runner.position
	var rest := _lean(runner)
	var row := {"whole": 0, "steps": 0, "thoughts": -runner.thoughts, "lean": 0.0, "lasted": 0.0}
	runner.take_shot(shot, Vector3.RIGHT)
	for tick in roundi(WATCH_S * hz):
		await physics_frame
		if rank != FAR or not "--plant-rare-walk" in _words or tick % 10 == 0:
			runner.step_near_due(dt, Engine.get_physics_frames())
		if runner.is_pressed():
			row.steps += 1
			row.whole += int(runner.is_physics_processing())
		var lean := absf(_lean(runner) - rest)
		row.lean = maxf(row.lean, lean)
		if lean > 1.0:
			row.lasted = (tick + 1) * dt
	row.thoughts += runner.thoughts
	row.pushed = snappedf((runner.position - from).x, 0.001)
	row.left = absf(_lean(runner) - rest)
	runner.free()
	return row


func _lean(runner: Runner) -> float:
	return 0.0 if runner.reaction_pivot == null else rad_to_deg(runner.reaction_pivot.basis.orthonormalized().y.angle_to(Vector3.UP))
