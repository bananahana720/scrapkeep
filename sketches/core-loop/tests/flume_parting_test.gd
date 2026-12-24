# smoke: solo timeout=240s fixed-fps=90 (holds on to the pump in its first and second round until the line parts)
# PLANT --plant-late-warning -> [round 1: the warning comes 0.7 s ahead]
# PLANT --plant-still-knot -> [round 2: in the picture the knot is where it should be]
# PLANT --plant-thin-knot -> [round 2: in the picture the knot is thick]
# PLANT --plant-late-knot -> [round 2: the knot is in the picture before half of the warning]
# PLANT --plant-late-red -> [round 2: the line is red from the first picture of the warning]
# PLANT --plant-late-whistle -> [round 2: the whistle comes with the first picture of the warning]
extends SceneTree

# Whoever holds on too long is thrown off and hurt. The line itself says so ahead of time, at the ball, by colour, by shape
# and by ear, since the wheel is out of the picture by then. In the second round the wheel is beside the lens and the rope
# is thin there, so the knot counts from when it is in the picture. Until then the red line and the whistle warn: both are
# there from the first picture of the warning on.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const LineView := preload("res://src/presentation/line_view.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")
# The line is drawn in twenty pieces, so the thickest place is up to half a piece off, and one picture behind.
const PLACE := 0.05
const THICK := 0.9
var t := T.new("flume_parting_test")
var hz := Engine.physics_ticks_per_second
var game
var line


class Listening extends View:
	var whistles: Array[Vector3] = []
	var warned: Swing

	func _play(sound_id: String, at: Vector3, pitch := 1.0, volume_db := 3.0) -> void:
		if sound_id == "threat_whistle" and not (T.plant_active("--plant-late-whistle") and warned.parting() < 0.4):
			whistles.append(at)
		super(sound_id, at, pitch, volume_db)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


# A planted fault in the line's own source, before the first line is made.
func _break(old: String, new: String) -> bool:
	var script := LineView as GDScript
	if script.source_code.count(old) != 1:
		return false
	script.source_code = script.source_code.replace(old, new)
	return script.reload() == OK


func _run() -> void:
	for fault: Array in [["--plant-still-knot", "absf(along - (1.0 - parting))", "absf(along - 0.5)"], ["--plant-thin-knot", "const LENS_THINS := 0.7", "const LENS_THINS := 1.0"],
			["--plant-late-knot", "absf(along - (1.0 - parting))", "absf(along - (1.0 - maxf(0.0, parting * 4.0 - 3.0)))"], ["--plant-late-red", "			if parting > 0.0:", "			if parting > 0.3:"]]:
		if T.plant_active(fault[0]) and not _break(fault[1], fault[2]):
			print("flume_parting_test: DID NOT RUN, there is nothing left to break for %s" % fault[0])
			quit(T.DID_NOT_RUN)
			return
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
	view.warned = driver.swing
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
	# From when the knot is in the picture: how far it is from its place, how thick it is, and how far the warning has come.
	var shown := false
	var shown_from := 1.0
	var astray := 0.0
	var thinnest := INF
	var back := 0
	var red_at_once := false
	var whistle_at_once := false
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
		if knots.size() == 1:
			red_at_once = plain == 0 and red > 0
			whistle_at_once = view.whistles.size() > 0
		var off := absf(knots[-1] - (1.0 - driver.swing.parting()))
		if not shown and off <= PLACE and root.get_camera_3d().is_position_in_frustum((corners[thickest] + corners[thickest + 1]) * 0.5):
			shown = true
			shown_from = driver.swing.parting()
		elif shown:
			back += int(knots[-1] > knots[-2] + 0.001)
		if shown:
			astray = maxf(astray, off)
			thinnest = minf(thinnest, most)
	t.eq(case + ": the line parts in the end", p.kit.line_end, "vent")
	t.check(case + ": the warning comes 0.7 s ahead", began >= 0 and float(blew - began) / hz >= 0.7 - 1.5 / hz, "%.2f s" % (float(blew - began) / hz))
	t.check(case + ": the whole line is red", red > 0 and plain <= red / 20, "%d red, %d not" % [red, plain])
	t.check(case + ": the line is red from the first picture of the warning", red_at_once)
	t.check(case + ": the whistle comes with the first picture of the warning", whistle_at_once)
	if knots.size() > 4:
		if phase == 1:
			t.check(case + ": the knot starts at the wheel", knots[1] > 0.8, "%.2f of the way" % knots[1])
		t.check(case + ": and is at the ball when it parts", knots[-1] < 0.1, "%.2f of the way" % knots[-1])
		t.check(case + ": the knot is in the picture before half of the warning", shown and shown_from <= 0.5, "from %.2f of it on" % shown_from)
		t.check(case + ": in the picture the knot is where it should be", shown and astray <= PLACE, "%.3f of the way off" % astray)
		t.check(case + ": in the picture the knot is thick", shown and thinnest >= THICK, "%.2f m" % thinnest)
		t.check(case + ": it never runs back", shown and back == 0, "%d times" % back)
	t.check(case + ": it knots for most of the warning", knots.size() > hz * 0.6, "%d ticks" % knots.size())
	t.eq(case + ": the danger whistle is heard twice", view.whistles.size(), 2)
	for at in view.whistles:
		beside = maxf(beside, at.distance_to(p.shown_position()))
	t.check(case + ": near the ball", beside < 30.0, "%.1f m" % beside)
	t.check(case + ": none before the warning", not early)
	p.source.hold = {}
