extends Node3D

# A closed tube with running water. The bore is a standing oval that can turn about its own
# line, so the water carries a ball up one wall, over the ceiling and down the other. A round
# bore never does this: the ball only slides along the bottom.
#
# The bodies stand still and their surfaces move, so the ball keeps its own weight and grip and
# the player keeps the steering. Every number comes from the row:
#   from [x, y, z]     where the full bore starts, on its middle line
#   heading_deg        way it runs, 0 is +z
#   bore [wide, tall]  half sizes
#   mouth [wide, tall, long]  half sizes of the flare in front of `from` and its length
#   lip [wide, tall, long]    the same at the way out, where the player picks a line
#   lead_m, turns, turn_m, tail_m   straight, turning (1 or -1 is once round, plus EASE_M), straight
#   rise_deg, yaw_deg, bend_r       one bend at the end, up and to the side
#   return_m           repeat the upward elbow to a half turn, then run back above the mouth
#   water              metres a second
#   grip               how hard the water pulls, as friction
#   roof               half width of the rock back laid over it, 0 for none (needs the ground)
#   bank_y             set the return mouth floor flush to the bank, easing up to the bore
#   open_m             hold the full width this far into the mouth before narrowing in the lead
#   apron_m            length of the shaped ground that lifts a ball over the rim, 0 for none

const SweptRock := preload("res://src/world/swept_rock.gd")

const KIND := "water_tube"
const EASE_M := 24.0
const STEP_M := 1.5
const SIDES := 40
const RIM_M := 4.0
const SLEEVE_M := 10.0
const ROOF_M := 1.2
const ROOF_SPAN := 14
const ROOF_BLEND_M := 20.0
const ROOF_SIDE_M := 5.0
const FOOT_AHEAD_M := 6.0
const APRON_SPAN := 32
const APRON_FLANK_M := 11.0
const APRON_SINK := 0.3
# At a return mouth only the lowest eight strips carry water. The bank
# continues across both sides of the opening, without a standing collar.
const TROUGH_SIDE := 4
# Running water starts a resting ball moving. Friction alone only spins it on the spot.
const PUSH := 16.0
const PUSH_UNTIL := 0.5
const PUSH_REACH := 1.6
const RISER_SLOPE := 0.72
const RISER_DRAG := 4.0
const LENS_INSET := 0.7
const LENS_CALM := 0.4
const SIDE_COUNTS := 0.35
const LENS_OPEN_M := 9.0
const LENS_IN_M := 12.0
const LENS_FLOOR_M := 1.7
const LENS_BEHIND_M := 24.0
const LENS_BESIDE_M := 30.0
const SIGHT_AT := [0.35, 0.55, 0.7, 0.82, 0.92]
const BALL_R := 1.0


