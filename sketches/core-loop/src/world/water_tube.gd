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
#   bank_road [x, widens]  a road that passes a return mouth's bank at a slant: the bank ends on that side x metres off
#                      the middle line at the mouth's rim, in the tube's own x, and so much further out each metre on
#   apron_m            length of the shaped ground that lifts a ball over the rim, 0 for none
#   windows            up to two barred openings to look out of, solid to the ball. Each is seen from
#                      `from` [x, y] off the middle line `at` metres down, runs outward along `out` and
#                      is as wide as `along` and `across`, all in the tube's own axes
#   find               something high on the wall, see tube_find.gd

const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SweptRock := preload("res://src/world/swept_rock.gd")
const TubeFind := preload("res://src/world/tube_find.gd")
const BoreSkin := preload("res://src/world/water_tube.gdshader")
const GlassSkin := preload("res://src/world/tube_glass.gdshader")
const IronColour := preload("res://assets/textures/pbr/nb3_w2_quarry_iron_albedo.png")
const IronNormal := preload("res://assets/textures/pbr/nb3_w2_quarry_iron_normal.png")

const KIND := "water_tube"
const GROUP := "water_tube"
const EASE_M := 24.0
const STEP_M := 1.5
const SIDES := 40
const RIM_M := 4.0
const SLEEVE_M := 10.0
const ROOF_M := 1.2
const ROOF_SPAN := 14
# Steps across a gable of the pitched roof over a hood.
const ROOF_ARC := 12
# Steps of the rock's end face per step of the roof, so it follows the round rim.
const FACE_FINE := 4
const ROOF_BLEND_M := 20.0
const ROOF_SIDE_M := 5.0
const FOOT_AHEAD_M := 6.0
const APRON_SPAN := 32
const APRON_FLANK_M := 11.0
# A bank cut short by `bank_road` comes down to the ground over this many metres.
const BANK_FALL_M := 4.0
# Beside the opening the apron keeps rising outward for APRON_CATCH_M, up to the walls that stand there,
# so all of it leans toward the middle and no ball can come to rest between wall and slope.
const APRON_CATCH_M := 6.0
const APRON_CATCH_RISE := 0.8
const APRON_SINK := 0.3
# Beside the rim the apron runs on this far into the rock behind it. Without it a ball that comes down
# the rock drops between the two and ends under the tube.
const APRON_LAP_M := 6.0
# Where less than SKIRT_UNDER_M is free below a tube, a ball would wedge there, so rock fills the space
# down to the ground, with an upright face on both sides and at both ends of the run. A slope there throws a fast ball
# up, a wall is only a wall. Its top is SKIRT_OVER_M above the lowest of the tube or higher, and no ball gets under.
const SKIRT_UNDER_M := 2.5
const SKIRT_OVER_M := 2.4
const SKIRT_LEDGE_M := 0.4
const SKIRT_END_DEEP_M := 1.5
const SKIRT_SINK := 0.15
const SKIRT_BANK_M := 3.6
const HOOD_ON_M := 6.0
# So far outside the wall of the bore the rock ends. Flush with it, its edge stops a ball that rolls over it, and between
# two stations of a turning tube a straight edge cuts the round wall.
const SKIRT_CLEAR := 0.3
# What lies under a bank, the way in and the rock of a low stretch is filled solid, from FILL_UNDER_M below the surface
# that is seen down into the ground, in columns FILL_M wide: no ball fits in there, however it got there.
const FILL_M := 1.0
const FILL_UNDER_M := 0.2
# Under the way in the fill stays this far below what a ball rolls on, so it never meets it: less room than a ball needs.
const FILL_WAY_IN_M := 0.9
const FILL_DEEP_M := 0.5
const FILL_LEVEL_M := 0.15
const FILL_OVER_M := 0.2
const BED_M := 2.0
# At a return mouth only the lowest eight strips carry water. The bank
# continues across both sides of the opening, without a standing collar.
const TROUGH_SIDE := 4
# Running water starts a resting ball moving. Friction alone only spins it on the spot.
const PUSH := 16.0
const PUSH_UNTIL := 0.5
const PUSH_REACH := 1.6
# How hard a return tube's current takes hold for each metre a second a ball is behind it, and
# the most it gives. Full back pressure on a climb is 60 m/s², met at over 10 m/s.
const CURRENT_DRAG := 9.0
const CURRENT_MAX := 90.0
# The share of the water's speed that current holds. Above 1 it makes up what a hit took.
const CURRENT_PACE := 1.35
# A player whose held way lies this far against the run is braking. The water then also takes a
# fast ball down toward its carry pace, this hard a metre a second over it and this much at most:
# with little grip under it the ball's own brake has nothing to push on.
const BRAKING := 0.5
const BRAKE_DRAG := 1.5
const BRAKE_MAX := 40.0
# The share of the grip left past the turn of a return tube, enough to brake and steer on.
const FAR_GRIP := 0.25
# How far the collar at a return tube's way out stands back from the bore.
const LIP_BACK_M := 0.35
const STEER := 44.0
const STEER_UNTIL := 22.0
const CRUISE := 14.0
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
# At 55 m/s, faster than a boosted ball leaves, fewer than three rings of lamps pass in a second.
const LAMP_GAP_M := 20.0
const LAMP_AHEAD_M := 26.0
const LAMP_RISE := 5.0
const LAMP_FADE := 0.4
const CLOSED_IN_M := 22.0
const CLOSED_OUT_M := 12.0
const WINDOW_SIDES := 32
const WINDOW_BARS := [-0.667, 0.0, 0.667]
const WINDOW_REACH_M := 40.0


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
	var bank_road := Vector2.ZERO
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
		if spec.has("bank_road"):
			bank_road = Vector2(spec["bank_road"][0], spec["bank_road"][1])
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

	# A pitched roof `steep` degrees from level over the closed hood of the way in: two planes that
	# touch the hood where its own slope reaches theirs and meet over its middle, from where the
	# bore closes to where it has narrowed, with both gables shut. Nothing of it is inside the bore.
	func hood_roof(steep: float) -> SweptRock:
		var rock := SweptRock.new()
		var lean := tan(deg_to_rad(steep))
		var from := throat()
		var steps := ceili((lead - from) / STEP_M)
		var last := PackedVector3Array()
		var last_s := from
		for j in steps + 1:
			var s := lerpf(from, lead, float(j) / steps)
			var f := frame(s)
			var size := half(s)
			var up := Vector3(0.0, lift(s), 0.0)
			# Round from the top to where the hood is as steep as the roof.
			var turned := atan(lean * size.x / size.y)
			var ridge := size.y / cos(turned)
			var row := PackedVector3Array([f * (up + Vector3(-sin(turned) * size.x, cos(turned) * size.y, 0.0)),
				f * (up + Vector3(0.0, ridge, 0.0)), f * (up + Vector3(sin(turned) * size.x, cos(turned) * size.y, 0.0))])
			if j > 0:
				rock.join(last, row, Vector2(last_s, s), true, false)
			if j == 0 or j == steps:
				var hood := PackedVector3Array()
				var eave := PackedVector3Array()
				for i in ROOF_ARC + 1:
					var q := lerpf(-turned, turned, float(i) / ROOF_ARC)
					var x := sin(q) * size.x
					hood.append(f * (up + Vector3(x, cos(q) * size.y, 0.0)))
					eave.append(f * (up + Vector3(x, ridge - absf(x) * lean + 0.02, 0.0)))
				rock.join(hood, eave, Vector2(s, s), j == 0, false)
			last = row
			last_s = s
		return rock

	# How far round the bore is, near enough.
	func round_m(s: float) -> float:
		var size := half(s)
		return PI * (3.0 * (size.x + size.y) - sqrt((3.0 * size.x + size.y) * (size.x + 3.0 * size.y)))

	# The bore's picture from one station to another: smooth, with metres down and share of the
	# way round as its map.
	func skin(from: float, to: float) -> Array:
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var marks := PackedVector2Array()
		var rounds := PackedVector2Array()
		var order := PackedInt32Array()
		var at := stations(from, to)
		for j in at.size():
			var ring_at := ring(at[j])
			var facing := frame(at[j]).basis * Basis(Vector3.BACK, twist(at[j]))
			var size := half(at[j])
			for i in SIDES + 1:
				var q := TAU * i / SIDES
				points.append(ring_at[posmod(i, SIDES)])
				normals.append((facing * Vector3(-sin(q) / size.x, cos(q) / size.y, 0.0)).normalized())
				marks.append(Vector2(at[j], float(i) / SIDES))
				rounds.append(Vector2(round_m(at[j]), 0.0))
				if j > 0 and i > 0:
					var here := j * (SIDES + 1) + i
					var back := here - SIDES - 1
					order.append_array([back - 1, back, here, back - 1, here, here - 1])
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = points
		out[Mesh.ARRAY_NORMAL] = normals
		out[Mesh.ARRAY_TEX_UV] = marks
		out[Mesh.ARRAY_TEX_UV2] = rounds
		out[Mesh.ARRAY_INDEX] = order
		return out

	# Where a window sits: x and y across the opening, z outward, from the middle of its pane.
	func window(row: Dictionary) -> Transform3D:
		var f := frame(float(row["at"]))
		var from := Vector3(row["from"][0], row["from"][1], 0.0) + Vector3(0.0, lift(float(row["at"])), 0.0)
		var way_out := (f.basis * Vector3(row["out"][0], row["out"][1], row["out"][2])).normalized()
		var at := f * from
		while contains(at):
			at += way_out * 0.1
		return Transform3D(Basis(f.basis * Vector3(row["along"][0], row["along"][1], row["along"][2]),
			f.basis * Vector3(row["across"][0], row["across"][1], row["across"][2]), way_out), at)

	# A place on the wall, `share` of the way round from the bottom: x level toward the middle, y up.
	func seat(s: float, share: float) -> Transform3D:
		var f := frame(s)
		var q := TAU * share
		var size := half(s)
		var at := f * (Basis(Vector3.BACK, twist(s)) * Vector3(sin(q) * size.x, -cos(q) * size.y, 0.0) + Vector3(0.0, lift(s), 0.0))
		var inward := f.origin - at
		var level := Vector3(inward.x, 0.0, inward.z).normalized()
		return Transform3D(Basis(level, Vector3.UP, level.cross(Vector3.UP)), at)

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

	# The shaped ground in front of the mouth, `x` to the side: the rim's own curve, rising on past its
	# edge, then a flank down to the open ground. `up` runs from 0 out on the ground to 1 at the rim.
	func apron(x: float, ground: float, up: float) -> float:
		var middle := start.y + mouth.y - bore.y
		var edge := mouth.x - 1.0
		var shape := middle - mouth.y * sqrt(1.0 - pow(minf(x, edge) / mouth.x, 2.0))
		if x > edge:
			shape = lerpf(shape + minf(x - edge, APRON_CATCH_M) * APRON_CATCH_RISE, ground,
				smoothstep(APRON_CATCH_M, APRON_FLANK_M, x - edge))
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

	# Over the lip the rock still hangs above for a few metres.
	func under_lip(point: Vector3) -> bool:
		var past := locate(point).x - total
		return past > 0.0 and past < FOOT_AHEAD_M and point.y < top(total)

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
var _bore: ShaderMaterial
var _find: TubeFind
var _lit := 0.0
var _lit_to := -INF


