# smoke: solo fixed-fps=90 timeout=360s
extends SceneTree

# Every way down and up the held park, rolled in the real game at a cruising and a fast start: it arrives, no hollow keeps
# the ball, and a cold ball gets everywhere. The ways are read from the park file. Nobody steers but the camera, and
# forward is held. --full rolls three lanes 4 to 12 m apart, --line=<id>,<id> only these ways, --trace prints where a ball is.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Shares := preload("res://tests/support/shares.gd")
const T := preload("res://tests/support/t.gd")

const MAP := "park_kilns"
const HZ := 90
const SPEEDS := [14.0, 24.0]
const STUCK_S := 4.0
const STUCK_MPS := 1.5
const AHEAD_M := 18.0
# via: places [x, z], or a park row whose own path is followed. steam: this many throws at least. cold: no fire burns.
# back: the way rolled from its end. top_m: how high the ball stands at least when it arrives.
# alone: without the crews and the great ball, which rolls over some of the ring's fires and moves whoever is there off them.
const LINES := {
	"middle": {"via": [[0, -585], [0, -330], [0, -90], [0, 60]], "lane_m": 12.0, "secs": 45.0, "steam": 1},
	"middle_cold": {"via": [[0, -585], [0, -330], [0, -90], [0, 60]], "lane_m": 12.0, "secs": 45.0, "cold": true},
	"salt": {"via": [[0, -585], [0, -470], "salt_gully", "west_pan_5", "west_pan_11", "box_yard", [-62, 26]], "lane_m": 8.0, "secs": 60.0},
	"roof_cold": {"via": [[0, -585], [0, -400], [165, -286], [172, -187], [148, -143], [75, -72], [20, -20]], "lane_m": 6.0, "secs": 60.0, "cold": true},
	"hall_hot": {"via": [[0, -585], [0, -400], [165, -286], [172, -187], [148, -143], [75, -72], [20, -20]], "lane_m": 6.0, "secs": 60.0},
	"hall_up": {"via": [[71.0, -96.4], [99.7, -124.1], [144.4, -167.2]], "lane_m": 5.0, "secs": 20.0, "top_m": 34.0},
	"great_hot": {"via": [[0, 20], [0, 200], [0, 440]], "lane_m": 4.0, "secs": 45.0},
	"great_cold": {"via": [[0, 20], [0, 200], [0, 440]], "lane_m": 0.0, "secs": 60.0, "cold": true},
	"ash": {"via": ["ash_road", [0, 440]], "lane_m": 4.0, "secs": 70.0, "cold": true},
	"ash_hot": {"via": ["ash_road", [0, 440]], "lane_m": 4.0, "secs": 70.0},
	"blue": {"via": ["blue_run", "blue_ledge_1", "blue_ledge_2", "blue_ledge_3", [20, 430]], "lane_m": 6.0, "secs": 45.0, "steam": 3},
	"ring": {"ring_m": 215.0, "lane_m": 4.0, "secs": 120.0, "cold": true},
	"ring_hot": {"ring_m": 215.0, "lane_m": 4.0, "secs": 120.0, "steam": 3, "alone": true},
	"ring_hot_back": {"ring_m": 215.0, "lane_m": 4.0, "secs": 120.0, "steam": 3, "back": true, "alone": true},
}
# One run of all ways takes too long. The names of the files, and the ways each of them rolls.
const SHARES := {
	"kilns_lines_test": ["middle", "middle_cold", "salt", "roof_cold"],
	"kilns_lines_hall_test": ["hall_hot", "hall_up", "great_hot", "great_cold"],
	"kilns_lines_ash_test": ["ash", "ash_hot", "blue"],
	"kilns_lines_ring_test": ["ring"],
	"kilns_lines_ring_hot_test": ["ring_hot", "ring_hot_back"],
}

var _t := T.new(Shares.file_of(self))
var _g
var _full := false
var _trace := false
var _only: PackedStringArray
var _throws := 0


func _initialize() -> void:
	_only = SHARES[Shares.file_of(self)]
	if Shares.file_of(self) == "kilns_lines_test":
		Shares.check_whole(_t, SHARES, LINES.keys())
	for arg in OS.get_cmdline_user_args():
		if arg == "--full":
			_full = true
		elif arg == "--trace":
			_trace = true
		elif arg.begins_with("--line="):
			_only = arg.trim_prefix("--line=").split(",")
	_roll_all.call_deferred()


