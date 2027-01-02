# smoke: timeout=360s fixed-fps=60
extends SceneTree
# The ball wears a part that flies to it (build/part_flight.gd) from the landing on, and it always comes to wear it:
# - The piece shows only when the flight lands, standing still and rolling.
# - Seen from the camera it never covers the pilot, and at most a tenth of the ball until its last two frames: standing
#   still, at 13, 25 and 50 m/s, from either side, at ten turns of the ball.
# - One frame before it lands it is within 0.3 m of its place, also when that place is in front of the pilot. Then it lands
#   beside the pilot, at the nearest free spot. Drawn 60 times a second it never moves more than 0.55 m past the ball or
#   turns more than 45 degrees from one picture to the next, the change to the worn piece included.
#   No corner of it cuts into the ball before it is near a place that lies lower. The same with a ball that is thrown
#   back by something in the first half of the flight, except that the part may then turn up to 60 degrees at a time. In
#   the second half the time can run out, and a part on its way to a low place may still jump as it lands.
#   All rides with frame smoothing, as the game is delivered. part_worn_ticks_test has them without it, when the ball is
#   drawn in ticks.
# - Where pictures last unevenly (the four part_worn_uneven tests) it still lands once, from no farther off than it may
#   unless its time has run out, and goes no farther in a picture than its pace or the ball's own turn in it.
# - Then one thin ring closes on it, never over the pilot. It stays away while the piece's place is on the pilot's side of
#   the ball, and once gone it does not come back.
# - Paused, dead, in the next park, in a fight or with a second part gained on the way: the ball wears every part it holds.
# - A second one of the same part hides only itself, never the one already worn. A new run starts with none held back.
# - A half of a hunted pair waits for its landing in the same way. A part gained without a flight is worn at once.
# Break it to see it red: --plant-lost gives a flight that forgets the piece when it does not land,
# --plant-front one that flies straight at its place, in front of the ball, --plant-far one that is kept off the pilot
# but knows of no free spot to land on, --plant-shield one
# whose ring closes wherever the piece is, --plant-hurried one that is
# at its next place at once, however far, --plant-late one that lands a picture later than it reckons,
# --plant-hasty one that lands at the end of its time wherever it is after a long picture. --rides=25 tries the rides at one speed only, --no-rides all the rest.
# In the uneven files --uneven adds 40 pictures a second and pictures of any length, --trace prints every one of them.
# --hz=120 has the ball rolled in that many ticks a second.

