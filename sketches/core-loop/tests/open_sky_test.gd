extends SceneTree

# A park with an air row (park_islands) gives every ball a sail and throws it back out of the net.
#   - a ball that never touches Space rolls off the first deck, is thrown, and stands on the next one;
#   - wherever it falls, the net throws it once, onto a deck, gives it its speed back there, and never sets its place;
#   - a ball that flies past the side of a deck is thrown onto it, not along it;
#   - the sail opens for a pilot with no glide of their own, and stays open while it rises;
#   - Kest climbs higher on a held sail than a pilot without a glide;
#   - Space lets go of a cable, and so does a wall across it;
#   - a machine under the net is gone;
#   - 60, 90 and 120 Hz give the same flight.
# Each rate runs in its own child with isolated saves.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Augments := preload("res://src/movement/augments.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const Intent := preload("res://src/movement/intent.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const TICK := 0.0125
const STAGE := 5
const NEXT_DECK := Rect2(-70.0, -514.0, 140.0, 130.0)
const LIP := Vector3(0.0, 102.5, -640.0)
const ROUND_DECK := Vector2(0.0, 520.0)
const ROUND_DECK_M := 206.0

var _t := T.new("open_sky_test")
var _g
var _hz := 0
var _out := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
	if _hz == 0:
		_compare.call_deferred()
	else:
		_fly.call_deferred()


func _compare() -> void:
	_tram_keeps_a_wish()
	var base := OS.get_user_data_dir().path_join("open-sky-%d" % OS.get_process_id())
	var jobs := RATES.map(func(hz: int) -> Dictionary:
		return {"script": "res://tests/open_sky_test.gd", "home": base.path_join(str(hz)), "args": ["--hz=%d" % hz]})
	var seen := []
	for result: Dictionary in ChildRuns.run(jobs, 240.0):
		var numbers := {}
		for line in String(result["log"]).split("\n"):
			if line.begins_with("OPEN_SKY "):
				numbers = JSON.parse_string(line.trim_prefix("OPEN_SKY "))
			elif "-> FAIL" in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("%d Hz child" % RATES[seen.size()], result["code"] == 0 and not result["timed_out"] and not numbers.is_empty(), str(numbers))
		seen.append(numbers)
	ChildRuns.remove_tree(base)
	if seen.all(func(n: Dictionary) -> bool: return not n.is_empty()):
		for key: String in seen[1]:
			var mid := float(seen[1][key])
			for i in [0, 2]:
				_t.near("%s at %d Hz against 90 Hz" % [key, RATES[i]], float(seen[i][key]), mid, maxf(1.5, absf(mid) * 0.06))
	quit(_t.verdict())


func _tram_keeps_a_wish() -> void:
	var ride = RideRail.line("tram", Vector3.ZERO, Vector3(0.0, 0.0, 200.0), 25.0, 25.0)
	var clock := 0.0
	while ride.step(0.01) != null and clock < 2.0:
		clock += 0.01
		if absf(clock - 0.1) < 0.005:
			ride.let_go()
	_t.check("a tram lets go as soon as it may after an early press", absf(clock - RideRail.HOLD_ON_S) < 0.03, "%.2f s" % clock)
	var stood = RideRail.line("tram", Vector3.ZERO, Vector3(0.0, 0.0, 200.0), 0.0, 0.0)
	_t.check("a tram that stands still lets go at once", stood.jammed(Vector3.ZERO))


func _fly() -> void:
	seed(1)
	Engine.physics_ticks_per_second = _hz
	StageLocks.active = false
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 240:
		await physics_frame
	_g.run.set_max_hp(99999.0)
	await _never_touches_space()
	await _thrown_once()
	await _sails()
	await _lets_go()
	await _loses_the_fallen()
	await _passes_a_deck()
	await _leaves_the_sky()
	print("OPEN_SKY " + JSON.stringify(_out))
	quit(_t.verdict())


func _start(at: Vector3, velocity: Vector3) -> void:
	_g.world.ride = null
	_g.player.source.hold = {"move": Vector2(0, 1)}
	_g.player.reset_to(at, velocity)
	_g.camera.snap(Vector3(velocity.x, 0.0, velocity.z).normalized())


func _ball() -> Vector3:
	return _g.player.ball_position()


func _speed() -> Vector3:
	return _g.player.state.velocity


func _never_touches_space() -> void:
	_start(LIP, Vector3(0.0, 0.0, 14.0))
	var low := INF
	var arrived := false
	var frames := 0
	while frames < 16 * _hz and not arrived:
		await physics_frame
		frames += 1
		low = minf(low, _ball().y)
		arrived = _g.player.state.grounded and NEXT_DECK.has_point(Vector2(_ball().x, _ball().z))
	_t.check("a ball that never touches Space stands on the next deck", arrived, str(_ball()))
	_t.check("it fell into the net on the way", low < 30.0 and low > 8.0, "lowest %.1f" % low)
	_out["no_space_seconds"] = float(frames) / _hz
	_out["no_space_lowest_y"] = low


