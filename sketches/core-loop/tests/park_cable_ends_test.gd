extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")

const MIN_OVER_M := 2.35
# quirk: Godot stores Vector3 in float32, so an end set at exactly the minimum can read back a hair under it.
const EPS_M := 0.001
const MAPS := ["park_crown", "park_dam", "park_flume", "park_islands", "park_pit", "park_sinkhole"]

const BEND_AT := Vector2(-172.8, -446.2)
const BEND_RADIUS_M := 8.0
const BEND_RISE_MAX_M := 8.0
const POST_STRIKES := [
	["main_tube_upper_post_11i", Vector2(-40.8, -114.4)],
	["lava_channel_post_13i", Vector2(-318.7, -588.4)],
]

var t := T.new("park_cable_ends_test")


func _initialize() -> void:
	_run.call_deferred()


static func end_clear(end: Vector3, ground: Callable) -> bool:
	return end.y - float(ground.call(end.x, end.z)) >= MIN_OVER_M - EPS_M


static func disc_rise(ground: Callable, c: Vector2, r: float) -> float:
	var lo := INF
	var hi := -INF
	var dx := -r
	while dx <= r:
		var dz := -r
		while dz <= r:
			if dx * dx + dz * dz <= r * r:
				var y := float(ground.call(c.x + dx, c.y + dz))
				lo = minf(lo, y)
				hi = maxf(hi, y)
			dz += 1.0
		dx += 1.0
	return hi - lo


func _run() -> void:
	var rows := 0
	for id in MAPS:
		var ground: Callable = ParkGround.ground(id)
		if not t.check("%s has a baked ground" % id, ground.is_valid()):
			continue
		var pm = ParkMap.new("res://src/world/park/%s.json" % id)
		for spec in pm.contraptions.filter(func(s): return s["kind"] == "cable"):
			var end: Vector3 = spec["to"]
			rows += 1
			t.check("%s %s to end is %.2f m over its ground, want %.2f" % [id, spec["id"], end.y - float(ground.call(end.x, end.z)), MIN_OVER_M], end_clear(end, ground))
	t.check("the walk found cable rows (%d)" % rows, rows >= 30)
	var sink: Callable = ParkGround.ground("park_sinkhole")
	var rise := disc_rise(sink, BEND_AT, BEND_RADIUS_M)
	t.check("park_sinkhole bend runout: ground rises %.1f m over a %.0f m disc at %s, want at most %.1f" % [rise, BEND_RADIUS_M, BEND_AT, BEND_RISE_MAX_M], rise <= BEND_RISE_MAX_M)
	for ps in POST_STRIKES:
		var pr := disc_rise(sink, ps[1], BEND_RADIUS_M)
		t.check("park_sinkhole %s strike: ground rises %.1f m over a %.0f m disc at %s, want at most %.1f" % [ps[0], pr, BEND_RADIUS_M, ps[1], BEND_RISE_MAX_M], pr <= BEND_RISE_MAX_M)
	var flat := func(_x: float, _z: float) -> float: return -40.0
	t.check("control: an end 1.0 m over the ground fails", not end_clear(Vector3(150.0, -39.0, -178.0), flat))
	t.check("control: an end exactly 2.35 m over the ground passes", end_clear(Vector3(150.0, -37.65, -178.0), flat))
	var wall := func(x: float, _z: float) -> float: return -80.0 if x < -170.0 else -60.0
	t.check("control: a 20 m wall in the bend disc fails", disc_rise(wall, Vector2(-172.8, -446.2), BEND_RADIUS_M) > BEND_RISE_MAX_M)
	t.check("control: flat ground in the bend disc passes", disc_rise(flat, Vector2(-172.8, -446.2), BEND_RADIUS_M) <= BEND_RISE_MAX_M)
	for ps in POST_STRIKES:
		var cx: float = ps[1].x
		var post_wall := func(x: float, _z: float) -> float: return -80.0 if x < cx else -60.0
		t.check("control: a 20 m wall through the %s disc fails" % ps[0], disc_rise(post_wall, ps[1], BEND_RADIUS_M) > BEND_RISE_MAX_M)
		t.check("control: flat ground in the %s disc passes" % ps[0], disc_rise(flat, ps[1], BEND_RADIUS_M) <= BEND_RISE_MAX_M)
	quit(t.verdict())
