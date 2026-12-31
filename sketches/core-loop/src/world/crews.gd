extends Node3D
# The crews at work in a stage, at the places its map has for them (crew_defs.gd PLACES). They are no enemies: nobody sends them,
# nothing counts them, and they stay where they work. No pack is sent near them (director.gd mind_the_crews).

const CrewDefs := preload("res://src/world/crew_defs.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Stokers := preload("res://src/world/stokers.gd")
const CartBody := preload("res://src/world/cart_body.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatCrossing := preload("res://src/world/great_crossing.gd")
const GrooveRound := preload("res://src/world/groove_round.gd")

# While the beacon charges and at the gates behind it the fight goes on, whoever works there.
const BIG_FIGHTS := ["beacon", "gates"]
# So near to the skin of a great ball a machine is hit.
const REACH_M := 1.4
# How often the crews look for machines near them.
const LOOK_EVERY_S := 0.2

# A great ball threw the player off its way, or its line let go of them. Whoever owns the ball applies it.
signal thrown(push: Vector3, hurts: float)

var crews: Array[Stokers] = []
var carts: Array[CartBody] = []
# One per great ball: "stone", the "crew" that brushes its groove, and the "roads" it rolls over.
var rounds: Array[Dictionary] = []
# Whether the state the run is in is one of BIG_FIGHTS. Then a crew minds the machines near it.
var big_fight := false
var _look_in := 0.0


# `works` is the stage's heat_works.gd: what they set alight burns there.
func setup(ball: Variant, works: Variant, places: Array, height: Callable, seed_value: int) -> void:
	for id: String in places:
		var place: Dictionary = CrewDefs.PLACES[id]
		var crew := Stokers.new()
		add_child(crew)
		var row := CrewDefs.crew_at(id)
		var heat: HeatWorks = works
		row.doors = heat.doors(CrewDefs.DOOR_FREE_M)
		crew.setup(ball, works, row, height, _on_ground(place.from, height), _on_ground(place.to, height), hash("%s:%d" % [id, seed_value]))
		crews.append(crew)
		var cart := CartBody.new(crew.row.cart.size)
		add_child(cart)
		carts.append(cart)


# The great balls of the map, each with its crew, somewhere on their way.
func roll(ball: Variant, ids: Array, height: Callable, seed_value: int) -> void:
	for id: String in ids:
		var row: Dictionary = CrewDefs.ROUNDS[id]
		var own := hash("%s:%d" % [id, seed_value])
		var stone := GreatBall.new()
		add_child(stone)
		stone.set_physics_process(false)
		stone.setup(ball, GrooveRound.rows(row.round, height), 0.0, true)
		stone.clock = fposmod(own * 0.001, stone.path.lap_s())
		var _pushed := stone.pushed.connect(func(push: Vector3) -> void: thrown.emit(push, row.hurts if stone.now.speed > GreatBall.THROW_FROM else 0.0))
		var _let_go := stone.body().let_go.connect(func(velocity: Vector3) -> void: thrown.emit(velocity - ball.state.velocity, 0.0))
		var roads: Array[GreatCrossing] = []
		var strips := []
		for road: Dictionary in row.roads:
			var crossing := GreatCrossing.new()
			var metre := GrooveRound.metre(row.round, road.deg)
			crossing.setup(stone.path, road, metre, Vector3(row.round.at.x, 0.0, row.round.at.y))
			roads.append(crossing)
			strips.append(Vector2(metre - road.half_m - road.stand_m, metre + road.half_m + road.stand_m))
		var crew := Sweepers.new()
		add_child(crew)
		crew.setup(ball, stone.path, row.crew, height, GrooveRound.metre(row.round, row.stretch_deg[0]), GrooveRound.metre(row.round, row.stretch_deg[1]), own, strips)
		rounds.append({"stone": stone, "crew": crew, "roads": roads, "calm_m": row.calm_m, "runs_over": row.runs_over, "struck": {}})


# Where every crew and every great ball is now, over the ground, and how far off packs stay from it. A crew with a cart also has
# the "line" the cart goes on and where each of its "folk" is.
func whereabouts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in crews.size():
		var row := _whereabouts("crew %d" % i, to_global(crews[i].cart_at), crews[i].row.calm_m)
		row.line = crews[i].line().map(_over_ground)
		row.folk = crews[i].folk.map(func(one: Dictionary) -> Vector2: return _over_ground(one.at))
		out.append(row)
	for i in rounds.size():
		var crew: Sweepers = rounds[i].crew
		var stone: GreatBall = rounds[i].stone
		out.append(_whereabouts("sweepers %d" % i, to_global(crew.body_at(1)), crew.row.calm_m))
		out.append(_whereabouts("great ball %d" % i, stone.centre(), rounds[i].calm_m))
	return out


func _over_ground(at: Vector3) -> Vector2:
	var there := to_global(at)
	return Vector2(there.x, there.z)


# The middle of the machines near a crew, in its own metres. INF when there are none.
func _fight_near(crew: Stokers) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for machine in get_tree().get_nodes_in_group("enemy"):
		if not machine is Node3D:
			continue
		var at := crew.to_local((machine as Node3D).global_position)
		if Vector2(at.x - crew.cart_at.x, at.z - crew.cart_at.z).length() < crew.row.watch.near_m:
			sum += at
			n += 1
	return sum / n if n > 0 else Vector3.INF


static func _whereabouts(id: String, at: Vector3, calm_m: Dictionary) -> Dictionary:
	return {"id": id, "at": Vector2(at.x, at.z), "calm_m": calm_m}


# Every machine in the way of a great ball is hit once each time it comes by, on the path all hits by the world take.
func _run_over(one: Dictionary) -> void:
	var stone: GreatBall = one.stone
	if stone.now.speed < GreatBall.THROW_FROM:
		var struck: Dictionary = one.struck
		struck.clear()
		return
	var at := stone.centre()
	var way: Vector3 = stone.global_basis * stone.now.way
	var later: Vector3 = stone.global_basis * stone.path.where(stone.clock + 0.5).way
	var aside := func(from: Vector3) -> Vector3:
		var side := Vector3.UP.cross(way).normalized()
		return side * (1.0 if GreatBall.outward(from - at, way, later).dot(side) >= 0.0 else -1.0) + way * 0.5 + Vector3.UP * 0.35
	var _hits := HazardHits.strike(get_tree(), func(feet: Vector3) -> bool: return at.distance_to(feet + Vector3.UP) < GreatBall.RADIUS + REACH_M,
		"great_ball", one.runs_over.damage, one.runs_over.throws, one.struck, aside)
	for id: int in one.struck:
		if not one.struck[id]:
			continue
		# Hit just now. By its weight alone a heavy one would hardly move.
		one.struck[id] = false
		var machine := instance_from_id(id) as Node3D
		if is_instance_valid(machine) and machine.is_in_group("enemy") and machine.has_method("knock"):
			var weight: float = machine.get("weight") if machine.get("weight") != null else 1.0
			machine.call("knock", aside.call(machine.global_position), one.runs_over.throws * sqrt(weight))


static func _on_ground(at: Vector2, height: Callable) -> Vector3:
	return Vector3(at.x, height.call(at.x, at.y), at.y)


func _physics_process(delta: float) -> void:
	_look_in -= delta
	if big_fight and _look_in <= 0.0:
		_look_in = LOOK_EVERY_S
		for crew in crews:
			var there := _fight_near(crew)
			if there.is_finite():
				crew.mind(there)
	for i in crews.size():
		crews[i].step(delta)
		carts[i].carry(delta, crews[i].cart_at, crews[i].cart_way)
	for one in rounds:
		var crew: Sweepers = one.crew
		var stone: GreatBall = one.stone
		stone.step(delta)
		crew.step(delta, stone.clock)
		_run_over(one)
