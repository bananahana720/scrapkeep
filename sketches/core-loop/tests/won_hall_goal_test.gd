# smoke: fixed-fps=60 timeout=300s
# PLANT --plant-no-line -> [hall 1: the goal line asks for one of the arches]
# PLANT --plant-no-lamp -> [hall 1: a lamp points to the place to go], [hall 2: a lamp points to the place to go]
# PLANT --plant-under-speech -> [hall 2: the lamp keeps clear of the speech box]
# PLANT --plant-aside -> [hall 1: the goal line stands in the middle, after a second win too]
# PLANT --plant-early -> [hall 2: the first moments after the win stay quiet]
# PLANT --plant-sent-back -> [hall 2: a ball that has left is not sent back]
extends SceneTree
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# A won boss hall never leaves the player without a goal: while the place to go to is out of the picture a lamp points
# there, and where it is a choice of arches the goal line asks for one. The first moments after the win stay quiet.
# The hall of the last world leads on by itself and is not asked.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Objectives := preload("res://src/core/objectives.gd")
const BossHarness := preload("res://tests/doubles/boss_harness.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 60
# Seconds after the win: what the fight still shows is gone, the quiet is over, the goal has to stand, the watch ends.
const CLEARED_S := 0.2
const QUIET_S := 1.5
const GUIDED_S := 3.5
const WATCH_S := 5.0
# Hall 2 clears the display for its last scene. The lamp stays through it, until the hall lets go.
const SCENE_S := 9.0
# From then on somebody speaks there, and the view turns until the way out lies left of the picture, where the box stands.
const TURNS_S := 7.5
const LEFT_RAD := deg_to_rad(75.0)
const LEFT_S := 1.0
# After a second win a card takes the line's place for a while. The watch ends after the line is back.
const AGAIN_S := 5.5
const MIDDLE_PX := 2.0

var _t := T.new("won_hall_goal_test")
var _game
var _boss
var _goal_line
# How far the goal line stood from the middle at most, in pixels.
var _aside := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = HZ
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.size = Vector2i(1280, 720)
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	BossHarness.start_run(_game)
	await physics_frame
	_goal_line = _game.hud.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node.has_method("saying") and node.has_method("drawn_words"))[0]
	await _hall(1)
	await _middle_again()
	await _hall(2)
	await _leave()
	quit(_t.verdict())


func _win(world: int) -> bool:
	ModuleHarness.enter_world(_game, world)
	await _frames(0.5)
	_boss = ModuleHarness.module(_game, world)
	if world == 1:
		BossHarness.defeat(_game)
	else:
		_boss.jump_to_phase(4)
		await _frames(0.5)
		_boss.seat_bolt()
	for i in 2 * HZ:
		if _game.flow.state_name() == "victory":
			return true
		await physics_frame
	return false


# The ball lies still and the view goes away from the goal all the time.
func _hall(world: int) -> void:
	var tag := "hall %d: " % world
	if not _t.check(tag + "the fight is won", await _win(world), _game.flow.state_name()):
		return
	var middle: Vector3 = _game.player.shown_position() if world == 1 else _boss.arena_center() + Vector3.UP * 1.2
	# Every sign comes this much sooner than the watch thinks.
	if T.plant_active("--plant-early") and world == 2:
		await _frames(2.0)
	var early := 0
	var watched := 0
	var unlit := 0
	var unsaid := 0
	var spoken := 0
	var under := 0
	for i in int((WATCH_S if world == 1 else SCENE_S) * HZ):
		var goals := _goals()
		_look_away(middle, goals, (PI - LEFT_RAD) * smoothstep(TURNS_S, SCENE_S, float(i) / HZ))
		await physics_frame
		if T.plant_active("--plant-no-line"):
			_goal_line.hide()
		if T.plant_active("--plant-no-lamp"):
			_game.hud.edge_markers.hide()
		var at := float(i) / HZ
		if at >= CLEARED_S and at < QUIET_S and (_lamp() or _line() != ""):
			early += 1
		elif at >= GUIDED_S and not goals.is_empty() and _game.flow.state_name() == "victory":
			watched += 1
			unlit += int(not _lamp())
			var speech: Array = _game.get_node("Workshop").bubble.card_rects()
			spoken += int(not speech.is_empty())
			under += int(speech.any(_lamp_touches))
			unsaid += int(_line() != Objectives.words("roll_gate"))
			if world == 1:
				_look_aside()
	_t.check(tag + "the first moments after the win stay quiet", early == 0, "%.1f s with a sign" % (float(early) / HZ))
	_t.check(tag + "there is a place to go to", watched >= HZ, "%.1f s" % (float(watched) / HZ))
	_t.check(tag + "a lamp points to the place to go", unlit == 0, "%.1f s without" % (float(unlit) / HZ))
	if world == 2:
		_t.check(tag + "the lamp keeps clear of the speech box", spoken > 0 and under == 0,
			"spoken for %.1f s, touched for %.1f s" % [float(spoken) / HZ, float(under) / HZ])
	if world == 1:
		_t.check(tag + "the goal line asks for one of the arches", unsaid == 0, "%.1f s without" % (float(unsaid) / HZ))


