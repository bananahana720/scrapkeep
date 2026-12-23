extends SceneTree
# Overlapping anchor fields (clip audit, 30 Oct; park_recipes.gd field_posts): two fields authored over the same ground
# planted two posts in one spot (dam hoodoo_5 and hoodoo_9 at (-489, 449), a saguaro grown through a hoodoo, the
# colliders merged). field_posts keeps an earlier field's posts and drops a later field's post within
# ANCHOR_POST_M of one.
# (a) per park, no two kept posts stand closer than ANCHOR_POST_M, of different fields or of one (anchor_posts drops a
#     lane-edge post on a kept post: flume hollow_trestles drew two at (-187, -147));
# (b) every dropped post has a kept post within ANCHOR_POST_M, so the ground it covered stays covered;
# (c) a field's own posts are untouched: its kept posts are anchor_posts' own, in order, and every one-post field (an
#     authored anchor such as crown tarn_west_gap_anchor) keeps its post;
# (d) no park plants two fields over the same ground: nothing is dropped in any of them, and a second field planted beside
#     a post drops its own (the positive control, in the two parks whose posts are single authored rows);
# (e) the perch tops are the kept posts: every PerchPoints.derive top stands on one.
# (f) no post of the Islands floats: the ground under its foot falls no lower than the post is sunk. Planted: a post on the
#     Quay's side curve.
# Evidence limit: placement data only; the look is the clip audit's stills.

const ParkGround := preload("res://tests/support/park_ground.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const PerchPoints := preload("res://src/world/perch_points.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := ["dam", "flume", "pit", "sinkhole", "islands", "crown"]
# Parks whose posts are single authored rows, to hook and to stand on.
const AUTHORED := ["islands", "crown"]
# The post's foot at 3.5 m from its middle, all the way round.
const FOOT_M := 3.5

var _t := T.new("park_field_posts_test")


func _initialize() -> void:
	call_deferred("_run")


func _park(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_%s.json" % name))


func _planted_drops(park: Dictionary) -> int:
	var twice: Dictionary = park.duplicate(true)
	var open := ParkRecipes.clear_zones(park)
	for row: Dictionary in park["park_rows"]:
		if ParkRecipes.is_anchor_field(row) and not ParkRecipes.anchor_posts(row, open).is_empty():
			var twin: Dictionary = row.duplicate(true)
			twin["id"] = "planted_twin"
			twin["at"][0] = float(twin["at"][0]) + 2.0
			twice["park_rows"].append(twin)
			break
	var rows := ParkRecipes.placed_rows(twice)
	var zones := ParkRecipes.clear_zones(twice)
	var kept := ParkRecipes.field_posts(rows, zones)
	var all := 0
	var stand := 0
	for i in rows.size():
		if ParkRecipes.is_anchor_field(rows[i]):
			all += ParkRecipes.anchor_posts(rows[i], zones).size()
			stand += kept.get(i, PackedVector2Array()).size()
	return all - stand


func _floating(points: PackedVector2Array, ground: Callable) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		var low := INF
		for i in 16:
			var q := p + Vector2.from_angle(TAU * i / 16.0) * FOOT_M
			low = minf(low, float(ground.call(q.x, q.y)))
		if float(ground.call(p.x, p.y)) - low > ParkRecipes.ANCHOR_SINK_M:
			out.append(p)
	return out


func _run() -> void:
	var gap := ParkRecipes.ANCHOR_POST_M
	for name: String in PARKS:
		var park := _park(name)
		var rows := ParkRecipes.placed_rows(park)
		var zones := ParkRecipes.clear_zones(park)
		var kept := ParkRecipes.field_posts(rows, zones)
		var points := PackedVector2Array()
		var dropped := PackedVector2Array()
		var own_ok := true
		var lost_single := 0
		for i in rows.size():
			if not ParkRecipes.is_anchor_field(rows[i]):
				continue
			var all := ParkRecipes.anchor_posts(rows[i], zones)
			var mine: PackedVector2Array = kept.get(i, PackedVector2Array())
			# Kept posts are a subsequence of the field's own posts.
			var k := 0
			for p in all:
				if k < mine.size() and mine[k] == p:
					k += 1
				else:
					dropped.append(p)
			own_ok = own_ok and k == mine.size()
			lost_single += 1 if all.size() == 1 and mine.is_empty() else 0
			for p in mine:
				points.append(p)
		var close := 0
		for a in points.size():
			for b in range(a + 1, points.size()):
				if points[a].distance_to(points[b]) < gap:
					close += 1
		_t.check("(a) %s: no two kept posts within %.0f m (%d posts)" % [name, gap, points.size()], close == 0, "%d pairs" % close)
		var lonely := 0
		for p in dropped:
			var near := false
			for q in points:
				if q.distance_to(p) < gap:
					near = true
					break
			lonely += 0 if near else 1
		_t.check("(b) %s: every dropped post has a kept post within %.0f m (%d dropped)" % [name, gap, dropped.size()], lonely == 0, "%d alone" % lonely)
		_t.check("(c) %s: kept posts are each field's own, in order" % name, own_ok)
		_t.eq("(c) %s: one-post fields that lose their post" % name, lost_single, 0)
		print("park_field_posts_test: %s keeps %d posts, drops %d" % [name, points.size(), dropped.size()])
		_t.eq("(d) %s plants no two fields over the same ground: posts dropped" % name, dropped.size(), 0)
		if AUTHORED.has(name):
			_t.check("%s has posts to hook and to stand on" % name, points.size() >= 6, str(points.size()))
			_t.eq("(d) %s, planted: a second field beside a post drops its own" % name, _planted_drops(park), 1)
			var flat := func(_x: float, _z: float) -> float: return 0.0
			var tops := PerchPoints.derive(park, flat)
			var stray := 0
			for top: Vector3 in tops:
				var on_kept := false
				for q in points:
					if Vector2(top.x, top.z).distance_to(q) < 0.01:
						on_kept = true
						break
				stray += 0 if on_kept else 1
			_t.check("(e) %s perch tops stand on kept posts only (%d tops, %d kept posts)" % [name, tops.size(), points.size()], stray == 0 and tops.size() <= points.size(), "%d tops off the kept posts" % stray)
		if name == "islands":
			var ground := ParkGround.ground("park_islands")
			_t.eq("(f) islands: posts with air under their foot", _floating(points, ground), PackedVector2Array())
			var curve := PackedVector2Array([Vector2(-333, -40)])
			_t.eq("(f) islands, planted: a post on the side curve floats", _floating(curve, ground), curve)
	quit(_t.verdict())