# Starts the heavy part on a worker. `ground` is read here and on that worker, so it must only read what never changes.
func plan(row: Dictionary, ground: Callable) -> void:
	spec = row
	course = Course.new(row)
	name = String(row["id"])
	add_to_group(GROUP)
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
	_job["task"] = WorkerThreadPool.add_task(_shape.bind(course, beds, roof, foot, _apron_bed(ground), ground, row.get("windows", []), row.get("find", {}), _job["out"]), true, "water tube")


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
				# Its near side runs out as far as the apron does: a ball that comes a little beside the mouth meets it first.
				var crown := smoothstep(0.0, 4.2, depth) * smoothstep(maxf(course.apron_m, 5.6), 4.2, depth)
				point.y += 1.4 * crown * cross_slope * smoothstep(1.0, 0.4, distance)
			# Round the outside of the bank back towards the water.
			if course.open_m > 0.0 and distance > 0.0:
				var shoulder := smoothstep(0.16, 0.5, distance) * smoothstep(1.0, 0.5, distance)
				var rim := smoothstep(-course.mouth_m - course.apron_m, -course.mouth_m, s)
				var bank := 4.4 * shoulder * rim * smoothstep(seam, course.throat(), s)
				point.y = minf(course.start.y - course.bore.y * 0.55, point.y + bank)
			if course.bank_road != Vector2.ZERO:
				var out_m := (point - course.start).dot(course.first.x) * signf(course.bank_road.x)
				var ends := absf(course.bank_road.x) + (s + course.mouth_m) * course.bank_road.y
				point.y = lerpf(minf(y, point.y), point.y, smoothstep(ends, ends - BANK_FALL_M, out_m))
			# The dry sheet under the water starts below it: flush, its edge catches a ball on the floor.
			if absi(i) < TROUGH_SIDE and s >= seam - 0.01:
				point.y -= APRON_SINK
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
	# Past the turn of a return tube the ball lands hard from the ceiling. Full grip there would drag
	# it down to the wall's pace at every landing.
	var far_grip := grip * FAR_GRIP if course.return_m > 0.0 else grip
	match part:
		"lead", "tail":
			add_child(made.body(Vector3.ZERO, run, Vector3.ZERO, grip))
		"turn":
			add_child(made.body(course.start, run, course.first.z * course.turn_rate * course.water, grip))
		"return":
			add_child(made.body(Vector3.ZERO, course.frame(course.total).basis.z * course.water, Vector3.ZERO, far_grip))
		"bend":
			add_child(made.body(course.bend_at, Vector3.ZERO, course.bend_axis * course.water / course.bend_r, far_grip))
		"rock":
			add_child(made.body())
		"skirt":
			# Smooth: a wall with grip takes a quarter of the speed of a ball that only grazes it.
			var skirt: StaticBody3D = made.body(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0)
			skirt.name = "Skirt"
			add_child(skirt)
		"hood":
			var hood: StaticBody3D = made.body(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0)
			hood.name = "Hood"
			add_child(hood)
		"fill":
			add_child(_solid(made))
		"bore_mesh":
			_bore = _iron()
			_bore.set_shader_parameter("cut_bore", cuts_foreground())
			add_child(SweptRock.view("Bore", made, _bore))
		"rock_mesh":
			var stone := SweptRock.stone()
			_cut(stone)
			add_child(SweptRock.view("Rock", [made], stone))
		"flare_mesh":
			add_child(SweptRock.view("Flare", [made]))
		"apron_mesh":
			var wash := SweptRock.stone()
			wash.set_shader_parameter("inflow_m", course.apron_m)
			wash.set_shader_parameter("inflow_mouth", Vector2(course.mouth.x, course.mouth_m))
			add_child(SweptRock.view("Apron", [made], wash))
		"collar_mesh":
			var collars := Node3D.new()
			collars.name = "Collars"
			for end: Array in made:
				var iron := _iron()
				iron.set_shader_parameter("collar", 1.0)
				iron.set_shader_parameter("collar_m", end[1])
				collars.add_child(SweptRock.view("Collar", [end[0]], iron))
			add_child(collars)
		"window_mesh":
			var glass := ShaderMaterial.new()
			glass.shader = GlassSkin
			_cut(glass)
			var panes := SweptRock.view("Glass", [made[0]], glass)
			panes.add_child(SweptRock.view("Ducts", [made[1]], _plate()))
			add_child(panes)
		"find":
			_find = TubeFind.new()
			add_child(_find)
			_find.build(made, course.seat(float(made["at"]), float(made["share"])), _plate())
	return not _made.is_empty()


