# smoke: solo timeout=60s
extends SceneTree
# Running water in a park's channels (src/world/park/pipe_works.gd), on one bent channel with a stand-in for the ball:
#  - it swings a ball round the bend while no steering key is held, and while one is held with the bend;
#  - a key held against the bend takes that sideways force away in the same step, and the push along the channel stays;
#  - once the key is let go the swing comes back evenly within TAKES_BACK_S, at 60, 90 and 120 steps a second;
#  - a `wet_only` channel pushes where its water is drawn and nowhere on the dry plate beside it;
#  - a `sheet` pushes across the whole plate and up its wall, and leaves the dry rim alone.
#  - the box round a channel never changes where a ball is in it: every channel of every park, asked with its box and
#    without, on a grid finer than the ball and at the places a ball at 80 m/s passes.
# Planted: water that does not look at the driver's hand fights it; a channel without `wet_only` pushes on dry plate; a
# box without room for the walls loses balls on them.

const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const Parks := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const ROW := {"id": "bend", "kind": "channel", "at": [0, 0, 0], "half": 6, "wall": 2, "flow_mps": 45, "push": 25,
	"carry": 40, "legs": [[60, -80, 0, 6, 2]]}
## A frame well inside the bend, which turns to the driver's right.
const SPOT := 30
const WITH := 1.0
const AGAINST := -1.0


## Answers what the water asks of the ball, and reads its keys in its own step as the ball does.
class Rider extends Node3D:
	var state := {"velocity": Vector3.ZERO, "boost_cooldown": 0.0}
	var intent := {"move": Vector2.ZERO}
	var drive_basis := Basis.IDENTITY
	var key := 0.0
	var felt := Vector3.ZERO

	func _physics_process(_delta: float) -> void:
		felt = Vector3.ZERO
		intent.move = Vector2(key, 1.0)

	func ball_position() -> Vector3:
		return position

	func add_external_accel(accel: Vector3) -> void:
		felt += accel


class Stubborn extends PipeWorks:
	func _hand() -> Vector3:
		return Vector3.ZERO


var _t := T.new("water_yields_test")
var _rider: Rider
var _spot: PipeSweep.Frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := PipeSweep.frames(ROW)
	_spot = path[SPOT]
	for rate in RATES:
		await _at_rate(rate)
		await _yields(rate)
	await _at_rate(60)
	var stubborn := _channel(Stubborn.new(), ROW)
	_ride(0.0)
	_rider.key = AGAINST
	await _step()
	_t.check("planted: water that does not look at the hand pulls against it", _aside() > 1.0, "%.1f m/s2" % _aside())
	stubborn.free()
	_rider.free()
	await _dry_plate(path)
	_boxes()
	await _whole_plate()
	quit(_t.verdict())


## Steps still owed to the running frame keep the old length, so the new rate starts with the next one. physics_frame
## comes before the nodes step: from here on, each wait for it is one whole step.
func _at_rate(rate: int) -> void:
	Engine.physics_ticks_per_second = rate
	await process_frame
	await physics_frame


func _yields(rate: int) -> void:
	var water := _channel(PipeWorks.new(), ROW)
	_ride(0.0)
	await _step()
	var full := _aside()
	_t.check("%d Hz: with no key the water swings the ball round the bend" % rate, full > 1.0, "%.1f m/s2" % full)
	_rider.key = WITH
	await _step()
	_t.near("%d Hz: a key with the bend leaves the swing as it is" % rate, _aside(), full, 0.01)
	_rider.key = AGAINST
	await _step()
	_t.near("%d Hz: a key against the bend takes the swing away in the same step" % rate, _aside(), 0.0, 0.001)
	_t.near("%d Hz: the push along the channel stays" % rate, _rider.felt.dot(_spot.forward), 25.0, 0.01)
	_rider.key = 0.0
	var last := 0.0
	var steepest := 0.0
	var steps := 0
	while last < full - 0.01 and steps < rate:
		await _step()
		steps += 1
		steepest = maxf(steepest, _aside() - last)
		last = _aside()
	var ticks := PipeWorks.TAKES_BACK_S * rate
	_t.check("%d Hz: let go, the swing is back within %.1f s" % [rate, PipeWorks.TAKES_BACK_S], absf(steps - ticks) <= 1.0,
		"%.3f s" % (float(steps) / rate))
	_t.check("%d Hz: and comes back evenly" % rate, steepest <= full / ticks * 1.05, "%.2f of %.2f m/s2 in one step" % [steepest, full])
	water.free()
	_rider.free()


