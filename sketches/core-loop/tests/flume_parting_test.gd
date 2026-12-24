# smoke: solo timeout=240s fixed-fps=90 (holds on to the pump in its first and second round until the line parts)
# PLANT --plant-late-warning -> [round 1: the warning comes 0.7 s ahead]
extends SceneTree

# Whoever holds on too long is thrown off and hurt. The line itself says so ahead of time, at the ball, by colour, by shape
# and by ear, since the wheel is out of the picture by then.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const LineView := preload("res://src/presentation/line_view.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("flume_parting_test")
var hz := Engine.physics_ticks_per_second
var game
var line


class Listening extends View:
	var whistles: Array[Vector3] = []

	func _play(sound_id: String, at: Vector3, pitch := 1.0, volume_db := 3.0) -> void:
		if sound_id == "threat_whistle":
			whistles.append(at)
		super(sound_id, at, pitch, volume_db)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


func _run() -> void:
	for phase in [1, 2, 3]:
		var swing := Swing.new()
		swing.phase = phase
		t.check("round %d burns no faster than its warning" % phase, swing.fuse_seconds() >= 0.7 - 0.001, "%.2f s" % swing.fuse_seconds())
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
	line = game.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.get_script() == LineView)[0]
	await _hold(1)
	await _hold(2)
	game.free()
	await physics_frame
	quit(t.verdict())


func _hold(phase: int) -> void:
	var case := "round %d" % phase
	var p = game.player
	p.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var w = game.flow.warden
	var driver = w.mount_driver
	# A changed count of pieces moves the fight on. That has to be over before the round is set.
	w.posture_model().chunks = 4 - phase
	await _frames(12)
	driver.swing.phase = phase
	driver.swing.return_left = 0.0
	driver.swing.turn = -1.0 if phase == 2 else 0.0
	var view := Listening.new()
	w.add_child(view)
	view.build(w)
	driver.bind_pump(view)
	var out := Vector3.RIGHT.rotated(Vector3.UP, driver.arm_yaw)
	var way := Vector3.UP.cross(out)
	p.reset_to(driver.pressure.origin + out * 24.0 + Vector3.UP * 1.05, way * 18.0)
	game.camera.snap(way)
	await _frames(1)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	game.run.hp = game.run.max_hp
	var began := -1
	var blew := -1
	var red := 0
	var plain := 0
	var knots: Array[float] = []
	var beside := 0.0
	var early := false
	for tick in hz * 9:
		await _frames(1)
		var v: Vector3 = p.planar_velocity()
		if v.length() > 3.0:
			game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-v.x, -v.z), deg_to_rad(200.0) / hz)
		driver.pressure.warning = 0.0
		if not p.kit.hooked:
			blew = tick
			break
		if "--plant-late-warning" in OS.get_cmdline_user_args() and driver.swing.parting() < 0.5:
			continue
		if driver.swing.parting() <= 0.0:
			early = early or not view.whistles.is_empty()
			continue
		if began < 0:
			began = tick
			continue
		var drawn: Array = line.cable.mesh.surface_get_arrays(0)
		var corners: PackedVector3Array = drawn[Mesh.ARRAY_VERTEX]
		var colours: PackedColorArray = drawn[Mesh.ARRAY_COLOR]
		var thickest := 0
		var most := 0.0
		for i in range(0, corners.size(), 2):
			var wide := corners[i].distance_to(corners[i + 1])
			if wide > most:
				most = wide
				thickest = i
			red += int(colours[i].is_equal_approx(Palette.HAZARD))
			plain += int(not colours[i].is_equal_approx(Palette.HAZARD))
		knots.append(float(thickest) / (corners.size() - 2))
	t.eq(case + ": the line parts in the end", p.kit.line_end, "vent")
	t.check(case + ": the warning comes 0.7 s ahead", began >= 0 and float(blew - began) / hz >= 0.7 - 1.5 / hz, "%.2f s" % (float(blew - began) / hz))
	t.check(case + ": the whole line is red", red > 0 and plain <= red / 20, "%d red, %d not" % [red, plain])
	if knots.size() > 4:
		t.check(case + ": the knot starts at the wheel", knots[1] > 0.8, "%.2f of the way" % knots[1])
		t.check(case + ": and is at the ball when it parts", knots[-1] < 0.1, "%.2f of the way" % knots[-1])
		var back := 0
		for i in range(1, knots.size()):
			back += int(knots[i] > knots[i - 1] + 0.001)
		t.eq(case + ": it never runs back", back, 0)
	t.check(case + ": it knots for most of the warning", knots.size() > hz * 0.6, "%d ticks" % knots.size())
	t.eq(case + ": the danger whistle is heard twice", view.whistles.size(), 2)
	for at in view.whistles:
		beside = maxf(beside, at.distance_to(p.shown_position()))
	t.check(case + ": near the ball", beside < 30.0, "%.1f m" % beside)
	t.check(case + ": none before the warning", not early)
	p.source.hold = {}
