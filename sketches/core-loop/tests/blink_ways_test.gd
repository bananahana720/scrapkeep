extends SceneTree

# Kest's blink at the things that hold a limit or a space of their own, without a game: each real script is told of a blink
# and then shown where the ball is. A pass through the core of a bash toy that stands turned and away from the middle of the
# world counts, the Warden is struck once by a blink that grazes it in flight, and a blink through a ring of the camp's
# turned lane books that ring. The same way after the ball was put down by something else counts for nothing.
# That the real key makes such a blink: blink_counts_test.

const BallStep := preload("res://src/movement/ball_step.gd")
const CaissonFight := preload("res://src/combat/caisson_fight.gd")
const CampRecords := preload("res://src/world/camp_records.gd")
const CampSkee := preload("res://src/world/camp_skee.gd")
const FakeHub := preload("res://tests/support/camp_fake_hub.gd")
const LockhouseToy := preload("res://src/boss/lockhouse_bash_toy.gd")
const HoistToy := preload("res://src/boss/hoist_maw_bash_toy.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const DT := 1.0 / 90.0
const ROLL_MPS := 16.0
# Turned and moved, so that a place in the thing's own metres is nowhere near the same place in the world.
const PLACED := Vector3(140.0, 6.0, -90.0)
const TURN := 1.1
# Half of a blink lies before the thing and half behind it.
const HALF_M := 4.0


# The Warden as its fight sees it: a round picture that flies, open until it is struck.
class Flier extends Node3D:
	const WIDE_M := 2.0
	const MOVES := Vector3(0.3, 0.1, 0.0)

	var target: Flier = self
	var fleet: Flier = self
	var combat: Flier = self
	var strikes := 0
	var rigid := RigidBody3D.new()

	func _init() -> void:
		add_child(rigid)
		rigid.linear_velocity = Vector3.BACK * ROLL_MPS

	func body() -> RigidBody3D:
		return rigid

	func nearest_point(at: Vector3) -> Vector3:
		return global_position + (at - global_position).limit_length(WIDE_M)

	func chunks_left() -> int:
		return 2

	func staggered() -> bool:
		return strikes == 0

	func strike(_who: Node3D, _kind: String, _punch: float) -> void:
		strikes += 1


# A fight in which the ball has left the tube a moment ago.
class Flight extends CaissonFight:
	func begin(ball: Vector3, warden: Flier) -> void:
		flying = 0
		_age = 1.0
		_last = ball
		_stood = warden.global_position

	func look(ball: Vector3, warden: Flier) -> void:
		_ride(warden, ball, DT)
		_last = ball
		_stood = warden.global_position


var _t := T.new("blink_ways_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for put: bool in [false, true]:
		_toy(LockhouseToy.new(), "the lockhouse", "core_drum", put)
		_toy(HoistToy.new(), "the hoist-maw", "core_furnace", put)
		_warden(put)
		_ring(put)
	BallStep.reset_for_tests()
	await process_frame
	quit(_t.verdict())


# What the ball tells when it blinks, or when something puts it there instead.
func _goes(from: Vector3, to: Vector3, put: bool) -> void:
	BallStep.blinked(from, to)
	if put:
		BallStep.put_down()


func _named(name: String, put: bool) -> String:
	return "%s, %s" % [name, "put down behind it" if put else "a blink"]


# The lockhouse has the same way through as the toys on the shared base, in a script of its own.
func _toy(toy: Node3D, name: String, core_part: String, put: bool) -> void:
	root.add_child(toy)
	toy.global_transform = Transform3D(Basis(Vector3.UP, TURN), PLACED)
	toy.call("setup")
	toy.call("enter_arena", Vector3.ZERO)
	toy.call("force_state", "core_exposed")
	var target: Node3D = toy.call("target_node", core_part)
	var beside := toy.to_local(target.global_position) + Vector3(3.0, 0.0, 0.0)
	var from := toy.to_global(beside + Vector3.BACK * HALF_M)
	var to := toy.to_global(beside + Vector3.FORWARD * HALF_M)
	var velocity := -toy.global_basis.z * ROLL_MPS
	toy.call("step_sim", DT, from, velocity)
	var early: int = toy.get("jackpots")
	_goes(from, to, put)
	toy.call("step_sim", DT, to, velocity)
	toy.call("step_sim", DT, to + velocity * DT, velocity)
	var jackpots: int = toy.get("jackpots")
	var _counted := _t.check(_named(name, put), early == 0 and jackpots == (0 if put else 1), "%d early, %d in all" % [early, jackpots])
	toy.free()


func _warden(put: bool) -> void:
	var warden := Flier.new()
	root.add_child(warden)
	warden.global_position = PLACED
	var fight := Flight.new()
	# So that they come as near as 0.3 m.
	var line := PLACED + Flier.MOVES + Vector3.UP * (Flier.WIDE_M + Tuning.RADIUS + 0.3)
	var from := line + Vector3.FORWARD * HALF_M
	var to := line + Vector3.BACK * HALF_M
	fight.begin(from, warden)
	warden.global_position += Flier.MOVES
	_goes(from, to, put)
	fight.look(to, warden)
	for i in 3:
		to += Vector3.BACK * ROLL_MPS * DT
		fight.look(to, warden)
	var _counted := _t.eq(_named("the Warden in flight, strikes", put), warden.strikes, 0 if put else 1)
	warden.free()


func _ring(put: bool) -> void:
	var hub := FakeHub.new()
	root.add_child(hub)
	var piece := Node3D.new()
	hub.root.add_child(piece)
	piece.global_transform = Transform3D(Basis(Vector3.UP, TURN), PLACED)
	hub.pieces[CampSkee.PIECE] = piece
	for socket: Array in [["lip", Vector3.ZERO], ["ring_30", Vector3(0.0, 2.0, -6.0)], ["ring_50", Vector3(0.0, 5.0, -6.0)], ["ring_100", Vector3(0.0, 7.5, -6.0)], ["score", Vector3(0.0, 10.0, -7.0)]]:
		var mark := Node3D.new()
		var at: Vector3 = socket[1]
		mark.name = socket[0]
		piece.add_child(mark)
		mark.position = at
	var lane := CampSkee.new()
	hub.root.add_child(lane)
	lane.setup(hub, CampRecords.new())
	# Off the lip first, as every flight to the rings begins.
	lane.step(DT, Vector3(0.0, 2.0, 0.2))
	lane.step(DT, Vector3(0.0, 2.0, -0.2))
	var flies := lane.playing and lane.match_state.rolls.is_empty()
	var from := Vector3(0.0, 5.0, -6.0 + HALF_M)
	lane.step(DT, from)
	var to := Vector3(0.0, 5.0, -6.0 - HALF_M)
	_goes(piece.to_global(from), piece.to_global(to), put)
	lane.step(DT, to)
	lane.step(DT, to + Vector3.FORWARD * ROLL_MPS * DT)
	var _counted := _t.check(_named("a ring in the camp", put), flies and lane.match_state.rolls == ([] if put else [50]), "flies %s, rolls %s" % [flies, lane.match_state.rolls])
	hub.free()
