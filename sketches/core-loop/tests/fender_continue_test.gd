extends SceneTree
# guards: src/world/fender_view.gd stand_won
# guards: src/world/fender_run.gd _stand_won _given

const Continued := preload("res://tests/support/continued_run.gd")
const FenderRows := preload("res://src/world/fender_rows.gd")
const T := preload("res://tests/support/t.gd")

# The fender field of the Flume throws its cogs once: a run that is closed and continued finds every flag up and gets
# nothing more, and one that was closed half way finds the field as new. A retry pays again.

const STAGE := 2
const SPEED := 20.0

var _t := T.new("fender_continue_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "fender_continue_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(STAGE)
	var pays: int = FenderRows.of("park_flume")["cogs"]
	_t.eq("two drums pay nothing", _cogs_from(2), 0)
	_c.game.flow.keep_now()
	_t.check("Continue goes on with half the field struck", await _back())
	_t.eq("the field is as new", [_field().flags_up(), _field().paid], [0, false])
	_t.eq("the whole field pays", _cogs_from(4), pays)
	_c.game.flow.keep_now()
	for turn in ["Continue", "a second Continue"]:
		_t.check("%s goes on" % turn, await _back())
		_t.eq("%s: every flag is up" % turn, _field().flags_up(), _field().count())
		_t.eq("%s: the field pays nothing more" % turn, _cogs_from(4), 0)
	_c.game.flow.retry_stage()
	await _c.built()
	_t.eq("a retry takes the flags down", _field().flags_up(), 0)
	_t.eq("and the field pays again", _cogs_from(4), pays)
	_c.close()
	quit(_t.verdict())


func _back() -> bool:
	var on: bool = await _c.again()
	await _c.built()
	return on


func _field():
	return _c.game.world.fender_run


# Rolls through the first `count` drums in one go, and says how many cogs that brought.
func _cogs_from(count: int) -> int:
	var before := _cogs()
	for i in count:
		var foot: Vector3 = _field().foot(i)
		_field().step(1.0 / Engine.physics_ticks_per_second, foot + Vector3(1.0, 1.0, 0.0), Vector3(0.0, 0.0, SPEED))
	return _cogs() - before


# What the run holds and what still lies in the park.
func _cogs() -> int:
	var out: int = _c.game.run.cogs
	for row in _c.game.build.scrap.lying():
		if row[0] == "cogs":
			out += int(row[4])
	return out
