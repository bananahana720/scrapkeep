extends SceneTree
# smoke: timeout=360s fixed-fps=90 (the 90 Hz part and the short ones; the others play in twists_*_test.gd)
# The two twists in the parks the player gets (src/world/twists), rolled by a player that takes them and one that does not.
# Short Fuse: the frame takes nothing from a ball that passes beside it; rolling through lights the charge and leaves the
# roll as it was; a beaten machine adds a stick; the slam beats the ring and pays each once per stick; held too long it
# costs hull and half the scrap, and part of that lies ahead; a Warden's fight takes it away for nothing.
# Walking Shots: each blast is marked at least a second ahead; whoever keeps up behind it gets more than whoever trails;
# it is the ball's own only when it leaves the row, and one blast takes all of it; whoever takes open heaps and keeps to
# the middle is never hit, at full speed either; whoever turns away gets and loses nothing.
# PLANT --plant-shove -> [90 Hz: the frame leaves the roll as it was]
# PLANT --plant-refund -> [90 Hz: held too long it tears off half the scrap]
# PLANT --plant-trail -> [90 Hz: keeping up pays more than trailing]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Twists := preload("res://src/world/twists/twists.gd")
const WalkingShots := preload("res://src/world/twists/walking_shots.gd")
const SandboxRoom := preload("res://src/dev/sandbox_room.gd")

const RATES := [60, 90, 120]
const SCRAP := 200

var _t := T.new("twists_test")
var _game
var _twists
var _hz := 90


func _initialize() -> void:
	if not _t.refused:
		_run()


# What this file plays. Its sisters name the rest, so that none of them runs for more than a few minutes.
func parts() -> Array[String]:
	return ["90hz", "half", "warden", "room", "death"]


func _plays(part: String) -> bool:
	return part in parts() and T.plays(part)


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = 23
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_twists = Twists.of(_game.ctx)
	await _stage(1)


func _run() -> void:
	await _boot()
	# A plant that comes alone shows in the 90 Hz part.
	var planted: bool = ["--plant-shove", "--plant-refund", "--plant-trail"].any(T.plant_active)
	for hz: int in RATES:
		if not _plays("%dhz" % hz) and not (planted and hz == 90):
			continue
		_hz = hz
		Engine.physics_ticks_per_second = hz
		await _fuse_refused_and_taken()
		await _fuse_slammed()
		await _fuse_too_late()
		await _shots_rolled()
	_hz = 90
	Engine.physics_ticks_per_second = 90
	if _plays("half"):
		await _half_is_half()
	if _plays("stake"):
		await _at_stake()
	if _plays("hurry"):
		for stage: int in [1, 3]:
			await _stage(stage)
			await _hurried(stage)
		await _stage(1)
	if _plays("warden"):
		await _warden_takes_it_away()
	if _plays("room"):
		await _key_calls_them()
	if _plays("route"):
		await _stand_on_the_route()
	for stage in range(2, _last_stage() + 1):
		if not _plays("park%d" % stage):
			continue
		await _stage(stage)
		await _stands_in(stage)
	if _plays("death"):
		await _stage(1)
		await _dies_in_it()
	quit(_t.verdict())


func _name(words: String) -> String:
	return "%d Hz: %s" % [_hz, words]


