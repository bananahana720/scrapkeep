# smoke: timeout=60s
extends SceneTree
# guards: src/presentation/pipe_look.gd channel
# guards: src/presentation/riveted_iron.gd point

const OpenShell := preload("res://src/presentation/open_shell.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const T := preload("res://tests/support/t.gd")

# The outside of the Dam's high road (park_dam.json) opens up while the bend carries the lens out over its wall and the
# ball rides inside. It stays whole for every ball that is not in the channel.

const PARK := "res://src/world/park/park_dam.json"
const DT := 1.0 / 60.0
## A step of the path inside the leaning bend, and how many steps behind the ball the lens is.
const BALL_STEP := 50
const LENS_STEPS := 8


class Works extends Node3D:
	func rider() -> Node3D:
		return null


var _t := T.new("open_shell_test")
var _row: Dictionary
var _path: Array[PipeSweep.Frame]


func _initialize() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(PARK))["pipe_rows"]
	_row = rows.filter(func(row: Dictionary) -> bool: return row["id"] == "high_road")[0]
	_path = PipeSweep.frames(_row)
	_opens()
	_only_for_its_rider()
	_leaves()
	_border()
	_clocks()
	quit(_t.verdict())


func _shell() -> OpenShell:
	var works := Works.new()
	var shell := OpenShell.new()
	root.add_child(works)
	works.add_child(shell)
	shell.watch(works, _row, works)
	return shell


## `across` metres to the right of the path's middle and `high` over it, at a step of the path.
func _at(step: int, across: float, high: float) -> Vector3:
	var f := _path[step]
	return f.at + f.right * across + f.up * high


func _ball() -> Vector3:
	return _at(BALL_STEP, 0.0, 1.0)


## A lens behind the ball, `past` metres outside the wall on its right, or inside when less than nothing.
func _lens(shell: OpenShell, past: float) -> Vector3:
	var low := -4.0
	var high := 20.0
	for i in 40:
		var mid := (low + high) * 0.5
		if shell.outside(_at(BALL_STEP - LENS_STEPS, mid, 3.0), BALL_STEP) < past:
			low = mid
		else:
			high = mid
	return _at(BALL_STEP - LENS_STEPS, low, 3.0)


func _hold(shell: OpenShell, lens: Vector3, ball: Vector3, seconds := 0.5) -> float:
	for i in int(seconds / DT):
		shell.look(lens, ball, DT)
	return shell.open


func _opens() -> void:
	var shell := _shell()
	_t.eq("a lens over the middle of the channel leaves it whole", _hold(shell, _at(BALL_STEP - LENS_STEPS, 0.0, 3.0), _ball()), 0.0)
	_t.eq("a lens out over the wall opens it", _hold(shell, _lens(shell, 2.0), _ball()), 1.0)
	_t.eq("a lens back over the middle closes it", _hold(shell, _at(BALL_STEP - LENS_STEPS, 0.0, 3.0), _ball()), 0.0)


func _only_for_its_rider() -> void:
	for spot: Array in [["under the plate", 0.0, -3.0], ["beside the wall", 9.0, 1.0], ["on the far side", -9.0, 1.0],
			["far above it", 0.0, 12.0]]:
		var shell := _shell()
		_t.eq("a ball %s meets a whole wall" % spot[0], _hold(shell, _lens(shell, 2.0), _at(BALL_STEP, spot[1], spot[2])), 0.0)
	var shell := _shell()
	_hold(shell, _lens(shell, 2.0), _ball())
	_t.eq("a ball that hops stays in", _hold(shell, _lens(shell, 2.0), _at(BALL_STEP, 0.0, 5.0)), 1.0)
	_t.eq("one that falls out over the edge closes it", _hold(shell, _lens(shell, 2.0), _at(BALL_STEP, 10.0, -1.0)), 0.0)


## Off the road's end the ball is out before the lens is.
func _leaves() -> void:
	var last := _path.size() - 1
	var end := _path[last]
	var lens := _at(last - 2, 9.0, 3.0)
	var shell := _shell()
	_hold(shell, lens, _at(last - 1, 0.0, 1.0))
	_t.eq("it stays open for a lens that still follows through the end", _hold(shell, lens, end.at + end.forward * 8.0 + end.up), 1.0)
	_t.eq("and closes behind them", _hold(shell, lens, end.at + end.forward * 16.0 + end.up), 0.0)


## A lens that sways a hand's breadth at either limit must not make the wall blink.
func _border() -> void:
	for limit: float in [-OpenShell.OPENS_M, -OpenShell.CLOSES_M]:
		var turns := _turns(limit, 0.3)
		_t.check("a lens swaying at %.1f m turns it at most once" % limit, turns <= 1, str(turns))
	var turns := _turns(-1.5, 1.5)
	_t.check("planted: a lens swaying past both limits turns it each time", turns > 6, str(turns))


func _turns(middle: float, sway: float) -> int:
	var shell := _shell()
	var turns := 0
	var was := false
	for i in 240:
		shell.look(_lens(shell, middle + sway * sin(i * TAU / 60.0)), _ball(), DT)
		if shell.opens != was:
			turns += 1
		was = shell.opens
	return turns


func _clocks() -> void:
	for hz: float in [60.0, 90.0, 120.0]:
		var shell := _shell()
		var lens := _lens(shell, 0.0)
		var seconds := 0.0
		while shell.open < 1.0 and seconds < 1.0:
			shell.look(lens, _ball(), 1.0 / hz)
			seconds += 1.0 / hz
		_t.check("at %d Hz it is open within 0.1 s" % hz, seconds <= 0.1, "%.3f s" % seconds)
