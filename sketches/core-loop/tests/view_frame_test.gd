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
const Game := preload("res://src/game.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

# The view looks along -Z. The keys are turned a quarter round, so onwards is -X.
const VIEW := Basis.IDENTITY
const KEYS_TURN := PI / 2.0

var t := T.new("view_frame_test")
var world := Node3D.new()


# What E asks of a device in reach: the one thing kept is the way it was asked from.
class Faced extends Node3D:
	var forward := Vector3.ZERO

	func acquirable(_ball: Vector3, way: Vector3) -> bool:
		forward = way
		return true

	func ready_now() -> bool:
		return true

	func reach_point() -> Vector3:
		return Vector3.ZERO


class InStage extends RefCounted:
	func in_stage() -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	world.add_child(Camera3D.new())
	_box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	# A wall whose face looks along -X, for the kick.
	_box(Vector3(62, 20, 0), Vector3(2, 40, 40))
	var rate := Engine.physics_ticks_per_second
	var clocks := [60, 90, 120]
	for hz: int in clocks:
		Engine.physics_ticks_per_second = hz
		for own_view in [true, false]:
			await _actions(hz, own_view)
	Engine.physics_ticks_per_second = rate
	world.free()
	await _air_steer(clocks)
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
	var device := Faced.new()
	world.add_child(device)
	interact.ctx = {"player": ball, "flow": InStage.new()}
	interact.devices = [device]
	interact.find_target()
	_say("%d Hz: what E faces" % hz, device.forward, own_view)
	interact.free()
	device.free()

	ball.kit.anchor = ball.ball_position() + Vector3.UP * 8.0
	_say("%d Hz: where a bank shot throws" % hz, ball.bank_geometry().dir, own_view)

	var went := [Vector3.ZERO]
	ball.events.boosted.connect(func(dir): went[0] = dir)
	ball.source.press = {"boost_pressed": true}
	for i in 3:
		await physics_frame
	_say("%d Hz: a boost from rest" % hz, went[0], own_view)
	ball.queue_free()

	ball = _ball(Vector3(-40, 30, 0), "pylon_engineer", own_view)
	await physics_frame
	ball.tree.reset("pylon_engineer")
	ball.tree.open_checkpoint()
	ball.tree.open_checkpoint()
	t.check("%d Hz: Coil Hook taken" % hz, ball.tree.pick("s_cannonball") and ball.tree.pick("s_coil_hook"))
	ball.reset_to(Vector3(-40, 30, 0), Vector3.ZERO)
	ball.kit.hooked = true
	ball.kit.anchor = Vector3(-40, 40, 0)
	ball.source.press = {"harpoon_released": true}
	for i in 3:
		await physics_frame
	_say("%d Hz: a fling from rest" % hz, ball.body().linear_velocity, own_view)
	ball.queue_free()

	# The kick leans along the wall the way the player looks. Keys into the wall give no lean.
	ball = _ball(Vector3(61.0 - Tuning.RADIUS - 0.05, 20, 0), "demolitions_caster", own_view)
	for i in 3:
		await physics_frame
	ball.source.press = {"jump_pressed": true}
	for i in 3:
		await physics_frame
	var kicked := ball.body().linear_velocity
	var dir := kicked.normalized()
	if own_view:
		t.check("%d Hz: the wall kick leans where the player looks" % hz, kicked.y > 1.0 and dir.z < -0.15, str(dir))
	else:
		t.check("%d Hz: plant: with no view of its own the kick has no lean" % hz, kicked.y > 1.0 and absf(dir.z) < 0.05, str(dir))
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


# Long Spool's surge after a released grapple pushes a ball in the air the way the held key means,
# wherever the view looks. The same ride without the part is the measure of the push alone.
func _air_steer(clocks: Array) -> void:
	StageLocks.active = false
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	var player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 900:
		await physics_frame
		if i > 40 and game.flow.in_play() and game.ctx.terrain.is_ready(1):
			break
	t.check("air: a run is in play", game.flow.in_play())
	var high: Vector3 = player.shown_position() + Vector3(0.0, 60.0, 0.0)
	var rate := Engine.physics_ticks_per_second
	var gained := {}
	for spool: bool in [false, true]:
		if spool:
			game.run.add_part("long_spool", "test")
		for hz: int in clocks:
			Engine.physics_ticks_per_second = hz
			for turn: float in [0.0, PI / 2.0, PI]:
				player.source.hold.move = Vector2.ZERO
				player.reset_to(high, Vector3.ZERO)
				game.camera.snap(Vector3.FORWARD.rotated(Vector3.UP, turn))
				for i in 3:
					await physics_frame
				game.ctx.events.grapple_released.emit()
				player.source.hold.move = Vector2(0, 1)
				for i in int(hz * 0.3):
					await physics_frame
				var moved: Vector3 = player.body().linear_velocity
				var flat := Vector3(moved.x, 0.0, moved.z)
				var want: Vector3 = -game.camera.yaw_basis().z
				if not spool:
					gained[[hz, turn]] = flat.length()
					continue
				t.check("%d Hz: in the air W steers the way the view turned %d degrees looks, and the harder for Long Spool" % [hz, int(rad_to_deg(turn))],
					flat.normalized().dot(want) > 0.97 and flat.length() > float(gained[[hz, turn]]) * 1.25,
					"%.2f of the way, %.2f m/s against %.2f without" % [flat.normalized().dot(want), flat.length(), gained[[hz, turn]]])
	Engine.physics_ticks_per_second = rate
	game.queue_free()
	await physics_frame
