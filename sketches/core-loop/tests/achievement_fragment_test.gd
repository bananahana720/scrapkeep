# smoke: solo fixed-fps=15 timeout=300s (171 to 184 s run alone on 4-core cloud boxes at stage/alpha-w18 7eff47b0 on 2026-10-24, killed once in the parallel pool at the 180 s default cap)
# PLANT --plant-no-win -> [L3 mind_quieted earned]
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")
const Achievements := preload("res://src/core/achievements.gd")
const AchievementsPage := preload("res://src/ui/achievements_page.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const T := preload("res://tests/support/t.gd")

# The remembered cannon: beating the Mind (world three's boss_defeated) earns mind_quieted
# once per profile and unlocks pilot remembered_cannon, granted once and kept on reload.
# Isolated part: a fresh profile and the real bus, world two then three.
# Live part: the default table, the Mind struck at every opening, an arena retry mid-fight,
# then a second run's win earns nothing new.
# Backfill part: a profile that earned mind_quieted when its reward was {} gets the pilot at
# the next boot, keeps its other unlocks, and a second boot grants nothing.
#
# Evidence limit: hits are TARGET calls, not ball contacts.

const NOW := 1700000000.0
const FIGHT_CAP := 90 * 90
const SCENE_CAP := 90 * 40
const IDLE_FRAMES := 90 * 5
const HIT_EVERY := 90

var _t
var _game
var _earned: Array[String] = []


func _initialize() -> void:
	_t = T.new("achievement_fragment_test")
	if _t.refused:
		return
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.events.achievement_earned.connect(func(id: String): _earned.append(id))
	await physics_frame
	await _live()
	_isolated()
	_page()
	_backfill()
	_game.free()
	quit(_t.verdict())


func _count(id: String) -> int:
	return _earned.count(id)


func _isolated() -> void:
	var profile := Profile.new("%s/fragment_isolated.json" % _game.storage_dir)
	profile.load_profile()
	var progress := Progress.new()
	_game.add_child(progress)
	progress.setup(_game.events, _game.run, profile, func(): return NOW)
	_game.run.begin(ClassDef.all()[0])
	_earned.clear()
	_game.events.world_entered.emit(2)
	_game.events.boss_defeated.emit()
	_t.check("P1 a world-two boss does not earn it", not profile.earned("mind_quieted"), "world 2")
	_t.check("P1 a world-two boss unlocks no cannon", not profile.has_pilot("remembered_cannon"), "world 2")
	_t.eq("P1 nothing announced for world two", _count("mind_quieted"), 0)
	_game.events.world_entered.emit(3)
	_game.events.boss_defeated.emit()
	_t.check("P1 the world-three boss earns it", profile.earned("mind_quieted"), "world 3")
	_t.eq("P1 announced once", _count("mind_quieted"), 1)
	_t.check("P1 remembered_cannon unlocked", profile.has_pilot("remembered_cannon"), "world 3")
	var reloaded := Profile.new(profile.path)
	reloaded.load_profile()
	_t.check("P1 the unlock survives reload", reloaded.has_pilot("remembered_cannon"), "reloaded")
	_game.events.boss_defeated.emit()
	_t.eq("P1 a second win announces nothing", _count("mind_quieted"), 1)
	var again := Profile.new(profile.path)
	again.load_profile()
	_t.eq("P1 the pilot is granted once", _pilot_count(profile.path, "remembered_cannon"), 1)
	_t.eq("P1 the reward is settled once", again.settled_ids().count("reward:mind_quieted:pilot"), 1)
	progress.free()


# Counts a pilot id in the saved profile's pilots list, read from the JSON itself.
func _pilot_count(path: String, id: String) -> int:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (doc is Dictionary):
		return -1
	return Array(doc.get("pilots", [])).count(id)


func _backfill() -> void:
	var path := "%s/fragment_backfill.json" % _game.storage_dir
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var old := Profile.new(path)
	old.load_profile()
	old.earn("mind_quieted", NOW)
	old.unlock_pilot("tarn")
	old.unlock_cosmetic("paint_kest_dusk")
	old.settle("reward:brindle_routed:pilot")
	if not _t.check("B0 the waves 11-13 profile saved without the cannon", old.save() and not old.has_pilot("remembered_cannon"), old.last_error):
		return
	var profile := Profile.new(path)
	profile.load_profile()
	var before := _count("mind_quieted")
	var progress := Progress.new()
	_game.add_child(progress)
	progress.setup(_game.events, null, profile, func(): return NOW)
	_t.check("B1 backfill grants remembered_cannon", profile.has_pilot("remembered_cannon"), "after setup")
	_t.check("B1 earlier unlocks kept", profile.has_pilot("tarn") and profile.has_cosmetic("paint_kest_dusk"), "tarn, paint_kest_dusk")
	_t.eq("B1 no announcement", _count("mind_quieted"), before)
	progress.free()
	var reloaded := Profile.new(path)
	reloaded.load_profile()
	_t.check("B1 survives reload", reloaded.has_pilot("remembered_cannon"), "reloaded")
	var second := Progress.new()
	_game.add_child(second)
	second.setup(_game.events, null, reloaded, func(): return NOW)
	_t.eq("B1 second boot grants nothing", second.backfill_rewards(), 0)
	_t.eq("B1 the settled key is held once", reloaded.settled_ids().count("reward:mind_quieted:pilot"), 1)
	_t.eq("B1 the pilot is held once", _pilot_count(path, "remembered_cannon"), 1)
	second.free()


func _page() -> void:
	var fresh := Profile.new("%s/fragment_page.json" % _game.storage_dir)
	fresh.load_profile()
	var reading := AchievementsPage.reading("mind_quieted", fresh, null)
	_t.check("P2 the locked card is not earned and names the Highdraft",
		not reading["earned"] and String(reading["text"]).contains("Highdraft"), "%s" % [reading])
	var problems := Achievements.validate(Achievements.ROWS, Achievements.bus_signals(),
		ClassDef.all().map(func(d): return d.id), Cosmetics.ids())
	_t.eq("P2 the table validates", problems, [])
	var hint := String(Achievements.row("mind_quieted")["text"])
	_t.check("P2 the hint is 12 words or fewer", hint.split(" ", false).size() <= 12, hint)


func _pace(mod) -> int:
	var frames := 0
	# The Mind takes one blow to an opening, so this ball has to live through many of its turns.
	_game.run.set_max_hp(100000.0)
	while Harness._alive(Harness.target(mod)) and frames < FIGHT_CAP:
		if frames >= IDLE_FRAMES:
			Harness.blow(mod)
		frames += 1
		await physics_frame
	return frames


# boss_defeated comes when the fallen boss's last scene is over; wait for it, then for the run to settle.
func _settle(wins: Array) -> void:
	for _i in SCENE_CAP:
		if not wins.is_empty():
			break
		await physics_frame
	for _i in 120:
		await physics_frame


func _live() -> void:
	var game = _game
	var flow = game.flow
	var profile = game.ctx.profile
	_t.check("L0 the live profile starts without it", not profile.earned("mind_quieted"), "fresh test storage")
	_earned.clear()
	var wins := []
	game.events.boss_defeated.connect(func(): wins.append(true))
	Harness.boot(game)
	Harness.enter_world(game, 3)
	var mod = Harness.module(game, 3)
	if not _t.check("L1 world 3 module is mind.gd", mod != null and mod.get_script().resource_path.ends_with("mind.gd"), "module %s" % [mod]):
		return
	var frames := 0
	while frames < IDLE_FRAMES + 2 * HIT_EVERY:
		frames += 1
		await physics_frame
	flow.retry_stage()
	_t.check("L2 the arena retry earns nothing", not profile.earned("mind_quieted"), "retried mid-fight")
	mod = Harness.module(game, 3)
	var won_frames := 0
	if not T.plant_active("--plant-no-win"):
		won_frames = await _pace(mod)
		await _settle(wins)
	print("fragment: first victory after %d frame(s) post-retry" % won_frames)
	_t.check("L3 the Mind fell", not Harness._alive(Harness.target(mod)) and wins.size() == 1, "%d frames" % won_frames)
	_t.check("L3 mind_quieted earned", profile.earned("mind_quieted"), "after victory")
	var at: int = profile.earned_at("mind_quieted")
	_t.check("L3 earned_at recorded", at > 0, "at %d" % at)
	_t.eq("L3 announced once", _count("mind_quieted"), 1)
	_t.check("L3 remembered_cannon unlocked", profile.has_pilot("remembered_cannon"), "ctx.profile")

	wins.clear()
	flow.new_run()
	Harness.boot(game)
	Harness.enter_world(game, 3)
	mod = Harness.module(game, 3)
	if not _t.check("L4 second run reaches the Mind", mod != null, "module %s" % [mod]):
		return
	var again: int = await _pace(mod)
	await _settle(wins)
	print("fragment: second victory after %d frame(s)" % again)
	_t.check("L4 the second Mind fell", not Harness._alive(Harness.target(mod)) and wins.size() == 1, "%d frames" % again)
	_t.eq("L4 still one announcement", _count("mind_quieted"), 1)
	_t.eq("L4 earned_at unchanged", profile.earned_at("mind_quieted"), at)
