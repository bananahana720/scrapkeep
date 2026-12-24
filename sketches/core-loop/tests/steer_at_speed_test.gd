extends SceneTree

# A hand on W+D or W+A still turns the ball from about 10 m/s on, ever less as it gets faster. Below that nothing
# changed, and W, A and D alone are the old ones up to cruise.
# PLANT --plant-faded-steer -> [a push half across turns the ball at speed]
# PLANT --plant-kick-at-cruise -> [the push has no step at 10 m/s or at cruise]
# PLANT --plant-open-alone -> [W, A and D alone push as before up to cruise, bit for bit]
# PLANT --plant-shut-at-cruise -> [W+D never turns harder at 20 than at 14]
# PLANT --plant-level-push -> [on a slope the push across lies in the surface]
# PLANT --plant-sprint-snap -> [a rolling ball's turn has no jump when a sprint ends]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const ClassDef := preload("res://src/core/class_def.gd")

const W := Vector2(0, 1)
const D := Vector2(1, 0)
const WD := Vector2(1, 1)
const WA := Vector2(-1, 1)
const RATES := [60, 90, 120]
const SETTLE_S := 1.0 / 15.0
# The floor of an endless plane ends a kilometre out.
const SPACING := 55.0
const BANK_DEG := 45.0
const BANK_AT := Vector3(0.0, 500.0, 0.0)
const SPRINT_S := 0.4
# In degrees a second, from one tick to the next. Without the slow follow it is 3.5 or more.
const MOST_JUMP := 3.0
const FAST := [20, 25, 30, 40]
const MID := [10, 12, 14, 17]
# Slower than this no key changed.
const SLOW := 10.0
# Degrees in the first second from 10, 12 and 14 m/s.
const TURNS := Vector2(35.0, 46.0)
# W+D turned the ball 0 degrees from 25 m/s up while D alone turned it 28.
const SHARE_OF_D := 0.75

var t := T.new("steer_at_speed_test")
var _rate := -1
var _tick := 0
var _balls := []
var _done := {}


func _initialize() -> void:
	_rules_when_slow()
	_alone()
	_rules_above_cruise()
	_on_a_slope()
	_no_step()
	_other_pushes()
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var bank := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(200, 2, 200)
	bank.add_child(slab)
	bank.basis = Basis(Vector3.BACK, deg_to_rad(BANK_DEG))
	bank.position = BANK_AT - bank.basis.y
	root.add_child(bank)


func _tuning(way := "on"):
	var tuning := Tuning.new()
	if tuning.options_of("steer_at_speed").is_empty():
		return tuning
	tuning.set_option("steer_at_speed", "off" if T.plant_active("--plant-faded-steer") else way)
	return tuning


func _state(speed: float, grounded := true, sprint := 1.0):
	var state := BallState.new()
	state.velocity = Vector3(0, 0, -speed)
	state.grounded = grounded
	state.cruise_boost = sprint
	state.steer_boost = sprint
	return state


# The whole push of the keys, put together as rigid_ball.gd does it. The rolls below check that one.
func _push(state, tuning, deg: float, brake := false) -> Vector3:
	var intent := _held(deg, brake)
	var wish := Rules.wish_direction(intent, Basis.IDENTITY, state)
	var push: Vector3 = Rules.drive_accel(state, tuning, wish, intent)
	push += Rules.side_push(state, tuning, wish, Rules.level_way(intent, Basis.IDENTITY), intent.move) \
		* float(tuning.f("drive_accel")) * Rules.drive_scale(state, tuning, intent)
	if T.plant_active("--plant-kick-at-cruise") and state.velocity.length() > 14.0:
		push.x = sin(deg_to_rad(deg)) * tuning.f("drive_accel")
	return push


func _held(deg: float, brake := false) -> Intent:
	var intent := Intent.new()
	intent.brake_held = brake
	intent.move = Vector2(sin(deg_to_rad(deg)), cos(deg_to_rad(deg)))
	return intent


# The rule as it was, written out here so that the shipped one is compared with it bit by bit.
func _old_push(state, tuning, deg: float, brake := false) -> Vector3:
	var wish := Rules.wish_direction(_held(deg), Basis.IDENTITY, state)
	var head := clampf(1.0 - state.velocity.dot(wish) / (tuning.f("cruise") * state.cruise_boost), 0.0, 1.0)
	var scale: float = tuning.f("air_control") if not state.grounded else (Tuning.BRAKE_TURN_BOOST if brake else 1.0)
	return wish * tuning.f("drive_accel") * head * scale


