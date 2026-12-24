# smoke: fixed-fps=90 timeout=120s
extends SceneTree

# A hidden room on the Dam's west rim opens for a player who rides up to it. The ball starts at rest on the
# terrace the shelf is reached from, and only the stick moves it: along the terrace, round onto the shelf, into the wall.
# On the way it keeps EDGE_M from the canyon and never leaves the level ground.
#
# Planted (-- --plant-canyon-face): the room stands across the shelf and faces the canyon. The same ride leaves it shut.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const T := preload("res://tests/support/t.gd")

const WIRE := "patch.wire.w1"
const SITE := "west_rim_bench"
const TERRACE := Vector2(-150.0, 181.0)
const CORNER := Vector2(-206.0, 183.0)
const CORNER_M := 9.0
# The shelf's edge over the canyon, from z 196 on.
const CANYON_X := -200.0
const SHELF_Z := 196.0
const EDGE_M := 5.0
const LEVEL_Y := 100.0
const RIDE_S := 25.0

var _t := T.new("dam_rim_room_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await _frames(5)
	_game.ctx.calm = true
	var stick := Intent.Scripted.new()
	_game.player.source = stick
	_game.screen_key(KEY_1)
	_game.flow.take_start_pick(0)
	_game.bot_driven = false
	for seed_n in 64:
		if PilotStory.patch_spot(WIRE, seed_n, "park_dam").get("site") == SITE:
			_game.run.run_seed = seed_n
			break
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(6)
	var acts = _game.world.activities
	_game.events.enemy_killed.emit("rogue_crane", _game.player.shown_position(), 0)
	await _frames(4)
	var rooms: Array = acts.sites.filter(func(s): return s.row_id == WIRE)
	if _t.eq("The fallen machine reveals the room on the rim", rooms.size(), 1):
		if "--plant-canyon-face" in OS.get_cmdline_user_args():
			var across := Vector3(-218.0, _game.ctx.terrain.height(-218.0, 304.0), 304.0)
			rooms[0].global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), across)
			await _frames(2)
		await _ride(rooms.front(), stick)
	_game.queue_free()
	quit(_t.verdict())


func _ride(room, stick) -> void:
	var ground = _game.ctx.terrain
	_game.player.reset_to(Vector3(TERRACE.x, ground.height(TERRACE.x, TERRACE.y) + 1.03, TERRACE.y))
	await _frames(20)
	var goal := Vector2(room.global_position.x, room.global_position.z)
	var on_shelf := false
	var near_m := INF
	var lowest := INF
	var ticks := 0
	while ticks < RIDE_S * Engine.physics_ticks_per_second and not room.done:
		var ball: Vector3 = _game.player.shown_position()
		var at := Vector2(ball.x, ball.z)
		on_shelf = on_shelf or at.distance_to(CORNER) <= CORNER_M
		var way := at.direction_to(goal if on_shelf else CORNER)
		var look: Basis = _game.player.drive_basis
		stick.hold.move = Vector2(way.x * look.x.x + way.y * look.x.z, -(way.x * look.z.x + way.y * look.z.z)).limit_length()
		lowest = minf(lowest, ball.y)
		if at.y >= SHELF_Z or (on_shelf and at.y >= goal.y - 6.0):
			near_m = minf(near_m, CANYON_X - at.x)
		ticks += 1
		await physics_frame
	stick.hold.move = Vector2.ZERO
	var seconds := ticks / float(Engine.physics_ticks_per_second)
	_t.check("A ride along the shelf opens the wall", room.done, "%.1f s, ball at %s" % [seconds, _game.player.shown_position()])
	_t.check("The ride keeps clear of the canyon", near_m >= EDGE_M and near_m < INF, "%.1f m" % near_m)
	_t.check("The way there is level", lowest >= LEVEL_Y, "lowest %.1f" % lowest)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame

# PLANT --plant-canyon-face
