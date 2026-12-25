extends SceneTree
# The ball wears a part that flies to it (build/part_flight.gd) from the landing on, and it always comes to wear it:
# - The flight lands within a third of a ball of the piece, standing still and rolling, and the piece shows only then.
# - Seen from the camera it never covers the pilot, and at most a tenth of the ball until its last two frames: standing
#   still, at 13, 25 and 50 m/s, from either side, at three turns of the ball.
# - Then a ring closes on it, one for a common part and two for a better one, thin and never over the pilot.
# - Paused, dead, in the next park, in a fight or with a second part gained on the way: the ball wears every part it holds.
# - A second one of the same part hides only itself, never the one already worn. A new run starts with none held back.
# - A half of a hunted pair waits for its landing in the same way. A part gained without a flight is worn at once.
# Break it to see it red: --plant-lost gives a flight that forgets the piece when it does not land,
# --plant-front one that flies straight at its place, in front of the ball.

const Game := preload("res://src/game.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Intent := preload("res://src/movement/intent.gd")
const PartFlight := preload("res://src/build/part_flight.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const ONE := "spare_frame"
const COMMON := "boost_coil"
const NEAR := Tuning.RADIUS * 2.0 / 3.0
const RISE := 1.8


class Lost extends PartFlight:
	func put_on() -> void:
		if landed:
			super()


class Straight extends PartFlight:
	func way_at(t: float, _eye: Vector3) -> Vector3:
		var at := _from.lerp(_lands.origin, smoothstep(0.0, 1.0, t)) + Vector3.UP * sin(t * PI) * RISE
		return at.normalized() * maxf(at.length(), _lands.origin.length())


var _t := T.new("part_worn_test")
var _game
var _src := Intent.Scripted.new()
var _lost := false
var _front := false


func _initialize() -> void:
	_lost = "--plant-lost" in OS.get_cmdline_user_args()
	_front = "--plant-front" in OS.get_cmdline_user_args()
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(10)
	for speed in [0.0, 13.0, 25.0]:
		await _lands(speed)
	for speed in [0.0, 13.0, 25.0, 50.0]:
		for side in [-1.0, 1.0]:
			await _covers(speed, side)

	_none()
	for one in [[COMMON, 1], [ONE, 2]]:
		_t.eq("%s: rings that close on it" % one[0], _fly(one[0]).latches().size(), one[1])
	await _frames(40)
	_none()

	await _open("paused", func(): _game.toggle_pause())
	_all_worn("paused: worn while the game stands")
	_game.toggle_pause()
	await _over("after the pause")

	_none()
	await _open("a second part", func(): _game.run.add_part(COMMON, "drop"))
	await _over("with another part gained on the way")

	_none()
	_game.run.add_part(ONE, "drop")
	await _frames(3)
	_all_worn("without a flight it is worn at once")
	_fly(ONE)
	await _frames(3)
	_t.eq("of two alike only the flying one is missing", [_game.build.accretion.piece_count(), _hidden()], [2, 1])
	_fly(ONE)
	await _frames(3)
	_t.eq("two alike on the way, the worn one stays", [_game.build.accretion.piece_count(), _hidden()], [3, 2])
	await _over("after both have landed")

	_none()
	await _open("a fight", func(): _game.flow.begin_fight())
	await _over("when a fight starts")

	var pair: String = Hunts.pair_of(Hunts.parts()[0])
	_none()
	_fly(Hunts.halves(pair)[0])
	await _frames(3)
	_t.eq("a half of a pair waits for its landing", _game.build.pair_seat.halves_shown(), 0)
	await _frames(30)
	_t.eq("then it sits in its seat", _game.build.pair_seat.halves_shown(), 1)

	_none()
	await _open("the next park", func(): _game.flow.enter_stage(2, Vector3.ZERO, false))
	await _over("in the next park")

	_none()
	await _open("death", func(): _game.run.damage(99999.0, "test"))
	await _over("after death")

	_fly(ONE)
	_game.flow.new_run()
	await _frames(3)
	_game.flow.choose_class(0)
	_game.run.add_part(ONE, "drop")
	await _over("in a new run")
	_game.free()
	quit(_t.verdict())


func _lands(speed: float) -> void:
	_none()
	var way := Vector3.FORWARD
	_game.player.reset_to(_game.player.ball_position(), way * speed)
	_src.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}
	await _frames(6)
	var flight := _fly(ONE)
	var early := false
	var last := Vector3.ZERO
	while not flight.landed:
		early = early or _hidden() == 0 and _game.build.accretion.piece_count() > 0
		last = flight.piece().global_position
		await process_frame
	var gap: float = last.distance_to(_game.build.accretion.piece_of(ONE).global_position)
	# A piece straight in front of the pilot is reached from beside: the shell is cut open there.
	var eye := (root.get_camera_3d().global_position - flight.global_position).normalized()
	var worn: Vector3 = _game.build.accretion.piece_of(ONE).global_position - flight.global_position
	var front: bool = worn.dot(eye) > 0.0 and worn.slide(eye).length() < Tuning.RADIUS
	_t.check("at %.0f m/s it lands where the ball wears it" % speed, gap < (2.0 * Tuning.RADIUS if front else NEAR),
		"%.2f m apart one frame before, in front of the pilot: %s" % [gap, front])
	_t.check("at %.0f m/s the ball wears it from the landing on" % speed, not early and _hidden() == 0, "early %s, %d hidden" % [early, _hidden()])
	_src.hold = {}


func _none() -> void:
	_game.run.parts.clear()
	_game.build.recompute(true)


func _covers(speed: float, side: float) -> void:
	var early := 0.0
	var late := 0.0
	var pilot := 0.0
	var ring := Vector3.ZERO
	for turned in 3:
		_none()
		var way := Vector3.FORWARD
		_game.player.reset_to(_game.player.ball_position(), way * speed)
		_game.camera.snap(way)
		_src.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}
		await _frames(6 + 2 * turned)
		var flight := _fly(ONE, Vector3(side * (3.0 if speed > 0.0 else 1.2), 0.3, 0.15 if speed > 0.0 else 0.8))
		var seen: Array[Vector2] = []
		while not flight.landed:
			seen.append(_covered(flight))
			await process_frame
		while is_instance_valid(flight) and not flight.is_queued_for_deletion():
			var rings := _ringed(flight)
			ring = Vector3(maxf(ring.x, rings.x), maxf(ring.y, rings.y), ring.z + rings.z)
			await process_frame
		for i in seen.size():
			pilot = maxf(pilot, seen[i].y)
			if i < seen.size() - 2:
				early = maxf(early, seen[i].x)
			else:
				late = maxf(late, seen[i].x)
	_src.hold = {}
	_t.check("%.0f m/s from the %s: the part leaves the ball and its pilot to be seen" % [speed, "left" if side < 0.0 else "right"],
		pilot < 0.5 and early <= 10.0, "ball %.1f %%, in the last two frames %.1f %%, pilot %.1f %%" % [early, late, pilot])
	_t.check("%.0f m/s from the %s: the ring closes on it beside the pilot" % [speed, "left" if side < 0.0 else "right"],
		ring.y == 0.0 and ring.x <= 10.0, "at most %.1f %% of the ball, %d points over the pilot, seen in %d frames of 3 flights" % [ring.x, ring.y, ring.z])


