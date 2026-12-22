extends SceneTree
# The Pit's throwing machines in the real game and the real park, headless.
# (a) the stage hosts the line, and all of it stands on the floor;
# (b) a ball that rides the skip cable, lets go into the floor cable and only holds forward is handed to the
#     first machine, which starts the line: the rest of it is for the one who steers and times;
# (c) a line that reaches the last machine pours the bin and brings the deck up;
# (d) over a spread of entries every ball that is thrown keeps moving: SPREAD rows say where each went.
# `-- --trail` adds where the ball was, five times a second.
# Evidence limit: no picture, no sound, no feel; the calm switch keeps packs and hits out.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SKIP_HEAD := Vector3(143.8, -32.8, -175.0)
const SKIP_FOOT := Vector3(188.0, -48.0, -78.0)
const CABLE_HEAD := Vector3(192.5, -51.2, -63.2)
const CABLE_FOOT := Vector3(115.0, -98.9, 92.0)
const SPREAD_DEG := [-12.0, -6.0, 0.0, 6.0, 12.0]
const SPREAD_MPS := [14.0, 26.0, 35.0]
const STUCK_MPS := 4.0

var _t := T.new("throw_line_game_test")
var _game
var _hits: Array[Dictionary] = []
var _seen := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 6:
		await physics_frame
	if not _t.check("the Pit hosts one line", _game.world.throw_lines.size() == 1, str(_game.world.throw_lines.size())):
		quit(1)
		return
	var line = _game.world.throw_lines[0]
	line.thrown.connect(func(hit: Dictionary): _hits.append(hit))
	for m in line.machines.machines:
		_t.check("%s stands on the floor" % m["row"]["id"], absf(m["base"] + 100.0) < 0.6, "base %.2f" % m["base"])
	await _cable(line)
	await _finish(line)
	for hold in [false, true]:
		for speed in SPREAD_MPS:
			for deg in SPREAD_DEG:
				await _entry(line, speed, deg, hold)
	print("%s: %d checks, %d failures" % ["PASS" if _t.failures == 0 else "FAIL", _t.checks, _t.failures])
	quit(1 if _t.failures > 0 else 0)


func _forward(from: Vector3, to: Vector3) -> void:
	_game.camera.yaw = atan2(from.x - to.x, from.z - to.z)
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}


func _cable(line) -> void:
	_forward(SKIP_HEAD, SKIP_FOOT)
	var way := (SKIP_FOOT - SKIP_HEAD).normalized()
	_game.player.reset_to(SKIP_HEAD - way * 3.0, way * 14.0)
	_hits.clear()
	var trail := ""
	for i in 24 * 90:
		await physics_frame
		var at: Vector3 = _game.player.ball_position()
		if at.distance_to(SKIP_FOOT) < 12.0:
			_forward(CABLE_HEAD, CABLE_FOOT)
		if i % 45 == 0:
			trail += " %s/%.0f" % [str(at.round()), _game.player.state.velocity.length()]
		if _hits.size() >= 4:
			break
	print("CABLE%s" % trail)
	_print_hits("CABLE")
	var ids := _hits.map(func(h): return h["id"])
	_t.check("the cable hands the ball to the first machine", not ids.is_empty() and ids[0] == "belt", str(ids))
	_t.check("holding forward gets two hits at least", ids.slice(0, 2) == ["belt", "buffer"], str(ids))


# The last leg alone: three hits told to the rules, then a real ball thrown at the last machine as a good third hit
# throws it.
func _finish(line) -> void:
	line.machines.reset()
	_game.player.source.hold = {}
	var to: Vector3 = line.machines.strike_point(3)
	var from: Vector3 = line.machines.strike_point(2)
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	for k in 3:
		var face := deg_to_rad(float(line.machines.machines[k]["row"]["face_deg"]))
		line.machines.step(1.0 / 90.0, line.machines.strike_point(k), Vector3(sin(face), 0.0, cos(face)) * -20.0)
	_t.check("three hits stand in the line", line.machines.chain == 3, str(line.machines.chain))
	_hits.clear()
	_game.player.reset_to(from + way * 3.0 + Vector3.UP * 0.1, way * 34.0)
	for i in 5 * 90:
		await physics_frame
		if line.deck.is_up():
			break
	_print_hits("FINISH")
	_t.check("the bin poured and the deck is up", line.poured == 1 and line.deck.is_up(), "poured %d" % line.poured)


func _entry(line, speed: float, deg: float, hold: bool) -> void:
	line.machines.reset()
	var heading := deg_to_rad(-26.5 + deg)
	var at := Vector3(111.0, 0.0, 100.0)
	at.y = _game.ctx.terrain.height(at.x, at.z) + 1.05
	_forward(CABLE_HEAD, CABLE_FOOT)
	if not hold:
		_game.player.source.hold = {}
	_game.player.reset_to(at, Vector3(sin(heading), 0.0, cos(heading)) * speed)
	_hits.clear()
	var slowest := INF
	var stuck := Vector3.INF
	var after := 0
	var trail := ""
	var was: Vector3 = _game.player.state.velocity
	for i in 8 * 90:
		var known := _hits.size()
		await physics_frame
		var now: Vector3 = _game.player.state.velocity
		if now.distance_to(was) > 5.0 and _hits.size() == known:
			trail += " HIT(%s %.0f>%.0f)" % [_beside(), was.length(), now.length()]
		was = now
		if i % 18 == 0 and i < 5 * 90:
			var p: Vector3 = _game.player.ball_position()
			trail += " %.1f:%.0f,%.0f,%.0f/%.0f" % [i / 90.0, p.x, p.y + 100.0, p.z, _game.player.state.velocity.length()]
		if _hits.is_empty():
			continue
		var v: float = _game.player.state.velocity.length()
		slowest = minf(slowest, v)
		if v < STUCK_MPS and stuck == Vector3.INF:
			stuck = _game.player.ball_position()
		after += 1
		if after > 6 * 90:
			break
	var label := "SPREAD hold%d v%.0f a%+.0f" % [int(hold), speed, deg]
	_print_hits(label)
	if "--trail" in OS.get_cmdline_user_args():
		print("%s TRAIL%s" % [label, trail])
	print("%s ends %s slowest %.0f stuck %s" % [label, str(_game.player.ball_position().round()), slowest, str(stuck.round()) if stuck.is_finite() else "no"])


# What the ball touches that is no machine's doing: the names a trail needs.
func _beside() -> String:
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = SphereShape3D.new()
	ask.shape.radius = 1.4
	ask.transform.origin = _game.player.ball_position()
	ask.exclude = [_game.player.active_body().get_rid()]
	var out := PackedStringArray()
	for found in root.world_3d.direct_space_state.intersect_shape(ask, 4):
		out.append(String(found["collider"].get_path()).right(48))
	return ",".join(out)


func _print_hits(label: String) -> void:
	var out := label
	for h in _hits:
		out += " %s@%s>%.0f" % [h["id"], str((h["at"] as Vector3).round()), h["velocity"].length()]
	print(out)
