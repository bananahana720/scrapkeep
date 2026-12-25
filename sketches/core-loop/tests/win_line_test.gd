# smoke: fixed-fps=60 timeout=1400s
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rows := preload("res://src/presentation/flourish_rows.gd")
const T := preload("res://tests/support/t.gd")

# The last line of a won run, for three players: one rolls away from the speaker, one stands still before it, one hammers
# on every key. Each sees the line for its whole four seconds, keeps the ball, and comes to supper. `-- --rate=90` runs
# one clock rate alone.
#
# Evidence limit: headless. That the words read well over the ground is for a still.

const ROW := "mind_hired"
const STANDS := 4.0
const LATEST := 4.0
# Two frames.
const SLACK := 0.034
const HAMMERED := [KEY_SPACE, KEY_W, KEY_E, KEY_Q, KEY_F, KEY_ENTER, KEY_C, KEY_A]
const TAP_FRAMES := 5
const WAIT_CAP_S := 30.0

var t := T.new("win_line_test")
var game
var mod
var _tapped := -1
var _taps := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var usual := Engine.physics_ticks_per_second
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for who: String in ["away", "still", "hammer"]:
			await _win(who, hz)
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


func _rates() -> Array:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--rate="):
			return [int(word.get_slice("=", 1))]
	return [60, 90, 120]


func _win(who: String, hz: int) -> void:
	var name := "%s at %d Hz" % [who, hz]
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.bot_driven = false
	var hands := Intent.Scripted.new()
	game.player.source = hands
	Harness.boot(game)
	Harness.enter_world(game, 3)
	game.run.set_max_hp(100000.0)
	mod = Harness.module(game, 3)
	await WonRun.frames(game, hz)
	mod.jump_to_phase(4)
	await WonRun.frames(game, hz)
	await Harness.fight(game, mod, 4000)
	await WonRun.frames(game, 2)
	t.check("%s: the win is on" % name, game.flow.state_name() == "victory" and mod.rest.on())
	_set_out(who)
	var seen := await _watch(who)
	print("%s: allowed %.2f, said %.2f, stood %.2f s, over %.2f, slowest %.1f m/s, near %.1f m" % [name, seen.allowed, seen.said, seen.stood, seen.over, seen.slowest, seen.near])
	t.check("%s: the line stands its whole four seconds" % name, seen.stood >= STANDS - SLACK, "%.2f s" % seen.stood)
	t.check("%s: in one piece, in the middle and low" % name, seen.spells == 1 and seen.placed, "%d spells, %s" % [seen.spells, seen.at])
	t.check("%s: not before the silence is over" % name, seen.said >= seen.allowed, "%.2f, %.2f" % [seen.said, seen.allowed])
	t.check("%s: it is said at the latest four seconds after the silence" % name, seen.said - seen.allowed <= LATEST + 0.1, "%.2f s" % (seen.said - seen.allowed))
	if who == "still":
		t.check("%s: it is said when the speaker is near and in the picture" % name, seen.said - seen.allowed <= 0.1, "%.2f s" % (seen.said - seen.allowed))
	if who == "away":
		t.check("%s: without a view it waits its four seconds" % name, seen.said - seen.allowed >= LATEST - 0.1, "%.2f s" % (seen.said - seen.allowed))
		t.check("%s: the ball is never slowed on the open floor" % name, seen.slowest > 5.0, "%.1f m/s" % seen.slowest)
	t.check("%s: the lamp burns brighter with it" % name, seen.lamp_said > seen.lamp_before + 0.5, "%.2f, %.2f" % [seen.lamp_before, seen.lamp_said])
	t.check("%s: nothing else is on the screen" % name, seen.others.is_empty(), str(seen.others))
	t.check("%s: the ball is the player's until the line has stood" % name, seen.hands_on)
	await _to_supper(who, name)
	game.free()
	await process_frame


func _set_out(who: String) -> void:
	var hub: Vector3 = mod.pad.global_position
	var at: Vector3 = _speaker().global_position - hub
	at.y = 0.0
	var side := Vector3(at.x, 0.0, at.z).normalized() if at.length() > 1.0 else Vector3.RIGHT
	if who == "away":
		var from := at + side * 6.0
		game.player.reset_to(mod.drop_point(hub.x + from.x, hub.z + from.z, game.tuning.RADIUS), side * 14.0)
		game.camera.snap(side)
		game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	else:
		var from := at - side * 17.0
		game.player.reset_to(mod.drop_point(hub.x + from.x, hub.z + from.z, game.tuning.RADIUS))
		game.camera.snap(side)


