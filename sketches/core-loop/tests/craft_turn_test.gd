extends SceneTree
# guards: src/movement/augments.gd _ride_sling _line_cut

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
const StartPicks := preload("res://src/core/start_picks.gd")
const TurnRig := preload("res://src/presentation/turn_rig.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Poles := preload("res://src/combat/standing_poles.gd")
const ChoiceWait := preload("res://src/core/choice_wait.gd")
const T := preload("res://tests/support/t.gd")

# The turn of the craft: one choice of two in the first park behind a fallen boss.
# - it is offered there, before any other upgrade, and weight upgrades wait one park;
# - an upgrade a side makes useless is never offered again;
# - a saved run brings back the turn and every pick, those made before the turn as well;
# - "never let go": the ball meets a wall and leaves it faster in one step, at 60, 90 and
#   120 Hz, never slower than it came, and one wall alone gives no speed twice;
# - "leave them standing": three poles stand, the one on the line is never taken away, and a
#   pole holds the hook chain through a touch of the floor;
# - something solid between ball and pole ends the line, and the ball keeps its speed;
# - put off, the card comes back at the next stop and not in the same one.
# - every turn taken lets the chain count further, in blow and in scrap, up to 24 with all four.
# PLANT --plant-lid -> [a chain of forty hits harder in every world]: the chain stays at six
# PLANT --plant-stop -> [lap 0: the wall takes no speed at 60 Hz]: the ball is pinned on the wall
# PLANT --plant-hang -> [ahead: the pole takes no speed at 60 Hz]: the ball hangs on the pole as without the turn
# PLANT --plant-taken-pole -> [never the one on the line]: the oldest pole goes, whoever hangs on it
# PLANT --plant-lost-pole -> [the hook finds the pole just thrown, off the aim]
# PLANT --plant-pressed -> [behind a wall from the start: the line lets go at 60 Hz]: the line does not see the wall
# PLANT --plant-dropped-turn -> [a saved run keeps the turn]: the run is saved without its turn
# PLANT --plant-second-card -> [neither opens in the park of the turn]
# PLANT --plant-lost-later -> [put off, it stays away for this stop]: the card is back at once

const SABLE := "pylon_engineer"
const STANDING := "turn_s_standing"
const PASS := "turn_s_pass"

var _t := T.new("craft_turn_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rows()
	_chain_grows()
	_offers()
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await _pass_wall(hz)
		await _sling(hz)
		await _cut_line(hz)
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
	await _world_opens_it()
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
	_t.eq("in world 1 the chain counts as far as ever", _tree([]).chain_cap(), Chain.COMBO_CAP)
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
	_t.eq("a pilot without rows is owed none", CraftTurns.due("nobody", 4), 0)


func _chain_grows() -> void:
	var blows := []
	for step in 5:
		var chain := Chain.new()
		chain.cap = Chain.COMBO_CAP if T.plant_active("--plant-lid") else CraftTurns.chain_cap(mini(step + 1, 4), step == 4)
		for i in 40:
			chain.link(true, false)
		blows.append("%.1f" % chain.multiplier())
	_t.eq("a chain of forty hits harder in every world", blows, ["2.5", "3.4", "4.3", "5.5", "7.9"])
	_t.eq("no door but the last makes it longer", CraftTurns.chain_cap(2, true), CraftTurns.chain_cap(2))
	for pilot: String in UpgradeTree.TREES:
		var tree := UpgradeTree.new()
		tree.reset(pilot)
		var told := []
		tree.chain_grew.connect(func(cap: int): told.append(cap))
		var caps := [tree.chain_cap()]
		for world in [2, 3, 4]:
			tree.open_turns(world)
			caps.append(tree.chain_cap())
		tree.open_turns(4, true)
		caps.append(tree.chain_cap())
		if T.plant_active("--plant-by-turns"):
			caps = range(5).map(func(step): return CraftTurns.CHAIN_CAPS[mini(step, CraftTurns.rows(pilot).size())])
		_t.eq("%s's chain grows with the world, taken or not" % pilot, caps, CraftTurns.CHAIN_CAPS)
		_t.eq("and the ball is told each time", told, CraftTurns.CHAIN_CAPS.slice(1))
		tree.reset(pilot)
		_t.eq("a new run starts short again", tree.chain_cap(), CraftTurns.CHAIN_CAPS[0])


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


func _wall(at: Vector3, size := Vector3(1, 40, 40)) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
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
	var fall: float = Tuning.new().f("gravity")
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
			# Climbing after the launch trades speed for height, so the height is counted back in.
			var climbed := maxf(0.0, ball.linear_velocity.length_squared() + 2.0 * fall * ball.global_position.y)
			slowest = minf(slowest, sqrt(climbed))
		_t.check("lap %d: the wall takes no speed at %d Hz" % [lap, hz], slowest >= came.length() - 0.3, "slowest %.2f of %.2f" % [slowest, came.length()])
		exits.append(launches[lap].length() if launches.size() > lap else 0.0)
	_t.near("a new wall adds the push at %d Hz" % hz, exits[0], came.length() + Augments.PASS_PUSH, 0.6)
	_t.near("the same wall again adds nothing at %d Hz" % hz, exits[1], came.length(), 0.6)
	ball.free()
	wall.free()


# An own pole never takes speed, wherever it stands and however long the line is held.
func _sling(hz: int) -> void:
	var floor_body := _wall(Vector3(0.0, -Tuning.RADIUS - 0.5, 0.0), Vector3(300, 1, 300))
	var kit := Kit.new()
	kit.tree = _tree([] if T.plant_active("--plant-hang") else [STANDING])
	kit.set_on(Augments.GRAPPLE, true)
	var ball := Rigid.new()
	ball.intent = Intent.new()
	ball.kit = kit
	ball.setup(Tuning.new(), BallState.new())
	root.add_child(ball)
	ball.set_active(true)
	var fall: float = Tuning.new().f("gravity")
	var free_speed := {}
	for row in [["ahead", 30.0, 0.0, Vector3(0, 4, -24)], ["a little aside", 30.0, 0.0, Vector3(4, 4, -24)], ["at a crawl", 6.0, 0.0, Vector3(0, 4, -20)],
			["high up", 30.0, 30.0, Vector3(0, 4, -24)], ["wide", 30.0, 0.0, Vector3(20, 4, -24)]]:
		var start := Vector3(0.0, float(row[2]), 0.0)
		var came: Vector3 = Vector3.FORWARD * float(row[1])
		ball.teleport(start, came)
		ball.linear_velocity = came
		free_speed[row[0]] = came.length()
		for i in roundi(hz * (2.5 if row[0] == "wide" else 0.8)):
			await physics_frame
			free_speed[row[0]] = minf(free_speed[row[0]], sqrt(maxf(0.0, ball.linear_velocity.length_squared() + 2.0 * fall * (ball.global_position.y - start.y))))
		var pole := Poles.Pole.new()
		for group in [Augments.STAKE_GROUP, Augments.ANCHOR_GROUP, Augments.WORLD_ANCHOR_GROUP]:
			pole.add_to_group(group)
		root.add_child(pole)
		pole.global_position = start + row[3]
		ball.teleport(start, came)
		ball.linear_velocity = came
		await physics_frame
		Augments.attach(kit, start, pole.global_position, Vector3.UP, pole)
		ball.intent.harpoon_held = true
		var slowest := INF
		var let_go := Vector3.ZERO
		for i in roundi(hz * 2.5):
			await physics_frame
			var v: Vector3 = ball.linear_velocity
			slowest = minf(slowest, sqrt(maxf(0.0, v.length_squared() + 2.0 * fall * (ball.global_position.y - start.y))))
			if not kit.hooked:
				let_go = v
				break
		var free: float = free_speed[row[0]]
		_t.check("%s: the pole takes no speed at %d Hz" % [row[0], hz], slowest >= free - 0.3, "slowest %.2f, rolling free %.2f" % [slowest, free])
		if row[0] != "wide":
			var flat := Vector2(let_go.x, let_go.z).length()
			_t.check("%s: it lets go faster and rising at %d Hz" % [row[0], hz], flat >= came.length() + 5.0 and let_go.y > 11.0, "left at %s" % let_go)
		kit.drop_line("reset")
		ball.intent.harpoon_held = false
		pole.free()
	ball.free()
	floor_body.free()


# A pole behind something solid: the line lets go and the ball keeps what it had.
func _cut_line(hz: int) -> void:
	var kit := Kit.new()
	kit.tree = _tree([STANDING])
	kit.set_on(Augments.GRAPPLE, true)
	var ball := Rigid.new()
	ball.intent = Intent.new()
	ball.kit = kit
	ball.setup(Tuning.new(), BallState.new())
	root.add_child(ball)
	ball.set_active(true)
	for row in [["behind a wall from the start", 0.0, 6.0], ["a rim that rises into the line", 6.0, 5.6]]:
		var start := Vector3(0.0, 700.0 + float(row[1]), 0.0)
		var wall := _wall(Vector3(0.0, 700.0 + float(row[2]) * 0.5 - 5.0, -20.0), Vector3(40.0, float(row[2]) + 10.0, 1.0))
		if T.plant_active("--plant-pressed"):
			wall.collision_layer = Augments.ENEMY_MASK
			ball.collision_mask |= Augments.ENEMY_MASK
		var pole := Poles.Pole.new()
		for group in [Augments.STAKE_GROUP, Augments.ANCHOR_GROUP, Augments.WORLD_ANCHOR_GROUP]:
			pole.add_to_group(group)
		root.add_child(pole)
		pole.global_position = Vector3(0.0, 707.0, -34.0)
		var came := Vector3.FORWARD * 12.0
		ball.teleport(start, came)
		ball.linear_velocity = came
		await physics_frame
		Augments.attach(kit, start, pole.global_position, Vector3.UP, pole)
		ball.intent.harpoon_held = false
		var end := ""
		var before := came
		var after := Vector3.ZERO
		for i in roundi(hz * 1.6):
			before = ball.linear_velocity
			await physics_frame
			if not kit.hooked:
				end = kit.line_end
				after = ball.linear_velocity
				break
		_t.eq("%s: the line lets go at %d Hz" % [row[0], hz], end, "let_go")
		_t.check("%s: short of the wall at %d Hz" % [row[0], hz], ball.global_position.z > -19.5 + Tuning.RADIUS, "ball at %s" % ball.global_position)
		_t.check("%s: nothing is taken from the ball at %d Hz" % [row[0], hz], Vector2(after.x, after.z).length() >= Vector2(before.x, before.z).length() - 0.1,
			"%s, then %s" % [before, after])
		kit.drop_line("reset")
		pole.free()
		wall.free()
	ball.free()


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
	var slab := _wall(Vector3(0.0, 400.0, 0.0), Vector3(400, 1, 400))
	_game.player.reset_to(Vector3(0.0, 401.6, 0.0))
	var rewarded: int = _game.run.class_rewarded
	_game.events.heft_class_changed.emit(rewarded + 1, 0.0)
	_t.eq("an upgrade for weight waits in that park", _game.run.class_rewarded, rewarded)
	await _put_off()
	_t.eq("the choice is taken", tree.turns, [STANDING] as Array[String])
	await _only_the_turn()
	slab.free()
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
	_t.eq("the upgrades did not move", tree.picks.slice(0, before.size()), before)


# The wait between two choices is over all this time: only the rule under test keeps a card away.
func _wait_is_over() -> void:
	var wait: ChoiceWait = _game.flow.choice_wait
	for i in 60:
		wait.step(ChoiceWait.STEERED_S, true, 1.0, true)
		await physics_frame


func _put_off() -> void:
	var shop = _game.get_node("Workshop")
	if T.plant_active("--plant-lost-later"):
		shop.pick.later.disconnect(shop.put_off)
		shop.pick.later.connect(shop.close_pick)
		var _linked := Signal(shop.pick, &"later").connect(shop.open_pick)
	shop.armed = true
	_game.player.source.hold = {"brake_held": true}
	await _until(func(): return _game.flow.slow())
	shop.open_pick()
	_t.check("the turn's card opens", shop.pick.is_open() and shop.pick.depth < 0)
	shop.pick.later.emit()
	await _wait_is_over()
	_t.check("put off, it stays away for this stop", _game.flow.slow() and not shop.pick.is_open(),
		"open %s, brake %s, down %s, slow %s" % [shop.pick.is_open(), _game.player.intent.brake_held, _game.player.state.grounded, _game.flow.slow()])
	_game.player.source.hold = {}
	for i in 10:
		await physics_frame
	_t.check("nor when only the brake is let go", not shop.pick.is_open())
	_game.player.set_velocity_now(Vector3.FORWARD * 20.0, "test")
	await _until(func(): return not _game.flow.slow())
	await process_frame
	await process_frame
	_game.player.source.hold = {"brake_held": true}
	_game.flow.choice_wait.step(ChoiceWait.STEERED_S, true, 1.0, true)
	await _until(func(): return shop.pick.is_open())
	_t.check("the next stop brings it back", shop.pick.is_open() and shop.pick.depth < 0)
	shop.open_pick()
	shop.choose(0)
	shop.armed = false
	_game.player.source.hold = {}


func _only_the_turn() -> void:
	var shop = _game.get_node("Workshop")
	var tree = _game.player.tree
	var flow = _game.flow
	var gift: Dictionary = _game.run.start_pick.duplicate(true)
	_game.run.start_pick = {"options": StartPicks.draw(SABLE, 7, 0), "rerolls_left": 0, "taken": "", "deferred": true}
	_game.bot_driven = false
	_t.check("a start gift is still waiting", _game.run.start_pick_pending())
	tree.max_depth = UpgradeTree.DEPTHS
	tree.open_checkpoint()
	_t.check("so is an upgrade", tree.pending() and not tree.turn_pending())
	if T.plant_active("--plant-second-card"):
		_game.run.stage = 4
	shop.armed = true
	_game.player.source.hold = {"brake_held": true}
	await _until(func(): return flow.slow())
	flow.show_start_card()
	await _wait_is_over()
	_t.check("neither opens in the park of the turn", flow.slow() and not shop.pick.is_open() and not flow.start_pick_open())
	_game.run.stage = 4
	_game.flow.choice_wait.step(ChoiceWait.STEERED_S, true, 1.0, true)
	await _until(func(): return shop.pick.is_open())
	_t.check("the upgrade opens in the next park", shop.pick.is_open() and shop.pick.depth > 0)
	shop.choose(0)
	_game.flow.choice_wait.step(ChoiceWait.STEERED_S, true, 1.0, true)
	# Where racks still lie ahead the gift hangs on the first one the ball reaches, and no card asks for it.
	if flow.gift_on_hooks():
		for i in 20:
			await physics_frame
		_t.check("then the gift is left to the next rack", _game.run.start_pick_pending() and not flow.start_pick_open())
	else:
		await _until(func(): return flow.start_pick_open())
		_t.check("then the gift", flow.start_pick_open(), "due %s, waiting %s, pending %s, held back %s, slow %s, picks %s of %s" % [
			shop.kit_pick_due(), _game.run.start_pick_pending(), tree.pending(), flow.pick_waiting(), flow.slow(), tree.picks.size(), tree.allowed])
	_game.run.start_pick = gift
	_game.run.stage = 3
	shop.armed = false
	_game.bot_driven = true
	flow.show_start_card()
	_game.player.source.hold = {}


func _rack() -> void:
	var poles = _game.combat.poles
	poles.fold()
	for i in 4:
		await process_frame
	var rig = _game.find_child(TurnRig.NODE, true, false)
	_t.check("the turn is on the ball", rig != null)
	if rig == null:
		return
	var racked: Array = rig.poles()
	_t.eq("three poles on the rack", racked.filter(func(p): return p.is_visible_in_tree()).size(), 3)
	# The hand-built ball puts out strange parts every so often, and each settle() looks once.
	var fitted: Node3D = rig
	var craft: CraftBall = fitted.get_parent().get_node_or_null(CraftBall.NODE_NAME)
	if _t.check("the ball is the hand-built one", craft != null):
		for i in 2:
			craft.settle()
	var layers: Array[int] = []
	for pole: Node3D in racked:
		for view: MeshInstance3D in pole.find_children("*", "MeshInstance3D", true, false):
			layers.append(view.layers)
	var _lit := _t.check("the poles stay in sight on it", layers.size() >= 3 and not layers.has(0), "layers %s" % [layers])
	var room: AABB = TurnRig.PLACES[1]["box"].grow(0.03)
	for pole in racked:
		for view in pole.get_children():
			var box: AABB = rig.global_transform.affine_inverse() * view.global_transform * view.get_aabb()
			_t.check("a pole stays in its place", room.encloses(box), "%s in %s" % [box, room])
	poles.stand(_game.player.ball_position() + Vector3(0.0, 0.0, 40.0), Vector3.UP)
	for i in 3:
		await process_frame
	_t.eq("one thrown, one fewer", racked.filter(func(p): return p.visible).size(), 2)
	poles.fold()


func _slope_near() -> void:
	var deck := _wall(Vector3(0.0, 450.0, 0.0), Vector3(400, 1, 400))
	var side := _wall(Vector3(2.1, 460.0, 0.0), Vector3(1, 20, 400))
	_game.player.reset_to(Vector3(0.0, 451.6, 0.0), Vector3.FORWARD * 25.0)
	for i in 6:
		await physics_frame
	_t.check("a wall is in reach", _game.player.face_in_reach())
	var before: int = _game.combat.poles.nodes.size()
	_game.player.source.press = {"mount_pressed": true}
	for i in 6:
		await physics_frame
	_t.check("at speed the key never plants the ball", not _game.player.kit.mounted and _game.player.state.velocity.length() > 20.0,
		"mounted %s, %.1f m/s" % [_game.player.kit.mounted, _game.player.state.velocity.length()])
	_t.eq("it throws", _game.combat.poles.nodes.size(), before + 1)
	var kit = _game.player.kit
	var pole = _game.combat.poles.nodes.back()
	pole.global_position += Vector3.LEFT * 9.0
	for i in 3:
		await physics_frame
		await process_frame
	if T.plant_active("--plant-lost-pole"):
		kit.fresh_left = 0.0
		await physics_frame
		await process_frame
	_t.check("the hook finds the pole just thrown, off the aim", kit.aim.get("body") == pole, "aim %s" % kit.aim)
	deck.free()
	side.free()


func _until(done: Callable) -> void:
	for i in 360:
		if done.call():
			return
		await physics_frame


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
	await _rack()
	await _slope_near()
	var deck := _wall(Vector3(0.0, 500.0, 0.0), Vector3(400, 1, 400))
	await physics_frame
	await physics_frame
	var high := Vector3(0.0, 525.0, 0.0)
	poles.step(1.0)
	var tall = poles.throw(high, Vector3.FORWARD, 30.0)
	deck.free()
	_t.check("thrown from the air a pole is as tall as the ball is high", tall != null and tall.global_position.y > high.y + 2.0,
		"ball %s, pole %s, out %s" % [high, tall.global_position if tall != null else null, tall.out if tall != null else null])
	_game.events.stage_content_cleared.emit("test")
	_t.eq("they go with the park", poles.nodes.size(), 0)
	await physics_frame
