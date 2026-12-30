extends SceneTree

# Whoever pays for a part unseen is told at the ball which one it was: at once, or as soon as the fight is quiet.
# A card on the screen does not hold the name back, and finds that come after it do not push it out of the row.
# A part never seen before has a card of its own, which names it, and an ordinary find still waits for the card that is up.
# PLANT --plant-just-a-find -> the buys at the ball come late or not at all: a card holds them, later finds push them out

const Game := preload("res://src/game.gd")
const Ceremony := preload("res://src/presentation/reward_ceremony.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Hud := preload("res://src/ui/hud.gd")
const PartName := preload("res://src/ui/part_name.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Stake := preload("res://src/world/stake_devices.gd")
const T := preload("res://tests/support/t.gd")
const Trade := preload("res://src/world/trade_pockets.gd")

const SOON_S := 0.4
const LATER_FINDS := ["loose_trigger", "re_rack", "magnet_spool", "loose_trigger"]
const KNOWN := "re_rack"
const NEW := "loose_trigger"
const A_CARD := "a card"
const PLANT := "--plant-just-a-find"

var _t := T.new("blind_buy_name_test")
var _game
var _busy
var _name
# The parts whose card this player has had, as the game remembers them.
var _known: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	Harness.start_run(_game)
	await process_frame
	_busy = _game.ctx.screen_busy
	_name = _game.hud.part_name
	_known = _game.presentation.ceremony._seen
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


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# The game's own cards give way, whatever came up meanwhile.
func _card_up() -> bool:
	_busy.drop_all()
	return _busy.claim(A_CARD, ScreenBusy.Rank.BOSS)


func _gain(part: String, source: String) -> void:
	_game.run.add_part(part, "drop" if T.plant_active(PLANT) else source)


# Every part has been met, nothing waits, and nobody fights.
func _clear() -> void:
	_game.run.parts.clear()
	_busy.fight_over()
	_busy.drop_all()
	_name.clear()
	_game.presentation.ceremony._reset(false)
	_game.presentation.banner.dismiss()
	# A park keeps written words back until its first smash.
	_game.hud.first_words.smash()
	_game.hud._drop_waiting_names()
	for part: String in LATER_FINDS:
		_meet(part)
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if not _busy.only_speech and _busy.settled() and _busy.showing() == "":
			break


func _meet(part: String) -> void:
	_known[part] = true
	_game.presentation.banner.mark_seen(Ceremony.FIND_CARD + part)


func _named(part: String) -> bool:
	return PartName.name_of(part) in " ".join(_name.drawn_words())


# Seconds until the ball says it, INF if it does not within `limit`.
func _until_named(part: String, limit: float) -> float:
	for i in roundi(limit * Engine.physics_ticks_per_second):
		if _named(part):
			return float(i) / Engine.physics_ticks_per_second
		await physics_frame
	return INF


func _auction():
	for key in 64:
		if Trade.contract_for_stage(1, key).id == Trade.SALVAGE_AUCTION:
			_game.run.run_seed = key
			break
	_game.run.trade_contracts = Trade.empty_contracts(1)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_game.world.interact.finish_build()
	for device in _game.world.interact.devices:
		if device.get_meta("trade_contract", "") == Trade.SALVAGE_AUCTION:
			return device
	return null


# The real crate, twice: the first buy teaches the part, the second hands out the same one again.
func _the_auction() -> void:
	var part := ""
	for again in [false, true]:
		var device = _auction()
		if not _t.check("the auction stands", device != null):
			return
		await _clear()
		if part != "":
			_meet(part)
		_game.run.cogs = 500
		device.select_bid(Trade.BIDS[-1])
		_t.check("the bid is taken", device.fire())
		_t.check("the same part again", not again or _game.run.parts[-1] == part, _game.run.parts[-1])
		part = _game.run.parts[-1]
		if again:
			var took: float = await _until_named(part, SOON_S)
			_t.check("the auction: a known part is named at once", took <= SOON_S, "%.2f s" % took)


func _under_a_card(source: String) -> void:
	await _clear()
	_t.check("%s: a card is up" % source, _card_up())
	_gain(KNOWN, source)
	var took: float = await _until_named(KNOWN, SOON_S)
	_t.check("%s: a card does not hold the name back" % source, took <= SOON_S, "%.2f s" % took)
	_t.check("%s: and the name takes no card's place" % source, _busy.showing() != Hud.PART_KEY, _busy.showing())
	_busy.done(A_CARD)
	await _sim(PartName.SHOW_SECONDS + 0.2)
	_t.check("%s: the ball is clear again" % source, not _name.visible)


func _in_a_fight(source: String) -> void:
	await _clear()
	_game.events.fight_phase_changed.emit("a fight", 1, 2)
	_gain(KNOWN, source)
	for part: String in LATER_FINDS:
		if part != KNOWN:
			_game.run.add_part(part, "drop")
	await _sim(1.0)
	_t.eq("%s: no word in a fight" % source, Array(_name.drawn_words()), [])
	_busy.fight_over()
	var took: float = await _until_named(KNOWN, SOON_S)
	_t.check("%s: named as soon as the fight is over, before all later finds" % source, took <= SOON_S, "%.2f s" % took)


func _an_ordinary_find() -> void:
	await _clear()
	_t.check("a card is up", _card_up())
	_game.run.add_part(KNOWN, "drop")
	_t.eq("an ordinary find waits for the card", await _until_named(KNOWN, 1.0), INF)
	_busy.done(A_CARD)
	_t.check("and is named after it", await _until_named(KNOWN, ScreenBusy.SETTLE * 3.0) < INF)


func _a_new_part() -> void:
	await _clear()
	_known.erase(NEW)
	_game.run.add_part(NEW, "salvage_auction")
	_t.check("a new part has its own card", _game.presentation.has_find_card(NEW))
	_t.eq("which names it, not the ball", await _until_named(NEW, 1.0), INF)
