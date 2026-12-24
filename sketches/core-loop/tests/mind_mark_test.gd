# smoke: timeout=240s
# PLANT --plant-always-slam -> [top covered: while the slam arrows show, a slam counts]
extends SceneTree

# The mark on the open Mind asks only for the blow that counts. Each time it opens, under each cover, the mark is read
# as it is drawn, then one slam or one ram lands there. The ramps, which lead over the top, stand only while that is the
# way in, and none sinks under the ball. A lost player is told the way in and not to dodge.
#
# Evidence limit: blows go through combat.strike(), not ball contacts, and nothing is drawn. No human play.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const T := preload("res://tests/support/t.gd")

const COVERS := {"nothing covered": "", "sides covered": MindGuard.SIDES, "top covered": MindGuard.TOP}
# The time of one hop onto its foot.
const LOOKS := 12

var _t := T.new("mind_mark_test")
var _always := OS.get_cmdline_user_args().has("--plant-always-slam")
var _game
var _mod


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	_mod.jump_to_phase(2)
	await _until(func(): return _mod.job() != "" and _mod.beat.running)
	for cover: String in COVERS:
		await _blows(cover)
	await _ramps()
	await _lost()
	_game.free()
	quit(_t.verdict())


func _until(done: Callable, cap := 2700) -> bool:
	for i in cap:
		if done.call():
			return true
		await physics_frame
	return false


func _put(out: float, up := 0.0) -> void:
	var hub: Vector3 = _mod.warden.global_position
	_game.player.reset_to(_mod.drop_point(hub.x + out, hub.z, _game.tuning.RADIUS) + Vector3.UP * up, Vector3.ZERO)


# What the mark on the picture asks for now: "slam", "ram" or nothing. Without a second form every open mark is the slam's.
func _asks() -> String:
	var spot = _game.hud.boss_spot
	if not (spot.shown() and spot.open()):
		return ""
	return "slam" if _always or not spot.has_method("says_slam") or spot.says_slam() else "ram"


# Opens under this cover, waits for the mark, strikes once. Gives what the mark asked for and how many blows it took.
func _turn(cover: String, kind: String) -> Array:
	_mod.guard.start_piece()
	_mod.guard.cover = cover
	_mod.guard.gloves = MindGuard.GLOVES
	await _until(func(): return not _mod.guard_open() and not _mod.just_struck())
	_put(9.0)
	_game.camera.yaw = PI * 0.5
	await _until(func(): return _mod.shows_open())
	for i in LOOKS:
		_put(9.0)
		await physics_frame
		await process_frame
	var asks := _asks()
	# A slam comes from above the gloves, a ram along the floor.
	_put(4.0, 3.0 if kind == "smash" else 0.0)
	_mod.guard.cover = cover
	var before: int = _mod.guard.fields()["done"]
	_game.ctx.spawner.strike(_mod.warden, kind, 60.0)
	return [asks, int(_mod.guard.fields()["done"]) - before]


func _blows(cover: String) -> void:
	var slam := await _turn(COVERS[cover], "smash")
	var ram := await _turn(COVERS[cover], "ram")
	_t.check("%s: the open machine wears its mark" % cover, slam[0] != "" and ram[0] != "", "%s, %s" % [slam, ram])
	_t.check("%s: while the slam arrows show, a slam counts" % cover, slam[0] != "slam" or slam[1] > 0, str(slam))
	_t.check("%s: while it asks for the side, a ram counts" % cover, ram[0] != "ram" or ram[1] > 0, str(ram))
	_t.check("%s: and one of the two always counts" % cover, slam[1] + ram[1] > 0, "%s, %s" % [slam, ram])


func _ramps() -> void:
	_put(25.0)
	_mod.guard.cover = MindGuard.SIDES
	await _seconds(3.0)
	_t.check("the way in is over the top: the ramps stand", _mod.room.kickers_up() and _ramp().visible)
	var at: Vector3 = _ramp().to_global(Vector3((MindRoom.KICK_IN + MindRoom.KICK_OUT) * 0.5, 0.0, 0.0))
	var up: float = _mod.room.surface(at.x, at.z)
	_mod.guard.cover = MindGuard.TOP
	for i in 3 * Engine.physics_ticks_per_second:
		_game.player.reset_to(Vector3(at.x, up + 1.0, at.z), Vector3.ZERO)
		await physics_frame
	_t.near("the top is covered while the ball is on a ramp: it holds the ball", _ramp().position.y, 0.0, 0.01)
	_put(-30.0)
	await _seconds(3.0)
	_t.check("the ball is off: no ramp stands", not _mod.room.kickers_up() and not _ramp().visible)


func _ramp() -> Node3D:
	return _mod.room.get_node("Kicker0")


func _seconds(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _lost() -> void:
	var told := {}
	for i in 12 * Engine.physics_ticks_per_second:
		_put(25.0)
		_mod.guard.idle_cycles = MindGuard.STUCK_CYCLES
		await physics_frame
		if _mod.plate_reading()["stuck"]:
			told[_mod.job()] = true
	_t.check("a lost player is told the way in", told.has("mind_side") or told.has("mind_over") or told.has("mind_strike"), str(told.keys()))
	_t.check("and not to dodge what was dodged already", not told.has("mind_dodge"), str(told.keys()))
