# smoke: solo timeout=300s fixed-fps=90 (the last blow at three speeds in four directions)
extends SceneTree

# After the last blow the tower and the housing come down beside the ball's way: neither takes speed from it, and once they
# lie still everything drawn is solid and nothing else is.
# `-- --from=0..3` runs one direction alone. `-- --plant-no-hand` leaves the stick alone before the core: then the river has
# the ball, and the run ends as DID NOT RUN.
# PLANT --plant-hollow-wreck -> [what is drawn is solid]
# PLANT --plant-raised-pipe -> [the pipe that sank stays out of sight]
# PLANT --plant-hung-tower -> [the tower rests on the floor at both ends]
# PLANT --plant-early-rule -> [the fallen foot never hides the ball for long]
# PLANT --plant-hard-core -> [a fast ball goes through the core]
# PLANT --plant-slow-plates -> [the plates of the core leave the picture free]
# PLANT --plant-plates-at-lens -> [the plates of the core leave the picture free]
# PLANT --plant-plates-at-lens -> [no plate of the core hides the ball]
# PLANT --plant-blinking-plates -> [a plate that left the picture stays out of it]
# PLANT --plant-few-plates -> [most plates of the core stay to be seen]
# PLANT --plant-no-thinning -> [the ball stays in sight behind the tower from afar]
# PLANT --plant-late-shaft -> [the shaft thins out with its lamps]
# PLANT --plant-forgetful-shaft -> [once it thins, the tower does not come back before the ball is past]
# PLANT --plant-solid-lamps -> [the lamps of the fallen tower never hide the ball for long]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
const Wreck := preload("res://src/combat/flume_wreck.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const Augments := preload("res://src/movement/augments.gd")
const Plate := preload("res://src/presentation/braced_plate.gd")
const T := preload("res://tests/support/t.gd")
const InSight := preload("res://tests/support/ball_in_sight.gd")
const RAYS := 120
# A round piece is a hull with flat sides, and ribs stand out from the models.
const APART := 1.3
# Metres: a gap one sees under a piece that lies, and how deep it may be in the sand.
const HANGS := 0.15
const BURIED := 1.0
# So long a part of the wreck may hide the ball, and from this share on it is see-through.
const HIDES_S := 0.4
const LAMPS_S := 0.2
# Where the lamps stand round the shaft, in the model's own size.
const LAMPS_ROOM := AABB(Vector3(-1.6, 9.0, -1.6), Vector3(3.2, 9.8, 3.2))
const SEEN := 0.6
const FAST := 20.0
# So much of the picture may be behind flying plates of the core.
const PLATES := 0.2
# So many of its 24 plates stay to be seen, or the burst has no weight.
const STAY := 14
const ACROSS := 24
const DOWN := 14
const SLOW := 5.0
# How fast a player turns the lens back to the core while the plates fly.
const TURNS := deg_to_rad(120.0)
var t := T.new("flume_wreck_test")


# The lamps go while the shaft waits until it hides the ball itself.
class LateShaft extends View:
	var _lamps_hide := false

	func _shaft_hides(lens: Vector3, points: Array[Vector3]) -> bool:
		_lamps_hide = super(lens, points)
		return false

	func _thin_lamps(amount: float) -> void:
		super(THIN if _lamps_hide else amount)


class NoThinning extends View:
	func _shaft_hides(_lens: Vector3, _points: Array[Vector3]) -> bool:
		return false

	func _touches(_part: MeshInstance3D, _lens: Vector3, _before: Array[Vector3]) -> bool:
		return false

	func _wanted_glass(_part: MeshInstance3D, _lens: Vector3, _points: Array[Vector3]) -> float:
		return 0.0


# It turns solid as soon as it no longer hides the middle of the ball.
class ForgetfulShaft extends View:
	func _shaft_hides(_lens: Vector3, _points: Array[Vector3]) -> bool:
		return false

	func _touches(_part: MeshInstance3D, _lens: Vector3, _before: Array[Vector3]) -> bool:
		return false

	func _wanted_glass(part: MeshInstance3D, lens: Vector3, points: Array[Vector3]) -> float:
		return super(part, lens, points.slice(0, 1))

	func _look_through(camera: Camera3D, dt: float) -> void:
		for part in _veils:
			_wants[part] = 0.0
			_clear_for[part] = STAYS
			_far_for[part] = STAYS
		super(camera, dt)


# The last node before the physics step, so it reads all that pushes the ball from outside.
class Pushes extends Node:
	var ball: Node
	var on := false
	var most := 0.0

	func _init() -> void:
		process_physics_priority = 4096

	func _physics_process(_dt: float) -> void:
		if on:
			most = maxf(most, (ball.body().external_accel as Vector3).length())


var pushes := Pushes.new()
var undone := false
var game
var hz := Engine.physics_ticks_per_second
var _shapes: Dictionary[Mesh, TriangleMesh] = {}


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
	pushes.ball = game.player
	root.add_child(pushes)
	await _frames(3)
	var only := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):
			only = int(arg.trim_prefix("--from="))
	for n in 4:
		if only >= 0 and n != only:
			continue
		await _win([21.0, 26.0, 33.0][n % 3], n * PI * 0.5)
	pushes.free()
	game.free()
	await physics_frame
	t.refused = undone and t.failures == 0
	quit(t.verdict())


