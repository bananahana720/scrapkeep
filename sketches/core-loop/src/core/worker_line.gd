extends RefCounted

# Whether the worker threads answer at once. Compiles are taken first come, first served, so a small task put behind them
# is only answered when all of them have at least begun. Whoever asks the driver for something new before that gets it
# after all the others, and the picture stands still until then.

var _task := -1
var _owed := 0


# Something new was given to the driver just now: only an answer to a later question counts.
func ask_again() -> void:
	_owed = 1


# Ask once a picture.
func answers() -> bool:
	if _task != -1 and not WorkerThreadPool.is_task_completed(_task):
		return false
	_take_back()
	_task = WorkerThreadPool.add_task(_nothing, true, "WorkerLine")
	_owed -= 1
	return _owed < 0


static func _nothing() -> void:
	pass


func _take_back() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task != -1:
		# An object on its way out cannot call its own functions any more.
		WorkerThreadPool.wait_for_task_completion(_task)
