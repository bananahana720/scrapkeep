extends SceneTree

# The `yard` and `shop` console verbs put a film or a playtest straight into the in-run economy:
# `yard win` wins the stage yard for real (the lock, its waves, then the Overtime offer), `yard ring`
# and `yard cash` drive the bell and the pot, and `shop` opens Moss's counter and walks its faces.

const Game := preload("res://src/game.gd")
const DevConsole := preload("res://src/dev/dev_console.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const WIN_TICKS_MAX := 60 * 60

var _t := T.new("dev_yard_shop_verbs_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	var console := DevConsole.new()
	game.add_child(console)
	console.setup(game)
	var cmds = console.commands
	_t.check("yard before a run is refused, not crashed", cmds.run_one("yard win").begins_with("!"), "")
	_t.check("shop before a run is refused, not crashed", cmds.run_one("shop open").begins_with("!"), "")

	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 8:
		await physics_frame
	game.ctx.calm = true
	_t.check("tune turns overtime on", not cmds.run_one("tune overtime on").begins_with("!"), "")

	var gate = game.flow.gate
	var reply: String = cmds.run_one("yard win")
	_t.check("yard win starts the yard", not reply.begins_with("!"), reply)
	var ticks := 0
	while gate.lock_state != "spent" and ticks < WIN_TICKS_MAX:
		await physics_frame
		ticks += 1
	_t.check("yard win wins the yard for real", gate.lock_state == "spent" and gate.lock_won, "%s after %d ticks" % [gate.lock_state, ticks])
	await physics_frame
	_t.eq("the auto clear hands control back once the yard is won", console.fight.yard_auto, false)
	_t.eq("a won yard offers overtime", gate.overtime.state, "offered")
	_t.check("yard look parks the ball facing the bell and the pot", not cmds.run_one("yard look").begins_with("!")
		and _flat(game.player.ball_position(), (gate.overtime.prop_at("bell") + gate.overtime.prop_at("pot")) * 0.5) < 20.0, "")
	_t.check("yard ring rings the bell once", not cmds.run_one("yard ring").begins_with("!") and gate.overtime.rings == 1, "")
	_t.check("yard cash pays the pot and ends the offer", not cmds.run_one("yard cash").begins_with("!") and gate.overtime.state == "spent", "")
	_t.check("a spent pot refuses a second cash", cmds.run_one("yard cash").begins_with("!"), "")

	var ws = game.get_node("Workshop")
	_t.check("an unarmed workshop refuses to open", cmds.run_one("shop open").begins_with("!") and not ws.counter.is_open(), "")
	ws.armed = true
	reply = cmds.run_one("shop open")
	_t.check("shop open opens Moss's counter", not reply.begins_with("!") and ws.counter.is_open() and game.build.shop.inside, reply)
	_t.check("face needs a known face", cmds.run_one("shop face attic").begins_with("!"), "")
	cmds.run_one("shop face stock")
	_t.eq("shop face turns the counter", ws.counter.face, "stock")
	cmds.run_one("shop face buy")
	reply = cmds.run_one("shop focus shelf 1")
	_t.check("shop focus reads a shelf plate", not reply.begins_with("!") and ws.counter.detail_text() != "", reply)
	_t.check("shop focus refuses a missing tile", cmds.run_one("shop focus shelf 9").begins_with("!"), "")
	cmds.run_one("shop close")
	_t.check("shop close shuts the counter and leaves the bay", not ws.counter.is_open() and not game.build.shop.inside, "")
	_t.check("talk with the counter shut is refused", cmds.run_one("shop talk").begins_with("!"), "")

	game.queue_free()
	await process_frame
	quit(_t.verdict())


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