# The middle line and the oval around it. No nodes, so a worker thread can use it.
class Course extends RefCounted:
	var start: Vector3
	var first: Basis
	var bore: Vector2
	var mouth: Vector2
	var mouth_m: float
	var lip: Vector2
	var lip_m: float
	var lead: float
	var turn: float
	var turn_rate: float
	var straight: float
	var bend_r: float
	var bend_axis := Vector3.UP
	var bend_angle := 0.0
	var bend_at: Vector3
	var return_m: float
	var total: float
	var water: float
	var apron_m: float
	var bank_rise: float
	var open_m: float
	var _tops := PackedFloat32Array()

	func _init(spec: Dictionary) -> void:
		start = Vector3(spec["from"][0], spec["from"][1], spec["from"][2])
		first = Basis(Vector3.UP, deg_to_rad(float(spec["heading_deg"])))
		bore = Vector2(spec["bore"][0], spec["bore"][1])
		mouth = Vector2(spec["mouth"][0], spec["mouth"][1])
		mouth_m = float(spec["mouth"][2])
		lip = Vector2(spec["lip"][0], spec["lip"][1])
		lip_m = float(spec["lip"][2])
		lead = float(spec["lead_m"])
		apron_m = float(spec.get("apron_m", 0.0))
		open_m = float(spec.get("open_m", 0.0))
		bank_rise = start.y - bore.y - float(spec.get("bank_y", start.y - bore.y))
		turn = float(spec["turn_m"]) + EASE_M
		turn_rate = TAU * float(spec["turns"]) / float(spec["turn_m"])
		straight = lead + turn + float(spec["tail_m"])
		bend_r = float(spec["bend_r"])
		water = float(spec["water"])
		var last := first * (Basis(Vector3.UP, deg_to_rad(float(spec["yaw_deg"]))) \
			* Basis(Vector3.RIGHT, -deg_to_rad(float(spec["rise_deg"])))).z
		bend_angle = first.z.angle_to(last)
		if bend_angle > 0.001:
			bend_axis = first.z.cross(last).normalized()
		return_m = float(spec.get("return_m", 0.0))
		if return_m > 0.0:
			bend_angle *= roundf(PI / bend_angle)
		bend_at = _straight_at(straight) + bend_axis.cross(first.z) * bend_r
		total = straight + bend_r * bend_angle + return_m

	func _straight_at(s: float) -> Vector3:
		return start + first.z * s

	func twist(s: float) -> float:
		var q := clampf(s - lead, 0.0, turn)
		if q < EASE_M:
			return turn_rate * q * q / (2.0 * EASE_M)
		if q < turn - EASE_M:
			return turn_rate * (q - EASE_M * 0.5)
		var left := turn - q
		return turn_rate * (turn - EASE_M) - turn_rate * left * left / (2.0 * EASE_M)

	# z runs down the tube, y is up before the oval turns.
	func frame(s: float) -> Transform3D:
		if s <= straight or bend_angle <= 0.001:
			return Transform3D(first, _straight_at(s))
		var angle := minf((s - straight) / bend_r, bend_angle)
		var bent := Basis(bend_axis, angle) * first
		var past := maxf(0.0, s - (total - return_m))
		return Transform3D(bent, bend_at - bend_axis.cross(bent.z) * bend_r + bent.z * past)

	func half(s: float) -> Vector2:
		var size := _taper(s)
		# The shorter flares need space to finish a turn before the wall closes.
		if return_m > 0.0 and open_m <= 0.0 and s > -mouth_m and s < lead:
			var meet := smoothstep(-mouth_m + 3.0, throat(), s) * smoothstep(lead, throat(), s)
			size.x = lerpf(size.x, 15.0, meet)
		return size

	func _taper(s: float) -> Vector2:
		# Leave the whole open run wide enough to catch a jump across the
		# bank. Narrow inside the closed tube, finishing before the twist.
		if open_m > 0.0 and s < lead:
			return mouth.lerp(bore, smoothstep(throat(), lead, s))
		if s < 0.0:
			return bore.lerp(mouth, smoothstep(0.0, 1.0, minf(-s / maxf(mouth_m, 0.01), 1.0)))
		return bore.lerp(lip, smoothstep(0.0, 1.0, clampf((s - total + lip_m) / maxf(lip_m, 0.01), 0.0, 1.0)))

	# On a raised tube the floor climbs gently out of the open bank.
	func lift(s: float) -> float:
		var rise := bank_rise * smoothstep(0.0, mouth_m, -s) if s < 0.0 else 0.0
		return half(s).y - bore.y - rise

	func throat() -> float:
		return open_m - mouth_m if open_m > 0.0 else -mouth_m * 0.5

	func bank_end() -> float:
		return lead * 0.5 if open_m > 0.0 else throat()

	func ring(s: float, grow := 0.0) -> PackedVector3Array:
		var out := PackedVector3Array()
		var f := frame(s)
		var size := half(s) + Vector2(grow, grow)
		var turned := Basis(Vector3.BACK, twist(s))
		for i in SIDES:
			var q := TAU * i / SIDES
			out.append(f * (turned * Vector3(sin(q) * size.x, -cos(q) * size.y, 0.0) + Vector3(0.0, lift(s), 0.0)))
		return out

	# The top of the bore's wall at each station, read often enough to be worth keeping.
	func top(s: float) -> float:
		if _tops.is_empty():
			for at in stations(-mouth_m, total):
				var high := -INF
				for point in ring(at):
					high = maxf(high, point.y)
				_tops.append(high)
		var k := clampf((s + mouth_m) / (total + mouth_m), 0.0, 1.0) * (_tops.size() - 1)
		return lerpf(_tops[floori(k)], _tops[ceili(k)], k - floori(k))

	static func stations(from: float, to: float) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		var steps := maxi(1, ceili((to - from) / STEP_M))
		for j in steps + 1:
			out.append(lerpf(from, to, float(j) / steps))
		return out

	# Half the width of the rock back: wide enough all along the flare to close the ground cut for
	# it, then the row's own.
	func span(s: float, roof: float) -> float:
		var wide := maxf(roof, half(s).x + ROOF_SIDE_M)
		return maxf(wide, lerpf(mouth.x + ROOF_SIDE_M, roof, smoothstep(0.0, ROOF_BLEND_M * 0.5, s)))

	# The rock's height over the middle of the tube, level with the rims at both ends.
	func crest(s: float) -> float:
		var near := maxf(smoothstep(ROOF_BLEND_M, SLEEVE_M, s + mouth_m), smoothstep(ROOF_BLEND_M, SLEEVE_M, total - s))
		return top(s) + lerpf(ROOF_M, RIM_M + ROOF_M, near)

	static func back_y(crest: float, foot: float, u: float) -> float:
		return lerpf(crest, minf(foot, crest), pow(absf(u), 3.0))

	# The height of the rock laid over the tube at (x, z), -INF past it. `ground` gives the open
	# ground's height at (x, z).
	func cover(x: float, z: float, roof: float, ground: Callable) -> float:
		if roof <= 0.0:
			return -INF
		var out := Vector3(x, start.y, z) - start
		var ahead := out.dot(first.z)
		var across := out.dot(first.x)
		if ahead < -mouth_m:
			var up := 1.0 + (ahead + mouth_m) / maxf(apron_m, 0.01)
			return -INF if up < 0.0 or absf(across) > mouth.x + APRON_FLANK_M else apron(absf(across), float(ground.call(x, z)), up)
		var s := ahead
		if ahead > straight and bend_angle > 0.001:
			s = straight + bend_r * asin(minf((ahead - straight) / bend_r, sin(bend_angle)))
		if ahead > straight + bend_r * sin(bend_angle) + FOOT_AHEAD_M * 0.5:
			return -INF
		var wide := span(s, roof)
		var u := across / wide
		if absf(u) > 1.0:
			return -INF
		var side := first.x * wide * signf(u)
		var middle := start + first.z * ahead
		return back_y(crest(s), float(ground.call(middle.x + side.x, middle.z + side.z)), u)

	# The shaped ground in front of the mouth, `x` to the side: the rim's own curve, then a flank
	# down to the open ground. `up` runs from 0 out on the ground to 1 at the rim.
	func apron(x: float, ground: float, up: float) -> float:
		var middle := start.y + mouth.y - bore.y
		var edge := mouth.x - 1.0
		var shape := middle - mouth.y * sqrt(1.0 - pow(minf(x, edge) / mouth.x, 2.0))
		if x > edge:
			shape = lerpf(shape, ground, smoothstep(0.0, 1.0, (x - edge) / APRON_FLANK_M))
		return lerpf(ground, shape, smoothstep(0.0, 1.0, up))

	# The rectangle on the map that holds all of the rock.
	func bounds() -> Rect2:
		var wide := first.x * (mouth.x + APRON_FLANK_M)
		var from := start - first.z * (mouth_m + apron_m)
		var to := start + first.z * (total + FOOT_AHEAD_M)
		var out := Rect2(from.x, from.z, 0.0, 0.0)
		for corner: Vector3 in [from - wide, from + wide, to - wide, to + wide]:
			out = out.expand(Vector2(corner.x, corner.z))
		return out

	# The wall straight under a point in the bore.
	func bed(point: Vector3) -> float:
		var at := locate(point)
		var size := half(at.x)
		var p := Vector2(at.y, at.z) / size
		var down := Vector2.DOWN.rotated(-twist(at.x)) * -1.0 / size
		var b := p.dot(down)
		var a := down.length_squared()
		return point.y - (-b + sqrt(maxf(0.0, b * b - a * (p.length_squared() - 1.0)))) / a

	# Metres down the tube, then across and up in the oval's own turned axes.
	func locate(point: Vector3) -> Vector3:
		var s := (point - start).dot(first.z)
		if return_m > 0.0 and s <= straight and point.y > bend_at.y:
			s = total - return_m + (straight - s)
		elif s > straight and bend_angle > 0.001:
			var out := point - bend_at
			var from := -bend_axis.cross(first.z)
			var angle := atan2(out.dot(first.z), out.dot(from))
			s = straight + bend_r * clampf(angle, 0.0, bend_angle)
			if return_m == 0.0 and (angle > bend_angle or angle < -PI * 0.5):
				var end := frame(total)
				s = total + maxf(0.0, (point - end.origin).dot(end.basis.z))
		var f := frame(s)
		var across := f.basis.inverse() * (point - f.origin) - Vector3(0.0, lift(s), 0.0)
		across = Basis(Vector3.BACK, -twist(s)) * across
		return Vector3(s, across.x, across.y)

	func leaves(from: Vector3, to: Vector3) -> bool:
		return contains(from, 1.0) and locate(to).x >= total

	func contains(point: Vector3, slack := 0.0) -> bool:
		var at := locate(point)
		if at.x < -mouth_m or at.x > total:
			return false
		var size := half(at.x) + Vector2(slack, slack)
		return Vector2(at.y / size.x, at.z / size.y).length() <= 1.0

	# The nearest place for a lens that keeps the rock out of the picture. It lets go smoothly
	# past either end, so the lens never jumps as the ball flies in or out.
	func hold(point: Vector3, inset: float, share := 1.0) -> Vector3:
		var at := locate(point)
		var past := maxf(maxf(-mouth_m - at.x, at.x - total), 0.0)
		if past >= LENS_OPEN_M:
			return point
		if at.x < -mouth_m:
			point.y = maxf(point.y, start.y - bore.y + LENS_FLOOR_M)
			at = locate(point)
		var size := (half(at.x) - Vector2(inset, inset)) * share
		var reach := Vector2(at.y / size.x, at.z / size.y).length()
		var room := 1.0 / maxf(1.0 - past / LENS_OPEN_M, 0.02)
		if reach <= room:
			return point
		var up := Vector2.UP.rotated(-twist(at.x)) * -1.0
		var back := _nearest(Vector2(at.y, at.z), size * room, up)
		return frame(at.x) * (Basis(Vector3.BACK, twist(at.x)) * Vector3(back.x, back.y, 0.0) + Vector3(0.0, lift(at.x), 0.0))

	# How far the wall reaches over a ball of radius `r` seen from `lens`: 0 clear of it, 1 over its
	# middle, 2 over all of it and more the deeper it is behind the wall.
	func hides(ball: Vector3, lens: Vector3, r: float) -> float:
		var most := 0.0
		for share: float in SIGHT_AT:
			var at := locate(lens.lerp(ball, share))
			if at.x < -mouth_m or at.x > total:
				continue
			var size := half(at.x)
			var past := (Vector2(at.y / size.x, at.z / size.y).length() - 1.0) * minf(size.x, size.y)
			most = maxf(most, past / (share * r) + 1.0)
		return most

	# The nearest point of an oval. A miss in height counts more than one to the side, because a
	# picture is wider than it is tall.
	static func _nearest(point: Vector2, size: Vector2, up: Vector2) -> Vector2:
		var angle := atan2(point.y / size.y, point.x / size.x)
		var best := Vector2.from_angle(angle) * size
		var least := _miss(best - point, up)
		var step := PI * 0.4
		while step > 0.01:
			var moved := false
			for turn_by: float in [-step, step]:
				var at := Vector2.from_angle(angle + turn_by) * size
				var miss := _miss(at - point, up)
				if miss < least:
					least = miss
					best = at
					angle += turn_by
					moved = true
					break
			if not moved:
				step *= 0.5
		return best

	static func _miss(off: Vector2, up: Vector2) -> float:
		var height := off.dot(up)
		return height * height + SIDE_COUNTS * (off.length_squared() - height * height)