func _rules_when_slow() -> void:
	var tuning = _tuning()
	var off_by := 0
	var checked := 0
	for sprint in [1.0, 1.25]:
		for grounded in [true, false]:
			for brake in [true, false]:
				for step in 101:
					var state = _state(SLOW * 0.01 * step * sprint, grounded, sprint)
					for deg in range(-180, 181, 5):
						checked += 1
						if _push(state, tuning, deg, brake) != _old_push(state, tuning, deg, brake):
							off_by += 1
	t.check("up to 10 m/s every push is the old one, bit for bit", off_by == 0, "%d of %d differ" % [off_by, checked])


# One key, whatever way the player looks.
func _alone() -> void:
	var tuning = _tuning()
	var off_by := 0
	var checked := 0
	for step in 141:
		var state = _state(0.1 * step)
		for look in range(-180, 181, 5):
			var basis := Basis(Vector3.UP, deg_to_rad(look))
			for key: Vector2 in [W, D, -D]:
				var intent := Intent.new()
				intent.move = key + (D * 0.3 if key == W and T.plant_active("--plant-open-alone") else Vector2.ZERO)
				var wish := Rules.wish_direction(intent, basis, state)
				checked += 1
				off_by += int(Rules.side_push(state, tuning, wish, Rules.level_way(intent, basis), intent.move) != Vector3.ZERO)
	t.check("W, A and D alone push as before up to cruise, bit for bit", off_by == 0, "%d of %d differ" % [off_by, checked])


func _rules_above_cruise() -> void:
	var tuning = _tuning()
	var full: float = tuning.f("drive_accel")
	var brakes := 0.0
	for speed in [10.5, 12.0, 14.0, 17.0, 25.0]:
		var state = _state(speed)
		for deg in range(5, 76, 5):
			brakes = maxf(brakes, absf((_push(state, tuning, deg) - _old_push(state, tuning, deg)).z))
	t.check("what is given back stands square to the travel, so it cannot brake", brakes < 0.001, "%.5f m/s2 along it" % brakes)
	var least := INF
	var most := 0.0
	var ahead := 0.0
	var mirror := 0.0
	for speed in [20.0, 25.0, 30.0, 40.0]:
		var state = _state(speed)
		for deg in range(5, 76, 5):
			var push := _push(state, tuning, deg)
			least = minf(least, push.x / (full * sin(deg_to_rad(deg))))
			most = maxf(most, push.x / full)
			ahead = maxf(ahead, absf(push.z - _old_push(state, tuning, deg).z))
			mirror = maxf(mirror, absf(push.x + _push(state, tuning, -deg).x))
	t.check("the part across does not fade at speed", least > 0.999, "at least %.2f of what the keys ask for" % least)
	t.check("nor is it ever more than D alone pushes", most < 1.001, "at most %.2f of D" % most)
	t.check("left mirrors right", mirror < 0.001, "off by %.5f m/s2" % mirror)
	t.check("the part ahead fades as it did", ahead < 0.001, "off by %.5f m/s2" % ahead)


# On a bank, a steep wall and past upright, whichever way the ball goes there.
func _on_a_slope() -> void:
	var tuning = _tuning()
	var along := 0.0
	var off := 0.0
	var pushes := 0
	for lean: float in [25.0, 45.0, 60.0, 80.0, 100.0]:
		var n := Basis(Vector3.BACK, deg_to_rad(lean)) * Vector3.UP
		for speed: float in [10.5, 12.0, 14.0, 17.0, 25.0]:
			for heading in range(0, 360, 15):
				var state = _state(speed)
				state.contact_normal = n
				state.velocity = Vector3.BACK.rotated(n, deg_to_rad(heading)) * speed
				var travel: Vector3 = state.velocity / speed
				if Vector2(travel.x, travel.z).length() < 0.1:
					continue
				var basis := Basis.looking_at(Vector3(travel.x, 0.0, travel.z))
				for keys: Vector2 in [WD, WA]:
					var intent := Intent.new()
					intent.move = keys
					var push: Vector3 = Rules.side_push(state, tuning, Rules.wish_direction(intent, basis, state), Rules.level_way(intent, basis), keys)
					if push.length() < 0.01:
						continue
					if T.plant_active("--plant-level-push"):
						push = Vector3.UP.cross(Vector3(travel.x, 0.0, travel.z)).normalized() * push.length()
					pushes += 1
					along = maxf(along, absf(push.dot(travel)) / push.length())
					off = maxf(off, absf(push.dot(n)) / push.length())
	t.check("on a slope the push across is square to the travel", along <= 0.001 and pushes > 500, "at most %.4f %% of it along the travel, %d pushes" % [along * 100.0, pushes])
	t.check("on a slope the push across lies in the surface", off <= 0.001, "at most %.4f %% of it out of the surface" % (off * 100.0))


