# smoke: solo timeout=300s fixed-fps=90 (the last blow at three speeds in four directions)
extends SceneTree

# After the last blow the tower and the housing come down beside the ball's way: neither takes speed from it, and once they
# lie still everything drawn is solid and nothing else is.
# `-- --from=0..3` runs one direction alone.
# PLANT --plant-hollow-wreck -> [what is drawn is solid]
# PLANT --plant-raised-pipe -> [the pipe that sank stays out of sight]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
const Wreck := preload("res://src/combat/flume_wreck.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")
const RAYS := 120
# A round piece is a hull with flat sides, and ribs stand out from the models.
const APART := 1.3
var t := T.new("flume_wreck_test")
var game
var hz := Engine.physics_ticks_per_second


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _frames(3)
	var only := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):
			only = int(arg.trim_prefix("--from="))
	for n in 4:
		if only >= 0 and n != only:
			continue
		await _win([21.0, 26.0, 33.0][n % 3], n * PI * 0.5)
	game.free()
	await physics_frame
	quit(t.verdict())


func _win(speed: float, yaw: float) -> void:
	var case := "%.0f m/s, from side %d" % [speed, roundi(rad_to_deg(yaw))]
	game.player.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var w = game.flow.warden
	# A game without a picture builds no looks.
	var view := View.new()
	w.add_child(view)
	view.build(w)
	var driver = w.mount_driver
	driver.bind_pump(view)
	var park: Node = w.world_root
	game.ctx.spawner.strike(w, "ram", 400.0)
	await _frames(1)
	var middle: Vector3 = driver.pressure.origin
	game.player.reset_to(middle + Vector3(20.0, 1.05, 20.0))
	# The first two horns go the way the game takes them. The Warden looks at every tick which ones are left.
	for n in 2:
		w.apply_posture_hit({"gain": 100.0, "lift": true})
		w.apply_posture_hit({"shatter": true, "take": 1, "dealt": 0.0})
		await _frames(1)
	w.hp = w.max_hp / 3.0
	driver.pressure.change(null)
	driver.swing.catch_crest()
	driver.swing.return_left = 0.0
	var horn: int = driver.booms.live
	driver.booms.yaw = yaw
	await _frames(hz + 10)
	var out := Vector3.RIGHT.rotated(Vector3.UP, driver.booms.horn_yaw(horn))
	var way := out.cross(Vector3.UP)
	driver.booms.mouth_turn[horn] = Booms.yaw_of(-way) - driver.booms.horn_yaw(horn)
	driver.swing.lift = 0.9
	var mouth: Vector3 = middle + driver.booms.horn_point(horn).slide(Vector3.UP)
	game.player.reset_to(mouth - way * 9.0 + Vector3.UP * 1.05, way * speed)
	game.player.source.hold = {"move": Vector2(0, 1)}
	game.camera.snap(way)
	for tick in hz:
		driver.pressure.warning = 0.0
		await _frames(1)
		if not is_instance_valid(w) or w.hp <= 0.0:
			break
	var wreck := park.find_child("FlumeWreck", false, false) as Wreck
	if not t.check(case + ": the pump comes down", wreck != null):
		return
	var bodies := wreck.find_children("*", "StaticBody3D", false, false)
	var touched := 0
	for tick in roundi(hz * 2.2):
		await _frames(1)
		for body: StaticBody3D in bodies:
			if body.collision_layer != 0 and _gap(body, game.player.shown_position()) < 1.0:
				touched += int(tick < hz * 1.6)
	t.eq(case + ": on its way the ball meets nothing of it", touched, 0)
	game.player.reset_to(middle + Vector3.UP * 50.0)
	await _frames(3)
	if T.plant_active("--plant-hollow-wreck"):
		for body: StaticBody3D in bodies:
			body.collision_layer = 0
	t.check(case + ": all of it is solid now", bodies.size() == 3 and (T.plant_active("--plant-hollow-wreck") or bodies.all(func(body: StaticBody3D) -> bool: return body.collision_layer != 0)))
	var pipe := view.find_child("OutletLong", true, false) as MeshInstance3D
	if T.plant_active("--plant-raised-pipe"):
		pipe.show()
	var top := (pipe.global_transform * pipe.get_aabb()).end.y - middle.y
	t.check(case + ": the pipe that sank stays out of sight", not pipe.is_visible_in_tree() or top < 0.0, "%.1f m up" % top)
	_compare(case, view, wreck, middle)
	game.flow.retry_stage()
	await _frames(3)
	t.check(case + ": it goes with the park", not is_instance_valid(wreck))


func _gap(body: StaticBody3D, at: Vector3) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 1.0
	query.shape = ball
	query.transform.origin = at
	query.collision_mask = Augments.WORLD_MASK
	return 0.0 if root.world_3d.direct_space_state.intersect_shape(query, 16).any(func(hit: Dictionary) -> bool: return hit.collider == body) else INF


# Level rays at the height of a ball, from the middle outwards and back: they must end on the drawn and on the solid piece at
# the same place, or pass both.
func _compare(case: String, view: Node3D, wreck: Wreck, middle: Vector3) -> void:
	var drawn := []
	for part: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and part.is_visible_in_tree() and part.name != "Outline":
			drawn.append([part, part.mesh.generate_triangle_mesh()])
	var space := root.world_3d.direct_space_state
	var unlike: Array[String] = []
	var met := 0
	var mine := wreck.find_children("*", "StaticBody3D", false, false)
	for i in RAYS:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / RAYS)
		var from := middle + out * 27.0 + Vector3.UP * 2.0
		var to := middle + Vector3.UP * 2.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Augments.WORLD_MASK))
		var solid := from.distance_to(hit.position) if not hit.is_empty() and hit.collider in mine else INF
		var seen := INF
		var what := "nothing"
		for pair in drawn:
			var into: Transform3D = pair[0].global_transform.affine_inverse()
			var at: Dictionary = pair[1].intersect_segment(into * from, into * to) if pair[1] != null else {}
			var far: float = from.distance_to(pair[0].global_transform * (at.position as Vector3)) if not at.is_empty() else INF
			if far < seen:
				seen = far
				what = pair[0].name
		met += int(seen < INF)
		if is_inf(seen) != is_inf(solid) or (not is_inf(seen) and absf(seen - solid) > APART):
			unlike.append("%d deg: drawn %.1f (%s), solid %.1f" % [i * 360 / RAYS, seen, what, solid])
	t.check(case + ": there is a wreck to see", met > RAYS / 2, "%d of %d rays" % [met, RAYS])
	t.check("what is drawn is solid", unlike.size() <= 2, "%s: %d of %d rays differ: %s" % [case, unlike.size(), RAYS, "; ".join(unlike.slice(0, 6))])
