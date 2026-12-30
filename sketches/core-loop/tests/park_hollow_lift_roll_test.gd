extends SceneTree
# smoke: solo fixed-fps=15 timeout=900s

# World 1's lifts and a ball at cruise, at fixed places in each lift's cycle (wave 36 snag sweep, flume-merged.json: one
# row on Contraptions/hollow_lift at (-209.0, 19.85, -55.7), 13.8 m/s down to 3.7, left undecided because the sweep met
# the moving plate at one unknown point of its cycle). A lift is an AnimatableBody3D (contraptions.gd _build_lift) on a
# periodic SteamCycle: it fires up `rise` m, holds, sinks back to rest with its top 0.05 m over the ground, then charges.
# This file reads the flume's hollow_lift; park_service_lift_roll_test.gd extends it and reads the dam's
# service_lift. One lift per process: a second Game built in the same process met the lift at
# a different physics state run to run, and a table that changes between runs is no receipt.
#
# Phase method: time is stepped, nothing is set. The test reads the lift's cycle (its public phase and clock, read
# only) every physics tick and releases the ball, parked still RUN_M short of the rim, on the tick that makes its
# front reach the rim at the wanted point of the cycle. The point actually met is measured and printed beside it.
#
# Each run rolls a line through the plate's centre: the sweep's undecided lane (heading -z) and one square to it. While
# the ball touches the lift it records where, in order, read from the lift's own collider:
#   wall   the drum under the plate (a shape named Drum) while the lift is off its rest. Allowed: a pillar deflects a ball.
#          At rest (charging) a drum contact is the plate's rim and reads side, so a step at rest is judged.
#   top    the plate, from above (the contact points down onto the plate within 45 degrees of vertical).
#   under  the plate, from below (the plate bears down on the ball within 45 degrees of vertical).
#   side   the plate, anything between (its rim or bevel).
# The direction is the ball centre less the nearest point of the plate's profile (the collider's lathe outline in radius
# and height, taken from its CylinderShape3D or ConvexPolygonShape3D), so the reading follows whatever plate is built. A
# ball centre inside the outline (a fast plate overran it in one tick) reads by the plate's motion: top while it fires,
# under while it sinks, the nearest face otherwise.
# A run reads:
#   lift   the plate met the ball while it fired and the ball then rose LIFTED_M over its height at the rim (riding it
#          up or being thrown is the lift's job), measured from its lowest point while the firing plate touched it.
#   catch  any under contact (the plate came down on the ball), or the plate kept it under CATCH of its speed.
#   loss   the plate kept it under CLEAN.
#   wall   it met the drum (and the plate cost it nothing before that).
#   clean  it never touched the lift, or the plate kept at least CLEAN.
# kept: the lowest planar speed while touching the plate, before any drum contact, over the speed BEFORE_M short of the rim.
# Places: PHASES even points of the cycle, FINE points across the end of the sink (hollow_lift), and "fire": the ball's
# front on the rim radius / cruise before the plate fires, so its centre is over the plate when it fires (both lifts).
# The last two columns are the ball centre's and the plate top's height over the rim ground at the lowest point.
# Controls: synthetic ball places read top, side and under against the flume plate's own profile (the under reader can
# fire); on flat open ground near a lift on a cycle the same roll with nothing in its way keeps at least OPEN_KEEP, and a
# planted vertical 0.5 m step reads as a loss or a catch, so a clean table is the lift's and not a blind measure. The
# lane is open only where the sky sees the ground the roll is placed on and nothing stands in the ball's room, so a
# lane inside rock is refused (planted).
#
# A lift that waits (hollow_lift, "waits": true) has no such cycle: it rests until a ball rolls onto it, and it throws only
# while the ride aims it. _waiting_table reads it both ways: aimed nowhere, a ball at cruise crosses it on both lanes and
# keeps CLEAN of its speed; aimed at the mouth, a ball at a crawl and one at cruise both land inside the trough, rolling on.
#
# Red on wave 36 by finding: at 2.5 to 3.4 s after firing the sinking plate lands on a ball that rolled under it while
# raised, on both lanes. The fix is the shape (wave 37 lift-drum): a solid drum fills the space under the plate.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const SteamCycle := preload("res://src/world/steam_cycle.gd")
const T := preload("res://tests/support/t.gd")

