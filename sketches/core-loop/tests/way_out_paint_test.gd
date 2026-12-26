# PLANT --plant-corner-heights -> [the chevron lies on one surface]
# PLANT --plant-park-heights -> [a mark on a deck over a shaft: the chevron lies on the deck]
extends SceneTree

# W1-05 (PF-16, the telegraph half): a warning showed where the hit lands and not where to go. While
# the ball stands in a warning the dodge watch publishes the way out of it (near_miss.gd escape:
# the flat way to the nearest edge and how far it is), and the floor paint (way_out_paint.gd) lays
# one bone chevron just past that edge, on the safe side, and nothing on the red. Brindle's ram keeps it up while the hull is still on its way (its lane is live before
# the nose arrives), and an air-only mark raises none, since its answer is to stay down.

const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const WayOutPaint := preload("res://src/presentation/way_out_paint.gd")
const T := preload("res://tests/support/t.gd")

# The outline of a warning lies this far past its edge (ground_light.gd).
const EDGE_LINE_M := 0.3

var _t := T.new("way_out_paint_test")


class _Bus:
	signal player_hit(amount: float, source: String)
	signal near_miss(kind: String, at: Vector3)


func _initialize() -> void:
	_reach()
	_strokes()
	_surfaces()
	_watched.call_deferred()


func _reach() -> void:
	var ring := {"form": "radial", "centre": Vector3.ZERO, "r_in": 0.0, "r_out": 6.0, "a0": 0.0, "a1": TAU}
	var way := NearMiss.way_out_reach(ring, Vector3(2.0, 0.0, 0.0))
	_t.near("a ring: the edge is 4 m out", way["metres"], 4.0)
	var lane := {"form": "lane", "centre": Vector3.ZERO, "dir": Vector3.RIGHT, "back": 0.0, "length": 30.0, "half_width": 2.0}
	way = NearMiss.way_out_reach(lane, Vector3(10.0, 0.0, 0.5))
	_t.near("a lane: 1.5 m to its nearer side", way["metres"], 1.5)
	way = NearMiss.way_out_reach(lane, Vector3(0.5, 0.0, 0.0))
	_t.near("a lane, at its start: 0.5 m back off the start", way["metres"], 0.5)
	way = NearMiss.way_out_reach(lane, Vector3(29.0, 0.0, 0.2))
	_t.near("a lane, at its far end: 1 m off the end", way["metres"], 1.0)
	var charge := {"form": "lane", "centre": Vector3.ZERO, "dir": Vector3.RIGHT, "back": 4.0, "length": 30.0, "half_width": 6.0}
	way = NearMiss.way_out_reach(charge, Vector3(-3.0, 0.0, 0.0))
	_t.check("a lane reaching back: 1 m back off its back end", way["dir"].is_equal_approx(Vector3.LEFT) and is_equal_approx(way["metres"], 1.0), str(way))
	var band := {"form": "radial", "centre": Vector3.ZERO, "r_in": 4.0, "r_out": 10.0, "a0": 0.0, "a1": TAU}
	way = NearMiss.way_out_reach(band, Vector3(0.0, 0.0, 5.0))
	_t.near("a band, nearer its hole: 1 m in", way["metres"], 1.0)
	# The swatter's sweep (swatter.gd: 55 degrees each side, 7.5 m): on its centre line 4 m out the
	# nearer side is 3.28 m away straight across, and the way ends on that side's edge line.
	var half := deg_to_rad(55.0)
	var sweep := {"form": "radial", "centre": Vector3.ZERO, "r_in": 0.0, "r_out": 7.5, "a0": -half, "a1": half}
	var at := Vector3(4.0, 0.0, 0.0)
	way = NearMiss.way_out_reach(sweep, at)
	_t.near("a wedge: the way across its side is the distance to the side", way["metres"], 4.0 * sin(half))
	var past: Vector3 = at + way["dir"] * (way["metres"] + 0.05)
	_t.check("and that far along it the ball is out of the wedge", absf(atan2(past.z, past.x)) > half, "at %s" % past)
	var wide := {"form": "radial", "centre": Vector3.ZERO, "r_in": 0.0, "r_out": 30.0, "a0": -2.6, "a1": 2.6}
	way = NearMiss.way_out_reach(wide, Vector3(2.0, 0.0, 0.0))
	_t.check("a wide sector: never across the side behind the ball", way["dir"].is_equal_approx(Vector3.RIGHT), str(way))
	_t.check("no shape: no way and no distance", NearMiss.way_out_reach({}, Vector3.ZERO)["dir"] == Vector3.ZERO and NearMiss.way_out_reach({}, Vector3.ZERO)["metres"] == 0.0)


