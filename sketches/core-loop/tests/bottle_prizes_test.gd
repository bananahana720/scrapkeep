extends SceneTree

# PLANT --plant-give-early -> [two shots do not give it]
# PLANT --plant-calm -> [the draught pulls harder with each prize]
# PLANT --plant-no-draw -> [90 Hz: a shot that falls just short gets over the neck all the same]

# The prizes over the bottle kilns (world/bottle_prizes.gd): held by a ring for each shot, given once, and each makes the
# dragon's draught stronger. Then the real park: they hang over all three bottles and are seen from the way in.

const Game := preload("res://src/game.gd")
const BottlePrizes := preload("res://src/world/bottle_prizes.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const ROW := {"bottles": ["a", "b"], "rarities": ["rare"], "draught": "d", "stronger": 0.5, "hearths": ["f"]}
const STAGE := 7
const WAY_IN := Vector3(0, 116, -585)
const GRAVITY := 26.0
var t := T.new("bottle_prizes_test")


class Tuned:
	extends RefCounted

	func f(_key: String) -> float:
		return GRAVITY


class Ball:
	extends RefCounted
	var tuning := Tuned.new()
	var pushed := Vector3.ZERO
	var at := Vector3(0, 0, 900)
	var state := {"velocity": Vector3.ZERO}
	var kit = null

	func add_external_accel(by: Vector3) -> void:
		pushed += by

	func ball_position() -> Vector3:
		return at


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rules()
	for rate: int in [60, 90, 120]:
		_weak_shot(rate)
	await _park()
	quit(t.verdict())


func _works(ball: Ball) -> HeatWorks:
	var works := HeatWorks.new()
	works.setup(ball, [{"kind": "bottle", "id": "a", "at": [0, 13, 0], "size": [22, 26, 22], "shots": 3},
		{"kind": "bottle", "id": "b", "at": [100, 13, 0], "size": [22, 26, 22], "shots": 3},
		{"kind": "draught", "id": "d", "at": [0, 0, 500], "size": [20, 20, 20], "push": 10},
		{"kind": "fire", "id": "f", "at": [0, 0, 600], "size": [10, 4, 10]}])
	return works


func _rules() -> void:
	var ball := Ball.new()
	var works := _works(ball)
	var given: Array[String] = []
	var rings := []
	var prizes := BottlePrizes.new()
	works.add_child(prizes)
	prizes.hang(ball, works, ROW, func(id: String) -> bool: return given.has(id), func(id: String, _at: Vector3) -> void: given.append(id))
	prizes.loosened.connect(func(p: Dictionary) -> void: rings.append(p.left))
	var over: Vector3 = prizes.prizes[0].at
	t.check("each hangs over its neck", over.is_equal_approx(Vector3(0, 32, 0)) and prizes.prizes[1].at.x == 100.0, str(over))
	ball.at = over
	works.rows[0].shots = 2
	if T.plant_active("--plant-give-early"):
		works.rows[0].shots = 3
	prizes.step()
	t.check("two shots do not give it", given.is_empty() and prizes.prizes[0].left == 1)
	works.rows[0].shots = 3
	ball.at = Vector3(0, 20, 0)
	prizes.step()
	ball.at = over + Vector3(2, 1, 0)
	prizes.step()
	prizes.step()
	t.check("the third gives it to whoever flies up there, once", given == ["a"], str(given))
	t.check("every shot breaks a ring", rings.size() >= 1 and rings[-1] == 0, str(rings))
	var once: float = HeatWorks.pull(works.rows[2])
	works.rows[1].shots = 3
	works.rows[1].open = true
	prizes.step()
	t.check("a burst bottle gives it too, wherever the ball is", given == ["a", "b"], str(given))
	var twice: float = HeatWorks.pull(works.rows[2])
	if T.plant_active("--plant-calm"):
		twice = once
	t.check("the draught pulls harder with each prize", is_equal_approx(once, 1.5) and is_equal_approx(twice, 2.0), "%.2f, %.2f" % [once, twice])
	var flared: float = HeatWorks.height(works.rows[3])
	prizes.step(9.0)
	var rests: float = HeatWorks.height(works.rows[3])
	t.check("its fires flare up, and burn higher from then on", flared > 0.95 and rests > 0.3 and rests < 0.8, "%.2f, then %.2f" % [flared, rests])
	works.reset()
	prizes.step()
	t.check("a retry gives nothing twice and takes nothing back", given.size() == 2 and is_equal_approx(HeatWorks.pull(works.rows[2]), 2.0))
	var again := _works(ball)
	var later := BottlePrizes.new()
	again.add_child(later)
	later.hang(ball, again, ROW, func(id: String) -> bool: return id == "a", func(id: String, _at: Vector3) -> void: given.append(id))
	t.check("a run taken up again still has the one it was given", later.prizes[0].won and not later.prizes[1].won and is_equal_approx(HeatWorks.pull(again.rows[2]), 1.5))
	works.free()
	again.free()


# A ball not quite white: by itself the steam does not quite reach the neck. One that only grazed the fire stays down.
func _weak_shot(rate: int) -> void:
	var ball := Ball.new()
	var works := HeatWorks.new()
	works.setup(ball, [{"kind": "bottle", "id": "a", "at": [0, 13, 0], "size": [22, 26, 22], "shots": 3},
		{"kind": "pool", "id": "p", "at": [0, 0, 0], "size": [14, 1, 14]},
		{"kind": "draught", "id": "d", "at": [0, 0, 500], "size": [20, 20, 20], "push": 10}])
	works.thrown.connect(func(_at: Vector3, _heat: float, velocity: Vector3) -> void: ball.state.velocity = velocity)
	var prizes := BottlePrizes.new()
	works.add_child(prizes)
	prizes.hang(ball, works, {"bottles": ["a"], "draught": "d", "stronger": 0.5, "hearths": []}, func(_id: String) -> bool: return false, func(_id: String, _at: Vector3) -> void: pass)
	var highs: Array[float] = []
	var sideways := 0.0
	for go: Array in [[0.65, false], [0.65, not T.plant_active("--plant-no-draw")], [0.3, true]]:
		ball.at = Vector3(5, 1, -3)
		ball.state.velocity = Vector3(12, 0, 0)
		works.glow.value = go[0]
		var high := 0.0
		for i in 3 * rate:
			ball.pushed = Vector3.ZERO
			works.step(1.0 / rate)
			if go[1]:
				prizes.step(1.0 / rate)
			sideways = maxf(sideways, Vector2(ball.pushed.x, ball.pushed.z).length())
			ball.state.velocity += (ball.pushed + Vector3.DOWN * GRAVITY) / rate
			ball.at += ball.state.velocity / rate
			high = maxf(high, ball.at.y)
		highs.append(high)
	t.check("%d Hz: a shot that falls just short gets over the neck all the same" % rate, highs[0] < 26.0 and highs[1] > 27.0 and highs[1] < 34.0, str(highs))
	t.check("%d Hz: one that only grazed the fire stays down, and nothing is moved sideways" % rate, highs[2] < 20.0 and sideways == 0.0, str(highs))
	works.free()


func _park() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	Harness.boot(game)
	await physics_frame
	var hung := []
	game.events.prizes_hung.connect(func(prizes) -> void: hung.append(prizes))
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	t.check("three hang in the Kilns", hung.size() == 1 and hung[0].prizes.size() == 3)
	var space: PhysicsDirectSpaceState3D = game.player.get_world_3d().direct_space_state
	for p in hung[0].prizes:
		var ray := PhysicsRayQueryParameters3D.create(WAY_IN + Vector3.UP * 4.0, p.at)
		ray.exclude = [game.player.body().get_rid()]
		var hit := space.intersect_ray(ray)
		t.check("%s is seen from the way in" % p.id, hit.is_empty(), "%s" % hit.get("position", ""))
	var parts: int = game.run.parts.size()
	var first: Dictionary = hung[0].prizes[0]
	first.bottle.shots = 3
	first.bottle.open = true
	await physics_frame
	await physics_frame
	t.check("the prize is a part in the run", game.run.parts.size() > parts and game.ctx.given.taken("find/" + first.id), "%d to %d" % [parts, game.run.parts.size()])
	game.free()
