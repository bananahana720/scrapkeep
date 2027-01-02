extends SceneTree

# PLANT --plant-all-at-once -> [the lamps go out one by one, the farthest first]
# PLANT --plant-snap -> [the hand and the tongue start from rest, pass their place a little and come to it]
# PLANT --plant-on-bed -> [no brick comes to lie where the great ball rolls]
# PLANT --plant-jump -> [no brick jumps]
# PLANT --plant-same -> [a burning bell is told from a dark one by its shape]

# What tells of the points and what is left of a wall: the lamps that count down, the swing of hand and tongue, the bricks in
# their flight, and the lamps on the bells.
# guards: src/presentation/sidings_view.gd src/presentation/brick_fall.gd src/presentation/bell_view.gd

const SidingsView := preload("res://src/presentation/sidings_view.gd")
const BrickFall := preload("res://src/presentation/brick_fall.gd")
const GreatBody := preload("res://src/world/great_body.gd")
const BELL: PackedScene = preload("res://assets/models/world_four/track_bell.glb")
const T := preload("res://tests/support/t.gd")

const MPS := 42.0
var tick := 1.0 / Engine.physics_ticks_per_second
var t := T.new("sidings_view_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_lamps()
	_swing()
	_bricks()
	_bells()
	quit(t.verdict())


func _lamps() -> void:
	var one_by_one := true
	var before := SidingsView.LAMPS
	var left := 100.0
	while left > 0.0:
		left -= tick
		var burning: Array[int] = []
		for i in SidingsView.LAMPS:
			if SidingsView.burns(i, left if not T.plant_active("--plant-all-at-once") else floorf(left / 30.0) * 30.0) > 0.0:
				burning.append(i)
		one_by_one = one_by_one and burning.size() >= before - 1 and burning.size() <= before and (burning.is_empty() or burning[-1] == burning.size() - 1)
		before = burning.size()
	var _c := t.check("the lamps go out one by one, the farthest first", one_by_one and before == 0)


func _swing() -> void:
	var most := 0.0
	var fastest := 0.0
	var last := 0.0
	var first := SidingsView.swing(tick)
	for i in roundi(SidingsView.SWINGS_S / tick):
		var now := SidingsView.swing(i * tick) if not T.plant_active("--plant-snap") else minf(1.0, i * tick * 20.0)
		if i == 1:
			first = now
		most = maxf(most, now)
		fastest = maxf(fastest, absf(now - last) / tick)
		last = now
	var _c := t.check("the hand and the tongue start from rest, pass their place a little and come to it", first < 0.02 and most > 1.02 and most < 1.1 and absf(last - 1.0) < 0.01 and fastest < 4.0,
		"%.3f first, %.2f at most, %.3f at last, %.1f a second" % [first, most, last, fastest])


func _flat(_x: float, _z: float) -> float:
	return 0.0


# The bed bends away behind the arch, as those of the sidings do.
func _bend(behind: float) -> float:
	return 0.004 * behind * behind


func _bricks() -> void:
	var wall := BrickFall.new()
	root.add_child(wall)
	wall.build(_flat, MPS, _bend)
	wall.burst()
	wall.set_process(false)
	var count := BrickFall.courses().size()
	var on_bed := 0
	var jump := 0.0
	var struck := 0
	var ends := {}
	for i in count:
		var from := wall.place(i, 0.0).origin
		var last := from
		var hit := false
		var since := 0.0
		while since < BrickFall.SINKS_FROM_S - 2.0:
			since += tick
			var at := wall.place(i, since).origin
			if T.plant_active("--plant-jump") and since > 1.0:
				at += Vector3(3.0, 0.0, 0.0)
			jump = maxf(jump, at.distance_to(last) / tick)
			last = at
			# The great ball rolls on along -z. A brick that has begun to fly must be out of its way.
			var ball := Vector3(_bend(maxf(0.0, MPS * since - GreatBody.RADIUS)), GreatBody.RADIUS, GreatBody.RADIUS - MPS * since)
			hit = hit or (since > 0.05 and at.distance_to(ball) < GreatBody.RADIUS - 2.0)
		struck += 1 if hit else 0
		if T.plant_active("--plant-on-bed"):
			last.x *= 0.3
		if absf(last.x - _bend(maxf(0.0, -last.z))) < 10.5:
			on_bed += 1
		ends[last.snapped(Vector3.ONE * 0.05)] = true
	var _a := t.check("no brick comes to lie where the great ball rolls", on_bed == 0, "%d of %d" % [on_bed, count])
	var _b := t.check("none is run over in the air", struck == 0, "%d" % struck)
	var _c := t.check("no brick jumps", jump < 90.0, "%.0f m/s at most" % jump)
	var _d := t.check("no two of them lie alike", ends.size() > count * 0.95, "%d places" % ends.size())
	wall.free()


func _bells() -> void:
	var bell: Node = BELL.instantiate()
	var dark: MeshInstance3D = bell.get_node("Lamps")
	var burning: MeshInstance3D = bell.get_node("Flames")
	var tall := burning.mesh.get_aabb().size.y if not T.plant_active("--plant-same") else dark.mesh.get_aabb().size.y
	# On a gate of 6 m, seen from 50 m on a screen 1080 high.
	var pixels := tall * 6.0 / 50.0 * 1080.0 / (2.0 * tan(deg_to_rad(35.0)))
	var _c := t.check("a burning bell is told from a dark one by its shape", tall > dark.mesh.get_aabb().size.y * 8.0 and pixels > 20.0, "%.0f pixels at 50 m" % pixels)
	bell.free()
