extends SceneTree
# smoke: solo timeout=420s fixed-fps=60
# guards: src/world/park/park_dam.json contraption_rows
# slow: two real parks, and each geyser throws the ball at three rates and once out of a roll
# The geysers of the first world throw the ball up onto the ground they aim at. Nothing stands in the way of the flight,
# and where the ball comes down it is on level enough ground to roll on.
# PLANT --plant-low-aim -> [stage 1, haul_geyser, 90 Hz: it lands where it aims, on the ground]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Context := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
# Each geyser, and how many metres higher the ball stands after it.
const GEYSERS := {1: {"haul_geyser": 45.0, "pool_geyser": 12.0}, 2: {"gorge_geyser": 18.0, "mesa_geyser": 35.0}}
const RATES := [60, 90, 120]
const ROLL_MPS := 20.0
const NEAR_M := 12.0
const FLIGHT_S := 12.0
# A launch is over once the ball is this near its aim and touches the ground.
const TOUCHES := 3

var _t := T.new("world_one_geysers_test")
var _game: Game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	var player: PlayerBall = _game.player
	player.source = Intent.Scripted.new()
	for i in 3:
		await process_frame
	var flow: Flow = _game.flow
	var ctx: Context = _game.ctx
	flow.press_start()
	flow.choose_class(1)
	for i in 3:
		await process_frame
	var before := Engine.physics_ticks_per_second
	for stage: int in GEYSERS:
		if stage != 1:
			flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
		for part: Node in [_game.world.activities, _game.world.rescue, _game.world.interact]:
			part.call("finish_build")
		ctx.run.set_max_hp(1.0e7)
		var map: ParkMap = (ctx.terrain as Terrain).map_for(stage)
		var rows: Array = map.park["contraption_rows"]
		for id: String in GEYSERS[stage]:
			var row: Dictionary = rows.filter(func(one: Dictionary) -> bool: return one["id"] == id)[0]
			for hz: int in RATES:
				Engine.physics_ticks_per_second = hz
				await _throw("stage %d, %s, %d Hz" % [stage, id, hz], row, hz, 0.0, GEYSERS[stage][id])
			Engine.physics_ticks_per_second = 90
			await _throw("stage %d, %s, rolled into" % [stage, id], row, 90, ROLL_MPS, GEYSERS[stage][id])
	Engine.physics_ticks_per_second = before
	_game.free()
	quit(_t.verdict())


func _throw(who: String, row: Dictionary, hz: int, speed: float, climbs: float) -> void:
	var player: PlayerBall = _game.player
	var at := Vector2(float(row["at"][0]), float(row["at"][1]))
	var aim := Vector3(float(row["target"][0]), float(row["target"][1]), float(row["target"][2]))
	var terrain: Terrain = _game.ctx.terrain
	var mouth: Vector3 = terrain.drop_point(at.x, at.y, 1.2)
	var way := (aim - mouth).slide(Vector3.UP).normalized()
	# The park round it stands before the ball comes down, and the geyser has its full charge again.
	for i in 4 * hz:
		_hold_fire()
		player.reset_to(mouth + Vector3.UP * 14.0)
		await physics_frame
	var from: Vector3 = terrain.drop_point(at.x - way.x * speed * 0.4, at.y - way.z * speed * 0.4, 1.2)
	player.reset_to(from, way * speed)
	var top := -INF
	var touched := 0
	for i in int(FLIGHT_S * hz):
		await physics_frame
		_hold_fire()
		top = maxf(top, player.ball_position().y)
		touched = touched + 1 if top > mouth.y + climbs and player.state.grounded else 0
		if touched == TOUCHES:
			break
	var lands := player.ball_position()
	var aimed := aim.y
	if T.plant_active("--plant-low-aim"):
		aimed += 100.0
	var _near := _t.check(who + ": it lands where it aims, on the ground", touched == TOUCHES and Vector3(lands.x, lands.y, lands.z).distance_to(Vector3(aim.x, aimed, aim.z)) < NEAR_M, "%s, aimed at %s" % [lands.round(), aim])
	var _higher := _t.check(who + ": and stands %.0f m higher or more" % climbs, lands.y - mouth.y >= climbs, "%.1f m" % (lands.y - mouth.y))


# Nobody shoots the ball out of its flight.
func _hold_fire() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