# Never seen: it only takes the room under what is.
static func _solid(columns: Array) -> StaticBody3D:
	var out := StaticBody3D.new()
	out.name = "Fill"
	out.collision_layer = Augments.WORLD_MASK
	for column: Array in columns:
		var shape := BoxShape3D.new()
		shape.size = column[1]
		var owner_id := out.create_shape_owner(out)
		out.shape_owner_set_transform(owner_id, Transform3D(Basis.IDENTITY, column[0]))
		out.shape_owner_add_shape(owner_id, shape)
	return out


static func _plate() -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.albedo_texture = IronColour
	out.albedo_color = Color(0.42, 0.40, 0.38)
	out.normal_enabled = true
	out.normal_texture = IronNormal
	out.roughness = 0.6
	out.cull_mode = BaseMaterial3D.CULL_DISABLED
	# In metres, whatever the piece is.
	out.uv1_triplanar = true
	out.uv1_world_triplanar = true
	out.uv1_scale = Vector3.ONE / 5.0
	# The same faint light of its own that the bore has.
	out.emission_enabled = true
	out.emission_texture = IronColour
	out.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	out.emission = Color(0.24, 0.22, 0.20)
	return out


func _iron() -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = BoreSkin
	skin.set_shader_parameter("iron_colour", IronColour)
	skin.set_shader_parameter("iron_normal", IronNormal)
	skin.set_shader_parameter("water_ms", course.water)
	skin.set_shader_parameter("lamp_gap", LAMP_GAP_M)
	skin.set_shader_parameter("lamp", Color(1.0, 0.74, 0.42))
	_cut(skin)
	return skin


# Opens a surface where the windows are.
func _cut(skin: ShaderMaterial) -> void:
	var rows: Array = spec.get("windows", [])
	for i in rows.size():
		skin.set_shader_parameter("window_a" if i == 0 else "window_b", course.window(rows[i]).affine_inverse())
	skin.set_shader_parameter("window_count", rows.size())


# Lights the lamps ahead of a ball in the tube, one after another, and lets them die down behind
# the last one. `ball` may be anywhere.
func light(ball: Vector3, delta: float) -> void:
	if _bore == null:
		return
	var inside := ball.is_finite() and course.contains(ball, 0.5)
	if not inside and _lit <= 0.0:
		return
	_lit = move_toward(_lit, 1.0 if inside else 0.0, delta * (LAMP_RISE if inside else LAMP_FADE))
	if inside:
		var s := course.locate(ball).x
		_lit_to = maxf(_lit_to, s + LAMP_AHEAD_M)
		_bore.set_shader_parameter("ride", s)
	elif _lit <= 0.0:
		_lit_to = -INF
	_bore.set_shader_parameter("lit", _lit)
	_bore.set_shader_parameter("lit_to", maxf(_lit_to, -1000.0))


# What the ball takes from the wall in this step, {} for nothing: {at, rarities}.
func takes(ball: Vector3, velocity: Vector3, delta: float) -> Dictionary:
	if _find == null or not _find.step(ball, velocity, delta):
		return {}
	return {"at": _find.place(), "rarities": _find.rarities}


func reset() -> void:
	if _find != null:
		_find.reset()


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


