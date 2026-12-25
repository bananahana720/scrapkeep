# smoke: timeout=200s fixed-fps=360
extends SceneTree

# A machine of a crowd decides only every few ticks. One that has a blow booked on a slow ball starts in time
# all the same, alone and in a pack, near and in the middle distance, at 60, 90 and 120 physics ticks a second:
#   in time   it starts no later than a booking forgives, and its booking never moves
#   smooth    it walks one tick's way on every tick, also where it changes to every tick and back
#   few       it steps every tick only from its last pause before the start, and one without a booking never does
# Planted fault, which must fail: --plant-old-rate keeps everybody at the slow rate.

const Enemy := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const PackMind := preload("res://src/combat/pack_mind.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const EACH := 6
const PACE := 3.0
const LEAD_S := 0.9
const WATCH_S := 2.6
# Behind the first eight a near machine decides every ten ticks.
const RANK := 12
const NEAR_PAUSE_TICKS := 10


class Striker:
	extends Enemy
	var attack_range := 20.0
	var books := true
	var booked := INF
	var late := INF

	func start(player, stand: Node3D) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		add_child(shape)
		_setup_common(player, null, stand, func(): return true)

	func strike_point() -> Vector3:
		return target.ball_position()

	func telegraph() -> Node3D:
		return null

	func _needs_active_physics() -> bool:
		return false if T.plant_active("--plant-old-rate") else super._needs_active_physics()

	func _physics_process(delta: float) -> void:
		var dt := should_step_lod(delta)
		if dt <= 0.0:
			return
		_move(dt, Vector3.RIGHT * PACE)
		if not books or late != INF:
			return
		var goes := AttackBudget.ask(self, LEAD_S)
		if booked == INF and not LandingBook.entry_of(self).is_empty():
			booked = LandingBook.entry_of(self).tick
		if goes:
			late = LandingBook.now() + LandingBook.ticks(LEAD_S) - booked
			AttackBudget.forget(self)


var _t := T.new("booked_steps_test")


func _initialize() -> void:
	_run.call_deferred()


func ball_position() -> Vector3:
	return Vector3(0.0, 4.0, -6.0)


func planar_velocity() -> Vector3:
	return Vector3.ZERO


func _run() -> void:
	var stand := Node3D.new()
	root.add_child(stand)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	stand.add_child(ground)
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for tier in [Enemy.LodTier.NEAR, Enemy.LodTier.MID]:
			for pack in [-1, 3]:
				await _strike(stand, hz, tier, pack)
	quit(_t.verdict())


func _strike(stand: Node3D, hz: int, tier: int, pack: int) -> void:
	var dt := 1.0 / hz
	var latest := -INF
	var started := 0
	var moved := 0
	var off := 0.0
	var most := 0
	var changes := 0
	var idle := 0
	for n in EACH:
		AttackBudget.reset_tree(self)
		# The same strides for every start.
		var striker := Striker.new()
		var other := Striker.new()
		other.books = false
		for unit in [striker, other]:
			unit.position = Vector3(-4.0, 0.51, 4.0 if unit == striker else 8.0)
			unit.start(self, stand)
			stand.add_child(unit)
			unit.set_meta(AttackBudget.PACK_META, pack)
		for tick in 10:
			LandingBook.watch(ball_position(), 0.0, false, 1)
			await physics_frame
		for unit in [striker, other]:
			unit.set_lod_tier(tier)
			unit.set_lod_horde_context(RANK, true)
		var full := 0
		var was := false
		var from := INF
		var x: Array = [INF, INF]
		for tick in int(WATCH_S * hz):
			await physics_frame
			LandingBook.watch(ball_position(), 0.0, false, 1)
			for i in 2:
				var unit: Striker = [striker, other][i]
				# The first stretch goes by with it falling into step.
				if x[i] != INF and tick > hz / 4:
					off = maxf(off, absf(unit.position.x - x[i] - PACE * dt))
				x[i] = unit.position.x
				if tier == Enemy.LodTier.NEAR:
					unit.step_near_due(dt, Engine.get_physics_frames())
				else:
					unit.step_lod_due(dt, Engine.get_physics_frames())
			var entry := LandingBook.entry_of(striker)
			moved += int(not entry.is_empty() and from != INF and entry.tick != from)
			from = entry.tick if not entry.is_empty() else INF
			full += int(striker.is_physics_processing() and tick > hz / 4)
			idle += int(other.is_physics_processing() and tick > hz / 4)
			changes += int(was != striker.is_physics_processing() and tick > hz / 4)
			was = striker.is_physics_processing()
		started += int(striker.late != INF)
		latest = maxf(latest, striker.late if striker.late != INF else -INF)
		most = maxi(most, full)
		striker.free()
		other.free()
	var label := "%d Hz, %s, %s" % [hz, "near" if tier == Enemy.LodTier.NEAR else "middle", "alone" if pack < 0 else "in a pack"]
	_t.eq(label + ": everybody strikes", started, EACH)
	_t.check(label + ": in time", latest <= LandingBook.ticks(LandingBook.LATE_S) and moved == 0, "%.0f ticks late at most, %d bookings moved" % [latest, moved])
	_t.check(label + ": one tick's way on every tick", off < 0.002, "%.4f m off at most" % off)
	var allowed := Enemy.LONGEST_PAUSE_TICKS + NEAR_PAUSE_TICKS + int(LandingBook.ticks(PackMind.DECIDE_S) + LandingBook.ticks(LandingBook.LATE_S)) + 2
	_t.check(label + ": every tick only round its start", most <= allowed and changes == EACH * 2, "%d ticks at most, %d changes" % [most, changes])
	_t.eq(label + ": one without a booking keeps the slow rate", idle, 0)