func _speaker() -> Node3D:
	return get_first_node_in_group("win_speaker")


# From the blow until the row is over, frame by frame.
func _watch(who: String) -> Dictionary:
	var out := {"allowed": INF, "said": INF, "stood": 0.0, "over": 0.0, "slowest": INF, "near": INF, "spells": 0, "placed": true, "at": "",
		"lamp_before": 0.0, "lamp_said": 0.0, "others": [], "hands_on": true}
	var was := false
	var hub: Vector3 = mod.pad.global_position
	while game.presentation.flourish.has(ROW) and out.over < WAIT_CAP_S:
		if who == "hammer":
			_hammer()
		await process_frame
		var frame: float = game.get_process_delta_time()
		out.over += frame
		if not game.presentation.flourish.has(ROW):
			break
		if out.allowed == INF and mod.rest.silence_over():
			out.allowed = out.over
			out.lamp_before = _speaker().lamp_power()
		var line := _line()
		var up := _seen(line)
		if up:
			if not was:
				out.spells += 1
				out.said = minf(out.said, out.over)
				out.near = game.player.shown_position().distance_to(_speaker().global_position)
			out.stood += frame
			out.lamp_said = maxf(out.lamp_said, _speaker().lamp_power())
			var box := line.get_global_rect()
			var screen := root.get_visible_rect().size
			out.placed = out.placed and absf(box.get_center().x - screen.x * 0.5) < 2.0 and box.position.y > screen.y * 0.7 and box.end.y < screen.y
			out.at = str(box)
			_note_others(out.others)
		was = up
		if not game.flow.hands_on() and not (out.stood >= STANDS - SLACK):
			out.hands_on = false
		var from: Vector3 = game.player.shown_position() - hub
		if out.over > 0.3 and Vector2(from.x, from.z).length() < 30.0:
			out.slowest = minf(out.slowest, game.player.planar_velocity().length())
	_release()
	return out


func _line() -> Control:
	for node in game.presentation.flourish.live_nodes():
		if is_instance_valid(node) and node.name.begins_with("FlourishSpoken"):
			return node
	return null


# What the player sees: drawn, all the way up to its layer, and not faded away.
func _seen(line: Control) -> bool:
	return line != null and line.is_visible_in_tree() and line.get_canvas_layer_node().visible \
		and line.modulate.a > 0.9 and line.text == Rows.lines(ROW)[0] and not game.screens.visible


func _note_others(others: Array) -> void:
	if game.ctx.screen_busy.showing() not in ["", "flourish"] and not game.ctx.screen_busy.showing() in others:
		others.append(game.ctx.screen_busy.showing())
	if not game.hud.ach_toasts().is_empty() and not "toast" in others:
		others.append("toast")
	if game.presentation.ceremony.active() and not "trophy" in others:
		others.append("trophy")
	if game.presentation.flourish.live_nodes().size() > 1 and not "second piece" in others:
		others.append("second piece")


# One key after the other, each down for a moment, as fast as fingers go.
func _hammer() -> void:
	_taps += 1
	if _taps % TAP_FRAMES != 0:
		return
	if _tapped >= 0:
		_press(HAMMERED[_tapped], false)
	_tapped = (_tapped + 1) % HAMMERED.size()
	_press(HAMMERED[_tapped], true)


func _release() -> void:
	if _tapped >= 0:
		_press(HAMMERED[_tapped], false)
	_tapped = -1


func _press(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


# On through the pictures and the ride. Whoever hammers goes on doing so in the pictures and at the table, and leaves neither.
func _to_supper(who: String, name: String) -> void:
	t.check("%s: the pictures come" % name, await WonRun.until(game, func(): return is_instance_valid(game.screens.ending_sequence)), game.flow.state_name())
	if who == "hammer":
		await _hammer_on(3.0)
		t.check("%s: hammering leaves the pictures up" % name, is_instance_valid(game.screens.ending_sequence) and game.screens.ending_sequence.active)
	t.check("%s: the ride ends on the run's numbers" % name, await WonRun.ride_to_summary(game), game.flow.state_name())
	game.step_summary_latch()
	game.flow.go_to_supper()
	await WonRun.frames(game, 5)
	if who == "hammer":
		await _hammer_on(3.0)
	var seq = game.screens.ending_sequence
	t.check("%s: supper is on the table" % name, is_instance_valid(seq) and seq.active and seq.supper.is_visible_in_tree(), game.flow.state_name())


func _hammer_on(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		_hammer()
		await process_frame
		left -= game.get_process_delta_time()
	_release()
	await process_frame
