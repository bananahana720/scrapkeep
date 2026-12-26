extends SceneTree

# The net under open sky catches once and throws once, onto a landing place it knew before.
#   - over the Islands, seeded falls from anywhere at 60, 90 and 120 Hz: one throw each, onto a deck, inside the map,
#     within 8 seconds, still fast (tools/catch_net_probe.gd holds the falls and flies far more of them by hand);
#   - with a place ahead and one behind, the ball goes to the one ahead;
#   - thrown back by a cliff while the net stops its fall, it still goes on the way it came; turned round by the stick or by a
#     dash, it goes where it was turned;
#   - struck by an enemy in that fall, from any side, it comes down on a deck in one throw and rolls. A blow that turns it round is
#     taken like a cliff, after any other blow it goes on as the blow sent it;
#   - with every place behind it swings round and comes back;
#   - what the arc did not need of its speed it has back after a second on the deck;
#   - it has back what the impact took, also when the impact shows a tick after the touch;
#   - a ball that flew out over the gate comes down rolling toward it;
#   - a slow ball that falls off a deck is never set down on an earlier one, and no other fall is changed by that;
#   - a ball is not thrown onto the landmark's deck from another one, except on its third fall in a row with no new deck
#     between them (two falls after a long roll on the deck before it do not count while a deck is left to find) that it came to by itself if it knows the deck before the landmark's, or with nothing else in reach;
#   - and except after a leap: fast and straight at it, from the deck before it, and caught beyond the middle of that gap;
#   - planted: a place that stands over open sky is never thrown at.

