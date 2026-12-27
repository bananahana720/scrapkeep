extends "res://tools/bot_run.gd"

# A computer player's run in which it may bet cogs before each Warden (src/build/warden_bet.gd).
#   godot --headless --fixed-fps 90 --path . --script res://tools/bet_run.gd -- --out=<dir> --policy=skipper --seeds=1 --bets=judge
# --bets=never|judge|0|1|2: never, the step worth most to this player, or always that step if the purse allows it.
# --rings=spend: it also buys at the racks. Takes every option of bot_run.gd. Writes bets-<seed>.ndjson, a line a fight.

const WardenBet := preload("res://src/build/warden_bet.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const Parts := preload("res://src/build/parts.gd")

# What a player expects before the first Warden: this many hits, trusted like one fight they remember.
const FIRST_GUESS_HITS := 3.0
# The rarity a step wins, as the tier the rack's own prices know.
const PRIZE_TIERS := [1, 2, 3]

var _bets: FileAccess
var _row := {}
var _past: Array[int] = []


# What a step is worth in cogs to somebody who was hit `past` times in earlier fights: the chance to keep the promise
# times the price of such a part on the rack, less the bet.
static func worth(stage: int, step: int, past: Array[int]) -> float:
	var mean := FIRST_GUESS_HITS
	for hits in past:
		mean += hits
	mean /= past.size() + 1.0
	var chance := 0.0
	var term := exp(-mean)
	for hits in int(WardenBet.STEPS[step]["hits"]) + 1:
		chance += term
		term *= mean / (hits + 1.0)
	return chance * RingRows.part_price(stage, PRIZE_TIERS[step]) - WardenBet.price(stage, step)


func _physics_process(delta: float) -> bool:
	if _bets == null and _driver != null and _game != null and _game.build != null:
		_bets = FileAccess.open(_out.path_join("bets-%d.ndjson" % _seeds[_index]), FileAccess.WRITE)
		if _settings.has("rings"):
			_driver.ring_policy = _settings["rings"]
		_game.events.warden_engaged.connect(_on_engaged)
		_game.events.beacon_unsealed.connect(func(_stage: int): _write(true))
	return super(delta)


func _before_game_free() -> void:
	super()
	if _bets == null:
		return
	_write(false)
	_bets.store_line(JSON.stringify({"k": "end", "outcome": _driver.outcome, "stage": _game.run.stage,
		"cogs": _game.run.cogs, "earned": _game.run.earned_cogs, "spent": _game.run.spent_cogs}))
	_bets.close()
	_bets = null
	_past.clear()


func _on_engaged(stage: int) -> void:
	var run = _game.run
	var bet = _game.build.warden_bet
	var step := _choose(stage, bet)
	_row = {"k": "fight", "stage": stage, "cogs": run.cogs, "earned": run.earned_cogs, "rack": RingRows.part_price(stage),
		"health": snappedf(run.hp / run.max_hp, 0.01), "step": step if step >= 0 and bet.place(step) else -1}


func _choose(stage: int, bet) -> int:
	var wish: String = _settings.get("bets", "judge")
	if wish.is_valid_int():
		return int(wish)
	var best := -1
	var most := 0.0
	if wish == "judge":
		for step in WardenBet.STEPS.size():
			var gain := worth(stage, step, _past)
			if bet.can_place(step) and gain > most:
				most = gain
				best = step
	return best


# The bet listens before this does, so on a win it is settled here.
func _write(won: bool) -> void:
	if _row.is_empty():
		return
	var bet = _game.build.warden_bet
	_row["hits"] = bet.hits
	_row["won"] = won
	_row["kept"] = bool(bet.last.get("kept", false))
	_row["part"] = Parts.rarity_of(bet.last["part"]) if bet.last.get("part", "") != "" else ""
	_bets.store_line(JSON.stringify(_row))
	_bets.flush()
	if won:
		_past.append(int(bet.hits))
	_row = {}
