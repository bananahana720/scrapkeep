# No attack starts on a ball that solid ground or a wall hides from the machine, and none hurts through one.
# Machines stand in the dark of a slab on the world layer and ask the gate the way
# counter.gd does: every tick while they want to attack. Plant --plant-no-sight
# (the budget switched off, strikes that pass walls) to see the checks fail.
# PLANT --plant-no-sight -> [behind a wall: no attack 60 Hz]
extends SceneTree

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const PackMind := preload("res://src/combat/pack_mind.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# An attack holds its slot this long before the machine lets it go.
const HELD_S := 1.0
const SECONDS := 10.0


class Flat extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Ball extends RefCounted:
	var at := Vector3.ZERO

	func ball_position() -> Vector3:
		return at


class Machine extends CharacterBody3D:
	var target
	var half_height := 1.5
	var world_root: Node3D


class RollingBall extends Ball:
	var mps := 8.0

	func planar_velocity() -> Vector3:
		return Vector3(mps, 0.0, 0.0)


# One of a pack that takes turns. The nearer its strike falls, the sooner it gets the turn.
class Packed extends Machine:
	const PACK := 7
	var kind := "chaser"
	var attack_range := 10.0
	var radius := 1.0
	var strike_m := 0.0

	func strike_point() -> Vector3:
		return global_position + Vector3.BACK * strike_m

	func telegraph() -> Node3D:
		return null

	func is_dead() -> bool:
		return false

	func ready_to_strike(_soon: float) -> bool:
		return true


class Lobber extends Machine:
	func lobs() -> bool:
		return true


var _test := T.new("sight_gate_test")
var _world: Node3D
var _ball := Ball.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _walls(rate)
	Engine.physics_ticks_per_second = 90
	await _queue_passes_on()
	await _pack_passes_on()
	await _hidden_does_not_open()
	await _edge_and_loose()
	await _arcs()
	await _other_asks()
	await _slow_ball()
	await _strikes()
	print("\n%d checks, %d failures" % [_test.checks, _test.failures])
	quit(1 if _test.failures > 0 else 0)


func _fresh() -> void:
	if _world != null:
		_world.queue_free()
		await physics_frame
	AttackBudget.reset_tree(self)
	_world = Node3D.new()
	root.add_child(_world)
	if T.plant_active("--plant-no-sight"):
		_world.set_meta(AttackBudget.OFF_META, true)
	_ball.at = Vector3(0.0, 1.0, 0.0)


func _slab(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	body.position = at


func _wall() -> void:
	_slab(Vector3(0.0, 4.0, 5.0), Vector3(20.0, 8.0, 1.0))


func _machine(at: Vector3, lobs := false) -> Machine:
	var m: Machine = Lobber.new() if lobs else Machine.new()
	m.target = _ball
	m.world_root = _world
	m.collision_layer = 4
	_world.add_child(m)
	m.position = at
	return m


# Asks every tick like a machine that wants to attack; returns the attacks begun.
func _pressing(m: Machine, seconds: float) -> int:
	var begun := 0
	var held := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		if held > 0.0:
			held -= step
			if held <= 0.0:
				AttackBudget.release(m)
		elif AttackBudget.ask(m, 0.5):
			begun += 1
			held = HELD_S
	return begun


func _walls(rate: int) -> void:
	await _fresh()
	var open := await _pressing(_machine(Vector3(0.0, 1.5, 10.0)), SECONDS)
	await _fresh()
	_wall()
	var hidden := _machine(Vector3(0.0, 1.5, 10.0))
	var before := AttackBudget.looks
	var walled := await _pressing(hidden, SECONDS)
	var looked := AttackBudget.looks - before
	_test.check("open ground: the machine attacks %d Hz" % rate, open >= 8, "%d attacks in %d s" % [open, SECONDS])
	_test.check("behind a wall: no attack %d Hz" % rate, walled == 0, "%d attacks" % walled)
	_test.check("a refused machine waits in no queue %d Hz" % rate,
		not hidden.is_in_group(AttackBudget.WAITING) and LandingBook.entry_of(hidden).is_empty())
	_test.check("looks are rationed %d Hz" % rate, looked <= ceili(SECONDS / AttackBudget.LOOK_AGAIN_S) + 2,
		"%d looks" % looked)


# A blind machine at the head of the line lets the one behind it go.
func _queue_passes_on() -> void:
	await _fresh()
	_wall()
	var blind := _machine(Vector3(0.0, 1.5, 10.0))
	var sighted := _machine(Vector3(0.0, 1.5, -10.0))
	var waited := -1
	for i in 30:
		await physics_frame
		var blind_got := AttackBudget.ask(blind, 0.5)
		if AttackBudget.ask(sighted, 0.5):
			waited = i
			break
		if blind_got:
			break
	_test.check("the next machine in line attacks", waited >= 0 and waited <= 2 and not blind.is_in_group(AttackBudget.ATTACKING),
		"after %d ticks" % waited)


# Of a pack that takes turns the hidden one would be next: it leaves the turn to the one that sees the ball.
func _pack_passes_on() -> void:
	await _fresh()
	PackMind.reset_for_tests()
	_wall()
	var ball := RollingBall.new()
	ball.at = _ball.at
	var waited := -1
	var hidden := _packed(ball, Vector3(0.0, 1.5, 10.0), 0.0)
	var sighted := _packed(ball, Vector3(0.0, 1.5, -10.0), 9.0)
	for i in roundi(2.0 * Engine.physics_ticks_per_second):
		await physics_frame
		if AttackBudget.ask(hidden, 0.5):
			break
		if AttackBudget.ask(sighted, 0.5):
			waited = i
			break
	_test.check("a hidden machine leaves its pack's turn to the next", waited >= 0, "after %d ticks" % waited)
	PackMind.reset_for_tests()


# Who opens on a fast ball is drawn by lot, so it is drawn often.
func _hidden_does_not_open() -> void:
	var longest := 0
	for draw in 10:
		await _fresh()
		PackMind.reset_for_tests()
		_wall()
		var ball := RollingBall.new()
		ball.at = _ball.at
		ball.mps = 16.0
		var hidden := _packed(ball, Vector3(5.0, 1.5, 10.0), 5.0)
		var sighted := _packed(ball, Vector3(5.0, 1.5, -10.0), 5.0)
		hidden.add_to_group("enemy")
		sighted.add_to_group("enemy")
		var waited := 0
		while waited < Engine.physics_ticks_per_second * 3:
			await physics_frame
			waited += 1
			if AttackBudget.ask(hidden, 0.5) or AttackBudget.ask(sighted, 0.5):
				break
		longest = maxi(longest, waited)
	_test.check("nor is it waited for when the pack picks who opens", longest < Engine.physics_ticks_per_second, "%d ticks at the longest" % longest)
	PackMind.reset_for_tests()


func _packed(ball: Ball, at: Vector3, strike_m: float) -> Packed:
	var m := Packed.new()
	m.target = ball
	m.world_root = _world
	m.collision_layer = 4
	m.strike_m = strike_m
	m.set_meta(AttackBudget.PACK_META, Packed.PACK)
	_world.add_child(m)
	m.position = at
	return m


func _edge_and_loose() -> void:
	# A kerb that hides the ball's middle but not its top.
	await _fresh()
	_slab(Vector3(0.0, 0.65, 1.2), Vector3(20.0, 1.3, 0.2))
	var low := _machine(Vector3(0.0, -0.3, 10.0))
	await physics_frame
	await physics_frame
	_test.check("an edge does not disarm a machine", AttackBudget.has_view(low))
	await _fresh()
	var crate := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 6.0, 1.0)
	shape.shape = box
	crate.add_child(shape)
	crate.freeze = true
	_world.add_child(crate)
	crate.position = Vector3(0.0, 2.0, 5.0)
	var m := _machine(Vector3(0.0, 1.5, 10.0))
	await physics_frame
	await physics_frame
	_test.check("a loose thing hides nothing", AttackBudget.has_view(m))


func _arcs() -> void:
	await _fresh()
	_wall()
	var over := _machine(Vector3(0.0, 1.5, 10.0), true)
	await physics_frame
	await physics_frame
	_test.check("a lobber throws over a wall", AttackBudget.ask(over, 1.0))
	await _fresh()
	_wall()
	_slab(Vector3(0.0, 4.0, 0.0), Vector3(8.0, 1.0, 8.0))
	var bunker := _machine(Vector3(0.0, 1.5, 10.0), true)
	await physics_frame
	await physics_frame
	_test.check("a lobber does not throw into a bunker", not AttackBudget.ask(bunker, 1.0))
	_test.check("nor when only a slow ball would make it wait", not AttackBudget.ask_if_slow(bunker, 1.0))


func _other_asks() -> void:
	await _fresh()
	_wall()
	var m := _machine(Vector3(0.0, 1.5, 10.0))
	await physics_frame
	await physics_frame
	_test.check("no second blow through a wall", not AttackBudget.ask_follow_up(m, 0.5))
	m.set_meta(AttackBudget.BLIND_META, 0)
	_test.check("no elite strike through a wall", not AttackBudget.ask_elite(m, 0.5))


func _slow_ball() -> void:
	await _fresh()
	_wall()
	var m := _machine(Vector3(0.0, 1.5, 10.0))
	var begun := false
	for i in 180:
		await physics_frame
		LandingBook.watch(_ball.at, 0.0, false, 1)
		begun = begun or AttackBudget.ask(m, 0.5) or AttackBudget.ask_follow_up(m, 0.5) or AttackBudget.ask_elite(m, 0.5)
	_test.check("a stopped ball is not attacked through a wall", LandingBook.stopped() and not begun)
	_test.check("and no landing stays booked for the hidden machine", LandingBook.pending() == 0, "%d" % LandingBook.pending())


# A strike already begun does not hurt past a wall, whatever made it. The wall's near face stands at z 4.5.
func _strikes() -> void:
	await _fresh()
	_wall()
	await physics_frame
	await physics_frame
	var flat := Flat.new()
	var strikes := {
		"ring": Telegraph.ring(_world, flat, Threat.Type.INSTANT, Vector3.ZERO, 8.0),
		"lane": Telegraph.lane(_world, flat, Threat.Type.LANE, Vector3(0.0, 0.0, -2.0), Vector3.BACK, 12.0, 3.0),
		"slice": Telegraph.wedge(_world, flat, Threat.Type.INSTANT, Vector3.ZERO, Vector3.BACK, 8.0, 40.0),
	}
	for form in strikes:
		var tele: Node3D = strikes[form]
		_test.check("%s of a Warden: goes where its mark lies, behind the wall too" % form, tele.contains(Vector3(0.0, 1.0, 7.0)))
		tele.walled = not T.plant_active("--plant-no-sight")
		_test.check("%s: hurts on the machine's side of the wall" % form, tele.contains(Vector3(0.0, 1.0, 3.0)))
		_test.check("%s: does not hurt through the wall" % form, not tele.contains(Vector3(0.0, 1.0, 7.0)))
	_test.check("the ring keeps its full reach away from the wall", strikes["ring"].contains(Vector3(0.0, 1.0, -7.0)))
	for path in ["warden", "miniboss", "rogue"]:
		_test.check("%s: its blows are held back by no pillar" % path, _script_says(path, false))
	for path in ["chaser", "plated_brute", "mag_trapper", "hooker", "foreman"]:
		_test.check("%s: its blows stop at walls" % path, _script_says(path, true))


func _script_says(path: String, stops: bool) -> bool:
	var body: Node = load("res://src/combat/%s.gd" % path).new()
	var says: bool = body.stops_at_walls()
	body.free()
	return says == stops
