# smoke: fixed-fps=60
extends SceneTree
# guards: src/ui/edge_markers.gd _hang_under_ball

# In the first park the player turns until the goal is behind them and on past it. Its lantern is at the lower edge of
# the picture then, and never on the ball.

const Game := preload("res://src/game.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const SWEEP := 0.7
const FRAMES := 240
# A turn of the camera reaches the marks one frame later.
const LATE_PX := 4.0

var _t := T.new("ui_lantern_off_ball_test")
var _game: Game


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.size = Vector2i(1600, 900)
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 120:
		await process_frame
	var found := await _behind()
	var below := 0
	var over := 0
	for i in FRAMES:
		_game.camera.yaw = found + SWEEP * sin(TAU * i / FRAMES)
		await process_frame
		var box := _lantern()
		if not box.has_area():
			continue
		var cam: Camera3D = _game.camera.cam
		var ball: Vector3 = _game.player.shown_position()
		var middle := cam.unproject_position(ball)
		var rim := middle.distance_to(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS))
		below += int(absf(box.get_center().x - middle.x) < rim)
		over += int(middle.clamp(box.position, box.end).distance_to(middle) < rim - LATE_PX)
	@warning_ignore("return_value_discarded")
	_t.check("the goal's lantern passes below the ball", below > 20, "%d of %d frames" % [below, FRAMES])
	@warning_ignore("return_value_discarded")
	_t.eq("and is never on it", over, 0)
	quit(_t.verdict())


# The way to look that puts the lantern lowest.
func _behind() -> float:
	var best := 0.0
	var least := INF
	for i in 16:
		_game.camera.yaw = TAU * i / 16.0
		for frame in 18:
			await process_frame
		var box := _lantern()
		var aside := absf(box.get_center().x - root.size.x * 0.5) if box.has_area() and box.end.y > root.size.y * 0.7 else INF
		if aside < least:
			least = aside
			best = _game.camera.yaw
	return best


func _lantern() -> Rect2:
	for mark: Dictionary in _game.hud.edge_markers.shown():
		if mark.has("at") and not mark.has("head"):
			var hung: Vector2 = EdgeMarkers.HUNG_SIZE * float(mark.scale)
			var tip: Vector2 = mark.at
			var way: Vector2 = mark.dir
			return Rect2(tip - way * EdgeMarkers.LAMP_POINT * float(mark.scale) - hung * 0.5, hung)
	return Rect2()
