extends SceneTree
# smoke: fixed-fps=90 timeout=300s
# guards: src/world/canal_rake.gd _run_power
# slow: nine rides through the real Dam, each on a fresh one, because a broken engine and a beaten machine stay so

# The Dam's rake, its engine and the cable between them, ridden in the real game at 90 Hz from three lanes:
#   camp first   the engine is broken on the way. Its power is gone within 0.8 s, and the machine on the magnet still
#                hangs over the road, is marked for the hook, is caught by an ordinary throw and is hit;
#   hook first   the machine is caught while the engine runs, and the engine can be broken afterwards;
#   rolled past  nobody hooks: the ball rolls through under it at its own speed, unharmed.
# Planted fault, which must fail: "plant_drop" lets the machine go as the engine breaks.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CanalRake := preload("res://src/world/canal_rake.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

const ENGINE := "activity_camp_domes_camp"
const LANES: Array[float] = [120.0, 127.0, 134.0]
const FROM_Z := -318.0
const BREAK_Z := -286.0
const MPS := 24.0
const RAKE := Vector2(128.0, -222.0)
const RIDE_S := 7.0
const DARK_S := 0.8001

const T := preload("res://tests/support/t.gd")

var _t := T.new("rake_feed_ride_test")
var _game: Game


func _initialize() -> void:
	_run.call_deferred()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _rake() -> CanalRake:
	for node in root.find_children("Rake_*", "", true, false):
		if node is CanalRake and not node.is_queued_for_deletion():
			return node
	return null


func _fresh() -> void:
	_game.ctx.calm = false
	var given: Object = _game.ctx.given
	given.call(&"begin")
	var flow: Flow = _game.flow
	flow.enter_stage(1, Vector3.ZERO, false)
	var activities: Object = _game.world.activities
	while not activities.call(&"is_built"):
		await physics_frame
	_game.ctx.calm = true
	await _ticks(int(Engine.physics_ticks_per_second / 2.0))


func _ride(lane: float, breaks: bool, hooks: bool) -> Dictionary:
	await _fresh()
	var rake := _rake()
	var pieces: Destructibles = _game.ctx.destructibles
	var player: PlayerBall = _game.player
	var source: Object = player.source
	# Whoever wants to hook the machine rolls and looks toward it. The others roll straight on.
	var to := (RAKE - Vector2(lane, FROM_Z)).normalized() if hooks else Vector2(0.0, 1.0)
	var way := Vector3(to.x, 0.0, to.y)
	var camera: Object = _game.camera
	camera.call(&"snap", way)
	var terrain: Object = _game.ctx.terrain
	var ground_y: float = terrain.call(&"height", lane, FROM_Z)
	player.reset_to(Vector3(lane, ground_y + 1.2, FROM_Z), way * MPS)
	source.set(&"hold", {"move": Vector2(0.0, 1.0)})
	var tick := 1.0 / Engine.physics_ticks_per_second
	var out := {"dark_s": 0.0, "caught": false, "caught_z": 0.0, "power": true, "beaten": false, "slowest": INF, "hp": _game.run.hp}
	var broken := false
	for i in int(RIDE_S / tick):
		await physics_frame
		var ball := player.ball_position()
		if breaks and not broken and ball.z > BREAK_Z:
			broken = true
			var _hit1 := pieces.hit_piece(ENGINE, "damage", INF, pieces.bounds_of(ENGINE).get_center(), Vector3.DOWN, 0.0)
			if T.plant_active("plant_drop"):
				rake.machine().let_go()
		if broken and rake.has_power():
			out.dark_s += tick
		var body: Node3D = rake.machine().body()
		var ready: bool = not breaks or (broken and not rake.has_power())
		if hooks and not out.caught and ready and body != null and player.hook_marks() == body:
			source.set(&"press", {"harpoon_pressed": true})
		if not out.caught and _game.player.kit.hooked and _game.player.kit.anchor_body == body:
			out.caught = true
			out.caught_z = ball.z
			out.power = rake.has_power()
		if ball.z < -200.0:
			out.slowest = minf(out.slowest, player.planar_velocity().length())
		out.beaten = out.beaten or rake.machine().brought_down()
	source.set(&"hold", {})
	out.hp -= _game.run.hp
	return out


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	var run: Object = _game.run
	run.call(&"set_max_hp", 99999.0)
	for lane in LANES:
		var first := await _ride(lane, true, true)
		var _c1 := _t.check("camp first, from x %d: dark in time" % lane, first.dark_s > 0.5 and first.dark_s <= DARK_S, "%.2f s" % first.dark_s)
		var _c2 := _t.check("camp first, from x %d: the hook catches the machine without power" % lane, first.caught and not first.power, str(first))
		var _c3 := _t.check("camp first, from x %d: and it comes down" % lane, first.beaten, str(first))
		var hook := await _ride(lane, false, true)
		var _c4 := _t.check("hook first, from x %d: caught while the engine runs" % lane, hook.caught and hook.power, str(hook))
		var pieces: Destructibles = _game.ctx.destructibles
		var _hit2 := pieces.hit_piece(ENGINE, "damage", INF, pieces.bounds_of(ENGINE).get_center(), Vector3.DOWN, 0.0)
		await _ticks(int(Engine.physics_ticks_per_second * 3.0))
		var _c5 := _t.check("hook first, from x %d: and the rake stands once its engine is broken" % lane, not _rake().has_power())
		var past := await _ride(lane, true, false)
		var _c6 := _t.check("rolled past, from x %d: at its own speed" % lane, past.slowest > MPS * 0.75, "%.1f m/s" % past.slowest)
		var _c7 := _t.check("rolled past, from x %d: unharmed" % lane, past.hp <= 0.0, "%.1f" % past.hp)
	_game.free()
	quit(_t.verdict())