func _win(speed: float, yaw: float) -> void:
	var case := "%.0f m/s, from side %d" % [speed, roundi(rad_to_deg(yaw))]
	game.player.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var w = game.flow.warden
	# A game without a picture builds no looks.
	var view: View = NoThinning.new() if T.plant_active("--plant-no-thinning") else LateShaft.new() if T.plant_active("--plant-late-shaft") else (ForgetfulShaft.new() if T.plant_active("--plant-forgetful-shaft") else View.new())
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
	_rests(case, view)
	await _look_past_foot(case, view, wreck, middle)
	await _look_past_lamps(case, view, wreck, middle)
	await _see_from_afar(case, view, wreck, middle)
	await _meet_core(case, view, wreck, middle)
	await _turn_among_plates(case, view, wreck, middle)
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


# The foot's rim and the thin end both lie on the floor, or a little in it.
func _rests(case: String, view: Node3D) -> void:
	var fallen := view.find_child("Fallen", true, false) as Node3D
	if T.plant_active("--plant-hung-tower"):
		fallen.position.y += 0.8
	var gaps := {}
	for part: MeshInstance3D in fallen.find_children("*", "MeshInstance3D", true, false):
		if part.name not in ["Column", "Whistle", "WhistleCap"]:
			continue
		var end := "foot" if part.name == "Column" else "thin end"
		for v: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var at := part.global_transform * v
			gaps[end] = minf(gaps.get(end, INF), at.y - game.ctx.terrain.height(at.x, at.z))
	t.check("the tower rests on the floor at both ends", gaps.size() == 2 and gaps.values().all(func(gap: float) -> bool: return gap < HANGS and gap > -BURIED), "%s: %s" % [case, gaps])


# The ball lies between the core and the fallen foot, and the player looks at the middle from the far side of the foot.
func _look_past_foot(case: String, view: Node3D, wreck: Wreck, middle: Vector3) -> void:
	if T.plant_active("--plant-early-rule"):
		view.process_priority = 0
	var side := wreck.way.cross(Vector3.UP)
	game.player.source.hold = {}
	var longest := 0
	var covered := 0
	for aside: float in [-3.0, 0.0, 3.0]:
		var ball := middle + wreck.way * 8.2 + side * aside + Vector3.UP * 1.05
		game.player.reset_to(ball)
		game.camera.snap(-wreck.way)
		var hidden := 0
		for tick in roundi(hz * 1.5):
			await _frames(1)
			var hides := _hides(view)
			covered += int(hides >= 0.0)
			hidden = hidden + 1 if hides >= 0.0 and hides < SEEN else 0
			longest = maxi(longest, hidden)
	t.check(case + ": the foot does come between the lens and the ball", covered > hz / 2, "%d ticks" % covered)
	t.check("the fallen foot never hides the ball for long", longest <= roundi(hz * HIDES_S), "%s: %.2f s" % [case, float(longest) / hz])


