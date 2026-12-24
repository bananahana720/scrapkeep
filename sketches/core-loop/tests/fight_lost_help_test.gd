extends SceneTree

# A pilot who finds nothing to do in a fight for a while gets one line of help. Every fight says so itself: the Islands'
# Warden through its driver, the last boss through his own body. The board must listen to both.
# Planted in ui/hud.gd: _fight_lost() asks only the boss -> [the lost pilot of the Islands is told what to do];
# it asks only the Warden's driver -> [the lost pilot of the last boss is told what to do].
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const BOWL := Vector2(-70, 440)
const HZ := 90
# The help is held back while a red mark stands, so it is given some time to come.
const WITHIN_S := 12.0

var t := T.new("fight_lost_help_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StageLocks.active = false
	await _islands()
	_game.free()
	await process_frame
	await _last_boss()
	_game.free()
	quit(t.verdict())


func _new_game(table: String) -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	if table != "":
		_game.table = table
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame


func _words() -> String:
	return String(_game.hud.objective_reading()["words"])


# Whether the board writes a line within so many seconds. `each` is called on every tick.
func _told(seconds: float, each: Callable) -> bool:
	for i in int(seconds * HZ):
		each.call()
		await physics_frame
		if _words() != "":
			return true
	return false


func _islands() -> void:
	await _new_game("park")
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 20:
		await physics_frame
	_game.flow.force_warden = true
	_game.ctx.calm = true
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 600:
		await physics_frame
		if i > 60 and is_instance_valid(_game.flow.warden):
			break
	var warden = _game.flow.warden
	if not t.check("the Islands' Warden waits", is_instance_valid(warden) and warden.mount_driver is Islands):
		return
	_game.player.reset_to(Vector3(BOWL.x, _game.ctx.terrain.height(BOWL.x, BOWL.y) + 1.05, BOWL.y), Vector3.ZERO)
	_game.ctx.events.enemy_struck.emit(warden, "ram", 20.0)
	for i in 30:
		await physics_frame
	t.check("the fight of the Islands is on", _game.flow.engaged() and _game.flow.sealed)
	var keep := func() -> void: _game.run.hp = _game.run.max_hp
	var quiet: float = Islands.STUCK_S - 5.0
	t.check("a pilot of the Islands who is not lost yet reads nothing", not await _told(quiet, keep), _words())
	t.check("the lost pilot of the Islands is told what to do", await _told(5.0 + WITHIN_S, keep), "%s" % warden.mount_driver.plate_reading(warden))


func _last_boss() -> void:
	await _new_game("")
	_game.flow.victory_lap = false
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	var mod = Harness.module(_game, 3)
	if not t.check("the last boss is there", mod != null and _game.ctx.boss == mod):
		return
	var keep := func() -> void: _game.run.hp = _game.run.max_hp
	t.check("a pilot of the last boss who is not lost reads nothing", not await _told(4.0, keep), _words())
	var lost := func() -> void:
		_game.run.hp = _game.run.max_hp
		mod.guard.idle_cycles = maxi(mod.guard.idle_cycles, MindGuard.STUCK_CYCLES)
	t.check("the lost pilot of the last boss is told what to do", await _told(WITHIN_S * 2.0, lost), "%s" % mod.plate_reading())
