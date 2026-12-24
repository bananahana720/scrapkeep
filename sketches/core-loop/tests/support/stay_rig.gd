extends SceneTree

# What the tests of the places to stay share: a game in the parks, the way into one, and a ball kept at a spot.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const T := preload("res://tests/support/t.gd")

var t: T
var g
var gained: Array = []


func _start(title: String) -> void:
	t = T.new(title)
	SimClock.ticks = true
	seed(5)
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.events.part_gained.connect(func(id: String, source: String): gained.append([id, source]))
	await physics_frame
	# Every script is loaded now: tools/stay_faults.mjs takes a planted fault out again at this line.
	print("READY")


func _enter(stage: int, retry: bool) -> void:
	# The Warden only stands in a park entered live; calm then keeps the ordinary waves away.
	g.ctx.calm = false
	g.flow.enter_stage(stage, Vector3.ZERO, retry)
	g.ctx.calm = true
	for i in 3:
		await physics_frame


func _place() -> Node3D:
	for child in g.world.get_children():
		if child is StayPlace and not child.is_queued_for_deletion():
			return child
	return null


func _finds() -> int:
	return gained.filter(func(row): return row[1] == "overtime").size()


# Keep the ball at a spot until a thing is so, and say how long that took. -1 when it never was.
func _hold(at: Vector3, rate: int, most_s: float, until: Callable) -> float:
	for i in int(most_s * rate):
		if until.call():
			return float(i) / rate
		g.run.hp = 1000.0
		g.player.reset_to(at, Vector3.ZERO)
		await physics_frame
	return -1.0


func _on_ground(at: Array) -> Vector3:
	return Vector3(at[0], g.ctx.terrain.height(at[0], at[1]), at[1])
