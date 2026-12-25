# smoke: solo timeout=600s fixed-fps=90
extends SceneTree
# After the win in the Sinkhole the bot comes out through each of the three gates: from the crater, where the Warden fell,
# and from the corner beside the water tube whose low bank lies before the left gate.

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const SEED := 2
const PILOT := "pylon_engineer"
const HZ := 90
const WIN_S := 20.0
const LEAVE_S := 40.0
# Where the ball is when the gates open, and its speed there.
const STARTS := {
	"the crater": [Vector2(6.6, 353.8), Vector3(30.4, 0.0, 30.4)],
	"the corner by the tube": [Vector2(-42.0, 292.0), Vector3(-8.0, 0.0, 0.0)],
}

var t := T.new("bot_sinkhole_gates_test")
var game
var offers: Array = []


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	Engine.physics_ticks_per_second = HZ
	for from: String in STARTS:
		for gate in 3:
			await _ride(from, gate)
	quit(t.verdict())


func _ride(from: String, gate: int) -> void:
	var label := "from %s to gate %d" % [from, gate]
	seed(SEED)
	offers = []
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.events.reward_offered.connect(func(shown: Array) -> void: offers = shown.duplicate())
	var driver := BotDriver.new(game, "skipper", SEED)
	driver.class_index = BotDriver.class_index_for(SEED, PILOT)
	driver.start()
	for i in 5 * HZ:
		if game.flow.state_name() == "stage":
			break
		await physics_frame
		driver.tick(1.0 / HZ)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	game.flow.unseal()
	var spot: Vector2 = STARTS[from][0]
	var at: Vector3 = game.ctx.terrain.drop_point(spot.x, spot.y, game.player.tuning.RADIUS + 0.05)
	for i in int(WIN_S * HZ):
		if not offers.is_empty():
			break
		game.player.reset_to(at)
		await physics_frame
	if t.check(label + ": three gates stand", offers.size() == 3, "%d" % offers.size()):
		game.player.reset_to(at, STARTS[from][1])
		var ticks := 0
		while _in_park() and ticks < LEAVE_S * HZ:
			await physics_frame
			driver.pick_gate(gate)
			driver.tick(1.0 / HZ)
			ticks += 1
			if T.plant_active("--trace") and ticks % HZ == 0:
				print("  %.0f s %.1v %s" % [float(ticks) / HZ, game.player.shown_position(), driver.goal()])
		t.check(label + ": the bot gets out", not _in_park(), "after %.1f s at %.1v" % [float(ticks) / HZ, game.player.shown_position()])
	game.free()
	await process_frame


func _in_park() -> bool:
	return game.run.stage == STAGE and game.flow.state == game.flow.GATES