const LIFT := ["hollow_lift", 2, "park_flume", true]
const PHASES := 8
# Extra places across the end of the sink, where the plate's underside passes ball height (printed, judged alike).
const FINE := [2.6, 2.8, 3.0, 3.2, 3.4]
const CATCH := 0.5
const CLEAN := 0.85
const OPEN_KEEP := 0.95
const STEP_M := 0.5
const RUN_M := 10.0
const BEFORE_M := 3.0
const PAST_M := 4.0
const TOUCH_SLACK := 0.08
const FLAT_M := 0.1
# Where the open lane is looked down on from: far above any park's rock.
const SKY_Y := 1000.0
# Within 45 degrees of vertical, a contact is from above or below.
const VERTICAL := 0.7071
const LIFTED_M := 2.0
# At least this far ahead of itself along the trough, while a ride is on.
const AHEAD_M := 40.0

var t
var game
var source := Intent.Scripted.new()
var lift: AnimatableBody3D
var cycle
var radius := 0.0
var hull := PackedVector2Array()
var exclude: Array[RID] = []


func _initialize() -> void:
	t = T.new(_test_name())
	if t.refused:
		return
	_run.call_deferred()


func _test_name() -> String:
	return "park_hollow_lift_roll_test"


# A lift a ride aims needs that ride standing, and a calm game builds none.
func _aimed_by_a_ride() -> bool:
	return true


# id, stage index on the park table, map title, whether the FINE places are read too.
func _lift() -> Array:
	return LIFT


func _run() -> void:
	var row := _lift()
	await _lift_table(row[0], row[1], row[2], row[3])
	quit(t.verdict())


