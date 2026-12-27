# smoke: fixed-fps=60 timeout=300s (six games in the Pit, two for each of three clocks; waits are counted in physics ticks)
extends SceneTree

# The real ability card opens on the way from the won fight to the reward gates of the Pit and stops the game. When it
# closes, the ball rolls on as fast as before. With nothing held it passes the gates without a part,
# and a press to the side behind them gives none either; steered on, it gets one.
# The rule itself, case by case: gate_after_card_test.gd.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const PIT := 3
const SPEED := 14.0
const CARD_S := 0.5
# The ball rolls off this far in front of the gates, and the card opens this far in front of them.
const WON_M := 45.0
const CARD_M := 22.0

var _t := T.new("gate_after_card_park_test")


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	await _pit()
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


# A fresh game each time: a park asks for one ability only.
func _pit() -> void:
	for rate: int in RATES:
		for steers: bool in [false, true]:
			Engine.physics_ticks_per_second = rate
			var game := Game.new()
			game.test_mode = true
			game.table = "park"
			root.add_child(game)
			while game.flow == null:
				await process_frame
			game.ctx.calm = true
			var source := Intent.Scripted.new()
			game.player.source = source
			game.flow.press_start()
			game.flow.choose_class(0)
			game.flow.enter_stage(PIT, Vector3.ZERO, false)
			var waited := 0
			while waited < 1200 and not (game.run.stage == PIT and game.ctx.terrain.is_ready(PIT)):
				await physics_frame
				waited += 1
			await _roll_pit(game, source, steers, rate)
			game.queue_free()
			await process_frame
			paused = false


# The ball rolls at the row, the card opens and closes on the way, and the ball goes on, steered or not.
func _roll_pit(game, source, steers: bool, rate: int) -> void:
	var parts: Array[String] = []
	game.ctx.events.reward_chosen.connect(func(part: String) -> void: parts.append(part))
	var slot: Dictionary = game.ctx.terrain.map().gate_slots[1]
	var facing: Vector3 = slot["facing"]
	var line := Vector3(slot["at"].x, 0.0, slot["at"].y)
	var from := line - facing * WON_M
	var at: Vector3 = game.ctx.terrain.drop_point(from.x, from.z, 1.05)
	source.hold = {}
	game.player.reset_to(at, Vector3.ZERO)
	game.flow.unseal()
	# The win is told first; no card opens before that.
	for i in 12 * rate:
		await physics_frame
		if i > rate and not game.flow.choice_blocked():
			break
	parts.clear()
	game.player.reset_to(at, facing * SPEED)
	game.camera.snap(facing)
	source.hold = {"move": Vector2(0.0, 1.0)}
	var shop = game.get_node("Workshop")
	var tree = shop.tree()
	tree.allowed = mini(tree.allowed + 1, tree.max_depth)
	var stood := false
	var before := 0.0
	var after := 0.0
	var passed := false
	for i in 12 * rate:
		await physics_frame
		var along: float = (game.player.shown_position() - line).dot(facing)
		if not stood and along > -CARD_M:
			before = game.player.state.velocity.length()
			shop.armed = true
			shop.open_pick()
			stood = shop.pick.is_open() and paused
			for n in roundi(CARD_S * rate):
				await physics_frame
			source.hold = {"move": Vector2(0.0, 1.0)} if steers else {}
			shop.choose(0)
			await physics_frame
			after = game.player.state.velocity.length()
			if not stood:
				break
		passed = passed or along > 3.0
		if passed or not parts.is_empty():
			break
	var how := "steered on" if steers else "nothing held"
	_t.check("the Pit, %dHz, %s: the card stops the game on the way to the gates" % [rate, how], stood)
	_t.check("the Pit, %dHz, %s: the ball rolls on as fast as before the card" % [rate, how], after > before * 0.95, "%.1f and %.1f m/s" % [before, after])
	_t.check("the Pit, %dHz, %s: %s" % [rate, how, "the gate takes it" if steers else "the ball passes the gates and takes nothing"],
		parts.size() == (1 if steers else 0) and (steers or passed), "%s, passed %s" % [parts, passed])
	if not steers:
		source.hold = {"move": Vector2(1.0, 0.0)}
		for i in rate:
			await physics_frame
		_t.check("the Pit, %dHz, a press to the side behind the gates gives no part" % rate, parts.is_empty(), str(parts))
	source.hold = {}
