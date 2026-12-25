extends RefCounted

# The cracks a blow leaves are known as soon as its warning stands still. Fitting them to the ground in the step of the blow
# made that step the slowest of a fight, so they are fitted a little at a time while the warning runs. What is drawn, and
# when, stays the same.

const Threat := preload("res://src/combat/threat_grammar.gd")
const GroundMark := preload("res://src/combat/ground_mark.gd")

# In so many turns a warning's cracks are done. A blow that comes sooner does the rest itself.
const TURNS := 20
# One corner of every quad in so many is read again before use: the ground may have changed under the mark.
const AGAIN := 6
const QUAD := 6
const CHANGES := ["progress", "live", "body_m", "body_reach"]

var _zone: Dictionary
var _marks: Array
var _ground: Callable
var _many: Callable
var _lift: float
var _fit := GroundMark.new()
var _source := PackedVector3Array()
var _fitted := PackedVector3Array()
var _done := 0
var _asked := PackedVector3Array()
var _answers := PackedFloat64Array()


# `zone` as Threat.flash gets it. `many` must give the heights that `ground` gives point by point.
func _init(zone: Dictionary, ground: Callable, many: Callable, lift: float) -> void:
	_zone = _still(zone)
	_ground = ground
	_many = many
	_lift = lift
	_marks = Threat.landing(zone)
	if _marks.is_empty():
		return
	_source = _marks[0].tris
	for i in range(0, _source.size(), QUAD * AGAIN):
		_asked.append(_source[i])
	_answers = _fit.read(_asked, _ground, _many)


func fits(zone: Dictionary) -> bool:
	return _still(zone) == _zone


func ready() -> bool:
	return _done >= _source.size()


func step() -> void:
	if ready():
		return
	var some := ceili(_source.size() / float(QUAD * TURNS)) * QUAD
	_fitted.append_array(_fit.fit_part(_source.slice(_done, _done + some), _ground, _many, _lift))
	_done += some


# What Threat.landing gives for `zone`, with the cracks fitted. Nothing where the mark or the ground is another by now.
func take(zone: Dictionary) -> Array:
	if not fits(zone) or _fit.read(_asked, _ground, _many) != _answers:
		return []
	while not ready():
		step()
	if not _marks.is_empty():
		_marks[0].tris = _fitted
		_marks[0].fitted = true
	return _marks


static func _still(zone: Dictionary) -> Dictionary:
	var out := zone.duplicate()
	for key in CHANGES:
		out.erase(key)
	return out
