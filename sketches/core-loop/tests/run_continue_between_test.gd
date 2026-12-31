extends SceneTree
# guards: src/core/flow.gd _take_up_charge _world_module _charge _entrance_doc
# guards: src/world/world.gd owed_picks
# guards: src/core/ultimate_meter.gd take_up
# smoke: timeout=300s (nine games are built one after the other: 161 s run alone in a cloud VM with four cores)

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# Between two parks there is no list of the park to continue from, only the run's own page: in a boss fight, in the
# seconds after the boss falls, and on arrival in the next park. What the run had earned by then comes back all the same:
# the upgrade the ball had no ground under it to take, and the charge of the big move.

const CHARGE := 64.0

var _t := T.new("run_continue_between_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_between_test")
	_run.call_deferred()


func _run() -> void:
	var kept := {}
	for at in ["", "arrival", "boss", "won"]:
		kept[at] = await _upgrades(at)
	for at in ["arrival", "boss", "won"]:
		_t.eq("closed at '%s': as many upgrades to choose as without closing" % at, kept[at], kept[""])
	await _charge()
	quit(_t.verdict())


# Plays from the last park of the first world into the next world and grows a class in the air on the way there. Closes the
# game at `at`, or never. Returns how many upgrades the run may choose once it rolls in the next world.
func _upgrades(at: String) -> int:
	_c = Continued.new(self, "run_continue_between_test")
	await _c.start(1, 1, 7)
	var last: int = _c.game.ctx.stages.last_of(1)
	_c.game.flow.enter_stage(last, Vector3(0.0, 0.0, 14.0), false)
	await _until(func() -> bool: return _c.game.player.state.grounded)
	var before: int = _c.game.player.tree.allowed
	_c.game.player.abilities.meter.refund(CHARGE)
	await _grow_in_the_air()
	_t.eq("'%s': the upgrade waits for the ground" % at, _c.game.player.tree.allowed, before)
	_c.game.run.landed = true
	_c.game.flow.save_cleared(Vector3(0.0, 6.0, 30.0))
	_c.game.flow.enter_boss(Vector3(0.0, 6.0, 30.0))
	await _c.ticks(2)
	_t.eq("'%s': the boss is met" % at, _c.game.flow.state_name(), "boss")
	if at == "boss":
		_t.check("'boss': Continue", await _c.again())
		_charged("'boss'")
	_c.game.events.boss_defeated.emit()
	await _c.ticks(5)
	_t.eq("'%s': the boss has fallen" % at, _c.game.flow.state_name(), "victory")
	if at == "won":
		_t.check("'won': Continue", await _c.again())
		_charged("'won'")
	await _until(func() -> bool: return _c.game.flow.state_name() == "stage")
	_t.eq("'%s': the next park" % at, _c.game.run.stage, last + 1)
	if at == "arrival":
		# Before the first page of the new park is written.
		_t.check("'arrival': Continue", await _c.again())
		_charged("'arrival'")
	await _c.ticks(2)
	await _until(func() -> bool: return _c.game.player.state.grounded)
	await _c.ticks(3)
	var allowed: int = _c.game.player.tree.allowed
	_t.check("'%s': the upgrade came" % at, allowed > before, "%d, before %d" % [allowed, before])
	_c.close()
	return allowed


func _grow_in_the_air() -> void:
	var game = _c.game
	var was: int = game.run.heft_class()
	game.player.reset_to(game.player.ball_position() + Vector3.UP * 30.0, Vector3.ZERO)
	await _c.ticks(3)
	for i in 1000:
		if game.run.heft_class() > was:
			return
		game.run.add_scrap(10, game.player.ball_position())


func _until(done: Callable) -> void:
	for i in 20 * Engine.physics_ticks_per_second:
		if done.call():
			return
		await physics_frame


# The big move charges over a whole park and more, and stays charged from park to park.
func _charge() -> void:
	_c = Continued.new(self, "run_continue_between_test")
	await _c.start(1, 1, 7)
	_c.game.player.abilities.meter.refund(CHARGE)
	_c.game.flow.keep_now()
	_t.check("in a park: Continue", await _c.again())
	_charged("in a park")
	_c.close()


func _charged(at: String) -> void:
	var held: float = _c.game.player.abilities.meter.value
	_t.check("%s the big move is as charged as before" % at, held >= CHARGE - 0.01, "%.1f of %.1f" % [held, CHARGE])
