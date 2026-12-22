extends SceneTree
# The Pit's throwing machines in the real game and the real park, headless.
# (a) the stage hosts the line, and all of it stands on the floor;
# (b) a ball that rolls into the head of the floor cable and only holds forward is handed to the first
#     machine and runs the whole line, which pours the bin and brings the deck up;
# (c) over a spread of entries every ball that is thrown keeps moving: SPREAD rows say where each went.
# Evidence limit: no picture, no sound, no feel; the calm switch keeps packs and hits out.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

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
	_forward(CABLE_HEAD, CABLE_FOOT)
	var way := Vector3(CABLE_FOOT.x - CABLE_HEAD.x, 0.0, CABLE_FOOT.z - CABLE_HEAD.z).normalized()
	var start: Vector3 = CABLE_HEAD - way * 9.0
	start.y = _game.ctx.terrain.height(start.x, start.z) + 1.2
	_game.player.reset_to(start, way * 12.0)
	_hits.clear()
	var trail := ""
	for i in 24 * 90:
		await physics_frame
		if i % 45 == 0 and i < 14 * 90:
			trail += " %s/%.0f" % [str(_game.player.ball_position().round()), _game.player.state.velocity.length()]
		if _hits.size() >= 4 and line.deck.is_up():
			break
	print("CABLE%s" % trail)
	_print_hits("CABLE")
	var ids := _hits.map(func(h): return h["id"])
	_t.check("the cable hands the ball to the first machine", not ids.is_empty() and ids[0] == "belt", str(ids))
	_t.check("holding forward runs the whole line", ids.slice(0, 4) == ["belt", "buffer", "stamp", "tipple"], str(ids))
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
	for i in 8 * 90:
		await physics_frame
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
	print("%s ends %s slowest %.0f stuck %s" % [label, str(_game.player.ball_position().round()), slowest, str(stuck.round()) if stuck.is_finite() else "no"])


func _print_hits(label: String) -> void:
	var out := label
	for h in _hits:
		out += " %s@%s>%.0f" % [h["id"], str((h["at"] as Vector3).round()), h["velocity"].length()]
	print(out)
