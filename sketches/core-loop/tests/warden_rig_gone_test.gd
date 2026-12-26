# smoke: solo timeout=150s fixed-fps=60
extends SceneTree

# The beaten Lamp Warden outlives his rig: as the player leaves, the park is cleared and the rig goes, and he is still stepped
# until the next park begins. That runs without an error, and the cells that tore off him stay where they fell.
# Its fault was planted by taking the repair in hero_assets.gd _throw_cells out again.
# Evidence limit: the test strikes the blows and clears the park itself.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")


class Errors:
	extends Logger
	var said: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			said.append("%s:%d %s %s" % [file.get_file(), line, code, rationale])


var t := T.new("warden_rig_gone_test")
var _game


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(4):
			break
	var warden = _game.flow.warden
	for i in 900:
		if warden.mount_driver.caisson != null:
			break
		await physics_frame
	var fight = warden.mount_driver.caisson
	if t.check("the park uses the caisson", fight != null):
		await _outlives(warden, fight)
	StageLocks.active = locks
	_game.free()
	quit(t.verdict())


func _outlives(warden, fight) -> void:
	var body: Node3D = warden.get_node("HeroWarden")
	_game.player.reset_to(fight.centre + Vector3(0, 2, 30), Vector3.ZERO)
	for blow in 12:
		# With the last blow he is gone, and only his body is left.
		if not is_instance_valid(warden) or warden.chunks_left() == 0:
			break
		warden.open_guard(3.0)
		await _pass(0.2)
		warden.fleet.combat.strike(warden, "ram", 60.0)
		await _pass(0.2)
	await _pass(5.0)
	if not t.check("he is beaten and lies there", is_instance_valid(body) and body.is_visible_in_tree()):
		return
	var before := _cells(body)
	t.check("cells tore off him", before.size() > 0, str(before.size()))
	var errors := Errors.new()
	OS.add_logger(errors)
	_game.events.stage_content_cleared.emit("exit")
	await _pass(0.5)
	OS.remove_logger(errors)
	t.check("the park is cleared: his rig is gone, he is not", not is_instance_valid(fight.rig) and is_instance_valid(body))
	t.check("without his rig nothing goes wrong", errors.said.is_empty(), "%d errors, first: %s" % [errors.said.size(), errors.said.slice(0, 1)])
	var after := _cells(body)
	var most := 0.0
	for i in mini(before.size(), after.size()):
		most = maxf(most, before[i].distance_to(after[i]))
	t.check("and his torn cells stay where they fell", after.size() == before.size() and most < 0.1, "%.2f m at most" % most)


# Where the cells lie that are farther from his middle than his hull reaches.
func _cells(body: Node3D) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var skel: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	for bone in skel.get_bone_count():
		var rest := skel.get_bone_global_rest(bone).origin
		var now := skel.get_bone_global_pose(bone).origin
		if rest.distance_to(now) > 4.0:
			var at := skel.global_transform * now
			out.append(Vector2(at.x, at.z))
	return out


func _pass(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_game.run.hp = 100000.0
		await physics_frame
