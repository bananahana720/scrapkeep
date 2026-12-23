extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Cache := preload("res://src/world/cracked_cache.gd")

# A hit opens what is a gift. On the launch table, at 60, 90 and 120 Hz, a ball set coasting at a
# cache of the Dam, one up a line with no wall and the relic cache behind its wall:
#   touch    under the hit speed it stays shut;
#   hit      the lid flies, the ball keeps its speed, and no part is offered or given while the ball
#            is at speed, not even when it crosses a pedestal;
#   stopped  near the chest the parts come up, none chosen until the ball rolls onto one.
# Then a wall and its chest fall to one run, and the Flume's salvage lock, which gives and starts
# nothing but its spill, opens to a hit on a footing and not to a ride down its lane or along a lit channel.
# Planted faults, each must fail: "plant_deaf" raises the cache's hit speed out of reach, "plant_hurry" lifts the
# speed the offer waits under, "plant_wide" lets the whole drawn footing answer.
# Every wait is counted in physics frames; none reads the wall clock.

const RATES := [60, 90, 120]
const HIT_MPS := 14.0
const TOUCH_MPS := 4.0
const BREAK_MPS := 24.0
const BALL_Y := 1.05
const LOSS_MPS := 0.35

var _t := preload("res://tests/support/t.gd").new("ram_gift_test")
var _game
# A script error drops the rest of its part and nothing else: each part says it reached its end.
var _ran: Array = []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _planar() -> float:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z).length()


# A fresh stage with its caches shut.
func _fresh(id_start: String, stage := 1):
	_game.ctx.given.begin()
	_game.world.rescue.forget()
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _frames(Engine.physics_ticks_per_second)
	var found: Node3D = null
	for device in _game.ctx.root.get_node("Interact").devices:
		if is_instance_valid(device) and not device.is_queued_for_deletion() and String(device.id).begins_with(id_start) \
				and (found == null or _slope(device) < _slope(found)):
			found = device
	if found != null:
		if _t.plant_active("plant_deaf"):
			found.spec["hard"] = 1000.0
		if _t.plant_active("plant_hurry"):
			found.offer_below = 1000.0
	return found


# How far the ground strays from the chest's foot along the run at it. The tests take the levellest.
func _slope(cache) -> float:
	var face: Vector3 = cache.global_basis.z
	var into := Vector3(-face.x, 0.0, -face.z).normalized()
	var chest: Vector3 = cache.reach_point() - Vector3.UP
	var most := 0.0
	for run in [5.0, 3.0, 1.5, 0.0, -2.0]:
		var at: Vector3 = chest - into * run
		most = maxf(most, absf(_game.ctx.terrain.height(at.x, at.z) - chest.y))
	return most


func _place(at: Vector3, velocity: Vector3) -> void:
	_game.player.reset_to(at, velocity)
	_game.player.body().global_position = at


