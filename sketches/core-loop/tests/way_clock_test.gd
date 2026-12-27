# smoke: solo fixed-fps=90 timeout=120s
extends SceneTree

# In a crowd the screen skips most of its pictures. How a Warden is broken and why a try missed still come and go by the
# clock of the game.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MissSign := preload("res://src/ui/miss_sign.gd")
const T := preload("res://tests/support/t.gd")
const WayPicture := preload("res://src/ui/way_picture.gd")

const CLOSE := 0.15

var _t := T.new("way_clock_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.run.set_max_hp(99999.0)
	_game.run.heal(99999.0)
	var picture = _game.hud.way_picture
	picture.knows = func(_picture: String) -> bool: return false
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var warden = _game.flow.warden
	var yard: Vector3 = warden.home + Vector3.FORWARD * 90.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(yard.x, yard.z, 1.05), Vector3.ZERO)
	_game.camera.snap(Vector3.BACK)
	for i in _game.combat.HORDE_NEAR_CAP + 4:
		_game.combat.spawn_enemy("chaser", warden.home + Vector3(-200.0 + 5.0 * i, 75.0, -255.0))
	await physics_frame
	_game.ctx.spawner.strike(warden, "bolt", 1.0)
	_t.near("the picture comes on time", await _until(picture, true), WayPicture.NEW_FIRST_S, CLOSE)
	_t.check("in a crowd", _game.combat.spatial_hash.size() > _game.combat.HORDE_NEAR_CAP)
	_t.near("and stands its time", await _until(picture, false), WayPicture.NEW_SHOWN_S, CLOSE)
	var driver = warden.mount_driver
	driver.count.time = 0.0
	driver.misses.tell("early")
	await _until(_game.hud.miss_sign, true)
	_t.near("so does the word for a miss", await _until(_game.hud.miss_sign, false), MissSign.SHOWN_S, CLOSE)
	_game.free()
	quit(_t.verdict())


# Seconds of the game until the sign is there, or gone.
func _until(plate, there: bool) -> float:
	var time := 0.0
	while plate.shown() != there and time < 40.0:
		await process_frame
		time += root.get_process_delta_time()
	return time
