extends SceneTree
# guards: src/world/director.gd _yard_spot _over_a_wall

# Nobody is set down on top of a wall over the ball: a machine walks towards the ball, steps over the edge and drops past
# the player's head. In the Sinkhole one fell a hundred metres that way.
#   walls   a ball that circles the beacon calls machines of each role: none stands where the way to the ball drops by
#           more than FALL_M within NEAR_M, looked at metre by metre, except where the sky lies between
#   groups  a ball round the beacon and one along each pilot's way: a place is found for each group, and none over a wall
#           or behind a pit
#   comes   the machines still come: in every park at least COMES of those that were called
# Planted fault: --plant-no-walls lets the director know nothing of the ground.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Walls := preload("res://tests/support/walls.gd")

const PARKS := [1, 2, 3, 4, 5, 6]
const KINDS := ["pit_jaw", "lamp_swarm", "burrower", "prop_crew"]
# Within one step of the director's own search, so that no wall lies between two of its looks.
const NEAR_M := 4
const FALL_M := 32.0
const COMES := 0.9
const RING_M := [12.0, 27.0, 60.0]
const ROUND := 12
const GROUPS := 100
const LINE_STEP_M := 4.0

var _t := T.new("director_walls_test")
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
		_park(String(_game.ctx.stages.of(stage).map))
	quit(_t.verdict())


func _park(label: String) -> void:
	var terrain = _game.ctx.terrain
	var director = _game.world.director
	if T.plant_active("--plant-no-walls"):
		director.terrain = null
	var beacon := Vector2(_game.beacon.global_position.x, _game.beacon.global_position.z)
	var asked := 0
	var came := 0
	var over := []
	for ring: float in RING_M:
		for i in ROUND:
			var out := Vector2.from_angle(TAU * i / ROUND)
			var ball := beacon + out * ring
			for kind: String in KINDS:
				director.arrivals.clear()
				asked += 1
				came += mini(1, director.request_arrivals(kind, 1, ball, out.orthogonal()))
				for arrival: Dictionary in director.arrivals:
					var drop := Walls.drop(terrain, arrival.at, ball, NEAR_M)
					if drop > FALL_M:
						over.append("%s at %s, ball at %s, %.0f m" % [kind, arrival.at, ball, drop])
	director.arrivals.clear()
	var found := 0
	var high := []
	var balls := []
	for i in GROUPS:
		balls.append(beacon + Vector2.from_angle(TAU * i / GROUPS) * RING_M[i % RING_M.size()] * (i % 2))
	for line in _game.world.events.pilot_lines():
		for i in range(1, line.size()):
			for step in ceili(line[i - 1].distance_to(line[i]) / LINE_STEP_M):
				var ball: Vector2 = line[i - 1].move_toward(line[i], step * LINE_STEP_M)
				# On the last metres before a jump into the sky the ball is on its way off the island.
				var ahead: Vector2 = ball + line[i - 1].direction_to(line[i]) * LINE_STEP_M
				if terrain.height(ahead.x, ahead.y) >= terrain.map().sky_below():
					balls.append(ball)
	for i in balls.size():
		var ball: Vector2 = balls[i]
		var spot: Vector2 = director.spawn_spot(ball, Vector2.ZERO, Vector2.from_angle(TAU * i / ROUND))
		if spot == Vector2.INF:
			continue
		found += 1
		if Walls.drop(terrain, spot, ball, NEAR_M) > FALL_M:
			high.append("%s, ball at %s" % [spot, ball])
	director.terrain = terrain
	_t.check("%s: nobody is set down over a wall" % label, over.is_empty(), "%d of %d, %s" % [over.size(), came, over.slice(0, 2)])
	_t.check("%s: the machines still come" % label, came >= asked * COMES, "%d of %d" % [came, asked])
	_t.check("%s: no group over a wall" % label, high.is_empty(), "%d of %d, %s" % [high.size(), found, high.slice(0, 2)])
	_t.check("%s: the groups still come" % label, found >= balls.size() * COMES, "%d of %d" % [found, balls.size()])