var spec := {}
var course: Course
var _job := {}
var _made := {}


# Starts the heavy part on a worker. `ground` is read here, on the caller's thread.
func plan(row: Dictionary, ground: Callable) -> void:
	spec = row
	course = Course.new(row)
	name = String(row["id"])
	var beds := PackedVector2Array()
	var roof := float(row.get("roof", 0.0))
	if roof > 0.0:
		for s in Course.stations(-course.mouth_m, course.total):
			var span := course.span(s, roof)
			var side := Vector3(course.first.x.x, 0.0, course.first.x.z)
			var at := course.frame(clampf(s, 2.0 - course.mouth_m, course.total - 6.0)).origin
			beds.append(Vector2((ground.call(at.x - side.x * span, at.z - side.z * span, 0.0) as Vector3).y,
				(ground.call(at.x + side.x * span, at.z + side.z * span, 0.0) as Vector3).y))
	var foot := INF
	if roof > 0.0:
		var ahead := course.frame(course.total + FOOT_AHEAD_M).origin
		foot = (ground.call(ahead.x, ahead.z, 0.0) as Vector3).y - 1.0
	_job = {"out": {}}
	_job["task"] = WorkerThreadPool.add_task(_shape.bind(course, beds, roof, foot, _apron_bed(ground), _job["out"]), true, "water tube")


