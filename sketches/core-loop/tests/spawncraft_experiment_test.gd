extends SceneTree
# guards: src/world/director.gd request_arrivals

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Cards := preload("res://src/world/director_cards.gd")

var _t := T.new("spawncraft_experiment_test")


class SlopedCanyonTerrain:
	# Slopes upward laterally toward +X (west/east canyon rim walls) and gently uphill ahead.
	func height(x: float, z: float) -> float:
		var rim := clampf((absf(x) - 10.0) * 0.45, 0.0, 26.0)
		var back := clampf((-z - 20.0) * 0.12, 0.0, 8.0)
		return rim + back


func _initialize() -> void:
	_compare_approaches()
	_check_multi_role_packs()
	_check_role_coverage_and_vignettes()
	_check_clock_determinism()
	_check_zero_overlap_and_bounds()
	_check_steep_cliff_rejection()
	quit(_t.verdict())


# The director sends six machines at most in one call (PackMuster.MAX_PACK), so a horde comes as packs.
static func _send(d: Director, kind: String, count: int, ball: Vector2, heading: Vector2) -> int:
	var queued := 0
	for first in range(0, count, PackMuster.MAX_PACK):
		queued += d.request_arrivals(kind, mini(PackMuster.MAX_PACK, count - first), ball, heading)
	return queued


static func _forward_share(points: Array[Vector2], ball: Vector2, heading: Vector2) -> float:
	if points.is_empty():
		return 0.0
	var ahead := 0
	for p in points:
		if (p - ball).dot(heading) > 0.0:
			ahead += 1
	return float(ahead) / float(points.size())


static func _mean_depth(points: Array[Vector2], ball: Vector2, heading: Vector2) -> float:
	if points.is_empty():
		return 0.0
	var sum := 0.0
	for p in points:
		sum += (p - ball).dot(heading)
	return sum / float(points.size())


static func _mean_height(points: Array[Vector2], terrain) -> float:
	if points.is_empty():
		return 0.0
	var sum := 0.0
	for p in points:
		sum += float(terrain.height(p.x, p.y))
	return sum / float(points.size())


static func _spread_radius(points: Array[Vector2]) -> float:
	if points.size() <= 1:
		return 0.0
	var center := Vector2.ZERO
	for p in points:
		center += p
	center /= float(points.size())
	var sum := 0.0
	for p in points:
		sum += p.distance_to(center)
	return sum / float(points.size())