# What the water adds to a ball that rests or creeps on it. It slows only a braking ball, and a ball
# that climbs against the water only feels the wall. Only the upright leg of a return tube also
# lifts a ball that has fallen away from the wall. `held` is the level way the player holds:
# against a braking player a return tube's current only carries them through.
func push(ball: Vector3, velocity: Vector3, held := Vector3.ZERO) -> Vector3:
	if not course.contains(ball):
		return Vector3.ZERO
	var s := course.locate(ball).x
	var way := course.frame(s).basis.z
	# Past the flare of a return tube the water is a current that holds its own pace: up the bend,
	# over the top and back, a ball that stops pushing or pushes against it still goes through.
	if course.return_m > 0.0 and s >= 0.0:
		if held.dot(way) < -BRAKING:
			var over := course.water * PUSH_UNTIL - velocity.dot(way)
			return way * (minf(over * CURRENT_DRAG, CURRENT_MAX) if over > 0.0 else maxf(over * BRAKE_DRAG, -BRAKE_MAX))
		var lack := course.water * CURRENT_PACE - velocity.dot(way)
		return way * clampf(lack * CURRENT_DRAG, 0.0, CURRENT_MAX)
	if not _at_wall(ball):
		return Vector3.ZERO
	var along := velocity.dot(way)
	var want := course.water * PUSH_UNTIL
	return way * PUSH * (1.0 - maxf(along, 0.0) / want) if along > -1.0 and along < want else Vector3.ZERO


# Lets a player carve round the bore: holding to one side runs the ball up that wall and on over the
# top. A ball's own drive fades once it is faster than its cruise. On open ground it soon slows down and
# turns again, but in here the water keeps it fast, and a steep wall takes a level push for nothing.
# `held` is the level way the player holds, up to length 1. It adds nothing without a held key, nothing along the tube,
# and nothing to a ball that already goes round at STEER_UNTIL.
func steer(ball: Vector3, velocity: Vector3, held: Vector3) -> Vector3:
	if held == Vector3.ZERO or not _at_wall(ball):
		return Vector3.ZERO
	var at := course.locate(ball)
	var f := course.frame(at.x)
	var hold := held.dot(f.basis.x)
	var size := course.half(at.x)
	var q := atan2(at.y / size.x, -at.z / size.y)
	var round := (f.basis * Basis(Vector3.BACK, course.twist(at.x)) * Vector3(cos(q) * size.x, sin(q) * size.y, 0.0)).normalized()
	var wants := clampf(1.0 - velocity.dot(round) * signf(hold) / STEER_UNTIL, 0.0, 1.0)
	# What the ball's own drive still does here: all of it on the floor, none on an upright wall.
	var has := clampf(1.0 - velocity.dot(held) / CRUISE, 0.0, 1.0) * absf(round.dot(f.basis.x))
	return round * hold * STEER * maxf(wants - has, 0.0)


# True while steer() turns the ball. The ball's own steering at speed stands back then.
func steers(ball: Vector3) -> bool:
	return _at_wall(ball)


func _at_wall(ball: Vector3) -> bool:
	if not course.contains(ball):
		return false
	var at := course.locate(ball)
	var size := course.half(at.x)
	return (1.0 - Vector2(at.y / size.x, at.z / size.y).length()) * minf(size.x, size.y) <= PUSH_REACH


# How far down the tube a point is, 0 at the mouth and 1 at the lip.
func along(point: Vector3) -> float:
	return clampf((course.locate(point).x + course.mouth_m) / (course.total + course.mouth_m), 0.0, 1.0)


# Metres down the tube from where the full bore starts, past the lip too.
func metres(point: Vector3) -> float:
	return course.locate(point).x


# How far a point is from the tube's middle line, near enough to tell which of two tubes is nearer.
func away(point: Vector3) -> float:
	return point.distance_to(course.frame(clampf(metres(point), -course.mouth_m, course.total)).origin)


# How shut in a point is: 0 in the open and at both rims, 1 with the iron all round it.
func closed(point: Vector3) -> float:
	if not course.contains(point, 1.0):
		return 0.0
	var s := metres(point)
	return smoothstep(0.0, CLOSED_IN_M, s + course.mouth_m) * smoothstep(0.0, CLOSED_OUT_M, course.total - s)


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
		apron: Array[PackedVector3Array], ground: Callable,
		windows: Array, find: Dictionary, out: Dictionary) -> void:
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
			# The open mouth of a return tube is a trough in the park's stone, not iron.
			var flare := SweptRock.new()
			cut.x = way.throat()
			_open_flare(way, flare, cut.x, TROUGH_SIDE)
			wall.add(flare)
			out["flare_mesh"] = flare.arrays()
		for s in Course.stations(cut.x, cut.y):
			var ring := way.ring(s)
			if not last.is_empty():
				wall.join(last, ring, Vector2(last_s, s), true)
			last = ring
			last_s = s
		out[part] = wall
		out["bore_mesh"].append(way.skin(cut.x, cut.y))

	# The water runs on both sides of the thin iron. Where a ball on the banks can lean on the outside of the bore, a still,
	# smooth skin keeps it from being dragged along and held there.
	if way.return_m > 0.0:
		var hood := SweptRock.new()
		var last := PackedVector3Array()
		for s in Course.stations(way.throat(), way.lead + HOOD_ON_M):
			var ring := way.ring(s, SKIRT_CLEAR)
			if not last.is_empty():
				hood.join(last, ring, Vector2(s - STEP_M, s), true)
			last = ring
		out["hood"] = hood

	out["collar_mesh"] = []
	var collars := SweptRock.new()
	for end in [[-way.mouth_m, 1.0], [way.total, -1.0]]:
		var s: float = end[0]
		if s < 0.0 and way.return_m > 0.0:
			continue
		var outer := way.ring(s, RIM_M)
		var collar := SweptRock.new()
		# At a return tube's way out the rim falls away, so a ball leaving never catches it.
		var back := LIP_BACK_M if float(end[1]) < 0.0 and way.return_m > 0.0 else 0.0
		collar.join(outer, way.ring(s, back), Vector2(0.0, RIM_M), float(end[1]) < 0.0)
		collar.join(outer, way.ring(s + SLEEVE_M * float(end[1]), RIM_M), Vector2(0.0, SLEEVE_M), float(end[1]) > 0.0)
		collars.add(collar)
		out["collar_mesh"].append([collar.arrays(), way.round_m(s)])
	var rock := SweptRock.new()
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
	var skirt := _skirt(way, ground)
	var bed := _beds(way, ground)
	var walls := SweptRock.new()
	for run: Dictionary in skirt:
		_lay_skirt(run, walls)
	var over := walls.faces.duplicate()
	if not walls.faces.is_empty():
		out["skirt"] = walls
	var wash := SweptRock.new()
	var rim := _lay_apron(way, apron, wash)
	if not wash.faces.is_empty():
		out["apron_mesh"] = wash.arrays()
	# Drawn as dry stone: the water runs in over the ground in front of the mouth, not over the rock beside it.
	var lap := SweptRock.new()
	if way.return_m <= 0.0 and not rim.is_empty():
		_lap(way, rim, lap)
	var dry := SweptRock.new()
	dry.add(rock)
	dry.add(lap)
	dry.add(walls)
	over.append_array(lap.faces)
	if not dry.faces.is_empty():
		out["rock_mesh"] = dry.arrays()
	# The lap follows the wash it joins: a ball's contacts depend on the order of a body's faces.
	collars.add(rock)
	collars.add(wash)
	collars.add(lap)
	out["rock"] = collars
	over.append_array(wash.faces)
	if out.has("flare_mesh"):
		over.append_array(out["flare_mesh"][Mesh.ARRAY_VERTEX])
	# The belly of the pipe where rock stands under it. The rock is filled up to its own faces and the pipe between them,
	# over any bank that runs on in there.
	var shut := walls.faces.duplicate()
	var hull := walls.faces.duplicate()
	if not skirt.is_empty():
		var last := PackedVector3Array()
		var stations := Course.stations(way.throat(), way.total - way.return_m)
		var low := _low_stations(way, stations, func(at: Vector3) -> float: return _bed_at(bed, at.x, at.z))
		for j in stations.size():
			var s := stations[j]
			var ring := way.ring(s)
			var heights := PackedFloat32Array()
			for point in ring:
				heights.append(_bed_at(bed, point.x, point.z))
			var high := _skirt_top(ring, heights, _bank_over(way, s))
			if low[j] and not last.is_empty():
				var belly := SweptRock.new()
				belly.join(last, ring, Vector2(s - STEP_M, s), true)
				hull.append_array(belly.faces)
				for k in range(0, belly.faces.size(), 3):
					if maxf(belly.faces[k].y, maxf(belly.faces[k + 1].y, belly.faces[k + 2].y)) < high:
						# What bulges out over the top of the rock hangs over open ground, higher than a ball.
						over.append_array(belly.faces.slice(k, k + 3))
						shut.append_array(belly.faces.slice(k, k + 3))
			last = ring if low[j] else PackedVector3Array()
	# Where a ball comes to a mouth, up to where a return tube's bore closes or an iron mouth, the fill keeps its distance.
	var ahead := way.bank_end() if way.return_m > 0.0 else -way.mouth_m
	var fill := _fill(over, shut, hull, bed, way, Vector2(ahead, INF), FILL_UNDER_M)
	if way.return_m > 0.0:
		# What a ball rolls in on: the banks and the lower half of the bore. Its upper half is no floor.
		var way_in := SweptRock.new()
		way_in.add(wash)
		# Beside a bank that is cut short the upper half of that would hang over the open road.
		_open_flare(way, way_in, ahead, SIDES / 4 if way.bank_road == Vector2.ZERO else TROUGH_SIDE)
		fill.append_array(_fill(way_in.faces, PackedVector3Array(), PackedVector3Array(), bed, way, Vector2(-INF, ahead), FILL_WAY_IN_M))
	if not fill.is_empty():
		out["fill"] = fill
	if not windows.is_empty():
		out["window_mesh"] = _panes(way, windows, beds, roof)
	if not find.is_empty():
		out["find"] = find


