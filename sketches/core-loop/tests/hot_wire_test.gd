extends SceneTree

# The hot line cuts what it is swung through, once for each pass. At rest, or only pulling, it does nothing.
#   --plant-always  a line at rest cuts too: the first checks go red.

const T := preload("res://tests/support/t.gd")
const HotWire := preload("res://src/combat/hot_wire.gd")
const LineView := preload("res://src/presentation/line_view.gd")

const HOOK := Vector3(0.0, 1.0, -20.0)
const HALF_WAY := Vector3(0.0, 1.0, -10.0)
const REACH := 2.4


func _initialize() -> void:
	var t := T.new("hot_wire_test")
	var always := "--plant-always" in OS.get_cmdline_user_args()
	for hz: int in [60, 90, 120]:
		var delta := 1.0 / hz
		t.eq("%d Hz: a line that lies on a machine does not cut" % hz, _pass(Vector3.ZERO, delta, always), 0.0)
		t.eq("%d Hz: a line that only pulls does not cut" % hz, _pass(Vector3(0.0, 0.0, -25.0), delta, always), 0.0)
		t.eq("%d Hz: a slow swing does not cut" % hz, _pass(Vector3(10.0, 0.0, 0.0), delta, always), 0.0)
		var steady := _pass(Vector3(16.0, 0.0, 0.0), delta, false)
		var fast := _pass(Vector3(40.0, 0.0, 0.0), delta, false)
		t.check("%d Hz: a swing cuts, a fast one deeper" % hz, steady >= 1.0 and fast > steady and fast <= HotWire.DEEP, "%.2f %.2f" % [steady, fast])
		_once_a_pass(t, hz)
	var view := LineView.new()
	var first := view.hot_line_cuts(Vector3.ZERO, HOOK, 0.01)
	t.check("the line shows it cuts while it swings, not when it is new or pulls", not first
		and view.hot_line_cuts(Vector3(0.2, 0.0, 0.0), HOOK, 0.01) and not view.hot_line_cuts(Vector3(0.2, 0.0, -0.3), HOOK, 0.01))
	view.free()
	quit(t.verdict())


# The depth of the first cut half way along the line while its ball end moves like this.
func _pass(moves: Vector3, delta: float, always: bool) -> float:
	var wire := HotWire.new()
	wire.follow(Vector3(0.0, 1.0, 0.0), HOOK, delta)
	wire.follow(Vector3(0.0, 1.0, 0.0) + moves * delta, HOOK, delta)
	return 1.0 if always else wire.cut(1, HALF_WAY, 0.5, REACH)


func _once_a_pass(t: T, hz: int) -> void:
	var wire := HotWire.new()
	var cuts := 0
	var side := 0.0
	for i in hz * 4 - hz / 4:
		var turn := TAU * float(i) / hz
		var ball := Vector3(6.0 * sin(turn), 1.0, 0.0)
		wire.follow(ball, HOOK, 1.0 / hz)
		side = absf(ball.x * 0.5)
		if wire.cut(1, HALF_WAY, maxf(side - 0.5, 0.0), 0.6) > 0.0:
			cuts += 1
	t.eq("%d Hz: four swings to and fro are eight cuts" % hz, cuts, 8)
