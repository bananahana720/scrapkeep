extends SceneTree

# PLANT --plant-leak -> [90 Hz: a ball that wavers on the edge never takes charge back]

# The beacon's charge (core/beacon.gd) is the time a ball has spent inside the ring. A ball that wavers on the edge only makes
# it wait: what is charged stays charged.

const Beacon := preload("res://src/core/beacon.gd")
const T := preload("res://tests/support/t.gd")
const SECONDS := 20.0
const RING_M := 30.0
const AT := Vector3(100, 5, -40)

var _t := T.new("beacon_clock_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in [60, 90, 120]:
		_charges(hz)
	quit(_t.verdict())


func _charges(hz: int) -> void:
	var beacon := Beacon.new()
	beacon.authored = false
	root.add_child(beacon)
	beacon.setup()
	beacon.place(AT, SECONDS, RING_M)
	var label := "%d Hz: " % hz
	_t.eq(label + "nothing is charged before the ball comes", beacon.fraction(), 0.0)
	var inside := AT + Vector3(0, 0, -RING_M + 0.05)
	var outside := AT + Vector3(0, 0, -RING_M - 0.05)
	var spent := 0.0
	var worst := 0.0
	var fell := 0
	var wavered := 0
	var before := 0.0
	var full := false
	var ring_stood := false
	# Long enough for the ticks it missed.
	for i in int(SECONDS * 1.3 * hz):
		# Every other tick the ball is just outside, for the first quarter.
		var out := i % 2 == 1 and beacon.fraction() < 0.25
		full = beacon.advance(1.0 / hz, outside if out else inside)
		if out and T.plant_active("--plant-leak"):
			beacon.show_progress(beacon.progress - 0.5 / hz)
		wavered += int(out)
		spent += 0.0 if out else 1.0 / hz
		worst = maxf(worst, absf(beacon.fraction() - minf(spent / SECONDS, 1.0)))
		beacon._physics_process(1.0 / hz)
		ring_stood = ring_stood or beacon.fraction() > 0.5 and beacon.ring_line().visible
		fell += int(beacon.fraction() < before)
		before = beacon.fraction()
		if full:
			break
	_t.check(label + "a ball that wavers on the edge never takes charge back", wavered > hz and fell == 0, "back in %d of %d ticks outside" % [fell, wavered])
	_t.check(label + "the charge is the time spent inside the ring", worst < 0.001, "%.4f off" % worst)
	_t.check(label + "it is full after that time and no sooner", full and absf(spent - SECONDS) <= 1.01 / hz, "after %.3f s" % spent)
	_t.check(label + "the ring stands while there is something to charge", ring_stood)
	beacon.open()
	for i in hz:
		beacon._physics_process(1.0 / hz)
	_t.check(label + "the ring goes when the beacon is lit", not beacon.ring_line().visible)
	beacon.free()
