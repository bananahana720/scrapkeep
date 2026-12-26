extends RefCounted

# Work cut into pieces, done one after the other: all at once, or one in a frame. A piece may return an array of
# further pieces, and those come next.

# How many pieces are done.
var done := 0
var _left: Array[Callable] = []


func _init(pieces: Array[Callable]) -> void:
	_left = pieces


func is_done() -> bool:
	return _left.is_empty()


# A piece may still bring further ones.
func left() -> int:
	return _left.size()


func step() -> void:
	if _left.is_empty():
		return
	var piece: Callable = _left.pop_front()
	var more = piece.call()
	done += 1
	if more is Array:
		_left.assign(more + _left)


func finish() -> void:
	while not _left.is_empty():
		step()


# The same piece for every entry of a list.
static func each(list: Array, piece: Callable) -> Array[Callable]:
	var pieces: Array[Callable] = []
	for entry in list:
		pieces.append(piece.bind(entry))
	return pieces
