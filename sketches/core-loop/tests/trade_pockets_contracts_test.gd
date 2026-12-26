extends SceneTree
# PLANT --plant-open-in-fight -> [in a fight its light is out]

const Game := preload("res://src/game.gd")
const Trade := preload("res://src/world/trade_pockets.gd")
const Library := preload("res://src/world/pockets/pocket_library.gd")
const Stake := preload("res://src/world/stake_devices.gd")
const Parts := preload("res://src/build/parts.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
var t := preload("res://tests/support/t.gd").new("trade_pockets_contracts_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	Harness.start_run(game)
	await process_frame
	_draws()
	_auction()
	_shut_in_a_fight(Trade.SALVAGE_AUCTION)
	_shut_in_a_fight(Trade.OVERTIME_CONTRACT)
	_double_shift()
	_live_double_shift()
	game.free()
	quit(t.verdict())


func _device(kind: String):
	for key in 64:
		if Trade.contract_for_stage(1, key).id == kind:
			game.run.run_seed = key
			break
	game.run.trade_contracts = Trade.empty_contracts(1)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	game.world.interact.finish_build()
	for device in game.world.interact.devices:
		if device.get_meta("trade_contract", "") == kind:
			return device
	return null


# No deal is offered while somebody fights the player. Outside a fight its words come only with the key that takes it.
func _shut_in_a_fight(kind: String) -> void:
	var device = _device(kind)
	if not t.check("%s: it stands there" % kind, device != null):
		return
	var interact = game.world.interact
	var busy = game.ctx.screen_busy
	game.run.cogs = 200
	game.player.reset_to(device.reach_point())
	device.show_prompt(false)
	t.check("%s: without the key it shows its sign alone" % kind, device.prompt.parts()["title"] == "" and device.prompt.parts()["detail"] == "" and device.prompt.keycap == "" and not device.prompt.is_empty())
	device.show_prompt(true)
	t.check("%s: its words name the key" % kind, device.prompt.parts()["title"] != "" and device.prompt.keycap != "", device.prompt.keycap)
	t.check("%s: with nobody near the key takes it" % kind, interact.find_target() == device)
	var struck := Node3D.new()
	root.add_child(struck)
	struck.global_position = game.player.shown_position()
	if not t.plant_active("--plant-open-in-fight"):
		game.ctx.events.enemy_struck.emit(struck, "ram", 10.0)
	device.show_prompt(false)
	t.check("%s: in a fight its light is out and nothing hangs over it" % kind, not device.ready_now() and device.prompt.is_empty() and device.prompt.keycap == "")
	t.check("%s: and the key passes it by" % kind, interact.find_target() != device)
	busy.fight_over()
	struck.free()
	t.check("%s: after the fight it is open again" % kind, device.ready_now() and interact.find_target() == device)


func _auction() -> void:
	var run = game.run
	for bid in [40, 90, 160]:
		var device = _device(Trade.SALVAGE_AUCTION)
		if not t.check("auction spawned", device != null):
			return
		run.cogs = 39
		if bid == 40:
			game.player.reset_to(device.reach_point())
			for next in [90, 160, 40]:
				game.player.intent.interact_pressed = true
				game.player.intent.mount_held = true
				game.world.interact.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
				game.player.intent.interact_pressed = false
				game.player.intent.mount_held = false
				game.world.interact.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
				t.check("tap cycles without charging", str(next) in device.words() and run.cogs == 39)
		var count: int = run.parts.size()
		game.world.interact.fire(device)
		t.eq("39 cannot spend the crate", [run.cogs, run.parts.size(), device.spent], [39, count, false])
		run.add_cogs(500)
		t.check("reject arbitrary tiers", not device.select_bid(41))
		t.check("select tier", device.select_bid(bid))
		device.show_prompt(true)
		t.check("bid visible before purchase", str(bid) in str(device.prompt.shown_lines()))
		game.world.interact.fire(device)
		game.world.interact.fire(device)
		t.eq("one charge and one grant", [run.cogs, run.parts.size()], [539 - bid, count + 1])
		if run.parts.size() > count:
			var part: String = run.parts[-1]
			var allowed := ["common"] if bid == 40 else (["rare"] if bid == 90 else ["rare", "relic"])
			t.check("bid grade", Parts.rarity_of(part) in allowed, part)
			t.check("premium impact", bid == 40 or Parts.is_high_impact(part), part)
		run.trade_contracts = Trade.contracts_from_doc(JSON.parse_string(JSON.stringify(Trade.contracts_to_doc(run.trade_contracts))))
		t.check("spent bid stays spent after reload", not Trade.bid_salvage_auction(run, bid).ok)


func _double_shift() -> void:
	var run = game.run
	for end in [90.0, 105.0, 115.0]:
		var device = _device(Trade.OVERTIME_CONTRACT)
		if not t.check("Double Shift spawned", device != null):
			return
		run.stage_time = 60.0
		run.hp = run.max_hp
		var before := [run.hp, run.parts.size(), run.cogs]
		game.world.interact.fire(device)
		t.eq("signing grants and costs nothing", [run.hp, run.parts.size(), run.cogs], before)
		var doc = JSON.parse_string(JSON.stringify(Trade.contracts_to_doc(run.trade_contracts)))
		t.eq("sign time saved", doc.get("signed_at_s"), 60.0)
		t.eq("valid signing time", Trade.validate_contracts_doc(doc, 1), "")
		t.check("negative time rejected", Trade.validate_contracts_doc(doc.merged({"signed_at_s": -1.0}, true), 1) != "")
		run.trade_contracts = Trade.contracts_from_doc(doc)
		var result := Trade.settle_overtime_contract(run, end)
		t.eq("deadline at %s" % end, result.get("won"), end <= 105.0)
		if end <= 105.0:
			t.check("clear pays cogs and part", run.cogs >= before[2] + 140 and run.parts.size() > before[1])
		else:
			t.check("miss costs health and a curse", run.hp < before[0] and run.curse_stacks("overtime_contract_1") == 1)
		var paid := [run.cogs, run.parts.size(), run.hp, run.curse_stacks()]
		run.trade_contracts = Trade.contracts_from_doc(Trade.contracts_to_doc(run.trade_contracts))
		t.check("no repeat", not Trade.settle_overtime_contract(run, end).ok)
		t.eq("no repeated prize or curse", [run.cogs, run.parts.size(), run.hp, run.curse_stacks()], paid)
		doc.erase("signed_at_s")
		run.trade_contracts = Trade.contracts_from_doc(doc)
		t.eq("legacy clock starts at zero", run.trade_contracts.get("signed_at_s"), 0.0)


func _draws() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for world in [1, 2, 3]:
		var ids := []
		for entry in Library.rows_for_world(world):
			if entry.kind == "trade":
				ids.append(entry.id)
		var seen := {}
		var stage: int = game.ctx.stages.last_of(world)
		for i in 256:
			var offer := Trade.draw(Trade.memory(), stage, rng, false)
			if not offer.is_empty():
				if not seen.has(offer.interior_id):
					var memory := Trade.memory()
					offer.tier = 1
					Trade.see(memory, offer)
					t.eq("counter survives save validation", Trade.validate_doc(Trade.to_doc(memory), stage), "")
				seen[offer.interior_id] = true
		t.check("world %d counters only" % world, seen.size() == ids.size() and ids.all(func(id): return seen.has(id)), str(seen))
	var spec: Dictionary = Trade.devices({"family": "risk", "stage": 1})[1]
	spec["id"] = "risk_counter"
	var stake := Stake.new()
	game.add_child(stake)
	stake.setup(game.ctx, game.world.interact, spec)
	t.eq("risk chest rolls rare", Parts.rarity_of(stake.offer.win), "rare")
	t.check("risk chest is high impact", Parts.is_high_impact(stake.offer.win))
	stake.free()


func _live_double_shift() -> void:
	var run = game.run
	for hz in [60, 90, 120]:
		for scenario in ["win", "loss", "floor"]:
			var seconds := 44 if scenario == "win" else 46
			var device = _device(Trade.OVERTIME_CONTRACT)
			if not t.check("live Double Shift spawned", device != null):
				return
			run.curses.clear()
			run.stage_time = 60.0
			run.hp = run.max_hp
			game.world.interact.fire(device)
			for tick in range(seconds * hz):
				run.advance(1.0 / hz)
			var floor_hp := ceilf(run.max_hp * 0.10)
			if scenario == "floor":
				run.hp = floor_hp + 1.0
			var reward := 1 if scenario == "win" else 0
			var hp: float = run.hp if scenario == "win" else maxf(floor_hp, run.hp - roundf(run.max_hp * 0.15))
			var expected := [run.cogs + 140 * reward, run.bonus_cores + reward, run.parts.size() + reward, hp, 1 - reward]
			for attempt in [1, 2]:
				game.ctx.events.stage_cleared.emit(run.stage)
				t.eq("Double Shift %d Hz, %s, clear %d" % [hz, scenario, attempt],
					[run.cogs, run.bonus_cores, run.parts.size(), run.hp, run.curse_stacks("overtime_contract_1")], expected)
