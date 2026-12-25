extends RefCounted

# What carries the ball right now: a line or a throw, the flight out of a park, a trough's flood, a closed
# water tube, the water over the dam. Each carrier says so itself; whoever wants to know asks here.

signal took
signal let_go

var _by := {}
var _dam := Callable()


func follow(events) -> void:
	events.run_started.connect(func(_class_id: String): _by.clear())
	events.run_ended.connect(func(_won: bool): _by.clear())
	events.stage_entered.connect(func(_stage: int, _retry: bool): _by.clear())
	# The park goes, and whatever carried the ball in it goes too, without saying so.
	events.stage_content_cleared.connect(func(_reason: String): _by.clear())


func watch_dam(flow) -> void:
	_dam = Callable(flow, "ride_carrying") if flow != null and flow.has_method("ride_carrying") else Callable()


# `quiet` rides also keep cards off the screen (screen_busy.gd). A tube has never done that.
func ride(key: String, on: bool, quiet := true) -> void:
	if on == _by.has(key):
		return
	if on:
		_by[key] = quiet
	else:
		_by.erase(key)
	if quiet:
		(took if on else let_go).emit()


func carried() -> bool:
	return not _by.is_empty() or _on_the_dam()


func quiet() -> bool:
	return _by.values().has(true) or _on_the_dam()


func _on_the_dam() -> bool:
	return _dam.is_valid() and _dam.call()
