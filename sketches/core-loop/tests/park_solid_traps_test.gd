extends SceneTree
# smoke: timeout=600s fixed-fps=60

# Nobody is locked in between the things that stand in a park: in the six real parks, with all their walls, wrecks, rooms
# and rails in place, the real ball gets out of every place that tests/support/solid_traps.gd says might hold it.
# The bare ground is park_ground_traps_test.gd's. A gap no wider than the ball is the wedge rescue's.
# The ball is driven the way a player goes on who is stuck: another direction each second, with jumps and boosts. If the
# game itself sets it free, it is out as well.
# `-- park_pit` asks one park.
# Planted at the Dam's start, whichever park is asked: four walls 60 m high round a yard of 12 m hold the ball. With one wall gone the same yard is not even named.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const SolidTraps := preload("res://tests/support/solid_traps.gd")

const GROUND := "TileAll"
const TRIES := 3
const TRY_S := 20.0
const TURN_S := 1.0
const JUMP_S := 0.75
const BOOST_S := 1.5
const PAST_M := 6.0
const YARD_M := 12.0
const WALL := Vector3(1.0, 60.0, 14.0)

var t := T.new("park_solid_traps_test")
var game
var source := Intent.Scripted.new()
var hz := float(Engine.physics_ticks_per_second)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.source = source
	game.run.set_max_hp(99999.0)
	await _enter(1)
	await _plant()
	for i in ParkDefs.DEFS.size():
		var map_id: String = ParkDefs.DEFS[i]["map"]
		if i >= 6 or not T.plays(map_id):
			continue
		await _enter(i + 1)
		var sieve := _sieve()
		var places := sieve.find()
		var held := []
		for place: Dictionary in places:
			if not await _gets_out(place):
				held.append(place)
		print("%s: %d cells beside solids, %d places tried with the ball" % [map_id, sieve.cells(), places.size()])
		t.eq("%s: the ball gets out of every place between the solids" % map_id, held, [])
	game.free()
	quit(t.verdict())


func _enter(stage: int) -> void:
	if stage != 1:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
	while not game.ctx.terrain.is_ready(stage):
		await physics_frame
	await _wait(1.0)


func _sieve() -> SolidTraps:
	var map = game.ctx.terrain.map()
	return SolidTraps.new(game, map.play_rect, map.air().get("net_y", -INF), GROUND)


func _wait(seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame


func _gets_out(place: Dictionary) -> bool:
	var player = game.player
	var box: Rect2 = place["box"].grow(PAST_M)
	var dice := RandomNumberGenerator.new()
	for go in TRIES:
		dice.seed = go
		player.reset_to(place["at"] + Vector3.UP, Vector3.ZERO)
		for tick in roundi(TRY_S * hz):
			if tick % roundi(TURN_S * hz) == 0:
				source.hold = {"move": Vector2.from_angle(dice.randf() * TAU)}
			if tick % roundi(JUMP_S * hz) == 0:
				source.press["jump_pressed"] = true
			if tick % roundi(BOOST_S * hz) == 0:
				source.press["boost_pressed"] = true
			await physics_frame
			var ball: Vector3 = player.shown_position()
			if not box.has_point(Vector2(ball.x, ball.z)):
				return true
	return false


# On open ground beside the start.
func _plant() -> void:
	var middle: Vector3 = game.ctx.terrain.spawn_point(game.run.stage)
	var walls: Array[StaticBody3D] = []
	for side in 4:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = WALL
		wall.add_child(shape)
		wall.transform = Transform3D(Basis(Vector3.UP, side * PI * 0.5), middle) * Transform3D(Basis.IDENTITY, Vector3(YARD_M * 0.5 + 0.5, 25.0, 0.0))
		game.add_child(wall)
		walls.append(wall)
	await _wait(0.1)
	var near := func(place: Dictionary) -> bool: return place["box"].grow(1.0).has_point(Vector2(middle.x, middle.z))
	var places := _sieve().find().filter(near)
	if t.check("plant: a yard with four high walls is named", places.size() == 1, str(places)):
		t.check("plant: and holds the ball", not await _gets_out(places[0]), str(places[0]))
	walls[0].free()
	await _wait(0.1)
	t.check("plant: with a wall gone it is not named", not _sieve().find().any(near))
	for i in range(1, 4):
		walls[i].free()
	await _wait(0.1)