func _strokes() -> void:
	var at := Vector3(5.0, 2.0, 5.0)
	var on_red := []
	var on_ball := []
	var headless := []
	var jumps := []
	for way: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(-0.6, 0.0, 0.8)]:
		var last := -1.0
		for i in range(2, 201):
			var metres := i * 0.1
			for crowded in [false, true]:
				var strokes := WayOutPaint.strokes_for(at, way, metres, crowded)
				var arms := strokes.filter(func(s: Dictionary) -> bool: return s["alpha"] >= 0.9 and (s["to"] - s["from"]).dot(way) > 0.2)
				if arms.size() < 2 or arms.size() % 2 != 0 or strokes.any(func(s: Dictionary) -> bool: return (s["to"] - s["from"]).dot(way) <= 0.2):
					headless.append([metres, crowded])
				for stroke: Dictionary in strokes:
					for corner: Vector3 in WayOutPaint.outline(stroke):
						var off := Vector3(corner.x - at.x, 0.0, corner.z - at.z)
						if not stroke.get("rim", false) and off.dot(way) < metres + EDGE_LINE_M:
							on_red.append([metres, crowded, off.dot(way)])
						if off.length() < 1.2:
							on_ball.append([metres, crowded])
			var tip: float = (WayOutPaint.strokes_for(at, way, metres)[0]["to"] - at).dot(way)
			if last > 0.0 and absf(tip - last) > 0.11:
				jumps.append(metres)
			last = tip
	_t.check("0.2 to 20 m: a full chevron always points the way, and nothing lies across it", headless.is_empty(), str(headless.slice(0, 4)))
	_t.check("nothing on the floor lies on the red or its edge line", on_red.is_empty(), "%d corners, first %s" % [on_red.size(), on_red.slice(0, 3)])
	_t.check("nothing lies on the ball", on_ball.is_empty(), str(on_ball.slice(0, 4)))
	_t.check("the chevron never jumps while the way grows", jumps.is_empty(), str(jumps.slice(0, 4)))
	var paint = WayOutPaint.new()
	paint.paint({"dir": Vector3.BACK, "metres": 3.0}, at)
	_t.check("painted: shown, with a mesh", paint.visible and paint.mesh.get_surface_count() == 1)
	paint.paint({}, at)
	_t.check("no warning: gone", not paint.visible and paint.mesh.get_surface_count() == 0)
	paint.paint({"dir": Vector3.BACK, "metres": 3.0}, at)
	var gone := Node.new()
	paint.setup(RefCounted.new(), Callable(gone, "free"), Callable())
	gone.free()
	paint._process(0.016)
	_t.check("the ball gone while it shows: the paint goes too", not paint.visible)
	paint.free()


# Keeps the corners it paints, four to a stroke. Planted, every corner takes its own height, as it was.
class _Seen extends WayOutPaint:
	var corners_seen := PackedVector3Array()
	var cornered := OS.get_cmdline_user_args().has("--plant-corner-heights")

	func _tri(corners: Array[Vector3], heights: Array[float], color: Color, origin: Vector2) -> void:
		for i in corners.size():
			if cornered:
				heights[i] = _height(corners[i]) + LIFT_M
			corners_seen.append(Vector3(corners[i].x, heights[i], corners[i].z))
		super(corners, heights, color, origin)


# Whole on one surface over ledges, on a slope and beside a step, and never gone.
func _surfaces() -> void:
	var grounds := {
		"level": [0.0, func(_x: float, _z: float) -> float: return 0.0],
		"a 43 % slope": [0.43, func(x: float, z: float) -> float: return 0.43 * (x * 0.6 + z * 0.8)],
		"a step beside one arm": [0.0, func(x: float, _z: float) -> float: return 1.0 if x > 0.3 else 0.0],
		"a slope down to a ledge": [0.3, func(x: float, _z: float) -> float: return -0.3 * x - (1.0 if x > 4.0 else 0.0)],
	}
	for drop: float in [1.0, 3.0]:
		grounds["a ledge down %d m" % drop] = [0.0, func(_x: float, z: float) -> float: return -drop if z > 4.0 else 0.0]
		grounds["a ledge down %d m, slanted" % drop] = [0.0, func(x: float, z: float) -> float: return -drop if x + z > 5.6 else 0.0]
		grounds["a ledge up %d m" % drop] = [0.0, func(_x: float, z: float) -> float: return drop if z > 4.0 else 0.0]
	for name: String in grounds:
		var height: Callable = grounds[name][1]
		var allowed := rad_to_deg(atan(grounds[name][0])) + 10.0
		var steep := []
		var gone := []
		var near := []
		var split := []
		for way: Vector3 in [Vector3.BACK, Vector3(1.0, 0.0, 1.0).normalized(), Vector3.RIGHT]:
			for i in range(0, 61):
				var metres := i * 0.1
				var paint := _Seen.new()
				paint.setup(null, func() -> Vector3: return Vector3(0.0, height.call(0.0, 0.0) + 1.0, 0.0), height)
				paint.paint({"dir": way, "metres": metres}, Vector3(0.0, height.call(0.0, 0.0) + 1.0, 0.0))
				if not paint.visible or paint.mesh.get_surface_count() == 0:
					gone.append(metres)
					paint.free()
					continue
				var points := paint.corners_seen
				for k in range(0, points.size(), 4):
					for side in 4:
						var edge := points[k + (side + 1) % 4] - points[k + side]
						var lean := rad_to_deg(atan2(absf(edge.y), Vector2(edge.x, edge.z).length()))
						if lean > allowed:
							steep.append([way, metres, roundi(lean)])
				# Every corner lies near the ground, wherever no step runs along beside the way.
				if name != "a step beside one arm" and not (name.contains("slanted") and way == Vector3.RIGHT):
					for p in points:
						if absf(p.y - height.call(p.x, p.z)) > 0.7:
							split.append([way, metres, p])
							break
				for p in points:
					if Vector2(p.x, p.z).length() < 1.2:
						near.append([way, metres])
				paint.free()
		_t.check("%s: the chevron lies on one surface" % name, steep.is_empty(), "%d edges, first %s" % [steep.size(), steep.slice(0, 3)])
		_t.check("%s: it always stands, clear of the ball" % name, gone.is_empty() and near.is_empty(), "%s, %s" % [gone.slice(0, 3), near.slice(0, 3)])
		_t.check("%s: and on the ground there" % name, split.is_empty(), "%d, first %s" % [split.size(), split.slice(0, 3)])


