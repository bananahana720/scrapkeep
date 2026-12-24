extends SceneTree

# Films the haul skip in the Pit as the slope before its floor holds its hull and it is lifted out, seen by a
# ball at the foot of that slope. It stands there with a corner in the ground, at x -14 and at x 8, both z 82.
#
#   godot --fixed-fps 60 --audio-driver Dummy --path sketches/core-loop --script tools/rogue_lift_film.gd -- <folder>
#
# <folder> has to exist. Every second picture is saved there; the output says which ones show the lift, and how
# far it was lifted at most from one picture of 1/60 s to the next.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")

const PLACES := [-14.0, 8.0]
const SLOPE_Z := 82.0
const BALL_OFF := Vector2(11.0, 14.0)
const FILMS_FOR := 270

var game
var ticks := 0
var pictures := 0
var films := false


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


func _take() -> void:
	ticks += 1
	if films and ticks % 2 == 0:
		root.get_texture().get_image().save_jpg("%s/%05d.jpg" % [OS.get_cmdline_user_args()[0], pictures], 0.9)
		pictures += 1


func _run() -> void:
	seed(1)
	StageLocks.active = false
	GraphicsPreset.apply("high")
	RenderingServer.frame_post_draw.connect(_take)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 3000:
		await process_frame
		if i > 200 and game.ctx.terrain.is_ready(3) and game.ctx.terrain.rows_ready(3):
			break
	game.run.set_max_hp(99999.0)
	for x in PLACES:
		await _film(x, RogueDirector.read_sites("park_pit").rogue_places[0])
	game.free()
	quit(0)


func _film(x: float, row: Dictionary) -> void:
	var ball: Vector3 = game.ctx.terrain.drop_point(x + BALL_OFF.x, SLOPE_Z + BALL_OFF.y, 1.05)
	for i in 90:
		game.player.reset_to(ball)
		game.camera.snap(Vector3(-BALL_OFF.x, 0.0, -BALL_OFF.y).normalized())
		await process_frame
	var rogue = game.ctx.spawner.spawn_enemy("rogue_skip", game.ctx.terrain.drop_point(x, SLOPE_Z, 2.6))
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place(row)
	rogue.started = true
	rogue.begin_act(rogue.Act.RUN)
	var high: float = rogue.global_position.y
	var most := 0.0
	var all := 0.0
	var first := -1
	var last := -1
	films = true
	for i in FILMS_FOR:
		game.player.reset_to(ball, Vector3(0.0, 0.0, 6.0))
		await process_frame
		if not is_instance_valid(rogue):
			break
		if rogue.is_lifted():
			first = pictures if first < 0 else first
			last = pictures
			most = maxf(most, rogue.global_position.y - high)
			all += maxf(0.0, rogue.global_position.y - high)
		high = rogue.global_position.y
	films = false
	print("LIFT at x %.0f: pictures %d to %d, at most %.3f m from one frame to the next, %.2f m in all, then at %s" % [x, first, last, most, all, rogue.global_position.round()])
	rogue.free()
