# smoke: solo timeout=240s fixed-fps=90 (throws the hook at the pump early and late, in every round)
extends SceneTree

# However the ball comes and wherever the wheel hangs, the pump winds within a second of the line going tight. A line that
# went on while a mouth still stood open holds, and winds within a second of that shutting, without a jolt for the ball.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const SOON := 1.0
const OPEN_FOR := 1.5
# A line that pulls as it should changes the ball's speed by about half a metre a second in one tick.
const JOLT := 3.0
# So much the ball may feel in the tick in which the mouth shuts. The turning wheel alone gives it 0.6.
const SHUTS := 1.0
# This near the pump, and slower than this for so long, the ball sticks.
const NEAR := 13.0
const STICKS := 2.0
const STUCK_FOR := 0.5
# Nothing the line does makes the ball faster than this. In the second round the wheel climbs and takes it along. Nobody may
# be thrown, and JOLT measures that in every tick; speed that builds up evenly may go this high, but no higher.
const FASTEST: Array[float] = [0.0, 28.0, 38.0]
# The view turns after the ball's way no faster than this, in degrees a second.
const TURNS := 200.0
var t := T.new("flume_early_hook_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp
		if driver != null:
			driver.pressure.warning = 0.0


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	for round_no: int in [1, 2, 3]:
		for open: bool in [true, false]:
			for speed: float in [12.0, 20.0, 30.0]:
				for apart: float in [0.0, 90.0, 180.0, -90.0]:
					await _hook(round_no, open, speed, apart)
			for speed: float in [12.0, 20.0]:
				for straight: bool in [true, false]:
					await _near(round_no, open, speed, straight)
	game.free()
	await physics_frame
	quit(t.verdict())


# A fresh fight, moved on to its round by tearing horns off, with the wheel back in its place.
func _begin(round_no: int) -> void:
	game.player.source.hold = {}
	game.player.release_grapple()
	driver = null
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(3)
	w = game.flow.warden
	driver = w.mount_driver
	_place(12.0)
	for i in hz:
		await _frames(1)
		if driver.clock > 0.0:
			break
	for lost in round_no - 1:
		w.posture_model().chunks -= 1
		await _frames(2)
	driver.swing.catch_crest()
	driver.swing.return_left = 0.0
	driver.swing.turn = -1.0 if round_no == 2 else 0.0
	_place(12.0)
	await _frames(4)


# The mouth opens on the far side of the pump, or the ball would stand in it from the start.
func _open_far() -> void:
	var booms = driver.booms
	booms.yaw = 2.0 + PI - booms.live * TAU / booms.COUNT
	w.posture_model().stagger_seconds = OPEN_FOR
	w.apply_posture_hit({"gain": 100.0, "lift": true})


# On the drum's floor, in the last round far enough out for the wheel to be there, moving round the pump.
func _place(speed: float) -> Vector3:
	var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
	var way := Vector3.UP.cross(out)
	game.player.reset_to(driver.pressure.origin + out * (26.0 if driver.swing.phase == 3 else 22.0) + Vector3.UP * 1.05, way * speed)
	game.camera.snap(way)
	return way


func _hook(round_no: int, open: bool, speed: float, apart: float) -> void:
	await _begin(round_no)
	var case := "round %d, horn %s, %.0f m/s, wheel %.0f degrees off" % [round_no, "open" if open else "shut", speed, apart]
	var p = game.player
	if open:
		_open_far()
	driver.arm_yaw = 2.0 + deg_to_rad(apart)
	_place(speed)
	await _frames(1)
	if not t.check(case + ": set up", driver.swing.phase == round_no and w.staggered() == open and w.harpoon_anchor,
			"phase %d, open %s, wheel there %s" % [driver.swing.phase, w.staggered(), w.harpoon_anchor]):
		return
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	var from := -1.0
	var winds := -1.0
	var least := 9.0
	var jolt := 0.0
	var push := 0.0
	var was: Vector3 = p.state.velocity
	var pieces: int = w.posture_model().chunks
	var end := ""
	for tick in roundi(hz * (OPEN_FOR + SOON + 1.5)):
		var stood_open: bool = w.staggered()
		await _frames(1)
		var v: Vector3 = p.state.velocity
		if w.posture_model().chunks != pieces:
			end = "went into the horn"
			break
		if not p.kit.hooked:
			end = "line gone: " + str(p.kit.line_end)
			break
		if stood_open and not w.staggered():
			jolt = v.distance_to(was)
		push = maxf(push, v.length() - was.length())
		was = v
		var flat := Vector3(v.x, 0.0, v.z)
		if flat.length() > 3.0:
			game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-v.x, -v.z), deg_to_rad(TURNS) / hz)
		var gap: float = p.kit.rope - p.shown_position().distance_to(driver.grip_point())
		if from < 0.0 and not w.staggered() and (open or gap <= driver.swing.SLACK):
			from = float(tick) / hz
		if from >= 0.0:
			least = minf(least, driver.swing.lift)
			if driver.swing.lift >= least + 0.02:
				winds = float(tick) / hz - from
				break
	# Drawn straight through the open mouth is an end of its own, and a good one.
	if end != "went into the horn":
		t.check(case + ": it winds", winds >= 0.0 and winds <= SOON, "%.2f s %s" % [winds, end])
	t.check(case + ": the wheel does not fling the ball", push <= JOLT, "%.1f m/s in one tick" % push)
	if open:
		t.check(case + ": no jolt when the mouth shuts", jolt <= SHUTS, "%.1f m/s" % jolt)


