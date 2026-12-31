extends SceneTree
# guards: src/presentation/reward_ceremony.gd _on_part_gained
# guards: src/presentation/presentation.gd _on_part
# guards: src/ui/hud.gd setup
# smoke: timeout=180s
# PLANT --plant-waits -> [(a) a guard's part is said at once, name and effect]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const PartName := preload("res://src/ui/part_name.gd")
const Hunts := preload("res://src/build/hunts.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# A hunted pair closes, in the real game.
# (a) wherever the second half came from it closes once, a moment after it locked, with its own sound and
#     without the ordinary pickup's; the ordinary marks of a woken pair and the discovery card stay away;
#     a run loaded with both halves closes nothing; neither half puts a card or, in a fight, its name on the screen.
#     Planted: an ordinary part's name does come up there, also when a guard wore it, and not when it was bought. A part still flying to the ball is heard as what it was
#     when it was gained, whatever comes after it, and not at all past the end of the run;
# (b) the first ram after the lock reaches 11 m, once, and hits what it shows; every later one 6 m;
# (c) a wave runs out to its edge, stands on the ground, and ends; with reduced motion it stands still;
# (d) the ball rolls as if none of it happened. Planted: a small push shows;
# (e) the big wave comes once in a run: a pair paid away and bought back closes without it; Continue and a park begun
#     again know whether it is still to come, and Continue knows that the guard is behind.

const PAIR := "wrecking_ball"
const ORDINARY := "loose_trigger"
const FROM_GUARD := "re_rack"
const BOUGHT := "magnet_spool"
const FLAT_SHELF := Vector3(-45.0, 15.0, 6.0)
const NEAR_M := 4.0
const FAR_M := 9.0
const SMALL_M := 6.0
const BIG_M := 11.0
const FLIGHT_S := 0.3

var t := preload("res://tests/support/t.gd").new("hunt_lock_test")
var _game
var _player
var _build
var _first := ""
var _second := ""
var _locked: Array = []
var _closed: Array = []
var _armed: Array = []
var _found: Array = []
var _struck: Array = []


func _initialize() -> void:
	_first = Hunts.halves(PAIR)[0]
	_second = Hunts.halves(PAIR)[1]
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Until both halves have turned home; the seat turns with drawn frames, not with physics.
func _turn_home() -> void:
	for i in 6000:
		if not _build.pair_seat.locking():
			return
		await process_frame


func _never() -> bool:
	return false


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _sim(0.6)
	_build = _game.ctx.build
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.events.hunt_locked.connect(func(id: String): _locked.append(id))
	_game.events.hunt_closed.connect(func(id: String): _closed.append(id))
	_game.events.cause_armed.connect(func(id: String): _armed.append(id))
	_game.events.synergy_discovered.connect(func(id: String, _category: String, _first_time: bool): _found.append(id))
	_game.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "synergy":
			_struck.append(enemy))
	await _to_the_start()
	await _closes()
	# On this slope the ball has rolled on meanwhile. Among the machines it would spend the big wave by itself.
	await _to_the_start()
	await _hits()
	await _once()
	await _runs()
	await _names()
	await _said_at_once()
	await _ends_in_flight()
	_game.free()
	quit(t.verdict())


func _to_the_start() -> void:
	_player.reset_to(_on_shelf(0.0, 24.0, 1.1))
	await _sim(0.4)


func _on_shelf(dx: float, dz: float, lift: float) -> Vector3:
	return _game.ctx.terrain.drop_point(FLAT_SHELF.x + dx, FLAT_SHELF.z + dz, lift)


func _heard(kind: String) -> int:
	return _game.presentation.audio.cue_log.filter(func(e): return e[0] == kind).size()


func _open_again() -> void:
	_game.run.parts.clear()
	_game.run.hunts_hit.clear()
	_build.recompute()
	_game.run.add_part(_first, "test")
	_wordless("the first half")
	_locked.clear()
	_closed.clear()
	_armed.clear()


# No card, shown or held for a calm moment.
func _wordless(what: String) -> void:
	t.eq("(a) %s: no card" % what, [_first, _second].filter(func(id): return _game.presentation.has_find_card(id)), [])


