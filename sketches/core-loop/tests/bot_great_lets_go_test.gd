extends SceneTree
# The bot's driver and its hands for the last fight are both RefCounted. If each holds the other,
# neither is ever let go and the engine reports resources still in use at exit.
# guards: tools/bot_driver.gd start
# PLANT --plant-held -> [the hands do not keep their driver]

const BotDriver := preload("res://tools/bot_driver.gd")
const BotGreat := preload("res://tools/bot_great.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("bot_great_lets_go_test")


# All a driver asks of its game when it is made.
class Ground:
	extends RefCounted
	var bot_driven := false


func _initialize() -> void:
	var great := _hands_of_a_dropped_driver()
	# The driver had no other holder, so it is gone unless its hands kept it.
	var _r1 := t.check("the hands do not keep their driver", great.driver == null)
	_knows_while_it_lives()
	quit(t.verdict())


func _knows_while_it_lives() -> void:
	var driver := BotDriver.new(Ground.new(), "skipper", 1)
	var great := BotGreat.new(driver)
	var _r2 := t.check("the hands know their driver while it lives", great.driver == driver)


func _hands_of_a_dropped_driver() -> BotGreat:
	var driver := BotDriver.new(Ground.new(), "skipper", 1)
	var great := BotGreat.new(driver)
	if T.plant_active("--plant-held"):
		great.set_meta("held", driver)
	return great