# The rings that close on a landed part: their share of the ball's picture, their points over the pilot, seen or not.
func _ringed(flight: PartFlight) -> Vector3:
	var out := Vector3.ZERO
	var ball := flight.global_position
	var eye := root.get_camera_3d().global_position
	var sight := (ball - eye).normalized()
	var ball_size := tan(asin(Tuning.RADIUS / eye.distance_to(ball)))
	for latch in flight.latches():
		if not latch.visible:
			continue
		var rim: Array = []
		for step in 48:
			for wide: float in [1.0, PartFlight.LATCH_THIN]:
				var at: Vector3 = latch.global_transform * (Vector3(cos(TAU * step / 48.0), 0.0, sin(TAU * step / 48.0)) * wide)
				var hit := Geometry3D.segment_intersects_sphere(eye, at, ball, Tuning.RADIUS)
				var to := at - eye
				var spot := to.slide(sight) / to.dot(sight) / ball_size
				rim.append(null if not hit.is_empty() and hit[0].distance_to(at) > 0.01 else Vector2(spot.dot(sight.cross(Vector3.UP).normalized()), spot.dot(sight.cross(Vector3.UP).normalized().cross(sight))))
		for step in 48:
			var next := (step + 1) % 48 * 2
			var band := [rim[step * 2], rim[next], rim[next + 1], rim[step * 2 + 1]]
			if null in band:
				continue
			out.z = 1.0
			out.y += float(band[0].length() < 0.5)
			out.x += 100.0 * _area(PackedVector2Array(band)) / PI
	return out