# The ground in front of the mouth, one row of heights per station, away from the rim first.
func _apron_bed(ground: Callable) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	if course.apron_m <= 0.0:
		return out
	if course.return_m > 0.0:
		return _bank(ground)
	var reach := course.mouth.x + APRON_FLANK_M
	for s in Course.stations(-course.mouth_m - course.apron_m, -course.mouth_m):
		var f := course.frame(s)
		var row := PackedVector3Array()
		for i in APRON_SPAN + 1:
			var at := f.origin + f.basis.x * lerpf(-reach, reach, float(i) / APRON_SPAN)
			row.append(Vector3(at.x, (ground.call(at.x, at.z, 0.0) as Vector3).y - APRON_SINK, at.z))
		out.append(row)
	return out


# Continue the apron beside the water. Sample the ground underneath
# each shoulder so its outer edge is buried even on a sloping bank.
func _bank(ground: Callable) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var stations := Course.stations(-course.mouth_m - course.apron_m, -course.mouth_m)
	var lip := stations.size() - 1
	stations.append_array(Course.stations(-course.mouth_m, course.throat()).slice(1))
	# Roll the back of each shoulder down to the ground too. A ball
	# coming from behind must not be able to squeeze under the water.
	var seam := course.bank_end()
	var foot := seam - course.throat()
	stations.append_array(Course.stations(course.throat(), foot).slice(1))
	var flank := APRON_SPAN / 2 - TROUGH_SIDE
	for j in stations.size():
		var s := stations[j]
		var ring := course.ring(minf(s, seam))
		var back := maxf(s - seam, 0.0)
		var row := PackedVector3Array()
		for i in range(-APRON_SPAN / 2, APRON_SPAN / 2 + 1):
			var edge := clampi(i, -TROUGH_SIDE, TROUGH_SIDE)
			var point := ring[posmod(edge, SIDES)] + course.first.z * back
			var distance := float(absi(i - edge)) / flank
			point += course.first.x * signi(i) * APRON_FLANK_M * distance
			var y := (ground.call(point.x, point.z, 0.0) as Vector3).y - APRON_SINK
			var rise := smoothstep(0.0, float(lip), j) * (1.0 - smoothstep(0.0, 1.0, distance))
			var wet := point.y
			point.y = lerpf(y, wet, rise * smoothstep(foot, seam, s))
			# A banked turn across the dry approach carries a sideways
			# roll into the water instead of down the steep bowl.
			if s < -course.mouth_m and course.open_m <= 0.0:
				var depth := -course.mouth_m - s
				# Ease the climb into the lip. Following the bowl here makes
				# a second steep step right where a short jump lands.
				var lane := absf((point - course.start).dot(course.first.x))
				var rail := smoothstep(2.0, 8.0, lane) * smoothstep(14.0, 9.0, lane)
				var ramp := wet - depth * 0.69 + 1.5 * rail * smoothstep(0.0, 6.0, depth)
				var join := smoothstep(course.apron_m, course.apron_m - 4.0, depth)
				point.y = lerpf(point.y, maxf(point.y, ramp), join * smoothstep(16.0, 10.0, lane))
				var cross_slope := smoothstep(6.0, 10.0, lane)
				var crown := smoothstep(0.0, 4.2, depth) * smoothstep(5.6, 4.2, depth)
				point.y += 1.4 * crown * cross_slope * smoothstep(1.0, 0.4, distance)
			# Round the outside of the bank back towards the water.
			if course.open_m > 0.0 and distance > 0.0:
				var shoulder := smoothstep(0.16, 0.5, distance) * smoothstep(1.0, 0.5, distance)
				var rim := smoothstep(-course.mouth_m - course.apron_m, -course.mouth_m, s)
				var bank := 4.4 * shoulder * rim * smoothstep(seam, course.throat(), s)
				point.y = minf(course.start.y - course.bore.y * 0.55, point.y + bank)
			row.append(point)
		out.append(row)
	return out


