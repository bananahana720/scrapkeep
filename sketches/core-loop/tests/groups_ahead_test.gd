extends SceneTree

# Machines that come where the ball is going. A park's own director places groups for a ball that crosses open ground:
# rolling fast it gets them ahead, slow it still gets some from every side. A group that found no room tries again soon.
# `--plant-old-share` rolls slower than ROLLING_MS, so the ring of a slow ball shows; `--plant-late` waits as long as after a landing.
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

const TRIES := 200
const FULL := 1000

var t := T.new("groups_ahead_test")


func _initialize() -> void:
	var fast := Director.ROLLING_MS - 1.0 if T.plant_active("--plant-old-share") else Director.ROLLING_MS
	for map_id: String in ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]:
		var rolling := _ahead(map_id, fast)
		var slow := _ahead(map_id, 5.0)
		t.check("%s: a rolling ball gets its groups ahead" % map_id, rolling >= 0.9, "%.2f" % rolling)
		t.check("%s: a slow ball gets some from other sides" % map_id, slow <= 0.88, "%.2f" % slow)
	var late := T.plant_active("--plant-late")
	for hz: int in [60, 90, 120]:
		var wait := _wait(hz, late)
		t.check("%d Hz: a group that found no room comes soon after there is room" % hz, wait <= Director.RETRY_S + 0.1,
				"%.2f s" % wait)
	quit(t.verdict())


func _director(map_id: String, start: int) -> Director:
	var row: Dictionary = ParkDefs.DEFS.filter(func(one: Dictionary) -> bool: return String(one.get("map", "")) == map_id)[0]
	var d := Director.new(start)
	d.author(row, ParkDefs)
	d.use_row(row)
	d.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	d.breathers = []
	return d


# The share of places in front of the ball, over directions all round.
func _ahead(map_id: String, speed: float) -> float:
	var d := _director(map_id, 7)
	var ahead := 0
	var found := 0
	for i in TRIES:
		var way := Vector2.DOWN.rotated(TAU * i / TRIES)
		var at := d.spawn_spot(Vector2.ZERO, way * speed, way)
		if at == Vector2.INF:
			continue
		found += 1
		ahead += int(at.dot(way) > 0.0)
	return float(ahead) / maxi(found, 1)


# Seconds from the moment the full park has room until a group is on its way.
func _wait(hz: int, late: bool) -> float:
	var d := _director("park_dam", 11)
	var ball := Vector2(128.0, -250.0)
	var velocity := Vector2(0.0, 18.0)
	for i in 6 * hz:
		d.advance(1.0 / hz, FULL, ball, velocity)
	if late:
		d = _director("park_dam", 11)
	for i in 20 * hz:
		if not d.arrivals.is_empty():
			return float(i) / hz
		d.advance(1.0 / hz, 0, ball, velocity)
	return INF
