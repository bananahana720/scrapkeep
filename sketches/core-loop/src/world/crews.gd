extends Node3D
# The crews at work in a stage, at the places its map has for them (crew_defs.gd PLACES). They are no enemies: nobody sends them,
# nothing counts them, and they stay where they work.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const Stokers := preload("res://src/world/stokers.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatCrossing := preload("res://src/world/great_crossing.gd")
const GrooveRound := preload("res://src/world/groove_round.gd")

# A great ball threw the player off its way, or its line let go of them. Whoever owns the ball applies it.
signal thrown(push: Vector3, hurts: float)

var crews: Array[Stokers] = []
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
		rounds.append({"stone": stone, "crew": crew, "roads": roads})


static func _on_ground(at: Vector2, height: Callable) -> Vector3:
	return Vector3(at.x, height.call(at.x, at.y), at.y)


func _physics_process(delta: float) -> void:
	for crew in crews:
		crew.step(delta)
	for one in rounds:
		one.stone.step(delta)
		one.crew.step(delta, one.stone.clock)
