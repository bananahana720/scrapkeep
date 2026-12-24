extends SceneTree
# In the charge the ship is often far off or behind the ball. His furnace gives him away: it breathes soot over the
# hull, quicker and quicker until he goes, the breath is heard from where he is, and on the run the soot hangs along
# the way he came. All of it stays where it was let go.
# PLANT --plant-even-breath -> [90 Hz his breath quickens before he goes]
# PLANT --plant-bare-run -> [90 Hz the run leaves soot all along the way he came]
# PLANT --plant-lost-box -> [90 Hz the smoke is drawn wherever the bowl is]
# PLANT --plant-sound-elsewhere -> [90 Hz his breath is heard from the ship]
# PLANT --plant-cold-furnace -> [90 Hz he breathes while he stands and waits]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Smoke := preload("res://src/presentation/brindle_smoke.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_smoke_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _breath(hz)
		_charge(hz)
	Engine.physics_ticks_per_second = original
	MotionPrefs.reset_for_tests()
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == 90 and T.plant_active(flag)


# The smoke alone.
func _breath(hz: int) -> void:
	var smoke := Smoke.new()
	root.add_child(smoke)
	await physics_frame
	var says := "%d Hz" % hz
	var counts := []
	for effort: float in [0.0, 0.5, 1.0]:
		var before := smoke.breaths
		for i in 3 * hz:
			smoke.breathe(1.0 / hz, Vector3.UP * 10.0, effort)
		counts.append(smoke.breaths - before)
	_t.check("%s more effort, more breaths" % says, counts[0] >= 8 and counts[1] > counts[0] and counts[2] >= 3 * counts[0], str(counts))
	MotionPrefs.reduced_motion = true
	var calm := smoke.breaths
	for i in 3 * hz:
		smoke.breathe(1.0 / hz, Vector3.UP * 10.0, 1.0)
	_t.check("%s with reduced motion he still smokes, at one even pace" % says, absi(smoke.breaths - calm - counts[0]) <= 1, "%d breaths" % (smoke.breaths - calm))
	MotionPrefs.reduced_motion = false
	smoke.free()


func _charge(hz: int) -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	_boss.jump_to_phase(3)
	var says := "%d Hz" % hz
	var smoke = _boss.works.smoke()
	var dt := 1.0 / hz
	var early := 0
	var late := 0
	var way := PackedVector3Array()
	var run_from := -1
	var far_voice := 0.0
	var stood := 0
	for i in 12 * hz:
		var had: int = smoke.breaths
		_boss._physics_process(dt)
		var made: int = smoke.breaths - had
		var lane = _lane()
		if _boss.charging():
			if run_from < 0:
				run_from = smoke.let_go
			way.append(_boss.ship.global_position)
		elif run_from >= 0:
			break
		elif lane == null:
			stood += made
		elif lane.age < lane.warn_seconds * 0.5:
			early += made
		else:
			late += made
		if made > 0:
			far_voice = maxf(far_voice, _flat(smoke.heard_from()).distance_to(_flat(_boss.ship.global_position)))
	if _planted(hz, "--plant-cold-furnace"):
		stood = 0
	_t.check("%s he breathes while he stands and waits" % says, stood >= 2, "%d breaths" % stood)
	if _planted(hz, "--plant-even-breath"):
		late = early
	_t.check("%s his breath quickens before he goes" % says, early >= 2 and late >= early * 1.3, "%d breaths, then %d" % [early, late])
	if _planted(hz, "--plant-sound-elsewhere"):
		far_voice += 40.0
	_t.check("%s his breath is heard from the ship" % says, far_voice < 8.0, "%.1f m off at most" % far_voice)
	var puffs: PackedVector3Array = smoke.trail(smoke.let_go - run_from) if run_from >= 0 else PackedVector3Array()
	if _planted(hz, "--plant-bare-run"):
		puffs = puffs.slice(puffs.size() / 2)
	var drawn := true
	for puff in puffs:
		drawn = drawn and smoke.covers(puff)
	if _planted(hz, "--plant-lost-box"):
		smoke.settle(smoke.global_position + Vector3.RIGHT * 200.0)
		drawn = not puffs.is_empty() and smoke.covers(puffs[0])
	_t.check("%s the smoke is drawn wherever the bowl is" % says, drawn and not puffs.is_empty())
	var gap := 0.0
	for at in way:
		var nearest := INF
		for puff in puffs:
			nearest = minf(nearest, _flat(puff).distance_to(_flat(at)))
		gap = maxf(gap, nearest)
	_t.check("%s the run leaves soot all along the way he came" % says, way.size() > 0.4 * hz and gap < 6.0,
		"%d puffs over %.0f m, the barest place %.1f m from one" % [puffs.size(), way[0].distance_to(way[-1]) if not way.is_empty() else 0.0, gap])


func _flat(at: Vector3) -> Vector3:
	return Vector3(at.x, 0.0, at.z)


func _lane():
	for h in _boss.hazards:
		if is_instance_valid(h) and h.attack_id == "charge" and not h.is_done():
			return h
	return null
