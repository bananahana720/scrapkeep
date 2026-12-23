# smoke: solo (the ball's place is read tick by tick)
extends SceneTree

# What of the Flume's trough has landed whole, in the running game with the real ball.
# (a) A ball that rolls into a half that has just landed, while the rest of its span still falls,
#     finds it seen and solid, or gone and not solid.
#     At 60, 90 and 120 steps a second; `-- hz=60` takes one of them.
# (b) The hoops of a half of the bridge that went to pieces early go with it and never come back.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SEED := 31
const RATES: Array[int] = [60, 90, 120]
const ROLLS_MPS := 20.0
const FROM_M := 18.0
const AFTER_S := 1.5
const FALL_S := 8.0
# So near its middle line the ball is at the wood of its walls.
const NEAR_M := 10.5
# Out of the way of everything that falls.
const AWAY := Vector3(230.0, 1.05, 480.0)
const AWAY_TICKS := 12

var _game
var _course
var _t := preload("res://tests/support/t.gd").new("trough_landed_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	var rate := Engine.physics_ticks_per_second
	var rates: Array[int] = RATES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			rates = [int(arg.trim_prefix("hz="))]
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		await _build()
		var met := 0
		for i: int in _course.trough.break_span - 1:
			met += int(await _roll_into(i, (i + 1) % 2))
		_t.check("(a) %d Hz: the ball met halves that lay whole" % hz, met >= 2, "%d" % met)
	Engine.physics_ticks_per_second = rate
	await _build()
	for title: String in ["FarHalf", "NearHalf"]:
		await _early(title)
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _build() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, _course != null)
	for i in 4:
		await physics_frame
	_course = _game.world.activities.site("surge_run").course
	while not _course.ready_to_ride():
		await physics_frame


# The ball out of the way, and the lens with it: a half does not stay whole over either.
func _go_away() -> void:
	_game.player.reset_to(AWAY, Vector3.ZERO)
	_game.camera.snap(Vector3.FORWARD)
	for tick in AWAY_TICKS:
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame


# Whether this half lay whole and the ball came to it while its span still fell.
func _roll_into(i: int, half: int) -> bool:
	var node: Node3D = _course.get_node("Span%d/Half%d" % [i + 1, half + 1])
	var wall: CollisionShape3D = _course.get_node("Span%d/Wreck%d" % [i + 1, half + 1]).get_child(0)
	var middle: Node3D = _course.get_node("Span%d/Middle" % (i + 1))
	await _go_away()
	_course.bring_down(i)
	for tick in int(FALL_S * Engine.physics_ticks_per_second):
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame
		if not wall.disabled or not node.visible:
			break
	if wall.disabled:
		return false
	var reach: Vector2 = _course.trough.spans[i]
	var share := (reach.y - reach.x) * 0.2
	var d := reach.x + share if half == 0 else reach.y - share
	var aim := Vector3(node.global_position.x, 0.0, node.global_position.z)
	var way: Vector3 = _course.trough.line.side(d)
	way = Vector3(way.x, 0.0, way.z).normalized()
	var from := aim - way * FROM_M
	_game.player.reset_to(Vector3(from.x, _game.ctx.terrain.height(from.x, from.z) + 1.05, from.z), way * ROLLS_MPS)
	var met := false
	var unseen := 0
	for tick in int(AFTER_S * Engine.physics_ticks_per_second):
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		met = met or middle.visible and absf((ball - aim).dot(way)) < NEAR_M
		unseen += int(node.visible == wall.disabled)
	_t.check("(a) %d Hz, span %d half %d: seen and solid, or gone and not solid" % [Engine.physics_ticks_per_second, i, half], unseen == 0, "%d ticks apart, visible %s, solid %s" % [unseen, node.visible, not wall.disabled])
	return met


func _early(title: String) -> void:
	var bridge: Node3D = _course.get_node("Bridge")
	var node: Node3D = bridge.get_node(title)
	var piece := 1 if title == "FarHalf" else 0
	var span: int = _course.trough.break_span - 1 + piece
	var reach: Vector2 = _course.trough.spans[span]
	var inside: Vector3 = _course.trough.line.at((reach.x + reach.y) * 0.5)
	_course.bring_down(span)
	for tick in Engine.physics_ticks_per_second:
		_game.player.reset_to(inside, Vector3.ZERO)
		await physics_frame
		if not node.visible:
			break
	var hoops := bridge.get_children().filter(func(child: Node) -> bool: return child.get_meta("piece", -1) == piece)
	var hidden := hoops.filter(func(hoop: Node3D) -> bool: return not hoop.visible)
	var back := {}
	for tick in 2 * Engine.physics_ticks_per_second:
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame
		for hoop: Node3D in hidden:
			if hoop.visible:
				back[hoop.get_index()] = true
	_t.check("(b) %s: it went to pieces with hoops still on it" % title, not node.visible and not hidden.is_empty(), "%d of %d" % [hidden.size(), hoops.size()])
	_t.check("(b) %s: they never come back" % title, back.is_empty(), "%d came back" % back.size())