func _roll_all() -> void:
	seed(1)
	Engine.physics_ticks_per_second = HZ
	StageLocks.active = false
	ParkDefs.reset(ParkDefs.PARKS, true)
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	_g.flow.enter_stage(ParkDefs.ALL.filter(func(row): return row.map == MAP)[0].stage, Vector3.ZERO, false)
	for i in 120:
		await physics_frame
	_g.run.set_max_hp(99999.0)
	_t.check("the park has its fires", is_instance_valid(_g.world.heat_works))
	_g.world.heat_works.thrown.connect(func(_at, _heat, _v): _throws += 1)
	for id: String in LINES:
		if id not in _only:
			continue
		var line: Dictionary = LINES[id]
		for speed: float in SPEEDS:
			for lane: float in ([-1.0, 0.0, 1.0] if _full and line.lane_m > 0.0 else [0.0]):
				var r := await _roll(line, speed, lane * line.lane_m)
				_t.check("%s at %d m/s, lane %+d" % [id, speed, lane * line.lane_m], r.why == "" and r.steam >= line.get("steam", 0),
					"%s %.1f s, slowest %.0f, fastest %.0f m/s, highest %.0f m, %d throws" % [r.why, r.secs, r.slow, r.fast, r.high, r.steam])
	ParkDefs.reset()
	quit(_t.verdict())


func _points(line: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	if line.has("ring_m"):
		for i in 37:
			out.append(Vector2.from_angle(deg_to_rad(-90.0 + i * 10.0)) * line.ring_m)
		return out
	var rows := {}
	for row: Dictionary in _g.ctx.terrain.map().park.park_rows:
		rows[row.id] = row
	for stop in line.via:
		for p in (rows[stop].lay.path if stop is String else [stop]):
			out.append(Vector2(p[0], p[1]))
	return out


func _roll(line: Dictionary, speed: float, lane: float) -> Dictionary:
	var points := _points(line)
	if line.get("back", false):
		points.reverse()
	var way := (points[1] - points[0]).normalized()
	var from := points[0] + Vector2(-way.y, way.x) * lane
	var works = _g.world.heat_works
	works.reset()
	works.process_mode = Node.PROCESS_MODE_DISABLED if line.get("cold", false) else Node.PROCESS_MODE_INHERIT
	if line.get("alone", false):
		for other: String in ["crews", "great_ball"]:
			if is_instance_valid(_g.world.get(other)):
				_g.world.get(other).queue_free()
		await physics_frame
	_throws = 0
	_g.run.heal(_g.run.max_hp)
	_g.player.source.hold = {"move": Vector2(0, 1)}
	_g.player.reset_to(Vector3(from.x, _g.ctx.terrain.height(from.x, from.y) + 1.2, from.y), Vector3(way.x, 0, way.y) * speed)
	var out := {"why": "too late at point 0", "secs": 0.0, "slow": INF, "fast": 0.0, "high": -INF, "steam": 0}
	var next := 1
	var still := 0.0
	while out.secs < line.secs:
		var ball: Vector3 = _g.player.ball_position()
		var at := Vector2(ball.x, ball.z)
		while next < points.size() - 1 and (at - points[next]).dot((points[next + 1] - points[next - 1]).normalized()) > -4.0:
			next += 1
		var a := points[next - 1]
		var on := Geometry2D.get_closest_point_to_segment(at, a, points[next])
		var aim := on.move_toward(points[next], AHEAD_M)
		if aim.distance_to(at) > 1.0:
			_g.camera.snap(Vector3(aim.x - at.x, 0, aim.y - at.y).normalized())
		await physics_frame
		out.secs += 1.0 / HZ
		var flat := Vector2(_g.player.state.velocity.x, _g.player.state.velocity.z).length()
		out.slow = minf(out.slow, flat)
		out.fast = maxf(out.fast, flat)
		out.high = maxf(out.high, ball.y)
		out.steam = _throws
		if _trace and int(out.secs * HZ) % HZ == 0:
			print("  %4.0f s (%4.0f, %4.0f) y %3.0f  %2.0f m/s  heat %.2f  point %d" % [out.secs, at.x, at.y, ball.y, flat, works.glow.value, next])
		out.why = "too late at point %d of %d (%d, %d)" % [next, points.size() - 1, at.x, at.y]
		if next == points.size() - 1 and at.distance_to(points[-1]) < 24.0 and ball.y >= line.get("top_m", -INF):
			out.why = ""
			break
		still = still + 1.0 / HZ if flat < STUCK_MPS else 0.0
		if still > STUCK_S:
			out.why = "held at (%d, %d), height %d," % [at.x, at.y, ball.y]
			break
	return out