func _dry_plate(path: Array[PipeSweep.Frame]) -> void:
	var lane := PipeSweep.lanes(path)[SPOT]
	var edge := lane.z - lane.w - PipeWorks.SHORE_M - 0.1
	for wet_only: bool in [true, false]:
		var row := ROW.duplicate()
		row["wet_only"] = wet_only
		var water := _channel(PipeWorks.new(), row)
		_ride(lane.z)
		await _step()
		_t.check("the water pushes a ball in it (wet_only %s)" % wet_only, _rider.felt.length() > 20.0, "%.1f m/s2" % _rider.felt.length())
		_ride(edge)
		await _step()
		if wet_only:
			_t.eq("a ball on the dry plate beside it is left alone", _rider.felt, Vector3.ZERO)
		else:
			_t.check("planted: without wet_only the dry plate pushes too", _rider.felt.length() > 20.0, "%.1f m/s2" % _rider.felt.length())
		water.free()
		_rider.free()


## Far from where running water settles, and at the wall's lip.
func _whole_plate() -> void:
	var low := -_spot.half + 1.5
	for sheet: bool in [true, false]:
		var row := ROW.duplicate()
		row.merge({"wet_only": true, "sheet": sheet, "walls": "right"})
		_spot = PipeSweep.frames(row)[SPOT]
		var water := _channel(PipeWorks.new(), row)
		_ride(low)
		await _step()
		if sheet:
			_t.check("a sheet pushes on the plate's low side too", _rider.felt.length() > 20.0, "%.1f m/s2" % _rider.felt.length())
			_ride(_spot.half - 0.05)
			await _step()
			_t.eq("its dry rim leaves a ball alone", _rider.felt, Vector3.ZERO)
		else:
			_t.eq("planted: without a sheet the low side is dry", _rider.felt, Vector3.ZERO)
		water.free()
		_rider.free()


func _channel(water: PipeWorks, row: Dictionary) -> PipeWorks:
	_rider = Rider.new()
	root.add_child(water)
	root.add_child(_rider)
	water.build([row], _rider, null, func(_x: float, _z: float) -> float: return -10.0)
	return water


## At the spot, `aside` metres right of the middle, travelling off the channel's heading toward the outside of the bend.
func _ride(aside: float) -> void:
	var out := -_spot.right if _spot.right.x < 0.0 else _spot.right
	_rider.position = _spot.at + _spot.right * aside + _spot.up * (1.0 + PipeSweep.rise(_spot, aside))
	_rider.state.velocity = (_spot.forward + out * 0.3).normalized() * 30.0
	_rider.drive_basis = Basis.looking_at(_spot.forward)


## One step of the water. A slow frame takes several steps, so frames are not counted.
func _step() -> void:
	await physics_frame


## The water's pull toward the inside of the bend.
func _aside() -> float:
	return _rider.felt.dot(_spot.right if _spot.right.x < 0.0 else -_spot.right)


func _boxes() -> void:
	var rows := [ROW]
	for park: Dictionary in Parks.DEFS:
		var at := "res://src/world/park/%s.json" % park.map
		if FileAccess.file_exists(at):
			rows.append_array(JSON.parse_string(FileAccess.get_file_as_string(at)).get("pipe_rows", []).filter(
				func(row: Dictionary) -> bool: return row.kind == "channel"))
	_t.check("there are parks with channels", rows.size() > 1, "%d channels" % rows.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1223
	var lost := 0
	for row: Dictionary in rows:
		var boxed := PipeWorks.Way.new(PipeSweep.frames(row))
		var open := PipeWorks.Way.new(boxed.path)
		open.bounds = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
		var tight := PipeWorks.Way.new(boxed.path)
		tight.bounds = AABB(boxed.path[0].at, Vector3.ZERO)
		for f: PipeSweep.Frame in boxed.path:
			tight.bounds = tight.bounds.expand(f.at)
		var apart := []
		var inside := 0
		for ball in _places(boxed.path, rng):
			var want := open.place(ball)
			inside += int(want >= 0)
			lost += int(tight.place(ball) != want)
			if boxed.place(ball) != want:
				apart.append([ball, boxed.place(ball), want])
		_t.check("%s: its box changes nothing" % row.id, apart.is_empty() and inside > 100,
			"%d places in the channel, %s" % [inside, apart.slice(0, 3)])
	_t.check("planted: a box round the middle line alone loses balls", lost > 0, "%d" % lost)


## Places about each frame, up to past the lips and over the water, and straight flights through the whole channel.
func _places(path: Array, rng: RandomNumberGenerator) -> PackedVector3Array:
	var out := PackedVector3Array()
	for f: PipeSweep.Frame in path:
		var wide := f.half + 1.5
		var high := PipeSweep.rise(f, wide) + 2.5
		for i in 13:
			for k in 9:
				out.append(f.at + f.forward * rng.randf_range(-3.0, 3.0) + f.right * wide * (i / 6.0 - 1.0) + f.up * lerpf(-1.0, high, k / 8.0))
	for i in 40:
		var from: Vector3 = path[rng.randi() % path.size()].at + Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(0.0, 9.0), rng.randf_range(-9.0, 9.0))
		var to: Vector3 = path[rng.randi() % path.size()].at
		var way := from.direction_to(to) * 80.0 / 60.0
		for step in range(-20, 60):
			out.append(from + way * step)
	return out
