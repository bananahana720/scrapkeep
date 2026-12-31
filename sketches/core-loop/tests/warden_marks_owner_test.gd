extends SceneTree
# guards: src/combat/caisson_rig.gd loosen
# guards: src/combat/pit_ore_fall.gd _mark
# smoke: solo timeout=600s

# Every mark and every named warning that a Warden's fight makes says that a Warden strikes it, so its warning is never
# taken for a small machine's. Each Warden fights here in its own park and one more on the open field, against a ball that is
# put where the attack comes. A mark that nobody signed is red, whichever part of the fight laid it. So is an attack that
# never came, because then nothing was looked at.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const FIGHT_S := 45.0
const READY_S := 25.0
const HP := 99999.0

var t := T.new("warden_marks_owner_test")
var game
var player
var w
var _case := ""
# What has been looked at, by its id, and per attack who struck it.
var _looked := {}
var _signed := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _open("park")
	await _dam()
	await _flume()
	await _pit()
	await _caisson()
	await _islands()
	await _spires()
	await _close()
	await _open("alpha")
	await _field()
	await _close()
	quit(t.verdict())


func _open(table: String) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = table
	root.add_child(game)
	while game.flow == null or game.presentation == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	game.run.set_max_hp(HP)
	game.presentation.audio.bake_now()
	game.presentation.audio.allow_spatial_without_live_output = true


func _close() -> void:
	game.free()
	await physics_frame


func _enter(case: String, stage: int) -> void:
	_case = case
	_looked.clear()
	_signed.clear()
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in int(READY_S * Engine.physics_ticks_per_second):
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(stage):
			break
	w = game.flow.warden


# Lets the fight run until each of `wanted` has come. `drive` holds the ball where it does, `name_of` tells the marks apart.
func _fight(wanted: Array, drive: Callable, name_of: Callable) -> void:
	for i in int(FIGHT_S * Engine.physics_ticks_per_second):
		game.run.hp = game.run.max_hp
		drive.call(i)
		await physics_frame
		_look(name_of)
		if wanted.all(func(what: String) -> bool: return _signed.has(what)):
			break
	for what: String in wanted:
		var by: Array = _signed.get(what, [])
		t.check("%s: %s say that a Warden strikes them" % [_case, what], not by.is_empty() and by.all(Roster.is_warden_or_boss), str(by))
		_signed.erase(what)
	t.check("%s: nothing else is unsigned" % _case, _signed.values().all(func(by: Array) -> bool: return not "" in by), str(_signed))


func _look(name_of: Callable) -> void:
	for mark in get_nodes_in_group(Threat.GROUP):
		if _looked.has(mark.get_instance_id()) or mark.is_queued_for_deletion():
			continue
		_looked[mark.get_instance_id()] = true
		var by := String(mark.get("struck_by"))
		# A helper that signs its own attack is no Warden, and its marks are its own business.
		_note(name_of.call(mark) if by == "" or Roster.is_warden_or_boss(by) else "%s's" % by, by)
	for voice: Dictionary in game.presentation.audio.warning_voices():
		for one: Dictionary in voice["attacks"]:
			var id := "%s %f" % [voice["sound"], one["heard"]]
			if one.get("named", false) and one["node"] == null and not _looked.has(id):
				_looked[id] = true
				_note("the whistles", "warden" if one.get("chief", false) else "")


func _note(what: String, by: String) -> void:
	if not _signed.has(what):
		_signed[what] = []
	_signed[what].append(by)


func _is_lane(mark) -> bool:
	return mark is Telegraph and mark.shape == Telegraph.Shape.LANE


func _dam() -> void:
	await _enter("dam", 1)
	var driver = w.mount_driver
	var at: Vector3 = game.ctx.terrain.drop_point(0.0, 570.0, 1.1)
	var drive := func(i: int) -> void:
		driver.count.phase = 2
		if i % 60 == 0:
			player.reset_to(at, Vector3.ZERO)
	await _fight(["the steam marks", "the breaking waves", "the whistles"], drive,
		func(mark) -> String: return "the breaking waves" if _is_lane(mark) else "the steam marks")


func _flume() -> void:
	await _enter("flume", 2)
	var driver = w.mount_driver
	var drive := func(i: int) -> void:
		if i % 60 == 0:
			player.reset_to(driver.pressure.origin + Vector3(0.0, 1.05, -24.0), Vector3.ZERO)
	await _fight(["the water marks", "the whistles"], drive, func(_mark) -> String: return "the water marks")


func _pit() -> void:
	await _enter("pit", 3)
	var at: Vector3 = game.ctx.terrain.drop_point(w.home.x + 30.0, w.home.z, 1.1)
	var drive := func(i: int) -> void:
		if i % 60 == 0:
			player.reset_to(at, Vector3.ZERO)
	await _fight(["the falling loads"], drive, func(_mark) -> String: return "the falling loads")


func _caisson() -> void:
	await _enter("caisson", 4)
	for i in 900:
		if w.mount_driver.caisson != null:
			break
		await physics_frame
	var fight = w.mount_driver.caisson
	var drive := func(i: int) -> void:
		if i % 240 == 0:
			# On the plate, which begins the fight, and then off it while the roof answers.
			player.reset_to(fight.centre + Vector3(0.0, 4.0, -13.0), Vector3.BACK * 16.0)
	await _fight(["the falling stones", "the jets"], drive, func(mark) -> String:
		var jet: bool = fight.rig.falls.any(func(fall: Dictionary) -> bool: return fall.ring == mark and fall.stone == null)
		return "the jets" if jet else "the falling stones")


func _islands() -> void:
	await _enter("islands", 5)
	var driver = w.mount_driver
	var cut := [false]
	var drive := func(i: int) -> void:
		if not cut[0]:
			# Through a rope, high over the bowl: the floor only answers once one is gone.
			var middle: Vector3 = driver.rope_middle(1, 90.0)
			player.reset_to(middle, Vector3(0.0, 0.0, -20.0))
			cut[0] = driver.cuts() > 0
			return
		if i % 90 == 0:
			player.reset_to(game.ctx.terrain.drop_point(0.0, 470.0, 1.1), Vector3.RIGHT * 14.0 * (1.0 if i % 180 == 0 else -1.0))
	await _fight(["the ropes", "the falling stones"], drive,
		func(mark) -> String: return "the ropes" if _is_lane(mark) else "the falling stones")


func _spires() -> void:
	await _enter("spires", 6)
	w.posture_model().chunks = 2
	var at: Vector3 = game.ctx.terrain.drop_point(w.home.x, w.home.z - 30.0, 1.1)
	var drive := func(i: int) -> void:
		if i % 60 == 0:
			player.reset_to(at, Vector3.ZERO)
	await _fight(["the first marks", "the second marks"], drive,
		func(mark) -> String: return "the first marks" if mark == w.telegraph() else "the second marks")


# The Warden without a machine: its pulse, what that leaves on the floor, and its answer to a ball at its open core.
func _field() -> void:
	await _enter("field", 2)
	var at: Vector3 = game.ctx.terrain.drop_point(w.global_position.x + 12.0, w.global_position.z, 1.5)
	var drive := func(i: int) -> void:
		if i % 60 == 0:
			player.reset_to(at, Vector3.ZERO)
		if _signed.has("the slag lanes") and not w.staggered():
			game.ctx.spawner.strike(w, "ram", 30.0)
	await _fight(["the core rings", "the slag lanes", "the counter rings"], drive, func(mark) -> String:
		if _is_lane(mark):
			return "the slag lanes"
		if w.staggered():
			return "the counter rings"
		return "the pulse rings" if mark == w.telegraph() else "the core rings")