func _lift_table(lift_id: String, stage: int, title: String, fine: bool) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = not _aimed_by_a_ride()
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	var waited := 0
	while waited < 3000 and not (terrain.rows_ready(stage) and terrain.is_ready(stage) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 30:
		await physics_frame
	t.eq("real Game plays %s on the park table" % title, terrain.map().title, title)
	var found := _find_lift(lift_id)
	t.check("%s places %s" % [title, lift_id], found == 1, "%d found" % found)
	if found != 1:
		await _drop_game()
		return
	t.check("%s runs a cycle" % lift_id, cycle != null and cycle.mode in [SteamCycle.PERIODIC, SteamCycle.WAITING], "")
	if cycle == null:
		await _drop_game()
		return
	hull = _plate_hull()
	t.check("%s has a plate collider to read" % lift_id, hull.size() >= 3, "%d hull points" % hull.size())
	exclude = [game.player.body().get_rid(), lift.get_rid()]
	if cycle.mode == SteamCycle.WAITING:
		await _waiting_table(lift_id)
		await _drop_game()
		return
	var period: float = cycle.rise + cycle.hold + cycle.sink + cycle.charge
	var cruise: float = game.player.tuning.f("cruise")
	var centre := lift.global_position
	print("  %s at (%.1f, %.1f), plate radius %.1f, drum %s, cycle %.2f s (rise %.2f hold %.2f sink %.2f charge %.2f), cruise %.1f" %
		[lift_id, centre.x, centre.z, radius, "yes" if _drum() != null else "no", period, cycle.rise, cycle.hold, cycle.sink, cycle.charge, cruise])
	if fine:
		_reader_controls(lift_id)
	# The square lane runs over whichever side, -x or +x, has the flatter run-up.
	var flat := Vector3(centre.x, 0.0, centre.z)
	var square := Vector3.RIGHT
	if _span(flat + Vector3.RIGHT * radius, Vector3.LEFT) < _span(flat + Vector3.LEFT * radius, Vector3.RIGHT):
		square = Vector3.LEFT
	var lanes := {"sweep lane -z": Vector3.FORWARD, ("square lane %s" % ("+x" if square == Vector3.RIGHT else "-x")): square}
	var places: Array[float] = []
	for k in PHASES:
		places.append(period * float(k) / float(PHASES))
	if fine:
		for f: float in FINE:
			places.append(f)
	var fire_at := places.size()
	places.append(fposmod(period - radius / cruise, period))
	print("  | lift | lane | cycle s (wanted) | met | plate top over rim ground m | touched, in order | lifted | kept | lowest at m past rim | read | ball, plate top over rim ground at lowest m |")
	var worst := {"catch": 0, "loss": 0, "under": 0, "lift": 0, "fire_lift": 0, "fire_met": 0}
	for lane: String in lanes:
		var dir: Vector3 = lanes[lane]
		var rim := flat + dir * -radius
		for i in places.size():
			var roll := await _roll(rim, dir, radius * 2.0, cruise, places[i], period, true)
			var read := _read(roll)
			if worst.has(read):
				worst[read] += 1
			if roll["touched"].has("under"):
				worst["under"] += 1
			if i == fire_at and roll["fire_touch"]:
				worst["fire_met"] += 1
				if read == "lift":
					worst["fire_lift"] += 1
			print("  | %s | %s | %s%.2f | %.2f | %.2f | %s | %s | %.2f | %.1f | %s | %.2f, %.2f |" % [lift_id, lane,
				"" if i < PHASES else ("fire " if i == fire_at else "fine "), places[i],
				roll["met"], roll["plate_over"], ",".join(roll["touched"]) if not roll["touched"].is_empty() else "-",
				"yes" if roll["lifted"] else "no", roll["kept"], roll["low_at"], read, roll["ball_low"], roll["plate_low"]])
	# The guard: no place in the cycle has the plate come down on a ball, or stop one at cruise.
	t.check("%s: no place in the cycle has the plate bear down on a ball (an under contact)" % lift_id,
		worst["under"] == 0, "%d runs with an under contact" % worst["under"])
	t.check("%s: no place in the cycle stops a ball at cruise against the plate (kept under %.0f%%, not lifted)" % [lift_id, CATCH * 100.0],
		worst["catch"] == 0, "%d catches" % worst["catch"])
	t.check("%s: no place in the cycle costs more than %.0f%% without a lift" % [lift_id, (1.0 - CLEAN) * 100.0],
		worst["loss"] == 0, "%d losses" % worst["loss"])
	t.check("%s: a ball on the plate as it fires is lifted (a fire row reads lift)" % lift_id, worst["fire_lift"] > 0,
		"%d of %d fire rows the firing plate met" % [worst["fire_lift"], worst["fire_met"]])
	if fine:
		await _ground_controls(centre, cruise, period)
	await _drop_game()


func _find_lift(lift_id: String) -> int:
	var found: Array = game.find_children(lift_id, "AnimatableBody3D", true, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	cycle = null
	if found.size() == 1:
		lift = found[0]
		for l: Dictionary in lift.get_parent().lifts:
			if l["body"] == lift:
				cycle = l["cycle"]
				radius = float(l["spec"]["radius"])
	return found.size()


func _waiting_table(lift_id: String) -> void:
	_reader_controls(lift_id)
	var cruise: float = game.player.tuning.f("cruise")
	var site = game.world.activities.site("surge_run")
	t.check("%s stands under a ride" % lift_id, site != null and site.course != null, "no ride")
	if site == null or site.course == null:
		return
	var course = site.course
	while not course.ready_to_ride():
		await physics_frame
	for i in roundi((cycle.charge + 0.5) * Engine.physics_ticks_per_second):
		await physics_frame
	var flat := Vector3(lift.global_position.x, 0.0, lift.global_position.z)
	var lanes := {"-z": Vector3.FORWARD, "+z": Vector3.BACK, "+x": Vector3.RIGHT}
	course.trough.lift_id = ""
	lift.get_parent().aim_lift(lift_id, Vector3.ZERO, Vector3.ZERO)
	for lane: String in lanes:
		var roll := await _roll(flat - lanes[lane] * radius, lanes[lane], radius * 2.0, cruise, 0.0, 1.0, false)
		print("  aimed nowhere, lane %s: kept %.2f, touched %s" % [lane, roll["kept"], ",".join(roll["touched"])])
		t.check("%s aimed nowhere rests under a ball on lane %s" % [lift_id, lane], cycle.phase == SteamCycle.READY and not roll["lifted"]
			and not roll["touched"].has("under"), "phase %d, %s" % [cycle.phase, roll["touched"]])
		t.check("%s aimed nowhere costs lane %s no more than %.0f%%" % [lift_id, lane, (1.0 - CLEAN) * 100.0], _read(roll) == "clean", "%s, kept %.2f" % [_read(roll), roll["kept"]])
	course.trough.lift_id = lift_id
	for speed: float in [4.0, cruise, 26.0]:
		var lies_s := 0.0
		if speed == 26.0:
			# By now the flood has taken the trough the lift throws to. A fast ball gets a ride of its own, and has come down
			# into the hollow before it rolls: it does not fall out of the trough within the half second that takes to count.
			await _ride_afresh(lift_id, flat)
			lies_s = 1.0
		var thrown := await _thrown(flat, speed, lies_s)
		t.check("%s throws a ball at %.0f m/s into %s, rolling on" % [lift_id, speed, "the mouth" if thrown.dry else "the trough ahead of a ride that is on"], thrown.ok, thrown.text)


# The stage again from its start, with a ride just begun by a throw into the mouth.
func _ride_afresh(lift_id: String, centre: Vector3) -> void:
	game.flow.enter_stage(_lift()[1], Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	while not game.world.activities.site("surge_run").course.ready_to_ride():
		await physics_frame
	_find_lift(lift_id)
	for i in roundi((cycle.charge + 0.5) * Engine.physics_ticks_per_second):
		await physics_frame
	await _thrown(centre, 4.0)


# Rolls a ball onto the aimed lift and says where the throw left it. It lies still for `lies_s` first.
func _thrown(centre: Vector3, speed: float, lies_s := 0.0) -> Dictionary:
	var course = game.world.activities.site("surge_run").course
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if cycle.phase == SteamCycle.READY and course.model.phase == course.model.DRY:
			break
	var start := centre + Vector3.BACK * (radius + 4.0)
	start.y = _ground(start) + Tuning.RADIUS + 0.05
	for i in roundi(lies_s * Engine.physics_ticks_per_second):
		game.player.reset_to(start, Vector3.ZERO)
		await physics_frame
	game.player.reset_to(start, Vector3.FORWARD * speed)
	source.hold = {"move": Vector2(0.0, 1.0)}
	game.camera.yaw = 0.0
	var flew := false
	var dry := true
	for i in 12 * Engine.physics_ticks_per_second:
		game.player.grant_immunity(1.0)
		await physics_frame
		if not flew:
			dry = course.model.phase == course.model.DRY
		flew = flew or game.world.ride != null
		if flew and game.world.ride == null:
			break
	source.hold = {}
	for i in 12:
		await physics_frame
	var at: Vector3 = course.trough.line.locate(game.player.ball_position())
	var along: float = game.player.state.velocity.dot(course.trough.line.tangent(at.x))
	var from: float = course.trough.mouth_m if dry else course.trough.line.locate(centre).x + AHEAD_M
	return {"dry": dry, "ok": flew and course.model.in_trough(at) and at.x >= from and at.x <= from + 50.0 and along > 6.0,
		"text": "flew %s, %.0f m along, %.1f across, %.1f up, %.1f m/s on" % [flew, at.x, at.y, at.z, along]}


func _drop_game() -> void:
	game.free()
	for i in 3:
		await process_frame


# Controls for the reader itself: a ball over the plate's middle reads top, one beside its rim reads side, one under its
# middle reads under. Each place is a ball's radius plus a little off the plate, in the lift's own frame.
func _reader_controls(lift_id: String) -> void:
	var top := _bounds_y(true)
	var bottom := _bounds_y(false)
	var places := {"top": Vector2(0.5, top + 1.0), "under": Vector2(0.5, bottom - 1.0), "side": Vector2(radius + 1.0, (top + bottom) * 0.5)}
	for want: String in places:
		var got := _plate_reading(places[want])
		t.eq("control: the reader sees a ball %s %s's plate" % [{"top": "on", "under": "under", "side": "beside"}[want], lift_id], got, want)


func _bounds_y(high: bool) -> float:
	var y := -INF if high else INF
	for p: Vector2 in hull:
		y = maxf(y, p.y) if high else minf(y, p.y)
	return y


# The plate's outline in (radius, height) in the lift body's frame, from every collider on the lift but the drum.
func _plate_hull() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for node in lift.get_children():
		var cs := node as CollisionShape3D
		if cs == null or cs.name == "Drum" or cs.shape == null:
			continue
		var off := cs.position
		if cs.shape is CylinderShape3D:
			var c := cs.shape as CylinderShape3D
			for y: float in [-c.height * 0.5, c.height * 0.5]:
				pts.append(Vector2(0.0, off.y + y))
				pts.append(Vector2(c.radius, off.y + y))
		elif cs.shape is ConvexPolygonShape3D:
			for p: Vector3 in (cs.shape as ConvexPolygonShape3D).points:
				var q := p + off
				pts.append(Vector2(Vector2(q.x, q.z).length(), q.y))
				pts.append(Vector2(0.0, q.y))
	if pts.size() < 3:
		return PackedVector2Array()
	return Geometry2D.convex_hull(pts)


func _drum() -> CollisionShape3D:
	return lift.get_node_or_null("Drum") as CollisionShape3D


# top, under or side, from the ball centre (radius, height in the lift's frame) less the nearest point of the plate outline.
func _plate_reading(local: Vector2, phase := -1) -> String:
	var best := Vector2.INF
	var best_d := INF
	for i in hull.size():
		var p: Vector2 = Geometry2D.get_closest_point_to_segment(local,hull[i], hull[(i + 1) % hull.size()])
		var d := local.distance_to(p)
		if d < best_d:
			best_d = d
			best = p
	var n := (local - best).normalized()
	if Geometry2D.is_point_in_polygon(local, hull):
		if phase == SteamCycle.FIRING:
			return "top"
		if phase == SteamCycle.RETURNING:
			return "under"
		n = -n
	if n.y >= VERTICAL:
		return "top"
	if n.y <= -VERTICAL:
		return "under"
	return "side"


func _read(roll: Dictionary) -> String:
	if roll["lifted"]:
		return "lift"
	if roll["touched"].has("under"):
		return "catch"
	if roll["plate_first"] and roll["kept"] < CATCH:
		return "catch"
	if roll["plate_first"] and roll["kept"] < CLEAN:
		return "loss"
	if roll["touched"].has("wall"):
		return "wall"
	return "clean"


# Seconds since the plate last fired, read from the cycle's public phase and clock.
func _cycle_at() -> float:
	match cycle.phase:
		SteamCycle.FIRING:
			return cycle.t
		SteamCycle.HOLDING:
			return cycle.rise + cycle.t
		SteamCycle.RETURNING:
			return cycle.rise + cycle.hold + cycle.t
	return cycle.rise + cycle.hold + cycle.sink + cycle.t


func _ground(at: Vector3) -> float:
	var space := game.player.body().get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, 60.0, at.z), Vector3(at.x, -200.0, at.z))
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	return at.y if hit.is_empty() else float(hit.position.y)


# Height span of the ground over the RUN_M run-up short of `rim` along `dir`.
func _span(rim: Vector3, dir: Vector3) -> float:
	var lo := INF
	var hi := -INF
	for k in int(RUN_M) + 1:
		var y := _ground(rim - dir * float(k))
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return hi - lo


# A lane start 8 m clear of the plate whose run-up, crossing and run-out are flat, open ground.
func _open_lane(centre: Vector3) -> Vector3:
	for off: Vector3 in [Vector3(0, 0, 25), Vector3(0, 0, -25), Vector3(0, 0, 40), Vector3(0, 0, -40), Vector3(-40, 0, 0), Vector3(40, 0, 0)]:
		var c0: Vector3 = centre + off - Vector3.RIGHT * radius
		var span := _open_span(c0)
		if span < FLAT_M:
			print("  open control lane at (%.1f, %.1f), height span %.2f m" % [c0.x, c0.z, span])
			return Vector3(c0.x, 0.0, c0.z)
	return Vector3.INF


# Height span of the lane from `c0`, or INF where any sample of it is not open ground.
func _open_span(c0: Vector3) -> float:
	var lo := INF
	var hi := -INF
	for k in int(2.0 * radius + 2.0 * RUN_M) + 1:
		var y := _open_ground(c0 + Vector3.RIGHT * (float(k) - RUN_M))
		if is_nan(y):
			return INF
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return hi - lo


# The ground at `at` with nothing over it but sky and room for a ball on it, or NAN.
func _open_ground(at: Vector3) -> float:
	var space := game.player.body().get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, SKY_Y, at.z), Vector3(at.x, -200.0, at.z))
	ray.exclude = exclude
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or absf(float(hit.position.y) - _ground(at)) > FLAT_M:
		return NAN
	var room := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS
	room.shape = sphere
	room.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, float(hit.position.y) + Tuning.RADIUS + 0.05, at.z))
	room.exclude = exclude
	return float(hit.position.y) if space.intersect_shape(room, 1).is_empty() else NAN


