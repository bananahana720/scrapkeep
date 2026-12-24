extends SceneTree

# Rolls the ball in a ring round a yard pack and tells every meeting with a machine.
const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const RING_M := 9.0
const ROUND_S := 60.0
var PACE := 14.0
var MIND := "res://src/combat/pack_mind.gd" if ResourceLoader.exists("res://src/combat/pack_mind.gd") else ""

var _game
var _yard
var _t := 0.0
var _meet := {}
var _hp := {}
var _strikes: Array = []


func _initialize() -> void:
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
	_game.events.player_hit.connect(func(amount, source): print("RT HIT %.2f by %s %.0f ball %.1f nearest %s" % [_t, source, amount, player.planar_velocity().length(), _near()]))
	_game.events.enemy_killed.connect(func(kind, at, _scrap): print("RT KILL %.2f %s ball %.1f last %s" % [_t, kind, player.planar_velocity().length(), _strikes.slice(-3)]))
	_game.events.enemy_struck.connect(func(e, kind, force):
		if e != null and is_instance_valid(e):
			var way: Vector3 = e.global_position - player.ball_position()
			way.y = 0.0
			var v: Vector3 = player.planar_velocity()
			var line := "%s#%d %s f%.1f d%.1f ahead%.2f %s hp%.0f" % [e.kind, _yard.pack.find(e), kind, force, way.length(), v.normalized().dot(way.normalized()), _state(e), e.hp]
			_strikes.append("%.2f %s" % [_t, line])
			print("RT STRIKE %.2f %s" % [_t, line]))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pace="):
			PACE = float(arg.trim_prefix("--pace="))
	_game.events.near_miss.connect(func(kind, _at): print("RT MISS %.2f %s" % [_t, kind]))
	while _yard.pack.is_empty():
		await physics_frame
	# Machines a ram neither finishes nor breaks, so that the pack fights for the whole minute.
	for e in _yard.pack:
		e.set_meta("pack_lead", true)
		e.max_hp = 1000000.0
		e.hp = 1000000.0
	_game.run.set_max_hp(99999.0)
	var mid: Vector2 = YardMap.MIDDLE
	player.reset_to(_game.ctx.terrain.drop_point(mid.x + RING_M, mid.y, 1.0))
	for i in hz:
		await physics_frame
	var sums := {}
	for i in roundi(ROUND_S * hz):
		_t = float(i) / hz
		var out: Vector3 = player.ball_position() - Vector3(mid.x, 0.0, mid.y)
		out.y = 0.0
		var way := (out.normalized().cross(Vector3.UP) - out.normalized() * clampf((out.length() - RING_M) * 0.2, -0.7, 0.7)).normalized() * PACE
		var fast := minf(PACE, player.planar_velocity().length() + 12.0 / hz) if not OS.get_cmdline_user_args().has("--forced") else PACE
		player.set_velocity_now(Vector3(way.x, 0.0, way.z).normalized() * fast + Vector3.UP * player.state.velocity.y)
		await physics_frame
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
			if e.kind == "chaser" and st == "chase" and MIND != "":
				var why := _why(e, player)
				var w: Dictionary = s.get_or_add("why", {})
				w[why] = int(w.get(why, 0)) + 1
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
	for n in sums:
		if sums[n].has("why"):
			print("RT WHY #%d %s" % [n, sums[n].why])
	quit(0)


# What keeps a chaser that only walks from starting its blow, in the order it is asked.
func _why(e, player) -> String:
	var Book = load("res://src/combat/landing_book.gd")
	var Budget = load("res://src/combat/attack_budget.gd")
	var M = load(MIND)
	if e._rest > 0.0 and not Book.stopped():
		return "rests"
	var aim: Vector3 = e.strike_point() - e.global_position
	if aim.length() >= e.LUNGE_RANGE:
		return "aim out of reach (ball %s)" % ("in reach" if (player.ball_position() - e.global_position).length() < e.LUNGE_RANGE else "out")
	if Book.slow():
		return "slow ball"
	if not Budget._room(e):
		return "two marks out"
	var pack := int(e.get_meta(Budget.PACK_META, -1))
	var mind: Dictionary = M._mind(pack)
	if Book.now() < float(mind.free_from):
		return "a blow was stopped"
	if M._lets_by(mind, e, pack, player):
		return "lets the ball by"
	if M._taken(mind, e, player):
		var by = instance_from_id(mind.holder)
		return "turn of %s mark %s" % [by.kind, by.telegraph() != null]
	if not M._is_opener(mind, e, pack, player):
		return "another opens"
	return "bids"


func _near() -> String:
	var out := []
	for n in _yard.pack.size():
		var e = _yard.pack[n]
		if is_instance_valid(e) and not e.is_dead():
			out.append("%s#%d %.1fm %s" % [e.kind, n, (e.global_position - _game.player.ball_position()).length(), _state(e)])
	return str(out)