# Roll from `run` metres in front of the cache's chest, straight at it, for `seconds`.
func _roll(cache, speed: float, run: float, seconds: float) -> Dictionary:
	var face: Vector3 = cache.global_basis.z
	var into := Vector3(-face.x, 0.0, -face.z).normalized()
	var chest: Vector3 = cache.reach_point() - Vector3.UP
	var start := chest - into * run
	start.y = chest.y + BALL_Y
	_game.camera.snap(into)
	_place(start, into * speed)
	var speeds: Array = []
	var offered_at := -1.0
	for tick in int(Engine.physics_ticks_per_second * seconds):
		await physics_frame
		speeds.append(_planar())
		if offered_at < 0.0 and cache.offered():
			offered_at = _planar()
	return {"speeds": speeds, "into": into, "chest": chest, "offered_at": offered_at}


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	# One run's draw of line caches, the same every time.
	_game.ctx.run.run_seed_override = 4242
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_t.eq("a cache's cards wait for a ball under 6 m/s", Cache.OFFER_STOP_MPS, 6.0)

	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		var cache = await _fresh("vertical_line_perch")
		if cache == null:
			_t.check("the Dam stands a line's cache at %d Hz" % rate, false)
			continue
		var parts: int = _game.run.parts.size()

		await _roll(cache, TOUCH_MPS, 5.0, 1.6)
		_t.check("a touch at %d Hz leaves it shut" % rate, not cache.broken(), "state %d" % cache.state)

		var hit := await _roll(cache, HIT_MPS, 5.0, 0.7)
		_t.check("a hit at %d Hz opens it" % rate, cache.broken() and cache.find_child("Wreck", true, false) != null)
		_t.check("nothing is offered to the ball at speed at %d Hz" % rate, hit.offered_at < Cache.OFFER_STOP_MPS,
			"offered at %.1f m/s" % hit.offered_at)
		_t.eq("the hit chooses nothing at %d Hz" % rate, _game.run.parts.size(), parts)

		# Stopped beside the chest, clear of the pedestals: the parts come up.
		_place(hit.chest - hit.into * 5.0 + Vector3.UP * BALL_Y, Vector3.ZERO)
		await _frames(rate)
		_t.check("stopped near it at %d Hz the parts come up" % rate, cache.offered())
		_t.eq("and none is chosen at %d Hz" % rate, _game.run.parts.size(), parts)

		# Across a pedestal at speed, then onto it slowly.
		var spot: Vector3 = cache.to_global(Cache.PEDESTALS[1])
		var across := Vector3(cache.global_basis.x.x, 0.0, cache.global_basis.x.z).normalized()
		_place(Vector3(spot.x, hit.chest.y + BALL_Y, spot.z) - across * 3.0, across * HIT_MPS)
		await _frames(int(rate * 0.5))
		_t.eq("a ball crossing a pedestal at speed takes nothing at %d Hz" % rate, _game.run.parts.size(), parts)
		_place(Vector3(spot.x, hit.chest.y + BALL_Y, spot.z) - across * 3.0, across * 4.0)
		await _frames(rate * 2)
		_t.eq("rolling onto one slowly takes it at %d Hz" % rate, _game.run.parts.size(), parts + 1)

		# The chest is nothing to the ball's speed: the same run over a cache already emptied.
		cache = await _fresh("vertical_line_perch")
		var struck: Array = (await _roll(cache, HIT_MPS, 5.0, 0.5)).speeds
		cache = await _fresh("vertical_line_perch")
		cache.stand_spent()
		var empty: Array = (await _roll(cache, HIT_MPS, 5.0, 0.5)).speeds
		var lost := 0.0
		for i in mini(struck.size(), empty.size()):
			lost = maxf(lost, float(empty[i]) - float(struck[i]))
		_t.check("opening costs no speed at %d Hz" % rate, lost <= LOSS_MPS, "%.2f m/s" % lost)

		# The relic cache: one run takes the wall and the chest behind it.
		cache = await _fresh("relic_cache")
		if cache == null:
			_t.check("the Dam stands its relic cache at %d Hz" % rate, false)
			continue
		var through := await _roll(cache, BREAK_MPS, 16.0, 1.4)
		_t.check("one run takes wall and chest at %d Hz" % rate, cache.state == Cache.PICKING and through.offered_at < Cache.OFFER_STOP_MPS,
			"state %d, offered at %.1f m/s" % [cache.state, through.offered_at])
		_ran.append("caches %d Hz" % rate)

	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _lock(rate)

	_t.eq("every part ran to its end", _ran,
		["caches 60 Hz", "caches 90 Hz", "caches 120 Hz", "lock 60 Hz", "lock 90 Hz", "lock 120 Hz"])
	quit(_t.verdict())


# The arch has nothing solid: a ball at speed goes through a footing, and that is the hit.
func _lock(rate: int) -> void:
	var lock = await _fresh("penstock_salvage", 2)
	if lock == null:
		_t.check("the Flume stands its salvage lock at %d Hz" % rate, false)
		return
	if _t.plant_active("plant_wide"):
		lock.hit_from = 7.9
	for across: float in [0.0, -8.0, 8.0]:
		for speed: float in [HIT_MPS, BREAK_MPS]:
			await _pass(lock, across, speed)
			_t.check("a ride %.0f m from the middle at %d m/s and %d Hz leaves the lock shut" % [across, speed, rate], not lock.spent)
	await _pass(lock, 10.6, TOUCH_MPS)
	_t.check("a touch on a footing at %d Hz leaves it shut" % rate, not lock.spent)
	lock = await _fresh("penstock_salvage", 2)
	var struck: Array = await _pass(lock, 10.6, HIT_MPS)
	_t.check("a hit on a footing at %d Hz opens it" % rate, lock.spent)
	lock = await _fresh("penstock_salvage", 2)
	lock.stand_spent()
	var open: Array = await _pass(lock, 10.6, HIT_MPS)
	var lost := 0.0
	for i in mini(struck.size(), open.size()):
		lost = maxf(lost, float(open[i]) - float(struck[i]))
	_t.check("the lock costs the ball no speed at %d Hz" % rate, lost <= LOSS_MPS, "%.2f m/s" % lost)
	_ran.append("lock %d Hz" % rate)


# Through the arch `across` metres from its middle, from seven metres before it.
func _pass(lock, across: float, speed: float) -> Array:
	var into := Vector3(-lock.global_basis.z.x, 0.0, -lock.global_basis.z.z).normalized()
	var side := Vector3(lock.global_basis.x.x, 0.0, lock.global_basis.x.z).normalized()
	var start: Vector3 = lock.global_position + side * across - into * 7.0
	start.y = _game.ctx.terrain.height(start.x, start.z) + BALL_Y
	_game.camera.snap(into)
	_place(start, into * speed)
	var speeds: Array = []
	for tick in int(Engine.physics_ticks_per_second * (10.0 / speed)):
		await physics_frame
		speeds.append(_planar())
	return speeds
