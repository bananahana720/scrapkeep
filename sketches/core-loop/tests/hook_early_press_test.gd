# smoke: fixed-fps=90
extends SceneTree

# A hook press a little too early is not lost. The hook flies at once, along the look, and is home after 0.6 s. While
# the key stays down it takes what comes into reach near that line, and only the marked target if one was marked. A new
# press counts at once. An empty throw changes nothing about the ball and is told once, when it is home.
# PLANT --plant-forgets -> [a target that comes into reach is hooked]
# PLANT --plant-tap-throws -> [a tap stays an empty throw]
# PLANT --plant-takes-all -> [a target off the line is left alone]
# PLANT --plant-takes-all -> [nothing but the marked target is taken]
# PLANT --plant-into-the-sand -> [a look onto the ground ahead sends the hook on over it]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const BALL := Vector3(0.0, 200.0, 0.0)
const SPEED := Vector3(0.0, 0.0, -14.0)
const NEVER := 99.0
# The winch adds 45 m/s in a second, gravity and the drag of the air a little.
const PULL := 75.0

var t: T
var _player
var _source := Intent.Scripted.new()
var _ahead: StaticBody3D
var _aside: StaticBody3D
var _floor: StaticBody3D
var _dry: Array[int] = []
var _misses := 0
var _fails: Array[String] = []
var _tick := 0


