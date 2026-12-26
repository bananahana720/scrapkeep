# smoke: timeout=240s fixed-fps=90 (the ground gives way round a ball that grew heavier, and does nothing to the ball)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const T := preload("res://tests/support/t.gd")
const AT := Vector2(204.0, 496.0)
var t := T.new("ground_gives_test")
var hz := Engine.physics_ticks_per_second


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
	await process_frame


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var plain := await _roll(game, 0.0)
	var heavy := await _roll(game, 1.0)
	t.eq("without a weight the ground stays whole", plain.most, 0)
	t.check("the ground breaks open round the ball", heavy.most >= 12, "%d slabs stood at once" % heavy.most)
	t.check("high enough to see", heavy.high > 0.8, "%.2f m" % heavy.high)
	t.check("a slab lies flat where the ball is", heavy.near < 0.25, "%.2f m high beside it" % heavy.near)
	t.check("the ball rolls on as if nothing were there", (heavy.end - plain.end).length() < 0.05,
			"%.3f m apart after %.0f m" % [(heavy.end - plain.end).length(), plain.far])
	t.check("nothing solid came with it", heavy.solids == plain.solids, "%d and %d" % [heavy.solids, plain.solids])
	t.check("the ground is whole again", heavy.left == 0, "%d left" % heavy.left)
	var gives = _node(game)
	t.check("it looks like this park's own ground", gives.material_override == ParkTerrain.loose_ground_material(String(game.ctx.terrain.map().park.map)))
	# In the air it waits for the landing.
	game.player.reset_to(game.ctx.terrain.drop_point(AT.x, AT.y, 6.0))
	await _frames(2)
	game.presentation.vfx.show_weight(1.0)
	await _frames(3)
	t.check("in the air nothing breaks yet", not game.player.state.grounded and not gives.visible)
	for tick in 2 * hz:
		await physics_frame
		if gives.visible:
			break
	t.check("it breaks as the ball lands", gives.visible and game.player.state.grounded)
	game.presentation.vfx.clear()
	t.check("a new start clears it", not gives.visible)
	game.free()
	quit(t.verdict())


func _node(game) -> Node:
	return game.find_children("GroundGives", "", true, false)[0]


# Rolls the same way each time. Says what stood, and where the ball came to.
func _roll(game, strength: float) -> Dictionary:
	var p = game.player
	var gives = _node(game)
	var terrain = game.ctx.terrain
	p.reset_to(terrain.drop_point(AT.x, AT.y, 1.05), Vector3(14.0, 0.0, 0.0))
	var from: Vector3 = p.shown_position()
	await _frames(2)
	if strength > 0.0:
		game.presentation.vfx.show_weight(strength)
	var says := {"most": 0, "high": 0.0, "near": 0.0, "solids": 0, "left": 0}
	for tick in roundi(1.2 * hz):
		await physics_frame
		await process_frame
		var ball: Vector3 = p.shown_position()
		var stood := 0
		for place: Transform3D in gives.placed:
			var top := -INF
			for corner: Vector3 in gives.multimesh.mesh.get_faces():
				var at := place * corner
				var high: float = at.y - terrain.height(at.x, at.z)
				top = maxf(top, high)
				if (at - ball).slide(Vector3.UP).length() < Tuning.RADIUS:
					says.near = maxf(says.near, high)
			stood += int(top > 0.3)
			says.high = maxf(says.high, top)
		says.most = maxi(says.most, stood)
	says.solids = game.find_children("*", "CollisionObject3D", true, false).size()
	says.end = p.shown_position()
	says.far = (says.end - from).length()
	await _frames(3 * hz)
	says.left = gives.placed.size()
	return says
