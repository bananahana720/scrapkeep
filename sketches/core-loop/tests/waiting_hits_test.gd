extends SceneTree

# In a crowd more hits land than the parts may answer in one step, so hits wait. However many wait, a step costs the
# same, each hit has its turn once and in its order, and those that had theirs do not pile up.
# PLANT --plant-copy -> [a long list costs a step no more than a short one]: the list is copied in every step

const Triggers := preload("res://src/build/triggers.gd")
const T := preload("res://tests/support/t.gd")

const LONG := 60000
const EACH := 12
const STEPS := 400
const MOST_COPIES := 1

var _t := T.new("waiting_hits_test")
var _bus := Triggers.Bus.new()
var _rng := RandomNumberGenerator.new()
var _had := PackedInt32Array()


func _initialize() -> void:
	_order()
	_cost()
	_cleared()
	quit(_t.verdict())


func _post(i: int) -> void:
	_bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "arc", 1.0, Vector3(i, 0.0, 0.0)))


func _take(c, _draw: float) -> void:
	_had.append(int(c.at.x))


# Fifteen come in every step and twelve leave, then all that still wait leave.
func _order() -> void:
	var posted := 0
	var most_kept := 0
	for step in 2000:
		for i in 15:
			_post(posted)
			posted += 1
		_bus.run(_take, _rng, EACH)
		most_kept = maxi(most_kept, _bus.pending.size() - 2 * _bus.waiting())
	_t.eq("what waits is what came less what had its turn", _bus.waiting(), posted - _had.size())
	_t.check("those that had their turn do not pile up", most_kept <= Triggers.Bus.THROW_OUT, "%d" % most_kept)
	_bus.run(_take, _rng)
	var right := _had.size() == posted
	for i in _had.size():
		right = right and _had[i] == i
	_t.check("each has its turn once and in its order", right, "%d of %d" % [_had.size(), posted])
	_t.check("nothing waits at the end", _bus.waiting() == 0 and _bus.pending.is_empty(), "")


# To copy the list is what grows with it: a step that copies nothing costs the same with any number waiting.
func _cost() -> void:
	_bus.clear()
	for i in LONG:
		_post(i)
	var copies := 0
	for step in STEPS:
		for i in EACH:
			_post(i)
		var list := _bus.pending
		_bus.run(_take, _rng, EACH)
		if T.plant_active("--plant-copy"):
			_bus.pending = _bus.pending.slice(0)
		copies += int(not is_same(list, _bus.pending))
	_t.check("a long list costs a step no more than a short one", copies <= MOST_COPIES and _bus.waiting() == LONG, "copied in %d of %d steps, %d waiting" % [copies, STEPS, _bus.waiting()])


func _cleared() -> void:
	_bus.clear()
	for i in 40:
		_post(i)
	_had.clear()
	_bus.run(func(c, _draw: float) -> void:
		_had.append(int(c.at.x))
		if _had.size() == 5:
			_bus.clear(), _rng, EACH)
	_t.check("cleared in the middle of a turn, none of the rest has one", _had.size() == 5 and _bus.waiting() == 0 and not _bus.leaked(), "%d had one" % _had.size())
	_post(7)
	_bus.run(_take, _rng, EACH)
	_t.check("the next one after that has its turn", _had.size() == 6 and _had[5] == 7, "%s" % _had)