# A body of `size` standing on `at`, solid to the ball.
func _plant(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(ParkRecipes.WORLD_LAYER, true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	lift.get_parent().add_child(body)
	body.global_position = at + Vector3.UP * size.y * 0.5
	for i in 2:
		await physics_frame
	return body


func _ground_controls(centre: Vector3, cruise: float, period: float) -> void:
	var c0 := _open_lane(centre)
	t.check("control: flat open ground near the lift", c0 != Vector3.INF, "")
	if c0 == Vector3.INF:
		return
	var open := await _roll(c0, Vector3.RIGHT, 2.0 * radius, cruise, 0.0, period, false)
	print("  open ground (control): kept %.2f, lifted %s" % [open["kept"], open["lifted"]])
	t.check("control: open ground keeps at least %.0f%%" % [OPEN_KEEP * 100.0], open["kept"] >= OPEN_KEEP, "kept %.2f" % open["kept"])
	var mid := c0 + Vector3.RIGHT * radius
	var mid_y := _ground(mid)
	# Rock as tall as a canyon wall: the sky sees its top, the roll would be placed under it.
	var rock := await _plant(Vector3(mid.x, mid_y - 1.0, mid.z), Vector3(4.0, 100.0, 4.0))
	t.check("control: a lane inside rock is refused", _open_span(c0) == INF, "")
	rock.free()
	# A lane that does not roll freely by itself proves nothing about a step.
	if open["kept"] < OPEN_KEEP:
		return
	var step := await _plant(Vector3(mid.x, mid_y, mid.z), Vector3(2.0 * radius, STEP_M, 2.0 * radius))
	step.name = "PlantedStep"
	var planted := await _roll(c0, Vector3.RIGHT, 2.0 * radius, cruise, 0.0, period, false, step)
	var planted_read := _read(planted)
	print("  planted %.1f m step (control): kept %.2f, lifted %s, reads %s" % [STEP_M, planted["kept"], planted["lifted"], planted_read])
	t.check("control: a planted %.1f m vertical step reads as a loss or a catch (the measure sees a rim)" % STEP_M,
		planted_read == "catch" or planted_read == "loss", "reads %s, kept %.2f" % [planted_read, planted["kept"]])
	step.free()


# Parks the ball still RUN_M short of `rim` (world, on the rim the line enters over), waits for the tick that puts its
# front on the rim at `place` seconds after the plate fired, then rolls it along `dir` across `length` and PAST_M on.
func _roll(rim: Vector3, dir: Vector3, length: float, cruise: float, place: float, period: float, timed: bool, other: Node3D = null) -> Dictionary:
	var player = game.player
	var start: Vector3 = rim - dir * RUN_M
	var start_at := Vector3(start.x, _ground(start) + Tuning.RADIUS + 0.05, start.z)
	var rim_ground := _ground(rim - dir * 0.5)
	source.hold = {}
	player.reset_to(start_at, Vector3.ZERO)
	await physics_frame
	if timed:
		# Front of the ball to the rim at cruise; the tick of release is one tick before the roll moves it.
		var lead := (RUN_M - Tuning.RADIUS) / cruise + 1.0 / float(Engine.physics_ticks_per_second)
		var launch := fposmod(place - lead, period)
		var prev := fposmod(_cycle_at() - launch, period)
		for i in int(period * 2.0 * Engine.physics_ticks_per_second):
			player.reset_to(start_at, Vector3.ZERO)
			await physics_frame
			var d := fposmod(_cycle_at() - launch, period)
			if d < prev:
				break
			prev = d
	player.reset_to(start_at, dir * cruise)
	var touch_in := RUN_M - Tuning.RADIUS
	var before := -1.0
	var met := -1.0
	var plate_over := 0.0
	var kept_min := INF
	var any_min := INF
	var touched: Array[String] = []
	var lifted := false
	var walled := false
	var plate_first := false
	var fire_touch := false
	var fire_low := INF
	var y_met := 0.0
	var low_at := 0.0
	var ball_low := 0.0
	var plate_low := 0.0
	var limit := int((length + RUN_M * 2.0) / cruise * 2.5 * Engine.physics_ticks_per_second) + 90
	for tick in limit:
		game.camera.yaw = atan2(-dir.x, -dir.z)
		source.hold = {"move": Vector2(0.0, 1.0)}
		player.grant_immunity(1.0)
		await physics_frame
		var ball: Vector3 = player.ball_position()
		var s: float = (ball - start).dot(dir)
		var speed: float = player.planar_velocity().length()
		if before < 0.0 and s >= touch_in - BEFORE_M:
			before = speed
		if met < 0.0 and s >= touch_in:
			met = _cycle_at()
			y_met = ball.y
			plate_over = lift.global_position.y + _bounds_y(true) - rim_ground
		if s >= touch_in and s <= RUN_M + length + PAST_M:
			var plate := false
			for found: String in _touch(ball, other):
				var where := found
				if not touched.has(where):
					touched.append(where)
				if where == "wall":
					walled = true
				else:
					plate = true
				if where != "wall" and other == null and cycle.phase == SteamCycle.FIRING:
					fire_touch = true
					fire_low = minf(fire_low, ball.y)
			if plate and not walled:
				plate_first = true
				if speed < kept_min:
					kept_min = speed
					low_at = s - touch_in
					ball_low = ball.y - rim_ground
					plate_low = lift.global_position.y + _bounds_y(true) - rim_ground
			elif not plate_first and speed < any_min:
				ball_low = ball.y - rim_ground
				plate_low = lift.global_position.y + _bounds_y(true) - rim_ground
			any_min = minf(any_min, speed)
		# Lifted: the plate met the ball as it fired and the ball rose LIFTED_M (its job: riding it up, or being thrown).
		if fire_touch and met >= 0.0 and ball.y - fire_low >= LIFTED_M:
			lifted = true
		if s > RUN_M + length + PAST_M or lifted:
			break
	source.hold = {}
	var low := kept_min if plate_first else any_min
	return {
		"before": before, "met": met, "plate_over": plate_over, "lifted": lifted, "plate_first": plate_first or other != null,
		"low_at": low_at, "touched": touched, "kept": low / before if before > 0.0 and low < INF else 0.0,
		"ball_low": ball_low, "plate_low": plate_low, "fire_touch": fire_touch,
	}


# What the ball touches this tick: "wall" for the lift's drum, and top, side or under for its plate (see the header).
# With `other` (a control body), "side" when the ball touches it at all.
func _touch(ball: Vector3, other: Node3D) -> Array[String]:
	var out: Array[String] = []
	var space := game.player.body().get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS + TOUCH_SLACK
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, ball)
	q.exclude = [game.player.body().get_rid()]
	var want: RID = other.get_rid() if other != null else lift.get_rid()
	for r: Dictionary in space.intersect_shape(q, 32):
		if r["rid"] != want:
			continue
		if other != null:
			out.append("side")
			continue
		var owner := lift.shape_owner_get_owner(lift.shape_find_owner(int(r["shape"])))
		var local := ball - lift.global_position
		var where := ""
		if owner is Node and (owner as Node).name == "Drum":
			where = "side" if cycle.phase in [SteamCycle.CHARGING, SteamCycle.READY] else "wall"
		else:
			where = _plate_reading(Vector2(Vector2(local.x, local.z).length(), local.y), cycle.phase)
		if not out.has(where):
			out.append(where)
	return out
