extends SceneTree

const Achievements := preload("res://src/core/achievements.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")

# Kest's rescue in the park the player gets: a slam on the counterweight's skip in stage 3 fires
# rescue_completed("dig") once, the profile earns dig_rescued and unlocks demolitions_caster
# once across a retry, and the locked Kest card's hint is the class row's unlock label.
# Every wait is counted in physics frames; none reads the wall clock.
# PLANT --plant-fresh-retry -> [a retry leaves the cage spent, up and open], a retry that forgets the rescue

const RUN_UP := 34.0
const CRUISE := 14.0
const RIDE_SECONDS := 6.0

var _t := T.new("dig_rescue_test")
var _game
var _source := Intent.Scripted.new()
var _rescued: Array = []
var _earned: Array = []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		_game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame


func _cage():
	return _game.world.rescue.cage("dig")


# Rolls in along the bench at cruise speed, hops and slams down onto the skip, then waits out the ride.
func _slam_in() -> void:
	var rig = _cage()
	var dir: Vector3 = rig.forward()
	var centre: Vector3 = rig.skip_top()
	var start := centre - dir * RUN_UP
	_game.camera.snap(dir)
	_game.player.reset_to(_game.ctx.terrain.drop_point(start.x, start.z, 1.05), dir * CRUISE)
	_source.press = {}
	var hz := float(Engine.physics_ticks_per_second)
	var jumped := -1.0
	for i in roundi(RIDE_SECONDS * hz):
		var along: float = (_game.player.shown_position() - centre).dot(dir)
		var v: Vector3 = _game.player.body().linear_velocity
		var clock := i / hz
		var hold := {"move": Vector2(0, 1)} if rig.blows == 0 and along < 0.0 else {}
		if jumped < 0.0 and along > -maxf(5.0, Vector2(v.x, v.z).length() * 0.47):
			jumped = clock
			_source.press["jump_pressed"] = true
		if jumped >= 0.0 and clock - jumped > 0.3 and rig.blows == 0:
			hold["brake_held"] = true
		_source.hold = hold
		await physics_frame
	_source.hold = {}
	_source.press = {}


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = _source
	_game.events.rescue_completed.connect(func(quest: String): _rescued.append(quest))
	_game.events.achievement_earned.connect(func(id: String): _earned.append(id))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	await _frames(60)

	var profile = _game.ctx.profile
	var kest = ClassDef.by_id("demolitions_caster")
	var map = _game.ctx.terrain.map()
	_t.eq("stage 3 is the Dig", map.title, "park_pit")
	_t.eq("it stands one cage", _game.world.rescue.cages.size(), 1)
	_t.check("the dig cage is worked by its machine, not by a key", not _game.world.interact.devices.has(_cage()))
	var site: Vector2 = map.rescue_sites[0]["at"]
	var cage_at: Vector3 = _cage().cage_base()
	_t.check("the cage stands at the map's rescue site", Vector2(cage_at.x, cage_at.z).distance_to(site) < 0.5, "cage %s site %s" % [cage_at, site])

	var hint_row: String = String(kest.unlock.get("label", ""))  # 2026-10-08 (wave 11 GP5): the card reads the class row's unlock label, not the achievement text
	_t.check("Kest starts locked", not profile.has_pilot("demolitions_caster") and not _game.pilot_unlocked(kest), "locked")
	_t.eq("the locked card hint is the class row unlock label", ClassCard.unlock_hint(kest, _game.progress), hint_row)

	await _slam_in()
	_t.eq("rescue_completed fired once with dig", _rescued, ["dig"])
	_t.eq("dig_rescued is announced once", _earned.filter(func(id): return id == "dig_rescued").size(), 1)
	_t.check("the cage is spent and up", _cage().spent and _cage().rise == _cage().travel, "spent %s, up %.2f of %.2f" % [_cage().spent, _cage().rise, _cage().travel])
	_t.check("the profile earned dig_rescued", profile.earned("dig_rescued"), "earned")
	_t.near("the profile counts it once", profile.stat("ach.dig_rescued"), 1.0)
	_t.check("Kest is unlocked", profile.has_pilot("demolitions_caster") and _game.pilot_unlocked(kest), "unlocked")

	_game.world.rescue.complete("dig")
	_t.eq("a second completion in the run emits nothing more", _rescued, ["dig"])
	_t.near("and the count stays 1", profile.stat("ach.dig_rescued"), 1.0)

	if T.plant_active("--plant-fresh-retry"):
		_game.world.rescue.forget()
	_game.flow.retry_stage()
	await _frames(3)
	_t.check("a retry leaves the cage spent, up and open", _game.world.rescue.cages.size() == 1 and _cage().spent and _cage().rise == _cage().travel,
		"spent %s, up %.2f of %.2f" % [_cage().spent, _cage().rise, _cage().travel])
	await _slam_in()
	_t.eq("a slam on the spent skip fires nothing", _rescued, ["dig"])
	_t.near("the stat stays 1 after the retry", profile.stat("ach.dig_rescued"), 1.0)
	_t.check("still unlocked after the retry", profile.has_pilot("demolitions_caster"), "unlocked")

	var disk := Profile.new(_game.storage_dir.path_join("profile.json"))
	disk.load_profile()
	_t.check("a fresh Profile on the saved file reads Kest unlocked", disk.has_pilot("demolitions_caster"), "second Profile reads it")
	_game.queue_free()
	quit(_t.verdict())