# The ball rolls along the fallen shaft, and the lens follows: aslant through the shaft, so that the rows of lamps stand
# between the two, and almost straight behind the ball, among the lamps of the ball's own side.
func _look_past_lamps(case: String, view: Node3D, wreck: Wreck, middle: Vector3) -> void:
	var side := wreck.way.cross(Vector3.UP)
	var places := view.find_child("Fallen", true, false).find_children("Hood", "", true, false).map(func(hood: Node3D) -> float: return (hood.global_position - middle).dot(wreck.way))
	var starts: float = places.min() - 1.0
	var ends: float = places.max() + 1.0
	var ticks := roundi(hz * 1.4)
	var longest := 0
	var covered := 0
	var column := view.find_child("Column", true, false) as MeshInstance3D
	var hood := view.find_child("Hood", true, false) as MeshInstance3D
	var apart := 0.0
	var back := 0.0
	var inside := 0
	var most_inside := 0
	var among := 0
	var blurred := 0
	for along: float in [-1.0, 1.0]:
		for beside: float in [-1.0, 1.0]:
			for slant: float in [0.5, 0.2]:
				var look := (wreck.way * along * sqrt(1.0 - slant * slant) + side * beside * slant).normalized()
				var hidden := 0
				var thinnest := 1.0
				var thinning := false
				inside = 0
				# The tower is solid again before each ride.
				for tick in hz * 2:
					game.player.reset_to(middle + wreck.way * starts + side * beside * 25.0 + Vector3.UP * 1.05)
					game.camera.snap(side * beside)
					await _frames(1)
					if tick > hz / 2 and view.glass(column) == 0.0:
						break
				blurred += int(view.glass(column) > 0.0)
				for tick in ticks:
					game.player.reset_to(middle + wreck.way * lerpf(starts, ends, float(tick if along > 0.0 else ticks - tick) / ticks) + side * beside * 3.6 + Vector3.UP * 1.05)
					game.camera.snap(look)
					await _frames(1)
					var hides := _hides(view, ["Hood", "Lens"])
					if hides >= 0.0 and T.plant_active("--plant-solid-lamps"):
						hides = 0.0
					covered += int(hides >= 0.0)
					hidden = hidden + 1 if hides >= 0.0 and hides < SEEN else 0
					longest = maxi(longest, hidden)
					var lens: Vector3 = root.get_camera_3d().global_position
					var into := column.global_transform.affine_inverse()
					var solid := 1.0 - minf(view.glass(column), view.glass(hood))
					apart = maxf(apart, absf(view.glass(column) - view.glass(hood)))
					among += int(LAMPS_ROOM.has_point(into * lens))
					# The lens in the shaft: its walls are all round.
					inside = inside + 1 if LAMPS_ROOM.has_point(into * lens) and solid > 1.0 - SEEN else 0
					most_inside = maxi(most_inside, inside)
					if LAMPS_ROOM.intersects_segment(into * lens, into * game.player.shown_position()) != null:
						thinning = thinning or solid < thinnest - 0.001
						back = maxf(back, solid - thinnest) if thinning else back
						thinnest = minf(thinnest, solid) if thinning else solid
	t.eq(case + ": the tower is solid before each ride", blurred, 0)
	t.check(case + ": the lens does get in among the lamps", among > hz / 4, "%d ticks" % among)
	t.check("the shaft thins out with its lamps", apart <= 0.001 and most_inside <= roundi(hz * LAMPS_S), "%s: %.2f apart, solid round the lens for %.2f s" % [case, apart, float(most_inside) / hz])
	t.check("once it thins, the tower does not come back before the ball is past", back <= 0.001, "%s: by %.2f" % [case, back])
	t.check(case + ": the lamps do come between the lens and the ball", covered > hz / 4, "%d ticks, lamps %.0f to %.0f m out" % [covered, starts, ends])
	t.check("the lamps of the fallen tower never hide the ball for long", longest <= roundi(hz * LAMPS_S), "%s: %.2f s" % [case, float(longest) / hz])


# The lens far behind the ball, and the fallen shaft between the two.
func _see_from_afar(case: String, view: Node3D, wreck: Wreck, middle: Vector3) -> void:
	var side := wreck.way.cross(Vector3.UP)
	var sight := InSight.new()
	var parts := view.find_child("Fallen", true, false).find_children("*", "MeshInstance3D", true, false)
	var cam := root.get_camera_3d()
	var least := 1.0
	var bare := 1.0
	game.player.source.hold = {}
	game.camera.process_mode = Node.PROCESS_MODE_DISABLED
	# Half way along the rows of lamps, on the axis of the shaft.
	var shaft: Vector3 = (view.find_child("Column", true, false) as Node3D).to_global(LAMPS_ROOM.get_center())
	for far: float in [15.0, 20.0, 25.0]:
		var ball := shaft * Vector3(1, 0, 1) + side * 5.0 + Vector3.UP * (middle.y + 1.05)
		var lens := ball + ball.direction_to(shaft) * far
		for tick in roundi(hz * 0.6):
			game.player.reset_to(ball)
			cam.global_position = lens
			cam.look_at(ball)
			await _frames(1)
		least = minf(least, sight.share(lens, ball, parts, view.glass))
		bare = minf(bare, sight.share(lens, ball, parts, func(_part: Node) -> float: return 0.0))
	game.camera.process_mode = Node.PROCESS_MODE_INHERIT
	t.check(case + ": from afar the tower does stand before the ball", bare < SEEN, "%.0f %% of it free" % (bare * 100.0))
	t.check("the ball stays in sight behind the tower from afar", least >= SEEN, "%s: %.0f %%" % [case, least * 100.0])


