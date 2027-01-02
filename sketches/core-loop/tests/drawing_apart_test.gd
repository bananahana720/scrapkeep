extends SceneTree
@warning_ignore_start("return_value_discarded")

# With --render-thread separate the game goes on while the picture is drawn. Two things lean on when a draw begins and
# ends: the music's second thread, which may play on only while the game's own thread stands still, and the cover over a
# new park, which waits after a slow draw. Two more get an answer from the drawing later than they ask: the coat of a
# machine before the lens, and the lake. A child engine runs with the drawing apart and looks at all four.

const Audio := preload("res://src/presentation/audio.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const StillLake := preload("res://src/presentation/still_lake.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const SLOW_MS := 120

var _t := T.new("drawing_apart_test")


# Counts the draws that were seen as slow.
class Cover extends LaunchTake:
	var seen: Array[int] = []

	func observe_draw(_count: int, elapsed_us: int) -> void:
		seen.append(elapsed_us)

	func watch() -> void:
		_watch_draws()

	func look_away() -> void:
		_stop_monitoring()

	func slow() -> int:
		return seen.filter(func(us: int) -> bool: return us >= SLOW_MS * 900).size()



# The game's own work in a picture that is drawn fast.
class Busy extends Node:
	var wait_ms := 0

	func _process(_delta: float) -> void:
		ChildRuns.elapse_wall(wait_ms)


# A lake that is told what stands in it, as an engine without a screen keeps no list of that.
class Lake extends StillLake:
	var heard := 0

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass

	# A lake that never builds its mirror keeps these four outside the tree.
	func let_go() -> void:
		for twins: Node in [_roof_twins, _ball, _standing, _still]:
			twins.free()

	func _wading_room() -> AABB:
		return AABB(Vector3.ZERO, Vector3.ONE)

	func show_standing() -> void:
		_show_standing(10.0)

	func _ask_for(_ids: PackedInt64Array) -> void:
		heard += 1


# Stands in for the music, and looks each time the game's own code runs.
class Player extends Audio:
	var opened := 0
	var open_in_play := 0

	func _process(_delta: float) -> void:
		look()
		_open_window_last()

	func begin_loop() -> void:
		live_output = true
		sound_ready = false
		_start_keepalive()

	func end_loop() -> void:
		_stop_keepalive()

	func _will_draw() -> bool:
		return true

	func look() -> void:
		open_in_play += int(_draw_window_open)

	func begin_render_draw_window() -> void:
		_draw_window_open = true
		opened += 1


# An engine without a screen draws only when it is told to. It is told where the engine draws by itself: last of all.
class Drawer extends Node:
	func _process(_delta: float) -> void:
		create_tween().tween_callback(RenderingServer.force_draw.call_deferred.bind(false))


func _initialize() -> void:
	if "--child" in OS.get_cmdline_user_args():
		_child.call_deferred()
		return
	var out := []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--render-thread", "separate",
		"--script", "res://tests/drawing_apart_test.gd", "--", "--child"]
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	var said := "\n".join(out)
	_t.check("The child runs with the drawing on a thread of its own", code == 0 and said.contains("APART true"), said.right(1500))
	_t.check("The music's second thread gets its turn", said.contains("TURNS true"), said.right(600))
	_t.check("It never has its turn while the game runs", said.contains("IN_PLAY 0\n"), said.right(600))
	_t.check("The cover sees the one slow draw, and no other", said.contains("SLOW 1\n"), said.right(600))
	_t.check("It does not take a busy game for a slow draw", said.contains("BUSY 0\n"), said.right(600))
	_t.check("A coat is not called ready before the drawing has answered", said.contains("COAT_EARLY false"), said.right(600))
	_t.check("Asked for once, it is ready when the answer comes", said.contains("COAT_LATER true"), said.right(600))
	_t.check("The lake hears what stands in it, and asks again", said.contains("LAKE 2\n"), said.right(600))
	quit(_t.verdict())


func _child() -> void:
	print("APART ", not RenderingServer.is_on_render_thread())
	await _coat()
	await _lake()
	var busy := Busy.new()
	root.add_child(busy)
	var cover := Cover.new()
	root.add_child(cover)
	cover.watch()
	var drawer := Drawer.new()
	root.add_child(drawer)
	for i in 3:
		await process_frame
	busy.wait_ms = SLOW_MS
	for i in 3:
		await process_frame
	busy.wait_ms = 0
	for i in 3:
		await process_frame
	print("BUSY ", cover.slow())
	RenderingServer.frame_pre_draw.connect(
		func() -> void: RenderingServer.call_on_render_thread(ChildRuns.elapse_wall.bind(SLOW_MS)), CONNECT_ONE_SHOT)
	for i in 5:
		await process_frame
	print("SLOW ", cover.slow())
	cover.look_away()
	drawer.queue_free()
	var player := Player.new()
	root.add_child(player)
	player.begin_loop()
	RenderingServer.frame_pre_draw.connect(player.look)
	RenderingServer.frame_post_draw.connect(player.look)
	root.add_child(Drawer.new())
	for i in 20:
		await process_frame
		player.look()
	print("TURNS ", player.opened > 5)
	print("IN_PLAY ", player.open_in_play)
	player.end_loop()
	quit(0)


func _coat() -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(Vector3.ZERO)
	mesh.surface_add_vertex(Vector3.UP)
	mesh.surface_end()
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = StandardMaterial3D.new()
	root.add_child(part)
	HordeCover.ready_coats(part)
	print("COAT_EARLY ", HordeCover.is_ready(part))
	for i in 3:
		await process_frame
	print("COAT_LATER ", HordeCover.is_ready(part))
	part.free()


func _lake() -> void:
	var lake := Lake.new()
	root.add_child(lake)
	for i in 2:
		lake.show_standing()
		for frame in 4:
			await process_frame
	print("LAKE ", lake.heard)
	lake.let_go()
	lake.free()
