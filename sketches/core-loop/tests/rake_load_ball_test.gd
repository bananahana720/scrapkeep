extends SceneTree
# smoke: fixed-fps=90 timeout=300s

# The Dam's rake drops its scrap and the ball dashes under it, in the real game at 60, 90 and 120 Hz. The engine is broken, the ball
# waits 12.5 m from the landing place, comes to 8 m, the machine on the magnet is killed, and the ball dashes at once or a little later:
#   it loses no hit points, is not pushed into the ground and is not slowed;
#   the load is never inside it for more than the tick in which they meet, and in at least one dash they do meet.
# Planted fault, which must fail: "plant_hurt" lets the landing cost hit points.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CanalRake := preload("res://src/world/canal_rake.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const ENGINE := "activity_camp_domes_camp"
const OFF_M := 12.5
# The load is on the ground a quarter of a second after it is let go, so the dash that meets it starts closer.
const DASH_FROM_M := 8.0
const DELAYS_S: Array[float] = [0.0, 0.05, 0.12]
const WATCH_S := 2.5
const SLOWED_MPS := 3.0

var _t := preload("res://tests/support/t.gd").new("rake_load_ball_test")
var _game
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
	_game.ctx.given.begin()
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	while not _game.world.activities.is_built():
		await physics_frame
	_game.ctx.calm = true
	await _ticks(Engine.physics_ticks_per_second / 2)


func _gap(rake: CanalRake, ball: Vector3) -> float:
	var off := ball - rake.scrap_point()
	return off.distance_to(off.clamp(CanalRake.LOAD_M * -0.5, CanalRake.LOAD_M * 0.5))


func _stand_off(rake: CanalRake, off_m: float) -> void:
	var land := rake.load_point()
	var z := land.z - off_m
	_game.camera.snap(Vector3.BACK)
	_game.player.reset_to(Vector3(land.x, _game.ctx.terrain.height(land.x, z) + Tuning.RADIUS, z))


func _dash_under(hz: int, delay: float) -> Dictionary:
	await _fresh()
	var rake := _rake()
	var pieces = _game.ctx.destructibles
	_stand_off(rake, OFF_M)
	await _ticks(hz)
	pieces.hit_piece(ENGINE, "damage", INF, pieces.bounds_of(ENGINE).get_center(), Vector3.DOWN, 0.0)
	await _ticks(hz * 4)
	_stand_off(rake, DASH_FROM_M)
	await _ticks(2)
	_dashes = 0
	_landed = 0
	_hits = []
	var out := {"fell": false, "met": false, "inside": 0, "lowest": INF, "slowed": 0.0, "hp": _game.run.hp}
	rake.machine().body().take_damage(99999.0)
	var speed := 0.0
	var gap := INF
	var inside := 0
	for i in int(WATCH_S * hz):
		if i == roundi(delay * hz):
			_game.player.source.hold = {"move": Vector2(0.0, 1.0)}
			_game.player.source.press = {"boost_pressed": true}
		var before := _landed
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var now: float = _game.player.planar_velocity().length()
		out.lowest = minf(out.lowest, ball.y - _game.ctx.terrain.height(ball.x, ball.z))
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
	_game.player.source.hold = {}
	out.hp -= _game.run.hp
	return out


func _on_fact(kind: String, _at: Vector3) -> void:
	if kind == "rake_load_landed":
		_landed += 1
		if _t.plant_active("plant_hurt"):
			_game.run.damage(5.0, "plant")


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.ctx.events.world_fact.connect(_on_fact)
	_game.ctx.events.boosted.connect(func(_way: Vector3) -> void: _dashes += 1)
	_game.ctx.events.player_hit.connect(func(amount: float, source: String) -> void: _hits.append([source, amount]))
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var met := 0
		for delay in DELAYS_S:
			var ride := await _dash_under(hz, delay)
			var what := "%d Hz, dash after %.2f s: " % [hz, delay]
			met += 1 if ride.met else 0
			_t.check(what + "the load falls and the ball dashes", ride.fell and _landed == 1 and _dashes > 0, "%s, %d dashes" % [ride, _dashes])
			_t.check(what + "no harm", ride.hp <= 0.0 and _hits.is_empty(), "%.1f %s" % [ride.hp, _hits])
			_t.check(what + "not pushed into the ground", ride.lowest > Tuning.RADIUS * 0.8, "%.2f m" % ride.lowest)
			_t.check(what + "not slowed", ride.slowed < SLOWED_MPS, "%.1f m/s" % ride.slowed)
			_t.check(what + "the load breaks on it", ride.inside <= 1, "%d ticks inside" % ride.inside)
		_t.check("%d Hz: in at least one dash they meet" % hz, met > 0, "%d of %d" % [met, DELAYS_S.size()])
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())
