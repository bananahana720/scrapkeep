extends SceneTree

const Game := preload("res://src/game.gd")
const Objectives := preload("res://src/core/objectives.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")

# The screen says one goal and nothing else: no second line for a side place and no metres that
# could count up as the ball rolls past it. A side place shows itself in the world. Only a run that
# has begun and is at hand takes the line, and its result is said there once.

var _t := preload("res://tests/support/t.gd").new("ui_one_goal_line_test")
var _game
var _line


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		_game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame


func _said() -> Array:
	_game.hud._process(0.2)
	return Array(_line.drawn_words())


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	# The run draws its side places: about one draw in ten leaves none clear of the Warden once
	# the first is used up. This one has some, and the check below still says so.
	_game.run.run_seed_override = 1
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(60)
	var hud = _game.hud
	var acts = _game.world.activities
	# Sites are started by hand below, so their own watch stands still meanwhile.
	acts.set_physics_process(false)
	for site in acts.sites:
		site.started = false
	_line = hud.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == ObjectiveView)[0]
	var sites: Array = hud.edge_markers.unfinished_sites().filter(func(s): return s.rule.finishes != "trade")
	if not _t.check("the dam offers side places", not sites.is_empty()):
		quit(_t.verdict())
		return
	var goal := Objectives.words("find_warden")
	var site = sites[0]
	for metres in [60.0, 12.0, 0.0, -12.0, -60.0]:
		var at: Vector3 = site.global_position + Vector3(0.0, 4.0, metres)
		_game.player.reset_to(at)
		await _frames(1)
		_t.eq("%.0f m from a side place the screen says the goal alone" % metres, _said(), [goal])

	site.started = true
	site.surge_live = true
	await _frames(2)
	var live := Objectives.activity_words(String(site.id), acts.called(String(site.id)))
	_t.eq("a run at hand takes the line", _said(), [live])
	site.surge_live = false
	site.done = true
	_game.events.activity_done.emit(String(site.id), site.global_position)
	await _frames(1)
	_t.eq("its result is said there once", _said(), [Objectives.done_words(String(site.id), acts.called(String(site.id)))])
	await _frames(int(ceil(Objectives.Done.SECONDS * Engine.physics_ticks_per_second)) + 10)
	_t.eq("then the goal comes back", _said(), [goal])

	# A run left behind gives the line back to the goal, once, and to no other side place.
	# By the Warden no side place takes the line, so the run stands clear of that ring.
	var stand: Vector3 = _game.flow.warden.global_position
	var clear := sites.filter(func(other): return other != site and not other.done and other.global_position.distance_to(stand) > EdgeMarkers.WARDEN_NEAR.y + 10.0)
	_t.check("a side place stands clear of the Warden", not clear.is_empty())
	if clear.is_empty():
		_game.free()
		quit(_t.verdict())
		return
	var left = clear[0]
	var run_words := Objectives.activity_words(String(left.id), acts.called(String(left.id)))
	var away: Vector3 = left.global_position - stand
	away.y = 0.0
	left.started = true
	var lines: Array = []
	for metres in range(10, 241, 10):
		_game.player.reset_to(left.global_position + away.normalized() * float(metres) + Vector3.UP)
		await _frames(2)
		var now := _said()
		if lines.is_empty() or lines[-1] != now:
			lines.append(now)
	_t.eq("rolled away from a run, the goal is the only line that follows it", lines, [[run_words], [goal]])
	_game.free()
	quit(_t.verdict())
