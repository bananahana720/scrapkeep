extends SceneTree

# What the bot's record says about one fight: the lowest health, read on the killing hit too, and for each attack
# how often it was started and landed, what it dealt, what it really cost and what the ball was doing.

const BotFightLog := preload("res://tools/bot_fight_log.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("bot_fight_log_test")


func _initialize() -> void:
	var log := BotFightLog.new()
	log.landed("warden:pulse", 32.0, 16.0, 100.0)
	_t.check("a hit before the fight is not the fight's", log.row.is_empty())
	var row := log.start("warden mind", "stage 6 park_crown", 130.0, 148.0)
	_t.check("the record names its fight", row["against"] == "warden mind" and row["place"] == "stage 6 park_crown", str(row))
	log.started("warden:pulse")
	log.started("warden:pulse")
	log.landed("warden:pulse", 32.0, 14.0, 116.0)
	log.read(140.0)
	_t.eq("the lowest health outlives a repair", row["min_hp"], 116.0)
	_t.check("two started, one landed, and what it cost", row["attacks"]["warden:pulse"] == {"started": 2, "landed": 1, "dealt": 32.0, "health": 14.0},
		str(row["attacks"]))
	log.landed("fleet:charge", 200.0, 140.0, 0.0)
	log.landed("warden:pulse", 1.0, 1.0, 0.0, "boosting")
	log.landed("warden:pulse", 1.0, 1.0, 0.0, "boosting")
	_t.eq("a hit says what the ball was doing", row["attacks"]["warden:pulse"]["doing"], {"boosting": 2})
	_t.eq("the hit that kills reads zero, with no tick after it", row["min_hp"], 0.0)
	log.stop()
	log.started("warden:pulse")
	_t.eq("after the fight nothing more is counted", row["attacks"]["warden:pulse"]["started"], 2)
	var after := log.start("boss mind", "stage 6 arena", 148.0, 148.0)
	_t.check("the next fight leaves the last one's record alone", row["min_hp"] == 0.0 and row["against"] == "warden mind" and after["against"] == "boss mind")
	var ahead := Vector3(0, 0, 20)
	var moves := {"rolling on": [ahead, false, false], "turning": [Vector3(1, 0, 1), false, false], "boosting": [Vector3(1, 0, 1), false, true],
		"braking": [Vector3.BACK * -1.0, false, true]}
	for move in moves:
		_t.eq("a ball that is " + move, BotFightLog.doing(ahead, moves[move][0], true, moves[move][1], moves[move][2]), move)
	_t.eq("the brake key brakes", BotFightLog.doing(ahead, ahead, true, true, true), "braking")
	_t.eq("no key held rolls on", BotFightLog.doing(ahead, Vector3.ZERO, true, false, false), "rolling on")
	_t.eq("a jump is a jump", BotFightLog.doing(ahead, ahead, false, true, true), "in the air")
	quit(_t.verdict())
