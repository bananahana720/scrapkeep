extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Kit := preload("res://src/movement/augment_kit.gd")
const Rigid := preload("res://src/movement/rigid_ball.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const RunState := preload("res://src/core/run_state.gd")
const Chain := preload("res://src/combat/chain.gd")
const T := preload("res://tests/support/t.gd")

# The turn of the craft: one choice of two in the first park behind a fallen boss.
# - it is offered there, before any other upgrade, and weight upgrades wait one park;
# - an upgrade a side makes useless is never offered again;
# - a saved run brings back the turn and every pick, those made before the turn as well;
# - "never let go": the ball meets a wall and leaves it faster in one step, at 60, 90 and
#   120 Hz, never slower than it came, and one wall alone gives no speed twice;
# - "leave them standing": three poles stand, the one on the line is never taken away, and a
#   pole holds the hook chain through a touch of the floor.
# Plants: --plant-stop pins the ball on the wall, --plant-taken-pole evicts by age alone,
# --plant-dropped-turn saves the run without its turn.

const SABLE := "pylon_engineer"
const STANDING := "turn_s_standing"
const PASS := "turn_s_pass"

var _t := T.new("craft_turn_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rows()
	_offers()
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await _pass_wall(hz)
	Engine.physics_ticks_per_second = rate
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await physics_frame
	_world_opens_it()
	await _poles()
	_game.free()
	quit(_t.verdict())


func _tree(turns: Array, world_one := false) -> UpgradeTree:
	var tree := UpgradeTree.new()
	tree.reset(SABLE)
	tree.world_one = world_one
	tree.restore_turns(turns)
	return tree


func _rows() -> void:
	_t.eq("without a turn the chain counts as far as ever", int(_tree([]).knob("chain_cap")), Chain.COMBO_CAP)
	_t.eq("the turn rows hold together", CraftTurns.problems(), [] as Array[String])
	var broken := {SABLE: [{"after_world": 2, "pair": [{"id": "a", "knob": {}}]}, {"after_world": 1, "pair": []}]}
	_t.eq("a broken table is told so", CraftTurns.problems(broken).size(), 4)
	for id in CraftTurns.ROWS:
		for row in CraftTurns.ROWS[id]:
			for side in row["pair"]:
				for knob in side["knob"]:
					_t.check("%s turns a knob the kit reads" % side["id"], UpgradeTree.KNOBS.has(knob), knob)
				for gone in side.get("dead", []):
					_t.check("%s names a real upgrade" % side["id"], UpgradeTree.index_of(id, gone) >= 0, gone)
	_t.eq("nobody is owed a turn in world 1", CraftTurns.due(SABLE, 1), 0)
	_t.eq("Sable is owed one in world 2", CraftTurns.due(SABLE, 2), 1)
	_t.eq("a pilot without rows is owed none", CraftTurns.due("tarn", 4), 0)


func _offers() -> void:
	var tree := _tree([])
	tree.open_checkpoint()
	tree.open_turns(2)
	_t.eq("the turn comes before a waiting upgrade", tree.offered(SABLE, tree.next_depth()).map(func(n): return n["id"]), [STANDING, PASS])
	_t.check("an upgrade cannot be taken past the turn", not tree.pick("s_cannonball"))
	_t.check("the turn is taken", tree.pick(PASS) and tree.knob("mount_pass"))
	_t.eq("then the upgrade is offered", tree.next_depth(), 1)
	_t.check("a turn is offered once", not tree.open_turns(2))
	for side in [STANDING, PASS]:
		var dead := CraftTurns.dead(SABLE, [side])
		var seen := 0
		var shown := 0
		for route in 16:
			var walk := _tree([side])
			for depth in range(1, UpgradeTree.DEPTHS + 1):
				walk.open_checkpoint()
				var pair := walk.offered(SABLE, depth)
				if pair.size() != 2 or pair[0]["id"] == pair[1]["id"]:
					break
				seen += 1
				shown += pair.filter(func(n): return n["id"] in dead).size()
				walk.pick(pair[(route >> (depth - 1)) & 1]["id"])
		_t.eq("%s: every route has two choices at every depth" % side, seen, 16 * UpgradeTree.DEPTHS)
		_t.eq("%s: a useless upgrade is never offered" % side, shown, 0)


func _wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 40, 40)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = at
	return wall


func _pass_wall(hz: int) -> void:
	var wall := _wall(Vector3.RIGHT * 6.0)
	var state := BallState.new()
	var kit := Kit.new()
	kit.tree = _tree([] if T.plant_active("--plant-stop") else [PASS])
	kit.set_on(Augments.PYLON, true)
	var ball := Rigid.new()
	ball.intent = Intent.new()
	ball.kit = kit
	ball.setup(Tuning.new(), state)
	root.add_child(ball)
	ball.set_active(true)
	var came := Vector3(20.0, 0.0, -8.0)
	var launches := []
	ball.pylon_ejected.connect(func(v: Vector3): launches.append(v))
	var exits := []
	for lap in 2:
		ball.teleport(Vector3.ZERO, came)
		ball.linear_velocity = came
		var slowest := INF
		for i in roundi(hz * 0.5):
			ball.intent.mount_pressed = i == roundi(hz * 0.05)
			await physics_frame
			slowest = minf(slowest, ball.linear_velocity.length())
		_t.check("lap %d: the ball never slows on the wall at %d Hz" % [lap, hz], slowest >= came.length() - 0.6, "slowest %.2f of %.2f" % [slowest, came.length()])
		exits.append(launches[lap].length() if launches.size() > lap else 0.0)
	_t.near("a new wall adds the push at %d Hz" % hz, exits[0], came.length() + Augments.PASS_PUSH, 0.6)
	_t.near("the same wall again adds nothing at %d Hz" % hz, exits[1], came.length(), 0.6)
	ball.free()
	wall.free()


func _world_opens_it() -> void:
	var tree = _game.player.tree
	var before: Array = tree.picks.duplicate()
	while tree.pending():
		tree.pick(tree.offered(SABLE, tree.next_depth())[0]["id"])
	before = tree.picks.duplicate()
	_game.player.state.grounded = true
	_game.world.offer_turn()
	_t.check("world 1 opens no turn", not tree.turn_pending())
	_game.run.stage = 3
	_game.player.state.grounded = false
	_game.world.offer_turn()
	_t.check("the turn waits until the ball is down", not tree.turn_pending())
	_game.player.state.grounded = true
	_game.world.offer_turn()
	_t.check("the first park behind Brindle opens it", tree.turn_pending())
	var rewarded: int = _game.run.class_rewarded
	_game.events.heft_class_changed.emit(rewarded + 1, 0.0)
	_t.eq("an upgrade for weight waits in that park", _game.run.class_rewarded, rewarded)
	_t.check("the choice is taken", tree.pick(STANDING))
	var doc: Dictionary = _game.run.to_entrance_doc(tree)
	if T.plant_active("--plant-dropped-turn"):
		doc.erase("craft_turns")
	var back := RunState.new()
	back.craft_turns.assign(doc.get("craft_turns", []))
	_t.eq("a saved run keeps the turn", back.craft_turns, [STANDING] as Array[String])
	var old := _tree([])
	old.max_depth = UpgradeTree.DEPTHS
	for id in ["s_beachhead", "s_arc_nest"]:
		old.open_checkpoint()
		_t.check("%s was offered before the turn" % id, old.pick(id) or id != "s_beachhead")
	var replay := _tree([PASS])
	replay.replaying = true
	for id in old.picks:
		replay.open_checkpoint()
		_t.check("%s comes back although the turn retires it" % id, replay.pick(id))
	_t.eq("the picks before the turn are all there", replay.picks, old.picks)
	_t.eq("the upgrades did not move", tree.picks, before)


func _poles() -> void:
	var poles = _game.combat.poles
	var kit = _game.player.kit
	poles.fold()
	var made := []
	for i in 3:
		made.append(poles.stand(_game.player.ball_position() + Vector3(8.0 * (i + 1), 0.0, 0.0), Vector3.UP))
	_t.eq("three stand", poles.nodes.size(), 3)
	var chain = _game.player.chain
	chain.reset()
	chain.link(true, false)
	chain.link(true, false)
	_game.player.grapple_to(made[0].global_position, Vector3.ZERO, made[0])
	_t.check("a pole takes the line", kit.hooked and kit.anchor_body == made[0])
	_t.eq("the pole holds the chain and does not count", chain.combo, 2)
	_t.eq("the turn lets the chain count to nine", chain.cap, 9)
	chain.tick(0.1, true, true)
	_t.eq("the floor does not end it on the pole", chain.combo, 2)
	if T.plant_active("--plant-taken-pole"):
		kit.drop_line("reset")
	var fourth = poles.stand(_game.player.ball_position() + Vector3(0.0, 0.0, 12.0), Vector3.UP)
	_t.eq("a fourth takes one away", poles.nodes.size(), 3)
	_t.check("never the one on the line", poles.owns(made[0]) and not poles.owns(made[1]) and poles.owns(fourth))
	kit.drop_line("reset")
	chain.tick(0.1, false, false)
	chain.tick(0.1, true, false)
	_t.eq("off the pole the floor ends it", chain.combo, 0)
	_game.events.stage_content_cleared.emit("test")
	_t.eq("they go with the park", poles.nodes.size(), 0)
	await physics_frame
