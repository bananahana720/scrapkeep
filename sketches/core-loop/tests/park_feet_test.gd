extends SceneTree
# The ground bake rounds the foot of a steep slope and leaves all else as it is (tools/support/park_feet.gd): a corner of
# 45 degrees becomes bends of at most BEND_DEG, a wall, a gully and the ground around what stands there keep every height.

const T := preload("res://tests/support/t.gd")
const Feet := preload("res://tools/support/park_feet.gd")
const BEND_DEG := 16.0
const FeetBake := preload("res://tools/park_feet_bake.gd")
const ROUNDED := ["park_sinkhole"]

var _t


func _initialize() -> void:
	_t = T.new("park_feet_test")
	var before := PackedFloat32Array()
	before.resize(Feet.SIDE * Feet.SIDE)
	for j in range(100, 700):
		for i in Feet.SIDE:
			var x := -Feet.HALF + Feet.STEP * i
			var up := 0.0
			if j < 300:
				up = clampf(x, 0.0, 40.0)
			elif j < 400:
				up = clampf(x * 3.0, 0.0, 60.0)
			elif j < 500:
				up = clampf(maxf(x, -x - 2.0), 0.0, 40.0)
			elif j < 600:
				up = clampf(x * 0.3, 0.0, 12.0)
			before[j * Feet.SIDE + i] = up
	var holes := PackedByteArray()
	holes.resize(Feet.CELLS * Feet.CELLS)
	holes[250 * Feet.CELLS + 400] = 1
	var stands := Feet.stands_of({"spots": [{"at": [0.0, -400.0], "size": [10.0, 3.0, 4.0], "yaw_deg": 90.0}], "spill_rows": [{"at": [0.0, -500.0]}]})
	_t.eq("what only shapes the ground is not taken for something that stands there", stands.size(), 1)
	var after := before.duplicate()
	Feet.round_off(after, holes, stands)

	var lowered := 0
	for k in after.size():
		lowered += int(after[k] < before[k] - 0.0001)
	_t.eq("it only fills", lowered, 0)
	_t.check("the corner is sharp before", _bend(before, 150) > 44.0, "%.0f degrees" % _bend(before, 150))
	_t.check("and round after", _bend(after, 150) < BEND_DEG, "%.1f degrees" % _bend(after, 150))
	_t.check("also where only a shaping row lies", _raised(before, after, 150) > 0.5)
	for row in [["a wall", 350], ["a gully", 450], ["a gentle slope", 550], ["the ground around a machine", 200], ["the rim of a hole", 250]]:
		_t.check("%s keeps its height" % row[0], _raised(before, after, row[1]) < 0.05, "%.2f m" % _raised(before, after, row[1]))
	var steps := 0.0
	for j in range(150, 285):
		for i in range(395, 410):
			var k: int = j * Feet.SIDE + i
			steps = maxf(steps, absf((after[k] - before[k]) - (after[k + Feet.SIDE] - before[k + Feet.SIDE])))
	_t.check("the round ends softly beside what it leaves alone", steps < 0.45, "%.2f m from one point to the next" % steps)
	var humps := 0
	for j in range(102, 698):
		for i in range(300, 500):
			var k: int = j * Feet.SIDE + i
			humps += int(after[k] != before[k] and Feet.crest(after, k) > maxf(Feet.HUMP_DEG, Feet.crest(before, k) + Feet.HUMP_MORE_DEG) + 0.1)
	_t.eq("no hump that was not there", humps, 0)
	for park: String in ROUNDED:
		var note = JSON.parse_string(FileAccess.get_file_as_string("res://assets/park/%s/feet.json" % park))
		_t.check(park + ": the round was made from where things stand today", note is Dictionary and note["stands_sha256"] == FeetBake.stands_sha256(park) and note["placed_sha256"] == FeetBake.placed_sha256(park), "npm run park:bake")
	_t.check("a device of the park's own list and a machine at work are kept clear", FeetBake.placed("park_flume").any(func(row): return row["at"] == [332.0, 618.0]) and FeetBake.spots("park_flume")["work_machines"].any(func(row): return row["at"] == [-508.0, -684.0]))
	quit(_t.verdict())


func _bend(ground: PackedFloat32Array, j: int) -> float:
	var most := 0.0
	for i in range(380, 415):
		var k := j * Feet.SIDE + i
		most = maxf(most, rad_to_deg(atan((ground[k + 1] - ground[k]) / Feet.STEP) - atan((ground[k] - ground[k - 1]) / Feet.STEP)))
	return most


func _raised(before: PackedFloat32Array, after: PackedFloat32Array, j: int) -> float:
	var most := 0.0
	for i in range(380, 420):
		most = maxf(most, after[j * Feet.SIDE + i] - before[j * Feet.SIDE + i])
	return most
