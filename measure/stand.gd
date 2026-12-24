extends SceneTree

# Counts what a yard pack does to a ball that stands, crawls or rolls in a ring round the pack's middle.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/zz_blow_count.gd -- --yard=run_down --yard-seed=1

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

var PACES := [0.0, 3.5, 14.0]
const RING_M := 9.0
var ROUND_S := 30.0
const ROUNDS := 1

var _game
var _yard
var _hits := 0
var _lost := 0.0
var _beaten := 0
var _by := {}
var _shots := 0
var _strikes := {}
var _dealt := {}
var _left := {}
var _how := "?"
var _tell := false
var _under := {}
var _under_times := 0
var _under_ticks := 0
var _touch_times := 0
var _up := 0.0
var _up_under := 0.0
var _since_under := 999
var _why := {}
var _shoots := false
var _deaths: Array = []
var _far := 0.0


func _initialize() -> void:
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--paces="):
			PACES = Array(arg.trim_prefix("--paces=").split(",")).map(func(p): return float(p))
		if arg.begins_with("--seconds="):
			ROUND_S = float(arg.trim_prefix("--seconds="))
		_shoots = _shoots or arg == "--shoots"
		_tell = _tell or arg == "--tell"
	while _yard == null:
		await physics_frame
		_yard = Yard.open(_game)
	var source := Intent.Scripted.new()
	_game.player.source = source
	_game.events.player_hit.connect(func(amount, source):
		if amount > 0.0:
			_by[source] = int(_by.get(source, 0)) + 1
		_hits += int(amount > 0.0)
		_lost += amount)
	_game.events.shot_fired.connect(func(_id, _from, _to): _shots += 1)
	_game.events.enemy_struck.connect(func(e, kind, _force):
		if not is_instance_valid(e):
			return
		_strikes[kind] = int(_strikes.get(kind, 0)) + 1
		_how = kind)
	_game.events.enemy_killed.connect(func(_kind, _at, _scrap): _beaten += 1)
	_game.events.enemy_killed.connect(func(kind, _at, _scrap): _deaths.append("%s by %s" % [kind, _how]))
	for pace in PACES:
		source.hold = {"brake_held": true} if pace == 0.0 else {}
		if _shoots:
			source.hold["fire_held"] = true
		for turn in ROUNDS:
			await _round(pace, turn)
	quit(0)


func _round(pace: float, turn: int) -> void:
	var player = _game.player
	var hz := Engine.physics_ticks_per_second
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(99999.0)
	var mid: Vector2 = YardMap.MIDDLE
	# The seed changes nothing for a ball that stands, so each one stands at its own place round the pack.
	var round_the_pack := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--yard-seed="):
			round_the_pack = deg_to_rad(60.0 * (int(arg.trim_prefix("--yard-seed=")) - 1))
	player.reset_to(_game.ctx.terrain.drop_point(mid.x + cos(round_the_pack) * RING_M, mid.y + sin(round_the_pack) * RING_M, 1.0))
	for i in hz:
		await physics_frame
	_hits = 0
	_lost = 0.0
	_beaten = 0
	_by = {}
	_shots = 0
	_strikes = {}
	_dealt = {}
	_left = {}
	_why = {}
	_deaths = []
	_under = {}
	_under_times = 0
	_under_ticks = 0
	_touch_times = 0
	_up = 0.0
	_up_under = 0.0
	_since_under = 999
	_far = 0.0
	var start: Vector3 = player.ball_position()
	var ticks := 0
	var near_ticks := 0
	var near := 0.0
	var went := 0.0
	for i in roundi(ROUND_S * hz):
		if pace > 0.0:
			var out: Vector3 = player.ball_position() - Vector3(mid.x, 0.0, mid.y)
			out.y = 0.0
			var way := (out.normalized().cross(Vector3.UP) - out.normalized() * clampf((out.length() - RING_M) * 0.2, -0.7, 0.7)).normalized() * pace
			# A contact costs the ball what it costs. It picks its pace up again as a player would.
			var now := minf(pace, player.planar_velocity().length() + 12.0 / hz)
			player.set_velocity_now(way.normalized() * now + Vector3.UP * player.state.velocity.y)
		if _shoots:
			var at = _nearest()
			if at != null:
				var to: Vector3 = at.global_position - player.ball_position()
				if i % 30 == 0:
					_game.camera.snap(Vector3(to.x, 0.0, to.z).normalized())
			player.source.hold["fire_held"] = i % 30 < 24
			if i % 30 == 0:
				player.source.press["fire_pressed"] = true
		await physics_frame
		var at_ball: Vector3 = player.ball_position()
		var below := false
		for n in _yard.pack.size():
			var body = _yard.pack[n]
			if not is_instance_valid(body) or body.is_dead():
				_under[n] = false
				continue
			var off: Vector3 = at_ball - body.global_position
			# Under it: the ball's middle is over the body's own round, and the ball rests on or in its top.
			var is_under: bool = Vector2(off.x, off.z).length() < float(body.radius) and off.y > 0.0 and off.y < float(body.half_height) + 1.3
			if is_under and not _under.get(n, false):
				_under_times += 1
				if player.touches(body):
					_touch_times += 1
			_under[n] = is_under
			below = below or is_under
		_under_ticks += int(below)
		_since_under = 0 if below else _since_under + 1
		_up = maxf(_up, player.state.velocity.y)
		if _since_under < hz / 2:
			_up_under = maxf(_up_under, player.state.velocity.y)
		for n in _yard.pack.size():
			var e = _yard.pack[n]
			var left: float = maxf(0.0, float(e.hp)) if is_instance_valid(e) and not e.is_dead() else 0.0
			var had: float = _left.get(n, left)
			if left < had - 0.01:
				_dealt[_how] = snappedf(float(_dealt.get(_how, 0.0)) + had - left, 0.1)
				if _tell:
					print("LOSS %.2f %s %.0f>%.0f by %s, ball %.1f m/s, %.1f m from its place" % [float(i) / hz, _yard.pack[n].kind if is_instance_valid(e) else "machine", had, left, _how, player.planar_velocity().length(), Vector2(player.ball_position().x - start.x, player.ball_position().z - start.z).length()])
			_left[n] = left
		_far = maxf(_far, Vector2(player.ball_position().x - start.x, player.ball_position().z - start.z).length())
		var by = _nearest()
		ticks += 1
		if by != null:
			near_ticks += 1
			near += (by.global_position - player.ball_position()).length()
		went += player.planar_velocity().length() / hz
	print("COUNT %.1f %d hits %d lost %.0f beaten %d of %d mean_mps %.1f by %s" % [pace, turn, _hits, _lost, _beaten, _yard.pack.size(), went / ROUND_S, _by])
	print("MORE %.1f shots %d strikes %s damage %s deaths %s thrown at most %.1f m, nearest machine %.1f m on average" % [pace, _shots, _strikes, _dealt, _deaths, _far, near / maxi(1, near_ticks)])
	print("UNDER %.1f times %d touching at once %d for %.2f s, fastest upward %.1f m/s, with one under it or just after %.1f m/s" % [pace, _under_times, _touch_times, _under_ticks / float(hz), _up, _up_under])
	_yard.pack.clear()
	_game.flow.retry_stage()


func _nearest():
	var best = null
	for e in _yard.pack:
		if is_instance_valid(e) and not e.is_dead() and (best == null or e.global_position.distance_to(_game.player.ball_position()) < best.global_position.distance_to(_game.player.ball_position())):
			best = e
	return best
