# smoke: fixed-fps=15 timeout=600s
extends SceneTree

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Shape := preload("res://src/world/old_hole_shape.gd")
const T := preload("res://tests/support/t.gd")

# The ride in the very old hole, on the real ball and the real ground:
#   the vent throws it clear of the rim and it comes down inside the bowl, at any entry speed;
#   the walls can be driven up from rest, and the player can leave whenever they like;
#   no clock ends it, and a ride nobody touches is carried home by the third throw.

const DIR := "user://old_hole_test/"
const RATES := [60, 90, 120]
const SPEEDS := [12.0, 30.0, 50.0]
const HEADINGS := [0.0, 130.0, 250.0]
# High enough over the rim to see past it to the parks.
const APEX_OVER_RIM := 40.0
# From the win to the ride, at every rate. The win is told in full first, about 15 seconds.
const HOLE_WAIT_S := 20.0
const SKIP_AFTER_S := 2.5

var _game
var _t


func _initialize() -> void:
	_t = T.new("old_hole_test")
	if _t.refused:
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	_clear_dir()
	_run.call_deferred()


func _clear_dir() -> void:
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _seconds(s: float) -> void:
	await _frames(int(s * Engine.physics_ticks_per_second))


# From a fresh game (or synchronous title -> class select reset on reuse) to a live ball over the hole.
func _to_the_hole() -> void:
	_clear_dir()
	if _game == null:
		_game = Game.new()
		_game.test_mode = true
		_game.run_store_path = DIR + "run.json"
		root.add_child(_game)
		await _frames(2)
		_game.flow.press_start()
		_game.flow.choose_class(0)
	else:
		# Zero awaits between these three so Screens._process() never launches serve_owed_supper() over title.
		_game.flow.show_title()
		_game.flow.press_start()
		_game.flow.choose_class(0)
	await _frames(5)
	_game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	await _frames(30)
	_game.events.boss_defeated.emit()
	var hz := Engine.physics_ticks_per_second
	for i in int(HOLE_WAIT_S * hz):
		if _game.flow.state_name() == "lap":
			break
		var seq = _game.screens.ending_sequence
		if is_instance_valid(seq) and i > int(SKIP_AFTER_S * hz):
			seq.skip()
		await physics_frame


func _leave_game() -> void:
	if _game != null:
		_game.free()
		_game = null
	_clear_dir()


func _run() -> void:
	var rate := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _throws(hz)
		await _hands_off(hz, [])
		await _hands_off(hz, [Vector2(8.0, 22.0), Vector3(-6.0, 0.0, 0.0)])
	Engine.physics_ticks_per_second = rate
	# _menu_leaves() runs before _drive_out_and_gate() because BotDriver.wire(false) permanently wires events.
	await _menu_leaves()
	await _drive_out_and_gate()
	_leave_game()
	quit(_t.verdict())


func _throws(hz: int) -> void:
	await _to_the_hole()
	var lap = _game.flow.lap
	if lap == null:
		_t.check("%d Hz: reached the hole" % hz, false, _game.flow.state_name())
		return
	var centre: Vector3 = lap.centre()
	var vent: Vector3 = lap.vent_point()
	var failed: Array[String] = []
	var lowest_apex := INF
	var widest := 0.0
	for speed in SPEEDS:
		for heading in HEADINGS:
			var along := Vector3(sin(deg_to_rad(heading)), 0.0, cos(deg_to_rad(heading)))
			var from: Vector3 = vent - along * 14.0
			from = centre + Shape.floor_point(from.x - centre.x, from.z - centre.z) + Vector3.UP * 1.5
			var ahead := centre + Shape.floor_point(from.x - centre.x + along.x, from.z - centre.z + along.z) + Vector3.UP * 1.5
			# Past the vent's rest between throws.
			await _seconds(1.4)
			_game.player.reset_to(from, (ahead - from).normalized() * speed)
			# A hand is on the controls, so no throw here leans for home.
			lap.touch()
			var shots: int = lap.vent_shots
			var rescued: int = lap.rescues
			var apex := -INF
			var thrown := 0.0
			var down := Vector3.INF
			for i in 16 * hz:
				await physics_frame
				var at: Vector3 = _game.player.ball_position() - centre
				if lap.vent_shots > shots:
					thrown += 1.0 / hz
					apex = maxf(apex, at.y)
					if thrown > 1.5 and _game.player.state.grounded:
						down = at
						break
			var out := Vector2(down.x, down.z).length() if down != Vector3.INF else INF
			lowest_apex = minf(lowest_apex, apex)
			widest = maxf(widest, out)
			if apex < APEX_OVER_RIM or out >= Shape.RIM_R or lap.rescues != rescued:
				failed.append("%d m/s heading %d: apex %.0f, down at r %.0f, rescues %d" % [speed, heading, apex, out, lap.rescues - rescued])
	_t.check("%d Hz: every throw clears the rim and comes down inside the bowl" % hz, failed.is_empty(),
		"lowest apex %.0f m over the rim, widest landing r %.0f of %.0f %s" % [lowest_apex, widest, Shape.RIM_R, failed])


