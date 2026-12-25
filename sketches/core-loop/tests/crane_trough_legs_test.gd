extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

# No flight of the gate crane (combat/rogue_fisher.gd) takes its drawn feet, boom or leaf between the walls of the
# Flume's trough under the higher edge. It is asked for leaps from beside the trough, to the other side of it and along
# it, at several places down it and facing several ways. Every leap it allows is flown, and on every third tick the drawn
# mesh and the solid shapes themselves are measured, far more of them than the crane asks about. It must still allow leaps: how many, over the
# trough and beside it, is printed. Each flight is first asked as in a fight, over several steps, and must get the answer
# that is had at once.
# It is also asked for leaps across and along beneath the highest held spans, where its top would come up through
# the floor, and for leaps that stay beneath them, down the trough and back, as a ride sees it go ahead. Every flight
# that dips is named.
# Plants: clear_seconds() takes the first arc its body is clear on, without hangs_into_a_trough(); and _try_outline()
# calls a flight clear when its work runs out.

# How far down from the mouth, how far out from the wall, and every how many of its corners is measured.
const DOWN_M := [40.0, 90.0, 150.0, 260.0]
# How far the floor is over the ground where it is asked to leap beneath, and how far apart those places are.
const HELD_OVER_M := Vector2(5.0, 14.0)
const HELD_APART_M := 25.0
const HELD_PLACES := 5
# How far off the middle a leap down the trough beneath it goes, and how long it is.
const UNDER_OFF_M := [-4.0, 0.0, 4.0]
const UNDER_LONG_M := [30.0, 50.0]
const OUT_M := [12.0, 20.0]
const FACING := [0.0, PI * 0.5, PI, -PI * 0.5]
const ALONG_M := 25.0
const EVERY := 11
const EVERY_TICKS := 3
# No flight's answer takes more steps than this.
const MOST_STEPS := 30

