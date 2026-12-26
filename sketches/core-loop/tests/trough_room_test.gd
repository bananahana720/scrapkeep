extends SceneTree

# Whether a place in the world lies in the Flume's trough and how far from its edge (trough.gd room_inside), every few
# metres from the mouth to the end, over the breaking bridge too: in the middle, just inside and just outside both walls,
# high over the floor, on the canyon floor below, in front of the mouth and past the end.
# Whoever would stand in it, on it, under it or in the way of a ball that rolls in is told the nearest place beside it
# (beside), and whoever stands beside it already stays.

const Trough := preload("res://src/world/trough.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

const EVERY_M := 2.0
const OFF_WALL_M := 2.0
const NEAR_M := 0.5
const BODY_M := 4.0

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
	_beside(trough)
	quit(t.verdict())


func _beside(trough: Trough) -> void:
	var line := trough.line
	var wrong := []
	var d := trough.mouth_m + 1.0
	while d < line.total - 1.0:
		var free := trough.half_width(d) + BODY_M
		for off: float in [-free + 0.5, -2.0, 0.0, 2.0, free - 0.5]:
			for up: float in [-10.0, 1.0, 40.0]:
				var asked := line.at(d) + line.side(d) * off + Vector3.UP * up
				var told := trough.beside(asked, BODY_M)
				if trough.room_inside(Vector3(told.x, line.at(d).y, told.z)) > -BODY_M + 1.0 or not is_equal_approx(told.y, asked.y) \
						or signf(off) * line.side(d).dot(told - line.at(d)) < 0.0:
					wrong.append("%.0f m, %.1f off, %.0f up: %s" % [d, off, up, told - asked])
		for way: float in [-1.0, 1.0]:
			var stands := line.at(d) + line.side(d) * way * (free + 1.0)
			if trough.beside(stands, BODY_M).distance_to(stands) > 0.01:
				wrong.append("%.0f m: moved from beside it" % d)
		d += EVERY_M * 2.0
	t.check("nobody is told to stand in it, on it or under it", wrong.is_empty(), "%d: %s" % [wrong.size(), str(wrong).left(700)])
	var on := line.tangent(trough.mouth_m)
	var way_in := line.at(trough.mouth_m) - on * (Trough.WAY_IN_M - 1.0)
	t.check("nor in the way of a ball that rolls in", absf(line.side(trough.mouth_m).dot(trough.beside(way_in, BODY_M) - way_in)) >= trough.half_width(trough.mouth_m))
	var far := line.at(trough.mouth_m) - on * (Trough.WAY_IN_M + BODY_M + 2.0)
	t.check("further out everybody stands where they like", trough.beside(far, BODY_M).is_equal_approx(far))