# Columns under the lowest of `over` that stands clear of the ground: [middle, size] for each, those of one height in a
# row taken together. A sheet at or under the ground, such as a bank's buried edge, does not count, so what hangs over it
# is still filled under. Under `shut` a column goes up to `hull`, whatever hangs lower. Only columns
# between `reach.x` and `reach.y` metres along the way in, their tops `under` below.
static func _fill(over: PackedVector3Array, shut: PackedVector3Array, hull: PackedVector3Array, bed: Dictionary,
		way: Course, reach: Vector2, under: float) -> Array:
	var rect: Rect2 = bed["rect"]
	var half := FILL_M * 0.5
	var wide := ceili(rect.size.x / half) + 1
	var deep := ceili(rect.size.y / half) + 1
	var low := _lowest(over, bed, FILL_OVER_M)
	var inside := _lowest(shut, bed, -INF)
	var pipe := _lowest(hull, bed, -INF)
	for k in low.size():
		if inside[k] < INF:
			low[k] = pipe[k]
	var out: Array = []
	for j in range(0, deep - 2, 2):
		var z := rect.position.y + j * half
		var run := PackedFloat32Array()
		for i in range(0, wide - 2, 2):
			var top := INF
			var open := false
			for at: int in [j * wide + i, j * wide + i + 2, (j + 1) * wide + i + 1, (j + 2) * wide + i, (j + 2) * wide + i + 2]:
				open = open or low[at] == INF
				top = minf(top, low[at])
			var x := rect.position.x + i * half
			var ground := _bed_at(bed, x + half, z + half)
			top -= under
			var along := (Vector3(x + half, 0.0, z + half) - Vector3(way.start.x, 0.0, way.start.z)).dot(way.first.z)
			if open or top <= ground or along - half < reach.x or along - half >= reach.y:
				continue
			if not run.is_empty() and absf(run[1] - x) < 0.01 and absf(run[2] - top) < FILL_LEVEL_M:
				run = PackedFloat32Array([run[0], x + FILL_M, minf(run[2], top), minf(run[3], ground - FILL_DEEP_M)])
				continue
			if not run.is_empty():
				out.append(_column(run, z))
			run = PackedFloat32Array([x, x + FILL_M, top, ground - FILL_DEEP_M])
		if not run.is_empty():
			out.append(_column(run, z))
	return out


# The lowest of `over` that stands more than `clear` over the ground, over each point of a grid twice as fine as the columns.
static func _lowest(over: PackedVector3Array, bed: Dictionary, clear: float) -> PackedFloat32Array:
	var rect: Rect2 = bed["rect"]
	var half := FILL_M * 0.5
	var wide := ceili(rect.size.x / half) + 1
	var deep := ceili(rect.size.y / half) + 1
	var low := PackedFloat32Array()
	low.resize(wide * deep)
	low.fill(INF)
	for k in range(0, over.size(), 3):
		var a := over[k]
		var b := over[k + 1]
		var c := over[k + 2]
		var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(area) < 0.001:
			continue
		var from_x := maxi(0, ceili((minf(a.x, minf(b.x, c.x)) - rect.position.x) / half - 0.001))
		var to_x := mini(wide - 1, floori((maxf(a.x, maxf(b.x, c.x)) - rect.position.x) / half + 0.001))
		var from_z := maxi(0, ceili((minf(a.z, minf(b.z, c.z)) - rect.position.y) / half - 0.001))
		var to_z := mini(deep - 1, floori((maxf(a.z, maxf(b.z, c.z)) - rect.position.y) / half + 0.001))
		for j in range(from_z, to_z + 1):
			var z := rect.position.y + j * half
			for i in range(from_x, to_x + 1):
				var x := rect.position.x + i * half
				var u := ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / area
				var v := ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / area
				if u >= -0.001 and v >= -0.001 and u + v <= 1.001:
					var y := a.y + (b.y - a.y) * u + (c.y - a.y) * v
					if y > _bed_at(bed, x, z) + clear:
						low[j * wide + i] = minf(low[j * wide + i], y)
	return low


