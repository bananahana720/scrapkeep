extends SceneTree
# smoke: solo (three whole games at once, at 60, 90 and 120 Hz)

# A park with an air row (park_islands) gives every ball a sail and throws it back out of the net.
#   - a ball that never touches Space rolls off the first deck, is thrown, and stands on the next one;
#   - wherever it falls, the net throws it once, onto a deck, gives it its speed back there, and never sets its place;
#   - a ball that flies past the side of the landmark's deck is thrown onto it, not along it, if it has rolled there, and
#     onto another deck if it has not;
#   - a ball that flies back into the park from there keeps its way, and comes back while the fight runs;
#   - a ball that only rolls into the long tram's ring rides from the loom deck to the landmark's;
#   - the sail opens for a pilot with no glide of their own, and stays open while it rises;
#   - Kest climbs higher on a held sail than a pilot without a glide;
#   - Space lets go of a cable, and so does a wall across it;
#   - a machine under the net is gone;
#   - 60, 90 and 120 Hz give the same flight.
# Each rate runs in its own child with isolated saves. The starts under the next deck are open_sky_spread_test.gd's and
# open_sky_spread_odd_test.gd's.
# PLANT --plant-poor-net -> [caught far from any cliff, it has its speed back]: a landed ball gets a fifth less of its speed back at 60 Hz

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Augments := preload("res://src/movement/augments.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const Intent := preload("res://src/movement/intent.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Shares := preload("res://tests/support/shares.gd")
const T := preload("res://tests/support/t.gd")

# The other five fly the first jump and a deck never seen, the sail and the cable, the tram and the landmark's deck, and the starts under the next deck in two halves.
const FILES := ["open_sky_test", "open_sky_jump_test", "open_sky_sail_test", "open_sky_tram_test", "open_sky_spread_test", "open_sky_spread_odd_test"]
const RATES := [60, 90, 120]
const TICK := 0.0125
const STAGE := 5
const NEXT_DECK := Rect2(-70.0, -514.0, 140.0, 130.0)
# Over open sky, 40 m beside the stepping stone that stands in the first jump.
const BESIDE_THE_STONE_X := 40.0
const LIP := Vector3(BESIDE_THE_STONE_X, 102.5, -640.0)
const ROUND_DECK := Vector2(0.0, 520.0)
const ROUND_DECK_M := 206.0
const ON_THE_LOOM := Vector2(-17.0, 60.0)
const IN_THE_BOWL := Vector2(140.0, 560.0)
# Balls that fall close under the next deck brush its cliff, so where they come down differs from start to start. Some
# come down beside the tramway and it takes them, and a ball on a cable keeps the speed it boarded with. The starts stand
# 20 m to the side of the throw against the cliff (x 50, not 30): at x 30 a cable takes 8 to 10 of the 11, at x 50 none.
const SPREAD_FROM := Vector3(50.0, 60.0, -595.0)
const BESIDE_THE_TRAM := Vector3(30.0, 60.0, -595.0)
const SPREAD_M := [-9.0, -8.0, -7.0, -6.0, -5.0, -4.0, -3.0, -2.0, -1.0, 0.0, 1.0]
# Each half of them flies every other start, and of those so many.
const LEAST_JUDGED := 3
const POOR_NET := "--plant-poor-net"

var _t := T.new(Shares.suite(self))
var _g
var _hz := 0
var _out := {}
# Which half of the starts under the next deck this child flies, 0 or 1. Without one it flies all the rest.
var _spread_half := -1
var _jump_only := false
var _sail_only := false
var _tram_only := false
var _cable_takes := []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
		_jump_only = _jump_only or arg == "--jump"
		_sail_only = _sail_only or arg == "--sail"
		_tram_only = _tram_only or arg == "--tram"
		if arg.begins_with("--spread="):
			_spread_half = int(arg.trim_prefix("--spread="))
	if _hz == 0:
		_compare.call_deferred()
	else:
		_fly.call_deferred()


func _compare() -> void:
	Shares.all_there(_t, FILES)
	_tram_keeps_a_wish()
	var base := OS.get_user_data_dir().path_join("open-sky-%d" % OS.get_process_id())
	var jobs := []
	# A poor net is flown at 60 Hz only, so there is no other rate to compare it with.
	var poor: bool = T.plant_active(POOR_NET)
	for hz: int in [60] if poor else RATES:
		var args := ["--hz=%d" % hz] + _part()
		if poor:
			args.append(POOR_NET)
		jobs.append({"script": "res://tests/open_sky_test.gd", "home": base.path_join(str(jobs.size())), "fps": 15, "args": args})
	var seen := []
	for result: Dictionary in ChildRuns.run(jobs, 480.0, RATES.size()):
		var numbers := {}
		for line in String(result["log"]).split("\n"):
			if line.begins_with("OPEN_SKY "):
				numbers = JSON.parse_string(line.trim_prefix("OPEN_SKY "))
			elif "-> FAIL" in line or "SCRIPT ERROR" in line or line.begins_with("SPREAD ") or line.begins_with("LONG_TRAM "):
				print(line)
		_t.check("%d Hz child %s" % [RATES[seen.size()], " ".join(jobs[seen.size()]["args"])], result["code"] == 0 and not result["timed_out"] and not numbers.is_empty(), str(numbers))
		seen.append(numbers)
	ChildRuns.remove_tree(base)
	if not poor:
		_same_at_every_rate(seen)
	quit(_t.verdict())


# What the children fly. The other files say their own.
func _part() -> Array[String]:
	return []


# Against 90 Hz. A start that a cable took there is held against the next rate that judged it.
func _same_at_every_rate(seen: Array) -> void:
	if seen.any(func(n: Dictionary) -> bool: return n.is_empty()):
		return
	var keys := {}
	for numbers: Dictionary in seen:
		keys.merge(numbers)
	for key: String in keys:
		var judged := [1, 0, 2].filter(func(i: int) -> bool: return seen[i].has(key))
		var mid := float(seen[judged[0]][key])
		for i: int in judged.slice(1):
			_t.near("%s at %d Hz against %d Hz" % [key, RATES[i], RATES[judged[0]]], float(seen[i][key]), mid, maxf(1.5, absf(mid) * 0.06))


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
	if _spread_half >= 0:
		await _thrown_from_the_cliff()
		print("OPEN_SKY " + JSON.stringify(_out))
		quit(_t.verdict())
		return
	if _jump_only:
		await _never_touches_space()
		await _passes_a_deck_it_never_saw()
		print("OPEN_SKY " + JSON.stringify(_out))
		quit(_t.verdict())
		return
	if _sail_only:
		await _sails()
		await _lets_go()
		await _loses_the_fallen()
		print("OPEN_SKY " + JSON.stringify(_out))
		quit(_t.verdict())
		return
	if _tram_only:
		await _rides_the_long_tram()
		await _passes_a_deck()
		await _flies_back()
		await _leaves_the_sky()
		print("OPEN_SKY " + JSON.stringify(_out))
		quit(_t.verdict())
		return
	await _thrown_once()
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
	await _lands("against the cliff of the next deck", Vector3(30.0, 60.0, -560.0), Vector3(0.0, 0.0, 34.0))
	await _lands("under a high deck", Vector3(BESIDE_THE_STONE_X, 29.9, -590.0), Vector3(0.0, -40.0, -50.0))


# A start on which a cable takes the ball before the second on the deck is over is counted, and its speed is not judged.
func _thrown_from_the_cliff() -> void:
	var starts := range(_spread_half, SPREAD_M.size(), 2).map(func(i: int) -> float: return SPREAD_M[i])
	for m: float in starts:
		await _lands("close under the next deck %+.0f m" % m, SPREAD_FROM + Vector3(0.0, 0.0, m), Vector3(0.0, 0.0, 34.0), true)
	print("SPREAD %d Hz: %d of %d starts judged, a cable took %s" % [_hz, starts.size() - _cable_takes.size(), starts.size(), _cable_takes])
	_t.check("enough starts under the next deck are judged", starts.size() - _cable_takes.size() >= LEAST_JUDGED, "a cable took %s" % [_cable_takes])
	if _spread_half == 1:
		await _lands("beside the tramway", BESIDE_THE_TRAM, Vector3(0.0, 0.0, 34.0), true)


func _lands(where: String, at: Vector3, from: Vector3, until_a_cable := false) -> void:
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
		if until_a_cable and _g.world.ride != null:
			break
		clock += 1.0 / _hz
		jumped = maxf(jumped, last.distance_to(_ball()) - _speed().length() * 2.0 / _hz)
		last = _ball()
		if net["throws"] > 0 and (rolled > 0.0 or _g.player.state.grounded) and _ball().y > 40.0:
			rolled += 1.0 / _hz
			if _hz == 60 and T.plant_active(POOR_NET):
				_g.player.set_velocity_now(_speed() * minf(1.0, net["brought"] * 0.8 / maxf(0.1, Vector2(_speed().x, _speed().z).length())))
			best = maxf(best, Vector2(_speed().x, _speed().z).length())
	_g.ctx.events.world_fact.disconnect(hear)
	if until_a_cable and _g.world.ride != null:
		_cable_takes.append(where.get_slice("deck ", 1))
		_t.check("caught %s, a cable takes the ball up on the deck after one throw" % where, net["throws"] == 1 and net["catches"] == 1 and last.y > 40.0, "%s at %s" % [net, last])
		return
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
		await _rolls_at(Vector2(signf(x) * 140.0, 560.0))
		var flown := await _until_a_deck(Vector3(x, 60.0, 340.0), Vector3(0.0, 0.0, 45.0))
		_t.check("a ball passing the bowl at x %d stands in it after one throw" % x, flown["stands"] and _in_the_bowl() and flown["throws"] == 1, "%s, %s" % [flown, _ball()])
		_out["passing_seconds_%d" % x] = flown["seconds"]


# The bowl is the landmark's deck. The net gives a ball back to it only if the ball has rolled there.
func _passes_a_deck_it_never_saw() -> void:
	for x: float in [232.0, -232.0]:
		await _rolls_at(ON_THE_LOOM)
		var flown := await _until_a_deck(Vector3(x, 60.0, 340.0), Vector3(0.0, 0.0, 45.0))
		_t.check("a ball that never saw the bowl passes it at x %d and stands on another deck after one throw" % x, flown["stands"] and not _in_the_bowl() and flown["throws"] == 1, "%s, %s" % [flown, _ball()])


func _flies_back() -> void:
	await _rolls_at(IN_THE_BOWL)
	var flown := await _until_a_deck(Vector3(0.0, 36.0, 290.0), Vector3(0.0, 0.0, -45.0))
	_t.check("with no fight on, a ball that flies back into the park stands on another deck", flown["stands"] and not _in_the_bowl(), "%s, %s" % [flown, _ball()])
	_g.flow.force_warden = true
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 240:
		await physics_frame
	_g.flow.begin_fight()
	await _rolls_at(IN_THE_BOWL)
	_t.check("the fight on the bowl is on", _g.flow.big_fight_on())
	flown = await _until_a_deck(Vector3(0.0, 36.0, 290.0), Vector3(0.0, 0.0, -45.0))
	_t.check("while it runs the same ball comes back to the bowl", flown["stands"] and _in_the_bowl(), "%s, %s" % [flown, _ball()])
	_g.flow.force_warden = false


# Rolls at the ring with the stick forward and touches nothing else.
func _rides_the_long_tram() -> void:
	var line: Dictionary = {}
	for row in _g.ctx.terrain.map().contraptions:
		if row["id"] == "long_tram":
			line = row
	var from: Vector3 = line["from"]
	var here := Vector2(from.x, from.z - 35.0)
	_start(Vector3(here.x, _g.ctx.terrain.height(here.x, here.y) + 1.0, here.y), Vector3(0.0, 0.0, 14.0))
	var rolled := 0.0
	var rode := 0.0
	var low := INF
	var helped := false
	var stands := false
	var frames := 0
	while frames < 30 * _hz and not stands:
		await physics_frame
		frames += 1
		if _g.world.ride != null:
			rode += 1.0 / _hz
		elif rode == 0.0:
			rolled += 1.0 / _hz
		low = minf(low, _ball().y)
		helped = helped or _g.player.kit.gliding or _g.player.kit.hooked
		stands = rode > 0.0 and _g.world.ride == null and _g.player.state.grounded
	print("LONG_TRAM %d Hz: ring after %.1f s, on the cable %.1f s, on the deck after %.1f s, lowest y %.1f, at %s" % [_hz, rolled, rode, float(frames) / _hz, low, _ball()])
	_t.check("a ball that rolls into the long tram's ring stands in the bowl", stands and _in_the_bowl(), str(_ball()))
	_t.check("with no sail, no hook and no net", not helped and low > _g.ctx.terrain.map().sky_below(), "lowest %.1f" % low)
	_out["long_tram_seconds"] = float(frames) / _hz


func _in_the_bowl() -> bool:
	return Vector2(_ball().x, _ball().z).distance_to(ROUND_DECK) < ROUND_DECK_M


func _rolls_at(at: Vector2) -> void:
	_start(Vector3(at.x, _g.ctx.terrain.height(at.x, at.y) + 1.5, at.y), Vector3.ZERO)
	_g.player.source.hold = {}
	for i in _hz:
		await physics_frame


# Lets the ball go with the stick forward until it stands on a deck.
func _until_a_deck(at: Vector3, velocity: Vector3) -> Dictionary:
	_start(at, velocity)
	var throws := 0
	var under := false
	var stands := false
	var frames := 0
	while frames < 16 * _hz and not stands:
		await physics_frame
		frames += 1
		throws += int(_ball().y < 30.0 and not under)
		under = _ball().y < 30.0
		stands = _g.player.state.grounded and _ball().y > 30.0
	return {"stands": stands, "throws": throws, "seconds": float(frames) / _hz}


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
	# A cable that was let go of on purpose leaves the ball alone for a second.
	for i in ceili(1.2 * _hz):
		await physics_frame
	_start(from + Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, 20.0))
	var held := 0.0
	var rode := false
	for i in 4 * _hz:
		await physics_frame
		rode = rode or _g.world.ride != null
		held += float(_g.world.ride != null and _speed().z > 0.0 and _ball().z > wall.position.z - 4.0) / _hz
	wall.free()
	_t.check("a blocked tram lets go of the ball", rode and held < 0.6, "rode %s, held %.2f s against the wall" % [rode, held])


func _loses_the_fallen() -> void:
	_g.ctx.calm = false
	_start(Vector3(0.0, 82.0, -440.0), Vector3.ZERO)
	await _pays_for_a_fall("falls beside the player's deck", Vector3(BESIDE_THE_STONE_X, 20.0, -560.0), true)
	_start(Vector3(0.0, 300.0, -560.0), Vector3.ZERO)
	await _pays_for_a_fall("falls while the player is in the air", Vector3(BESIDE_THE_STONE_X, 20.0, -590.0), false)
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