# A find's name waits out a fight and then comes up at the ball; a hunt half is never named there, nor what was chosen.
func _names() -> void:
	var busy = _game.ctx.screen_busy
	for row: Array in [[ORDINARY, "drop", true], [FROM_GUARD, "guard", true], [BOUGHT, "shop", false], [_first, "drop", false],
			[_second, "drop", false], [_first, "guard", false], [_second, "guard", false]]:
		var part: String = row[0]
		var source: String = row[1]
		_game.run.parts.clear()
		busy.drop_all()
		_game.hud.part_name.clear()
		_game.events.fight_phase_changed.emit("a fight", 1, 2)
		_game.run.add_part(part, source)
		t.eq("(a) in a fight %s (%s) is not named" % [part, source], _game.hud.part_name.drawn_words().is_empty(), true)
		busy.fight_over()
		var named := false
		for i in 60:
			if named:
				break
			await _sim(0.1)
			# A find that has a card of its own is named by it, any other at the ball.
			named = not _game.hud.part_name.drawn_words().is_empty() or _game.presentation.has_find_card(part)
		t.eq("(a) after the fight %s (%s) is named" % [part, source], named, row[2])
		# A name taken down early asks again: it stands its whole time before the next row.
		var label: PartName = _game.hud.part_name
		var silent := 0.0 if named else 9.0
		for i in 200:
			if silent > ScreenBusy.SETTLE + 1.0:
				break
			await _sim(0.1)
			silent = silent + 0.1 if label.drawn_words().is_empty() else 0.0


# Machines go on striking and somebody talks: what a guard wore is still said at once on the ball, name and effect, long enough
# to read, and no card about it comes later.
func _said_at_once() -> void:
	var busy: ScreenBusy = _game.ctx.screen_busy
	var label: PartName = _game.hud.part_name
	@warning_ignore("unsafe_method_access")
	_game.run.parts.clear()
	busy.drop_all()
	label.clear()
	@warning_ignore("unsafe_method_access")
	_game.events.player_hit.emit(0.0, "test")
	var _talks := busy.claim("test talk", ScreenBusy.Rank.LINE)
	if T.plant_active("--plant-waits"):
		@warning_ignore("unsafe_method_access")
		_game.events.fight_phase_changed.emit("a fight", 1, 2)
	@warning_ignore("unsafe_method_access")
	_game.run.add_part(FROM_GUARD, "guard")
	await _sim(0.3)
	var _said := t.eq("(a) a guard's part is said at once, name and effect", label.drawn_words().size(), 2)
	await _sim(PartName.UNREAD_SECONDS - 0.6)
	var _stands := t.eq("(a) and long enough to read", label.drawn_words().size(), 2)
	await _sim(0.6)
	@warning_ignore("unsafe_method_access")
	var _gone := t.eq("(a) then it is gone, and no card waits", [label.drawn_words().size(), _game.presentation.has_find_card(FROM_GUARD)], [0, false])
	busy.fight_over()
	busy.done("test talk")
	@warning_ignore("unsafe_method_access")
	_game.run.parts.clear()


func _closes() -> void:
	for source: String in ["guard", "shop", "drop"]:
		_open_again()
		var pickups := _heard("part_gained")
		var locks := _heard("hunt_closed")
		var rewards := _heard("reward_common")
		_game.run.add_part(_second, source)
		_wordless("the second half, " + source)
		t.eq("(a) %s: no reward sound of its own" % source, _heard("reward_common") - rewards, 0)
		t.eq("(a) %s: it locks at once and has not closed yet" % source, [_locked, _closed], [[PAIR], []])
		await _turn_home()
		t.eq("(a) %s: it has closed, once" % source, [_locked, _closed], [[PAIR], [PAIR]])
		t.check("(a) %s: it burns" % source, _build.pair_seat.charged())
		t.eq("(a) %s: the lock is heard, the pickup is not" % source, [_heard("hunt_closed") - locks, _heard("part_gained") - pickups], [1, 0])
		t.eq("(a) %s: no marks of an ordinary pair" % source, _armed, [])
	await _closes_in_flight()
	_open_again()
	_game.run.add_part(_second, "test")
	await _turn_home()
	_game.run.add_part(_second, "test")
	await _turn_home()
	t.eq("(a) a second copy closes nothing", _closed, [PAIR])
	_game.run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	_game.run.parts.erase(_second)
	_game.run.parts.erase(_second)
	_build.recompute(true)
	_game.run.restore()
	_build.recompute(true)
	await _turn_home()
	t.eq("(a) loaded with both, it closes nothing", _closed, [PAIR])


