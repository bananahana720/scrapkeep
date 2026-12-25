extends SceneTree

# Whether a place in the world lies in the Flume's trough and how far from its edge (trough.gd room_inside), every few
# metres from the mouth to the end, over the breaking bridge too: in the middle, just inside and just outside both walls,
# high over the floor, on the canyon floor below, in front of the mouth and past the end.

const Trough := preload("res://src/world/trough.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

const EVERY_M := 2.0
const OFF_WALL_M := 2.0
const NEAR_M := 0.5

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
	quit(t.verdict())
