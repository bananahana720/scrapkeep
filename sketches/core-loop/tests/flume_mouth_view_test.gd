# smoke: solo timeout=300s fixed-fps=90 (flies the ball into and past the pump's mouths and measures what darkens)
# PLANT --plant-late-glass -> [28 m/s, 4.5 m aside, shut: the horn never darkens the picture for long]
# PLANT --plant-no-thinning -> [... the ball stays in sight behind the horn]
# PLANT --plant-no-thinning -> [... the ball stays in sight behind the pump]
# PLANT --plant-second-paint -> [no other rule paints the horn]
# PLANT --plant-second-paint -> [28 m/s, 4.5 m aside, shut: once it thins, the horn does not come back before the ball is past]
extends SceneTree

# How much of the picture a horn covers while the ball flies through or past its mouth, read after the lens has its last
# place in the frame. A part counts while less than 90 % of it is see-through.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const ACROSS := 16
const DOWN := 9
# So much of the picture may be dark, but for one picture.
const DARK := 0.25
const BLINK := 1
const NearLens := preload("res://src/combat/near_lens.gd")
const InSight := preload("res://tests/support/ball_in_sight.gd")
# So much of the ball must be seen past what stands before it.
const SEEN := 0.6
const T := preload("res://tests/support/t.gd")
var t := T.new("flume_mouth_view_test")
var game
var w
var driver
var view
var parts := []
var shapes := {}
var eye: Eye


class LateGlass extends View:
	func _takes_ball(_horn: Node3D, _at: Vector3) -> bool:
		return false


class NoThinning extends View:
	func _wanted_glass(_part: MeshInstance3D, _lens: Vector3, _points: Array[Vector3]) -> float:
		return 0.0


class Eye extends Node:
	var probe
	var rows := []

	func _init() -> void:
		process_priority = 1000

	func _process(_dt: float) -> void:
		if probe != null:
			rows.append(probe.look())


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func look() -> Dictionary:
	var cam: Camera3D = game.camera.cam
	var lens := cam.global_position
	var up := tan(deg_to_rad(cam.fov) * 0.5)
	var hit := 0
	var veil := 0.0
	var near := []
	for part: MeshInstance3D in parts:
		if is_instance_valid(part) and part.is_visible_in_tree() and part.global_transform.origin.distance_to(lens) < 14.0:
			near.append(part)
	for x in ACROSS:
		for y in DOWN:
			var way := cam.global_basis * Vector3(((x + 0.5) / ACROSS * 2.0 - 1.0) * up * 16.0 / 9.0, ((y + 0.5) / DOWN * 2.0 - 1.0) * up, -1.0)
			var passes := 1.0
			for part: MeshInstance3D in near:
				var into: Transform3D = part.global_transform.affine_inverse()
				var from: Vector3 = into * (lens + way * cam.near)
				var to: Vector3 = into * (lens + way * 9.0)
				if not part.get_aabb().intersects_segment(from, to):
					continue
				if not shapes.has(part):
					shapes[part] = part.mesh.generate_triangle_mesh()
				if shapes[part] != null and not shapes[part].intersect_segment(from, to).is_empty():
					passes *= view.glass(part)
			hit += int(passes < 0.9)
			veil += 1.0 - passes
	var total := float(ACROSS * DOWN)
	var horn := _live_horn()
	var into := horn.global_transform.affine_inverse()
	var by: bool = View.HORN_ROOM.intersects_segment(into * lens, into * game.player.shown_position()) != null
	var solid := 0.0
	var painted := 0
	for part: MeshInstance3D in parts:
		if horn.is_ancestor_of(part) and part.name != "Outline" and part.is_visible_in_tree():
			var other: bool = game.combat.view_cover.covers(part)
			painted += int(other)
			solid = maxf(solid, 1.0 if other else 1.0 - view.glass(part))
	return {"share": hit / total, "dark": veil / total, "by": by, "solid": solid, "painted": painted}


# The whole horn with its cap and its thin lines, where the live mouth is.
func _live_horn() -> Node3D:
	var at: Vector3 = driver.pressure.origin + driver.booms.horn_point(driver.booms.live)
	var nearest: Node3D
	for lines: Node3D in view.find_children("Outline", "", true, false):
		var horn := lines.get_parent() as Node3D
		if nearest == null or horn.global_position.distance_to(at) < nearest.global_position.distance_to(at):
			nearest = horn
	return nearest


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
	eye = Eye.new()
	root.add_child(eye)
	for speed: float in [14.0, 20.0, 28.0, 40.0]:
		for aside: float in [0.0, 2.5, 4.5]:
			await _pass(false, speed, aside)
	await _pass(true, 20.0, 0.0)
	await _from_afar()
	game.free()
	await physics_frame
	quit(t.verdict())


