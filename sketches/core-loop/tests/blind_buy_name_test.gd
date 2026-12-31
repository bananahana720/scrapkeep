extends SceneTree

# guards: src/ui/hud.gd _name_blind_buy
# slow: the real auction, then two ways to buy, each once under a card and once in a fight, and every name stands its whole time
# Whoever pays for a part unseen is told at the ball which one it was: at once, or as soon as the fight is quiet.
# A card on the screen does not hold the name back, and finds that come after it do not push it out of the row.
# A part never seen before has a card of its own, which names it, and an ordinary find still waits for the card that is up.
# PLANT --plant-just-a-find -> [salvage_auction: a card does not hold the name back], [trade_chest: named as soon as the fight is over, before all later finds]

const Banner := preload("res://src/presentation/codex_banner.gd")
const Ceremony := preload("res://src/presentation/reward_ceremony.gd")
const Events := preload("res://src/core/game_events.gd")
const FirstWords := preload("res://src/ui/first_words.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Hud := preload("res://src/ui/hud.gd")
const Interact := preload("res://src/world/interact.gd")
const PartName := preload("res://src/ui/part_name.gd")
const Parts := preload("res://src/build/parts.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const Relics := preload("res://src/build/relics.gd")
const RunState := preload("res://src/core/run_state.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const Stake := preload("res://src/world/stake_devices.gd")
const T := preload("res://tests/support/t.gd")
const Trade := preload("res://src/world/trade_pockets.gd")

const SOON_S := 0.4
const READY_S := 10
const KNOWN := "re_rack"
const LATER_FINDS: Array[String] = ["loose_trigger", "magnet_spool", "loose_trigger", "magnet_spool"]
const NEW := "patch_tether"
const A_CARD := "a card"
const PLANT := "--plant-just-a-find"

# The name and the line under it, read at a glance: two seconds at full strength, not counting the fade.
const READ_S := 2.5

var _t := T.new("blind_buy_name_test")
var _game: Game
var _state: RunState
var _events: Events
var _flow: Flow
var _hud: Hud
var _busy: ScreenBusy
var _name: PartName
var _presentation: Presentation


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var met := _all_but_the_new_one()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_write_met(met)
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	Harness.start_run(_game)
	await process_frame
	_state = _game.run
	_events = _game.events
	_flow = _game.flow
	_hud = _game.hud
	_name = _hud.part_name
	_presentation = _game.presentation
	_busy = get_first_node_in_group(ScreenCards.OWNER)
	var banner: Banner = _presentation.banner
	for part in met:
		banner.mark_seen(Ceremony.FIND_CARD + part)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _sim(1.0)
	await _the_auction()
	for source: String in ["salvage_auction", "trade_chest"]:
		await _under_a_card(source)
		await _in_a_fight(source)
	await _an_ordinary_find()
	await _a_new_part()
	_game.free()
	quit(_t.verdict())


func _expect(label: String, ok: bool, detail := "") -> void:
	var _passed := _t.check(label, ok, detail)


func _all_but_the_new_one() -> Array[String]:
	var out: Array[String] = []
	out.assign(Parts.ids() + Relics.all_ids().map(Relics.part_of))
	out.erase(NEW)
	return out


# What this player has had a card for, as the game reads it at its start.
func _write_met(met: Array[String]) -> void:
	var dir := "user://test-%d" % OS.get_process_id()
	var made := DirAccess.make_dir_recursive_absolute(dir)
	var file := FileAccess.open(dir.path_join(Ceremony.SEEN_FILE), FileAccess.WRITE)
	var wrote := file != null and file.store_string(JSON.stringify(met))
	_expect("the known parts are written down", made == OK and wrote)
	if file != null:
		file.close()


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# The game's own cards give way, whatever came up meanwhile.
func _card_up() -> bool:
	_busy.drop_all()
	return _busy.claim(A_CARD, ScreenBusy.Rank.BOSS)


func _gain(part: String, source: String) -> void:
	_state.add_part(part, "drop" if T.plant_active(PLANT) else source)


# The stage starts over: nothing waits, nobody fights, and the park has had the first smash until which written words are kept.
func _clear() -> void:
	_state.parts.clear()
	_events.stage_entered.emit(1, true)
	_busy.drop_all()
	_name.clear()
	await _settle()


func _settle() -> void:
	var words: FirstWords = _hud.first_words
	words.smash()
	for i in READY_S * Engine.physics_ticks_per_second:
		await physics_frame
		if not _busy.only_speech and _busy.settled() and _busy.showing() == "":
			break


func _named(part: String) -> bool:
	return PartName.name_of(part) in " ".join(_name.drawn_words())


# Seconds until the ball says it, INF if it does not within `limit`.
func _until_named(part: String, limit: float) -> float:
	for i in roundi(limit * Engine.physics_ticks_per_second):
		if _named(part):
			return float(i) / Engine.physics_ticks_per_second
		await physics_frame
	return INF


func _auction() -> Stake:
	for key in 64:
		if Trade.contract_for_stage(1, key).id == Trade.SALVAGE_AUCTION:
			_state.run_seed = key
			break
	_state.trade_contracts = Trade.empty_contracts(1)
	_flow.enter_stage(1, Vector3.ZERO, false)
	var interact: Interact = _game.world.interact
	interact.finish_build()
	for device: Node in interact.devices:
		if device.get_meta("trade_contract", "") == Trade.SALVAGE_AUCTION:
			return device
	return null


# The real crate: a real bid and the part that comes out of it.
func _the_auction() -> void:
	await _clear()
	var device := _auction()
	_expect("the auction stands", device != null)
	if device == null:
		return
	await _settle()
	_state.cogs = 500
	var bid := device.select_bid(Trade.BIDS[-1])
	_expect("the highest bid is taken", bid and device.fire())
	var part: String = _state.parts[-1]
	_expect("the auction: the part has had its card before", not _presentation.has_find_card(part), part)
	var took: float = await _until_named(part, SOON_S)
	_expect("the auction: a known part is named at once", took <= SOON_S, "%.2f s" % took)
	await _sim(READ_S)
	_expect("the auction: and its words stand long enough to read", _named(part), "after %.1f s" % READ_S)


func _under_a_card(source: String) -> void:
	await _clear()
	_expect("%s: a card is up" % source, _card_up())
	_gain(KNOWN, source)
	var took: float = await _until_named(KNOWN, SOON_S)
	_expect("%s: a card does not hold the name back" % source, took <= SOON_S, "%.2f s" % took)
	_expect("%s: and the name takes no card's place" % source, _busy.showing() != Hud.PART_KEY, _busy.showing())
	_busy.done(A_CARD)
	await _sim(PartName.UNREAD_SECONDS + 0.2)
	_expect("%s: the ball is clear again" % source, not _name.visible)


func _in_a_fight(source: String) -> void:
	await _clear()
	_events.fight_phase_changed.emit("a fight", 1, 2)
	_gain(KNOWN, source)
	for part in LATER_FINDS:
		_state.add_part(part, "drop")
	await _sim(1.0)
	_expect("%s: no word in a fight" % source, _name.drawn_words().is_empty(), str(_name.drawn_words()))
	_busy.fight_over()
	var took: float = await _until_named(KNOWN, SOON_S)
	_expect("%s: named as soon as the fight is over, before all later finds" % source, took <= SOON_S, "%.2f s" % took)


func _an_ordinary_find() -> void:
	await _clear()
	_expect("a card is up", _card_up())
	_state.add_part(KNOWN, "drop")
	var early: float = await _until_named(KNOWN, 1.0)
	_expect("an ordinary find waits for the card", early == INF, "%.2f s" % early)
	_busy.done(A_CARD)
	var late: float = await _until_named(KNOWN, ScreenBusy.SETTLE * 3.0)
	_expect("and is named after it", late < INF, "%.2f s" % late)


func _a_new_part() -> void:
	await _clear()
	_state.add_part(NEW, "salvage_auction")
	_expect("a new part has its own card", _presentation.has_find_card(NEW))
	var took: float = await _until_named(NEW, 1.0)
	_expect("which names it, not the ball", took == INF, "%.2f s" % took)