# Nobody at the controls. enter, when given, is a spot and speed the ball is put at after two throws,
# so the leaning throw starts from another side of the vent.
func _hands_off(hz: int, enter: Array) -> void:
	await _to_the_hole()
	var lap = _game.flow.lap
	var centre: Vector3 = lap.centre()
	var thrown := 0
	var placed := enter.is_empty()
	for i in 60 * hz:
		if _game.flow.state_name() != "lap":
			break
		thrown = lap.vent_shots
		if not placed and thrown == 2 and _game.player.state.grounded:
			placed = true
			var at: Vector2 = enter[0]
			_game.player.reset_to(centre + Shape.floor_point(at.x, at.y) + Vector3.UP * 1.4, enter[1])
		await physics_frame
	_t.check("%d Hz: left alone%s, the third throw carries the ball home" % [hz, "" if enter.is_empty() else " from the side"],
		_game.flow.state_name() == "summary" and thrown == 3, "%s after %d throws" % [_game.flow.state_name(), thrown])


# From rest on the floor the walls take the ball to the gate, and the gate is the way out.
func _drive_out_and_gate() -> void:
	await _to_the_hole()
	var lap = _game.flow.lap
	var driver := BotDriver.new(_game, "skipper", 1)
	driver.wire(false)
	# No clock: longer than the old sixty seconds, with a hand kept on so nothing leans for home.
	for i in 65 * Engine.physics_ticks_per_second:
		lap.touch()
		await physics_frame
	_t.eq("65 seconds later the ride is still the player's", _game.flow.state_name(), "lap")
	_game.player.reset_to(lap.home_point() + Vector3.UP, Vector3.ZERO)
	var shots: int = lap.vent_shots
	lap.vent_shots = 0
	await _seconds(1.0)
	_t.check("the gate stays shut before the first throw", not lap.leaving(), "leaving %s" % lap.leaving())
	lap.vent_shots = maxi(shots, 2)
	# At rest past the vent, where the whole wall stands between the ball and the gate.
	_game.player.reset_to(lap.centre() + Shape.floor_point(0.0, 36.0) + Vector3.UP * 1.5, Vector3.ZERO)
	var took := -1.0
	for i in 40 * Engine.physics_ticks_per_second:
		if _game.flow.state_name() != "lap":
			break
		if lap.leaving():
			took = float(i) / Engine.physics_ticks_per_second
			break
		driver.tick(1.0 / Engine.physics_ticks_per_second)
		await physics_frame
	_t.check("driving from the floor reaches the gate and leaves", took >= 0.0 or _game.flow.state_name() == "summary",
		"%.1f s, flow %s, ball %s" % [took, _game.flow.state_name(), _game.player.ball_position()])
	await _seconds(4.0)
	_t.eq("leaving ends the ride on the summary", _game.flow.state_name(), "summary")


func _menu_leaves() -> void:
	await _to_the_hole()
	var lap = _game.flow.lap
	# Outside the bowl altogether: the ride takes the ball back.
	var rescued: int = lap.rescues
	_game.player.reset_to(lap.centre() + Vector3(0.0, 4.0, Shape.RIM_R + 45.0), Vector3.ZERO)
	await _frames(20)
	_t.check("a ball past the rim is put back over the hole", lap.rescues == rescued + 1
		and Vector2(_game.player.ball_position().x, _game.player.ball_position().z).length() < Shape.RIM_R,
		"rescues %d, ball %s" % [lap.rescues - rescued, _game.player.ball_position()])
	var menu = _game.get_node("PauseMenu")
	menu.open()
	await process_frame
	var row: Control = menu.row("head_home")
	_t.check("the pause menu offers the way home during the ride", menu.is_open() and row != null and row.visible,
		"open %s" % menu.is_open())
	menu.press("head_home")
	await _seconds(4.0)
	_t.eq("Head home ends the ride on the summary", _game.flow.state_name(), "summary")
