# smoke: timeout=240s
extends SceneTree

# Rule: while the next park is entered a piece a picture behind the spray of a crest, a game that is closed after any of
# the pieces keeps everything: the park just left with all it paid, up to the crest, or the entrance of the next one. And no page opens
# until the next park has been drawn: a title that is asked for from there would leave half a crossing behind.
# The driver is a stand-in, so that this works without a picture.
# Seen red by hand: without _entering in flow.gd the first loses the park, without keep_soon in
# _crosses_under_spray the last seconds before the crest, without enters_covered in pause_menu.gd a page opens.

const T := preload("res://tests/support/t.gd")
const Continued := preload("res://tests/support/continued_run.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const Flow := preload("res://src/core/flow.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const RunProgress := preload("res://src/core/run_progress.gd")
const RunState := preload("res://src/core/run_state.gd")
const SCRAP := 77
const RIDE_MOST_S := 14.0
const PICTURES_MOST := 4000

var _t := T.new("crossing_save_test")


class Driver extends Node:
	const PICTURES := 5
	var _left := 0

	func mark(_rooms := false) -> void:
		_left = PICTURES

	func settled() -> bool:
		_left -= 1
		return _left <= 0

	func finish() -> void:
		queue_free()

	func holds_workers() -> bool:
		return false


class Crossing extends "res://src/game.gd":
	func cross_under_spray(enter: Callable) -> bool:
		var course: Flow = flow
		course.hold_spray(true)
		no_progress.start()
		first_draws = Driver.new()
		add_child(first_draws)
		_go_on_covered(enter)
		var _hooked := get_tree().process_frame.connect(_step_crossing)
		return true


func _initialize() -> void:
	_run.call_deferred()


# What a Continue would find: the stage, and the scrap in it.
func _kept(flow: Flow, path: String) -> Array[int]:
	var doc := flow.saved_run()
	if doc.is_empty():
		return [0, 0]
	var stage := int(str(doc["stage"]))
	var held := RunProgress.new(path).read(str(doc["run_id"]), stage)
	if held.is_empty():
		return [stage, int(str(doc["scrap"]))]
	var now: Dictionary = held["now"]
	var run: Dictionary = now["run"]
	return [stage, int(str(run["scrap"]))]


func _run() -> void:
	var played := Continued.new(self, "crossing_save_test")
	played.game_script = Crossing
	await played.start()
	var game: Crossing = played.game
	var flow: Flow = game.flow
	var run: RunState = game.run
	var ball: Node3D = game.player
	run.scrap += SCRAP
	var warm := game.get_node_or_null("BakeWarm")
	if warm == null:
		warm = Node.new()
		warm.name = "BakeWarm"
		game.add_child(warm)
	warm.process_mode = Node.PROCESS_MODE_ALWAYS
	var hz := Engine.physics_ticks_per_second
	var terrain: Object = game.ctx.terrain
	var at: Vector3 = terrain.call("drop_point", -16, 581.0, 1.0)
	flow.unseal()
	for _i in floori(DamRide.STILL * hz) - 2:
		ball.call("reset_to", at)
		await physics_frame
	ball.call("reset_to", at, Vector3.BACK * 20.0)
	var gates: Node = game.build.gates
	gates.call("close")
	var events: Object = game.events
	var _told := events.emit_signal("reward_chosen", "")
	for _i in floori(RIDE_MOST_S * hz):
		if InPieces.is_open():
			break
		run.scrap += 1
		await physics_frame
	var earned: int = run.scrap
	var _ok := _t.check("(premise) the crest is crossed a piece a picture", InPieces.is_open())

	var lost: Array[String] = []
	var stages := {}
	var opened: Array[String] = []
	var menu := game.get_node("PauseMenu")
	_ok = _t.eq("(premise) what warms up machines ahead rests meanwhile", warm.process_mode, Node.PROCESS_MODE_DISABLED)
	var drawn_first := 0
	var pictures := 0
	while game.enters_covered() and pictures < PICTURES_MOST:
		if InPieces.is_open():
			flow.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			var kept := _kept(flow, played.path)
			stages[kept[0]] = true
			if kept[1] < earned:
				lost.append("after %d: park %d with %d" % [InPieces.done, kept[0], kept[1]])
		else:
			drawn_first += 1
		menu.call("open")
		if bool(menu.call("is_open")):
			opened.append("after %d" % InPieces.done)
			menu.call("close")
		pictures += 1
		await process_frame
	_ok = _t.check("closed after any piece, Continue loses nothing", lost.is_empty(), str(lost.slice(0, 3)))
	_ok = _t.check("(premise) both parks were found on the disk", stages.has(1) and stages.has(2), str(stages.keys()))
	_ok = _t.check("(premise) the park was drawn for the first time after the last piece", drawn_first > 0, str(drawn_first))
	_ok = _t.check("no page opens until it has been", opened.is_empty(), str(opened.slice(0, 3)))
	menu.call("open")
	_ok = _t.check("after that one does", bool(menu.call("is_open")))
	menu.call("close")
	_ok = _t.eq("machines are warmed up ahead again", warm.process_mode, Node.PROCESS_MODE_ALWAYS)
	_ok = _t.eq("the run is in the second park", run.stage, 2)
	game.free()
	quit(_t.verdict())
