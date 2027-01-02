extends SceneTree

# With --render-thread separate the game goes on while the picture is drawn. Two things lean on when a draw begins and
# ends: the music's second thread, which may play on only while the game's own thread stands still, and the cover over a
# new park, which waits after a slow draw. A child engine runs with the drawing apart and looks at both.

const Audio := preload("res://src/presentation/audio.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const SLOW_MS := 120

var _t := T.new("drawing_apart_test")


# Counts the draws that were seen as slow.
class Cover extends LaunchTake:
	var seen: Array[int] = []

	func observe_draw(_count: int, elapsed_us: int) -> void:
		seen.append(elapsed_us)

	# One slow draw and the start of the next, in the order that an engine with a screen has: it waits for the last
	# picture, begins the next one, and only then tells that the last one was drawn.
	func draw_slowly() -> void:
		RenderingServer.frame_pre_draw.connect(_before_draw)
		_before_draw()
		RenderingServer.call_on_render_thread(ChildRuns.elapse_wall.bind(SLOW_MS))
		_ask_last_draw()
		RenderingServer.force_sync()
		_before_draw()
		_after_draw()
		_ask_last_draw()
		RenderingServer.force_sync()
		RenderingServer.frame_pre_draw.disconnect(_before_draw)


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
	quit(_t.verdict())


func _child() -> void:
	print("APART ", not RenderingServer.is_on_render_thread())
	var cover := Cover.new()
	root.add_child(cover)
	cover.set_process(true)
	cover.draw_slowly()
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
	print("SLOW ", cover.seen.filter(func(us: int) -> bool: return us >= SLOW_MS * 900).size())
	player.end_loop()
	quit(0)
