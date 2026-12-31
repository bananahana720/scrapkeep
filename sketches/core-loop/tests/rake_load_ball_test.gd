extends SceneTree
# smoke: fixed-fps=90 timeout=300s
# guards: src/world/canal_rake.gd _let_fall
# slow: the load falls in the real Dam at three rates, each on a fresh one, because a dropped load stays dropped

# The Dam's rake drops its scrap and the ball dashes under it, in the real game at 60, 90 and 120 Hz. The engine is broken, the ball
# is held 12.5 m from the landing place, the machine on the magnet is killed, and the ball dashes at once or a little later:
#   it loses no hit points, is not pushed into the ground and is not slowed;
#   the load is never inside it for more than the tick in which they meet, and in at least one dash they do meet.
# Planted fault, which must fail: "plant_hurt" lets the landing cost hit points.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CanalRake := preload("res://src/world/canal_rake.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const ENGINE := "activity_camp_domes_camp"
const OFF_M := 12.5
const DELAYS_S: Array[float] = [0.0, 0.5, 0.65]
const WATCH_S := 2.5
const SLOWED_MPS := 3.0

const T := preload("res://tests/support/t.gd")

var _t := T.new("rake_load_ball_test")
var _game: Game
var _dashes := 0
var _landed := 0
var _hits := []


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


func _floor_at(x: float, z: float) -> float:
	var terrain: Object = _game.ctx.terrain
	return terrain.call(&"height", x, z)


func _gap(rake: CanalRake, ball: Vector3) -> float:
	var off := ball - rake.scrap_point()
	return off.distance_to(off.clamp(CanalRake.LOAD_M * -0.5, CanalRake.LOAD_M * 0.5))


func _stand_off(rake: CanalRake) -> void:
	var land := rake.load_point()
	var z := land.z - OFF_M
	var camera: Object = _game.camera
	camera.call(&"snap", Vector3.BACK)
	var player: PlayerBall = _game.player
	player.reset_to(Vector3(land.x, _floor_at(land.x, z) + Tuning.RADIUS, z))


func _dash_under(hz: int, delay: float) -> Dictionary:
	await _fresh()
	var rake := _rake()
	var pieces: Destructibles = _game.ctx.destructibles
	var player: PlayerBall = _game.player
	var source: Object = player.source
	_stand_off(rake)
	await _ticks(hz)
	var _hit1 := pieces.hit_piece(ENGINE, "damage", INF, pieces.bounds_of(ENGINE).get_center(), Vector3.DOWN, 0.0)
	# The floor falls towards the rake, and a ball that rolled on would have the load let go too soon.
	for i in range(0, hz * 4, 10):
		_stand_off(rake)
		await _ticks(10)
	_stand_off(rake)
	await _ticks(2)
	_dashes = 0
	_landed = 0
	_hits = []
	var out := {"fell": false, "met": false, "inside": 0, "lowest": INF, "slowed": 0.0, "hp": _game.run.hp, "held": rake.phase == CanalRake.HOLDING}
	rake.machine().body().call(&"take_damage", 99999.0)
	var speed := 0.0
	var gap := INF
	var inside := 0
	for i in int(WATCH_S * hz):
		if i == roundi(delay * hz):
			source.set(&"hold", {"move": Vector2(0.0, 1.0)})
			source.set(&"press", {"boost_pressed": true})
		var before := _landed
		await physics_frame
		var ball := player.ball_position()
		var now := player.planar_velocity().length()
		out.lowest = minf(out.lowest, ball.y - _floor_at(ball.x, ball.z))
		if rake.phase == CanalRake.FALLING:
			out.fell = true
			gap = _gap(rake, ball)
			inside = inside + 1 if gap < Tuning.RADIUS else 0
			out.inside = maxi(out.inside, inside)
		if _landed > before:
			# Both move on for one more tick after the last look.
			out.met = gap < Tuning.RADIUS + 1.0
			out.slowed = speed - now
		speed = now
	source.set(&"hold", {})
	out.hp -= _game.run.hp
	return out


func _on_fact(kind: String, _at: Vector3) -> void:
	if kind == "rake_load_landed":
		_landed += 1
		if T.plant_active("plant_hurt"):
			var run: Object = _game.run
			run.call(&"damage", 5.0, "plant")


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
	var events: Object = _game.ctx.events
	var _facts := events.connect(&"world_fact", _on_fact)
	var _boosts := events.connect(&"boosted", func(_way: Vector3) -> void: _dashes += 1)
	var _harms := events.connect(&"player_hit", func(amount: float, source: String) -> void: _hits.append([source, amount]))
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var met := 0
		for delay in DELAYS_S:
			var ride := await _dash_under(hz, delay)
			var what := "%d Hz, dash after %.2f s: " % [hz, delay]
			met += 1 if ride.met else 0
			var _c1 := _t.check(what + "held until then, the load falls and the ball dashes", ride.held and ride.fell and _landed == 1 and _dashes > 0, "%s, %d dashes" % [ride, _dashes])
			var _c2 := _t.check(what + "no harm", ride.hp <= 0.0 and _hits.is_empty(), "%.1f %s" % [ride.hp, _hits])
			var _c3 := _t.check(what + "not pushed into the ground", ride.lowest > Tuning.RADIUS * 0.8, "%.2f m" % ride.lowest)
			var _c4 := _t.check(what + "not slowed", ride.slowed < SLOWED_MPS, "%.1f m/s" % ride.slowed)
			var _c5 := _t.check(what + "the load breaks on it", ride.inside <= 1, "%d ticks inside" % ride.inside)
		var _c6 := _t.check("%d Hz: in at least one dash they meet" % hz, met > 0, "%d of %d" % [met, DELAYS_S.size()])
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())