class _Shaft:
	func height(_x: float, _z: float) -> float:
		return -20.0


# A deck that only the mark's own ground knows, like the Hoist Warden's over his shaft.
class _Deck extends _Shaft:
	func height(x: float, z: float) -> float:
		return 0.0 if Vector2(x, z).length() <= 13.0 else super(x, z)


func _on_a_deck() -> void:
	var at := Vector3(1.0, 1.0, 0.0)
	var watch := NearMiss.new()
	watch.setup(_Bus.new(), func() -> Vector3: return at)
	root.add_child(watch)
	var mark := Telegraph.ring(root, _Deck.new(), Threat.Type.INSTANT, Vector3.ZERO, 5.0)
	watch.step(1.0 / 60.0)
	var escape := watch.escape().duplicate()
	if OS.get_cmdline_user_args().has("--plant-park-heights"):
		escape.erase("terrain")
	var paint := _Seen.new()
	paint.setup(watch, func() -> Vector3: return at, _Shaft.new().height)
	paint.paint(escape, at)
	var low := 0
	for p in paint.corners_seen:
		if absf(p.y) > 0.5:
			low += 1
	_t.check("a mark on a deck over a shaft: the chevron lies on the deck", paint.visible and paint.corners_seen.size() > 0 and low == 0, "%d of %d corners off it, way %s" % [low, paint.corners_seen.size(), escape])
	paint.free()
	mark.free()
	watch.free()


# The dodge watch reads threats in the tree, which takes them only once _initialize returns.
func _watched() -> void:
	_on_a_deck()
	var at := [Vector3(1.0, 0.0, -20.0)]
	var bus := _Bus.new()
	var watch := NearMiss.new()
	watch.setup(bus, func(): return at[0])
	root.add_child(watch)
	var ram := Hazard.new()
	ram.commit_lane("charge", Threat.Type.LANE, Vector3.ZERO, Vector3(0, 0, -1), 3.0, 40.0, 4.0, 5.0, 1.0, 2.0)
	ram.lane_front = 3.0
	ram.state = Hazard.LIVE
	ram.add_to_group(Threat.GROUP)
	root.add_child(ram)
	watch.step(1.0 / 60.0)
	var escape: Dictionary = watch.escape()
	var half: float = ram.descriptor()["half_width"]
	_t.check("in the ram's lane with the hull on its way: a way out", not escape.is_empty() and escape["dir"].is_equal_approx(Vector3.RIGHT), str(escape))
	_t.near("to the nearer rail", float(escape.get("metres", -1.0)), half - 1.0)
	var ring := Hazard.new()
	ring.commit_annulus("slam", Threat.Type.INSTANT, Vector3(1.0, 0.0, -20.0), Vector2(0.0, 6.0), 4.0, 2.0, 1.0)
	ring.age = 1.8
	ring.add_to_group(Threat.GROUP)
	root.add_child(ring)
	watch.step(1.0 / 60.0)
	var pick: Dictionary = watch.escape()
	_t.check("two warnings: the way out of the one nearer landing, the one the diamond fills for", not pick.is_empty() and is_equal_approx(pick["run"], watch.standing_in()) and pick["metres"] > 5.0, str(pick))
	ring.free()
	at[0] = Vector3(half + 2.0, 0.0, -20.0)
	watch.step(1.0 / 60.0)
	_t.check("out of the lane: none", watch.escape().is_empty())
	ram.free()
	var net := Node3D.new()
	net.set_script(_air_mark())
	net.add_to_group(Threat.GROUP)
	root.add_child(net)
	at[0] = Vector3.ZERO
	watch.step(1.0 / 60.0)
	_t.check("an air-only mark: none (stay down)", watch.escape().is_empty() and watch.standing_in() < 0.0)
	net.free()
	watch.free()
	quit(_t.verdict())


static func _air_mark() -> GDScript:
	var script := GDScript.new()
	script.source_code = """extends Node3D
func contains(_at: Vector3) -> bool:
	return true
func descriptor() -> Dictionary:
	return {"form": "radial", "centre": Vector3.ZERO, "r_in": 0.0, "r_out": 5.0, "a0": 0.0, "a1": TAU, "progress": 0.5, "live": false, "air": true}
"""
	script.reload()
	return script
