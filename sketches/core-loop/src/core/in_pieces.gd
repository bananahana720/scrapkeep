extends RefCounted

# Long work that a moving picture covers is done a piece at a time, so that the picture goes on moving.
#
# Whoever does the work writes it down in order with `then`, `last` and `tell`. Nobody has begun: every one of them does
# its work on the spot, as a plain call would. After `begin` they only line it up, and `step` does as much of it as
# fits a picture. The order is the same both ways: what a piece lines up itself comes before everything behind it.

static var _open := false
static var _line: Array[Callable] = []
static var _end: Array[Callable] = []
static var _at := 0
static var done := 0


static func begin() -> void:
	drop()
	_open = true


static func is_open() -> bool:
	return _open


static func then(piece: Callable) -> void:
	if not _open:
		piece.call()
		return
	_line.insert(_at, piece)
	_at += 1


# For what waited for the end of the picture with call_deferred: after all other pieces.
static func last(piece: Callable) -> void:
	if _open:
		_end.append(piece)
	else:
		piece.call_deferred()


# Emits a signal, a listener a piece.
static func tell(what: Signal, values: Array) -> void:
	if not _open:
		Callable(what.get_object(), "emit_signal").callv([what.get_name()] + values)
		return
	for row: Dictionary in what.get_connections():
		then(_tell_one.bind(what, row.callable, row.flags, values))


static func _tell_one(what: Signal, listener: Callable, flags: int, values: Array) -> void:
	# An earlier listener may have taken this one off.
	if not listener.is_valid() or not what.is_connected(listener):
		return
	if flags & CONNECT_ONE_SHOT:
		what.disconnect(listener)
	listener.callv(values)


# Does pieces until `budget_usec` is spent, at least one. False when none is left, and then everything is a plain call again.
static func step(budget_usec: int) -> bool:
	var until := Time.get_ticks_usec() + budget_usec
	while _open:
		if _line.is_empty():
			if _end.is_empty():
				_open = false
				break
			_line = _end
			_end = []
		var piece: Callable = _line.pop_front()
		_at = 0
		if piece.is_valid():
			piece.call()
		done += 1
		if Time.get_ticks_usec() >= until:
			break
	return _open


static func finish() -> void:
	while step(1000000):
		pass


# Forgets what is left to do.
static func drop() -> void:
	_reset()


static func reset_for_tests() -> void:
	_reset()


static func _reset() -> void:
	_open = false
	_line.clear()
	_end = []
	_at = 0
	done = 0
