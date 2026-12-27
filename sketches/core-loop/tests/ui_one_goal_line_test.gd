extends SceneTree

const Game := preload("res://src/game.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Objectives := preload("res://src/core/objectives.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const ParkLead := preload("res://src/world/park_lead.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")

# The screen says one goal and nothing else: no second line for a side place and no metres that
# could count up as the ball rolls past it. A side place shows itself in the world. Only a run that
# has begun and is at hand takes the line, and its result is said there once. An outpost or a cache only waits: it has
# the line while the lamp stands on it, never beside it (park_lead_test).
# The run draws which side places the dam offers. Both kinds of draw are played: one with a second place clear of the
# Warden, and one in which every place but the first lies in the Warden's ring, where none takes the line.

const OTHERS_CLEAR := 1
const OTHERS_BY_WARDEN := 7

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
	await _one_goal()
	await _every_other_by_the_warden()
	_game.free()
	quit(_t.verdict())


# The dam of this draw, with its side places at rest. Gives those that are no trade.
func _enter(draw: int) -> Array:
	_game.flow.show_title()
	for i in 3:
		await physics_frame
	_game.run.run_seed_override = draw
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	ClearScreen.arrived(_game)
	await _frames(60)
	var hud = _game.hud
	var acts = _game.world.activities
	# Sites are started by hand below, so their own watch stands still meanwhile.
	acts.set_physics_process(false)
	for site in acts.sites:
		site.started = false
	_line = hud.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == ObjectiveView)[0]
	return hud.edge_markers.unfinished_sites().filter(func(s): return s.rule.finishes != "trade")


func _one_goal() -> void:
	var sites: Array = await _enter(OTHERS_CLEAR)
	var acts = _game.world.activities
	if not _t.check("the dam offers side places", not sites.is_empty()):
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

	# An outpost whose crew is awake or a cache that stands ready is no run: the ball rolls past, and the goal stays.
	var others := _clear_of_the_warden(sites.slice(1))
	_t.check("a side place that only waits stands clear of the Warden", others.any(func(place): return place.id in ParkLead.WAITS))
	for place in others:
		if place.id in ParkLead.WAITS:
			_t.eq("rolled past %s, which only waits, the goal is the one line" % place.id, await _rolled_away(place), [[goal]])


func _every_other_by_the_warden() -> void:
	var others: Array = (await _enter(OTHERS_BY_WARDEN)).slice(1)
	_t.check("in the other draw every other place lies by the Warden", not others.is_empty() and _clear_of_the_warden(others).is_empty(), "%d places" % others.size())
	for place in others:
		_t.eq("a run %.0f m from the Warden leaves the goal its line" % place.global_position.distance_to(_game.flow.warden.global_position),
			await _rolled_away(place), [[Objectives.words("find_warden")]])


func _clear_of_the_warden(places: Array) -> Array:
	var stand: Vector3 = _game.flow.warden.global_position
	return places.filter(func(place): return not place.done and place.global_position.distance_to(stand) > EdgeMarkers.WARDEN_NEAR.y + 10.0)


# What the line says, one after the other, while the ball leaves a run that has begun, away from the Warden.
func _rolled_away(place) -> Array:
	var away: Vector3 = place.global_position - _game.flow.warden.global_position
	away.y = 0.0
	place.started = true
	var lines: Array = []
	for metres in range(10, 241, 10):
		_game.player.reset_to(place.global_position + away.normalized() * float(metres) + Vector3.UP)
		await _frames(2)
		var now := _said()
		if lines.is_empty() or lines[-1] != now:
			lines.append(now)
	place.started = false
	return lines
