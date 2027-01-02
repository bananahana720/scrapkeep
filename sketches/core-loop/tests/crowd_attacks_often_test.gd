# smoke: fixed-fps=90 timeout=600s
extends SceneTree
# guards: src/combat/horde_soa.gd _rerank_roster

# Round a ball that stands, each blow is booked for one time (combat/landing_book.gd) and may run a twentieth of a second
# late. In a crowd a machine that decides only now and then misses it and holds up all behind it. Burrowers show that one
# with a blow booked takes whole steps; how often they strike turns on the dice. Gyro jammers show it in how often they do.
# A line cutter throws at a ball only while it is off the ground, so one that has rested watches for that in every step.
# PLANT --plant-queue -> [a machine with a blow booked takes whole steps], [twelve round a standing ball strike often enough]
# PLANT --plant-cutter -> [twelve line cutters strike a standing ball often enough]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const SOA := "res://src/combat/horde_soa.gd"
const CUTTER := "res://src/combat/line_cutter.gd"
const MANY := 12
const BOOK_S := 8.0
const COUNT_S := 15.0
const COUNTED := "gyro_jammer"
# In the middle between what they gave with the fault, 11 at most, and without it, 17 at least.
const LEAST := 14
const CUTTERS_S := 15.0
# In the middle between what line cutters gave without their own watch, 6 at most, and with it, 10 at least.
const CUTTERS_LEAST := 8
const ROLLS_MPS := 9.0
# So far it may drift before it is set down again. Set down in every step it never lands, and then nobody digs for it.
const DRIFT_M := 1.5
# The roster ranks them anew every ten steps at most, so one newly booked may still be in the middle rank that long.
const MOST_STEPS := 12

var _t := T.new("crowd_attacks_often_test")
var _game: Game
var _strikes := 0
var _crew: Array[Enemy] = []
# For each, the steps in a row it has had a blow booked and was not in the near rank.
var _slow_for := {}
var _booked := 0
var _middle := 0
var _longest := 0


@warning_ignore_start("integer_division", "unsafe_method_access", "unsafe_property_access")
func _initialize() -> void:
	if T.plant_active("--plant-queue") and not _plant(SOA, " or AttackBudget.is_next(eb)", ""):
		return
	if T.plant_active("--plant-cutter") and not _plant(CUTTER, "return super() or (target != null and phase == Phase.ROAM and _rest <= 0.0 and super._wants_attack(_flat_to_ball()))", "return super()"):
		return
	_run.call_deferred()


func _plant(path: String, line: String, instead: String) -> bool:
	var script: GDScript = load(path)
	if not _t.check("the planted line is there", script.source_code.contains(line)):
		quit(_t.verdict())
		return false
	script.source_code = script.source_code.replace(line, instead)
	var _reloaded: Error = script.reload()
	return true


# Another number is another place for each of them and another turn of the dice: "--seed=2".
func _turn() -> int:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--seed="):
			return int(word.get_slice("=", 1))
	return 1


func _run() -> void:
	await _round("burrower", BOOK_S, true)
	var _whole: bool = _t.check("a machine with a blow booked takes whole steps", _booked > 0 and _longest <= MOST_STEPS,
		"%d steps with a blow booked and no warning yet, %d of them in the middle rank, %d in a row at most, want %d" % [
			_booked, _middle, _longest, MOST_STEPS])
	# A new game, so that nothing of the burrowers' round is left in the book of blows.
	_game.free()
	_strikes = 0
	await _round(COUNTED, COUNT_S, false)
	var _often: bool = _t.check("twelve round a standing ball strike often enough", _strikes >= LEAST,
		"%d strikes of %d %ss in %.0f s, at least %d wanted" % [_strikes, MANY, COUNTED, COUNT_S, LEAST])
	_game.free()
	_strikes = 0
	await _round("line_cutter", CUTTERS_S, false)
	var _cut: bool = _t.check("twelve line cutters strike a standing ball often enough", _strikes >= CUTTERS_LEAST,
		"%d strikes of %d line cutters in %.0f s, at least %d wanted" % [_strikes, MANY, CUTTERS_S, CUTTERS_LEAST])
	_game.free()
	quit(_t.verdict())


# Twelve of a kind round a ball at rest for so long.
func _round(kind: String, seconds: float, books: bool) -> void:
	seed(_turn())
	_game = Game.new()
	_game.test_mode = true
	# A run that nobody plays has no peace at its start.
	_game.bot_driven = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, _game.ctx.terrain.entry_heading(1) * ROLLS_MPS, false)
	while not _game.player.state.grounded or _game.player.planar_velocity().length() < 2.0:
		await physics_frame
	_game.world.director.paused = true
	# Without its Warden a park counts as won, and then nobody strikes.
	for enemy: Node in get_nodes_in_group("enemy"):
		if enemy.kind != "warden":
			enemy.free()
	var at: Vector3 = _game.player.ball_position()
	_crew.clear()
	for i in MANY:
		var spot := at + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / MANY + 0.3 * _turn()) * (9.0 + 2.0 * (i % 3))
		var enemy: Enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(spot.x, spot.z, 1.6))
		enemy.hp = 1000000.0
		var _joined: int = enemy.attack_phase.connect(_told)
		_crew.append(enemy)
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if i == 0 or _game.player.ball_position().distance_to(at) > DRIFT_M:
			_game.player.reset_to(at, Vector3.ZERO)
		await physics_frame
		AttackBudget.end_peace()
		_game.run.hp = _game.run.max_hp
		if books:
			_look()


func _look() -> void:
	for enemy: Enemy in _crew:
		var waits: bool = LandingBook.has_booked(enemy) and not enemy.is_telegraphing()
		if waits:
			_booked += 1
		if not waits or enemy.lod_tier == Enemy.LodTier.NEAR:
			_slow_for[enemy] = 0
			continue
		_middle += 1
		_slow_for[enemy] = int(_slow_for.get(enemy, 0)) + 1
		_longest = maxi(_longest, _slow_for[enemy])


func _told(facts: Dictionary) -> void:
	if facts.phase == Enemy.PHASE_STRIKE:
		_strikes += 1
