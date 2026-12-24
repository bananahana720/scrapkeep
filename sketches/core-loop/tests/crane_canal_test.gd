# smoke: timeout=240s (the real Dam park, headless)
extends SceneTree

# The gate crane's places along the canal (assets/park/park_dam/sites.json): how often the ground leaves it no room
# on either side of a ball that rolls into its hanging leaf and straight on at it.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")

const WAYS := 24
const FROM_M := 8.0
# At most this share of the ways a ball can come may find it hemmed in.
const RARE := 0.1

var t := T.new("crane_canal_test")
var game


func _initialize() -> void:
	await _open()
	var row: Dictionary = RogueDirector.read_sites("park_dam").rogue_places[0]
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(float(row.at[0]), float(row.at[1]), 3.6))
	rogue.set_physics_process(false)
	rogue.fit_site(float(row.radius_m))
	var came := 0
	var hemmed := 0
	for spot in [row.at] + row.stands + row.goes_ahead:
		rogue.global_position = game.ctx.terrain.drop_point(float(spot[0]), float(spot[1]), rogue.half_height + 0.1)
		await physics_frame
		var here := [0, 0]
		for i in WAYS:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / WAYS)
			var from: Vector3 = rogue.global_position - way * FROM_M * rogue.site_scale
			var ball: Vector3 = game.ctx.terrain.drop_point(from.x, from.z, 1.05)
			if not rogue.ball_can_come(rogue.global_position, ball):
				continue
			rogue.look_at(Vector3(ball.x, rogue.global_position.y, ball.z))
			here[0] += 1
			here[1] += 1 if rogue.gives_way_to(ball, way) == 0.0 else 0
		print("     at %s: %d of %d ways hemmed in" % [spot, here[1], here[0]])
		came += here[0]
		hemmed += here[1]
	t.check("the ground seldom leaves it no room beside the ball", came > WAYS and float(hemmed) / maxf(1.0, came) <= RARE, "%d of %d" % [hemmed, came])
	game.free()
	quit(t.verdict())


func _open() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(1):
			break
