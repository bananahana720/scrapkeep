extends RefCounted

# What this park has already given the run. The owner of a cache, a cage or a job marks it here by the id it has in
# the park's data, and asks while it builds the park whether that was taken before. A normal entrance and a retry start
# empty; only Continue brings a list back.
#
# Values must survive JSON: numbers, strings, booleans, arrays and dictionaries.

signal changed

const SafeStore := preload("res://src/core/safe_store.gd")

const SCHEMA := 1
# The one companion piece this park's first finished job pays.
const COMPANION_PIECE := "companion_piece"

var _taken := {}
var _kept := {}
var _readers := {}


func begin() -> void:
	_taken = {}
	_kept = {}


# `left` is what the owner needs to stand the thing up again as it was; true when nothing is left of it.
func take(id: String, left: Variant = true) -> void:
	if id.is_empty():
		push_error("park_given: a thing without an id cannot be marked")
		return
	if _taken.has(id) and typeof(_taken[id]) == typeof(left) and _taken[id] == left:
		return
	_taken[id] = left
	changed.emit()


func taken(id: String) -> bool:
	return _taken.has(id)


func left_of(id: String, fallback: Variant = null) -> Variant:
	return _taken.get(id, fallback)


# Something that changes all the time, such as a counter, is read when the list is written instead of being marked.
# A reader answers null while its owner is not built yet; what was kept before then stays.
func keep(id: String, reader: Callable) -> void:
	_readers[id] = reader


func kept(id: String, fallback: Variant = null) -> Variant:
	return _kept.get(id, fallback)


func ids() -> Array:
	return _taken.keys()


# The document is a copy down to the last list: a worker reads it while the game goes on.
func to_doc() -> Dictionary:
	var now := {}
	for id in _readers:
		if (_readers[id] as Callable).is_valid():
			var value: Variant = _readers[id].call()
			now[id] = _kept.get(id) if value == null else value
	return {"schema": SCHEMA, "taken": _taken.duplicate(true), "kept": now.duplicate(true)}


static func fits(doc: Variant) -> bool:
	return doc is Dictionary and doc.get("schema") in [SCHEMA, float(SCHEMA)] and doc.get("taken") is Dictionary \
		and doc.get("kept") is Dictionary and SafeStore.all_finite(doc) \
		and not doc.taken.keys().any(func(id): return not id is String or id.is_empty())


func from_doc(doc: Variant) -> bool:
	begin()
	if not fits(doc):
		return false
	_taken = (doc.taken as Dictionary).duplicate(true)
	_kept = (doc.kept as Dictionary).duplicate(true)
	return true


static func spot(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


static func at_spot(value: Variant, fallback := Vector3.ZERO) -> Vector3:
	if not value is Array or value.size() != 3 or value.any(func(n): return not (n is float or n is int)):
		return fallback
	return Vector3(value[0], value[1], value[2])
