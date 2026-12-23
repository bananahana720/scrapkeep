extends SceneTree

# While a tight rope swings the ball, W alone leaves the turning to the rope, so the swing keeps its speed.
# PLANT --plant-swing-unsaid -> [W on a tight rope keeps the speed of the swing]
# PLANT --plant-swing-at-once -> [the push has no jump when the rope goes slack or is let go]
# PLANT --plant-swing-always -> [W without a rope steers as before, bit for bit]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const AugmentKit := preload("res://src/movement/augment_kit.gd")
const Augments := preload("res://src/movement/augments.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const W := Vector2(0, 1)
const D := Vector2(1, 0)
const WD := Vector2(1, 1)
const SPACING := 90.0
const SETTLE_S := 1.0 / 15.0
const HOLD_S := 1.5
const AFTER_S := 0.5
const SPEED := 23.0
const KEPT := 0.95
# Distance to the tower, angle of the roll off the tower, and how far the look leads the path towards it.
const SWINGS := [[14.0, 20.0, 30.0], [22.0, 20.0, 30.0], [22.0, 40.0, 30.0]]

# The ball rolls towards the grip and the hook does not pull, so the rope hangs through and goes tight again behind it.
const SLACKENS := [14.0, 5.0, 30.0]
# Nearer than the shortest rope: the catch itself is slack.
const NEAR := [2.0, 20.0, 30.0]


class Tower extends StaticBody3D:
	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return Vector3.ZERO


var t := T.new("rope_swing_steer_test")
var _rate := -1
var _tick := 0
var _balls := []
var _done := {}


func _initialize() -> void:
	_what_swings()
	_fades()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	root.add_child(ground)


func _what_swings() -> void:
	var tower := Tower.new()
	tower.add_to_group(Augments.ANCHOR_GROUP)
	root.add_child(tower)
	var machine := Node3D.new()
	root.add_child(machine)
	var far := Vector3(0, 0, 10.0)
	for case in [["the world", null, "", true], ["a Warden", tower, "", true], ["a post", machine, "pole", true],
			["a machine", machine, "", false]]:
		var kit := AugmentKit.new()
		kit.hooked = true
		kit.line_state = Augments.LINE_LATCHED
		kit.on_body = case[1] != null
		kit.anchor_body = case[1]
		kit.grip = case[2]
		kit.rope = 10.0
		t.check("a tight rope swings the ball on what does not give", Augments.swings(kit, far, false) == case[3], case[0])
		kit.rope = 10.4
		t.check("a slack rope does not start a swing", not Augments.swings(kit, far, false), case[0])
		t.check("a swing outlasts a little slack", Augments.swings(kit, far, true) == case[3], case[0])
		kit.rope = 11.0
		t.check("a rope that hangs through ends the swing", not Augments.swings(kit, far, true), case[0])
	var free := AugmentKit.new()
	t.check("no rope swings nothing", not Augments.swings(free, far, true))
	tower.free()
	machine.free()


func _fades() -> void:
	for hz in RATES:
		var state := BallState.new()
		var ticks := 0
		while state.swing < 1.0 and ticks < hz:
			state.swing_on_rope(true, 1.0 / hz)
			ticks += 1
		t.check("the swing takes over in 0.15 s", absf(float(ticks) / hz - 0.15) <= 1.01 / hz, "%d Hz: %.3f s" % [hz, float(ticks) / hz])
		state.swing_on_rope(false, 1.0 / hz)
		t.check("and lets go as slowly", state.swing > 0.85, "%d Hz: %.2f after one tick" % [hz, state.swing])


# Compared balls share a lane: they roll through each other, and the place decides the last bits of a path.
func _ball(name: String, keys: Vector2, more: Dictionary) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	var player := PlayerBall.new()
	world.add_child(player)
	var tuning := Tuning.new()
	tuning.set_value("steer_look", more.get("look", 1.0))
	player.setup(tuning, events, Vector3.ZERO)
	var source := Intent.Scripted.new()
	player.source = source
	var at := Vector3(SPACING * more["lane"], 1.02, 0)
	var way := Vector3(0, 0, -SPEED)
	var tower: Tower = null
	if more.has("swing"):
		var swing: Array = more["swing"]
		tower = Tower.new()
		tower.add_to_group(Augments.ANCHOR_GROUP)
		world.add_child(tower)
		tower.global_position = at + Vector3(0, 5.0, -swing[0])
		way = way.rotated(Vector3.UP, deg_to_rad(swing[1]))
	player.drive_basis = Basis.looking_at(way)
	player.reset_to(at, way)
	_balls.append({"name": name, "keys": keys, "player": player, "source": source, "world": world, "tower": tower,
		"more": more, "path": [], "turns": 0, "step": 0.0, "left": 0.0, "caught": 0.0, "least": 1.0, "tight": 0.0})


func _physics_process(_delta: float) -> bool:
	if _balls.is_empty():
		_rate += 1
		if _rate >= RATES.size():
			_swung()
			quit(t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		for at in SWINGS.size():
			_ball("W%d" % at, W, {"lane": at, "swing": SWINGS[at]})
			_ball("free%d" % at, W, {"lane": at, "swing": SWINGS[at], "look": 0.0})
		_ball("D", D, {"lane": -1, "swing": SWINGS[1]})
		_ball("D_old", D, {"lane": -1, "swing": SWINGS[1], "unsaid": true})
		_ball("WD", WD, {"lane": -2, "swing": SWINGS[1]})
		_ball("WD_old", WD, {"lane": -2, "swing": SWINGS[1], "unsaid": true})
		_ball("slackens", W, {"lane": -4, "swing": SLACKENS, "loose": true})
		_ball("near", W, {"lane": -5, "swing": NEAR, "loose": true})
		_ball("ground", W, {"lane": -3})
		_ball("ground_old", W, {"lane": -3, "unsaid": true})
	_tick += 1
	var hz: int = RATES[_rate]
	for ball in _balls:
		_step(ball, hz)
	if _tick < roundi((SETTLE_S + HOLD_S + AFTER_S) * hz):
		return false
	var seen := {}
	for ball in _balls:
		seen[ball["name"]] = ball
		ball["world"].queue_free()
	_done[hz] = seen
	_balls = []
	return false


func _step(ball: Dictionary, hz: int) -> void:
	var player = ball["player"]
	var more: Dictionary = ball["more"]
	var state = player.state
	var settle := roundi(SETTLE_S * hz)
	var end := settle + roundi(HOLD_S * hz)
	var swings := ball["tower"] != null
	if _tick == settle and swings:
		player.grapple_to(ball["tower"].global_position, Vector3.UP, ball["tower"])
	if more.has("unsaid") or T.plant_active("--plant-swing-unsaid"):
		state.swing = 0.0
	if T.plant_active("--plant-swing-always"):
		state.swing = 0.0 if more.has("unsaid") else 1.0
	if T.plant_active("--plant-swing-at-once"):
		state.swing = roundf(state.swing + (0.49 if player.kit.hooked else -0.49))
	if _tick < settle:
		return
	ball["source"].hold = {"harpoon_held": swings and _tick < end and not more.has("loose"), "move": ball["keys"]}
	if _tick == end:
		ball["left"] = state.velocity.length()
		if swings:
			player.release_grapple()
	var level := Vector3(state.velocity.x, 0, state.velocity.z)
	if swings and level.length() > 0.5:
		var to: Vector3 = ball["tower"].global_position - player.ball_position()
		var side := signf(level.cross(Vector3(to.x, 0, to.z)).y)
		player.drive_basis = Basis.looking_at(level.rotated(Vector3.UP, side * deg_to_rad(more["swing"][2])))
	elif not swings:
		# A look that wanders off the path, as a hand does.
		player.drive_basis = Basis(Vector3.UP, 0.6 * sin(2.0 * _tick / hz))
	var before: float = ball.get("swing", 0.0)
	ball["swing"] = state.swing
	ball["tight"] = maxf(ball["tight"], state.swing)
	if _tick == settle:
		ball["caught"] = state.swing
	else:
		ball["step"] = maxf(ball["step"], absf(state.swing - before))
	ball["least"] = minf(ball["least"], state.swing) if _tick < end else ball["least"]
	var up := signf(state.swing - before)
	if up != 0.0 and up != ball.get("up", 0.0):
		ball["turns"] += 1
		ball["up"] = up
	ball["path"].append(state.velocity)


func _swung() -> void:
	for hz in RATES:
		var seen: Dictionary = _done[hz]
		for at in SWINGS.size():
			var swing: Array = SWINGS[at]
			var name := "%d Hz, tower %.0f m, %.0f degrees off: " % [hz, swing[0], swing[1]]
			var ball: Dictionary = seen["W%d" % at]
			var free: Dictionary = seen["free%d" % at]
			t.check("W on a tight rope keeps the speed of the swing", ball["left"] >= KEPT * free["left"],
				name + "%.1f m/s, without look steering %.1f" % [ball["left"], free["left"]])
			t.check("the swing was a swing", ball["tight"] > 0.99 or T.plant_active("--plant-swing-unsaid"), name + "%.2f" % ball["tight"])
			t.check("the catch takes over at once", ball["caught"] == 1.0, name + "%.2f" % ball["caught"])
			t.check("the push has no jump when the rope goes slack or is let go", ball["step"] <= 1.01 / (0.15 * hz),
				name + "largest change in a tick %.2f" % ball["step"])
			t.check("the rope was let go and steering is back", ball["swing"] == 0.0 or T.plant_active("--plant-swing-always"), name + "%.2f" % ball["swing"])
			t.check("the edge of tight and slack does not flicker", ball["turns"] <= 4, name + "%d turns" % ball["turns"])
		var rate := "%d Hz" % hz
		for name in ["slackens", "near"]:
			var ball: Dictionary = seen[name]
			t.check("a rope that hangs through does not switch hard", ball["step"] <= 1.01 / (0.15 * hz), "%s, %s: %.2f in a tick" % [rate, name, ball["step"]])
			t.check("nor back and forth", ball["turns"] <= 4, "%s, %s: %d turns" % [rate, name, ball["turns"]])
		t.check("the rope hung through after the catch", seen["slackens"]["caught"] == 1.0 and seen["slackens"]["least"] == 0.0,
			"%s: %.2f at the catch, least %.2f" % [rate, seen["slackens"]["caught"], seen["slackens"]["least"]])
		t.check("a slack catch takes nothing over", seen["near"]["caught"] == 0.0, "%s: %.2f" % [rate, seen["near"]["caught"]])
		t.check("A and D on the rope steer as before, bit for bit", seen["D"]["path"] == seen["D_old"]["path"], rate + ", D")
		t.check("A and D on the rope steer as before, bit for bit", seen["WD"]["path"] == seen["WD_old"]["path"], rate + ", W+D")
		t.check("W without a rope steers as before, bit for bit", seen["ground"]["path"] == seen["ground_old"]["path"], rate)
