extends SceneTree
# smoke: fixed-fps=15 timeout=360s

# Roll the road of the Islands from the first deck to the bowl, once with the sail held in the air and once without ever
# touching Space, and roll the Crown's first deck into its cannon. Detect a filled gap, a deck the road misses, a ball that
# is lost on the way, and anything that stops or slows a ball that rolls.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

# The middle of the road over each deck of the Islands, and of the sky between them.
const DECKS := [Vector2(0, -690), Vector2(0, -432), Vector2(-17, 0), Vector2(0, 400)]
const GAPS := [Vector2(0, -601), Vector2(0, 220)]
const WAY := [Vector2(0, -640), Vector2(0, -432), Vector2(-21, -287), Vector2(-17, -80), Vector2(-10, 110), Vector2(0, 400)]
const ON_DECK_M := 60.0
# The Crown's first deck runs downhill to a cannon at its far end, and the cannon throws the ball up to the next deck.
const CROWN_FROM_Z := -665.0
const CROWN_CANNON_Z := -445.0
const CROWN_NEXT_Z := -392.0
const CROWN_NEXT_Y := 70.0
const CROWN_LOSS_MPS := 2.0

var t
var game
var source := Intent.Scripted.new()


func _initialize() -> void:
	t = T.new("highdraft_crossing_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	await _enter(5)
	var terrain = game.ctx.terrain
	t.eq("stage 5 rides the islands", terrain.map().title, "park_islands")
	for gap in GAPS:
		t.check("open sky at %s" % gap, _open_sky(gap))
	for speed in [9.0, 14.0, 26.0]:
		var sailed := await _road(speed, true)
		t.check("from %.0f m/s with the sail the road reaches the bowl" % speed, sailed.decks == DECKS.size(), str(sailed))
		t.eq("the sail carries it over every gap", sailed.nets, 0)
		t.check("it is there within 40 seconds", sailed.seconds <= 40.0, str(sailed))
	var rolled := await _road(14.0, false)
	t.check("a ball that never touches Space reaches the bowl", rolled.decks == DECKS.size(), str(rolled))
	t.check("the net carries it, and within 75 seconds", rolled.nets >= 1 and rolled.seconds <= 75.0, str(rolled))
	var wall := _plant(Vector3(400, 150, 4))
	wall.global_position = Vector3(0, 100, GAPS[0].y)
	await physics_frame
	t.check("a planted wall closes the gap", not _open_sky(GAPS[0]))
	var blocked := await _road(14.0, true, 12.0)
	t.check("and stops the road", blocked.decks <= 1, str(blocked))
	wall.free()
	await _enter(6)
	t.eq("stage 6 rides the Crown", terrain.map().title, "park_crown")
	for approach in [Vector2(8, 14), Vector2(0, 21), Vector2(4, 9)]:
		var ride := await _crown(approach)
		t.check("the Crown's first deck never slows a ball at %.0f m/s" % approach.y, ride.lost <= CROWN_LOSS_MPS, str(ride))
		t.check("and its cannon throws it onto the next deck", ride.landed, str(ride))
	var bar := _plant(Vector3(80, 60, 2))
	bar.global_position = Vector3(0, terrain.floor_height(0, -540), -540)
	await physics_frame
	var stuck := await _crown(Vector2(0, 14))
	t.check("a planted wall holds the ball up", not stuck.landed and stuck.lost > CROWN_LOSS_MPS, str(stuck))
	bar.free()
	bar = _plant(Vector3(80, 1.0, 2))
	bar.global_position = Vector3(0, terrain.floor_height(0, -540), -540)
	await physics_frame
	var slowed := await _crown(Vector2(0, 14))
	t.check("a planted sill slows it, and that counts", slowed.landed and slowed.lost > CROWN_LOSS_MPS, str(slowed))
	bar.free()
	game.free()
	quit(t.verdict())


func _enter(stage: int) -> void:
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	for i in 3000:
		if terrain.rows_ready(stage) and terrain.is_ready(stage) and game.flow.state_name() == "stage":
			break
		await process_frame
	for i in 30:
		await physics_frame


func _open_sky(at: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 220, at.y), Vector3(at.x, 0, at.y), 1 << (ParkRecipes.WORLD_LAYER - 1))
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	var hit := space.intersect_ray(ray)
	return hit.is_empty() or hit.position.y < game.ctx.terrain.map().sky_below()


# Rolls from the first deck towards one mark after the other. With the sail: Space once in the air, then held.
func _road(speed: float, sail: bool, limit_s := 90.0) -> Dictionary:
	var player = game.player
	var from := Vector3(0, game.ctx.terrain.floor_height(0, -730) + 1.1, -730)
	player.reset_to(from, Vector3.BACK * speed)
	var ride := {"decks": 0, "nets": 0, "seconds": 0.0, "at": from}
	var next := 0
	var caught := false
	while ride.seconds < limit_s and ride.decks < DECKS.size():
		var p: Vector3 = player.shown_position()
		while next < WAY.size() - 1 and p.z > WAY[next].y - 12.0:
			next += 1
		var to: Vector2 = WAY[next] - Vector2(p.x, p.z)
		game.camera.snap(Vector3(to.x, 0, to.y).normalized())
		var opens: bool = sail and not player.state.grounded and player.state.velocity.y < 3.0
		source.hold = {"move": Vector2(0, 1), "jump_held": sail and not player.state.grounded}
		if opens and player.state.air_actions > 0:
			source.press = {"jump_pressed": true}
		player.grant_immunity(1.0)
		await physics_frame
		ride.seconds += 1.0 / Engine.physics_ticks_per_second
		ride.at = p.round()
		var low: bool = p.y < game.ctx.terrain.map().air()["net_y"]
		ride.nets += int(low and not caught)
		caught = low
		for i in range(ride.decks, DECKS.size()):
			if player.state.grounded and Vector2(p.x, p.z).distance_to(DECKS[i]) < ON_DECK_M:
				ride.decks = i + 1
	source.hold = {}
	return ride


# From one place (x) and speed (y) at the head of the Crown's first deck, the stick held forward. "lost" is the most speed
# the ball ever fell below its best before the cannon.
func _crown(approach: Vector2) -> Dictionary:
	var player = game.player
	player.reset_to(Vector3(approach.x, game.ctx.terrain.floor_height(approach.x, CROWN_FROM_Z) + 1.1, CROWN_FROM_Z), Vector3.BACK * approach.y)
	source.hold = {"move": Vector2(0, 0.8)}
	var ride := {"landed": false, "lost": 0.0, "best": approach.y, "at": Vector3.ZERO}
	for tick in Engine.physics_ticks_per_second * 24:
		game.camera.yaw = PI
		player.grant_immunity(1.0)
		await physics_frame
		var p: Vector3 = player.shown_position()
		ride.at = p.round()
		if p.z < CROWN_CANNON_Z:
			var speed: float = player.planar_velocity().z
			ride.best = maxf(ride.best, speed)
			ride.lost = maxf(ride.lost, ride.best - speed)
		elif p.z > CROWN_NEXT_Z and player.state.grounded:
			ride.landed = p.y > CROWN_NEXT_Y
			break
	source.hold = {}
	return ride


func _plant(size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.set_collision_layer_value(ParkRecipes.WORLD_LAYER, true)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	return body
