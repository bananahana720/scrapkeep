extends SceneTree
# guards: src/world/world.gd _step_landing _gather_landed; src/world/event_director.gd on_a_line; src/world/director.gd spots_ahead

# A group that comes must not cost one picture everything: its machines land one after the other, and the search for its
# place asks only the pieces of the pilots' lines that are near.
#   lines   in every park the quick answer whether a spot lies on a line is the one all pieces together give
#   places  the spots a group may be sent to are those the whole search finds, in the same order
#   lands   of a group of six no step sets down two, all of them come within LANDS_IN steps, and they work as one group
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Director := preload("res://src/world/director.gd")
const CampWork := preload("res://src/combat/camp_work.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := [1, 2, 3, 4, 5, 6]
const SPOTS := 1500
const BALLS := 60
const GROUP := 6
const LANDS_IN := 14

var _t := T.new("landing_share_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for stage: int in PARKS:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 4:
			await physics_frame
		_lines(stage)
		_places(stage)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	await _lands()
	quit(_t.verdict())


func _lines(stage: int) -> void:
	var events = _game.world.events
	var rect: Rect2 = _game.world.director.play_rect
	var rng := RandomNumberGenerator.new()
	rng.seed = stage
	var wrong := 0
	var on := 0
	for i in SPOTS:
		var spot := rect.position + rect.size * Vector2(rng.randf(), rng.randf())
		# Half of the spots right at the edge of a line, where the two could differ.
		if i % 2 == 0:
			var line: Array = events.pilot_lines()[rng.randi() % events.pilot_lines().size()]
			var k := rng.randi_range(1, line.size() - 1)
			var edge: float = EventDirector.PARK_CORRIDOR_M + rng.randf_range(-0.01, 0.01)
			spot = (line[k - 1] as Vector2).lerp(line[k], rng.randf()) + Vector2(edge, 0.0).rotated(PI * 0.5 * (rng.randi() % 4))
		var all := _on_any(events.pilot_lines(), spot)
		on += int(all)
		wrong += int(events.on_a_line(spot) != all)
	_t.check("park %d: the near pieces answer for all" % stage, wrong == 0 and on > 0 and on < SPOTS, "%d wrong, %d of %d on a line" % [wrong, on, SPOTS])


func _on_any(lines: Array, spot: Vector2) -> bool:
	var point := {"at": [spot.x, spot.y], "size": [0.0, 0.0, 0.0], "yaw_deg": 0.0}
	for line: Array in lines:
		for i in range(1, line.size()):
			if ParkMap.footprint_contains(point, line[i - 1], EventDirector.PARK_CORRIDOR_M, line[i]):
				return true
	return false


func _places(stage: int) -> void:
	var lines: Array = _game.world.events.pilot_lines()
	var rng := RandomNumberGenerator.new()
	rng.seed = stage * 77
	var wrong := 0
	var found := 0
	for i in BALLS:
		var line: Array = lines[rng.randi() % lines.size()]
		var k := rng.randi_range(1, line.size() - 1)
		var ball: Vector2 = (line[k - 1] as Vector2).lerp(line[k], rng.randf())
		var heading := Vector2.ZERO if i % 5 == 0 else Vector2.from_angle(rng.randf() * TAU)
		var spots := Director.spots_ahead(lines, ball, heading)
		wrong += int(spots != _whole_search(lines, ball, heading))
		found += spots.size()
	_t.check("park %d: the spots for a group are the same" % stage, wrong == 0 and found > 0, "%d wrong, %d spots" % [wrong, found])


# Every spot of every line, one by one.
func _whole_search(lines: Array, ball: Vector2, heading: Vector2) -> Array[Vector2]:
	var ahead: Array[Vector2] = []
	for line: Array in lines:
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			var steps := maxi(1, int(a.distance_to(b) / Director.LINE_STEP))
			for k in steps:
				var p := a.lerp(b, float(k + 1) / steps)
				var d := p.distance_to(ball)
				if d >= Director.LINE_AHEAD.x and d <= Director.LINE_AHEAD.y and Director.facing(heading, p - ball, Director.AHEAD_CONE):
					ahead.append(p)
	return ahead


func _lands() -> void:
	var world = _game.world
	var ball: Vector3 = _game.player.ball_position()
	world.director.arrivals.clear()
	var before := get_nodes_in_group("enemy").size()
	var crews := get_nodes_in_group(CampWork.GROUP).size()
	var asked: int = world.director.request_arrivals("prop_crew", GROUP, Vector2(ball.x, ball.z), Vector2.UP)
	_t.check("a group is on its way", asked >= 3, str(asked))
	for arrival: Dictionary in world.director.arrivals:
		arrival["left"] = 0.0
	var stood := before
	var most := 0
	var steps := 0
	while steps < LANDS_IN and stood < before + asked:
		await physics_frame
		steps += 1
		var now := get_nodes_in_group("enemy").size()
		most = maxi(most, now - stood)
		stood = now
	_t.eq("no step sets down two", most, 1)
	_t.eq("all of them come", stood - before, asked)
	await physics_frame
	await physics_frame
	await physics_frame
	_t.check("they work as one group", get_nodes_in_group(CampWork.GROUP).size() - crews == 1 and world.yet_to_land() == 0)