func planned() -> bool:
	return _job.is_empty() or WorkerThreadPool.is_task_completed(_job["task"])


# Adds one piece per call and says whether more are left, so no frame of play pays for the whole tube.
func build_next() -> bool:
	if not _job.is_empty():
		WorkerThreadPool.wait_for_task_completion(_job["task"])
		_made = _job["out"]
		_job = {}
	if _made.is_empty():
		return false
	var part: String = _made.keys()[0]
	var made = _made[part]
	_made.erase(part)
	var run := course.first.z * course.water
	var grip := float(spec["grip"])
	match part:
		"lead", "tail":
			add_child(made.body(Vector3.ZERO, run, Vector3.ZERO, grip))
		"turn":
			add_child(made.body(course.start, run, course.first.z * course.turn_rate * course.water, grip))
		"return":
			add_child(made.body(Vector3.ZERO, course.frame(course.total).basis.z * course.water, Vector3.ZERO, grip))
		"bend":
			add_child(made.body(course.bend_at, Vector3.ZERO, course.bend_axis * course.water / course.bend_r, grip))
		"rock":
			add_child(made.body())
		"bore_mesh":
			var bore := SweptRock.view("Bore", made, true)
			bore.material_override.set_shader_parameter("cut_bore", cuts_foreground())
			add_child(bore)
		"rock_mesh":
			add_child(SweptRock.view("Rock", [made], false))
	return not _made.is_empty()


