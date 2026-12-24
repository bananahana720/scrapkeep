extends SceneTree

# Whether a place in the world lies in the Flume's trough and how far from its edge (trough.gd room_inside), every few
# metres from the mouth to the end, over the breaking bridge too: in the middle, just inside and just outside both walls,
# high over the floor, on the canyon floor below, in front of the mouth and past the end.
# And how far a place between its walls lies under the higher edge (under_edge), against the ring the wood is built from.

const Trough := preload("res://src/world/trough.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

const EVERY_M := 2.0
const OFF_WALL_M := 2.0
const NEAR_M := 0.5
const EDGE_NEAR_M := 0.15
const OFF_END_M := 0.5

var t := preload("res://tests/support/t.gd").new("trough_room_test")


func _initialize() -> void:
	var trough := Trough.from_row(Trough.row_in(ParkSchema.read_file("res://src/world/park/park_flume.json").data, "trough_big"))
	var line := trough.line
	var wrong := {}
	var on_bridge := 0
	var d := trough.mouth_m + trough.mouth_len_m
	while d < line.total - 10.0:
		var middle := line.at(d) + Vector3.UP
		var half := trough.half_width(d)
		var want := {"middle": [middle, minf(half, 1.0 + Trough.UNDER_FLOOR_M)], "60 m over it": [middle + Vector3.UP * 60.0, half]}
		for way: float in [-1.0, 1.0]:
			want["inside wall %d" % way] = [middle + line.side(d) * way * (half - OFF_WALL_M), OFF_WALL_M]
			want["outside wall %d" % way] = [middle + line.side(d) * way * (half + OFF_WALL_M), -OFF_WALL_M]
		for place: String in want:
			if absf(trough.room_inside(want[place][0]) - want[place][1]) > NEAR_M:
				wrong[place] = wrong.get(place, []) + ["%.0f m: %.2f, not %.2f" % [d, trough.room_inside(want[place][0]), want[place][1]]]
		if trough.room_inside(line.at(d) + Vector3.DOWN * 10.0) >= 0.0:
			wrong["under it"] = wrong.get("under it", []) + [d]
		on_bridge += int(d > trough.bow_span().x and d < trough.bow_span().z)
		d += EVERY_M
	t.check("it knows every place along the whole trough", wrong.is_empty(), str(wrong).left(900))
	t.check("the breaking bridge was asked too", on_bridge > 15, str(on_bridge))
	var mouth := line.at(trough.mouth_m) + Vector3.UP
	t.near("5 m in front of the mouth is 5 m outside", trough.room_inside(mouth - line.tangent(trough.mouth_m) * 5.0), -5.0, NEAR_M)
	t.near("5 m past the end is 5 m outside", trough.room_inside(line.at(line.total) + line.tangent(line.total) * 5.0), -5.0, NEAR_M)
	_under_the_edge(trough)
	quit(t.verdict())


func _under_the_edge(trough: Trough) -> void:
	var line := trough.line
	var wrong := {}
	var asked := 0
	var missed := 0
	var low_walls := 0
	var d := trough.mouth_m + Trough.APRON_M
	while d < line.total - 1.0:
		var ring := trough.ring(d)
		var edge := maxf(ring[0].y, ring[-1].y)
		var middle := line.at(d)
		low_walls += int(absf(ring[0].y - ring[-1].y) > 1.0)
		var want := {}
		for k in ring.size():
			# Off the wood is towards the middle of the wall's round, on the flat floor straight up.
			var aside := (ring[k] - middle).dot(line.side(d))
			var flat_half := trough.half_width(d) - trough.radius
			var inward := (middle + line.side(d) * clampf(aside, -flat_half, flat_half) + Vector3.UP * trough.radius - ring[k]).normalized()
			# Where a wall ends the wood is asked half a metre below its end: on the face itself no answer is the right one.
			var j := k
			while j != Trough.PROFILE / 2 and ring[j].is_equal_approx(ring[k]) and (ring[k].is_equal_approx(ring[0]) or ring[k].is_equal_approx(ring[-1])):
				j += signi(Trough.PROFILE / 2 - k)
			var in_wood := ring[k].move_toward(ring[j], OFF_END_M) - inward * Trough.THICK_M * 0.5
			want["off the wall %d" % k] = [ring[k] + inward * 0.5, edge - ring[k].y - inward.y * 0.5]
			want["in the wood %d" % k] = [in_wood, edge - in_wood.y]
			want["behind the wood %d" % k] = [ring[k] - inward * (Trough.THICK_M + 0.5), 0.0]
		for up: float in [0.5, 4.0, edge - middle.y - 0.3]:
			want["%.1f m up the middle" % up] = [middle + Vector3.UP * up, edge - middle.y - up]
		for up: float in [-30.0, -3.0, -1.0, edge - middle.y + 0.3, 60.0]:
			want["%.1f m over the floor" % up] = [middle + Vector3.UP * up, 0.0]
		for place: String in want:
			# At the very top of a wall the wood ends, and half a metre off it may lie over the edge.
			var metres: float = maxf(want[place][1], 0.0)
			if metres < 0.2 and place.begins_with("in the wood"):
				continue
			var got := trough.under_edge(want[place][0])
			asked += 1
			if absf(got - metres) > EDGE_NEAR_M:
				missed += 1
				if not wrong.has(place):
					wrong[place] = "%.0f m: %.2f, not %.2f" % [d, got, metres]
		d += EVERY_M
	t.check("it knows how far under the higher edge a place lies, on the whole half round", wrong.is_empty(), "%d of %d: %s" % [missed, asked, str(wrong).left(900)])
	t.check("also over a low wall across from a high one", low_walls > 50, str(low_walls))
	t.eq("nothing in front of the mouth or past the end", [trough.under_edge(line.at(trough.mouth_m - 3.0) + Vector3.UP), trough.under_edge(line.at(line.total) + line.tangent(line.total) * 3.0 + Vector3.UP)], [0.0, 0.0])
	var stays := []
	var goes := []
	for i in trough.spans.size():
		var fallen := PackedByteArray()
		fallen.resize(trough.spans.size())
		fallen[i] = 1
		for k in trough.spans.size():
			var there := trough.under_edge(line.at((trough.spans[k].x + trough.spans[k].y) * 0.5) + Vector3.UP, fallen) > 0.0
			if k == i and there:
				stays.append(i)
			if k != i and not there:
				goes.append([i, k])
	t.check("a span that has come down no longer counts, held and breaking ones too", stays.is_empty(), str(stays))
	t.check("and only that one", goes.is_empty(), str(goes))