# `run` is [from x, to x, top, foot].
static func _column(run: PackedFloat32Array, z: float) -> Array:
	return [Vector3((run[0] + run[1]) * 0.5, (run[2] + run[3]) * 0.5, z + FILL_M * 0.5), Vector3(run[1] - run[0], run[2] - run[3], FILL_M)]


static func _bed_at(bed: Dictionary, x: float, z: float) -> float:
	var rect: Rect2 = bed["rect"]
	var wide: int = bed["wide"]
	var u := clampf((x - rect.position.x) / BED_M, 0.0, wide - 1.001)
	var v := clampf((z - rect.position.y) / BED_M, 0.0, int(bed["deep"]) - 1.001)
	var i := int(u)
	var j := int(v)
	var h: PackedFloat32Array = bed["heights"]
	return lerpf(lerpf(h[j * wide + i], h[j * wide + i + 1], u - i),
			lerpf(h[(j + 1) * wide + i], h[(j + 1) * wide + i + 1], u - i), v - j)


# The rock under the low stretches of a tube, one list of rows for each run of low stations. A row is the face
# on one side from the ground up to the wall, the wall's underside, and the face down the other side.
# With each run the ways its two ends look.
static func _skirt(way: Course, ground: Callable) -> Array:
	var out: Array = []
	var bed := func(at: Vector3) -> float:
		return (ground.call(at.x, at.z, 0.0) as Vector3).y
	var run: Array[PackedVector3Array] = []
	var ways := PackedVector3Array()
	# Down the tube and how far out the two faces stand, for each row of the run.
	var wide: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	var stations := Course.stations(way.throat(), way.total - way.return_m)
	var low := _low_stations(way, stations, bed)
	for j in stations.size() + 1:
		if j == stations.size() or not low[j]:
			if run.size() > 1:
				_round_out(way, run, wide, bed)
				out.append({"rows": run, "ways": [-ways[0], ways[-1]]})
			run = []
			ways.clear()
			wide = [PackedVector2Array(), PackedVector2Array()]
			continue
		var f := way.frame(stations[j])
		var ring := way.ring(stations[j])
		var side := f.basis.x
		var middle := f.origin + Vector3.UP * way.lift(stations[j])
		var heights := PackedFloat32Array()
		for point in ring:
			heights.append(bed.call(point))
		var high := _skirt_top(ring, heights, _bank_over(way, stations[j]))
		var under: Array[Vector3] = []
		var reach := Vector2(INF, -INF)
		# On a climb the ring leans, so its wall is not beside the middle line.
		var ends := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
		for i in ring.size():
			var a := ring[i]
			var b := ring[posmod(i + 1, ring.size())]
			if (a.y - high) * (b.y - high) <= 0.0 and a.y != b.y:
				var cut := a.lerp(b, (high - a.y) / (b.y - a.y))
				var across := (cut - f.origin).dot(side)
				if across < reach.x:
					ends[0] = cut + (cut - middle).normalized() * SKIRT_CLEAR
				if across > reach.y:
					ends[1] = cut + (cut - middle).normalized() * SKIRT_CLEAR
				reach = Vector2(minf(reach.x, across), maxf(reach.y, across))
		var across_of := func(p: Vector3) -> float: return (p - f.origin).dot(side)
		# Along the ring, from where it dips under that height on the left to where it comes up again on the right.
		for i in ring.size():
			if ring[i].y < high and ring[posmod(i - 1, ring.size())].y >= high:
				for k in ring.size():
					var a := ring[posmod(i + k, ring.size())]
					if a.y >= high:
						break
					under.append(a + (a - middle).normalized() * SKIRT_CLEAR)
				break
		var row := PackedVector3Array()
		for hand: float in [-1.0, 1.0]:
			# The face stands so far out that a ball which touches it has nothing of the tube over its middle, and a ledge
			# leads from its top to the tube.
			var edge := ends[0 if hand < 0.0 else 1]
			var out_most := edge
			for p: Vector3 in under:
				if (across_of.call(p) as float) * hand > (across_of.call(out_most) as float) * hand:
					out_most = p
			var far: float = maxf(across_of.call(out_most) * hand, way.half(stations[j]).x - Tuning.RADIUS) + SKIRT_LEDGE_M
			for p in ring:
				far = maxf(far, (across_of.call(p) as float) * hand - Tuning.RADIUS + SKIRT_LEDGE_M)
			wide[0 if hand < 0.0 else 1].append(Vector2(stations[j], far))
			var top := out_most + side * (far * hand - (across_of.call(out_most) as float))
			top.y = high
			var foot := Vector3(top.x, bed.call(top) - SKIRT_SINK, top.z)
			if hand < 0.0:
				row.append_array(PackedVector3Array([foot, top, edge]))
				row.append_array(PackedVector3Array(under))
			else:
				row.append_array(PackedVector3Array([edge, top, foot]))
		run.append(row)
		ways.append(f.basis.z)
	return out


# Past the way in no face has a hollow: a ball that is pushed into one stays there. Rows between two that stand farther
# out come out to the line from the one to the other.
static func _round_out(way: Course, rows: Array[PackedVector3Array], wide: Array[PackedVector2Array], bed: Callable) -> void:
	for hand: int in [0, 1]:
		var line := PackedVector2Array()
		for at in wide[hand]:
			if at.x < way.lead:
				continue
			while line.size() > 1 and (line[-1] - line[-2]).cross(at - line[-2]) >= 0.0:
				line.remove_at(line.size() - 1)
			line.append(at)
		for i in range(1, line.size()):
			for j in rows.size():
				var at := wide[hand][j]
				if at.x <= line[i - 1].x or at.x >= line[i].x:
					continue
				var more := lerpf(line[i - 1].y, line[i].y, (at.x - line[i - 1].x) / (line[i].x - line[i - 1].x)) - at.y
				var out := way.frame(at.x).basis.x * more * (-1.0 if hand == 0 else 1.0)
				var top := 1 if hand == 0 else rows[j].size() - 2
				var foot := 0 if hand == 0 else rows[j].size() - 1
				rows[j][top] += out
				rows[j][foot] = Vector3(rows[j][top].x, bed.call(rows[j][top]) - SKIRT_SINK, rows[j][top].z)


