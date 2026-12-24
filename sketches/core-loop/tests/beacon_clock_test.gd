extends SceneTree

# PLANT --plant-flat -> [90 Hz: what is charged stands up from the ground]
# PLANT --plant-near-first -> [90 Hz: the first half stands on the far side, before the rider's eyes]

# The beacon's ring fills while it charges (core/beacon.gd): fins rise one after another from the far side, so how far it is
# reads by shape alone. A ball that wavers on the edge only makes it wait. Before the charge starts nothing stands.

const Beacon := preload("res://src/core/beacon.gd")
const T := preload("res://tests/support/t.gd")
const SECONDS := 20.0
const RING_M := 30.0
const AT := Vector3(100, 5, -40)

var _t := T.new("beacon_clock_test")


# A hillside, so a fin has to find its own ground.
class Hill:
	extends RefCounted

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for p in points:
			out.append(p.x * 0.2 - p.y * 0.1)
		return out


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in [60, 90, 120]:
		_fills(hz)
	quit(_t.verdict())


func _fills(hz: int) -> void:
	var beacon := Beacon.new()
	beacon.authored = false
	root.add_child(beacon)
	beacon.setup()
	var hill := Hill.new()
	beacon.place(AT, SECONDS, RING_M, hill)
	var label := "%d Hz: " % hz
	_t.eq(label + "nothing stands before the charge", beacon.fins_up().size(), 0)
	var inside := AT + Vector3(0, 0, -RING_M + 0.05)
	var outside := AT + Vector3(0, 0, -RING_M - 0.05)
	var counts := []
	var fell := false
	var before := 0
	# Long enough for the ticks it missed, and not to the end, where the ring goes.
	for i in int(SECONDS * 1.2 * hz):
		# Every other tick the ball is just outside, for the first quarter.
		var there := outside if i % 2 == 1 and beacon.fraction() < 0.25 else inside
		beacon.advance(1.0 / hz, there)
		var up := beacon.fins_up().size()
		fell = fell or up < before
		before = up
		if counts.size() < 3 and beacon.fraction() >= [0.25, 0.5, 0.75][counts.size()]:
			counts.append(up)
	_t.check(label + "a quarter, half and three quarters stand when so much is charged", counts.size() == 3
		and range(counts.size()).all(func(i: int) -> bool: return absi(counts[i] - Beacon.FINS * (i + 1) / 4) <= 1), str(counts))
	_t.check(label + "a ball on the edge makes none fall", not fell)
	var fins := beacon.fins_up()
	if T.plant_active("--plant-near-first"):
		fins = fins.slice(Beacon.FINS / 4)
	var first_half := fins.slice(0, Beacon.FINS / 2).map(func(fin: Transform3D) -> float: return fin.origin.z)
	_t.check(label + "the first half stands on the far side, before the rider's eyes", not fins.is_empty() and first_half[0] > RING_M * 0.9
		and first_half.min() > -1.0, "nearest %.1f m" % (first_half.min() if not fins.is_empty() else INF))
	var stands := {}
	for fin in fins:
		stands[fin.origin.snappedf(0.01)] = true
	_t.eq(label + "no two fins stand in one place", stands.size(), fins.size())
	var low := INF
	var off := 0.0
	for fin in fins:
		var high := fin.basis.y.length() * (0.05 if T.plant_active("--plant-flat") else 1.0)
		var ground := hill.heights(PackedVector2Array([Vector2(AT.x + fin.origin.x, AT.z + fin.origin.z)]))[0]
		low = minf(low, high)
		off = maxf(off, absf(AT.y + fin.origin.y - fin.basis.y.length() * 0.5 - ground))
	_t.check(label + "what is charged stands up from the ground", low >= 1.0, "lowest %.2f m" % low)
	_t.check(label + "every fin stands on its own ground", off < 0.05, "%.3f m off" % off)
	beacon.open()
	_t.eq(label + "they go with the ring when the beacon is lit", beacon.fins_up().size(), 0)
	beacon.free()