var failures := 0
var game
var course
var drawn: Array = []
var flown := {"over": 0, "beside": 0, "beneath": 0, "along": 0}
var refused := {"over": 0, "beside": 0, "beneath": 0, "along": 0}
var dipped := 0
var worst := 0.0
var unlike := 0
var steps_most := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.rng.seed = 31
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	course = game.world.activities.site("surge_run").course
	while not course.ready_to_ride():
		await physics_frame
	game.ctx.calm = true
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	await physics_frame
	var rogue := _crane()
	await physics_frame
	_map_says_what_the_trough_says()
	for d: float in DOWN_M:
		for side in [-1.0, 1.0]:
			for out: float in OUT_M:
				var from := _beside(d, side, out)
				for facing: float in FACING:
					_tries(rogue, "over", from, facing, _beside(d, -side, out))
					_tries(rogue, "beside", from, facing, _beside(d + ALONG_M, side, out))
	var held := _held_spans()
	for d: float in held:
		for side in [-1.0, 1.0]:
			for out: float in OUT_M:
				var from := _beside(d, side, out)
				for facing: float in FACING:
					_tries(rogue, "beneath", from, facing, _beside(d, -side, out))
					_tries(rogue, "beneath", from, facing, _beside(d + ALONG_M, side, -2.0))
	print("     flown %d over the trough and %d beside it; refused %d and %d" % [flown.over, flown.beside, refused.over, refused.beside])
	print("     beneath the held spans at %s m: flown %d, refused %d" % [held.map(func(d): return int(d)), flown.beneath, refused.beneath])
	for d: float in held:
		for off: float in UNDER_OFF_M:
			for long: float in UNDER_LONG_M:
				var from := _off_middle(d - long * 0.5, off)
				var to := _off_middle(d + long * 0.5, off)
				var facing := atan2(from.x - to.x, from.z - to.z)
				_tries(rogue, "along", from, facing, to)
				_tries(rogue, "along", to, facing + PI, from)
	print("     down the trough beneath them: flown %d, refused %d" % [flown.along, refused.along])
	_check(dipped == 0, "on no tick of any flight it allows is a drawn or solid part between the walls under the higher edge (%d ticks, %.1f m at the most)" % [dipped, worst])
	_check(unlike == 0 and steps_most > 1, "asked over several steps every flight gets the answer had at once (%d do not; %d steps at the most)" % [unlike, steps_most])
	_check(flown.over > 0, "it still leaps over the trough (%d times)" % flown.over)
	_check(flown.beside > 0, "and beside it (%d times)" % flown.beside)
	_check(held.size() > 1, "there are held spans to leap beneath (%d places)" % held.size())
	print("crane_trough_legs_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	rogue.free()
	game.free()
	quit(0 if failures == 0 else 1)


# The crane asks the course, which looks at its map first. It must answer as the trough itself does, everywhere.
func _map_says_what_the_trough_says() -> void:
	var trough = course.trough
	var wrong := 0
	var inside := 0
	var asks := 0
	var d: float = trough.mouth_m
	while d < trough.line.total:
		var at: Vector3 = trough.line.at(d)
		var across: Vector3 = (trough.line.tangent(d) * Vector3(1.0, 0.0, 1.0)).normalized().cross(Vector3.UP)
		for i in range(-12, 13):
			for up: float in [-0.6, -0.2, 0.3, 1.5, 3.0, 4.5, 6.0]:
				var place: Vector3 = at + across * (i / 12.0) * (trough.half_width(d) + 1.2) + Vector3.UP * up
				var said: float = trough.under_edge(place, course.model.fallen)
				inside += int(said > 0.0)
				wrong += int(course.under_edge(place) != said)
				asks += 1
		d += 1.7
	_check(inside > 1000 and wrong == 0, "the course answers as its trough does (%d of %d places differ, %d of them in it)" % [wrong, asks, inside])


func _crane() -> Node3D:
	var at: Vector3 = _beside(DOWN_M[0], 1.0, OUT_M[1])
	game.player.reset_to(at + Vector3(0.0, 0.0, -60.0), Vector3.ZERO)
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", at)
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place({"starts_past_z": 1e9})
	for part: MeshInstance3D in [rogue.find_child("GateCraneHull", true, false)]:
		var points: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var some := PackedVector3Array()
		for i in range(0, points.size(), EVERY):
			some.append(points[i])
		drawn.append([part, some])
	# And its solid parts: round its body at three heights, and the corners of the plate between its feet.
	var solid := PackedVector3Array()
	var tall: float = rogue.half_height - rogue.radius
	for i in 16:
		var out: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * rogue.radius
		for y in [-tall, 0.0, tall]:
			solid.append(out + Vector3.UP * y)
	for id in rogue.get_shape_owners():
		for i in rogue.shape_owner_get_shape_count(id):
			var box := rogue.shape_owner_get_shape(id, i) as BoxShape3D
			if box != null:
				for x in [-0.5, 0.5]:
					for y in [-0.5, 0.5]:
						for z in [-0.5, 0.5]:
							solid.append(rogue.shape_owner_get_transform(id) * (box.size * Vector3(x, y, z)))
	drawn.append([rogue, solid])
	return rogue


# How far down from the mouth the floor is well over the ground, the highest first.
func _held_spans() -> Array:
	var trough = course.trough
	var high: Array = []
	var d := 0.0
	while trough.mouth_m + d < trough.line.total - ALONG_M:
		var at: Vector3 = trough.line.at(trough.mouth_m + d)
		var over: float = at.y - game.ctx.terrain.height(at.x, at.z)
		if over >= HELD_OVER_M.x and over <= HELD_OVER_M.y:
			high.append([over, d])
		d += 5.0
	high.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var held: Array = []
	for row: Array in high:
		if held.size() < HELD_PLACES and held.all(func(other: float) -> bool: return absf(other - row[1]) >= HELD_APART_M):
			held.append(row[1])
	return held


# Where it stands on the ground this far out from a wall.
func _beside(d: float, side: float, out: float) -> Vector3:
	var trough = course.trough
	var down: float = trough.mouth_m + d
	var across: Vector3 = (trough.line.tangent(down) * Vector3(1.0, 0.0, 1.0)).normalized().cross(Vector3.UP)
	var at: Vector3 = trough.line.at(down) + across * side * (trough.half_width(down) + out)
	at.y = game.ctx.terrain.height(at.x, at.z)
	return at


# On the ground this far off the trough's middle.
func _off_middle(d: float, off: float) -> Vector3:
	return _beside(d, 1.0, off - course.trough.half_width(course.trough.mouth_m + d))


func _tries(rogue: Node3D, kind: String, from: Vector3, facing: float, to: Vector3) -> void:
	rogue.global_position = from + Vector3.UP * (rogue.half_height + 0.05)
	rogue.rotation.y = facing
	rogue.velocity = Vector3.ZERO
	var spot: Vector3 = to + Vector3.UP * rogue.half_height
	_asks_over_steps(rogue, spot)
	if not rogue.may_leap_to(spot):
		refused[kind] += 1
		return
	flown[kind] += 1
	rogue.begin_act(rogue.Act.LEAP)
	rogue.leap_to(spot, rogue.seconds_over(spot))
	rogue.started = true
	var clear_yet := false
	var went := 0.0
	var dips := {"ticks": 0, "first": 0.0, "last": 0.0, "worst": 0.0}
	var step := 1.0 / Engine.physics_ticks_per_second
	for tick in 6 * Engine.physics_ticks_per_second:
		var under := _deepest() if tick % EVERY_TICKS == 0 else -1.0
		if under > 0.0 and clear_yet:
			dipped += EVERY_TICKS
			worst = maxf(worst, under)
			dips.first = went if dips.ticks == 0 else dips.first
			dips.last = went
			dips.ticks += EVERY_TICKS
			dips.worst = maxf(dips.worst, under)
		clear_yet = clear_yet or under == 0.0
		rogue.step_sim(step)
		went += step
		# Landed.
		if not rogue.goes_to.is_finite():
			break
	rogue.started = false
	if dips.ticks > 0:
		print("     dips %s: from %s to %s facing %.2f, %d ticks from %.2f to %.2f s, %.2f m at the most" % [kind, from.snappedf(0.1), to.snappedf(0.1), facing, dips.ticks, dips.first, dips.last, dips.worst])


func _asks_over_steps(rogue: Node3D, spot: Vector3) -> void:
	var over: float = rogue.seconds_over(spot)
	var spread := NAN
	var steps := 0
	while is_nan(spread) and steps < MOST_STEPS:
		rogue.give_work(rogue.STEP_WORK)
		spread = rogue.clear_seconds(spot, over)
		steps += 1
	rogue.give_work(rogue.NO_LIMIT)
	unlike += int(spread != rogue.clear_seconds(spot, over))
	steps_most = maxi(steps_most, steps)


func _deepest() -> float:
	var under := 0.0
	for row: Array in drawn:
		var at: Transform3D = row[0].global_transform
		for point: Vector3 in row[1]:
			under = maxf(under, course.trough.under_edge(at * point, course.model.fallen))
	return under
