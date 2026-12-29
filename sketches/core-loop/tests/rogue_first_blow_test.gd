extends SceneTree
# smoke: fixed-fps=60 timeout=240s

# The crane's first blow of a run says who it is and what it does. The player sees it stand there when the mark
# comes and when the boiler lands, and a ball that keeps its line rolls past.
#
# PLANT --plant-no-first -> [60 Hz, 14 m/s: a ball that keeps its line is not hit by the first blow]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [14.0, 20.0, 26.0]
# The canal of the first park, where it is met.
const FROM := Vector2(127.0, -120.0)
const LONGEST_S := 14.0
const WARNS_S := 1.2
const CLEAR_M := 1.5

var t := T.new("rogue_first_blow_test")
var game
var plan := {}
var hits: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
	game.run.set_max_hp(1.0e6)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(1) and game.ctx.terrain.is_ready(1) and game.flow.in_play():
			break
	game.events.player_hit.connect(func(_amount: float, by: String) -> void: hits.append(by))
	plan = game.world.rogue_plan.duplicate(true)
	Engine.max_physics_steps_per_frame = 8
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			await _first(hz, speed)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _first(hz: int, speed: float) -> void:
	var says := "%d Hz, %.0f m/s: " % [hz, speed]
	var one := await _throw(hz, speed, not T.plant_active("--plant-no-first"))
	if not t.check(says + "it throws", one.thrown, str(one)):
		return
	t.check(says + "the crane is in the picture when the mark comes", one.seen)
	t.check(says + "and when it lands, with the mark beside it", one.landed_seen)
	t.check(says + "there is time to look", one.warned >= WARNS_S, "%.1f s" % one.warned)
	t.check(says + "a ball that keeps its line is not hit by the first blow", one.hits == 0 and one.clear > CLEAR_M, "%d hits, %.1f m past the mark's edge" % [one.hits, one.clear])


# One throw at a ball that rolls straight on, from the first of the mark to the blow.
func _throw(hz: int, speed: float, first: bool) -> Dictionary:
	var out := {"thrown": false, "seen": false, "landed_seen": false, "warned": 0.0, "hits": 0, "clear": INF}
	hits.clear()
	game.player.reset_to(game.ctx.terrain.drop_point(FROM.x, FROM.y, Tuning.RADIUS + 0.05), Vector3.BACK * speed)
	game.camera.snap(Vector3.BACK)
	game.world.rogue_plan = plan.duplicate(true)
	if not first:
		game.world.rogue_plan["kept"] = {"health": 1.0}
	game.ctx.calm = false
	for i in 10 * hz:
		_roll_on(speed)
		await physics_frame
		if is_instance_valid(game.world.rogue):
			break
	game.ctx.calm = true
	var rogue: Node3D = game.world.rogue
	for other in get_tree().get_nodes_in_group("enemy"):
		if other != rogue and is_instance_valid(other):
			other.free()
	if not is_instance_valid(rogue):
		return out
	var began := -1
	var flew := false
	for i in roundi(LONGEST_S * hz):
		await physics_frame
		_roll_on(speed)
		if began < 0 and rogue.act == rogue.Act.LIFT:
			began = i
			out.seen = game.camera.cam.is_position_in_frustum(rogue.global_position)
		if began >= 0 and rogue.telegraph() != null:
			var mark: Node3D = rogue.telegraph()
			var off: Vector3 = mark.center - game.player.ball_position()
			var cam: Camera3D = game.camera.cam
			out.clear = Vector2(off.x, off.z).length() - float(rogue.FISH.throw_radius)
			out.landed_seen = cam.is_position_in_frustum(mark.center) and cam.is_position_in_frustum(rogue.global_position)
			out.warned = (i - began) / float(hz)
		elif flew:
			out.thrown = true
			break
		elif began >= 0:
			# It let go of it before it threw: the ball was past it.
			began = -1
		flew = flew or rogue.act == rogue.Act.THROW
	out.hits = hits.size()
	game.ctx.calm = true
	game.world.rogue = null
	rogue.free()
	await physics_frame
	return out


func _roll_on(speed: float) -> void:
	var v: Vector3 = game.player.body().linear_velocity
	game.player.body().linear_velocity = Vector3(0.0, v.y, speed)
