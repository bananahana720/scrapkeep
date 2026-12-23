extends SceneTree
# smoke: solo fixed-fps=90

# The held keys can be read in another frame than the view, as the Lamp Warden's tubes do it.
# Pushing follows the keys. Everything that reads where the player looks follows the view.
# Plant: with no view of its own the player follows the keys, and each check would see it.
const T := preload("res://tests/support/t.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Interact := preload("res://src/world/interact.gd")

# The view looks along -Z. The keys are turned a quarter round, so onwards is -X.
const VIEW := Basis.IDENTITY
const KEYS_TURN := PI / 2.0

var t := T.new("view_frame_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	world.add_child(Camera3D.new())
	_box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	# A wall whose face looks along -X, for the kick.
	_box(Vector3(62, 20, 0), Vector3(2, 40, 40))
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for own_view in [true, false]:
			await _actions(hz, own_view)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	world.add_child(body)


func _ball(at: Vector3, pilot: String, own_view: bool) -> Player:
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	ball.setup(Tuning.new(), events, at)
	ball.source = Intent.Scripted.new()
	ball.fit_class(ClassDef.by_id(pilot))
	ball.drive_basis = Basis(Vector3.UP, KEYS_TURN)
	ball.seen_basis = VIEW if own_view else null
	ball.reset_to(at, Vector3.ZERO)
	return ball


# Whether a direction goes the way it should: the view's way with a view of its own, else the keys'.
func _say(label: String, dir: Vector3, own_view: bool) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var want := Vector3.FORWARD if own_view else Vector3.FORWARD.rotated(Vector3.UP, KEYS_TURN)
	var said := label if own_view else "plant: with no view of its own, " + label + " follows the keys"
	t.check(said, flat.dot(want) > 0.95, str(flat))


func _actions(hz: int, own_view: bool) -> void:
	var ball := _ball(Vector3(0, Tuning.RADIUS + 0.05, 0), "tally", own_view)
	for i in hz / 4:
		await physics_frame
	var interact := Interact.new()
	interact.ctx = {"player": ball}
	_say("%d Hz: what E faces" % hz, interact._forward(), own_view)
	interact.free()

	ball.kit.anchor = ball.ball_position() + Vector3.UP * 8.0
	_say("%d Hz: where a bank shot throws" % hz, ball.bank_geometry().dir, own_view)

	var went := [Vector3.ZERO]
	ball.events.boosted.connect(func(dir): went[0] = dir)
	ball.source.press = {"boost_pressed": true}
	for i in 3:
		await physics_frame
	_say("%d Hz: a boost from rest" % hz, went[0], own_view)
	ball.queue_free()

	ball = _ball(Vector3(-40, 30, 0), "tally", own_view)
	await physics_frame
	ball.tree._knobs["grapple_fling"] = 10.0
	ball.reset_to(Vector3(-40, 30, 0), Vector3.ZERO)
	ball.kit.hooked = true
	ball._fling()
	ball.kit.hooked = false
	await physics_frame
	await physics_frame
	_say("%d Hz: a fling from rest" % hz, ball.body().linear_velocity, own_view)
	ball.queue_free()

	# The kick leans along the wall the way the player looks. Keys into the wall give no lean.
	ball = _ball(Vector3(61.0 - Tuning.RADIUS - 0.05, 20, 0), "demolitions_caster", own_view)
	for i in 3:
		await physics_frame
	var aim: Dictionary = ball._kest_wall_aim
	var dir: Vector3 = aim.get("dir", Vector3.ZERO)
	if own_view:
		t.check("%d Hz: the wall kick leans where the player looks" % hz, dir.z < -0.15, str(dir))
	else:
		t.check("%d Hz: plant: with no view of its own the kick has no lean" % hz, not aim.is_empty() and absf(dir.z) < 0.05, str(dir))
	ball.queue_free()

	# Pushing reads the keys either way.
	ball = _ball(Vector3(20, Tuning.RADIUS + 0.05, 20), "tally", own_view)
	for i in hz / 4:
		await physics_frame
	var from := ball.shown_position()
	ball.source.hold.move = Vector2(0, 1)
	for i in hz / 2:
		await physics_frame
	var rolled := ball.shown_position() - from
	t.check("%d Hz: W rolls the way the keys say" % hz, rolled.x < -0.3 and absf(rolled.z) < absf(rolled.x) * 0.1, str(rolled))
	ball.queue_free()
	await physics_frame