# How much of the ball's picture, and of the pilot's in its middle, lies behind the flying part: in percent.
func _covered(flight: PartFlight) -> Vector2:
	var ball := flight.global_position
	var eye := root.get_camera_3d().global_position
	var far := eye.distance_to(ball)
	var sight := (ball - eye) / far
	var right := sight.cross(Vector3.UP).normalized()
	var up := right.cross(sight)
	var ball_size := tan(asin(Tuning.RADIUS / far))
	var points := PackedVector2Array()
	for view: MeshInstance3D in flight.piece().find_children("*", "MeshInstance3D", true, false):
		for corner in view.mesh.get_faces():
			var at := view.global_transform * corner
			var hit := Geometry3D.segment_intersects_sphere(eye, at, ball, Tuning.RADIUS)
			if not hit.is_empty() and hit[0].distance_to(at) > 0.01:
				continue
			var to := at - eye
			points.append(Vector2(to.dot(right), to.dot(up)) / to.dot(sight) / ball_size)
	if points.size() < 3:
		return Vector2.ZERO
	var hull := Geometry2D.convex_hull(points)
	return Vector2(_share(hull, 1.0), _share(hull, 0.5))


func _share(hull: PackedVector2Array, radius: float) -> float:
	var disc := PackedVector2Array()
	for i in 48:
		disc.append(Vector2.from_angle(TAU * i / 48.0) * radius)
	var area := 0.0
	for piece in Geometry2D.intersect_polygons(hull, disc):
		area += _area(piece)
	return 100.0 * area / _area(disc)


func _area(outline: PackedVector2Array) -> float:
	var sum := 0.0
	for i in outline.size():
		sum += outline[i].cross(outline[(i + 1) % outline.size()])
	return absf(sum) * 0.5


# A part is on its way when `what` happens.
func _open(name_: String, what: Callable) -> void:
	_fly(ONE)
	await _frames(3)
	_t.eq("%s: the flying part is not worn yet" % name_, _hidden(), 1)
	what.call()
	await _frames(2)


func _fly(part_id: String, from := Vector3(-4.0, 0.5, 2.0)) -> PartFlight:
	var site = _game.world.activities.sites.filter(func(one) -> bool: return is_instance_valid(one))[0]
	var flight: PartFlight = Lost.new() if _lost else (Straight.new() if _front else PartFlight.new())
	flight.fly(site, part_id, _game.player.shown_position() + from, _game.ctx)
	_game.events.part_on_its_way_s = PartFlight.FLY_S
	_game.run.add_part(part_id, "activity_cache")
	_game.events.part_on_its_way_s = 0.0
	return flight


func _over(when: String) -> void:
	await _frames(40)
	_all_worn(when)


func _all_worn(when: String) -> void:
	var pieces: int = _game.build.accretion.piece_count()
	var held: int = _game.run.parts.size()
	_t.check(when, _hidden() == 0 and pieces == held, "%d parts held, %d pieces, %d not to be seen" % [held, pieces, _hidden()])


func _hidden() -> int:
	return _game.build.accretion.pieces().filter(func(piece) -> bool: return not piece.visible).size()


func _frames(count: int) -> void:
	for i in count:
		await process_frame