const Game := preload("res://src/game.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Intent := preload("res://src/movement/intent.gd")
const PartFlight := preload("res://src/build/part_flight.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const ONE := "spare_frame"
const COMMON := "boost_coil"
const NEAR := 0.3
# In a sixtieth of a second. Half a metre was the pace to the ball's skin. The parts sit on a ring round the ball since
# 31 December, so the way is longer and takes the same time: up to 0.547 m. In a flight of a third of a second nobody
# sees a tenth more speed.
const STEP_M := 0.55
# How many parts the ball wears before each flight. A part's place on the level ring goes by its number: the 14th, 15th and
# 18th to 21st lie on the camera's side, in front of the pilot.
const WORN_BEFORE: Array[int] = [0, 1, 2, 3, 4, 7, 8, 13, 14, 17, 18, 20]
const STEP_DEG := 45.0
const THROWN_DEG := 60.0
const CUT_M := 0.05
# The third and fourth place on the ring lie this deep in the ball. So near its place a part may sink in by shares. Held
# out until the landing it hung still and then jumped by 0.7 m. The flight begins at 0.5 m; the place itself moves a
# little until the picture is measured.
const LOWEST_M := 0.4
const SINKS_M := 0.55
const TURNS := 12
const RISE := 1.8
const SIDE := 0.45
const FINER := 6.0
const DOUBLED := "every fifth picture twice as long"
const HALTED := "one picture of 50 ms before the landing"
const SLOW := "40 pictures a second"
const ANYHOW := "pictures of 5 to 50 ms"


class Lost extends PartFlight:
	func put_on() -> void:
		if landed:
			super()


class NoFreePlace extends PartFlight:
	func free_place(place: Vector3, _eye: Vector3) -> Vector3:
		return place


class Hurried extends PartFlight:
	func _kept_up(at: Vector3, _passed: float) -> Vector3:
		return at


class Late extends PartFlight:
	func _left(seconds: float, _passed: float, _eye: Vector3) -> float:
		return FLY_S - seconds if seconds < FLY_S + 0.001 else 0.0

	func _place_in(left: float, eye: Vector3) -> Transform3D:
		return super(maxf(0.0, left), eye)


# Shown only in the pictures of a machine that draws unevenly: `pictures` holds how long each lasts, in 1/360 s.
class Uneven extends PartFlight:
	var hasty := false
	var pictures: Array[int] = []
	var shown := 0
	var worn := 0
	var _next := 0.0

	func _show(seconds: float) -> void:
		if seconds > 0.0 and seconds < _next - 0.001:
			return
		super(seconds)
		_next = seconds + pictures[shown] / 360.0
		shown += 1

	func _left(seconds: float, passed: float, eye: Vector3) -> float:
		return 0.0 if hasty and passed > 0.0 and seconds >= FLY_S - passed * 0.5 else super(seconds, passed, eye)

	func put_on() -> void:
		worn += int(_held)
		super()


class Shield extends PartFlight:
	func _may_ring(_toward: float, _begins: bool) -> bool:
		return true


class Straight extends PartFlight:
	func _off_pilot(at: Vector3, _eye: Vector3) -> Vector3:
		return at

	func way_at(t: float, _eye: Vector3) -> Vector3:
		var at := _from.lerp(_lands.origin, smoothstep(0.0, 1.0, t)) + Vector3.UP * sin(t * PI) * RISE
		return at.normalized() * maxf(at.length(), _lands.origin.length())


var _t := T.new(_suite())
var _game
var _src := Intent.Scripted.new()
var _lost := false
var _fronts := 0
var _front := false
var _far := false
var _hurried := false
var _shield := false
var _late := false
var _rings := 0
var _ringless := 0
var _home := Vector3.ZERO
var _way := Vector3.FORWARD


func _suite() -> String:
	return "part_worn_test"


# With frame smoothing, or with the ball drawn in ticks.
func _smooth() -> bool:
	return true


# Rides whose pictures last unevenly, in place of those with even ones.
func _uneven() -> bool:
	return false


# How fast the ball rolls, in m/s.
func _speeds() -> Array:
	return [0.0, 13.0, 25.0, 50.0]


# What else may happen while a part is on its way.
func _with_events() -> bool:
	return true


func _initialize() -> void:
	if _t.refused:
		return
	_lost = "--plant-lost" in OS.get_cmdline_user_args()
	_front = "--plant-front" in OS.get_cmdline_user_args()
	_far = "--plant-far" in OS.get_cmdline_user_args()
	_shield = "--plant-shield" in OS.get_cmdline_user_args()
	_late = "--plant-late" in OS.get_cmdline_user_args()
	_hurried = "--plant-hurried" in OS.get_cmdline_user_args()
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
	_home = _game.player.ball_position()
	var only := -1.0
	var ticks := Engine.physics_ticks_per_second
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rides="):
			only = float(arg.trim_prefix("--rides="))
		if arg.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--hz="))
	if _game.interpolating() != _smooth():
		_game.toggle_interpolation()
	var rides := "--no-rides" not in OS.get_cmdline_user_args()
	for speed: float in _speeds():
		if not rides or only >= 0.0 and speed != only:
			continue
		if _uneven():
			for drawn in [DOUBLED, HALTED] if "--uneven" not in OS.get_cmdline_user_args() else [DOUBLED, HALTED, SLOW, ANYHOW]:
				await _unevenly(drawn, speed)
				await _unevenly(drawn, speed, true)
			continue
		await _lands(speed)
		for side in [-1.0, 1.0]:
			await _covers(speed, side)
			if speed > 0.0:
				await _covers(speed, side, true)
	Engine.physics_ticks_per_second = ticks
	if rides and only < 0.0 and not _uneven():
		_t.check("some of the places were in front of the pilot", _fronts > 0, "%d" % _fronts)
		_t.check("some landings have a ring, some none", _rings > 0 and _ringless > 0, "%d and %d" % [_rings, _ringless])
	if only < 0.0 and _with_events():
		await _events()
	_game.free()
	quit(_t.verdict())


func _events() -> void:
	_none()
	for one in [COMMON, ONE]:
		_t.eq("%s: rings that close on it" % one, _fly(one).find_children("Latch*", "MeshInstance3D", false, false).size(), 1)
	await _frames(40)
	_none()

	await _open("paused", func(): _game.toggle_pause())
	_all_worn("paused: worn while the game stands")
	_game.toggle_pause()
	await _over("after the pause")

	_none()
	await _open("a second part", func(): _game.run.add_part(COMMON, "drop"))
	await _over("with another part gained on the way")

	# One more than the ball can hold (ONE) hides nothing. Of a part that stacks (COMMON) only the flying ones are missing.
	for one: String in [ONE, COMMON]:
		_none()
		_gain(one)
		await _frames(3)
		_all_worn("%s: without a flight it is worn at once" % one)
		var first := 1 if one == ONE else 2
		for held: int in range(first, first * 2):
			_fly(one)
			await _frames(3)
			_t.eq("%s: with one more on the way, %d held and the worn one stays" % [one, held],
				[_game.build.accretion.piece_count(), _hidden()], [held, held - 1])
		await _over("%s: after all have landed" % one)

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


func _lands(speed: float) -> void:
	_none()
	_game.player.reset_to(_home, _way * speed)
	_src.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}
	await _frames(6)
	var flight := _fly(ONE)
	var early := false
	while not flight.landed:
		early = early or _hidden() == 0 and _game.build.accretion.piece_count() > 0
		await process_frame
	_t.check("at %.0f m/s%s the ball wears it from the landing on" % [speed, _drawn()], not early and _hidden() == 0, "early %s, %d hidden" % [early, _hidden()])
	_src.hold = {}


func _drawn() -> String:
	return "" if _game.interpolating() else ", drawn in ticks"


func _gain(part_id: String) -> void:
	_game.run.add_part(part_id, "drop")


func _none() -> void:
	_game.run.parts.clear()
	_game.build.recompute(true)


# As if something had hit the ball: from one tick to the next it rolls along its way at `speed`.
func _knock(speed: float) -> void:
	_game.player.add_external_accel((_way * speed - _game.player.planar_velocity()) * Engine.physics_ticks_per_second)
	await physics_frame


# A machine that draws slowly or unevenly. The game itself goes on in steps of 1/360 s with as many ticks a second as ever.
func _unevenly(drawn: String, speed: float, thrown := false) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var far := 0.0
	var late := 0.0
	var over := -INF
	var over_turn := -INF
	var lands := 0
	var flights := 0
	var picture := root.get_process_delta_time()
	var ticks := Engine.physics_ticks_per_second
	for turned in TURNS:
		for side in [-1.0, 1.0]:
			_none()
			_game.player.reset_to(_home, _way * 13.0)
			_game.camera.snap(_way)
			_src.hold = {"move": Vector2(0.0, 1.0)}
			await _frames(3 * turned + 1)
			await _knock(speed)
			await _frames(3)
			Engine.time_scale = 1.0 / FINER
			Engine.physics_ticks_per_second = roundi(ticks / FINER)
			await _frames(18 + dice.randi_range(0, 5))
			var flight := Uneven.new()
			flight.pictures = _pictures(drawn, dice)
			flight.hasty = "--plant-hasty" in OS.get_cmdline_user_args()
			_send(flight, ONE, Vector3(side * 3.0, 0.3, 0.15))
			var knocked := false
			var steps := 0
			var last := Transform3D()
			var roll: Basis = _game.player.roll_node().global_basis.orthonormalized()
			while not flight.landed and steps < 360:
				var shown := flight.shown
				last = Transform3D(flight.piece().global_basis.orthonormalized(), flight.piece().global_position - flight.global_position)
				roll = _game.player.roll_node().global_basis.orthonormalized()
				while flight.shown == shown and steps < 360:
					if thrown and not knocked and steps >= 42:
						knocked = true
						_game.player.add_external_accel(-1.3 * speed * _way * ticks)
					await process_frame
					steps += 1
				var passed := flight.pictures[shown - 1] / 360.0
				var now := flight.piece().global_position - flight.global_position
				var rolled := Quaternion(roll).angle_to(Quaternion(_game.player.roll_node().global_basis.orthonormalized()))
				var moved := now.distance_to(last.origin)
				var turn := Quaternion(last.basis).angle_to(Quaternion(flight.piece().global_basis.orthonormalized()))
				var long := maxf(1.0, passed / picture)
				over = maxf(over, moved - maxf(STEP_M * long, rolled * Tuning.RADIUS))
				over_turn = maxf(over_turn, rad_to_deg(turn - maxf(deg_to_rad(THROWN_DEG if thrown else STEP_DEG) * long, rolled)))
				if "--trace" in OS.get_cmdline_user_args():
					print("PIC %s %.0f %s %s turn %d side %d | %3d ms at %.3f | ball %3.0f deg | part %.2f m %3.0f deg, to go %.2f%s" % [drawn, speed, thrown, _game.interpolating(), turned, side,
						roundi(passed * 1000.0), steps / 360.0, rad_to_deg(rolled), moved, rad_to_deg(turn), last.origin.distance_to(flight.lands_at()), " LANDED" if flight.landed else ""])
			flights += 1
			lands += int(flight.landed and flight.worn == 1 and _hidden() == 0)
			var off := last.origin.distance_to(flight.lands_at())
			if steps / 360.0 < PartFlight.FLY_S + PartFlight.LATE_S:
				far = maxf(far, off)
			else:
				late = maxf(late, off)
			Engine.time_scale = 1.0
			Engine.physics_ticks_per_second = ticks
			await _frames(40)
			lands -= int(is_instance_valid(flight) and flight.worn != 1)
	_src.hold = {}
	var ride := "%s at %.0f m/s%s%s" % [drawn, speed, ", thrown back" if thrown else "", _drawn()]
	_t.check("%s: it lands once, every time" % ride, lands == flights, "%d of %d" % [lands, flights])
	_t.check("%s: it lands from near its place" % ride, far <= PartFlight.LANDS_FROM_M, "%.2f m at most, %.2f m when its time had run out" % [far, late])
	_t.check("%s: it jumps no farther than its pace or the ball's own turn" % ride, over <= 0.0 and over_turn <= 0.0,
		"%.2f m and %.0f degrees past that at most" % [over, over_turn])


func _pictures(drawn: String, dice: RandomNumberGenerator) -> Array[int]:
	var out: Array[int] = []
	var phase := dice.randi_range(0, 4)
	for i in 400:
		match drawn:
			SLOW: out.append(9)
			DOUBLED: out.append(12 if i % 5 == phase else 6)
			HALTED: out.append(18 if i == 11 + phase % 4 else 6)
			_: out.append(dice.randi_range(2, 18))
	return out


func _covers(speed: float, side: float, thrown := false) -> void:
	var early := 0.0
	var late := 0.0
	var pilot := 0.0
	var ring := Vector3.ZERO
	var far := 0.0
	var in_front := 0
	var moved := 0.0
	var step := 0.0
	var turn := 0.0
	var cut := 0.0
	var cut_worn := 0.0
	var slowest := INF
	var toward := -1.0
	var back := 0
	for turned in TURNS:
		_none()
		# Each time the ball wears more parts already, so the piece's place on the ring is somewhere else at the landing.
		for i: int in WORN_BEFORE[turned]:
			_gain(COMMON)
		_game.player.reset_to(_home, _way * 13.0)
		_game.camera.snap(_way)
		_src.hold = {"move": Vector2(0.0, 1.0)}
		await _frames(3 * turned + 1)
		await _knock(speed)
		_src.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}
		await _frames(6)
		var flight := _fly(ONE, Vector3(side * (3.0 if speed > 0.0 else 1.2), 0.3, 0.15 if speed > 0.0 else 0.8))
		var seen: Array[Vector2] = []
		var away: Array[Vector2] = []
		while not flight.landed:
			seen.append(_covered(flight))
			var deep := _deep(flight)
			var last := flight.piece().global_position - flight.global_position
			var lay := flight.piece().global_basis.orthonormalized()
			if thrown and seen.size() == 7:
				_knock(-0.3 * speed)
			await process_frame
			var now := flight.piece().global_position - flight.global_position
			step = maxf(step, now.distance_to(last))
			turn = maxf(turn, rad_to_deg(Quaternion(lay).angle_to(Quaternion(flight.piece().global_basis.orthonormalized()))))
			if not flight.landed:
				away.append(Vector2(last.distance_to(flight.lands_at()), deep))
			else:
				cut_worn = maxf(cut_worn, deep)
				slowest = minf(slowest, _game.player.planar_velocity().length())
				var eye := (root.get_camera_3d().global_position - flight.global_position).normalized()
				var worn: Vector3 = _game.build.accretion.piece_of(ONE).global_position - flight.global_position
				far = maxf(far, last.distance_to(flight.lands_at()))
				if flight.lands_at().distance_to(worn) > 0.02:
					in_front += 1
					moved = maxf(moved, worn.slide(eye).length() / worn.length() if worn.dot(eye) > 0.0 else INF)
		for one: Vector2 in away:
			cut = maxf(cut, one.y - (LOWEST_M if one.x <= SINKS_M else 0.0))
		var shown := 0
		var gone := false
		while is_instance_valid(flight) and not flight.is_queued_for_deletion():
			var rung: bool = flight.latch().visible
			back += int(rung and gone)
			gone = not rung
			shown += int(rung)
			if rung:
				var lens := (root.get_camera_3d().global_position - flight.global_position).normalized()
				toward = maxf(toward, flight.latch().position.normalized().dot(lens))
			var rings := _ringed(flight)
			ring = Vector3(maxf(ring.x, rings.x), maxf(ring.y, rings.y), ring.z + rings.z)
			await process_frame
		_rings += int(shown > 0)
		_ringless += int(shown == 0)
		for i in seen.size():
			pilot = maxf(pilot, seen[i].y)
			if i < seen.size() - 2:
				early = maxf(early, seen[i].x)
			else:
				late = maxf(late, seen[i].x)
	_src.hold = {}
	var ride := "%.0f m/s from the %s%s%s" % [speed, "left" if side < 0.0 else "right", ", thrown back" if thrown else "", _drawn()]
	_t.check("%s: a free road" % ride, thrown or slowest >= speed * 0.7, "%.1f m/s at the landing" % slowest)
	_t.check("%s: the part leaves the ball and its pilot to be seen" % ride,
		pilot < 0.5 and early <= 10.0, "ball %.1f %%, in the last two frames %.1f %%, pilot %.1f %%" % [early, late, pilot])
	_t.check("%s: the ring closes on it beside the pilot" % ride,
		ring.y == 0.0 and ring.x <= 10.0, "at most %.1f %% of the ball, %d points over the pilot, seen in %d frames of %d flights" % [ring.x, ring.y, ring.z, TURNS])
	_t.check("%s: the ring stays off the pilot's side and does not come back" % ride,
		toward <= SIDE and back == 0, "%.2f toward the lens at most, came back %d times" % [toward, back])
	_t.check("%s: one frame before landing it is at its place" % ride, far <= NEAR, "%.2f m away at most" % far)
	_t.check("%s: it lands on the piece, or beside a pilot that the piece would hide" % ride,
		moved < 0.95 and in_front < TURNS, "beside in %d of %d landings, the piece at most %.2f of its distance from the middle of the picture" % [in_front, TURNS, moved])
	_t.check("%s: it moves and turns evenly" % ride,
		step <= STEP_M and turn <= (THROWN_DEG if thrown else STEP_DEG), "at most %.2f m and %.0f degrees from picture to picture" % [step, turn])
	_t.check("%s: it cuts into the ball only as it lands" % ride,
		cut <= CUT_M, "%.2f m too deep at most, %.2f m in the last picture before landing" % [cut, cut_worn])
	_fronts += in_front


