extends SceneTree

# Rolls the ball in a ring round a yard pack and tells every meeting with a machine.
const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const RING_M := 9.0
var ROUND_S := 60.0
var PACE := 14.0
var _hurt := 0.0
var _hits := 0
var _by := {}
var _start := 0.0
var _glanced_by := {}
var _rams := 0
var _taken := 0.0
var _glances := 0
var _starts := 0

var _game
var _yard
var _t := 0.0
var _meet := {}
var _hp := {}
var _strikes: Array = []


func _initialize() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--pace="):
			PACE = float(word.trim_prefix("--pace="))
		if word.begins_with("--seconds="):
			ROUND_S = float(word.trim_prefix("--seconds="))
		if word.begins_with("--start="):
			_start = deg_to_rad(float(word.trim_prefix("--start=")))
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _state(e) -> String:
	var s: String = str(e.state_name()) if e.has_method("state_name") else "phase%s" % e.get("phase")
	if e.has_method("is_knocked") and e.is_knocked():
		s += "+knocked"
	return s


func _run() -> void:
	while _yard == null:
		await physics_frame
		_yard = Yard.open(_game)
	_game.player.source = Intent.Scripted.new()
	var player = _game.player
	var hz := Engine.physics_ticks_per_second
	_game.events.player_hit.connect(func(amount, source):
		_hits += 1
		_by[source] = int(_by.get(source, 0)) + 1
		_hurt += amount
		print("RT HIT %.2f by %s %.0f ball %.1f nearest %s" % [_t, source, amount, player.planar_velocity().length(), _near()]))
	_game.events.blow_glanced.connect(func(from):
		_glances += 1
		var who := "nobody near"
		var near := 6.0
		for body in _yard.pack:
			if is_instance_valid(body) and body.global_position.distance_to(from) < near:
				near = body.global_position.distance_to(from)
				who = "%s %s" % [body.kind, _state(body)]
		_glanced_by[who] = int(_glanced_by.get(who, 0)) + 1
		print("RT GLANCE %.2f a blow by %s, ball %.1f m/s" % [_t, who, player.planar_velocity().length()]))
	_game.events.enemy_killed.connect(func(kind, at, _scrap): print("RT KILL %.2f %s ball %.1f last %s" % [_t, kind, player.planar_velocity().length(), _strikes.slice(-3)]))
	_game.events.enemy_struck.connect(func(e, kind, force):
		if kind in ["ram", "stomp", "slam"]:
			_rams += 1
		if e != null and is_instance_valid(e):
			var way: Vector3 = e.global_position - player.ball_position()
			way.y = 0.0
			var v: Vector3 = player.planar_velocity()
			var line := "%s#%d %s f%.1f d%.1f ahead%.2f %s hp%.0f" % [e.kind, _yard.pack.find(e), kind, force, way.length(), v.normalized().dot(way.normalized()), _state(e), e.hp]
			_strikes.append("%.2f %s" % [_t, line])
			print("RT STRIKE %.2f %s" % [_t, line]))
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(99999.0)
	for body in _yard.pack:
		if body.has_signal("attack_phase"):
			body.attack_phase.connect(func(facts):
				if facts.phase == body.PHASE_WINDUP:
					_starts += 1)
	var mid: Vector2 = YardMap.MIDDLE
	player.reset_to(_game.ctx.terrain.drop_point(mid.x + cos(_start) * RING_M, mid.y + sin(_start) * RING_M, 1.0))
	for i in hz:
		await physics_frame
	var sums := {}
	_hits = 0
	_by = {}
	_glanced_by = {}
	_rams = 0
	_hurt = 0.0
	_glances = 0
	_starts = 0
	var speed_sum := 0.0
	var left := {}
	var deaths := []
	for n in _yard.pack.size():
		left[n] = float(_yard.pack[n].hp)
	var air := 0
	var high := 0.0
	for i in roundi(ROUND_S * hz):
		_t = float(i) / hz
		var out: Vector3 = player.ball_position() - Vector3(mid.x, 0.0, mid.y)
		out.y = 0.0
		var way := (out.normalized().cross(Vector3.UP) - out.normalized() * clampf((out.length() - RING_M) * 0.2, -0.7, 0.7)).normalized() * PACE
		var fast := minf(PACE, player.planar_velocity().length() + 12.0 / hz) if not OS.get_cmdline_user_args().has("--forced") else PACE
		player.set_velocity_now(Vector3(way.x, 0.0, way.z).normalized() * fast + Vector3.UP * player.state.velocity.y)
		await physics_frame
		speed_sum += player.planar_velocity().length()
		air += int(not player.state.grounded)
		var at: Vector3 = player.ball_position()
		high = maxf(high, at.y - _game.ctx.terrain.height(at.x, at.z))
		for n in left.keys():
			var body = _yard.pack[n]
			var now: float = 0.0 if not is_instance_valid(body) or body.is_dead() else float(body.hp)
			_taken += maxf(0.0, left[n] - now)
			left[n] = now
			if now <= 0.0:
				left.erase(n)
				deaths.append(snappedf(_t, 0.1))
		for n in _yard.pack.size():
			var e = _yard.pack[n]
			if not is_instance_valid(e) or e.is_dead():
				if _meet.has(n):
					print("RT MEET END %.2f #%d dead" % [_t, n])
					_meet.erase(n)
				continue
			var off: Vector3 = e.global_position - player.ball_position()
			var flat := Vector2(off.x, off.z).length()
			var from_mid := Vector2(e.global_position.x - mid.x, e.global_position.z - mid.y).length()
			var s: Dictionary = sums.get_or_add(n, {"kind": e.kind, "n": 0, "mid": 0.0, "near": 0, "states": {}, "hp0": e.hp})
			s.n += 1
			s.mid += from_mid
			s.near += int(absf(from_mid - RING_M) < 2.0)
			var st := _state(e)
			s.states[st] = int(s.states.get(st, 0)) + 1
			s.hp = e.hp
			var touch: bool = player.touches(e)
			if touch or flat < float(e.radius) + 1.0 + 0.4:
				if not _meet.has(n):
					_meet[n] = {"at": _t, "state": st, "hp": e.hp, "min": flat, "touch": touch, "through": false, "ahead": player.planar_velocity().normalized().dot(Vector3(off.x, 0.0, off.z).normalized())}
				var m: Dictionary = _meet[n]
				m.min = minf(m.min, flat)
				m.touch = m.touch or touch
				m.through = m.through or player.exceptions.holding(e)
			elif _meet.has(n):
				var m: Dictionary = _meet[n]
				print("RT MEET %.2f-%.2f %s#%d state %s>%s ahead %.2f closest %.2f touch %s through %s hp %.0f>%.0f" % [m.at, _t, e.kind, n, m.state, st, m.ahead, m.min, m.touch, m.through, m.hp, e.hp])
				_meet.erase(n)
	for n in sums:
		var s: Dictionary = sums[n]
		print("RT SUM #%d %s hp %.0f>%.0f lived %.1f s, from the middle %.1f m, on the course %d%%, %s" % [n, s.kind, s.hp0, s.hp, float(s.n) / hz, s.mid / s.n, 100 * s.near / s.n, s.states])
	var alive := 0.0
	for n in sums:
		alive += float(sums[n].n) / hz
	print("RING | pace %.0f | hits %d %s | health %.1f | glances %d %s | attacks %d, %.2f a machine and second | beaten %d of %d at %s s | rams %d, took %.0f | machine seconds %.0f | ball %.1f m/s on average | in the air %d%%, at most %.1f m up" % [PACE, _hits, _by, _hurt, _glances, _glanced_by, _starts, _starts / maxf(alive, 1.0),
		_yard.pack.filter(func(e): return not is_instance_valid(e) or e.is_dead()).size(), _yard.pack.size(), deaths, _rams, _taken, alive, speed_sum / (ROUND_S * hz), roundi(100.0 * air / (ROUND_S * hz)), high])
	quit(0)


func _near() -> String:
	var out := []
	for n in _yard.pack.size():
		var e = _yard.pack[n]
		if is_instance_valid(e) and not e.is_dead():
			out.append("%s#%d %.1fm %s" % [e.kind, n, (e.global_position - _game.player.ball_position()).length(), _state(e)])
	return str(out)