func build() -> void:
	while build_next():
		pass


func _exit_tree() -> void:
	if not _job.is_empty():
		WorkerThreadPool.wait_for_task_completion(_job["task"])
		_job = {}


func contains(point: Vector3) -> bool:
	return course.contains(point)


# In a half turn the player can be looking straight into the outer wall.
# Only these tubes need a cutaway when the lens runs out of room.
func cuts_foreground() -> bool:
	return course.return_m > 0.0


# True while the lens needs the tube: from where the lens, which trails the ball, is through the
# mouth until it is out over the lip.
func has_lens(ball: Vector3) -> bool:
	var at := course.locate(ball)
	if at.x > course.total:
		return at.x < course.total + LENS_BEHIND_M and Vector2(at.y, at.z).length() < LENS_BESIDE_M
	var enter := 0.0 if cuts_foreground() else LENS_IN_M
	return at.x > enter - course.mouth_m and course.contains(ball, 0.5)


# True for the step in which the ball rolls or flies out over the lip.
func leaves(from: Vector3, to: Vector3) -> bool:
	return course.leaves(from, to)


# Running water carries a resting ball along the wall. Only the upright leg
# of a return tube also lifts a ball that has fallen away from the wall.
func push(ball: Vector3, velocity: Vector3) -> Vector3:
	if not course.contains(ball):
		return Vector3.ZERO
	var at := course.locate(ball)
	var way := course.frame(at.x).basis.z
	# The upright leg of a return tube is full of rising water. A roll that
	# loses wall contact here would otherwise drop to the bottom on every lap.
	# Buoyancy is vertical, leaves the cross-bore line alone and ends before the lip.
	if course.return_m > 0.0 and way.y > RISER_SLOPE:
		var rise := maxf(0.0, course.water * PUSH_UNTIL - velocity.y)
		return Vector3.UP * minf(rise * RISER_DRAG, PUSH * 4.0)
	var size := course.half(at.x)
	if (1.0 - Vector2(at.y / size.x, at.z / size.y).length()) * minf(size.x, size.y) > PUSH_REACH:
		return Vector3.ZERO
	var along := velocity.dot(way)
	var want := course.water * PUSH_UNTIL
	return way * PUSH * (1.0 - maxf(along, 0.0) / want) if along > -1.0 and along < want else Vector3.ZERO