# The rings that close on a landed part: their share of the ball's picture, their points over the pilot, seen or not.
func _ringed(flight: PartFlight) -> Vector3:
	var out := Vector3.ZERO
	var ball := flight.global_position
	var eye := root.get_camera_3d().global_position
	var sight := (ball - eye).normalized()
	var ball_size := tan(asin(Tuning.RADIUS / eye.distance_to(ball)))
	var latch := flight.latch()
	if not latch.visible:
		return out
	var rim: Array = []
	for step in 48:
		for wide: float in [1.0, PartFlight.LATCH_THIN]:
			var at: Vector3 = latch.global_transform * (Vector3(cos(TAU * step / 48.0), 0.0, sin(TAU * step / 48.0)) * wide)
			var hit := Geometry3D.segment_intersects_sphere(eye, at, ball, Tuning.RADIUS)
			var to := at - eye
			var spot := to.slide(sight) / to.dot(sight) / ball_size
			var place: Variant = null
			if hit.is_empty() or hit[0].distance_to(at) <= 0.01:
				place = Vector2(spot.dot(sight.cross(Vector3.UP).normalized()), spot.dot(sight.cross(Vector3.UP).normalized().cross(sight)))
			rim.append(place)
	for step in 48:
		var next := (step + 1) % 48 * 2
		var band := [rim[step * 2], rim[next], rim[next + 1], rim[step * 2 + 1]]
		if null in band:
			continue
		out.z = 1.0
		out.y += float(band[0].length() < 0.5)
		out.x += _share(PackedVector2Array(band), 1.0)
	return out


# How deep the flying part reaches into the ball.
func _deep(flight: PartFlight) -> float:
	var nearest := INF
	for view: MeshInstance3D in flight.piece().find_children("*", "MeshInstance3D", true, false):
		for corner in view.mesh.get_faces():
			nearest = minf(nearest, (view.global_transform * corner).distance_to(flight.global_position))
	return maxf(0.0, Tuning.RADIUS - nearest)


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
	var flight: PartFlight = Lost.new() if _lost else (Straight.new() if _front else (NoFreePlace.new() if _far else (Hurried.new() if _hurried else (Shield.new() if _shield else (Late.new() if _late else PartFlight.new())))))
	_send(flight, part_id, from)
	return flight


func _send(flight: PartFlight, part_id: String, from: Vector3) -> void:
	var site = _game.world.activities.sites.filter(func(one) -> bool: return is_instance_valid(one))[0]
	flight.fly(site, part_id, _game.player.shown_position() + from, _game.ctx)
	_game.events.part_on_its_way_s = PartFlight.FLY_S
	_game.run.add_part(part_id, "activity_cache")
	_game.events.part_on_its_way_s = 0.0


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
