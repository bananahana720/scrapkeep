extends SceneTree

# What the bot's record says about one fight: the lowest health, read on the killing hit too, and for each attack
# how often it was started and landed, what it dealt and what it really cost.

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
	log.landed("warden:bolt_lost", 200.0, 140.0, 0.0)
	_t.eq("the hit that kills reads zero, with no tick after it", row["min_hp"], 0.0)
	log.stop()
	log.started("warden:pulse")
	_t.eq("after the fight nothing more is counted", row["attacks"]["warden:pulse"]["started"], 2)
	var after := log.start("boss mind", "stage 6 arena", 148.0, 148.0)
	_t.check("the next fight leaves the last one's record alone", row["min_hp"] == 0.0 and row["against"] == "warden mind" and after["against"] == "boss mind")
	quit(_t.verdict())