# How see-through the least see-through part between the lens and the ball is, or -1 when nothing is there.
func _hides(view: Node3D, only: Array[String] = []) -> float:
	var lens: Vector3 = root.get_camera_3d().global_position
	var ball: Vector3 = game.player.shown_position()
	var least := -1.0
	for part: MeshInstance3D in view.find_child("Fallen", true, false).find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or part.mesh == null or not (only.is_empty() or String(part.name) in only):
			continue
		var into := part.global_transform.affine_inverse()
		if not part.get_aabb().intersects_segment(into * lens, into * ball):
			continue
		if not _shapes.has(part.mesh):
			_shapes[part.mesh] = part.mesh.generate_triangle_mesh()
		if not _shapes[part.mesh].intersect_segment(into * lens, into * ball).is_empty():
			least = view.glass(part) if least < 0.0 else minf(least, view.glass(part))
	return least


# A short push on the stick. Once the Warden is down, the river carries a ball that nobody steers for long to the gate, and
# lets go of it at the first touch.
func _steer() -> void:
	if T.plant_active("--plant-no-hand"):
		return
	game.player.source.hold = {"move": Vector2(0, 1)}
	await _frames(3)
	game.player.source.hold = {}


# A slow ball is stopped by the core. A fast one goes through it with its speed, and then the core is gone, drawn and solid.
func _meet_core(case: String, view: Node3D, wreck: Wreck, middle: Vector3) -> void:
	var core := view.find_child("Core", true, false) as MeshInstance3D
	var from := -wreck.way.rotated(Vector3.UP, 0.6)
	t.check(case + ": the core stands until a ball meets it", core.is_visible_in_tree())
	await _steer()
	game.player.reset_to(middle + from * 8.0 + Vector3.UP * 1.05, -from * SLOW)
	await _frames(hz * 2)
	var stands := core.is_visible_in_tree() and wreck.find_children("*", "StaticBody3D", false, false).size() == 3
	t.check(case + ": a slow ball leaves the core standing", stands)
	var rel: Vector3 = (game.player.shown_position() - middle).slide(Vector3.UP)
	t.check(case + ": and does not get into it", rel.length() > 5.0, "%.1f m from the middle" % rel.length())
	if T.plant_active("--plant-hard-core"):
		game.ctx.destructibles.settle_broken(Wreck.HEART_ID)
	# At rest first: a fast ball that is put here would count as one that flew here, through the core.
	game.player.reset_to(middle + from * 16.0 + Vector3.UP * 1.05)
	await _steer()
	game.player.reset_to(middle + from * 16.0 + Vector3.UP * 1.05, -from * FAST)
	game.camera.snap(-from)
	pushes.most = 0.0
	pushes.on = true
	var least := FAST
	var most := 0.0
	var plates := 0
	var hidden := 0
	var broke_at := INF
	var since := 0
	var when := ""
	for tick in hz * 2:
		await _frames(1)
		# The core lies within this time. After it the ball only rolls out.
		pushes.on = tick < hz * 1.2
		if tick < hz * 1.2:
			least = minf(least, game.player.planar_velocity().length())
		var staves := _staves(view)
		if plates == 0 and not staves.is_empty() and T.plant_active("--plant-slow-plates"):
			for stave in staves:
				stave.speed = -from * FAST * 0.35 + Vector3.UP * 6.0
		if plates == 0 and not staves.is_empty():
			broke_at = (game.player.shown_position() - middle).slide(Vector3.UP).length()
		plates = maxi(plates, staves.size())
		var drawn := _drawn(staves)
		most = maxf(most, _filled(drawn))
		since += int(plates > 0)
		var before := _before_ball(drawn)
		if not before.is_empty():
			hidden += 1
			when += " %d:%s" % [since, before]
	t.check(case + ": the core flies apart in plates", T.plant_active("--plant-hard-core") or plates > 10, "%d" % plates)
	t.check(case + ": it breaks when the ball is there", T.plant_active("--plant-hard-core") or broke_at < 7.0, "%.1f m from the middle" % broke_at)
	t.check("the plates of the core leave the picture free", most <= PLATES, "%s: at most %.0f %% of it" % [case, most * 100.0])
	t.check("no plate of the core hides the ball", hidden == 0, "%s: %d ticks, tick after the break and plate%s" % [case, hidden, when])
	rel = (game.player.shown_position() - middle).slide(Vector3.UP)
	var left := _staves(view).filter(func(stave: Node3D) -> bool: return stave.visible).size()
	t.check("most plates of the core stay to be seen", T.plant_active("--plant-hard-core") or left >= STAY, "%s: %d" % [case, left])
	print("PUSHED %s: at most %.1f m/s2 from outside" % [case, pushes.most])
	if pushes.most > 0.0:
		# Nothing can be said about the core when something else had the ball.
		print("flume_wreck_test: DID NOT RUN, something pushed the ball on its way to the core")
		undone = true
		return
	t.check("a fast ball goes through the core", least > FAST * 0.85 and rel.dot(-from) > 3.0, "%s: slowest %.1f of %.0f m/s, %.1f m past the middle" % [case, least, FAST, rel.dot(-from)])
	t.check(case + ": the broken core is gone", T.plant_active("--plant-hard-core") or (not core.is_visible_in_tree() and wreck.find_children("*", "StaticBody3D", false, false).size() == 2))


