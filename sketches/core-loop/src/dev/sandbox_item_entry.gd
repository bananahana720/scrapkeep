extends "res://src/dev/sandbox_entry.gd"

# A rule breaker in the test room: on is fitted, off is taken off.

const ITEMS := "res://src/build/resources/rule_breakers/%s.tres"

var item
var fitted: Node


func use(id: String) -> void:
	item = load(ITEMS % id)
	title = item.display_name
	how = item.text


func start(room) -> void:
	fitted = item.fit(room.game.ctx)


func stop(_room) -> void:
	if is_instance_valid(fitted):
		fitted.get_parent().remove_child(fitted)
		fitted.free()
	fitted = null
