extends SceneTree

# The small things that hop on the double beat (src/presentation/beat_hops.gd), on a flat stand-in
# stage: the blows really come from DeepBeat, the things really move through PropKicks. Also every
# park's committed rows against that park's ride lines. Evidence limit: transforms in a headless run,
# not the look, which needs the PC.
const T := preload("res://tests/support/t.gd")
const BeatHops := preload("res://src/presentation/beat_hops.gd")
const HopRows := preload("res://src/presentation/hop_rows.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")

const LINE_CLEAR_M := 5.0

var t := T.new("beat_hops_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _hops()
	_off_the_line()
	quit(t.verdict())


func _hops() -> void:
	var ctx := Ctx.new()
	var hops := BeatHops.new()
	root.add_child(hops)
	hops.setup(ctx)
	hops.set_process(false)
	await process_frame
	_build(hops)

	var homes := _places(hops)
	var near := hops.nearest(ctx.player.at)
	var gaps := near.map(func(id: int) -> float: return ctx.player.at.distance_to(hops.kicks.base_of(id).origin))
	t.check("a blow moves at most the twelve nearest things within 60 m",
		near.size() == BeatHops.MOST and gaps.max() <= BeatHops.REACH_M and hops.kicks.count() > BeatHops.MOST,
		"%d of %d, farthest %.0f m" % [near.size(), hops.kicks.count(), gaps.max() if not gaps.is_empty() else -1.0])

	ctx.deep_beat.fall("test")
	var peaks := [0.0, 0.0]
	var turned := 0.0
	var blow := 0
	var seen := {"blows": 0}
	ctx.deep_beat.struck.connect(func(which: int, _beat: Dictionary): seen["blows"] = which)
	for i in 90 * 3:
		ctx.deep_beat.step(1.0 / 90.0)
		hops._process(1.0 / 90.0)
		blow = seen["blows"]
		if blow == 0:
			continue
		for id: int in near:
			var now: Transform3D = hops.kicks.current_of(id)
			peaks[blow - 1] = maxf(peaks[blow - 1], (now.origin.y - hops.kicks.base_of(id).origin.y) / float(hops.loose[id]["lift"]))
			turned = maxf(turned, now.basis.y.normalized().angle_to(Vector3.UP))
	t.check("at a row's lift of one, the first blow throws about half a metre, the second less", peaks[0] > 0.45 and peaks[0] < 0.65 and peaks[1] > 0.1 and peaks[1] < 0.3,
		"%.2f m then %.2f m" % [peaks[0], peaks[1]])
	t.check("they tip in the air", turned > 0.15, "%.2f rad" % turned)
	var off := 0.0
	for id: int in near:
		off = maxf(off, hops.kicks.current_of(id).origin.distance_to(homes[id].origin)
			+ hops.kicks.current_of(id).basis.x.distance_to(homes[id].basis.x))
	t.check("and each lands exactly where it stood", off < 0.001, "%.4f off" % off)

	# A beat announced, taken back before its first blow, then announced again.
	ctx.deep_beat.fall("test")
	ctx.deep_beat.step(0.01)
	ctx.deep_beat.drop()
	var lifted := 0.0
	for i in 90:
		ctx.deep_beat.step(1.0 / 90.0)
		hops._process(1.0 / 90.0)
		lifted = maxf(lifted, hops.kicks.current_of(near[0]).origin.y - homes[near[0]].origin.y)
	t.check("a beat that is dropped before its blow throws nothing", lifted < 0.001, "%.2f m" % lifted)
	ctx.deep_beat.fall("test")
	var rises := 0
	var up := false
	for i in 90 * 3:
		ctx.deep_beat.step(1.0 / 90.0)
		hops._process(1.0 / 90.0)
		var high: bool = hops.kicks.current_of(near[0]).origin.y > homes[near[0]].origin.y + 0.001
		rises += 1 if high and not up else 0
		up = high
	t.check("a beat that is dropped and comes again throws a thing once per blow, not twice", rises == 2, "%d rises" % rises)

	# Two builds of the same run shed and tip the same way.
	var again := _tipped(Ctx.new())
	var same := _tipped(Ctx.new())
	var other := Ctx.new()
	other.run.run_seed = 99
	t.check("the same run seed gives the same picture, another seed another", again == same and again != _tipped(other), "")

	t.check("the grit leaves the seams on the blow", hops.dust_count() == 0 and _dust_after_blow(ctx, hops) > BeatHops.MOST, "%d puffs" % hops.dust_count())
	var moved := hops.nearest(ctx.player.at)
	var puffed := moved.filter(func(id: int) -> bool: return _puff_under(hops, hops.kicks.base_of(id).origin))
	t.check("each thing that jumps leaves a puff where it stood", not moved.is_empty() and puffed.size() == moved.size(), "%d of %d" % [puffed.size(), moved.size()])

	# A tin the ball rolls through while it is in the air is bowled over all the same.
	ctx.deep_beat.fall("test")
	for i in 90:
		ctx.deep_beat.step(1.0 / 90.0)
		hops._process(1.0 / 90.0)
		if hops.kicks.live_count() > 0:
			break
	var id: int = near[0]
	var from: Transform3D = hops.kicks.base_of(id)
	ctx.player.at = from.origin + Vector3.UP * 0.5
	ctx.player.state.velocity = Vector3(14, 0, 0)
	hops._process(1.0 / 90.0)
	ctx.player.at = Vector3(1e6, 0, 1e6)
	for i in 90 * 5:
		hops.kicks.step(1.0 / 90.0, ctx.player.at, Vector3.ZERO, 1.0, func(_x: float, _z: float) -> float: return 0.0)
	var rest: Transform3D = hops.kicks.base_of(id)
	t.check("a tin in the air is still bowled over, and lies where it was thrown", rest.origin.x - from.origin.x > 2.0, "%.1f m on" % (rest.origin.x - from.origin.x))
	hops.free()


func _puff_under(hops: BeatHops, at: Vector3) -> bool:
	for child in hops.get_children():
		if String(child.name).begins_with("Grit") and child.visible and Vector2(child.position.x - at.x, child.position.z - at.z).length() < 0.1:
			return true
	return false


# The module places, reads each model and draws on a frame each.
func _build(hops: BeatHops) -> void:
	for i in 20:
		if hops.kicks.count() > 0:
			return
		hops._process(1.0 / 90.0)


func _places(hops: BeatHops) -> Array:
	var out := []
	for id in hops.kicks.count():
		out.append(hops.kicks.base_of(id))
	return out


# Where the first nearest thing is a quarter second into a blow.
func _tipped(ctx: Ctx) -> Transform3D:
	var hops := BeatHops.new()
	root.add_child(hops)
	hops.setup(ctx)
	hops.set_process(false)
	_build(hops)
	ctx.deep_beat.fall("test")
	for i in 30:
		ctx.deep_beat.step(1.0 / 90.0)
		hops._process(1.0 / 90.0)
	var out: Transform3D = hops.kicks.current_of(hops.nearest(ctx.player.at)[0])
	hops.free()
	return out


func _dust_after_blow(ctx: Ctx, hops: BeatHops) -> int:
	ctx.player.at = Vector3(128, 100, -445)
	for i in 90 * 4:
		hops._process(1.0 / 90.0)
	ctx.deep_beat.fall("test")
	for i in 30:
		ctx.deep_beat.step(1.0 / 90.0)
		hops._process(1.0 / 90.0)
	return hops.dust_count()


func _off_the_line() -> void:
	var on_it := []
	var rows_seen := 0
	for map_id: String in HopRows.ROWS:
		var world := ParkProps.world_for(map_id)
		var lines: Dictionary = ParkProps.context(world["map"], world["ground"], world["stage"]).lines
		for row: Dictionary in HopRows.of(map_id):
			if not row["kind"] in ["tin", "rack", "prop"]:
				continue
			rows_seen += 1
			var at: Vector2 = row["at"]
			for key: String in lines:
				var line: PackedVector2Array = lines[key]
				for i in range(1, line.size()):
					if Geometry2D.get_closest_point_to_segment(at, line[i - 1], line[i]).distance_to(at) < LINE_CLEAR_M:
						on_it.append("%s %s by the %s line" % [map_id, at, key])
	t.check("nothing that hops stands on a ride line of its park", rows_seen > 0 and on_it.is_empty(), "%d rows, %s" % [rows_seen, on_it.slice(0, 6)])


class Flow extends RefCounted:
	func in_stage() -> bool:
		return true


class Player extends RefCounted:
	var at := Vector3(128, 100, -430)
	var state := BallState.new()

	func shown_position() -> Vector3:
		return at

	func frozen() -> bool:
		return false


class Map extends RefCounted:
	var park: Dictionary = ParkProps.load_json("res://src/world/park/park_dam.json")


class Terrain extends RefCounted:
	var stage := 1
	var _map := Map.new()

	func is_ready(_stage: int) -> bool:
		return true

	func map():
		return _map

	func ground_callable(_stage: int) -> Callable:
		return func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, 100.0 + lift, z)


class Ctx extends RefCounted:
	var events := GameEvents.new()
	var deep_beat := DeepBeat.new()
	var run := RunState.new()
	var flow := Flow.new()
	var player := Player.new()
	var terrain := Terrain.new()