# The ball goes through beside the middle, and the player turns back to look at the plates while they fly.
func _turn_among_plates(case: String, view: Node3D, wreck: Wreck, middle: Vector3) -> void:
	var from := -wreck.way.rotated(Vector3.UP, 0.6)
	var most := 0.0
	var hidden := 0
	var flew := 0
	var back_again := 0
	var fewest := 24
	for aside: float in [-3.0, 3.0]:
		for old in _staves(view):
			old.free()
		var starts := middle + from * 4.0 + from.cross(Vector3.UP) * aside + Vector3.UP * 1.05
		game.player.reset_to(starts, -from * FAST)
		game.camera.snap(-from)
		await _frames(2)
		wreck.core_broke.emit()
		var gone := {}
		for tick in roundi(hz * 1.4):
			await _frames(1)
			if T.plant_active("--plant-few-plates"):
				for stave in _staves(view).slice(0, 18):
					stave.hide()
			if T.plant_active("--plant-blinking-plates"):
				for stave in gone:
					stave.visible = tick % 2 == 0
			for stave: Node3D in _staves(view):
				if not stave.visible:
					gone[stave] = true
				back_again += int(stave.visible and gone.has(stave))
			var back: Vector3 = middle - game.player.shown_position()
			game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-back.x, -back.z), TURNS / hz)
			flew = maxi(flew, _staves(view).size())
			var drawn := _drawn(_staves(view))
			most = maxf(most, _filled(drawn))
			hidden += int(not _before_ball(drawn).is_empty())
		fewest = mini(fewest, _staves(view).size() - gone.size())
	t.eq("a plate that left the picture stays out of it", back_again, 0)
	t.check("most plates of the core stay to be seen", fewest >= STAY, "%s, turning: at least %d" % [case, fewest])
	t.check(case + ": plates fly round a player who turns", flew > 10, "%d" % flew)
	t.check("the plates of the core leave the picture free", most <= PLATES, "%s, turning: at most %.0f %% of it" % [case, most * 100.0])
	t.check("no plate of the core hides the ball", hidden == 0, "%s, turning: %d ticks" % [case, hidden])


func _staves(view: Node3D) -> Array[Node]:
	return view.get_children().filter(func(part: Node) -> bool: return part is Plate.Shard)


func _drawn(staves: Array[Node]) -> Array[Node]:
	if T.plant_active("--plant-plates-at-lens"):
		return staves
	return staves.filter(func(stave: Node3D) -> bool: return stave.visible)


# The share of the picture that lies behind the plates of the core.
func _filled(staves: Array[Node]) -> float:
	var lens := root.get_camera_3d()
	var size := lens.get_viewport().get_visible_rect().size
	var behind := 0
	for n in ACROSS * DOWN:
		var spot := Vector2((n % ACROSS + 0.5) / ACROSS, (n / ACROSS + 0.5) / DOWN) * size
		var from := lens.project_ray_origin(spot)
		behind += int(_meets_plate(staves, from, from + lens.project_ray_normal(spot) * 40.0))
	return behind / float(ACROSS * DOWN)


# The plates that stand before the middle of the ball or its rim, by number.
func _before_ball(staves: Array[Node]) -> Array:
	var lens := root.get_camera_3d()
	var ball: Vector3 = game.player.shown_position()
	var found := []
	for aside: Vector3 in [Vector3.ZERO, lens.global_basis.x, -lens.global_basis.x, lens.global_basis.y, -lens.global_basis.y]:
		for i in staves.size():
			if i not in found and _meets_plate([staves[i]], lens.global_position, ball + aside * 0.75):
				found.append(i)
	return found


func _meets_plate(staves: Array[Node], from: Vector3, to: Vector3) -> bool:
	for stave: Node3D in staves:
		var into := stave.global_transform.affine_inverse()
		if AABB(-View.STAVE * 0.5, View.STAVE).intersects_segment(into * from, into * to):
			return true
	return false
