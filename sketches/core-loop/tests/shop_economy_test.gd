extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Shop := preload("res://src/build/shop.gd")
const Items := preload("res://src/build/items.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const REROLL_BASE: int = Fabricators.COG_PRICES["reroll_base"]


var _game
var _build
var _shop
var _failures := 0
var _ticks := 0
var _phase := 0
var _wait := 0
var _paused_at := 0.0
var _stage_at := 0.0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks == 1:
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.flow.press_start()
		_game.flow.choose_class(1)
		_build = _game.ctx.build
		_shop = _build.shop
		return false
	if _ticks < 12:
		return false
	match _phase:
		0:
			_check_enter()
			_paused_at = _build.clock.difficulty_seconds
			_stage_at = _build.clock.stage_seconds
			_phase = 1
		1:
			_wait += 1
			if _wait >= 20:
				_check_running()
				_check_shelf()
				_check_reroll()
				_check_charges()
				_check_sell()
				_shop.leave()
				return _finish()
	return false


func _check_enter() -> void:
	_shop.enter()
	var offers: Array = _shop.shelf_offers()
	var complete := offers.all(func(o): return o["price"] > 0 and String(o["icon"]).begins_with("cat_") and o["name"] != "")
	_report("enter", offers.size() == Shop.SHELF_SIZE and complete, str(offers))


func _check_running() -> void:
	var moved: float = _build.clock.difficulty_seconds - _paused_at
	var stage_moved: float = _build.clock.stage_seconds - _stage_at
	_report("clock keeps running", moved > 0.1 and stage_moved > 0.1 and not _build.clock_record()["difficulty"]["paused"],
		"20 ticks: difficulty clock +%.2f s, stage clock +%.2f s (the par timer keeps running)" % [moved, stage_moved])


func _check_shelf() -> void:
	var broke: Dictionary = _shop.buy(0)
	var price: int = _shop.shelf_offers()[0]["price"]
	_game.run.add_cogs(price)
	var before: int = _game.run.parts.size()
	var wallet: int = _game.run.cogs
	var bought: Dictionary = _shop.buy(0)
	var again: Dictionary = _shop.buy(0)
	_report("shelf", not broke["ok"] and broke["reason"] == Shop.CANT_AFFORD
			and bought["ok"] and _game.run.parts.size() == before + 1 and _game.run.cogs == wallet - price
			and again["reason"] == Shop.SOLD_OUT,
		str([broke, bought, again]))


func _check_reroll() -> void:
	_game.run.add_cogs(40)
	var price: int = _shop.reroll_price()
	var first: Dictionary = _shop.reroll()
	var second: Dictionary = _shop.reroll()
	var fresh: bool = _shop.shelf_offers().all(func(o): return not o["sold"])
	_report("one reroll", first["ok"] and first["price"] == REROLL_BASE and price == REROLL_BASE and fresh
			and not second["ok"] and second["reason"] == Shop.NO_REROLL,
		str([first, second]))


func _check_charges() -> void:
	_game.run.add_cogs(200)
	var slots: Array = _shop.charge_offers().map(func(o): return o["slot"])
	var prices: Array = []
	var maxes: Array = []
	var results: Array = []
	for i in 3:
		var offer: Dictionary = _shop.charge_offers().filter(func(o): return o["slot"] == "movement")[0]
		prices.append(offer["price"])
		var r: Dictionary = _shop.buy_charge("movement")
		results.append(r["reason"])
		maxes.append(_game.player.abilities.slot("movement").max_charges)
	_report("charge cells", "movement" in slots and "special" in slots and not "weapon" in slots
			and results == [Shop.OK, Shop.OK, Shop.CAPPED] and maxes == [2, 3, 3] and prices[1] > prices[0],
		"Rivet can stock %s; three buys %s at %s cogs; movement max_charges %s" % [slots, results, prices, maxes])


func _check_sell() -> void:
	var run = _game.run
	run.add_part("light_frame", "test")
	run.add_part("cross_split", "test")
	var heft: float = run.heft()
	var parts: int = run.parts.size()
	var wallet: int = run.cogs
	var quote: int = _shop.sell_quote("light_frame")
	var sold: Dictionary = _shop.sell("light_frame")
	var welded: Dictionary = _shop.sell("cross_split")
	_report("sell-back", sold["ok"] and quote > 0 and run.cogs == wallet + quote and run.parts.size() == parts - 1
			and absf(run.heft() - heft) < 0.001
			and not welded["ok"] and welded["reason"] == Shop.WELDED,
		"sold Light Frame for %d (half of %d): heft %.2f -> %.2f (unchanged under armour); Cross Split: %s"
			% [quote, _shop.price("light_frame"), heft, run.heft(), welded["reason"]])


func _finish() -> bool:
	print("shop_economy_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if _failures == 0 else 1)
	return true