func _stage(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _ticks(30)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(s: float) -> void:
	await _ticks(ceili(s * _hz))


func _ball() -> Vector3:
	return _game.player.shown_position()


func _on_floor(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 0.95)


func _hold(way: Vector3) -> void:
	var seen: Basis = _game.player.drive_basis
	_game.player.source.hold = {"move": Vector2(way.dot(seen.x), -way.dot(seen.z)).limit_length(1.0)}


# Rolls from `from` towards `to` with the keys, as a player does. `each` is asked every tick and ends it with true.
func _roll(from: Vector3, way: Vector3, speed: float, seconds: float, each := Callable()) -> PackedVector3Array:
	_game.player.reset_to(_on_floor(from), way * speed)
	var path := PackedVector3Array()
	for i in ceili(seconds * _hz):
		var off := (_ball() - from).dot(way.cross(Vector3.UP))
		_hold((way - way.cross(Vector3.UP) * clampf(off * 0.08, -0.5, 0.5)).normalized())
		await physics_frame
		path.append(_game.player.ball_position())
		if each.is_valid() and each.call():
			break
	_game.player.source.hold = {}
	return path


func _call(id: String) -> Dictionary:
	# Rolling wears the armour by itself, one scrap now and then; here only a twist may take any. The build may turn it on
	# again, so it goes off at each call.
	_game.run.wear_on = false
	_twists.clear()
	var why := "not asked"
	# As with the key: a place too tight for it is left, and the next is tried.
	for from: Dictionary in _starts():
		_game.player.reset_to(_on_floor(from.at), from.way * 14.0)
		await physics_frame
		why = _twists.call_up(id)
		if why == "":
			break
	return {"why": why}


# Along the scrap trail, or from the start towards the goal where a park has none.
func _starts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var map = _game.ctx.terrain.map()
	var points: PackedVector2Array = map.scrap_trail.get("points", PackedVector2Array())
	if points.is_empty():
		points = PackedVector2Array([_flat(map.spawn), _flat(map.beacon)])
	for d in range(0, 1600, 40):
		var here: Dictionary = Twists.OpenGround.along(points, d)
		if not here.is_empty() and _game.ctx.terrain.height(here.at.x, here.at.y) > map.sky_below():
			out.append({"at": Vector3(here.at.x, 0.0, here.at.y), "way": Vector3(here.way.x, 0.0, here.way.y)})
	return out


func _flat(at) -> Vector2:
	return at if at is Vector2 else Vector2(at.x, at.z)


func _spawn(at: Vector3) -> Node3D:
	return _game.ctx.spawner.spawn_enemy("chaser", _on_floor(at))


func _clear_machines() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _ticks(2)


func _apart(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var most := 0.0
	for i in mini(a.size(), b.size()):
		most = maxf(most, a[i].distance_to(b[i]))
	return most


func _fuse_refused_and_taken() -> void:
	var laid: Dictionary = await _call("short_fuse")
	if not _t.check(_name("the frame finds open ground"), laid.why == "", laid.why):
		return
	await _clear_machines()
	var fuse = _twists.fuse
	var plan: Dictionary = fuse.plan()
	var side: Vector3 = plan.way.cross(Vector3.UP)
	var run = _game.run
	_game.ctx.build.scrap.clear()
	var had := [run.hp, run.mass, run.cogs]
	await _roll(plan.at - plan.way * 16.0 + side * 9.0, plan.way, 18.0, 1.6)
	_t.check(_name("passing beside the frame takes and gives nothing"), fuse.state == "offered" and had == [run.hp, run.mass, run.cogs], "%s %s" % [fuse.state, had])
	var through := func() -> PackedVector3Array: return await _roll(plan.at - plan.way * 16.0, plan.way, 18.0, 1.6)
	if T.plant_active("--plant-shove"):
		fuse.taken.connect(func(): _game.player.shove(side * 3.0), CONNECT_ONE_SHOT)
	var with: PackedVector3Array = await through.call()
	_t.check(_name("rolling through lights it"), fuse.state == "lit" and fuse.sticks >= fuse.FIRST_STICKS, "%s, %d sticks" % [fuse.state, fuse.sticks])
	fuse.clear()
	var without: PackedVector3Array = await through.call()
	_t.check(_name("the frame leaves the roll as it was"), _apart(with, without) < 0.05, "%.3f m apart" % _apart(with, without))


func _fuse_slammed() -> void:
	var fuse = _twists.fuse
	var laid: Dictionary = await _call("short_fuse")
	if laid.why != "":
		return
	await _clear_machines()
	var plan: Dictionary = fuse.plan()
	await _roll(plan.at - plan.way * 12.0, plan.way, 16.0, 1.0)
	var extra := _spawn(_ball() + plan.way * 9.0)
	await _ticks(2)
	var left: float = fuse.fuse_left
	_game.ctx.spawner.apply_kit_hit(extra, "sticky", 9999.0, plan.way, {"source": "weapon"})
	await _ticks(2)
	_t.check(_name("a beaten machine adds a stick and fuse"), fuse.sticks == fuse.FIRST_STICKS + 1 and fuse.fuse_left > left, "%d sticks, %.1f after %.1f" % [fuse.sticks, fuse.fuse_left, left])
	_t.check(_name("more sticks burn faster"), fuse.burn_rate() > 1.0, "%.2f" % fuse.burn_rate())
	var near: Array[Node3D] = []
	for k in 3:
		near.append(_spawn(_ball() + plan.way * 9.0 + plan.way.rotated(Vector3.UP, (k - 1) * 0.5 + PI * 0.5) * 7.0))
	var far := _spawn(_ball() - plan.way * 34.0)
	for enemy: Node3D in near + [far]:
		enemy.set_physics_process(false)
	await _ticks(2)
	var out := []
	fuse.went_off.connect(func(sticks: int, beaten: int, cogs: int): out.append([sticks, beaten, cogs]), CONNECT_ONE_SHOT)
	var values := []
	var on_kill := func(_kind: String, _at: Vector3, value: int): values.append(value)
	_game.ctx.events.enemy_killed.connect(on_kill)
	_game.player.source.press = {"jump_pressed": true, "jump_held": true}
	await _seconds(0.3)
	_game.player.source.hold = {"brake_held": true}
	for i in _hz * 2:
		await physics_frame
		if not out.is_empty():
			break
	_game.player.source.hold = {}
	_game.ctx.events.enemy_killed.disconnect(on_kill)
	if not _t.check(_name("hop and slam sets it off"), out.size() == 1, fuse.state):
		return
	_t.check(_name("it beats the machines in the ring and none outside"), out[0][1] == 3 and is_instance_valid(far) and not far.is_dead(), str(out[0]))
	_t.check(_name("each pays once per stick"), out[0][0] >= 3 and out[0][2] == int(out[0][0] * _sum(values) * float(_game.flow.stage_def().kill_scrap)),
		"%s for %s" % [out[0], values])
	await _clear_machines()


func _sum(values: Array) -> int:
	return values.reduce(func(a: int, b: int) -> int: return a + b, 0)


# However much the ball carries, being late takes half, and what lies there afterwards never makes it richer.
func _half_is_half() -> void:
	var run = _game.run
	for had: int in [40, 100, 150, 400]:
		await _call("short_fuse")
		var plan: Dictionary = _twists.fuse.plan()
		await _roll(plan.at - plan.way * 12.0, plan.way, 16.0, 1.0)
		_game.ctx.build.scrap.clear()
		run.hp = run.max_hp
		run.mass = float(had)
		_twists.fuse.fuse_left = 0.001
		await _ticks(1)
		while _twists.fuse.state == "lit":
			await physics_frame
		var lies: int = _game.ctx.build.scrap.recovery_value()
		_t.check("late with %d scrap: half is gone, and less than that lies there" % had, absf(run.mass - had * 0.5) <= 2.5 and lies > 0 and lies <= had * 0.5,
			"%.0f left, %d on the ground" % [run.mass, lies])
	run.hp = run.max_hp


func _fuse_too_late() -> void:
	var fuse = _twists.fuse
	var laid: Dictionary = await _call("short_fuse")
	if laid.why != "":
		return
	await _clear_machines()
	var run = _game.run
	run.add_scrap(SCRAP, _ball())
	var plan: Dictionary = fuse.plan()
	await _roll(plan.at - plan.way * 12.0, plan.way, 16.0, 1.2)
	_t.check(_name("the fuse says how long it has"), fuse.seconds_left() > 10.0 and fuse.seconds_left() < fuse.FUSE_S, "%.1f s" % fuse.seconds_left())
	fuse.fuse_left = 0.4
	_game.ctx.build.scrap.clear()
	var mass: float = run.mass
	var torn := []
	fuse.backfired.connect(func(scrap: int): torn.append(scrap), CONNECT_ONE_SHOT)
	var hits := []
	var on_hit := func(amount: float, _source: String): hits.append(amount)
	_game.ctx.events.player_hit.connect(on_hit)
	for i in _hz:
		await physics_frame
		if not torn.is_empty():
			break
	if T.plant_active("--plant-refund"):
		run.mass = mass
	var half: float = mass * fuse.BACKFIRE_SHARE
	_t.check(_name("held too long it tears off half the scrap"), torn.size() == 1 and absf(run.mass - half) <= 3.0, "%.0f of %.0f left" % [run.mass, mass])
	_t.check(_name("and it hurts once"), hits.size() == 1, str(hits))
	_t.check(_name("part of it lies there to be rolled up"), _game.ctx.build.scrap.recovery_value() > 0, "%d" % _game.ctx.build.scrap.recovery_value())
	_game.ctx.events.player_hit.disconnect(on_hit)
	run.hp = run.max_hp


# Down the row at a speed held by letting go of the key above it: over the heap that lies ahead if one does, else on.
func _ride(speed: float, begin := 0.0, until := Callable()) -> Dictionary:
	var shots = _twists.shots
	var spots: Array = shots.spots()
	var whole: Array = shots.plan()
	var lead: int = shots.NEED.lead
	var row: Array = whole.slice(1)
	var earliest := {}
	var blast := {}
	var clock := 0.0
	var astray := 0.0
	_game.player.reset_to(_on_floor(whole[0].at), whole[0].way * (begin if begin > 0.0 else speed))
	for i in _hz * 18:
		var ball := _ball()
		var next := 0
		while next < row.size() - 1 and (ball - row[next].at).dot(row[next].way) > -1.5:
			next += 1
		var k := next + 1 - lead
		var aim: Vector3 = spots[k].lerp(row[next].at, 0.25) if k >= 0 and shots.went(k) else row[next].at
		var way := Vector3(aim.x - ball.x, 0.0, aim.z - ball.z).normalized()
		if next == row.size() - 1 and (ball - row[next].at).dot(row[next].way) > -1.5:
			way = row[next].way
		var going: Vector3 = _game.player.planar_velocity()
		# What rolls sideways is steered back, and what is too fast coasts.
		var drift := going - way * going.dot(way)
		_hold(way * (1.0 if going.dot(way) < speed else 0.0) - (drift * 0.15).limit_length(0.8))
		await physics_frame
		clock += 1.0 / _hz
		for shot in spots.size():
			if shots.marked(shot):
				var mark: Node3D = shots.mark(shot)
				astray = maxf(astray, mark.global_position.distance_to(spots[shot]))
			if shots.marked(shot) and not earliest.has(shot):
				earliest[shot] = clock
			if shots.went(shot) and not blast.has(shot):
				blast[shot] = clock
		if shots.state != "set" and shots.state != "walking" or until.is_valid() and until.call():
			break
	_game.player.source.hold = {}
	var least := INF
	for k in blast:
		least = minf(least, blast[k] - earliest.get(k, blast[k]))
	return {"lumps": shots.lumps_taken, "cogs": shots.cogs_paid, "hits": shots.times_hit, "warned": least, "went": blast.size(), "astray": astray}


func _shots_rolled() -> void:
	var laid: Dictionary = await _call("walking_shots")
	if not _t.check(_name("the row finds open ground"), laid.why == "", laid.why):
		return
	await _clear_machines()
	var plan: Array[Dictionary] = _twists.shots.plan()
	var row := plan.slice(_twists.shots.NEED.lead)
	_twists.shots.lay(plan)
	var had := [_game.run.hp, _game.run.mass]
	var close: Dictionary = await _ride(17.0)
	_twists.shots.lay(plan)
	var trails: Dictionary = await _ride(17.0 if T.plant_active("--plant-trail") else 11.0)
	print("twists_test %d Hz: keeping up %s, trailing %s" % [_hz, close, trails])
	_t.check(_name("all charges go off"), close.went == row.size() and trails.went == row.size(), "%d and %d" % [close.went, trails.went])
	_t.check(_name("each blast is marked a second ahead"), close.warned > 1.0, "%.2f s" % close.warned)
	_t.check(_name("and the mark lies where it lands"), close.astray < 0.5, "%.2f m off" % close.astray)
	_t.check(_name("keeping up pays more than trailing"), close.cogs > trails.cogs * 1.3, "%d and %d cogs" % [close.cogs, trails.cogs])
	_t.check(_name("whoever stays behind the blasts is not hit"), close.hits == 0 and trails.hits == 0, "%d and %d" % [close.hits, trails.hits])
	_twists.shots.lay(plan)
	var cogs: int = _game.run.cogs
	var away: Vector3 = row[0].way.cross(Vector3.UP)
	await _roll(row[0].at - row[0].way * 20.0 + away * 4.0, away, 14.0, 9.0)
	_t.check(_name("whoever turns away gets and loses nothing"), _twists.shots.times_hit == 0 and _twists.shots.at_stake == 0 and _game.run.cogs == cogs, "%d hits" % _twists.shots.times_hit)
	_twists.shots.lay(plan)
	var there := _spawn(_twists.shots.spots()[2])
	there.set_physics_process(false)
	await _roll(row[0].at - row[0].way * 40.0, row[0].way, 14.0, 5.5)
	_t.check(_name("a machine in a blast is beaten"), not is_instance_valid(there) or there.is_dead(), "still there")
	_twists.clear()
	await _clear_machines()
	_game.run.hp = _game.run.max_hp


# Every key held from the first metre on: whoever takes only open heaps, and the middle between them, is never caught.
func _hurried(stage: int) -> void:
	for begin: float in [14.0, 20.0, 26.0]:
		var laid: Dictionary = await _call("walking_shots")
		_game.run.hp = _game.run.max_hp
		var rode: Dictionary = await _ride(INF, begin)
		_t.check("park %d, full speed from %.0f m/s: no blast catches it" % [stage, begin], laid.why == "" and rode.went >= WalkingShots.LEAST and rode.hits == 0, str(rode))


func _at_stake() -> void:
	var shots = _twists.shots
	await _call("walking_shots")
	var row: Array[Dictionary] = shots.plan().slice(shots.NEED.lead)
	var had: int = _game.run.cogs
	await _ride(17.0, 0.0, func() -> bool: return shots.at_stake >= 20)
	var held: int = shots.at_stake
	_t.check("what is taken hangs on the ball first", held >= 20 and _game.run.cogs == had, "%d held" % held)
	var side: Vector3 = row[0].way.cross(Vector3.UP)
	_game.player.reset_to(_on_floor(row[1].at + side * 18.0), side * 6.0)
	await _ticks(3)
	_t.check("leaving the row makes it the ball's own", shots.at_stake == 0 and _game.run.cogs == had + held, "%d more" % (_game.run.cogs - had))
	await _call("walking_shots")
	await _ride(17.0, 0.0, func() -> bool: return shots.at_stake >= 10)
	held = shots.at_stake
	for i in _hz * 6:
		for k in shots.spots().size():
			if shots.marked(k):
				_game.player.reset_to(_on_floor(shots.spots()[k]))
				break
		await physics_frame
		if shots.times_hit > 0:
			break
	_t.check("a blast that catches the ball takes all of it", held >= 10 and shots.times_hit == 1 and shots.at_stake == 0 and shots.cogs_paid == 0, "%d held, %d hits, %d hanging, %d paid" % [held, shots.times_hit, shots.at_stake, shots.cogs_paid])
	_twists.clear()
	_game.run.hp = _game.run.max_hp


func _dies_in_it() -> void:
	var shots = _twists.shots
	await _call("walking_shots")
	await _ride(17.0, 0.0, func() -> bool: return shots.marked(1))
	_game.run.mass = 0.0
	_game.run.hp = 1.0
	for i in _hz * 6:
		for k in shots.spots().size():
			if shots.marked(k):
				_game.player.reset_to(_on_floor(shots.spots()[k]))
				break
		await physics_frame
		if not _game.run.alive():
			break
	_t.check("a blast that ends the run takes the row away", not _game.run.alive() and shots.state == "", shots.state)


func _warden_takes_it_away() -> void:
	var laid: Dictionary = await _call("short_fuse")
	var plan: Dictionary = _twists.fuse.plan()
	await _roll(plan.at - plan.way * 12.0, plan.way, 16.0, 1.2)
	var was: String = _twists.fuse.state
	var mass: float = _game.run.mass
	_game.ctx.events.warden_engaged.emit(1)
	_t.check("a Warden's fight takes the charge away for nothing", laid.why == "" and was == "lit" and _twists.fuse.state == "" and _game.run.mass == mass, was)
	await _call("short_fuse")
	plan = _twists.fuse.plan()
	await _roll(plan.at - plan.way * 12.0, plan.way, 16.0, 1.2)
	was = _twists.fuse.state
	await _stage(2)
	_t.check("the next park takes it away, too", was == "lit" and _twists.fuse.state == "", _twists.fuse.state)


func _stands_in(stage: int) -> void:
	for id: String in ["short_fuse", "walking_shots"]:
		var laid: Dictionary = await _call(id)
		_t.check("park %d has room for %s" % [stage, id], laid.why == "", laid.why)
	if _twists.shots.state == "set":
		var plan: Array[Dictionary] = _twists.shots.plan()
		var rode: Dictionary = await _ride(17.0)
		_t.check("park %d: the row pays whoever keeps up" % stage, rode.went == plan.size() - _twists.shots.NEED.lead and rode.went >= WalkingShots.LEAST and rode.lumps > 0, str(rode))
		_t.check("park %d: and hits nobody who does" % stage, rode.hits == 0, "%s from %s" % [rode, plan[0].at])
	_twists.clear()


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await _ticks(3)


# The test room's own keys, in an ordinary park: F9 opens it, F7 goes on to the next, F11 calls the twist up.
func _key_calls_them() -> void:
	var room = SandboxRoom.hook(_game)
	await _press(KEY_F9)
	for id: String in ["short_fuse", "walking_shots"]:
		for i in room.entries.size():
			if room.entry().get("twist") == id:
				break
			await _press(KEY_F7)
		var twist = _twists.fuse if id == "short_fuse" else _twists.shots
		for from: Dictionary in _starts():
			_game.player.reset_to(_on_floor(from.at), from.way * 14.0)
			await _press(KEY_F11)
			await _ticks(12)
			if twist.state != "":
				break
		_t.check("F11 calls up %s" % id, twist.state != "", room.entry().title)
		await _press(KEY_F2)
		_t.check("switched off, %s is gone" % id, twist.state == "", twist.state)
	room.queue_free()


# As in a run that was started to have them on the way.
func _stand_on_the_route() -> void:
	for stage in range(1, _last_stage() + 1):
		await _stage(stage)
		_twists.lay_out()
		var trail: Dictionary = _game.ctx.terrain.scrap_trail(stage)
		if trail.is_empty():
			var starts := _starts()
			for i in _hz * 70:
				if i % _hz == 0:
					var from: Dictionary = starts[(i / _hz) % starts.size()]
					_game.player.reset_to(_on_floor(from.at), from.way * 14.0)
				await physics_frame
				if _twists.shots.state != "":
					break
		_t.check("park %d: both stand on the way" % stage, _twists.fuse.state != "" and _twists.shots.state != "",
			"%s, %s, trail %s" % [_twists.fuse.state, _twists.shots.state, not trail.is_empty()])
	_twists.clear()
	_twists.set_physics_process(false)


func _last_stage() -> int:
	var stage := 1
	while not _game.ctx.stages.is_last(stage):
		stage += 1
	return stage
