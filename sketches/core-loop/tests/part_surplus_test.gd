extends SceneTree

@warning_ignore_start("return_value_discarded")

# One part more than the ball can hold.
#   (a) for every part with a limit: it never goes on the ball, pays cogs once and is said;
#   (b) a part whose limit is a share of something, and not a count, has no last copy;
#   (c) a burden pays nothing; a saved run that holds more keeps them;
#   (d) the card names it each time, with what it paid;
#   (e) the shop takes no cogs for one, on any of its three shelves;
#   (f) the tape that doubles the next part is not spent on a last copy; after the run's end nothing is paid or said to be;
#   (g) a rack sells the last copy that fits, and shuts the hook once the ball is full;
#   (h) no stake and no far cache draws a part that the ball is full of.

const Activities := preload("res://src/world/activities.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CodexBanner := preload("res://src/presentation/codex_banner.gd")
const Combat := preload("res://src/combat/combat.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const PartDef := preload("res://src/build/part_def.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Parts := preload("res://src/build/parts.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const RunState := preload("res://src/core/run_state.gd")
const Shop := preload("res://src/build/shop.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("part_surplus_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	game.ctx.calm = true
	var flow: Flow = game.flow
	flow.press_start()
	flow.choose_class(0)
	var run: RunState = game.run
	# Only the run itself is asked here. The rest of the game would put every part on.
	var told: Array = []
	var gained: Array = []
	Signal(run.events, "part_surplus").connect(func(id: String, paid: int) -> void: told.append([id, paid]))
	Signal(run.events, "part_gained").connect(func(id: String, _from: String) -> void: gained.append(id))
	var counted := 0
	var shared := 0
	for id: String in Parts.ids():
		var def: PartDef = Parts.def(id)
		var most := PartDef.MAX_LEVEL if not def.levels.is_empty() else int(def.stack_cap) if def.stack_rule in ["linear", "capped"] else 0
		told.clear()
		gained.clear()
		if most < 1:
			shared += 1
			run.parts.assign(_copies(id, 9))
			run.add_part(id, "test")
			_t.check("(b) %s goes on again" % id, run.parts.count(id) == 10 and told.is_empty())
			continue
		counted += 1
		run.parts.assign(_copies(id, most - 1))
		run.add_part(id, "test")
		_t.check("(a) %s: the last that fits goes on" % id, run.parts.count(id) == most and told.is_empty())
		var cogs: int = run.cogs
		gained.clear()
		run.add_part(id, "test")
		var paid: int = run.cogs - cogs
		_t.check("(a) %s: one more does not" % id, run.parts.count(id) == most and gained.is_empty(), "%d of %d" % [run.parts.count(id), most])
		_t.check("(a) %s: it pays and is said once" % id, told == [[id, paid]] and (paid > 0) != Parts.is_burden(id), str(told))
		run.parts.assign(_copies(id, most + 2))
		run.add_part(id, "test")
		_t.eq("(c) %s: a run that holds more keeps them" % id, run.parts.count(id), most + 2)
	_t.check("both kinds were asked", counted > 0 and shared > 0, "%d and %d" % [counted, shared])
	_said(game)
	_shop(game)
	_rack(game)
	_doubled(game)
	_drawn(run)
	run.parts.clear()
	game.free()
	quit(_t.verdict())


# One copy of every part: what holds no more than one is full, and the prizes drawn now are others.
func _drawn(run: RunState) -> void:
	var was: Resource = run.class_def
	var full: Array[String] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for pilot: ClassDef in ClassDef.all():
		run.class_def = pilot
		run.parts.assign(Parts.ids())
		for id: String in Activities.far_pool(pilot.id, run.parts):
			if Parts.stacked_out(id, run.parts):
				full.append("far cache %s" % id)
		for turn: int in 90:
			var id := String(StakeDevices.make_offer("trade_chest", 1 + turn % 3, "cogs", run, rng)["win"])
			if Parts.stacked_out(id, run.parts):
				full.append("stake %s" % id)
	run.class_def = was
	_t.check("(h) no stake or far cache draws a part the ball is full of", full.is_empty(), str(full.slice(0, 6)))


func _said(game: Game) -> void:
	var run: RunState = game.run
	var banner: CodexBanner = game.presentation.banner
	var id := _limited()
	game.presentation.auto_banner = true
	run.parts.assign(_copies(id, _most(id)))
	for time: int in 2:
		banner.dismiss()
		run.add_part(id, "pickup")
		_t.check("(d) time %d its card comes up, or waits for a calm moment" % (time + 1), banner.showing() or banner.has_queued(Presentation.SURPLUS_CARD + id))
	var words := Presentation.surplus_card(id, 150)
	_t.check("(d) it names the part and what it paid", words["title"] == Parts.display_name(id) and str(words["detail"]).contains("150 cogs"), str(words))


func _shop(game: Game) -> void:
	var run: RunState = game.run
	var id := _limited()
	var shop: Shop = game.build.shop
	shop.inside = true
	shop.shelf.assign([{"part_id": id, "sold": false}])
	run.parts.assign(_copies(id, _most(id)))
	run.cogs = 99999
	var answer := shop.buy(0)
	_t.check("(e) the shop keeps it and takes nothing", not answer["ok"] and answer["reason"] == Shop.CAPPED and run.cogs == 99999, str(answer))
	shop.top = {"part_id": id, "lock_class": 0, "sold": false}
	shop.tri_terminal.assign([{"part_id": id, "sold": false}])
	shop.tri_terminal_closed = false
	for other: Dictionary in [shop.buy_top(), shop.buy_tri_terminal(0)]:
		_t.check("(e) nor do its other shelves", not other["ok"] and other["reason"] == Shop.CAPPED and run.cogs == 99999, str(other))


func _rack(game: Game) -> void:
	var run: RunState = game.run
	var id := _limited()
	var most := _most(id)
	var racks: HookRacks = game.build.racks
	racks.clear()
	# Off to one side, so that the ball does not touch the piece.
	var player: Player = game.player
	var ball: Vector3 = player.ball_position()
	var hook: HookRacks.Hook = racks.hang_dear(ball + Vector3.RIGHT * 12.0, Vector3.BACK, id, 1).hooks[0]
	var sells: Array[bool] = []
	for held: int in [most - 1, most]:
		run.parts.assign(_copies(id, held))
		racks.step(ball, Vector3.ZERO, HookRacks.DEAR_WAIT_S + 1.0)
		sells.append(hook.open)
	_t.eq("(g) a rack sells the last that fits and no more", sells, [true, false])
	racks.clear()


func _doubled(game: Game) -> void:
	var id := _limited()
	var most := _most(id)
	var run: RunState = game.run
	run.clear_consumables()
	run.add_consumable(Consumables.DUPLICATOR_SPOOL)
	var combat: Combat = game.combat
	combat.use_consumable()
	run.parts.assign(_copies(id, most - 1))
	var cogs: int = run.cogs
	run.add_part(id, "pickup")
	_t.check("(f) the last copy comes alone and the tape stays", run.parts.count(id) == most and run.cogs == cogs and Consumables.duplicator_armed(run))
	run.parts.clear()
	run.add_part(id, "pickup")
	_t.check("(f) and doubles one that fits twice", run.parts.count(id) == 2 and not Consumables.duplicator_armed(run))
	var told: Array = []
	Signal(run.events, "part_surplus").connect(func(_id: String, paid: int) -> void: told.append(paid))
	run.parts.assign(_copies(id, most))
	run.damage(99999.0, "chaser")
	run.add_part(id, "pickup")
	_t.check("(f) a run that is over is paid nothing", not run.alive() and told == [0] and run.cogs == cogs, str(told))


static func _limited() -> String:
	for id: String in Parts.ids():
		var def: PartDef = Parts.def(id)
		if def.levels.is_empty() and def.stack_rule == "linear" and def.stack_cap >= 2.0 and not Parts.is_burden(id):
			return id
	return ""


static func _most(id: String) -> int:
	var def: PartDef = Parts.def(id)
	return int(def.stack_cap)


static func _copies(id: String, count: int) -> Array[String]:
	var out: Array[String] = []
	for i: int in count:
		out.append(id)
	return out