func _no_step() -> void:
	var tuning = _tuning()
	var full: float = tuning.f("drive_accel")
	var by_speed := 0.0
	var by_angle := 0.0
	for sprint in [1.0, 1.25]:
		for deg in range(-180, 181, 3):
			var before := _push(_state(9.0, true, sprint), tuning, deg)
			for step in range(1, 1700):
				var push := _push(_state(9.0 + step * 0.01, true, sprint), tuning, deg)
				by_speed = maxf(by_speed, before.distance_to(push))
				before = push
		for speed in [10.2, 10.8, 12.0, 13.99, 14.01, 15.0, 17.0, 19.6, 25.0, 40.0]:
			var before := _push(_state(speed, true, sprint), tuning, -180.0)
			for step in range(1, 3601):
				var push := _push(_state(speed, true, sprint), tuning, -180.0 + step * 0.1)
				by_angle = maxf(by_angle, before.distance_to(push))
				before = push
	var ends := 0.0
	for speed in [11.0, 12.0, 13.0, 15.0, 17.5, 20.0]:
		for deg in range(-90, 91, 5):
			var state = _state(speed, true, 1.25)
			state.cruise_boost = 1.0
			var before := _push(state, tuning, deg) - _old_push(state, tuning, deg)
			var tick := 1.0 / Engine.physics_ticks_per_second
			for step in Engine.physics_ticks_per_second:
				Rules.tick_steer(state, tick)
				if T.plant_active("--plant-sprint-snap"):
					state.steer_boost = state.cruise_boost
				var push := _push(state, tuning, deg) - _old_push(state, tuning, deg)
				ends = maxf(ends, before.distance_to(push))
				before = push
	t.check("the turn has no step when a sprint ends", ends < full * 0.05, "largest change in a tick: %.3f m/s2" % ends)
	t.check("the push has no step at 10 m/s or at cruise", by_speed < full * 0.02, "largest change over 0.01 m/s: %.3f m/s2" % by_speed)
	t.check("the push has no step in the key angle", by_angle < full * 0.01, "largest change over 0.1 degree: %.3f m/s2" % by_angle)


func _other_pushes() -> void:
	var tuning = _tuning()
	var off = _tuning("off")
	var kept := true
	var back := true
	var fall := true
	for speed in [16.0, 20.0, 25.0, 40.0]:
		for grounded in [true, false]:
			var state = _state(speed, grounded)
			for deg in [0, 90, -90, 135, -135, 180]:
				kept = kept and _push(state, tuning, deg).is_equal_approx(_old_push(state, tuning, deg))
			for deg in range(-180, 181, 5):
				back = back and _push(state, off, deg) == _old_push(state, off, deg)
				fall = fall and (grounded or _push(state, tuning, deg) == _old_push(state, tuning, deg))
	t.check("W, A, D, S, S+A and S+D push as before at speed", kept)
	t.check("a fall is steered as before, bit for bit", fall)
	t.check("the switch brings the old rule back, bit for bit", back)


func _ball(name: String, keys: Vector2, speed: float, more := {}) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	var player := PlayerBall.new()
	world.add_child(player)
	player.setup(_tuning(more.get("way", "on")), events, Vector3.ZERO)
	var source := Intent.Scripted.new()
	player.source = source
	if more.get("sprint", false):
		player.fit_class(ClassDef.by_id("runner_gunner"))
	var from := Vector3(SPACING * (more.get("lane", _balls.size()) - 16), 1.02, 150.0 * int(more.has("mid")))
	var velocity := Vector3(0, 0, -speed)
	if more.get("bank", false):
		var slope := Basis(Vector3.BACK, deg_to_rad(BANK_DEG))
		from = BANK_AT + slope.y * 1.02
		velocity = (slope.x + Vector3.FORWARD).normalized() * speed
	player.drive_basis = Basis.looking_at(Vector3(velocity.x, 0, velocity.z))
	player.reset_to(from, velocity)
	_balls.append({"name": name, "keys": keys, "player": player, "source": source, "world": world, "more": more,
		"top": 0.0, "path": [], "from_y": from.y, "boost": 1.0, "turn": 0.0, "jump": 0.0})