func _initialize() -> void:
	t = T.new("hook_early_press_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3.ZERO)
	_player.source = _source
	_ahead = _machine(Vector3(0.0, 0.0, -48.0))
	_aside = _machine(Vector3(14.0, 0.0, -46.0))
	_floor = _ground()
	events.line_state_changed.connect(func(state: String, _target, _at, _cause):
		if state == "dry_fire":
			_dry.append(_tick)
		_misses += int(state == "chain_miss"))
	events.verb_failed.connect(func(verb: String, reason: String, _at): _fails.append("%s %s" % [verb, reason]))
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _rate(hz)
	quit(t.verdict())


func _rate(hz: int) -> void:
	var rate := "%d Hz" % hz
	var tick := 2.01 / hz
	for comes: float in [0.15, 0.3, 0.55]:
		var seen := await _press({"comes": comes})
		t.check("a target that comes into reach is hooked", seen.body == _ahead and absf(seen.hooked - comes) <= tick,
			"%s, in reach after %.2f s: hooked after %.3f s" % [rate, comes, seen.hooked])
		t.check("and nothing says it was empty", _dry.is_empty() and _misses == 0 and _fails.is_empty(), "%s: %s %s" % [rate, _dry, _fails])
		t.check("the pull starts at the catch and nothing jumps", seen.jolt <= PULL / hz, "%s: %.2f m/s in one tick" % [rate, seen.jolt])
	var soon := await _press({"comes": 0.03})
	t.check("in reach within a tap, a held press still hooks it", soon.body == _ahead and soon.hooked <= FeelTuning.live().hook_tap_s + tick,
		"%s: after %.3f s" % [rate, soon.hooked])
	var late := await _press({"comes": 0.7})
	t.check("once the hook is home the press is over", late.body == null, rate)
	t.check("and is told as empty once, at its end", _dry.size() == 1 and absf(float(_dry[0]) / hz - FeelTuning.live().empty_throw_s) <= tick \
		and _misses == 1 and _fails == ["harpoon no_aim"], "%s: ticks %s, %s" % [rate, _dry, _fails])
	var free := await _press({"throws": false})
	t.check("an empty throw leaves speed and course alone", late.velocity.distance_to(free.velocity) <= 0.001,
		"%s: %s, without a throw %s" % [rate, late.velocity, free.velocity])
	var tap := await _press({"comes": 0.05, "up": 0.08})
	t.check("a tap stays an empty throw", tap.body == null and _dry.size() == 1 and _misses == 1, "%s: hooked %s, ticks %s" % [rate, tap.body, _dry])
	var gone := await _press({"comes": 0.4, "up": 0.3})
	t.check("letting go, the hook takes nothing any more", gone.body == null and _dry.size() == 1, "%s: hooked %s, ticks %s" % [rate, gone.body, _dry])
	var side := await _press({"comes": 0.3, "target": _aside})
	t.check("a target off the line is left alone", side.body == null, "%s: hooked %s" % [rate, side.body])
	var marked := await _press({"comes": 0.3, "mark": _aside})
	t.check("nothing but the marked target is taken", marked.body == null, "%s: hooked %s" % [rate, marked.body])
	marked = await _press({"comes": 0.3, "mark": _aside, "target": _aside})
	t.check("and the marked one is", marked.body == _aside, "%s: hooked %s" % [rate, marked.body])
	for again: float in [0.2, 0.5, 0.65]:
		var second := await _press({"comes": again - 0.02, "target": _aside, "again": again})
		t.check("a new press counts at once, out, on the way home or just home", second.body == _aside and absf(second.hooked - again) <= tick,
			"%s, pressed again after %.2f s: hooked after %.3f s" % [rate, again, second.hooked])
	var renewed := await _press({"again": 0.4})
	t.check("a new press into nothing starts from the ball", _dry.size() == 1 and absf(float(_dry[0]) / hz - 0.4 - FeelTuning.live().empty_throw_s) <= tick \
		and renewed.restarted <= tick, "%s: ticks %s, hook %.3f s out after the new press" % [rate, _dry, renewed.restarted])
	var low := await _press({"look": Vector3(0.0, -0.3, -1.0), "floor": true})
	var off := rad_to_deg(Vector3.FORWARD.angle_to(low.way))
	t.check("a look onto the ground ahead sends the hook on over it", low.reach > 40.0 and low.way.y > 0.0 and off < Harpoon.EMPTY_OFF_DEG,
		"%s: flies %.1f m, %.1f degrees off the way ahead" % [rate, low.reach, off])
	low = await _press({"look": Vector3(0.0, -0.3, -1.0), "floor": true, "comes": 0.3})
	t.check("and it still takes what comes into reach ahead", low.body == _ahead, "%s: %s" % [rate, low.body])
	var wound := await _press({"comes": 0.3, "winding": 0.08})
	t.check("also when the rope was still being wound up", wound.body == _ahead and _dry.is_empty(), "%s: %s, ticks %s" % [rate, wound.body, _dry])


# Rolls on at 14 m/s and presses with nothing in reach. `target` comes into reach `comes` seconds later, the key goes up
# after `up` seconds, `again` is a second press, `mark` a machine marked as too far.
func _press(plan: Dictionary) -> Dictionary:
	var hz := Engine.physics_ticks_per_second
	var kit = _player.kit
	var target: Node3D = plan.get("target", _ahead)
	var up: float = plan.get("up", NEVER)
	var again: float = plan.get("again", NEVER)
	_player.release_grapple()
	_source.hold = {}
	_source.press = {}
	_player.chain.reset()
	kit.aim = Augments.no_aim()
	await physics_frame
	await physics_frame
	_player.reset_to(BALL, SPEED)
	_floor.collision_layer = Augments.WORLD_MASK if plan.has("floor") else 0
	kit.look = plan.get("look", Vector3.FORWARD).normalized()
	kit.look_from = BALL + Vector3(0.0, 0.0, 6.0)
	kit.shown_aim = {}
	kit.view_aim = {}
	if plan.has("mark"):
		kit.aim["beyond"] = {"body": plan.mark, "point": plan.mark.global_position, "normal": Vector3.BACK, "far": 0.1}
	kit.rewind_left = plan.get("winding", 0.0)
	_dry.clear()
	_misses = 0
	_fails.clear()
	var seen := {"body": null, "hooked": -1.0, "jolt": 0.0, "velocity": Vector3.ZERO, "restarted": NEVER, "way": Vector3.DOWN, "reach": 0.0}
	var let_go := false
	var twice := false
	var before: Vector3 = SPEED
	for tick in roundi(1.2 * hz):
		_tick = tick
		var at := float(tick) / hz
		if at >= plan.get("comes", NEVER):
			kit.aim = {"state": Augments.AIM_BODY, "point": target.global_position, "normal": Vector3.BACK, "body": target}
		_source.press = {}
		_source.hold = {"harpoon_held": at < up and plan.get("throws", true)}
		if tick == 0 and plan.get("throws", true):
			_source.press = {"harpoon_pressed": true}
		elif at >= up and not let_go:
			let_go = true
			_source.press = {"harpoon_released": true}
		elif at >= again and not twice:
			twice = true
			_source.press = {"harpoon_pressed": true}
		if T.plant_active("--plant-forgets"):
			kit.empty_held = false
		if T.plant_active("--plant-tap-throws") and kit.empty_age >= 0.0:
			kit.empty_age = maxf(kit.empty_age, FeelTuning.live().hook_tap_s)
		if T.plant_active("--plant-into-the-sand"):
			kit.empty_way = kit.look
			kit.empty_reach = 4.0
		if T.plant_active("--plant-takes-all"):
			kit.empty_mark = {}
			kit.empty_way = _player.ball_position().direction_to(target.global_position)
		await physics_frame
		if tick == 1:
			seen.way = kit.empty_way
			seen.reach = kit.empty_reach
		if twice and seen.restarted == NEVER:
			seen.restarted = kit.empty_age
		var now: Vector3 = _player.state.velocity
		seen.jolt = maxf(seen.jolt, now.distance_to(before))
		before = now
		seen.velocity = now
		if kit.hooked and seen.body == null:
			seen.body = kit.anchor_body
			seen.hooked = at
		if seen.body != null and at >= seen.hooked + 0.1:
			break
	return seen


func _ground() -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200.0, 2.0, 200.0)
	body.add_child(shape)
	body.collision_layer = 0
	body.collision_mask = 0
	root.add_child(body)
	body.global_position = BALL + Vector3.DOWN * 2.2
	return body


func _machine(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Augments.ENEMY_MASK
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	body.add_child(shape)
	body.add_to_group("enemy")
	root.add_child(body)
	body.global_position = BALL + at
	return body