func _baseline_wave(kind_count: int, ball: Vector2, heading: Vector2, taken: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in kind_count:
		var angle := heading.angle() + TAU * i / maxi(1, kind_count)
		for attempt in Director.TRIES * 2:
			var ray := Vector2.from_angle(angle + attempt * Director.GOLDEN_ANGLE)
			var ring := 1 + floori(attempt / 4.0)
			var at := ball + ray * (Director.MIN_GAP + Director.PACK_SPREAD * ring)
			var ok := true
			for other in taken:
				if at.distance_to(other) < Director.PACK_SPREAD - 0.0001:
					ok = false
					break
			if ok:
				out.append(at)
				taken.append(at)
				break
	return out


func _flat_wall_wave(kind_count: int, ball: Vector2, heading: Vector2, depth_m: float, taken: Array[Vector2]) -> Array[Vector2]:
	var side := Vector2(-heading.y, heading.x)
	var out: Array[Vector2] = []
	for i in kind_count:
		var col := i % 10
		var row := i / 10
		var at := ball + heading * (depth_m + float(row) * Director.PACK_SPREAD * 1.15) \
			+ side * ((float(col) - 4.5) * Director.PACK_SPREAD * 1.1)
		var ok := true
		for other in taken:
			if at.distance_to(other) < Director.PACK_SPREAD - 0.0001:
				ok = false
				break
		if ok:
			out.append(at)
			taken.append(at)
	return out


static func _quadrant_coverage(points: Array[Vector2], ball: Vector2, heading: Vector2) -> int:
	var side := Vector2(-heading.y, heading.x)
	var seen := {}
	for p in points:
		var rel := p - ball
		var q := (1 if rel.dot(heading) >= 0.0 else 0) * 2 + (1 if rel.dot(side) >= 0.0 else 0)
		seen[q] = true
	return seen.size()


static func _mean_dist(points: Array[Vector2], ball: Vector2) -> float:
	if points.is_empty():
		return 0.0
	var sum := 0.0
	for p in points:
		sum += p.distance_to(ball)
	return sum / float(points.size())


func _compare_approaches() -> void:
	var ball := Vector2.ZERO
	var heading := Vector2.UP
	var terrain := SlopedCanyonTerrain.new()

	# Approach A: Baseline 360-degree golden-angle radial scatter.
	var taken_a: Array[Vector2] = []
	var chasers_a := _baseline_wave(36, ball, heading, taken_a)
	var lobbers_a := _baseline_wave(7, ball, heading, taken_a)
	var wings_a := _baseline_wave(5, ball, heading, taken_a)

	# Approach B: Flat frontal wall (directional but no role depth / wing cohesion).
	var taken_b: Array[Vector2] = []
	var chasers_b := _flat_wall_wave(36, ball, heading, Director.MIN_GAP + 4.0, taken_b)
	var lobbers_b := _flat_wall_wave(7, ball, heading, Director.MIN_GAP + 4.0, taken_b)
	var wings_b := _flat_wall_wave(5, ball, heading, Director.MIN_GAP + 4.0, taken_b)

	# Approach C2: Close-quarters 4-quadrant converging pincer ribbons + elevated overlook + tight wing.
	var d := Director.new(7)
	d.terrain = terrain
	d.play_rect = Rect2(-150.0, -150.0, 300.0, 300.0)
	var q_chaser := _send(d, "chaser", 36, ball, heading)
	var q_lobber := _send(d, "lobber", 7, ball, heading)
	var q_wing := _send(d, "swarm_remnant", 5, ball, heading)
	var chasers_c: Array[Vector2] = []
	var lobbers_c: Array[Vector2] = []
	var wings_c: Array[Vector2] = []
	for a in d.arrivals:
		var k: String = Director.KIND_NAMES[int(a["kind"])]
		if k == "chaser":
			chasers_c.append(a["at"])
		elif k == "lobber":
			lobbers_c.append(a["at"])
		elif k == "swarm_remnant":
			wings_c.append(a["at"])

	var sep_a := _mean_depth(lobbers_a, ball, heading) - _mean_depth(chasers_a, ball, heading)
	var sep_b := _mean_depth(lobbers_b, ball, heading) - _mean_depth(chasers_b, ball, heading)
	var sep_c := _mean_depth(lobbers_c, ball, heading) - _mean_depth(chasers_c, ball, heading)
	var quads_c := _quadrant_coverage(chasers_c, ball, heading)
	var chaser_d_a := _mean_dist(chasers_a, ball)
	var chaser_d_c := _mean_dist(chasers_c, ball)

	print("SPAWNCRAFT EXPERIMENT (36 chaser / 7 lobber / 5 swarm_remnant):")
	print("  A baseline  | fwd=%.2f | quads=%d/4 | chaser_d=%.1fm | role_depth_sep=%+.1fm | wing_spread=%.1fm | lobber_h=%.1fm" % [
		_forward_share(chasers_a, ball, heading), _quadrant_coverage(chasers_a, ball, heading), chaser_d_a, sep_a, _spread_radius(wings_a), _mean_height(lobbers_a, terrain)])
	print("  B flat_wall | fwd=%.2f | quads=%d/4 | chaser_d=%.1fm | role_depth_sep=%+.1fm | wing_spread=%.1fm | lobber_h=%.1fm" % [
		_forward_share(chasers_b, ball, heading), _quadrant_coverage(chasers_b, ball, heading), _mean_dist(chasers_b, ball), sep_b, _spread_radius(wings_b), _mean_height(lobbers_b, terrain)])
	print("  C2 pincer   | fwd=%.2f | quads=%d/4 | chaser_d=%.1fm | role_depth_sep=%+.1fm | wing_spread=%.1fm | lobber_h=%.1fm" % [
		_forward_share(chasers_c, ball, heading), quads_c, chaser_d_c, sep_c, _spread_radius(wings_c), _mean_height(lobbers_c, terrain)])

	_t.check("Approach C2 places full 36+7+5 horde cleanly",
		q_chaser == 36 and q_lobber == 7 and q_wing == 5,
		"queued=%d/%d/%d" % [q_chaser, q_lobber, q_wing])
	_t.check("Approach C2 keeps tight 4-quadrant close-quarters encirclement",
		quads_c == 4 and chaser_d_c <= 32.0 and _forward_share(chasers_c, ball, heading) >= 0.55,
		"quads=%d dist=%.1f fwd=%.2f" % [quads_c, chaser_d_c, _forward_share(chasers_c, ball, heading)])
	_t.check("Approach C2 beats both baseline and flat wall on lobber-behind-ribbon depth",
		sep_c >= 12.0 and sep_c > sep_a + 10.0 and sep_c > sep_b + 10.0,
		"C2=%.1f A=%.1f B=%.1f" % [sep_c, sep_a, sep_b])
	_t.check("Approach C2 clusters swarm_remnant wing tighter than baseline scatter",
		_spread_radius(wings_c) < _spread_radius(wings_a) * 0.5,
		"C2=%.1f A=%.1f" % [_spread_radius(wings_c), _spread_radius(wings_a)])
	_check_throwers_stand_high(terrain, ball, heading)


# One pack of runners and then one of throwers, as the game sends them, against the same twelve scattered round the ball.
func _check_throwers_stand_high(terrain: SlopedCanyonTerrain, ball: Vector2, heading: Vector2) -> void:
	var d := Director.new(7)
	d.terrain = terrain
	d.play_rect = Rect2(-150.0, -150.0, 300.0, 300.0)
	var runners_sent := d.request_arrivals("chaser", PackMuster.MAX_PACK, ball, heading)
	var runners: Array[Vector2] = []
	for a: Dictionary in d.arrivals:
		runners.append(a["at"])
	var side := Vector2(-heading.y, heading.x)
	var left := runners.filter(func(at: Vector2) -> bool: return (at - ball).dot(side) < 0.0).size()
	var _beside := _t.check("one pack of runners comes close, ahead of the ball and on both sides of its way",
		runners_sent == PackMuster.MAX_PACK and left > 0 and left < runners.size() and _mean_dist(runners, ball) <= 32.0
		and _forward_share(runners, ball, heading) >= 0.55,
		"%d sent, %d left, %.1f m off, %.2f ahead" % [runners_sent, left, _mean_dist(runners, ball), _forward_share(runners, ball, heading)])
	var sent := d.request_arrivals("lobber", PackMuster.MAX_PACK, ball, heading)
	var stands: Array[Vector2] = []
	for a: Dictionary in d.arrivals.slice(runners.size()):
		stands.append(a["at"])
	var taken: Array[Vector2] = []
	var _scattered_runners := _baseline_wave(PackMuster.MAX_PACK, ball, heading, taken)
	var scattered := _mean_height(_baseline_wave(PackMuster.MAX_PACK, ball, heading, taken), terrain)
	var high := _mean_height(stands, terrain)
	var _higher := _t.check("a pack of throwers claims higher ground than a scatter", sent == PackMuster.MAX_PACK and high > scattered + 1.0,
		"%d sent, %.1f m up, scattered %.1f" % [sent, high, scattered])


func _check_multi_role_packs() -> void:
	var d := Director.new(12)
	d.terrain = SlopedCanyonTerrain.new()
	d.play_rect = Rect2(-150.0, -150.0, 300.0, 300.0)
	d.stage_time = 90.0
	var kinds := ["plated_brute", "chaser", "lobber", "swarm_remnant"]
	d.authored = [{"id": "anchor_test", "kinds": kinds}]
	d.elite = {}
	d.elite_arrival = 0
	for _i in 30:
		d.advance(0.5, 0, Vector2.ZERO, Vector2.ZERO, Vector2.UP)
		if not d.arrivals.is_empty():
			break
	_t.eq("multi-role vignette pack queues all members", d.arrivals.size(), kinds.size())
	var by_kind := {}
	for a in d.arrivals:
		by_kind[Director.KIND_NAMES[int(a["kind"])]] = a
	var brute_d := Vector2.ZERO.distance_to(by_kind["plated_brute"]["at"])
	var chaser_d := Vector2.ZERO.distance_to(by_kind["chaser"]["at"])
	var lobber_d := Vector2.ZERO.distance_to(by_kind["lobber"]["at"])
	_t.check("vanguard brute anchors closer than overlook lobber",
		brute_d + 6.0 < lobber_d and brute_d <= chaser_d + 2.0,
		"brute=%.1f chaser=%.1f lobber=%.1f" % [brute_d, chaser_d, lobber_d])
	_t.check("pack arrivals tag role and vignette metadata",
		String(by_kind["plated_brute"].get("role", "")) == "vanguard"
		and String(by_kind["lobber"].get("role", "")) == "overlook"
		and String(by_kind["swarm_remnant"].get("role", "")) == "wing"
		and String(by_kind["plated_brute"].get("vignette", "")) == "anchor_ambush")


func _check_role_coverage_and_vignettes() -> void:
	var missing: Array[String] = []
	for kind in Director.KIND_NAMES:
		if not Cards.ROLE_ECOLOGY.has(kind):
			missing.append(kind)
	_t.check("every Director.KIND_NAMES entry has an explicit ecology role", missing.is_empty(), str(missing))
	var d := Director.new(21)
	d.stage_time = 90.0
	var seen := {}
	for _i in 8:
		d.request_arrivals("chaser", 1, Vector2.ZERO, Vector2.UP)
		var pack := d.compose()
		if not pack.is_empty() and not d.packs.is_empty():
			seen[String(d.packs[-1].get("vignette", ""))] = true
	_t.check("compose tags vignette recipes across encounters", seen.size() >= 2, str(seen.keys()))


func _check_clock_determinism() -> void:
	var first := []
	for hz: int in [60, 90, 120]:
		var d := Director.new(77)
		d.paused = true
		d.request_arrivals("chaser", 12, Vector2.ZERO, Vector2.UP)
		d.request_arrivals("lobber", 4, Vector2.ZERO, Vector2.UP)
		var early := []
		var dt := 1.0 / float(hz)
		for tick in hz - 1:
			early.append_array(d.advance(dt, 0))
		var due := d.advance(dt * 1.05, 0)
		var positions := due.map(func(a): return a["at"])
		if first.is_empty():
			first = positions
		_t.check("contextual arrivals release identically at %d Hz" % hz,
			early.is_empty() and positions == first, "due=%d" % due.size())


func _check_zero_overlap_and_bounds() -> void:
	var d := Director.new(33)
	d.terrain = SlopedCanyonTerrain.new()
	d.play_rect = Rect2(-150.0, -150.0, 300.0, 300.0)
	var sent := 0
	for pack: Array in [["chaser", 36], ["lobber", 7], ["swarm_remnant", 5], ["chaser", 24]]:
		sent += _send(d, String(pack[0]), int(pack[1]), Vector2.ZERO, Vector2.UP)
	var overlaps := 0
	var out_of_bounds := 0
	for i in d.arrivals.size():
		var a: Vector2 = d.arrivals[i]["at"]
		if not d.play_rect.has_point(a) or a.distance_to(Vector2.ZERO) < Director.MIN_GAP:
			out_of_bounds += 1
		for j in range(i + 1, d.arrivals.size()):
			if a.distance_to(d.arrivals[j]["at"]) < Director.PACK_SPREAD - 0.001:
				overlaps += 1
	_t.check("stacked multi-wave horde keeps zero overlaps and stays in bounds",
		sent == d.arrivals.size() and overlaps == 0 and out_of_bounds == 0,
		"total=%d overlaps=%d oob=%d" % [d.arrivals.size(), overlaps, out_of_bounds])


class MesaCliffTerrain:
	# Flat floor with a sheer vertical mesa wall ring at radius 38..48m and flat top beyond 48m.
	func height(x: float, z: float) -> float:
		var r := Vector2(x, z).length()
		if r < 38.0:
			return 0.0
		if r < 48.0:
			return (r - 38.0) * 3.0
		return 30.0


func _check_steep_cliff_rejection() -> void:
	var cliff := MesaCliffTerrain.new()
	var d := Director.new(91)
	d.terrain = cliff
	d.play_rect = Rect2(-150.0, -150.0, 300.0, 300.0)
	var q_lob := _send(d, "lobber", 7, Vector2.ZERO, Vector2.UP)
	var floating := 0
	for a in d.arrivals:
		var p: Vector2 = a["at"]
		var lo := float(cliff.height(p.x, p.y))
		var hi := lo
		for off: Vector2 in [Vector2(Director.SLOPE_SAMPLE_M, 0.0), Vector2(-Director.SLOPE_SAMPLE_M, 0.0),
				Vector2(0.0, Director.SLOPE_SAMPLE_M), Vector2(0.0, -Director.SLOPE_SAMPLE_M)]:
			var h := float(cliff.height(p.x + off.x, p.y + off.y))
			lo = minf(lo, h)
			hi = maxf(hi, h)
		if (hi - lo) > Director.MAX_OVERLOOK_SLOPE_M:
			floating += 1
	_t.check("overlook lobbers reject sheer mesa cliffs and perch on flat ground",
		q_lob == 7 and floating == 0, "queued=%d floating=%d" % [q_lob, floating])