func _pass(open: bool, speed: float, aside: float) -> void:
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	driver = w.mount_driver
	view = NoThinning.new() if T.plant_active("--plant-no-thinning") else LateGlass.new() if T.plant_active("--plant-late-glass") else View.new()
	w.add_child(view)
	view.build(w)
	driver.bind_pump(view)
	parts.clear()
	shapes.clear()
	for horn in view.find_children("Horn*", "", true, false):
		if horn is MeshInstance3D and horn.mesh != null:
			parts.append(horn)
		parts.append_array(horn.find_children("*", "MeshInstance3D", true, false).filter(func(p): return p.mesh != null and p not in parts))
	if T.plant_active("--plant-second-paint"):
		for part: MeshInstance3D in parts:
			part.remove_meta(NearLens.OWN_RULE)
	game.player.reset_to(driver.pressure.origin + Vector3.RIGHT * 27.0 + Vector3.UP * 1.05)
	await _frames(20)
	# Beside the mouth, the horn stays: no blow tears it off.
	var before: Vector3 = driver.booms.facing(driver.booms.live).slide(Vector3.UP).normalized()
	var core: Vector3 = driver.core_point()
	var at := core + before * 14.0 + before.cross(Vector3.UP) * aside
	at.y = driver.pressure.origin.y + 1.05
	if open:
		w.posture_model().stagger_seconds = 6.0
		w.apply_posture_hit({"gain": 100.0, "lift": true})
	game.player.reset_to(at, -before * speed)
	game.camera.snap(-before)
	await _frames(2)
	eye.rows.clear()
	eye.probe = self
	await _frames(roundi(Engine.physics_ticks_per_second * 1.8))
	eye.probe = null
	var most := 0.0
	var dark := 0.0
	var over := 0
	var longest := 0
	var back := 0.0
	var painted := 0
	var thinnest := 1.0
	var thinning := false
	for row in eye.rows:
		painted += row.painted
		if row.by:
			# What was thin when the pass began may turn solid first.
			thinning = thinning or row.solid < thinnest - 0.001
			back = maxf(back, row.solid - thinnest) if thinning else back
			thinnest = minf(thinnest, row.solid) if thinning else row.solid
		most = maxf(most, row.share)
		dark = maxf(dark, row.dark)
		over = over + 1 if row.dark > DARK else 0
		longest = maxi(longest, over)
	var case := "%.0f m/s, %.1f m aside, %s" % [speed, aside, "open" if open else "shut"]
	t.check(case + ": the lens saw the horn", most > 0.05, "%.0f %%" % (most * 100.0))
	t.check(case + ": the horn never darkens the picture for long", longest <= BLINK,
			"at most %.0f %% dark, over a quarter for %d pictures on end" % [dark * 100.0, longest])
	t.eq("no other rule paints the horn", painted, 0)
	t.check(case + ": once it thins, the horn does not come back before the ball is past", back <= 0.001, "by %.2f" % back)


# The lens far behind the ball, and the horn or the pump itself between the two.
func _from_afar() -> void:
	var sight := InSight.new()
	var own: Array = view.find_children("*", "MeshInstance3D", true, false).filter(func(part: Node) -> bool: return part.get_meta(NearLens.OWN_RULE, false))
	var foot: Vector3 = driver.pressure.origin
	var mouth: Vector3 = (foot + driver.booms.horn_point(driver.booms.live)) * Vector3(1, 0, 1) + Vector3.UP * foot.y
	game.player.source.hold = {}
	game.camera.process_mode = Node.PROCESS_MODE_DISABLED
	for what: Array in [["horn", mouth, foot.direction_to(mouth).cross(Vector3.UP), 7.0], ["pump", foot, foot.direction_to(mouth).rotated(Vector3.UP, PI / 3.0), 13.0]]:
		for far: float in [15.0, 20.0, 25.0]:
			var ball: Vector3 = what[1] + what[2] * float(what[3]) + Vector3.UP * 1.05
			var lens: Vector3 = ball - what[2] * far + Vector3.UP * 3.0
			var cam: Camera3D = game.camera.cam
			var least := 1.0
			var unthinned := 1.0
			for tick in Engine.physics_ticks_per_second:
				game.player.reset_to(ball)
				cam.global_position = lens
				cam.look_at(ball)
				await _frames(1)
				if tick > Engine.physics_ticks_per_second / 3 and tick % 10 == 0:
					least = minf(least, sight.share(lens, ball, own, view.glass))
					unthinned = minf(unthinned, sight.share(lens, ball, own, func(_part: Node) -> float: return 0.0))
			var case := "lens %.0f m off" % far
			t.check("%s: the %s does stand before the ball" % [case, what[0]], unthinned < SEEN, "%.0f %% of it free" % (unthinned * 100.0))
			t.check("%s: the ball stays in sight behind the %s" % [case, what[0]], least >= SEEN, "%.0f %%" % (least * 100.0))
	game.camera.process_mode = Node.PROCESS_MODE_INHERIT
