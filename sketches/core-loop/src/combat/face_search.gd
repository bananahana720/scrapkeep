extends RefCounted

# Searches convex shapes' faces (SectorCarver.convex_faces) on one thread of its own, one point
# list after another. A search grows with the fourth power of the corner count and can run for
# seconds, so it starts before a cut meets the shape. Not a pool task: a cut's build must not
# queue behind it.

const SectorCarver := preload("res://src/combat/sector_carver.gd")

var _waiting: Array[PackedVector3Array] = []
var _later: Array[PackedVector3Array] = []
var _lock := Mutex.new()
var _thread: Thread = null
var _searching := false
var _gives_up := false


# These lists go first, in the order given, before whatever already waits.
func search(lists: Array[PackedVector3Array]) -> void:
	var first: Array[PackedVector3Array] = []
	var seen := {}
	for points: PackedVector3Array in lists:
		if not seen.has(points) and not SectorCarver.convex_kept(points):
			seen[points] = true
			first.append(points)
	if first.is_empty():
		return
	_lock.lock()
	for points: PackedVector3Array in _waiting:
		if not seen.has(points):
			first.append(points)
	_waiting = first
	_start_locked()


# These lists are searched only when nothing else waits, however much arrives after them.
func search_later(lists: Array[PackedVector3Array]) -> void:
	_lock.lock()
	for points: PackedVector3Array in lists:
		if not _later.has(points) and not SectorCarver.convex_kept(points):
			_later.append(points)
	if _later.is_empty():
		_lock.unlock()
		return
	_start_locked()


# Called holding the lock, which it releases.
func _start_locked() -> void:
	var idle := not _searching
	_searching = true
	_lock.unlock()
	if idle:
		join()
		_thread = Thread.new()
		_thread.start(_run, Thread.PRIORITY_LOW)


# Forgets the lists not started yet, without waiting for the one being searched.
func drop() -> void:
	_lock.lock()
	_waiting.clear()
	_later.clear()
	_lock.unlock()


# Lists not started yet.
func waiting() -> int:
	_lock.lock()
	var count := _waiting.size() + _later.size()
	_lock.unlock()
	return count


# Drops the rest and gives up the one being searched. A shape of many corners takes minutes, and whoever closes the game
# or continues a run waits here.
func finish() -> void:
	_lock.lock()
	_gives_up = true
	_lock.unlock()
	drop()
	join()
	_gives_up = false


func _given_up() -> bool:
	_lock.lock()
	var yes := _gives_up
	_lock.unlock()
	return yes


# Waits until every list that was given is searched.
func join() -> void:
	if is_instance_valid(_thread):
		_thread.wait_to_finish()
		_thread = null


func _run() -> void:
	while true:
		_lock.lock()
		if _waiting.is_empty() and _later.is_empty():
			_searching = false
			_lock.unlock()
			return
		var points: PackedVector3Array = _later.pop_front() if _waiting.is_empty() else _waiting.pop_front()
		_lock.unlock()
		SectorCarver.convex_faces(points, _given_up)
