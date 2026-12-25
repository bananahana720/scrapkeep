extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-old-rim -> [the rim sends the ball back, 30 m/s]
# PLANT --plant-low-rail -> [nothing on the wall comes between ball and lens]
# PLANT --plant-no-window -> [nothing on the wall comes between ball and lens]
# PLANT --plant-sticky-rim -> [the rim keeps the speed, 30 m/s]

# The rim of the Waking gives a ball back, one floor in each file: this one, _floor2 and _floor3. It is rolled straight out every 30 degrees
# at 10, 20 and 30 m/s with nobody at the controls, on the real floor. Printed: how much of its speed
# it has left when it comes back in over the foot of the rim.
# The ball and the lens stay well before the machinery in the wall the whole time. A carriage may cross the line of sight
# only while its window is open round the ball.
# Evidence limit: straight rolls without a jump, and the look stands still. It says nothing about the picture.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Waking := preload("res://src/boss/waking.gd")
const ClearView := preload("res://src/movement/clear_view_props.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const BallTuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The nearest strut, lamp or hoist in the wall begins out here.
const MACHINERY := 50.0
const SPEEDS := [10.0, 20.0, 30.0]
# What stands before the ball for less than this many seconds is a flicker that nobody sees.
const COVERED_FOR := 0.1
# The least share of its speed that a ball brings back on any floor and in any direction.
const KEEPS := {10.0: 0.6, 20.0: 0.6, 30.0: 0.6}

var t := T.new(get_script().resource_path.get_file().get_basename())
var game
var boss
var ball
var lens_out := 0.0
var ball_out := 0.0
var carriages: Array = []
# The longest time a carriage stood before the ball, in ticks, and all of those ticks.
var covered := 0
var covered_all := 0
# The ticks in which a carriage stood before the ball and its window was open round the ball.
var opened_all := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	carriages = root.find_children("CarriageBody", "MeshInstance3D", true, false)
	if T.plant_active("--plant-low-rail"):
		for body: Node3D in carriages:
			body.position.y -= 8.2
	if T.plant_active("--plant-no-window"):
		ModelKit.hold_silhouette(true)
	var rows := {}
	for speed: float in SPEEDS:
		rows[speed] = []
	for phase in [_floor()]:
		if phase > 1:
			boss.jump_to_phase(phase)
			# The lens comes down with the floor.
			for i in Engine.physics_ticks_per_second:
				await physics_frame
		if T.plant_active("--plant-old-rim"):
			_old_rim()
		for speed: float in SPEEDS:
			var shares: Array[float] = []
			for i in 12:
				shares.append(await _roll(i * TAU / 12.0, speed))
			rows[speed].append_array(shares)
			print("rim floor %d, %2d m/s: least %3d %%, middle %3d %%, all %s" % [phase, speed, 100.0 * shares.min(), 100.0 * _middle(shares),
				" ".join(shares.map(func(s): return str(roundi(100.0 * s))))])
	for speed: float in SPEEDS:
		t.check("the rim sends the ball back, %d m/s" % speed, rows[speed].min() > 0.0, "least %.2f" % rows[speed].min())
		t.check("the rim keeps the speed, %d m/s" % speed, rows[speed].min() >= KEEPS[speed], "least %.2f, wanted %.2f" % [rows[speed].min(), KEEPS[speed]])
	t.check("neither ball nor lens gets behind the machinery", maxf(ball_out, lens_out) < MACHINERY, "ball %.1f m, lens %.1f m from the middle" % [ball_out, lens_out])
	t.check("nothing on the wall comes between ball and lens", carriages.size() == 6 and covered < COVERED_FOR * Engine.physics_ticks_per_second,
		"%d carriages, %d ticks at a stretch, %d in all, and %d with an open window" % [carriages.size(), covered, covered_all, opened_all])
	ModelKit.hold_silhouette(false)
	game.free()
	quit(t.verdict())


func _floor() -> int:
	return 1


static func _middle(shares: Array[float]) -> float:
	var sorted := shares.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


# The share of its speed the ball has on its way in, 0 when it does not come back.
func _roll(angle: float, speed: float) -> float:
	var out := Vector3(sin(angle), 0.0, cos(angle))
	var deck: float = boss.floors.floor_height(boss.phase) if boss.phase < 4 else 0.0
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	boss.floors.next_attack = boss.floors.age + 1000.0
	boss.floors.age = minf(boss.floors.age, 1.0)
	ball.reset_to(boss.arena_center() + Vector3.UP * (deck + 1.02) + out * 25.0, out * speed)
	var went := false
	var stretch := 0
	var trace := PackedStringArray()
	var windows := PackedInt32Array()
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		var flat: Vector3 = (ball.shown_position() - boss.arena_center()) * Vector3(1, 0, 1)
		ball_out = maxf(ball_out, flat.length())
		var eye: Vector3 = game.ctx.camera.cam.global_position
		# The lens needs a moment to follow a ball that was put somewhere else.
		var before := false
		var opened := false
		for body: MeshInstance3D in carriages if i > Engine.physics_ticks_per_second / 5 else []:
			if (body.global_transform * body.get_aabb()).grow(1.0).intersects_segment(eye, ball.shown_position()) == null:
				continue
			if _opens(body, eye):
				opened = true
				continue
			before = true
			if covered_all < 4:
				print("covered: floor %d, %.0f m/s, way %.0f deg, tick %d, ball %s, lens %s, carriage %s" % [boss.phase, speed, rad_to_deg(angle), i,
					ball.shown_position() - boss.arena_center(), eye - boss.arena_center(), body.global_position - boss.arena_center()])
		stretch = stretch + 1 if before else 0
		covered_all += int(before)
		if opened:
			opened_all += 1
			windows.append(i)
		covered = maxi(covered, stretch)
		lens_out = maxf(lens_out, ((game.ctx.camera.cam.global_position - boss.arena_center()) * Vector3(1, 0, 1)).length())
		if windows.size() > 0 and windows[-1] == i - 1:
			_print_windows(speed, angle, windows)
		if ball.shown_position().y < boss.arena_center().y + deck - 2.0 or flat.length() > Waking.PAD_RADIUS + 1.0:
			return 0.0
		went = went or flat.length() > Waking.BANK_IN + 0.5
		if went and i % 3 == 0:
			trace.append("%.1f/%.1f/%.1f" % [flat.length(), ball.shown_position().y - boss.arena_center().y - deck, ball.planar_velocity().length()])
		if went and flat.length() < Waking.BANK_IN - 0.5 and ball.state.velocity.dot(flat) < 0.0:
			_print_windows(speed, angle, windows)
			if T.plant_active("--plant-sticky-rim"):
				return 0.2
			var share: float = ball.planar_velocity().length() / speed
			if share < KEEPS[speed]:
				print("slow: floor %d, %.0f m/s, way %.0f deg, metres out / up / speed: %s" % [boss.phase, speed, rad_to_deg(angle), " ".join(trace)])
			return share
	return 0.0


func _print_windows(speed: float, angle: float, ticks: PackedInt32Array) -> void:
	if ticks.size() > 0:
		print("window: floor %d, %.0f m/s, way %.0f deg, ticks %d to %d" % [boss.phase, speed, rad_to_deg(angle), ticks[0], ticks[-1]])
	ticks.clear()


# Whether a carriage in the line of sight is open round the ball right now: all its paint cuts the window, the window is
# there and lies at the ball, and the carriage stands in the part of the line that it opens. The window tapers out from
# 0.88 of the way to the ball, and keeps what lies under a ball that is higher than the lens.
func _opens(body: MeshInstance3D, eye: Vector3) -> bool:
	for i in body.mesh.get_surface_count():
		var paint := body.get_active_material(i) as ShaderMaterial
		if paint == null or paint.shader != ClearView.PAINT:
			return false
	var window := ModelKit.ball_silhouette()
	var at: Vector3 = ball.shown_position()
	if window.w < BallTuning.RADIUS or Vector3(window.x, window.y, window.z).distance_to(at) > 0.5 * window.w:
		return false
	var box := (body.global_transform * body.get_aabb()).grow(1.0)
	var leaves = box.intersects_segment(at, eye)
	return leaves != null and eye.distance_to(leaves) < 0.88 * eye.distance_to(at) and eye.y > at.y


# A rim that ends where it is upright, as it used to.
func _old_rim() -> void:
	var body: Node = boss.floor_bodies()[boss.phase] if boss.phase < 4 else boss.pad
	var shape: ConcavePolygonShape3D = body.get_node("RimBank").shape
	var kept := PackedVector3Array()
	var faces := shape.get_faces()
	for i in range(0, faces.size(), 3):
		if maxf(faces[i].y, maxf(faces[i + 1].y, faces[i + 2].y)) < 1.0 + 2.9:
			kept.append_array([faces[i], faces[i + 1], faces[i + 2]])
	shape.set_faces(kept)
