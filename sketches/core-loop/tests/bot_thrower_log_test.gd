extends SceneTree

# The bot's record says how often a thrower that needs a bolt was found dark, each arrival once.

const BotThrowerLog := preload("res://tools/bot_thrower_log.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("bot_thrower_log_test")


func _initialize() -> void:
	var log := BotThrowerLog.new()
	var first := log.start()
	log.look("yard", 30.0, false)
	_t.check("a dark thrower far off is no arrival", first.is_empty())
	log.look("yard", -1.0, false)
	log.look("yard", -3.0, false)
	log.look("yard", 2.0, false)
	log.look("yard", -1.0, true)
	_t.check("rolling about on it is one arrival, found dark", first == {"yard": {"lit": 0, "dark": 1}}, str(first))
	log.look("yard", 9.0, true)
	log.look("yard", 0.0, true)
	log.look("yard", -1.0, false)
	_t.check("the next arrival counts by how it was found, not by the thrower going dark as it throws", first["yard"] == {"lit": 1, "dark": 1}, str(first))
	var second := log.start()
	log.look("yard", -1.0, true)
	_t.check("the next stage has a record of its own", second == {"yard": {"lit": 1, "dark": 0}} and first["yard"]["lit"] == 1, str(second))
	quit(_t.verdict())
