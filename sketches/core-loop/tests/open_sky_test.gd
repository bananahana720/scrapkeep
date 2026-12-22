extends SceneTree

# A park with an air row (park_islands) gives every ball a sail and throws it back out of the net.
#   - a ball that never touches Space rolls off the first deck, is thrown, and stands on the next one;
#   - far from any cliff the net leaves the ball as fast as a free fall would, and nothing sets its place;
#   - a fast ball that falls short, close under the next deck, clears the edge and has its speed back;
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
const LIP := Vector3(0.0, 100.6, -640.0)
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
	_decks_behind(CatchNet)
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


# One deck somewhere behind a ball, 300 times over. No push may point against the ball's own way.
func _decks_behind(net_script: GDScript) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var against := 0
	for k in 300:
		var deck := Vector2.from_angle(rng.randf_range(PI, TAU)) * rng.randf_range(110.0, 250.0)
		var heights := func(points: PackedVector2Array) -> PackedFloat64Array:
			var out := PackedFloat64Array()
			for p in points:
				out.append(75.0 if p.distance_to(deck) < 45.0 else 0.0)
			return out
		var net = net_script.new({"net_y": 30.0, "throw_up": 60.0, "throw_out": 24.0}, 50.0, heights)
		var ball := Vector3(0.0, 29.0, 0.0)
		var velocity := Vector3(0.0, -40.0, rng.randf_range(8.0, 55.0))
		var looks := Vector3.BACK.rotated(Vector3.UP, rng.randf() * TAU)
		var pushed := false
		var clock := 0.0
		while clock < 2.0:
			clock += TICK
			var push: Vector3 = net.step(TICK, ball, velocity, looks)
			pushed = pushed or push.z < -0.01
			velocity += (push + Vector3.DOWN * 50.0) * TICK
			ball += velocity * TICK
		against += int(pushed)
	_t.check("the net never pushes a ball back toward a deck behind it", against == 0, "%d of 300" % against)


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
	await _keeps_its_way()
	await _leaves_every_deck_behind()
	await _clears_the_cliff()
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


func _keeps_its_way() -> void:
	await _against_a_free_fall(Vector3(200.0, 60.0, -640.0), Vector3(6.0, 0.0, 34.0), "the net")


# Every deck is behind this ball. The net swings it round to one of them and never pushes against its way.
func _leaves_every_deck_behind() -> void:
	for speed: float in [12.0, 40.0]:
		await _against_a_free_fall(Vector3(110.0, 60.0, -690.0), Vector3(speed, 0.0, 0.0), "with every deck behind a ball at %d m/s, the net" % speed)


func _against_a_free_fall(at: Vector3, from: Vector3, who: String) -> void:
	var way := from.normalized()
	var free := []
	_start(Vector3(at.x, 300.0, at.z), from)
	for i in int(3.2 * _hz):
		await physics_frame
		free.append(_speed().dot(way))
	_start(at, from)
	var taken := -INF
	var last := _ball()
	var jumped := 0.0
	var thrown := 0.0
	for i in free.size():
		await physics_frame
		taken = maxf(taken, free[i] - _speed().dot(way))
		jumped = maxf(jumped, last.distance_to(_ball()) - _speed().length() * 2.0 / _hz)
		thrown = maxf(thrown, _speed().y)
		last = _ball()
	_t.check("%s never takes speed off the ball's own way" % who, taken < 0.3, "%.2f less than a free fall" % taken)
	_t.check("%s never moves the ball by hand" % who, jumped <= 0.5, "%.2f m" % jumped)
	var own_number := float(_g.ctx.terrain.map().air()["throw_up"])
	_t.check("%s throws with the park's own number, or a little more for a high deck" % who, thrown > own_number - 1.0 and thrown < own_number * CatchNet.RISE_MOST + 3.5, "%.1f" % thrown)
	_out["throw_up"] = maxf(thrown, _out.get("throw_up", 0.0))


func _clears_the_cliff() -> void:
	var caught := await _onto_the_deck(Vector3(0.0, 60.0, -595.0))
	_t.check("a ball caught close under a deck never bounces off its cliff", caught.backward > -1.0, str(caught))
	_t.check("and lands on that deck with its speed", caught.over and caught.speed > 27.0, str(caught))
	var struck := await _onto_the_deck(Vector3(0.0, 60.0, -560.0))
	_t.check("a ball that struck the cliff first", struck.backward < -4.0, str(struck))
	_t.check("is still thrown onto the deck", struck.over and struck.speed > 15.0, str(struck))


	_start(Vector3(0.0, 29.9, -590.0), Vector3(0.0, -40.0, -50.0))
	var back := 0.0
	for i in 5 * _hz:
		await physics_frame
		back = maxf(back, -_speed().z) if _ball().y > 98.0 else back
	_t.check("held under a high deck, a ball gets back all the speed it fell with", back > 48.0, "%.1f of 50 m/s" % back)
	_out["paid_back"] = back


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


func _onto_the_deck(from: Vector3) -> Dictionary:
	_start(from, Vector3(0.0, 0.0, 34.0))
	var backward := INF
	for i in 7 * _hz:
		await physics_frame
		backward = minf(backward, _speed().z)
		if _g.player.state.grounded and NEXT_DECK.has_point(Vector2(_ball().x, _ball().z)):
			return {"over": true, "speed": _speed().z, "backward": backward, "at": _ball()}
	return {"over": false, "speed": 0.0, "backward": backward, "at": _ball()}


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