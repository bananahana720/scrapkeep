extends SceneTree
# guards: src/boss/mind_dress.gd throw_plate

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# A plate the Mind throws off belongs to the Mind's room: it flies and lands while the room stands, and goes with the
# room when that goes in mid-flight. None hangs in the air and none is left behind.
#
# Evidence limit: the piece breaks by a jump of phase, and nothing is drawn. A plate that outlives the room also fails
# with a script error each tick, which the runner counts.

const FLIES_S := 0.4
const AFTER_S := 2.5

var _t := T.new("mind_plate_room_test")
var _game
var _mod


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	await _lands()
	for way in ["left", "entered again", "freed alone"]:
		await _goes(way)
	_t.check("every check was reached", _t.checks == 9, "%d of 9" % _t.checks)
	_game.free()
	quit(_t.verdict())


func _seconds(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _plates() -> Array:
	return _game.find_children("MindPlateOff*", "Node3D", true, false)


# A fresh fight whose first piece has just broken.
func _throw() -> Node3D:
	_mod.enter_arena(Vector3.ZERO)
	var hub: Vector3 = _mod.warden.global_position
	_game.player.reset_to(_mod.drop_point(hub.x + 16.0, hub.z, _game.tuning.RADIUS), Vector3.ZERO)
	_game.camera.yaw = PI * 0.5
	await _seconds(0.5)
	_mod.jump_to_phase(2)
	await physics_frame
	var thrown := _plates()
	return thrown[0] if thrown.size() == 1 else null


func _lands() -> void:
	var plate := await _throw()
	if not _t.check("one plate flies when a piece breaks", plate != null):
		return
	var hub: Vector3 = _mod.warden.global_position
	var from: Vector3 = plate.global_position - hub
	var size: Vector3 = plate.global_basis.get_scale()
	var landed := []
	plate.landed.connect(func(at: Vector3): landed.append(at - hub))
	var ticks := 0
	while landed.is_empty() and ticks < 3 * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
	_t.check("it lands in the room", landed.size() == 1, "thrown from %s, %s big, lands on %s after %.2f s" % [from, size, landed, float(ticks) / Engine.physics_ticks_per_second])
	await _seconds(1.5)
	_t.eq("and is gone a moment later", _plates().size(), 0)


func _goes(way: String) -> void:
	var plate := await _throw()
	await _seconds(FLIES_S)
	_t.check("%s: the plate is in the air" % way, is_instance_valid(plate))
	match way:
		"left":
			_mod.exit_arena()
		"entered again":
			_mod.enter_arena(Vector3.ZERO)
		"freed alone":
			_mod.set_physics_process(false)
			_mod.room.queue_free()
	await _seconds(0.1)
	var hung := _plates().size()
	await _seconds(AFTER_S)
	_t.eq("%s: no plate hangs in the air or is left behind" % way, [hung, _plates().size()], [0, 0])
