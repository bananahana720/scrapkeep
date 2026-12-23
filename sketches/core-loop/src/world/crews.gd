extends Node3D
# The crews at work in a stage, at the places its map has for them (crew_defs.gd PLACES). They are no enemies: nobody sends them,
# nothing counts them, and they stay where they work. No pack is sent near them (director.gd mind_the_crews).

const CrewDefs := preload("res://src/world/crew_defs.gd")
const Stokers := preload("res://src/world/stokers.gd")
const CartBody := preload("res://src/world/cart_body.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatCrossing := preload("res://src/world/great_crossing.gd")
const GrooveRound := preload("res://src/world/groove_round.gd")

# While the beacon charges and at the gates behind it the fight goes on, whoever works there.
const BIG_FIGHTS := ["beacon", "gates"]

# A great ball threw the player off its way, or its line let go of them. Whoever owns the ball applies it.
signal thrown(push: Vector3, hurts: float)

var crews: Array[Stokers] = []
var carts: Array[CartBody] = []
# One per great ball: "stone", the "crew" that brushes its groove, and the "roads" it rolls over.
var rounds: Array[Dictionary] = []


# `works` is the stage's heat_works.gd: what they set alight burns there.
func setup(ball, works, places: Array, height: Callable, seed_value: int) -> void:
	for id: String in places:
		var place: Dictionary = CrewDefs.PLACES[id]
		var crew := Stokers.new()
		add_child(crew)
		crew.setup(ball, works, CrewDefs.crew_at(id), height, _on_ground(place.from, height), _on_ground(place.to, height), hash("%s:%d" % [id, seed_value]))
		crews.append(crew)
		var cart := CartBody.new(crew.row.cart.size)
		add_child(cart)
		carts.append(cart)


# The great balls of the map, each with its crew, somewhere on their way.
func roll(ball, ids: Array, height: Callable, seed_value: int) -> void:
	for id: String in ids:
		var row: Dictionary = CrewDefs.ROUNDS[id]
		var own := hash("%s:%d" % [id, seed_value])
		var stone := GreatBall.new()
		add_child(stone)
		stone.set_physics_process(false)
		stone.setup(ball, GrooveRound.rows(row.round, height), 0.0, true)
		stone.clock = fposmod(own * 0.001, stone.path.lap_s())
		stone.pushed.connect(func(push: Vector3) -> void: thrown.emit(push, row.hurts if stone.now.speed > GreatBall.THROW_FROM else 0.0))
		stone.body().let_go.connect(func(velocity: Vector3) -> void: thrown.emit(velocity - ball.state.velocity, 0.0))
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
		rounds.append({"stone": stone, "crew": crew, "roads": roads, "calm_m": row.calm_m})


# Where every crew and every great ball is now, over the ground, and how far off packs stay from it.
func whereabouts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in crews.size():
		out.append(_whereabouts("crew %d" % i, to_global(crews[i].cart_at), crews[i].row.calm_m))
	for i in rounds.size():
		out.append(_whereabouts("sweepers %d" % i, to_global(rounds[i].crew.body_at(1)), rounds[i].crew.row.calm_m))
		out.append(_whereabouts("great ball %d" % i, rounds[i].stone.centre(), rounds[i].calm_m))
	return out


static func _whereabouts(id: String, at: Vector3, calm_m: Dictionary) -> Dictionary:
	return {"id": id, "at": Vector2(at.x, at.z), "calm_m": calm_m}


static func _on_ground(at: Vector2, height: Callable) -> Vector3:
	return Vector3(at.x, height.call(at.x, at.y), at.y)


func _physics_process(delta: float) -> void:
	for i in crews.size():
		crews[i].step(delta)
		carts[i].carry(delta, crews[i].cart_at, crews[i].cart_way)
	for one in rounds:
		one.stone.step(delta)
		one.crew.step(delta, one.stone.clock)
