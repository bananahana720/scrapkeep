# smoke: timeout=300s fixed-fps=90 args=--table=park
extends SceneTree

# A beaten Warden makes the ball heavy: at least four fifths of what the next park is made for, once a park, a moment
# after its fall and without a change to the roll. Continue gives nothing twice and loses nothing, and neither does a park
# begun again. Loose scrap counts whole until the ball weighs 2 and leaves about a third of its weight from there, a job pays in parts, and only a job without a part to give pays its scrap.

const Continued := preload("res://tests/support/continued_run.gd")
const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const Run := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")
const WAIT_S := 1.5
const ROLL := Vector3(0.0, 0.0, 14.0)

var _t := T.new("warden_weight_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "warden_weight_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(2)
	await _closed_and_opened()
	_scrap(_c.game.run)
	await _parks()
	await _begun_again()
	_jobs()
	await _boss()
	_c.close()
	quit(_t.verdict())


func _scrap(run) -> void:
	run.mass = 0.0
	var light: float = run.heft()
	run.add_scrap(90, Vector3.ZERO)
	_t.check("on a light ball scrap counts whole", light < 1.7 and absf(run.mass - 90.0) < 0.01, "%.2f at %.2f" % [run.mass, light])
	run.mass = 0.0
	run.lift_weight(1.9)
	run.add_scrap(145, Vector3.ZERO)
	_t.check("across the line the rest counts a third", absf(run.heft() - 2.0 - 35.0 / 450.0) < 0.001, "%.3f" % run.heft())
	var mass: float = run.mass
	var scrap: int = run.scrap
	run.add_scrap(100, Vector3.ZERO)
	_t.eq("100 pieces of scrap are counted", run.scrap - scrap, 100)
	_t.check("and leave about a third of their weight", absf(run.mass - mass - 35.0) < 0.01, "%.2f" % (run.mass - mass))
	mass = run.mass
	run.add_scrap(100, Vector3.ZERO, 1.0)
	_t.check("what was the ball's own comes back whole", absf(run.mass - mass - 100.0) < 0.01, "%.2f" % (run.mass - mass))
	run.mass = 0.0


func _parks() -> void:
	var game = _c.game
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterHeft.PATH)).entrances
	for park in range(1, 7):
		game.flow.enter_stage(park, Vector3.ZERO, false)
		await _c.ticks(2)
		var before: float = game.run.heft()
		var rings := [0]
		var seen := func(_heft: float): rings[0] += 1
		game.events.weight_lifted.connect(seen)
		game.flow.unseal()
		_t.check("park %d: nothing yet while the Warden falls" % park, is_equal_approx(game.run.heft(), before))
		await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))
		if park == 6:
			_t.check("the last Warden adds nothing", rings[0] == 0 and game.run.heft() <= before, "%.2f" % game.run.heft())
		else:
			var least: float = 0.8 * float(plan[str(park + 1)])
			# Rolling wears a little off again.
			_t.check("park %d: then the ball has four fifths of the next park's weight" % park, absf(game.run.heft() - least) < 0.02, "%.2f, planned %.2f" % [game.run.heft(), least])
			_t.eq("park %d: seen once" % park, rings[0], 1)
			game.flow.unseal()
			await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))
			_t.eq("park %d: and never twice" % park, rings[0], 1)
		game.events.weight_lifted.disconnect(seen)
	# Whoever is heavier already stays so, and a step leaves the roll alone.
	var run = game.run
	run.mass = 9000.0
	run.lift_weight(3.0)
	_t.check("a heavier ball stays as it is", is_equal_approx(run.mass, 9000.0))
	run.mass = 0.0
	game.player.reset_to(game.player.shown_position() + Vector3.UP * 30.0, ROLL)
	await _c.ticks(2)
	var speed: Vector3 = game.player.planar_velocity()
	run.lift_weight(20.0)
	await _c.ticks(1)
	_t.check("the step does not change the roll", game.player.planar_velocity().distance_to(speed) < 0.1 and run.heft() > 19.9, "%v then %v" % [speed, game.player.planar_velocity()])


# The park begun again in the moment between the fall and the step: the Warden stands, so nothing comes, and its real fall
# still gives the weight.
func _begun_again() -> void:
	var game = _c.game
	game.run.mass = 0.0
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _c.ticks(2)
	var before: float = game.run.heft()
	game.flow.unseal()
	await _c.ticks(int(0.33 * Engine.physics_ticks_per_second))
	game.flow.retry_stage()
	await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))
	_t.check("begun again before the step: nothing comes", absf(game.run.heft() - before) < 0.02, "%.2f, was %.2f" % [game.run.heft(), before])
	game.flow.unseal()
	await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))
	var least := MonsterHeft.after_warden(1)
	_t.check("and the next fall gives it", absf(game.run.heft() - least) < 0.02, "%.2f of %.2f" % [game.run.heft(), least])


# Closed in the moment between the fall and the step, and closed after the step with some of the weight lost again.
func _closed_and_opened() -> void:
	var game = _c.game
	game.flow.unseal()
	await _c.ticks(2)
	game.flow.keep_now()
	_t.check("closed before the step: Continue", await _c.again())
	game = _c.game
	await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))
	var least := MonsterHeft.after_warden(2)
	_t.check("the step still comes", absf(game.run.heft() - least) < 0.02, "%.2f of %.2f" % [game.run.heft(), least])
	game.run.lose_scrap(1000, Vector3.ZERO, "test")
	var left: float = game.run.heft()
	game.flow.keep_now()
	_t.check("closed after the step: Continue", await _c.again())
	game = _c.game
	await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))
	_t.check("no second gift", absf(game.run.heft() - left) < 0.02 and left < least - 2.0, "%.2f, was %.2f" % [game.run.heft(), left])


# The world's boss strips the ball again. Once he is down it is as heavy as after the Warden, also after Continue.
func _boss() -> void:
	_c.close()
	await _c.start(2)
	var game = _c.game
	game.events.stage_cleared.emit(2)
	game.run.landed = true
	game.flow.enter_boss(Vector3.ZERO)
	await _c.ticks(2)
	game.run.mass = 0.0
	game.events.boss_defeated.emit()
	var least := MonsterHeft.after_warden(2)
	_t.check("the world's boss is down: heavy again", absf(game.run.heft() - least) < 0.02, "%.2f of %.2f" % [game.run.heft(), least])
	await _c.ticks(2)
	var goes_on: bool = await _c.again()
	_t.check("closed after the boss: Continue", goes_on, "%s %s" % [_c.game.flow.saved_run_cause, _c.game.flow.saved_run_why])
	game = _c.game
	await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))
	_t.check("and into the next world with it", game.run.stage == 3 and absf(game.run.heft() - least) < 0.05, "park %d, %.2f of %.2f" % [game.run.stage, game.run.heft(), least])


func _jobs() -> void:
	var game = _c.game
	var run = game.run
	var jobs = game.world.activities
	var site = jobs.Site.new()
	site.rule = {"pay": {"scrap": 180, "cogs": 240}}
	site.pickup_part = "boost_coil"
	var before := [run.scrap, run.cogs]
	jobs.pay_scrap(site, Vector3.ZERO)
	_t.eq("a job that gave a part pays cogs and no scrap", [run.scrap - before[0], run.cogs - before[1]], [0, 240])
	site.pickup_part = ""
	before = [run.scrap, run.cogs]
	jobs.pay_scrap(site, Vector3.ZERO)
	_t.eq("a job with no part left pays its scrap too", [run.scrap - before[0], run.cogs - before[1]], [180, 240])
	site.free()
