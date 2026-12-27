extends SceneTree

# A bet before a Warden takes its price once, counts only the blows of that fight, and pays only for a promise that was kept.
# PLANT --plant-pays-anyway -> [one hit too many wins nothing]

const GameEvents := preload("res://src/core/game_events.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const WardenBet := preload("res://src/build/warden_bet.gd")
const T := preload("res://tests/support/t.gd")


class Purse:
	extends RefCounted

	var stage := 2
	var cogs := 1000
	var won: Array[String] = []

	func alive() -> bool:
		return true

	func spend_cogs(amount: int) -> bool:
		cogs -= amount
		return true

	func add_part(part_id: String, _source: String) -> void:
		won.append(part_id)


var _t := T.new("warden_bet_test")
var _plant := OS.get_cmdline_user_args().has("--plant-pays-anyway")


func _initialize() -> void:
	for step in WardenBet.STEPS.size():
		var most := int(WardenBet.STEPS[step]["hits"])
		var kept := _fight(step, most)
		_t.eq("step %d: as many hits as promised still wins" % step, kept.won.size(), 1)
		_t.eq("step %d: it costs its price once" % step, kept.cogs, 1000 - WardenBet.price(2, step))
		var broken := _fight(step, most if _plant else most + 1)
		_t.eq("one hit too many wins nothing", broken.won.size(), 0)
		_t.eq("step %d: a broken promise costs the cogs and no more" % step, broken.cogs, 1000 - WardenBet.price(2, step))
	_t.eq("the middle bet costs what a plain part costs", WardenBet.price(2, 1), RingRows.part_price(2))
	_t.eq("without a bet nothing is won", _fight(-1, 0).won.size(), 0)
	_edges()
	quit(_t.verdict())


func _fight(step: int, hits: int) -> Purse:
	var purse := Purse.new()
	var events := GameEvents.new()
	var bet := _bet(purse, events)
	events.player_hit.emit(10.0, "a machine on the way")
	events.warden_engaged.emit(2)
	if step >= 0:
		_t.check("step %d can be bet as the Warden wakes" % step, bet.place(step))
		_t.check("it cannot be bet twice", not bet.place(step))
	for i in hits:
		events.player_hit.emit(10.0, "the Warden")
	events.beacon_unsealed.emit(2)
	events.beacon_unsealed.emit(2)
	events.free()
	return purse


func _edges() -> void:
	var purse := Purse.new()
	var events := GameEvents.new()
	var bet := _bet(purse, events)
	purse.cogs = WardenBet.price(2, 0) - 1
	_t.check("a purse that is too small bets nothing", not bet.place(0))
	purse.cogs = 1000
	events.warden_engaged.emit(2)
	events.player_hit.emit(10.0, "the Warden")
	_t.check("no bet once the first blow has landed", not bet.place(0))
	events.stage_entered.emit(3, false)
	_t.check("the next park takes a new bet", bet.place(0))
	_t.eq("the new bet starts with all its hits", bet.hits_left(), 4)
	events.free()


func _bet(purse: Purse, events) -> WardenBet:
	var bet := WardenBet.new()
	bet.setup(purse, events, func(_rarities: Array) -> String: return "a part")
	return bet