# How far down the tube a point is, 0 at the mouth and 1 at the lip.
func along(point: Vector3) -> float:
	return clampf((course.locate(point).x + course.mouth_m) / (course.total + course.mouth_m), 0.0, 1.0)


# How much of the ball the wall hides from `lens`: 0 none, 1 up to its middle, 2 or more all of it.
func hides(ball: Vector3, lens: Vector3) -> float:
	return course.hides(ball, lens, BALL_R)


# `calm` 1 draws the lens to the middle of the bore, 0 lets it use all the room.
func hold_lens(point: Vector3, calm := 0.0) -> Vector3:
	if calm <= 0.0:
		return course.hold(point, LENS_INSET)
	# Drawn in over the length of the flares, so it never snaps there.
	var s := course.locate(point).x
	var deep := smoothstep(-course.mouth_m, 0.0, s) * smoothstep(course.total, course.total - LENS_BEHIND_M, s)
	return course.hold(point, LENS_INSET, lerpf(1.0, LENS_CALM, deep * calm))


static func _shape(way: Course, beds: PackedVector2Array, roof: float, foot: float,
		apron: Array[PackedVector3Array], out: Dictionary) -> void:
	var cuts := {"lead": Vector2(-way.mouth_m, way.lead), "turn": Vector2(way.lead, way.lead + way.turn),
		"tail": Vector2(way.lead + way.turn, way.straight), "bend": Vector2(way.straight, way.total - way.return_m),
		"return": Vector2(way.total - way.return_m, way.total)}
	out["bore_mesh"] = []
	for part: String in cuts:
		var cut: Vector2 = cuts[part]
		if cut.y - cut.x < 0.01:
			continue
		var wall := SweptRock.new()
		var last := PackedVector3Array()
		var last_s := 0.0
		if part == "lead" and way.return_m > 0.0:
			cut.x = way.throat()
			_open_flare(way, wall, cut.x)
		for s in Course.stations(cut.x, cut.y):
			var ring := way.ring(s)
			if not last.is_empty():
				wall.join(last, ring, Vector2(last_s, s), true)
			last = ring
			last_s = s
		out[part] = wall
		out["bore_mesh"].append(wall.arrays())

	var rock := SweptRock.new()
	for end in [[-way.mouth_m, 1.0], [way.total, -1.0]]:
		var s: float = end[0]
		if s < 0.0 and way.return_m > 0.0:
			continue
		var outer := way.ring(s, RIM_M)
		rock.join(outer, way.ring(s), Vector2(0.0, RIM_M), end[1] < 0.0)
		rock.join(outer, way.ring(s + SLEEVE_M * float(end[1]), RIM_M), Vector2(0.0, SLEEVE_M), end[1] > 0.0)
	if not beds.is_empty():
		var last := PackedVector3Array()
		var last_s := 0.0
		var j := 0
		for s in Course.stations(-way.mouth_m, way.total):
			var row := _back_row(way, s, beds[j], way.span(s, roof))
			if last.is_empty():
				_face(way, s, row, rock, true)
			else:
				rock.join(last, row, Vector2(last_s, s), true, false)
			last = row
			last_s = s
			j += 1
		_face(way, way.total, last, rock, false)
	if foot < INF:
		_lay_foot(way, foot, rock)
	_lay_apron(way, apron, rock)
	out["rock"] = rock
	out["rock_mesh"] = rock.arrays()