# Wherever a ball falls, the net throws it once, onto a deck, and after a second there it has its speed back.
func _thrown_once() -> void:
	await _lands("far from any cliff", Vector3(200.0, 60.0, -640.0), Vector3(6.0, 0.0, 34.0))
	await _lands("with every deck behind it", Vector3(110.0, 60.0, -690.0), Vector3(40.0, 0.0, 0.0))
	await _lands("close under the next deck", Vector3(30.0, 60.0, -595.0), Vector3(0.0, 0.0, 34.0))
	await _lands("against the cliff of the next deck", Vector3(30.0, 60.0, -560.0), Vector3(0.0, 0.0, 34.0))
	await _lands("under a high deck", Vector3(0.0, 29.9, -590.0), Vector3(0.0, -40.0, -50.0))


func _lands(where: String, at: Vector3, from: Vector3) -> void:
	_start(at, from)
	_g.player.source.hold = {}
	var net := {"catches": 0, "throws": 0, "brought": 0.0}
	var hear := func(fact: String, _at: Vector3) -> void:
		net["throws"] += int(fact == CatchNet.THROW)
		if fact == CatchNet.CATCH:
			net["catches"] += 1
			net["brought"] = Vector2(_speed().x, _speed().z).length()
	_g.ctx.events.world_fact.connect(hear)
	var last := _ball()
	var jumped := 0.0
	var rolled := 0.0
	var best := 0.0
	var clock := 0.0
	while clock < 12.0 and rolled < 1.2:
		await physics_frame
		clock += 1.0 / _hz
		jumped = maxf(jumped, last.distance_to(_ball()) - _speed().length() * 2.0 / _hz)
		last = _ball()
		if net["throws"] > 0 and (rolled > 0.0 or _g.player.state.grounded) and _ball().y > 40.0:
			rolled += 1.0 / _hz
			best = maxf(best, Vector2(_speed().x, _speed().z).length())
	_g.ctx.events.world_fact.disconnect(hear)
	_t.check("caught %s, a ball stands on a deck after one throw" % where, rolled >= 1.2 and net["throws"] == 1 and net["catches"] == 1, "%s at %s" % [net, _ball()])
	_t.check("caught %s, it has its speed back" % where, best > net["brought"] * 0.93, "%.1f of %.1f m/s" % [best, net["brought"]])
	_t.check("caught %s, the net never moves the ball by hand" % where, jumped <= 0.5, "%.2f m" % jumped)
	# How a ball bounces off a cliff differs a little with the clock, and so does what it brings.
	if at.z < -580.0:
		_out["back " + where] = best


# The sail belongs to a park with open sky, and only while it is played.
func _leaves_the_sky() -> void:
	var kit = _g.player.kit
	_t.check("the sail is there in the park", kit.open_sky)
	_g.flow.show_title()
	await physics_frame
	await physics_frame
	_t.check("the title takes it away", not kit.open_sky)
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	_t.check("the park gives it back", kit.open_sky)
	_g.ctx.calm = false
	_g.run.damage(999999.0, "test")
	await physics_frame
	await physics_frame
	_t.check("and so does a death take it away", not _g.flow.in_stage() and not kit.open_sky)


func _passes_a_deck() -> void:
	for x: float in [232.0, -232.0]:
		_start(Vector3(x, 60.0, 340.0), Vector3(0.0, 0.0, 45.0))
		var throws := 0
		var under := false
		var stands := false
		var frames := 0
		while frames < 16 * _hz and not stands:
			await physics_frame
			frames += 1
			throws += int(_ball().y < 30.0 and not under)
			under = _ball().y < 30.0
			stands = _g.player.state.grounded and Vector2(_ball().x, _ball().z).distance_to(ROUND_DECK) < ROUND_DECK_M
		_t.check("a ball passing the bowl at x %d stands in it after one throw" % x, stands and throws == 1, "%d throws, %s" % [throws, _ball()])
		_out["passing_seconds_%d" % x] = float(frames) / _hz