# At which stations rock stands under the tube: where less than SKIRT_UNDER_M is free below, and one station on to both
# sides, so that nobody who stands before an end of the rock is under the low part.
static func _low_stations(way: Course, stations: PackedFloat32Array, bed: Callable) -> Array[bool]:
	var out: Array[bool] = []
	out.resize(stations.size())
	for j in stations.size():
		var floor_y: float = bed.call(way.frame(stations[j]).origin)
		for point in way.ring(stations[j]):
			if point.y - floor_y < SKIRT_UNDER_M:
				for k in range(maxi(j - 1, 0), mini(j + 2, stations.size())):
					out[k] = true
				break
	return out


# How high the rock under a ring reaches: SKIRT_OVER_M over its lowest point, or over the highest ground beside it where
# the ring lies in the ground. A lower face is a step that throws a ball up. Never over the ring itself.
static func _skirt_top(ring: PackedVector3Array, heights: PackedFloat32Array, more: float) -> float:
	var lowest := INF
	var highest := -INF
	var ground := -INF
	for i in ring.size():
		lowest = minf(lowest, ring[i].y)
		highest = maxf(highest, ring[i].y)
		ground = maxf(ground, heights[i])
	return minf(maxf(lowest, ground) + SKIRT_OVER_M + more, highest - SKIRT_CLEAR)


# The banks of a wide open way in are higher than that rock. Beside them it stands so much higher, or its top and theirs
# make a hollow that holds a ball.
static func _bank_over(way: Course, s: float) -> float:
	return SKIRT_BANK_M * smoothstep(way.bank_end() - way.throat(), way.bank_end(), s) if way.open_m > 0.0 else 0.0


# The ground under the whole tube every BED_M, for the fill.
static func _beds(way: Course, ground: Callable) -> Dictionary:
	var rect := way.bounds()
	var wide := ceili(rect.size.x / BED_M) + 1
	var deep := ceili(rect.size.y / BED_M) + 1
	var heights := PackedFloat32Array()
	heights.resize(wide * deep)
	for j in deep:
		for i in wide:
			heights[j * wide + i] = (ground.call(rect.position.x + i * BED_M, rect.position.y + j * BED_M, 0.0) as Vector3).y
	return {"rect": rect, "wide": wide, "deep": deep, "heights": heights}


static func _lay_skirt(run: Dictionary, rock: SweptRock) -> void:
	var rows: Array[PackedVector3Array] = run["rows"]
	# Between two rows the underside can have more or fewer points, so there only the faces and their ledges are joined.
	for j in rows.size() - 1:
		for ends: Array in [[0, 1], [1, 2], [-3, -2], [-2, -1]]:
			rock.join(PackedVector3Array([rows[j][ends[0]], rows[j][ends[1]]]),
				PackedVector3Array([rows[j + 1][ends[0]], rows[j + 1][ends[1]]]),
				Vector2(j * STEP_M, (j + 1) * STEP_M), true, false)
	_shut_end(rows[0], run["ways"][0], rock)
	_shut_end(rows[-1], run["ways"][1], rock)
	# Every row in between is shut too, so the hollow rock has no room for a ball.
	for j in range(1, rows.size() - 1):
		_shut_row(rows[j], run["ways"][1], rock)


# Shuts an end of the rock that looks along `way`: the whole space between its two faces, the ground and the tube.
static func _shut_end(row: PackedVector3Array, way: Vector3, rock: SweptRock) -> void:
	var points := row.duplicate()
	# The ground between the two feet is not level.
	points[0].y -= SKIRT_END_DEEP_M
	points[-1].y -= SKIRT_END_DEEP_M
	var side := points[-1] - points[0]
	side = Vector3(side.x, 0.0, side.z).normalized()
	# On a climb the tube leans out over the feet of its last row, so they step forward until nothing hangs over them.
	var level := Vector3(way.x, 0.0, way.z).normalized()
	var ahead := 0.0
	for p in points:
		ahead = maxf(ahead, (p - points[0]).dot(level))
	if ahead > SKIRT_SINK:
		for hand: Array in [[0, 1, -side], [-1, -2, side]]:
			var foot: Vector3 = points[hand[0]]
			points[hand[0]] = foot + level * ahead
			_lay_triangle(foot, points[hand[1]], points[hand[0]], hand[2], rock)
	_shut_row(points, way, rock)


# The space between a row's two faces, the ground and the tube, as one upright wall that looks along `way`.
static func _shut_row(row: PackedVector3Array, way: Vector3, rock: SweptRock) -> void:
	var points := row.duplicate()
	# Where the tube lies in the ground the feet go down under it, or the outline would cross itself.
	for p in row:
		points[0].y = minf(points[0].y, p.y - SKIRT_SINK)
		points[-1].y = minf(points[-1].y, p.y - SKIRT_SINK)
	var side := points[-1] - points[0]
	side = Vector3(side.x, 0.0, side.z).normalized()
	var outline := PackedVector2Array()
	for p in points:
		outline.append(Vector2((p - points[0]).dot(side), p.y))
	var corners := Geometry2D.triangulate_polygon(outline)
	for k in range(0, corners.size(), 3):
		_lay_triangle(points[corners[k]], points[corners[k + 1]], points[corners[k + 2]], way, rock)


# One face of the rock, drawn on the side that looks along `way`.
static func _lay_triangle(a: Vector3, b: Vector3, c: Vector3, way: Vector3, rock: SweptRock) -> void:
	var n := (c - a).cross(b - a).normalized()
	for p: Vector3 in ([a, b, c] if n.dot(way) >= 0.0 else [a, c, b]):
		rock.faces.append(p)
		rock.normals.append(n * (1.0 if n.dot(way) >= 0.0 else -1.0))
		rock.marks.append(Vector2(p.y, p.x + p.z) / STEP_M)