# The rock back stands in the tube's own cross-section, so it ends flush with the rims.
static func _back_row(way: Course, s: float, bed: Vector2, span: float) -> PackedVector3Array:
	var f := way.frame(s)
	var crest := way.crest(s)
	var lean := f.basis.y / f.basis.y.y
	var side := Vector3(way.first.x.x, 0.0, way.first.x.z)
	var out := PackedVector3Array()
	for i in ROOF_SPAN + 1:
		var u := 2.0 * i / ROOF_SPAN - 1.0
		var foot := (bed.x if u < 0.0 else bed.y) - 1.0
		var y := Course.back_y(crest, foot + 1.0, u) - pow(absf(u), 3.0)
		out.append(f.origin + side * u * span + lean * (y - f.origin.y))
	return out


# Closes the sliver between the end of the rock back and the rim it stands over.
static func _face(way: Course, s: float, row: PackedVector3Array, rock: SweptRock, flip: bool) -> void:
	var f := way.frame(s)
	var size := way.half(s) + Vector2(RIM_M, RIM_M)
	var inner := PackedVector3Array()
	for i in row.size():
		var q := PI * 0.5 * (2.0 * i / (row.size() - 1) - 1.0)
		inner.append(f * Vector3(sin(q) * size.x, cos(q) * size.y + way.lift(s), 0.0))
	rock.join(row, inner, Vector2(0.0, RIM_M), flip, false)


# Keep the same vertices as the complete oval where the trough runs
# into the closed bore. The dry shoulders meet the ends of this arc.
static func _open_flare(way: Course, wall: SweptRock, throat: float) -> void:
	var last := PackedVector3Array()
	var last_s := 0.0
	for s in Course.stations(-way.mouth_m, throat):
		var ring := way.ring(s)
		var row := ring.slice(SIDES - TROUGH_SIDE)
		row.append_array(ring.slice(0, TROUGH_SIDE + 1))
		if not last.is_empty():
			wall.join(last, row, Vector2(last_s, s), true, false)
		last = row
		last_s = s


# Rises from the ground to the rim's own curve, so the oval's low sides are never a step.
static func _lay_apron(way: Course, bed: Array[PackedVector3Array], rock: SweptRock) -> void:
	var last := PackedVector3Array()
	var seam := way.bank_end()
	for j in bed.size():
		var row := bed[j].duplicate()
		if way.return_m <= 0.0:
			for i in row.size():
				row[i].y = way.apron(absf((row[i] - way.start).dot(way.first.x)), row[i].y, float(j) / (bed.size() - 1))
		var s := (row[0] - way.start).dot(way.first.z)
		if way.return_m > 0.0 and s > -way.mouth_m + 0.01 and s <= seam + 0.01:
			var side := APRON_SPAN / 2 - TROUGH_SIDE + 1
			var along := Vector2(j - 1, j) * STEP_M
			rock.join(last.slice(0, side), row.slice(0, side), along, true, false)
			rock.join(last.slice(-side), row.slice(-side), along, true, false)
		elif not last.is_empty():
			rock.join(last, row, Vector2(j - 1, j) * STEP_M, true, false)
		last = row


# The rock face under the way out, from the rim down to the ground it opens over. Without it a
# ball that drops short rolls back in under the tube.
static func _lay_foot(way: Course, foot: float, rock: SweptRock) -> void:
	var rim := way.ring(way.total, RIM_M)
	var top := PackedVector3Array()
	for i in range(-SIDES / 4, SIDES / 4 + 1):
		top.append(rim[posmod(i, SIDES)])
	var bottom := top.duplicate()
	for i in bottom.size():
		bottom[i].y = minf(foot, top[i].y)
	rock.join(top, bottom, Vector2(0.0, RIM_M), false, false)