# How far a held sail carries, and how high a throw takes it, for a pilot with and without a glide.
func _sails() -> void:
	_t.eq("this pilot has no glide of their own", _g.player.kit.on("glide"), false)
	var plain := await _sail()
	_t.check("a held Space opens a sail", plain.gliding > 0.5, str(plain))
	_t.check("it stays open while the ball rises", plain.rising > 0.1, str(plain))
	_t.check("it sinks slower than a fall", plain.y > 60.0, str(plain))
	_g.player.kit.set_on("glide", true)
	var own := await _sail()
	# The same pilot in a park whose air holds no sail.
	var air: Dictionary = _g.ctx.terrain.map().air()
	air["sail"] = false
	var elsewhere := await _sail()
	air["sail"] = true
	_g.player.kit.set_on("glide", false)
	_t.check("away from open sky that glide ends when the ball rises", elsewhere.gliding > 0.5 and elsewhere.rising < 0.05, str(elsewhere))
	_t.check("a pilot who brings a glide climbs higher on it", own.top > plain.top + 4.0, "%.1f against %.1f" % [own.top, plain.top])
	_out["sail_y"] = plain.y
	_out["sail_z"] = plain.z
	_out["sail_top"] = plain.top
	_out["own_sail_top"] = own.top


func _sail() -> Dictionary:
	_start(Vector3(200.0, 90.0, -560.0), Vector3(0.0, 0.0, 24.0))
	_g.player.state.air_actions = 0
	_g.player.source.hold = {"move": Vector2(0, 1), "jump_held": true}
	var top := -INF
	var gliding := 0.0
	var rising := 0.0
	for i in 3 * _hz:
		if i == _hz:
			_g.player.set_velocity_now(_speed() + Vector3.UP * 24.0)
		await physics_frame
		top = maxf(top, _ball().y)
		if _g.player.kit.gliding:
			gliding += 1.0 / _hz
			rising += float(_speed().y > 1.0) / _hz
	return {"y": _ball().y, "z": _ball().z, "top": top, "gliding": gliding, "rising": rising}


func _lets_go() -> void:
	var line: Dictionary = {}
	for row in _g.ctx.terrain.map().contraptions:
		if row["kind"] == "cable" and row["id"] == "tramway":
			line = row
	var from: Vector3 = line["from"]
	_start(from + Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, 20.0))
	for i in _hz:
		await physics_frame
		if _g.world.ride != null and _g.world.ride.time > 0.5:
			break
	_t.check("the ball is on the tram", _g.world.ride != null)
	_g.player.source.press = {"jump_pressed": true}
	await physics_frame
	await physics_frame
	await physics_frame
	_t.check("Space lets go of it", _g.world.ride == null)
	_t.check("and keeps its speed", Vector2(_speed().x, _speed().z).length() > 18.0, str(_speed()))
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(30.0, 30.0, 2.0)
	wall.add_child(box)
	wall.collision_layer = Augments.WORLD_MASK
	wall.position = from.lerp(line["to"], 0.6)
	_g.world.add_child(wall)
	_start(from + Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, 20.0))
	var held := 0.0
	var rode := false
	for i in 4 * _hz:
		await physics_frame
		rode = rode or _g.world.ride != null
		held += float(_g.world.ride != null and _speed().z > 0.0 and _ball().z > wall.position.z - 4.0) / _hz
	wall.free()
	_t.check("a blocked tram lets go of the ball", rode and held < 0.6, "held %.2f s against the wall" % held)


func _loses_the_fallen() -> void:
	_g.ctx.calm = false
	_start(Vector3(0.0, 82.0, -440.0), Vector3.ZERO)
	await _pays_for_a_fall("falls beside the player's deck", Vector3(0.0, 20.0, -560.0), true)
	_start(Vector3(0.0, 300.0, -560.0), Vector3.ZERO)
	await _pays_for_a_fall("falls while the player is in the air", Vector3(0.0, 20.0, -590.0), false)
	_g.ctx.calm = true


# Its scrap lies on a deck, and one near the player where the player stands on it.
func _pays_for_a_fall(how: String, at: Vector3, near: bool) -> void:
	_g.build.scrap.clear()
	var enemy = _g.ctx.spawner.spawn_enemy("line_cutter", at)
	_g.ctx.calm = true
	for i in _hz:
		await physics_frame
	_g.ctx.calm = false
	_t.check("a machine that %s is gone" % how, not is_instance_valid(enemy) or enemy.is_dead())
	var pieces: Array[Vector3] = _g.build.scrap.resting_places()
	_t.check("a machine that %s leaves scrap or has paid it" % how, not pieces.is_empty(), str(pieces.size()))
	var sky: float = _g.ctx.terrain.map().sky_below()
	var lost := []
	for spot in pieces:
		if _g.ctx.terrain.height(spot.x, spot.z) < sky or spot.y < sky or (near and spot.distance_to(_ball()) > 60.0):
			lost.append(spot)
	_t.check("and all of it lies where a player can roll", lost.is_empty(), str(lost))