# A part that still flies to the ball is heard when it lands, as what it was when it was gained.
func _closes_in_flight() -> void:
	for ride in [["the second half", [_second], [1, 0]], ["the second half, then an ordinary part", [_second, ORDINARY], [1, 1]],
			["the first half, then the second", [_first, _second], [1, 1]]]:
		_open_again()
		if _first in ride[1]:
			_game.run.parts.clear()
			_build.recompute()
		var pickups := _heard("part_gained")
		var locks := _heard("hunt_closed")
		_fly(ride[1])
		await _turn_home()
		await _land()
		t.eq("(a) in flight, %s: locks and pickups heard" % ride[0], [_heard("hunt_closed") - locks, _heard("part_gained") - pickups], ride[2])


# Last of all: the run is over after it.
func _ends_in_flight() -> void:
	_open_again()
	var before := _heard("part_gained")
	_fly([ORDINARY])
	_game.events.run_ended.emit(false)
	await _land()
	t.eq("(a) in flight at the end of a run: nothing is heard", _heard("part_gained") - before, 0)


func _fly(parts: Array) -> void:
	_game.events.part_on_its_way_s = FLIGHT_S
	_game.run.add_part(parts[0], "drop")
	_game.events.part_on_its_way_s = 0.0
	for part in parts.slice(1):
		_game.run.add_part(part, "drop")


func _land() -> void:
	var left := FLIGHT_S * 1.5
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()


func _ram(at: Vector3) -> Array:
	_struck.clear()
	_build.waves.clear()
	_game.events.enemy_struck.emit(_target, "ram", 9.0)
	await physics_frame
	await physics_frame
	var most := 0.0
	# Until the wave has ended, however fast this machine draws.
	for i in 6000:
		var reaches: Array = _build.waves.reaches()
		if reaches.is_empty():
			break
		most = maxf(most, reaches.max())
		await process_frame
	return [snappedf(most, 0.1), _struck.duplicate(), at]


var _target: Node3D


func _body(dx: float) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("plated_brute", _on_shelf(dx, -18.0, 1.5))
	enemy.live = _never
	return enemy


func _hits() -> void:
	_target = _body(0.0)
	var near := _body(NEAR_M)
	var far := _body(-FAR_M)
	await _sim(0.3)
	var shown: int = _game.presentation.banner.shown
	var first: Array = await _ram(_target.global_position)
	t.check("(b) the first wave reaches %d m" % int(BIG_M), first[0] > BIG_M - 0.5 and first[0] <= BIG_M, str(first[0]))
	t.check("(b) and hits what it shows", near in first[1] and far in first[1], str(first[1]))
	t.check("(b) the pair burns no more", not _build.pair_seat.charged())
	for again in 2:
		var later: Array = await _ram(_target.global_position)
		t.check("(b) a later wave reaches %d m" % int(SMALL_M), later[0] > SMALL_M - 0.5 and later[0] <= SMALL_M, str(later[0]))
		t.check("(b) and leaves the far one alone", near in later[1] and not far in later[1], str(later[1]))
	t.eq("(a) its first hit counts as a discovery", _found.count(PAIR), 1)
	t.eq("(a) and shows no card", [_game.presentation.banner.shown - shown, _game.presentation.banner.queued(), _game.presentation.banner.showing()], [0, 0, false])
	t.eq("(a) and plays no fanfare", _heard("synergy_discovered"), 0)
	await _rolls()
	for enemy in [_target, near, far]:
		enemy.queue_free()


