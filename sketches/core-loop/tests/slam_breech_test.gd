extends SceneTree

const Intent := preload("res://src/movement/intent.gd")
const SlamBreech := preload("res://src/combat/slam_breech.gd")
const Tuning := preload("res://src/combat/slam_breech_tuning.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# The gun that the ball reloads (src/combat/slam_breech.gd), played with the real trigger at three tick rates.

const RATES := [60, 90, 120]
const HOLD_S := 0.95

var _t := T.new("slam_breech_test")


class Gun:
	var breech := SlamBreech.new(Tuning.new())
	var driver := WeaponDriver.new()
	var pattern: Resource = Weapons.base(Weapons.ARC_CASTER)
	var delta := 1.0 / 60.0
	var clock := 0.0
	var shots: Array = []
	var told: Array[String] = []
	var _held := false

	func _init(rate: int) -> void:
		delta = 1.0 / rate
		# Not `told` itself: a call that holds the gun would keep it alive after the test.
		var out := told
		breech.clacked.connect(func(): out.append("clack"))
		breech.cranked_shut.connect(func(): out.append("shut"))
		breech.unloaded.connect(func(): out.append("unload"))

	func tick(held: bool, grounded := true, other_weapon := false) -> Array:
		var intent := Intent.new()
		intent.fire_held = held
		intent.fire_pressed = held and not _held
		intent.fire_released = _held and not held
		_held = held
		var context := {}
		breech.tick(delta, grounded)
		clock += delta
		if other_weapon:
			breech.put_away()
			return []
		breech.before(delta, intent.fire_pressed, held, context, driver)
		var out := driver.step(delta, intent, Weapons.ARC_CASTER, pattern, pattern.rate, context)
		breech.after(out, driver)
		for shot: Dictionary in out:
			shots.append(shot)
		return out

	func run(seconds: float, held := false, grounded := true) -> Array:
		var from := shots.size()
		for i in roundi(seconds / delta):
			tick(held, grounded)
		return shots.slice(from)

	# A whole shot by hand. The breech hangs open after it.
	func shoot() -> Array:
		var out := run(HOLD_S, true)
		out.append_array(tick(false))
		return out

	func pull() -> Array:
		var out := tick(true)
		out.append_array(tick(false))
		return out

	func bolts(from: Array) -> Array:
		return from.filter(func(shot): return shot["kind"] == WeaponDriver.SHOT_CHARGED)


func _initialize() -> void:
	for rate: int in RATES:
		_check_open_and_crank(rate)
		_check_clack(rate)
		_check_slam(rate)
		_check_landing(rate)
		_check_quick_pulls(rate)
		_check_held_through(rate)
		_check_one_pull_one_shot(rate)
		_check_pulses(rate)
		_check_other_weapon(rate)
	_check_push()
	_check_without()
	quit(_t.verdict())


func _check_open_and_crank(rate: int) -> void:
	var gun := Gun.new(rate)
	gun.pull()
	_t.eq("%d Hz: a tap leaves the breech shut" % rate, gun.breech.state, SlamBreech.SHUT)
	gun.run(0.5)
	_t.eq("%d Hz: a whole charge is one bolt" % rate, gun.bolts(gun.shoot()).size(), 1)
	_t.eq("%d Hz: and throws the breech open" % rate, gun.breech.state, SlamBreech.OPEN)
	var from := gun.clock
	while gun.breech.state == SlamBreech.OPEN and gun.clock < from + 3.0:
		gun.tick(false)
	_t.near("%d Hz: it cranks itself shut in its time" % rate, gun.clock - from, gun.breech.tuning.crank_s, 1.1 / rate)
	_t.eq("%d Hz: then a pull is only a tap" % rate, gun.pull()[0]["kind"], WeaponDriver.SHOT_SPARK)


func _check_clack(rate: int) -> void:
	var gun := Gun.new(rate)
	gun.shoot()
	var from := gun.clock
	gun.run(0.2)
	_t.eq("%d Hz: a pull into the open breech fires nothing" % rate, gun.pull().size() + gun.pull().size(), 0)
	while gun.breech.state == SlamBreech.OPEN and gun.clock < from + 3.0:
		gun.tick(false)
	_t.near("%d Hz: two such pulls cost the wait once" % rate, gun.clock - from,
		gun.breech.tuning.crank_s + gun.breech.tuning.clack_s, 1.1 / rate)
	_t.eq("%d Hz: and clack once" % rate, gun.told.count("clack"), 1)
	gun = Gun.new(rate)
	gun.shoot()
	gun.run(gun.breech.tuning.crank_s - 0.05)
	gun.pull()
	_t.eq("%d Hz: a pull just before it shuts is kept" % rate, gun.run(0.1).size(), 1)
	_t.eq("%d Hz: and is no mistake" % rate, gun.told.count("clack"), 0)


func _check_slam(rate: int) -> void:
	var gun := Gun.new(rate)
	gun.breech.on_struck("ram")
	_t.eq("%d Hz: a ram loads a shut breech" % rate, gun.bolts(gun.pull()).size(), 1)
	gun = Gun.new(rate)
	gun.run(0.4, true)
	gun.breech.on_struck("ram")
	_t.eq("%d Hz: nothing fires while the trigger is held" % rate, gun.bolts(gun.run(0.1, true)).size(), 0)
	var home := gun.bolts(gun.tick(false))
	_t.check("%d Hz: a ram in the middle of a charge makes it whole" % rate,
		home.size() == 1 and is_equal_approx(float(home[0]["charge"]), 1.0) and int(home[0]["pierce_pass"]) == 1, str(home))
	gun = Gun.new(rate)
	gun.shoot()
	for i in 3:
		gun.run(0.35)
		gun.breech.on_struck("arc")
		_t.eq("%d Hz: a shot that hits does not shut it" % rate, gun.breech.state, SlamBreech.OPEN)
		gun.breech.on_struck("ram")
		_t.eq("%d Hz: a ram does" % rate, gun.breech.state, SlamBreech.LOADED)
		var bolts := gun.bolts(gun.pull())
		_t.eq("%d Hz: one pull is one whole bolt" % rate, bolts.size(), 1)
		_t.near("%d Hz: as strong as a full charge" % rate, float(bolts[0]["charge"]), 1.0)
		_t.eq("%d Hz: it goes on through one machine" % rate, int(bolts[0]["pierce_pass"]), 1)
		_t.eq("%d Hz: the row counts" % rate, gun.breech.row, i + 1)
		_t.eq("%d Hz: and the breech is open again" % rate, gun.breech.state, SlamBreech.OPEN)
	gun.run(0.3)
	gun.breech.on_struck("ram")
	gun.run(gun.breech.tuning.loaded_s + 0.05)
	_t.eq("%d Hz: a loaded shot does not wait for ever" % rate, gun.told.count("unload"), 1)
	_t.eq("%d Hz: and leaves nothing behind" % rate, gun.pull()[0]["kind"], WeaponDriver.SHOT_SPARK)


func _check_landing(rate: int) -> void:
	for row: Array in [[1.0, SlamBreech.SHUT], [1.25, SlamBreech.LOADED]]:
		var gun := Gun.new(rate)
		gun.shoot()
		gun.run(row[0], false, false)
		gun.tick(false)
		gun.breech.on_landed()
		_t.eq("%d Hz: a landing after %.1f s leaves it %s" % [rate, row[0], row[1]], gun.breech.state, row[1])


func _check_quick_pulls(rate: int) -> void:
	for wait: float in [0.0, 0.05, 0.1, 0.2]:
		var gun := Gun.new(rate)
		gun.pull()
		gun.breech.on_struck("ram")
		gun.run(wait)
		_t.eq("%d Hz: a ram just after a tap fires at the next pull, %.2f s on" % [rate, wait], gun.bolts(gun.pull()).size(), 1)
		gun.breech.on_struck("ram")
		gun.run(wait)
		_t.eq("%d Hz: and so does the next ram, %.2f s on" % [rate, wait], gun.bolts(gun.pull()).size(), 1)


func _check_held_through(rate: int) -> void:
	var gun := Gun.new(rate)
	gun.shoot()
	gun.run(0.3)
	gun.run(gun.breech.tuning.crank_s + gun.breech.tuning.clack_s - 0.25 + HOLD_S, true)
	_t.eq("%d Hz: a trigger held until it shuts begins to charge" % rate, gun.bolts(gun.tick(false)).size(), 1)
	gun = Gun.new(rate)
	gun.shoot()
	gun.run(0.3)
	gun.run(0.2, true)
	gun.breech.on_struck("ram")
	_t.eq("%d Hz: held through a ram" % rate, gun.breech.state, SlamBreech.LOADED)
	var bolts := gun.bolts(gun.run(0.1, true))
	bolts.append_array(gun.bolts(gun.tick(false)))
	_t.eq("%d Hz: the loaded shot still goes off, once" % rate, bolts.size(), 1)


func _check_one_pull_one_shot(rate: int) -> void:
	var gun := Gun.new(rate)
	gun.tick(false)
	gun.breech.on_struck("ram")
	var bolts := gun.bolts(gun.run(0.05, true))
	for i in 10:
		gun.breech.on_struck("ram")
		bolts.append_array(gun.bolts(gun.run(0.1, true)))
	_t.eq("%d Hz: a finger that stays down through ten rams fires once" % rate, bolts.size(), 1)
	gun = Gun.new(rate)
	gun.shoot()
	gun.run(gun.breech.tuning.crank_s - 0.08)
	gun.pull()
	gun.breech.on_struck("ram")
	_t.eq("%d Hz: a pull just before a ram is kept" % rate, gun.bolts(gun.run(0.05)).size(), 1)
	gun = Gun.new(rate)
	gun.shoot()
	gun.run(0.3)
	gun.run(0.1, true)
	for i in rate * 2:
		gun.tick(true, true, true)
	_t.eq("%d Hz: a trigger held through another weapon fires nothing by itself" % rate, gun.run(0.1, true).size(), 0)


func _check_pulses(rate: int) -> void:
	var gun := Gun.new(rate)
	gun.pattern = gun.pattern.duplicate()
	gun.pattern.charge_pulses = 6
	gun.pattern.charge_pulse_span_s = 0.5
	gun.breech.on_struck("ram")
	var opened: Array[int] = [0]
	gun.breech.opened.connect(func(_charge, _slammed, _row): opened[0] += 1)
	gun.pull()
	gun.run(0.1)
	gun.breech.on_struck("ram")
	var rest := gun.bolts(gun.run(0.6))
	_t.eq("%d Hz: a shot in six parts opens it once" % rate, opened[0], 1)
	_t.eq("%d Hz: its later parts leave a new load alone" % rate, gun.breech.state, SlamBreech.LOADED)
	_t.check("%d Hz: and go through as many machines" % rate,
		not rest.is_empty() and rest.all(func(shot): return int(shot["pierce_pass"]) == 1), str(rest.size()))


func _check_other_weapon(rate: int) -> void:
	var gun := Gun.new(rate)
	gun.shoot()
	for i in roundi((gun.breech.tuning.crank_s + 0.1) / gun.delta):
		gun.tick(false, true, true)
	_t.eq("%d Hz: it cranks on while another weapon is in hand" % rate, gun.breech.state, SlamBreech.SHUT)


func _check_push() -> void:
	var breech := SlamBreech.new(Tuning.new())
	var going := Vector3(0.0, 0.0, 30.0)
	_t.near("a full shot straight behind pushes on whole", breech.push(1.0, Vector3.FORWARD, going, Vector3.ZERO), breech.tuning.push_on)
	_t.eq("one to the side does nothing", breech.push(1.0, Vector3.RIGHT, going, Vector3.ZERO), 0.0)
	_t.eq("one ahead does nothing", breech.push(1.0, Vector3.BACK, going, Vector3.ZERO), 0.0)
	_t.eq("a ball that stands is not moved", breech.push(1.0, Vector3.FORWARD, Vector3.ZERO, Vector3.ZERO), 0.0)
	_t.near("steering along keeps it", breech.push(1.0, Vector3.FORWARD, going, Vector3.BACK), breech.tuning.push_on)
	_t.eq("steering back stops it", breech.push(1.0, Vector3.FORWARD, going, Vector3.FORWARD), 0.0)
	_t.eq("steering across stops it", breech.push(1.0, Vector3.FORWARD, going, Vector3.RIGHT), 0.0)


func _check_without() -> void:
	var driver := WeaponDriver.new()
	_t.eq("a gun without one says so", driver.state_snapshot()["breech"], SlamBreech.OFF)
