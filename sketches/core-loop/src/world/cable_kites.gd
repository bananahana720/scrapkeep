extends Node3D

# Three runaway kites that hang beside the raft's cable, now on one side and now on the other. A rider reaches one by
# leaning to its side, and only by that: nothing pulls the ball there, and a kite costs it no speed. A torn kite pays
# its scrap once in a run. They have no body.

const Parts := preload("res://src/world/crown_parts.gd")
const Beam := preload("res://src/movement/weathered_beam.gd")
const RunFacts := preload("res://src/core/run_facts.gd")

const CABLE := "raft_line"
const FACT := "cable_kites"
const SCRAP := 10
# How far along the cable each hangs, and on which side of it seen by a rider.
const PLACES := [[0.24, 1.0], [0.45, -1.0], [0.66, 1.0]]
# How far a rider can lean, how far out the kites hang and how near the ball has to come.
const LEAN_M := 3.2
const ASIDE_M := 3.6
const REACH_M := 1.9
# The sail is 4.8 m wide and stands up to face the rider. Its near tip stays clear of a ball that does not lean.
const KITE_SCALE := 0.8
const STANDS_RAD := 1.15
const CORD_M := 6.0
const TORN_S := 1.6
const HEMP := Color("fff0d0")

# {id, node, at, side, torn: seconds since, -1 while it hangs}
var kites: Array[Dictionary] = []

var _world
var _from := Vector3.INF
var _to := Vector3.INF
var _was := Vector3.INF
var _time := 0.0


func build(world, draw: bool) -> void:
	_world = world
	for row: Dictionary in world.terrain.map().park.contraption_rows:
		if row.id == CABLE:
			_from = Vector3(row.from[0], row.from[1], row.from[2])
			_to = Vector3(row.to[0], row.to[1], row.to[2])
	if not _from.is_finite():
		return
	var side := Vector3(_to.x - _from.x, 0, _to.z - _from.z).normalized().cross(Vector3.UP)
	for i in PLACES.size():
		var kite := Node3D.new()
		add_child(kite)
		kites.append({"id": str(i), "node": kite, "share": PLACES[i][0], "out": side * PLACES[i][1], "torn": -1.0})
		kite.position = _from.lerp(_to, PLACES[i][0]) + side * PLACES[i][1] * ASIDE_M
		if draw:
			var sail := Parts.model("storm_kite")
			kite.add_child(sail)
			sail.scale = Vector3.ONE * KITE_SCALE
			sail.rotation = Vector3(-STANDS_RAD, atan2(_to.x - _from.x, _to.z - _from.z), 0.0)
			Beam.lay(kite, Vector3.ZERO, Vector3.UP * CORD_M * 0.4 - side * PLACES[i][1] * ASIDE_M, 0.1, Beam.ROPE, HEMP)


func hanging() -> Array:
	return kites.filter(func(kite): return kite.torn < 0.0)


func step(delta: float) -> void:
	if not _from.is_finite():
		return
	_time += delta
	var ride = _world.ride
	var ball: Vector3 = _world.ctx.player.ball_position()
	var riding: bool = ride != null and ride.cable_from.distance_to(_from) < 1.0
	if riding:
		ride.lean_m = LEAN_M
	# A run that goes on is read after its park is built, so its torn kites are asked for here.
	var gone: Array = RunFacts.value(_world.ctx.run, FACT, [])
	for kite in kites:
		var node: Node3D = kite.node
		if kite.torn < 0.0 and gone.has(kite.id):
			kite.torn = TORN_S
			node.hide()
		if kite.torn >= 0.0:
			_fly_off(kite, delta)
			continue
		if riding:
			# It hangs beside the way this rider really takes, so that every lean is as good as the next one.
			var way: Vector3 = ride.velocity.normalized()
			var middle: Vector3 = ball - ride.heading.cross(Vector3.UP) * ride.leaned
			node.position = middle + way * (_from.lerp(_to, kite.share) - middle).dot(way) + kite.out * ASIDE_M
			if _was.is_finite() and Geometry3D.get_closest_point_to_segment(node.position, _was, ball).distance_to(node.position) < REACH_M:
				_tear(kite)
		node.rotation = Vector3(0.1 * sin(_time * 1.9 + kite.share * 9.0), 0.0, 0.16 * sin(_time * 1.3 + kite.share * 7.0))
	_was = ball if riding else Vector3.INF


func _tear(kite: Dictionary) -> void:
	kite.torn = 0.0
	RunFacts.add(_world.ctx.run, FACT, kite.id)
	_world.ctx.run.add_scrap(SCRAP, kite.node.global_position)


func _fly_off(kite: Dictionary, delta: float) -> void:
	kite.torn = minf(TORN_S, kite.torn + delta)
	var node: Node3D = kite.node
	node.visible = kite.torn < TORN_S
	node.position += (kite.out * 9.0 + Vector3.UP * 7.0) * delta
	node.rotation.z += 5.0 * delta