# The same second of rolling, each time with something else going on.
func _rolls() -> void:
	var plain: Array = await _roll(func(): pass)
	t.eq("(d) the same roll twice is the same", await _roll(func(): pass), plain)
	_open_again()
	t.eq("(d) a lock leaves the roll alone", await _roll(func(): _game.run.add_part(_second, "guard")), plain)
	t.check("(d) it did close", _closed == [PAIR] and _build.pair_seat.charged())
	t.eq("(d) so does the big wave", await _roll(func(): _game.events.enemy_struck.emit(_target, "ram", 9.0)), plain)
	t.check("(d) it did run", not _build.pair_seat.charged())
	t.check("(d) planted: one hundredth less speed is seen", await _roll(func():
		_player.reset_to(_player.ball_position(), _player.state.velocity * 0.99)) != plain)


func _roll(what: Callable) -> Array:
	_player.reset_to(_on_shelf(0.0, 20.0, 1.1), Vector3(9.0, 0.0, 0.0))
	await _sim(0.2)
	what.call()
	await _sim(1.0)
	return [_player.ball_position().snappedf(0.01), _player.state.velocity.snappedf(0.01)]


# What Continue would read back from the disk.
func _saved() -> Dictionary:
	return JSON.parse_string(JSON.stringify(_game.run.to_now_doc(null)))


func _continue(saved: Dictionary) -> bool:
	var taken: bool = _game.run.take_up_now(saved)
	_build.recompute(true)
	return taken


func _once() -> void:
	var run = _game.run
	_target = _body(0.0)
	await _sim(0.3)
	_open_again()
	run.hunts_met.clear()
	var ahead := _saved()
	run.meet_guard(PAIR)
	run.add_part(_second, "guard")
	await _turn_home()
	var unspent := _saved()
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var first: Array = await _ram(_target.global_position)
	t.check("(e) the first wave is the big one", first[0] > BIG_M - 0.5, str(first[0]))
	var spent := _saved()
	run.remove_part(_first)
	_build.recompute()
	run.add_part(_first, "test")
	await _turn_home()
	t.eq("(e) paid away and bought back, it closes again and does not burn", [_closed, _build.pair_seat.charged()], [[PAIR, PAIR], false])
	var again: Array = await _ram(_target.global_position)
	t.check("(e) and its wave is an ordinary one", again[0] <= SMALL_M, str(again[0]))
	t.eq("(e) Continue before the big wave: it burns", [_continue(unspent), _build.pair_seat.charged()], [true, true])
	t.eq("(e) Continue after it: it does not", [_continue(spent), _build.pair_seat.charged()], [true, false])
	run.restore()
	_build.recompute(true)
	t.check("(e) the park begun again from before it: it burns", _build.pair_seat.charged())
	t.eq("(e) none of these closed the pair", _closed, [PAIR, PAIR])
	t.eq("(e) Continue knows whether the guard is behind", [ahead, unspent].map(func(saved):
		_continue(saved)
		return run.hunts_met.keys()), [[], [PAIR]])
	t.check("(e) the next entrance does not say so", not run.to_entrance_doc().has("hunts_met"))
	_target.queue_free()


func _runs() -> void:
	var waves = _build.waves
	var at := _on_shelf(0.0, -18.0, 1.5)
	waves.clear()
	waves.start(at, SMALL_M)
	var seen: Array = []
	var frames := 0
	while not waves.reaches().is_empty() and frames < 6000:
		seen.append(waves.reaches()[0])
		frames += 1
		await process_frame
	var outward := true
	for i in range(1, seen.size()):
		outward = outward and seen[i] >= seen[i - 1]
	t.check("(c) it runs outwards and ends", outward and seen.size() > 2 and frames < 6000, "%d frames" % frames)
	MotionPrefs.reduced_motion = true
	waves.start(at, SMALL_M)
	t.eq("(c) with reduced motion it stands at its edge", waves.reaches(), [SMALL_M])
	MotionPrefs.reduced_motion = false
	for i in 9:
		waves.start(at, SMALL_M)
	t.check("(c) many at once reuse the oldest", waves.reaches().size() < 9, str(waves.reaches().size()))
	waves.clear()
	t.eq("(c) cleared", waves.reaches(), [])
