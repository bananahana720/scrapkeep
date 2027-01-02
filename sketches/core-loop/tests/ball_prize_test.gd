extends SceneTree

# PLANT --plant-no-line -> [knocks count only for whoever hangs on the line]
# PLANT --plant-forget -> [letting go loses nothing]

# The prize on the great ball (world/ball_prize.gd): a ring breaks every few knocks felt on the line, and the last one
# gives it, once. Then the real park: it rides there, and one round is long enough to win it.

const Game := preload("res://src/game.gd")
const HungPrizes := preload("res://src/world/hung_prizes.gd")
const BallPrize := preload("res://src/world/ball_prize.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatRound := preload("res://src/world/great_round.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const ROW := {"id": "p", "rings": 3, "knocks": 2, "rarities": ["rare"]}
const STAGE := 8
const TOP := Vector3(0, 112, 430)
const CROSSING := Vector3(0, 7, -345)
var t := T.new("ball_prize_test")


class Hand:
	extends RefCounted
	var at := Vector3(12, 1, 0)
	var state := {"velocity": Vector3.ZERO}
	var kit := {"hooked": false, "anchor_body": null}

	func ball_position() -> Vector3:
		return at

	func add_external_accel(_by: Vector3) -> void:
		pass

	func release_grapple() -> void:
		kit.hooked = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rules()
	await _park()
	quit(t.verdict())


func _rules() -> void:
	var hand := Hand.new()
	var stone := GreatBall.new()
	root.add_child(stone)
	stone.set_physics_process(false)
	stone.setup(hand, [[0, 0, 0, 20], [0, 0, 400, 20], [300, 0, 400, 20], [0, 0, 0, 20]], 5.0)
	hand.kit.anchor_body = stone.body()
	var given: Array[String] = []
	var rings := []
	var prize := BallPrize.new()
	stone.add_child(prize)
	prize.ride(hand, stone, ROW, func(id: String) -> bool: return given.has(id), func(id: String, _at: Vector3) -> void: given.append(id))
	prize.loosened.connect(func(p: Dictionary) -> void: rings.append(p.left))
	var p: Dictionary = prize.prizes[0]
	t.check("it rides over the ball", p.at.distance_to(stone.centre() + Vector3.UP * BallPrize.OVER_M) < 0.01)
	var knocks := func(count: int) -> void:
		for i in count:
			stone.knocked.emit("long", stone.centre())
			stone.knocked.emit("short", stone.centre())
	hand.kit.hooked = T.plant_active("--plant-no-line")
	knocks.call(4)
	t.check("knocks count only for whoever hangs on the line", rings.is_empty(), str(rings))
	hand.kit.hooked = true
	knocks.call(3)
	t.check("every second knock breaks a ring here", rings == [2], str(rings))
	hand.kit.hooked = false
	knocks.call(5)
	if T.plant_active("--plant-forget"):
		p.felt = 0
	hand.kit.hooked = true
	knocks.call(1)
	t.check("letting go loses nothing", rings == [2, 1] and given.is_empty(), str(rings))
	knocks.call(6)
	t.check("the last ring gives it, once", rings == [2, 1, 0] and given == ["p"] and p.won, "%s %s" % [rings, given])
	var later := BallPrize.new()
	stone.add_child(later)
	later.ride(hand, stone, ROW, func(id: String) -> bool: return given.has(id), func(id: String, _at: Vector3) -> void: given.append(id))
	knocks.call(8)
	t.check("a run taken up again does not get it twice", later.prizes[0].won and given.size() == 1)
	stone.free()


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
	await physics_frame
	var ids := hung.map(func(prizes: HungPrizes) -> Array: return prizes.prizes.map(func(one: Dictionary) -> String: return one.id))
	t.check("one rides on the great ball of the great track, and one hangs over a siding", ids == [["great_ball"], ["arch_water"]], str(ids))
	var stone: GreatRound = game.world.great_ball
	var p: Dictionary = hung[0].prizes[0]
	var from: float = stone.path.wait_for(CROSSING, 0.0)
	var ride: float = stone.path.wait_for(TOP, from)
	var turns: float = (stone.path.where(from + ride).gone - stone.path.where(from).gone) / GreatBall.TURN_M
	var needs: int = int(p.rings) * int(p.knocks)
	t.check("from the crossing to the top there are knocks enough, and some to spare", turns > needs + 4, "%.1f knocks for %d" % [turns, needs])
	var parts: int = game.run.parts.size()
	game.player.kit.hooked = true
	game.player.kit.anchor_body = stone.body()
	for i in needs:
		stone.knocked.emit("long", stone.centre())
	t.check("the prize is a part in the run", p.won and game.run.parts.size() > parts and game.ctx.given.taken("find/great_ball"), "%d to %d" % [parts, game.run.parts.size()])
	game.free()