# The line goes on right beside the pump, going round it or straight at it, and is held until it parts by itself. The ball
# neither sticks there nor is flung away. In the last round the wheel is not there for a ball this near.
func _near(round_no: int, open: bool, speed: float, straight: bool) -> void:
	await _begin(round_no)
	var case := "round %d, horn %s, %.0f m/s %s from %.0f m" % [round_no, "open" if open else "shut", speed, "straight at it" if straight else "round it", NEAR]
	var p = game.player
	if open:
		_open_far()
	var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
	var way := -out if straight else Vector3.UP.cross(out)
	p.reset_to(driver.pressure.origin + out * NEAR + Vector3.UP * 1.05, way * speed)
	game.camera.snap(way)
	await _frames(2)
	if round_no == 3:
		t.check(case + ": no wheel to hook", not w.harpoon_anchor)
		return
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	var top := 0.0
	var jolt := 0.0
	var still := 0
	var stuck := 0
	var jerks := 0
	var jerked := false
	var seconds := 0.0
	var pieces: int = w.posture_model().chunks
	var end := "still on the line"
	var was: Vector3 = p.state.velocity
	for tick in hz * 12:
		await _frames(1)
		if not p.kit.hooked or w.posture_model().chunks != pieces:
			end = "through the horn" if w.posture_model().chunks != pieces else str(p.kit.line_end)
			break
		var v: Vector3 = p.state.velocity
		seconds = float(tick) / hz
		top = maxf(top, v.length())
		# Running into the skirt stops a ball. Only what makes it faster is a throw.
		jolt = maxf(jolt, v.length() - was.length())
		was = v
		jerks += int(driver.jerk() != 0.0 and not jerked)
		jerked = driver.jerk() != 0.0
		still = still + 1 if v.length() < STICKS else 0
		stuck = maxi(stuck, still)
		var flat := Vector3(v.x, 0.0, v.z)
		if flat.length() > 3.0:
			game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-v.x, -v.z), deg_to_rad(TURNS) / hz)
	var from: Vector3 = p.shown_position() - driver.pressure.origin
	print("NEAR %s: top speed %.1f m/s, biggest push in a tick %.1f, stood still %.2f s, line ends after %.1f s: %s, ball then %.1f m from the pump at %.1f m/s, %.1f m up" % [
			case, top, jolt, float(stuck) / hz, seconds, end, Vector2(from.x, from.z).length(), p.state.velocity.length(), from.y - 1.05])
	t.check(case + ": it does not stick", stuck <= STUCK_FOR * hz, "%.2f s" % (float(stuck) / hz))
	t.check(case + ": it is not flung away", top <= FASTEST[round_no] and jolt <= JOLT, "top %.1f m/s, %.1f m/s in one tick" % [top, jolt])
	# Whoever hangs on the wrong way round stays on the line until the steering turns, and the wheel jerks to say so.
	t.check(case + ": the line comes to an end by itself, or the wheel says no", end != "still on the line" or jerks > 5, "%s, %d jerks" % [end, jerks])