# One second of real rolling per rate, every case at once and far apart. The view stands still, but on the
# bank it looks along the path at every tick.
func _physics_process(_delta: float) -> bool:
	if _balls.is_empty():
		_rate += 1
		if _rate >= RATES.size():
			_rolled()
			quit(t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		for speed in FAST:
			_ball("W+D%d" % speed, WD, speed)
			_ball("W+A%d" % speed, WA, speed)
			_ball("W%d" % speed, W, speed)
			_ball("D%d" % speed, D, speed)
			_ball("off%d" % speed, WD, speed, {"way": "off"})
			_ball("D_old%d" % speed, D, speed, {"way": "off", "lane": _balls.size() - 2})
		for i in MID.size():
			var speed: int = MID[i]
			_ball("W+D%d" % speed, WD, speed, {"mid": true, "lane": 4 * i, "way": "off" if speed == 14 and T.plant_active("--plant-shut-at-cruise") else "on"})
			_ball("W+A%d" % speed, WA, speed, {"mid": true, "lane": 4 * i + 1})
			_ball("W%d" % speed, W, speed, {"mid": true, "lane": 4 * i + 2})
		# The same place for both, so that they roll through the same numbers.
		_ball("slow_on", WD, 3.0, {"lane": 4 * FAST.size() + 8})
		_ball("slow_off", WD, 3.0, {"way": "off", "lane": 4 * FAST.size() + 8})
		_ball("tube", WD, 25.0, {"lane": 4 * FAST.size() + 9, "ground_steers": true})
		_ball("climb_on", W, 25.0, {"bank": true})
		_ball("climb_off", W, 25.0, {"bank": true, "way": "off"})
		_ball("sprint", WD, 17.0, {"lane": 4 * FAST.size() + 10, "sprint": true})
		return false
	_tick += 1
	var hz: int = RATES[_rate]
	var settle := roundi(SETTLE_S * hz)
	for ball in _balls:
		_step(ball, hz, settle)
	if _tick < settle + hz:
		return false
	var seen := {}
	for ball in _balls:
		var v: Vector3 = ball["player"].state.velocity
		ball["deg"] = rad_to_deg(Vector2(0, -1).angle_to(Vector2(v.x, v.z)))
		ball["speed"] = v.length()
		ball["rise"] = ball["player"].ball_position().y - ball["from_y"]
		seen[ball["name"]] = ball
		ball["world"].queue_free()
	_balls.clear()
	_done[hz] = seen
	return false


func _step(ball: Dictionary, hz: int, settle: int) -> void:
	var player = ball["player"]
	var more: Dictionary = ball["more"]
	var v: Vector3 = player.state.velocity
	if _tick == settle:
		ball["source"].hold = {"move": ball["keys"], "movement_held": more.has("sprint")}
		if more.has("sprint"):
			ball["source"].press = {"movement_pressed": true}
	elif _tick == settle + roundi(SPRINT_S * hz):
		ball["source"].hold = {"move": ball["keys"]}
	if more.has("bank"):
		player.drive_basis = Basis.looking_at(Vector3(v.x, 0, v.z))
	if more.has("ground_steers"):
		player.steered_by_ground()
	if T.plant_active("--plant-sprint-snap"):
		player.state.steer_boost = player.state.cruise_boost
	ball["top"] = maxf(ball["top"], v.length())
	if not ball["path"].is_empty():
		var last: Vector3 = ball["path"][-1]
		var turn := rad_to_deg(Vector2(last.x, last.z).angle_to(Vector2(v.x, v.z))) * hz
		# From just before the sprint ends to well after the turn has followed it.
		if _tick > settle + roundi((SPRINT_S - 0.1) * hz):
			ball["jump"] = maxf(ball["jump"], absf(turn - ball["turn"]))
		ball["turn"] = turn
	ball["boost"] = maxf(ball["boost"], player.state.cruise_boost)
	ball["path"].append(v)


func _rolled() -> void:
	for hz in RATES:
		var seen: Dictionary = _done[hz]
		for speed in FAST:
			var at := "%d m/s, %d Hz: " % [speed, hz]
			var both: Dictionary = seen["W+D%d" % speed]
			var ahead: Dictionary = seen["W%d" % speed]
			var across: Dictionary = seen["D%d" % speed]
			t.check("a push half across turns the ball at speed", both["deg"] >= SHARE_OF_D * across["deg"],
				at + "W+D %.1f degrees in a second, D %.1f" % [both["deg"], across["deg"]])
			_near("W+A mirrors W+D", at, seen["W+A%d" % speed]["deg"], -both["deg"], 0.5)
			_near("the same turn at every rate", at, both["deg"], _done[90]["W+D%d" % speed]["deg"], 1.0)
			t.check("it costs no speed and gives none", both["speed"] >= ahead["speed"] - 0.05 and both["speed"] <= across["speed"] + 0.05,
				at + "W %.2f, W+D %.2f, D %.2f m/s" % [ahead["speed"], both["speed"], across["speed"]])
			_near("W alone rolls straight on", at, ahead["deg"], 0.0, 0.01)
			_near("D alone is the old one", at, across["deg"], seen["D_old%d" % speed]["deg"], 0.01)
			_near("the switch brings the old way back", at, seen["off%d" % speed]["deg"], 0.0, 2.0)
		var rate := "%d Hz: " % hz
		var slow := 0
		while slow < seen["slow_on"]["path"].size() and seen["slow_on"]["path"][slow].length() < SLOW:
			slow += 1
		t.check("a roll below 10 m/s is the old one, bit for bit",
			slow > hz / 6 and seen["slow_on"]["path"].slice(0, slow) == seen["slow_off"]["path"].slice(0, slow), rate + "%d ticks" % slow)
		var last := INF
		var turns := []
		var falls := true
		for speed in MID + FAST:
			var both: Dictionary = seen["W+D%d" % speed]
			turns.append("%d: %.1f" % [speed, both["deg"]])
			falls = falls and both["deg"] <= last + 0.5
			last = both["deg"]
		t.check("the turn falls evenly from 10 m/s on", falls, rate + ", ".join(turns))
		t.check("W+D never turns harder at 20 than at 14", seen["W+D20"]["deg"] <= seen["W+D14"]["deg"],
			rate + "%.1f at 20, %.1f at 14" % [seen["W+D20"]["deg"], seen["W+D14"]["deg"]])
		for speed in MID:
			var at := "%d m/s, %d Hz: " % [speed, hz]
			var both: Dictionary = seen["W+D%d" % speed]
			if speed <= 14:
				t.check("W+D turns well from 10, 12 and 14 m/s", both["deg"] >= TURNS.x and both["deg"] <= TURNS.y, at + "%.1f degrees in a second" % both["deg"])
			_near("W+A mirrors W+D", at, seen["W+A%d" % speed]["deg"], -both["deg"], 0.5)
			_near("the same turn at every rate", at, both["deg"], _done[90]["W+D%d" % speed]["deg"], 1.0)
			var ahead: Dictionary = seen["W%d" % speed]
			t.check("the turn takes no speed", both["speed"] >= ahead["speed"] - 0.05, at + "W %.2f, W+D %.2f m/s" % [ahead["speed"], both["speed"]])
			_near("W alone rolls straight on", at, ahead["deg"], 0.0, 0.01)
		_near("ground that steers by itself gets no second push", rate, seen["tube"]["deg"], 0.0, 0.1)
		_near("a look along the path up a bank costs no height", rate, seen["climb_on"]["rise"], seen["climb_off"]["rise"], 0.1)
		t.check("the bank was climbed", seen["climb_off"]["rise"] > 5.0, rate + "%.1f m" % seen["climb_off"]["rise"])
		t.check("a sprint began", seen["sprint"]["boost"] > 1.2, rate + "cruise x%.2f" % seen["sprint"]["boost"])
		t.check("a rolling ball's turn has no jump when a sprint ends", seen["sprint"]["jump"] < MOST_JUMP,
			rate + "largest change of the turn in a tick: %.1f degrees a second" % seen["sprint"]["jump"])


func _near(label: String, at: String, got: float, want: float, within: float) -> void:
	t.check(label, absf(got - want) <= within, at + "got %.3f, want %.3f within %.2f" % [got, want, within])
