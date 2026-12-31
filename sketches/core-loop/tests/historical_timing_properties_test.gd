# smoke: solo timeout=60s
extends SceneTree

const T := preload("res://tests/support/t.gd")
const SwarmDriver := preload("res://tests/support/hive_hoist.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const HOLDS := [0.0, 0.02, 0.09]
const RATES := [60, 90, 120]


class Target:
	var kit = null
	# The Warden turns its lift by the ball's own roll, so a target has a velocity like the player's.
	var state := BallState.new()
	var lifts := 0

	func height(_x: float, _z: float) -> float:
		return 0.0

	func ball_position() -> Vector3:
		return Vector3.UP

	func crowd_control(_source: String, _force: Vector3) -> void:
		lifts += 1

	func in_play() -> bool:
		return true


class HoldClock extends "res://src/game.gd":
	func step_holds(dt: float) -> void:
		_step_frozen_targets(dt)


# Release during a real tree pass, before the Warden's normal physics slot.
class ReleaseArena extends Node3D:
	var clock := HoldClock.new()
	var ticks := 0

	func _physics_process(dt: float) -> void:
		ticks += 1
		clock.step_holds(dt)


class CounterClock extends "res://src/combat/counter.gd":
	func step_live(dt: float) -> void:
		_step_timers(dt)


class WardenClock extends "res://src/combat/warden.gd":
	func prepare_clock(arena: Node3D, sample: RefCounted) -> void:
		kind = "warden"
		_posture = BossPosture.new()
		_discharge = CoreDischarge.new(family)
		add_child(_discharge)
		_load_ring = CoreLoadRing.new()
		add_child(_load_ring)
		target = sample
		terrain = sample
		world_root = arena
		set_process(false)
		set_physics_process(false)

	func charge() -> void:
		_step_pulse(cycle_now(), true)

	func release_hoist() -> void:
		family = Roster.SWARM
		mounting = "headframe"
		set_mount_driver(SwarmDriver.new())
		_step_mounting(6.5)
		apply_posture_hit({"gain": 100.0})

	func step_live(dt: float) -> void:
		_physics_process(dt)


var _t := T.new("historical_timing_properties_test")
var _pulse_cases := 0
var _handoffs := 0
var _samples := 0
var _releases := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		_pulse_edges(hz)
		await _handoff(hz)
		for landmark in [false, true]:
			for open_core in [false, true]:
				await _tree_release(hz, landmark, open_core)
	Engine.physics_ticks_per_second = original
	_t.eq("Every warning edge was exercised", _pulse_cases, 9)
	_t.eq("All rates and hold lengths completed", _handoffs, 9)
	_t.eq("Every hold and release tick was observed", _samples, 3 * (75 + 113 + 150))
	_t.eq("All live Warden releases completed", _releases, RATES.size() * 2 * 2 * 2)
	quit(_t.verdict())


func _pulse_edges(hz: int) -> void:
	var dt := 1.0 / hz
	for margin in [-0.0000005, 0.0, 0.0000005]:
		var arena := Node3D.new()
		root.add_child(arena)
		var ball := Target.new()
		var w := WardenClock.new()
		arena.add_child(w)
		w.prepare_clock(arena, ball)
		var hits := [0]
		w.hit_player.connect(func(_amount: float, _push: Vector3): hits[0] += 1)
		w.charge()
		var duration := WardenClock.pulse_telegraph(w.stage)
		w.sync_charge_elapsed(duration - dt + margin)
		var due: bool = margin >= 0.0
		var label := "%d Hz with %.9f s margin" % [hz, margin]
		_t.check("Pulse forecast " + label, w.is_charging() and w.pulse_lands_within(dt) == due)
		w.step_live(dt)
		_t.check("Actual impact " + label, w.pulses == int(due) and hits[0] == int(due) and ball.lifts == int(due))
		w.step_live(dt)
		_t.check("Full warning and exactly one impact " + label, w.pulses == 1 and hits[0] == 1 and ball.lifts == 1 and w.min_pulse_telegraph >= duration)
		_pulse_cases += 1
		arena.free()


func _handoff(hz: int) -> void:
	var dt := 1.0 / hz
	var arena := Node3D.new()
	root.add_child(arena)
	var clock := HoldClock.new()
	clock.flow = Target.new()
	var wardens: Array[WardenClock] = []
	var counters: Array[CounterClock] = []
	var errors := ["", "", ""]
	for seconds in HOLDS:
		var w := WardenClock.new()
		arena.add_child(w)
		w.prepare_clock(arena, clock.flow)
		w.release_hoist()
		var c := CounterClock.new()
		arena.add_child(c)
		c.phase = c.Phase.WARN
		c.knock(Vector3.RIGHT, c.interrupt_speed())
		c.step_live(dt)
		_t.check("The interrupt opens on contact at %d Hz, hold %s" % [hz, seconds], c.staggers == 1 and c.stun_left == 1.25 and w.staggered() and absf(w.global_position.y - 30.0) < 0.0001)
		w.set_physics_process(true)
		c.set_physics_process(true)
		clock.localized_hit_stop(seconds, [w, c])
		w.set_physics_process(false)
		c.set_physics_process(false)
		wardens.append(w)
		counters.append(c)
	for tick in range(1, ceili(1.25 * hz) + 1):
		await physics_frame
		clock.step_holds(dt)
		var elapsed := tick * dt
		for i in HOLDS.size():
			var w := wardens[i]
			var c := counters[i]
			var held: bool = elapsed < [0.0, 0.054, 0.08][i] - 0.00000001
			if not w.is_hitstop_frozen():
				w.step_live(dt)
				w.set_physics_process(false)
			if not c.is_hitstop_frozen():
				c.step_live(dt)
				c.set_physics_process(false)
			var expected_height := maxf(0.0, 30.0 * (1.0 - elapsed / 0.9))
			var expected_stun := maxf(0.0, 1.25 - elapsed)
			var ok: bool = w.is_hitstop_frozen() == held and c.is_hitstop_frozen() == held
			ok = ok and absf(w.global_position.y - expected_height) < 0.0001 and absf(w.stagger_left() - (4.0 - elapsed)) < 0.0000001
			ok = ok and absf(c.stun_left - expected_stun) < 0.0000001 and c.stunned() == (expected_stun > 0.000001)
			if not ok and errors[i] == "":
				errors[i] = "tick=%d held=%s height=%.6f/%.6f core=%.6f/%.6f stun=%.6f/%.6f" % [tick, held, w.global_position.y, expected_height, w.stagger_left(), 4.0 - elapsed, c.stun_left, expected_stun]
			_samples += 1
	for i in HOLDS.size():
		_t.check("One stage tick through freeze and release at %d Hz, hold %s" % [hz, HOLDS[i]], errors[i] == "", errors[i])
		_handoffs += 1
	arena.free()
	clock.free()


func _tree_release(hz: int, landmark: bool, open_core: bool) -> void:
	for seconds in [0.02, 0.09]:
		var arena := ReleaseArena.new()
		arena.clock.flow = Target.new()
		root.add_child(arena)
		var hand := WardenClock.new()
		arena.add_child(hand)
		hand.prepare_clock(arena, arena.clock.flow)
		hand.spec = {"park_landmark": landmark}
		if open_core:
			hand.release_hoist()
		else:
			hand.charge()
		hand.set_physics_process(true)
		arena.clock.localized_hit_stop(seconds, [hand])
		var label := "landmark=%s open=%s %d Hz hold=%s" % [landmark, open_core, hz, seconds]
		var ok := hand.is_hitstop_frozen()
		var released := -1
		var detail := ""
		for step in hz:
			await physics_frame
			if released < 0 and not hand.is_hitstop_frozen():
				released = arena.ticks
			var observed := (4.0 - hand.stagger_left()) * hz if open_core else hand.charge_fraction() * hz * WardenClock.pulse_telegraph(hand.stage)
			var expected := arena.ticks if landmark or open_core else (arena.ticks - released + 1 if released >= 0 else 0)
			if absf(observed - expected) > 0.0001:
				ok = false
				detail = "tick %d: expected %d, observed %.4f" % [arena.ticks, expected, observed]
				break
			if released >= 0 and arena.ticks > released:
				break
		_t.check("Exactly one encounter tick across release " + label, ok and released > 0 and arena.ticks > released, detail)
		_releases += 1
		arena.clock.free()
		arena.free()