func _look_away(middle: Vector3, goals: Array, turned := 0.0) -> void:
	if not goals.is_empty():
		_game.player.reset_to(middle, Vector3.ZERO)
		_game.camera.snap(((middle - goals[0]) * Vector3(1.0, 0.0, 1.0)).normalized().rotated(Vector3.UP, turned))


# The second win in one game finds the line where the second fight had put it.
func _middle_again() -> void:
	var first := _aside
	_aside = 0.0
	var up := 0
	if await _win(1):
		var middle: Vector3 = _game.player.shown_position()
		for i in int(AGAIN_S * HZ):
			_look_away(middle, _goals())
			await physics_frame
			up += int(_look_aside())
	_t.check("hall 1: the goal line stands in the middle, after a second win too", up > 0 and maxf(first, _aside) <= MIDDLE_PX,
		"%.1f px aside, then %.1f px, up for %.1f s" % [first, _aside, float(up) / HZ])


# Whether the line is up. If it is, its plate as drawn is measured against the width the HUD is laid out in.
func _look_aside() -> bool:
	if _line() == "":
		return false
	if T.plant_active("--plant-aside"):
		_goal_line.get_parent().position.x -= MIDDLE_PX + 1.0
	var drawn: Rect2 = _goal_line.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _goal_line.extent())
	_aside = maxf(_aside, absf(drawn.get_center().x - _goal_line.get_viewport_rect().size.x * 0.5))
	return true


# Something may still be asked of a player who has rolled out, and the hall stands that long.
func _leave() -> void:
	_game.flow.before_ride = func() -> bool: return true
	var middle: Vector3 = _boss.arena_center()
	var way: Vector3 = ((_boss.way_out_at() - middle) * Vector3(1.0, 0.0, 1.0)).normalized()
	# The planted ball stays in the hall, where the lamp still burns.
	if not T.plant_active("--plant-sent-back"):
		_game.player.reset_to(middle + way * 29.4 + Vector3.UP * 1.2, way * 24.0)
	await _frames(0.2)
	var left: bool = _game.flow.win_left()
	var lit := 0
	for i in int(LEFT_S * HZ):
		_game.camera.snap(-way)
		await physics_frame
		lit += int(_lamp())
	_t.check("hall 2: a ball that has left is not sent back", left and lit == 0 and _game.flow.state_name() == "victory",
		"left %s, %.1f s with a lamp, %s" % [left, float(lit) / HZ, _game.flow.state_name()])


# Where the won hall can be left, told by the hall and not by the screen.
func _goals() -> Array:
	if _boss.has_method("choice_points"):
		return _boss.choice_points()
	return [_boss.way_out_at()] if _boss.way_out_at().is_finite() else []


func _line() -> String:
	return _goal_line.words if _goal_line.is_visible_in_tree() and _goal_line.modulate.a > 0.5 else ""


func _lamp_touches(box: Rect2) -> bool:
	var marks = _game.hud.edge_markers
	if T.plant_active("--plant-under-speech"):
		return true
	return marks.shown().any(func(mark: Dictionary) -> bool:
		return mark.has("dir") and box.intersects(marks.edge_footprint(mark["at"], mark["dir"], mark["size"])))


func _lamp() -> bool:
	var marks = _game.hud.edge_markers
	return marks.is_visible_in_tree() and marks.modulate.a > 0.5 and marks.shown().any(func(mark: Dictionary) -> bool: return mark.has("scale"))


func _frames(seconds: float) -> void:
	for i in int(seconds * HZ):
		await physics_frame