# The glass, which is the bore's own wall near each window, and the iron duct from there out
# through the rock.
static func _panes(way: Course, windows: Array, beds: PackedVector2Array, roof: float) -> Array:
	var glass := SweptRock.new()
	var ducts := SweptRock.new()
	var last_s := way.total + way.mouth_m
	var ground := func(x: float, z: float) -> float:
		var off := Vector3(x, way.start.y, z) - way.start
		var bed := beds[clampi(roundi((off.dot(way.first.z) + way.mouth_m) / last_s * (beds.size() - 1)), 0, beds.size() - 1)]
		return bed.x if off.dot(way.first.x) < 0.0 else bed.y
	for row: Dictionary in windows:
		var seat := way.window(row)
		var reach := seat.basis.x.length() + seat.basis.y.length() + STEP_M
		var last := PackedVector3Array()
		var near := way.locate(seat.origin).x
		for s in Course.stations(near - reach, near + reach):
			var ring := way.ring(s)
			if not last.is_empty():
				glass.join(last, ring, Vector2(s - STEP_M, s), true)
			last = ring
		var inner := PackedVector3Array()
		var outer := PackedVector3Array()
		var edge := _window_edge(1.0)
		for i in WINDOW_SIDES:
			var p: Vector2 = edge[i]
			var at := _wall_out(way, seat, p)
			inner.append(seat * Vector3(p.x, p.y, at))
			var over := inner[i]
			while at < WINDOW_REACH_M and over.y < way.cover(over.x, over.z, roof, ground):
				at += 0.2
				over = seat * Vector3(p.x, p.y, at)
			outer.append(over)
		ducts.join(inner, outer, Vector2(0.0, 1.0), false)
		_rail(way, seat, _window_edge(0.97), Vector2(0.40, 0.55), ducts)
		for x in WINDOW_BARS:
			var end := pow(1.0 - pow(absf(x), 4.0), 0.25)
			_rail(way, seat, [Vector2(x, -end), Vector2(x, -end * 0.5), Vector2(x, 0.0), Vector2(x, end * 0.5), Vector2(x, end)], Vector2(0.20, 0.45), ducts)
		_rail(way, seat, range(-8, 9).map(func(i: int) -> Vector2: return Vector2(i / 8.0, 0.0)), Vector2(0.16, 0.32), ducts)
	return [glass.arrays(), ducts.arrays()]


static func _window_edge(share: float) -> Array:
	return range(WINDOW_SIDES + 1).map(func(i: int) -> Vector2:
		var a := TAU * i / WINDOW_SIDES
		return share * Vector2(signf(cos(a)) * sqrt(absf(cos(a))), signf(sin(a)) * sqrt(absf(sin(a)))))


# How far out from the pane's middle the bore's wall lies at a place on the pane.
static func _wall_out(way: Course, seat: Transform3D, p: Vector2) -> float:
	var at := -4.0
	while at < WINDOW_REACH_M and not way.contains(seat * Vector3(p.x, p.y, at)):
		at += 0.1
	while at < WINDOW_REACH_M and way.contains(seat * Vector3(p.x, p.y, at)):
		at += 0.05
	return at


# A bar along the back of the glass, so the ball rolls over the pane and never over the iron.
# `size` is how wide it is and how deep it stands.
static func _rail(way: Course, seat: Transform3D, line: Array, size: Vector2, iron: SweptRock) -> void:
	var points := PackedVector3Array(line.map(func(p: Vector2) -> Vector3: return seat * Vector3(p.x, p.y, _wall_out(way, seat, p))))
	var last := PackedVector3Array()
	var run := 0.0
	var closed := (line[0] as Vector2).distance_to(line[-1]) < 0.001
	for i in points.size():
		var before: Vector3 = points[i - 1 if i > 0 else (-2 if closed else 0)]
		var after: Vector3 = points[i + 1 if i < points.size() - 1 else (1 if closed else i)]
		var side := (after - before).normalized().cross(seat.basis.z) * size.x * 0.5
		var deep := seat.basis.z * size.y
		var ring := PackedVector3Array([points[i] + side, points[i] - side, points[i] - side + deep, points[i] + side + deep])
		if not last.is_empty():
			var length: float = points[i].distance_to(points[i - 1])
			iron.join(last, ring, Vector2(run, run + length), false)
			run += length
		last = ring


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
	var back := f.affine_inverse()
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	var last := (row.size() - 1) * FACE_FINE
	for i in last + 1:
		var q := PI * 0.5 * (2.0 * i / last - 1.0)
		var rim := Vector3(sin(q) * size.x, cos(q) * size.y + way.lift(s), 0.0)
		var k := mini(floori(float(i) / FACE_FINE), row.size() - 2)
		var edge := row[k].lerp(row[k + 1], float(i) / FACE_FINE - k)
		# Where the rock lies lower than the rim there is no sliver, only iron.
		var at := back * edge
		inner.append(f * rim)
		outer.append(inner[i] if Vector2(at.x / size.x, (at.y - way.lift(s)) / size.y).length() < 1.0 else edge)
	rock.join(outer, inner, Vector2(0.0, RIM_M), flip, false)


# Keep the same vertices as the complete oval where the trough runs
# into the closed bore. The dry shoulders meet the ends of this arc.
# It runs from the mouth to `to`, `side` strips wide on either side of the middle.
static func _open_flare(way: Course, wall: SweptRock, to: float, side: int) -> void:
	var last := PackedVector3Array()
	var last_s := 0.0
	for s in Course.stations(-way.mouth_m, to):
		var ring := way.ring(s)
		var row := ring.slice(SIDES - side)
		row.append_array(ring.slice(0, side + 1))
		if not last.is_empty():
			wall.join(last, row, Vector2(last_s, s), true, false)
		last = row
		last_s = s


# Rises from the ground to the rim's own curve, so the oval's low sides are never a step. Gives back its last row.
static func _lay_apron(way: Course, bed: Array[PackedVector3Array], rock: SweptRock) -> PackedVector3Array:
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
	return last


# Level with the apron's crest at the back and sunk a little into the rock, so a ball rolls across it from
# rock to apron, and one that is let go beside the rim rolls forward and into the mouth.
static func _lap(way: Course, rim: PackedVector3Array, rock: SweptRock) -> void:
	var edge := way.mouth.x - 1.0 + APRON_CATCH_M
	var crest := way.apron(edge, 0.0, 1.0)
	var back := PackedVector3Array()
	for point in rim:
		var y := crest if absf((point - way.start).dot(way.first.x)) < edge else point.y
		back.append(Vector3(point.x, y - APRON_SINK, point.z) + way.first.z * APRON_LAP_M)
	var beside := ceili(APRON_SPAN * APRON_FLANK_M / (2.0 * (way.mouth.x + APRON_FLANK_M)))
	var run := Vector2(way.apron_m, way.apron_m + APRON_LAP_M)
	rock.join(rim.slice(0, beside), back.slice(0, beside), run, true, false)
	rock.join(rim.slice(-beside), back.slice(-beside), run, true, false)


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