const CatchNet := preload("res://src/world/catch_net.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const LandingPlaces := preload("res://src/world/park/landing_places.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")
const T := preload("res://tests/support/t.gd")

const FALLS := {60: 40, 90: 150, 120: 40}
const LONGEST_S := 8.0
const KEEPS := 0.85
const FAST_ENOUGH := 14.0
# Of the falls of one clock, so many may need a second throw or land slowly.
const SPARE := 0.01
const PAST_GATE := 40
const SLOW := 60
const GATE := Vector2(0.0, 668.0)
const TICK := 1.0 / 90.0
const GRAVITY := 26.0
const AIR := {"net_y": 30.0, "throw_up": 60.0, "throw_out": 30.0}
const DECK_Y := 80.0
const DECK_M := 60.0
const WORLD := Rect2(-800.0, -800.0, 1600.0, 1600.0)

var _t := T.new("catch_net_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_goes_ahead()
	_goes_on_after_a_cliff()
	_lands_after_a_blow()
	_pays_after_the_impact()
	_swings_round()
	_never_over_open_sky()
	_keeps_the_order_of_the_decks()
	_spares_the_landmark()
	_catches_a_leap()
	_falls_over_the_islands()
	quit(_t.verdict())


func _falls_over_the_islands() -> void:
	var clocks := FALLS.keys()
	var jobs := clocks.map(func(hz: int) -> Dictionary:
		return {"script": "res://tools/catch_net_probe.gd", "args": ["--hz=%d" % hz, "--count=%d" % FALLS[hz]]})
	jobs.append({"script": "res://tools/catch_net_probe.gd", "args": ["--hz=90", "--count=%d" % PAST_GATE, "--past-gate"]})
	jobs.append({"script": "res://tools/catch_net_probe.gd", "args": ["--hz=90", "--count=%d" % SLOW, "--slow"]})
	var results: Array = ChildRuns.run(jobs, 170.0)
	var slow := _drops(results.pop_back())
	_t.check("every slow ball was flown", slow.size() == SLOW and slow.all(func(f: Array) -> bool: return f[7] == "deck"))
	_few(slow, "a slow ball never comes down on an earlier deck", 0, func(f: Array) -> bool: return not f[23])
	var past := _drops(results.pop_back())
	_t.check("every ball past the gate was flown", past.size() == PAST_GATE)
	_few(past, "a ball that flew out over the gate comes down rolling toward it", 1, func(f: Array) -> bool:
		return f[7] == "deck" and f[8] <= 1 and Vector2(f[15], f[16]).dot(GATE - Vector2(f[11], f[13])) > 0.0)
	var i := 0
	for result: Dictionary in results:
		var hz: int = clocks[i]
		i += 1
		var falls := _drops(result)
		_t.check("%d Hz: every fall was flown" % hz, falls.size() == FALLS[hz] and not result["timed_out"], str(falls.size()))
		var spare := ceili(FALLS[hz] * SPARE)
		_t.check("%d Hz: none leaves the map or stays in the air" % hz, falls.all(func(f: Array) -> bool: return f[7] == "deck"))
		_few(falls, "%d Hz: one throw is enough" % hz, spare, func(f: Array) -> bool: return f[8] <= 1)
		_few(falls, "%d Hz: it lands within 8 seconds" % hz, spare, func(f: Array) -> bool: return f[9] <= LONGEST_S)
		_few(falls, "%d Hz: a second later it is fast" % hz, spare, func(f: Array) -> bool: return f[19] >= minf(FAST_ENOUGH, KEEPS * f[4]))


func _drops(result: Dictionary) -> Array:
	var falls := []
	for line in String(result["log"]).split("\n"):
		if line.begins_with("DROP "):
			falls.append(JSON.parse_string(line.trim_prefix("DROP ")))
	return falls


func _few(falls: Array, what: String, spare: int, good: Callable) -> void:
	var bad := falls.filter(func(f: Array) -> bool: return not good.call(f))
	_t.check(what, bad.size() <= spare, "%d not: %s" % [bad.size(), str(bad.slice(0, 3))])


# Round decks on open sky, one for each spot. `there` says which of them still stand.
func _net(spots: Array, there: Array, onward := Vector2.ZERO) -> CatchNet:
	var places := LandingPlaces.new(null, 0.0, Vector2.ZERO, Vector2.ZERO)
	for spot: Vector2 in spots:
		places.at.append(Vector3(spot.x, DECK_Y, spot.y))
		places.onward.append(onward)
		places.deck.append(places.deck.size())
		places.step.append(0)
	return CatchNet.new(AIR, GRAVITY, _ground.bind(there), places, WORLD, 14.0)


func _ground(points: PackedVector2Array, decks: Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for p in points:
		out.append(DECK_Y if decks.any(func(d: Vector2) -> bool: return p.distance_to(d) < DECK_M) else 0.0)
	return out


# Flies a point through gravity, the air's drag and the net's push until it stands on a deck for a second. The impact
# leaves it this share of its flat speed, and may show so many ticks after the ball first touches the deck.
func _fly(net: CatchNet, velocity: Vector3, decks: Array, leaves := 1.0, late := 0, facing := Vector3.BACK, turn := Callable()) -> Dictionary:
	var ball := Vector3(0.0, 29.0, 0.0)
	var throws := 0
	var clock := 0.0
	var landed := Vector3.INF
	var way := Vector3.ZERO
	var rolled := 0.0
	while clock < 12.0 and rolled < 1.0:
		var push := net.step(TICK, ball, velocity, facing)
		throws += int(CatchNet.THROW in net.facts)
		var speed := velocity.length()
		velocity += (push + Vector3.DOWN * GRAVITY - velocity.normalized() * BallRules.air_drag(speed, 16.1)) * TICK
		if turn.is_valid():
			velocity = turn.call(clock, velocity)
		ball += velocity * TICK
		clock += TICK
		if velocity.y < 0.0 and ball.y < DECK_Y + 1.0 and _ground(PackedVector2Array([Vector2(ball.x, ball.z)]), decks)[0] > 0.0 and ball.y > DECK_Y - 4.0:
			if not landed.is_finite():
				landed = ball
				way = velocity
			ball.y = DECK_Y + 1.0
			if late > 0:
				late -= 1
				continue
			velocity = Vector3(velocity.x, 0.0, velocity.z) * leaves
			leaves = 1.0
			rolled += TICK
	return {"at": landed, "way": way, "throws": throws, "speed": Vector2(velocity.x, velocity.z).length()}


func _goes_ahead() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var back := 0
	var lost := 0
	var short := 0
	for k in 60:
		var ahead := Vector2.from_angle(PI * 0.5 + rng.randf_range(-1.4, 1.4)) * rng.randf_range(170.0, 260.0)
		var behind := Vector2.from_angle(-PI * 0.5 + rng.randf_range(-1.2, 1.2)) * rng.randf_range(130.0, 200.0)
		var decks := [behind, ahead]
		var speed := rng.randf_range(12.0, 55.0)
		var flown := _fly(_net(decks, decks, ahead * 3.0), Vector3(0.0, rng.randf_range(-60.0, -5.0), speed), decks)
		var at := Vector2(flown["at"].x, flown["at"].z)
		lost += int(not flown["at"].is_finite() or flown["throws"] != 1)
		back += int(at.distance_to(ahead) > DECK_M)
		short += int(flown["speed"] < speed * 0.95)
	_t.check("one throw lands on a deck", lost == 0, "%d of 60 do not" % lost)
	_t.check("a deck ahead always goes before one behind", back == 0, "%d of 60 went back" % back)
	_t.check("after a second on the deck it has its speed back", short == 0, "%d of 60 are slower" % short)


func _goes_on_after_a_cliff() -> void:
	var spots := [Vector2(0.0, 240.0), Vector2(0.0, -240.0)]
	var once := func(clock: float, at: float) -> bool: return clock <= at and clock + TICK > at
	var turns := {
		"a cliff": [240.0, func(clock: float, v: Vector3) -> Vector3: return Vector3(v.x, v.y, v.z * -0.3) if once.call(clock, 0.1) else v],
		"the stick": [-240.0, func(clock: float, v: Vector3) -> Vector3: return v + Vector3.FORWARD * 120.0 * TICK if clock < 0.3 else v],
		"a dash": [-240.0, func(clock: float, v: Vector3) -> Vector3: return Vector3(v.x, v.y, -30.0) if once.call(clock, 0.1) else v],
	}
	for what: String in turns:
		var done := _fly(_net(spots, spots), Vector3(0.0, -40.0, 24.0), spots, 1.0, 0, Vector3.BACK, turns[what][1])
		_t.check("turned round by %s it comes down on the right side" % what, done["at"].is_finite() and signf(done["at"].z) == signf(turns[what][0]), str(done["at"]))


func _lands_after_a_blow() -> void:
	var spots := [Vector2(0.0, 240.0), Vector2(0.0, -240.0), Vector2(240.0, 0.0), Vector2(-240.0, 0.0)]
	var lost := []
	var turned := []
	for speed: float in [16.0, 30.0, 50.0]:
		for part in 12:
			var after := Vector2.from_angle(TAU * part / 12.0) * (speed - 8.0)
			var blow := func(clock: float, v: Vector3) -> Vector3: return Vector3(after.x, v.y, after.y) if clock <= 0.1 and clock + TICK > 0.1 else v
			var done := _fly(_net(spots, spots), Vector3(0.0, -40.0, speed), spots, 1.0, 0, Vector3.BACK, blow)
			if not done["at"].is_finite() or done["throws"] != 1 or done["speed"] < FAST_ENOUGH:
				lost.append([speed, part * 30, done])
			elif after.y < -1.0 and done["at"].z < -DECK_M:
				turned.append([speed, part * 30, done["at"]])
	_t.check("struck from any side in the fall the ball lands in one throw and rolls", lost.is_empty(), str(lost))
	_t.check("a blow that turns it round does not send it back", turned.is_empty(), str(turned))


# The physics tells of the touch a tick before the impact at some clocks. The ball gets back what the impact took either way.
func _pays_after_the_impact() -> void:
	var decks := [Vector2(0.0, 200.0)]
	for late: int in [0, 1, 2]:
		var slow := []
		for speed: float in range(16, 56, 4):
			var flown := _fly(_net(decks, decks, Vector2(0.0, 600.0)), Vector3(0.0, -30.0, speed), decks, 0.6, late)
			if flown["speed"] < speed * 0.95:
				slow.append([speed, flown["speed"]])
		_t.check("an impact that shows %d ticks after the touch costs no speed for good" % late, slow.is_empty(), str(slow))


func _swings_round() -> void:
	var decks := [Vector2(0.0, -150.0)]
	var flown := _fly(_net(decks, decks, Vector2(0.0, -400.0)), Vector3(0.0, -40.0, 45.0), decks)
	_t.check("with every deck behind it the ball swings round and comes back", flown["at"].is_finite() and flown["throws"] == 1, str(flown))
	_t.check("with the speed it left with", flown["speed"] > 43.0, "%.1f of 45 m/s" % flown["speed"])


func _never_over_open_sky() -> void:
	var gone := Vector2(0.0, 180.0)
	var stands := Vector2(20.0, -170.0)
	var flown := _fly(_net([gone, stands], [stands]), Vector3(0.0, -30.0, 30.0), [stands])
	_t.check("planted, a landing place over open sky is passed over for one that stands", flown["at"].is_finite() and flown["throws"] == 1, str(flown))
	var stood := _fly(_net([gone, stands], [gone, stands]), Vector3(0.0, -30.0, 30.0), [gone, stands])
	_t.check("which it would have taken with its deck in place", stood["at"].z > 100.0, str(stood))


# Three decks in a row, the ball over the net after the first of them.
func _keeps_the_order_of_the_decks() -> void:
	var spots := [Vector2(0.0, -150.0), Vector2(0.0, 170.0), Vector2(0.0, 330.0)]
	var slow := Vector3(0.0, -20.0, -1.0)
	var on := _after(spots, 1, slow, Vector3.FORWARD, true)
	_t.check("a slow ball off the second deck comes down on it or further on, also with its face to the first",
		on.is_finite() and spots.slice(1).any(func(d: Vector2) -> bool: return Vector2(on.x, on.z).distance_to(d) < DECK_M), str(on))
	var without := _after(spots, 1, slow, Vector3.FORWARD, false)
	_t.check("planted, without the order it goes to the first", Vector2(without.x, without.z).distance_to(spots[0]) < DECK_M, str(without))
	var wants := Vector3(0.0, -20.0, -30.0)
	_t.check("a fast ball that flies back keeps its own way", _after(spots, 1, wants, Vector3.FORWARD, true) == _after(spots, 1, wants, Vector3.FORWARD, false))
	for speed: float in [2.0, 14.0, 30.0, 50.0]:
		var goes_on := Vector3(0.0, -20.0, speed)
		_t.check("%d m/s: a ball that goes on lands where it did without the order" % speed,
			_after(spots, 0, goes_on, Vector3.BACK, true) == _after(spots, 0, goes_on, Vector3.BACK, false))


# A far deck, one behind the ball and the landmark's ahead of it. The ball falls toward the landmark each time.
func _spares_the_landmark() -> void:
	var far := Vector2(0.0, -700.0)
	var near := Vector2(0.0, -150.0)
	var goal := Vector2(0.0, 170.0)
	var spots := [far, near, goal]
	_t.eq("planted, without its rule the first fall goes to the landmark", _lands_on(spots, _known(spots, [near], -1, 1), 1), [goal])
	_t.eq("two falls lead back, the third may go over", _lands_on(spots, _known(spots, [near], 2, 1), 3), [near, near, goal])
	_t.eq("then the ball belongs to the landmark's deck", _lands_on(spots, _known(spots, [near, goal], 2, 1), 2), [goal, goal])
	_t.eq("who does not know the deck before the landmark's never goes over", _lands_on(spots, _known(spots, [near], 2, 0), 5), [near, near, near, near, near])
	var net := _known(spots, [near], 2, 1)
	_lands_on(spots, net, 2)
	_roll(net, far)
	_roll(net, near)
	_t.eq("a deck it did not know starts the count again", _lands_on(spots, net, 3), [near, near, goal])
	net = _known(spots, [far, near], 2, 1)
	_lands_on(spots, net, 2)
	_roll(net, far)
	_roll(net, near)
	_t.eq("one it did know does not", _lands_on(spots, net, 1), [goal])
	# It has only rolled on the far deck. The net sets it down on the near one.
	_t.eq("a deck the net threw it onto does not start the count again", _lands_on(spots, _known(spots, [far], 2, 1), 3), [near, near, goal])
	var side := Vector2(500.0, -150.0)
	var wide := [far, near, goal, side]
	_t.eq("whoever rolls about on the deck before the landmark's with a deck left to find may miss it twice more",
		_roams(wide, _known(wide, [far, near], 2, 1), near, CatchNet.ROAM_S + 0.5, 12.0, 5), [near, near, near, near, goal])
	var late := _known(wide, [far, near], 2, 1)
	_lands_on(wide, late, 2)
	_t.eq("also after two falls", _roams(wide, late, near, CatchNet.ROAM_S + 0.5, 12.0, 3), [near, near, goal])
	_t.eq("whoever goes straight for the gap may not", _roams(wide, _known(wide, [far, near], 2, 1), near, CatchNet.ROAM_S - 2.0, 12.0, 3), [near, near, goal])
	_t.eq("nor whoever waits there", _roams(wide, _known(wide, [far, near], 2, 1), near, CatchNet.ROAM_S + 0.5, 1.0, 3), [near, near, goal])
	_t.eq("nor whoever has found every deck", _roams(wide, _known(wide, [far, side, near], 2, 1), near, CatchNet.ROAM_S + 0.5, 12.0, 3), [near, near, goal])
	spots = [far, goal]
	_t.eq("with nothing else in reach the landmark's deck is taken", _lands_on(spots, _known(spots, [far], 1, 0), 1), [goal])


func _catches_a_leap() -> void:
	var far := Vector2(0.0, -700.0)
	var near := Vector2(0.0, -150.0)
	for row: Array in [["a leap that falls beyond the middle goes on to the landmark", near, 130.0, Vector3.BACK * 30.0, true],
			["the same leap that falls before it comes back", near, 170.0, Vector3.BACK * 30.0, false],
			["one that slipped off slowly comes back", near, 130.0, Vector3.BACK * 10.0, false],
			["one that left to the side comes back", near, 130.0, Vector3(30.0, 0.0, 10.0), false],
			["a leap from the deck before that one goes to the next deck", far, -300.0, Vector3.BACK * 30.0, false]]:
		var goal := Vector2(0.0, 130.0) if row[1] == far else Vector2(0.0, row[2])
		var spots := [far, near, goal]
		var net := _known(spots, [], 2, 1)
		_roll(net, row[1], row[3])
		_t.eq(row[0], _lands_on(spots, net, 1), [goal if row[4] else near])


# A net that has seen the ball roll on these decks, one after the other.
func _known(spots: Array, rolled: Array, landmark: int, before: int) -> CatchNet:
	var places := _row(spots, true)
	places.landmark_deck = landmark
	places.deck_before = before
	var net := CatchNet.new(AIR, GRAVITY, _ground.bind(spots), places, WORLD, 14.0)
	for deck: Vector2 in rolled:
		_roll(net, deck)
	return net


func _roll(net: CatchNet, deck: Vector2, velocity := Vector3.ZERO) -> void:
	net.step(TICK, Vector3(deck.x, DECK_Y + 1.0, deck.y), velocity, Vector3.BACK)


# Falls time after time, and rolls on a deck for so long before each of them.
func _roams(spots: Array, net: CatchNet, deck: Vector2, seconds: float, speed: float, falls: int) -> Array:
	var out := []
	for i in falls:
		for tick in int(seconds / TICK):
			_roll(net, deck, Vector3.BACK * speed)
		out.append_array(_lands_on(spots, net, 1))
	return out


func _lands_on(spots: Array, net: CatchNet, falls: int) -> Array:
	var out := []
	for i in falls:
		var at: Vector3 = _fly(net, Vector3(0.0, -30.0, 30.0), spots)["at"]
		out.append_array(spots.filter(func(d: Vector2) -> bool: return Vector2(at.x, at.z).distance_to(d) < DECK_M))
	return out


func _after(spots: Array, left: int, velocity: Vector3, facing: Vector3, in_order: bool) -> Vector3:
	var net := CatchNet.new(AIR, GRAVITY, _ground.bind(spots), _row(spots, in_order), WORLD, 14.0)
	net.step(TICK, Vector3(spots[left].x, DECK_Y + 1.0, spots[left].y), Vector3.ZERO, facing)
	return _fly(net, velocity, spots, 1.0, 0, facing)["at"]


func _row(spots: Array, in_order: bool) -> LandingPlaces:
	var places := LandingPlaces.new(null, 0.0, Vector2.ZERO, Vector2.ZERO)
	for i in spots.size():
		places.at.append(Vector3(spots[i].x, DECK_Y, spots[i].y))
		places.onward.append(spots[mini(i + 1, spots.size() - 1)])
		places.deck.append(i)
		places.step.append(i if in_order else 0)
	return places
