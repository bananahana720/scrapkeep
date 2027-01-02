extends RefCounted

# Makes the robot's map of the ways up, and asks it for a way, without holding a picture back. In a big park the map is
# seconds of work. The heights are read in small pieces, one a step, and the rest runs beside the game. A robot that asks
# before the map is there plays on without a way and gets it later. Headless games do not use this: there the robot
# does it all at once, so that one seed plays one game.

const BotDriver := preload("res://tools/bot_driver.gd")
const PIECE_USEC := 3000
const PIECE_ROWS := 4

# Who asked last -> [from, to]. An answer to an older question is dropped.
var asks := {}
var _grid := {}
var _row := 0
var _span: Array = []
var _making: Job
var _way: Job
var _way_ask: Array = []
var _way_for := ""
# Given up, still at work. They must be fetched once they are done.
var _left: Array[Job] = []


class Job extends RefCounted:
	var made: Variant
	var _work: Callable
	var _id := -1

	func _init(work: Callable) -> void:
		_work = work
		_id = WorkerThreadPool.add_task(_run, false, "robot thinks")

	func _run() -> void:
		made = _work.call()

	func is_done() -> bool:
		return _id == -1 or WorkerThreadPool.is_task_completed(_id)

	func fetch() -> void:
		if _id != -1:
			var _failed := WorkerThreadPool.wait_for_task_completion(_id)
			_id = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for job: Job in _left + [_making, _way]:
			if job != null:
				job.fetch()


func forget() -> void:
	asks.clear()
	_drop_map()
	if _way != null:
		_left.append(_way)
		_way = null


func take_back(who: String) -> void:
	var _was_asked := asks.erase(who)


func want_map(driver: BotDriver, from: Vector3, to: Vector3) -> void:
	var need: Array = driver.climb_need(from, to)
	if need.is_empty():
		return
	_drop_map()
	_span = need
	_grid = driver.climb_grid_start(need[0], need[1])
	_row = 0


func is_busy() -> bool:
	return not _span.is_empty() or _way != null or not asks.is_empty()


# One small piece. Once a step.
func step(driver: BotDriver) -> void:
	_left = _left.filter(_still_at_work)
	if _way != null:
		if _way.is_done():
			_hand_over(driver)
		return
	if not _span.is_empty():
		_step_map(driver)
		return
	for who: String in asks:
		var ask: Array = asks[who]
		var asked_at: Vector3 = ask[0]
		var from: Vector3 = driver.climb_from(asked_at)
		var to: Vector3 = ask[1]
		want_map(driver, from, to)
		if _span.is_empty():
			_way_for = who
			_way_ask = ask
			_way = Job.new(driver.climb_search(from, to))
		return


func _still_at_work(job: Job) -> bool:
	if not job.is_done():
		return true
	job.fetch()
	return false


func _hand_over(driver: BotDriver) -> void:
	_way.fetch()
	var found: Array = _way.made
	_way = null
	if is_same(asks.get(_way_for), _way_ask):
		take_back(_way_for)
		driver.take_way(_way_for, driver.decode_climb_ids(found[0], found[1]))


func _step_map(driver: BotDriver) -> void:
	var rows: int = _grid["hz"]
	if _row < rows:
		var until := Time.get_ticks_usec() + PIECE_USEC
		while _row < rows and Time.get_ticks_usec() < until:
			driver.climb_grid_rows(_grid, _row, mini(rows, _row + PIECE_ROWS))
			_row += PIECE_ROWS
		return
	if _making == null:
		driver.climb_grid_finish(_grid)
		_making = Job.new(driver.climb_building(_grid))
	elif _making.is_done():
		_making.fetch()
		var tiers: Array = _making.made
		_making = null
		_span = []
		driver.keep_climb_map(_grid, tiers)


func _drop_map() -> void:
	if _making != null:
		_left.append(_making)
		_making = null
	_span = []
	_grid = {}
