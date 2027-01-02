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
# From the middle of the collar to its edge, before it grows.
const COLLAR_M := 0.34
var t := T.new("flume_parting_test")
var hz := Engine.physics_ticks_per_second
var game
var line


class Listening extends View:
	var creaks: Array[Vector3] = []

	func _play(sound_id: String, at: Vector3, pitch := 1.0, volume_db := 3.0) -> void:
		if sound_id == "guard_creak":
			creaks.append(at)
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


# How much of the way from the ball to the wheel the picture shows.
func _seen_end(corners: PackedVector3Array) -> float:
	var cam: Camera3D = game.camera.cam
	for i in range(corners.size() - 2, 0, -2):
		var at := (corners[i] + corners[i + 1]) * 0.5
		if not cam.is_position_behind(at) and root.get_visible_rect().has_point(cam.unproject_position(at)):
			return float(i) / (corners.size() - 2)
	return 0.0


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
	var ends: Array[float] = []
	var unseen := 0
	var beside := 0.0
	var early := false
	# The widest step in the drawn width from one piece to the next, and how far the knot ends from the collar.
	var jump := 1.0
	var short_of := INF
	# Between the collar and the ball only a thin core goes on, straight.
	var core := 0.0
	var bent := 0.0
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
			early = early or not view.creaks.is_empty()
			continue
		if began < 0:
			began = tick
			continue
		var drawn: Array = line.cable.mesh.surface_get_arrays(0)
		var corners: PackedVector3Array = drawn[Mesh.ARRAY_VERTEX]
		var colours: PackedColorArray = drawn[Mesh.ARRAY_COLOR]
		var thickest := 0
		var most := 0.0
		var before := 0.0
		var shown: LineView = line
		for i in range(0, corners.size(), 2):
			var wide := corners[i].distance_to(corners[i + 1])
			# Nearer to the lens the line runs out, which is no swelling.
			# It gets thin inside the collar, where nobody sees the step.
			var middle := (corners[i] + corners[i + 1]) * 0.5
			var hidden := middle.distance_to(shown.collar_seat().origin) < COLLAR_M * shown.collar_seat().basis.x.length()
			if not hidden and minf(wide, before) > 0.05 and shown.rope_share(middle) > 0.99:
				jump = maxf(jump, maxf(wide, before) / minf(wide, before))
			before = wide
			if wide > most:
				most = wide
				thickest = i
			red += int(colours[i].is_equal_approx(Palette.HAZARD))
			plain += int(not colours[i].is_equal_approx(Palette.HAZARD))
		knots.append(float(thickest) / (corners.size() - 2))
		ends.append(_seen_end(corners))
		unseen += int(knots[-1] > ends[-1])
		var from := (corners[0] + corners[1]) * 0.5
		var reach := from.distance_to(shown.collar_seat().origin)
		core = 0.0
		for i in range(0, corners.size(), 2):
			var at := (corners[i] + corners[i + 1]) * 0.5
			if at.distance_to(from) > reach - 0.4:
				break
			core = maxf(core, corners[i].distance_to(corners[i + 1]) / most)
			if knots.size() > hz * 0.2:
				bent = maxf(bent, at.distance_to(Geometry3D.get_closest_point_to_segment(at, from, shown.collar_seat().origin)))
		short_of = ((corners[thickest] + corners[thickest + 1]) * 0.5).distance_to(shown.collar_seat().origin)
	t.eq(case + ": the line parts in the end", p.kit.line_end, "vent")
	t.check(case + ": the warning comes 0.7 s ahead", began >= 0 and float(blew - began) / hz >= 0.7 - 1.5 / hz, "%.2f s" % (float(blew - began) / hz))
	t.check(case + ": the whole line is red", red > 0 and plain <= red / 20, "%d red, %d not" % [red, plain])
	if knots.size() > 4:
		# In round 1 the whole line is in the picture, up to the wheel. In round 2 the wheel hangs over the lens.
		t.check(case + ": the knot starts where the line comes into the picture", knots[1] > ends[1] - 0.2, "%.2f of the way, seen up to %.2f" % [knots[1], ends[1]])
		t.eq(case + ": the knot is in the picture all the time", unseen, 0)
		t.check(case + ": and is in the collar at the ball when it parts", short_of < 0.8, "%.1f m off, %.2f of the way" % [short_of, knots[-1]])
		var _smooth := t.check(case + ": it swells without a step", jump < 1.3, "%.2f times as wide as its neighbour" % jump)
		var _thin := t.check(case + ": behind the collar it is thin at once", core > 0.0 and core < 0.35, "%.2f of the knot's width" % core)
		var _straight := t.check(case + ": and runs straight to the ball", bent < 0.06, "%.2f m off" % bent)
		var back := 0
		for i in range(1, knots.size()):
			back += int(knots[i] > knots[i - 1] + 0.001)
		t.eq(case + ": it never runs back", back, 0)
	t.check(case + ": it knots for most of the warning", knots.size() > hz * 0.6, "%d ticks" % knots.size())
	t.eq(case + ": the line creaks twice", view.creaks.size(), 2)
	for at in view.creaks:
		beside = maxf(beside, at.distance_to(p.shown_position()))
	t.check(case + ": near the ball", beside < 30.0, "%.1f m" % beside)
	t.check(case + ": none before the warning", not early)
	p.source.hold = {}
