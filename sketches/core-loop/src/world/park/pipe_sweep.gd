extends RefCounted
## Geometry of a swept channel: a floor and two quarter-round walls carried along a path of legs.
## A row gives `at`, `heading_deg`, `pitch_deg`, `half`, `wall`, `bank_deg` and `legs`; each leg is
## [length_m, turn_deg, end_pitch_deg, end_half_m, end_wall_m, end_bank_deg]. Turn, pitch, width, wall
## and bank change evenly over a leg, so a path never has a kink. Heading 0 runs toward +z and 90 toward
## +x. A positive bank turns the section about the path, raising its right-hand side. `walls: "right"`
## leaves the left side flat, for a curved wall along one side of a deck. `rail: [side, from_m, to_m]` stands a rail
## upright on the left (-1) or right (1) edge over that stretch of the path.

const STEP_M := 1.0
const ARC := 6
## A plate is cut into strips until the slope along the travel jumps by about this much from one face to the next. On a
## floor that twists or turns downhill a plate is not flat, and its fold throws a fast ball: 7 degrees at 50 m/s is a
## kick of 6 m/s.
const JUMP_DEG := 1.0
## The wall never leans past this. The ball keeps its travel on faces up to about 63 degrees and takes a
## full impact on anything steeper, so a 60 degree bank turns it without costing speed.
const BANK := PI / 3.0
## Steps from one panel point of the trusses under a channel to the next, and from one pair of legs to the next.
const BAY := 6
const BENT := BAY * 3
const LEG_M := 0.9
const RAIL_M := 1.6
## Where the end of one row lies flush on the floor of another, a tongue this long carries it on and this deep under
## that floor. An end that stood free there threw a ball at 15 m/s into the air, though it was 3 mm high.
const FLUSH_M := 0.01
const TONGUE_M := 4.0
const TONGUE_DEEP_M := 0.03
const ACROSS_SAMPLES := 16
const BEAM_M := 0.8
const CHORD_DROP_M := 0.8
const TRUSS_M := 2.4
## Under a truss a ball has room to roll, or there is no truss.
const HEADROOM_M := 2.6
const SADDLE_M := 18.0
## A block carries a pipe up to this height, legs carry it above.
const PIER_M := 7.0
const PIER_LONG_M := 2.4
## What settles a ball and the water across a channel.
const GRAVITY := 26.0
const BALL_MPS := 50.0
const WATER_MPS := 17.0
const SHEET_RIM_M := 1.0


class Frame:
	var at := Vector3.ZERO
	var forward := Vector3.BACK
	var right := Vector3.RIGHT
	var up := Vector3.UP
	var half := 5.0
	var wall := 0.0
	var run := 0.0
	var one_sided := false


static func frames(row: Dictionary) -> Array[Frame]:
	var start: Array = row["at"]
	var at := Vector3(float(start[0]), float(start[1]), float(start[2]))
	var heading := float(row.get("heading_deg", 0.0))
	var pitch := float(row.get("pitch_deg", 0.0))
	var half := float(row.get("half", 5.0))
	var wall := float(row.get("wall", 0.0))
	var bank := float(row.get("bank_deg", 0.0))
	var run := 0.0
	var out: Array[Frame] = [_frame(at, heading, pitch, half, wall, run, bank)]
	for leg: Array in row["legs"]:
		var length := float(leg[0])
		var turn := float(leg[1])
		var end_pitch := float(leg[2])
		var end_half: float = float(leg[3]) if leg.size() > 3 else half
		var end_wall: float = float(leg[4]) if leg.size() > 4 else wall
		var end_bank: float = float(leg[5]) if leg.size() > 5 else bank
		var steps := maxi(1, ceili(length / STEP_M))
		var ds := length / steps
		for i in steps:
			var mid := (i + 0.5) / steps
			var end := float(i + 1) / steps
			at += _direction(heading + turn * mid, lerpf(pitch, end_pitch, mid)) * ds
			run += ds
			out.append(_frame(at, heading + turn * end, lerpf(pitch, end_pitch, end),
				lerpf(half, end_half, end), lerpf(wall, end_wall, end), run, lerpf(bank, end_bank, end)))
		heading += turn
		pitch = end_pitch
		half = end_half
		wall = end_wall
		bank = end_bank
	if str(row.get("walls", "")) == "right":
		for f in out:
			f.one_sided = true
	return out


## `tongues` are the row's own from `tongues()`.
static func surface(path: Array[Frame], own_tongues := {}) -> Array:
	var out := []
	var lines: Array[PackedVector3Array] = []
	for f in path:
		lines.append(section(f))
	var strips: Array[PackedInt32Array] = []
	for i in path.size() - 1:
		strips.append(_strips(lines[i], lines[i + 1]))
	for i in path.size() - 1:
		var near := lines[i]
		var far := lines[i + 1]
		var before := strips[maxi(i - 1, 0)]
		var after := strips[mini(i + 1, strips.size() - 1)]
		var run := path[i].run
		for k in near.size() - 1:
			var here := strips[i][k]
			var starts := maxi(here, before[k])
			var ends := maxi(here, after[k])
			var first: Vector2 = own_tongues.get("start", Vector2.ZERO) if i == 0 and k == ARC + 1 else Vector2.ZERO
			var last: Vector2 = own_tongues.get("end", Vector2.ZERO) if i == path.size() - 2 and k == ARC + 1 else Vector2.ZERO
			if first != last:
				var from := _divide(near[k], near[k + 1], starts) if first == Vector2.ZERO else _spots(near[k], near[k + 1], first)
				var to := _divide(far[k], far[k + 1], ends) if last == Vector2.ZERO else _spots(far[k], far[k + 1], last)
				_plate(out, from, to, run)
				if first != Vector2.ZERO:
					_tongue(out, path[i], from, -1.0, run)
				if last != Vector2.ZERO:
					_tongue(out, path[i + 1], to, 1.0, run)
			elif starts == 1 and ends == 1:
				_face(out, near[k], far[k], far[k + 1], run)
				_face(out, near[k], far[k + 1], near[k + 1], run)
			else:
				_plate(out, _divide(near[k], near[k + 1], starts), _divide(far[k], far[k + 1], ends), run)
	return out


## The corners of an edge, and the two between which a tongue goes on, as shares of the edge.
static func _spots(from: Vector3, to: Vector3, between: Vector2) -> PackedVector3Array:
	return PackedVector3Array([from, from.lerp(to, between.x), from.lerp(to, between.y), to])


static func _tongue(out: Array, f: Frame, edge: PackedVector3Array, ahead: float, run: float) -> void:
	var away := f.forward * ahead * TONGUE_M - f.up * TONGUE_DEEP_M
	var near := PackedVector3Array([edge[1], edge[2]])
	var far := PackedVector3Array([edge[1] + away, edge[2] + away])
	if ahead > 0.0:
		_plate(out, near, far, run)
	else:
		_plate(out, far, near, run)


## Which ends of which rows need a tongue: id -> {"start" or "end": the stretch of its flat floor, as shares of it, that
## lies flush on another row's floor}.
static func tongues(paths: Dictionary) -> Dictionary:
	var out := {}
	for id: String in paths:
		var path: Array[Frame] = paths[id]
		for end: Array in [["start", path[0], -1.0], ["end", path[path.size() - 1], 1.0]]:
			for other: String in paths:
				var stretch := Vector2.ZERO if other == id else _flush(end[1], end[2], paths[other])
				if stretch != Vector2.ZERO:
					out.get_or_add(id, {})[end[0]] = stretch
	return out


static func _flush(end: Frame, ahead: float, floor_path: Array[Frame]) -> Vector2:
	var from := -flat(end, -1.0)
	var to := flat(end, 1.0)
	var under := _under(end.at + end.right * from, end.at + end.right * to, end.forward * ahead * TONGUE_M, floor_path)
	if under.is_empty():
		return Vector2.ZERO
	var lies := func(share: float) -> bool:
		var p := end.at + end.right * lerpf(from, to, share)
		return absf(over_floor(under, p)) <= FLUSH_M and over_floor(under, p + end.forward * ahead * TONGUE_M) < INF
	var first := -1
	var last := -1
	for k in ACROSS_SAMPLES + 1:
		if lies.call(float(k) / ACROSS_SAMPLES):
			first = k if first < 0 else first
			last = k
	if first < 0 or first == last:
		return Vector2.ZERO
	return Vector2(_rim_of(lies, first, -1), _rim_of(lies, last, 1))


## The stretch of a path with every plate that the edge a-b, or the same edge moved by `on`, can lie over.
static func _under(a: Vector3, b: Vector3, on: Vector3, path: Array[Frame]) -> Array[Frame]:
	var middle := (a + b + on) * 0.5
	var reach := (a - b).length() * 0.5 + on.length() + STEP_M
	var first := -1
	var last := -1
	var i := 0
	while i < path.size() - 1:
		var f := path[i]
		var far := f.at.distance_to(middle) - reach - f.half
		if far > STEP_M:
			i += maxi(1, floori(far * 0.5 / STEP_M))
			continue
		var from := (a - f.at).dot(f.forward)
		var to := (b - f.at).dot(f.forward)
		var further := on.dot(f.forward)
		if minf(from, to) + minf(further, 0.0) < STEP_M * 1.01 and maxf(from, to) + maxf(further, 0.0) > -0.01:
			first = i if first < 0 else first
			last = i
		i += 1
	if first < 0:
		return []
	return path.slice(first, last + 2)


## Where between two samples the floor under an end stops.
static func _rim_of(lies: Callable, sample: int, way: int) -> float:
	var inside := float(sample) / ACROSS_SAMPLES
	var outside := clampf(float(sample + way) / ACROSS_SAMPLES, 0.0, 1.0)
	for i in 10:
		var middle := (inside + outside) * 0.5
		if lies.call(middle):
			inside = middle
		else:
			outside = middle
	return inside


## How high `p` lies over the flat floor of a channel; INF beside it.
static func over_floor(path: Array[Frame], p: Vector3) -> float:
	for i in path.size() - 1:
		var f := path[i]
		var rel := p - f.at
		var along := rel.dot(f.forward)
		if along < -0.001 or along > path[i + 1].run - f.run + 0.001:
			continue
		var across := rel.dot(f.right)
		if across >= -flat(f, -1.0) and across <= flat(f, 1.0) and absf(rel.dot(f.up)) < 1.0:
			return rel.dot(f.up)
	return INF


## How many strips each plate between two outlines needs. A jump is as big as its strip is wide; shorter steps along the
## path would not make it smaller.
static func _strips(near: PackedVector3Array, far: PackedVector3Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in near.size() - 1:
		out.append(maxi(1, ceili(_twist(near[k], far[k], far[k + 1], near[k + 1]) / deg_to_rad(JUMP_DEG))))
	return out


## How much steeper one long edge of the plate a-b-c-d runs than the other, a-b against d-c. A flat plate has none.
static func _twist(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> float:
	var left := b - a
	var right := c - d
	if left.is_equal_approx(right):
		return 0.0
	var out := (c - a).cross(b - d)
	var short := minf(left.length(), right.length())
	if out.length_squared() < 0.000001 or short < 0.05:
		return 0.0
	return absf((right - left).dot(out.normalized())) / short


static func _divide(from: Vector3, to: Vector3, count: int) -> PackedVector3Array:
	var out := PackedVector3Array([from])
	for j in range(1, count):
		out.append(from.lerp(to, float(j) / count))
	out.append(to)
	return out


## A sliver is no face.
static func _face(out: Array, a: Vector3, b: Vector3, c: Vector3, run: float) -> void:
	if (b - a).cross(c - a).length_squared() > 0.000001:
		out.append([a, b, c, run])


## The faces between two divided edges. Neighbouring plates share every corner, so a ball meets no loose edge.
static func _plate(out: Array, near: PackedVector3Array, far: PackedVector3Array, run: float) -> void:
	var n := near.size() - 1
	var m := far.size() - 1
	var p := 0
	var q := 0
	while p < n or q < m:
		if q < m and (q + 1) * n <= (p + 1) * m:
			_face(out, near[p], far[q], far[q + 1], run)
			q += 1
		else:
			_face(out, near[p], far[q], near[p + 1], run)
			p += 1


## Across the channel, left lip to right lip: a straight 60 degree lip `wall` metres long on a rounded
## foot of radius `wall`, either side of a flat floor.
static func section(f: Frame) -> PackedVector3Array:
	var left := _side(f, 0.0 if f.one_sided else f.wall)
	var out := PackedVector3Array()
	for i in range(left.size() - 1, -1, -1):
		out.append(f.at - f.right * left[i].x + f.up * left[i].y)
	for point in _side(f, f.wall):
		out.append(f.at + f.right * point.x + f.up * point.y)
	return out


## One side from the foot of its wall to its lip, as (across, up).
static func _side(f: Frame, wall: float) -> Array[Vector2]:
	var r := minf(wall, f.half / (sin(BANK) + cos(BANK)))
	var flat := f.half - r * (sin(BANK) + cos(BANK))
	var points: Array[Vector2] = []
	for k in ARC + 1:
		var bend := BANK * k / ARC
		points.append(Vector2(flat + r * sin(bend), r * (1.0 - cos(bend))))
	points.append(points[ARC] + Vector2(cos(BANK), sin(BANK)) * r)
	return points


static func depth(f: Frame) -> float:
	return minf(f.wall, f.half / (sin(BANK) + cos(BANK))) * (1.0 - cos(BANK) + sin(BANK))


## Where the truss on that side (-1 left, 1 right) hangs under the floor.
static func chord(f: Frame, side: float) -> Vector3:
	var r := minf(f.wall, f.half / (sin(BANK) + cos(BANK)))
	var flat := f.half - r * (sin(BANK) + cos(BANK))
	return f.at + f.right * side * maxf(2.4, flat * 0.86) - f.up * CHORD_DROP_M


static func room_for_truss(f: Frame, ground: Callable) -> bool:
	for side: float in [-1.0, 1.0]:
		var p := chord(f, side)
		if p.y - TRUSS_M - _ground_at(ground, p) < HEADROOM_M:
			return false
	return true


## The pairs of legs that carry a channel, each as [left foot, left head, right foot, right head]. What is drawn and
## what is solid both come from here.
static func bents(path: Array[Frame], ground: Callable) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for i in range(BENT, path.size(), BENT):
		var drop := BEAM_M * 0.5 + 0.2 + (TRUSS_M if room_for_truss(path[i], ground) else 0.0)
		var pair := PackedVector3Array()
		for side: float in [-1.0, 1.0]:
			var head := chord(path[i], side) + Vector3.DOWN * drop
			var foot := Vector3(head.x, _ground_at(ground, head), head.z)
			if head.y - foot.y > 1.2:
				pair.append_array([foot, head])
		if pair.size() == 4:
			out.append(pair)
	return out


## What a standing pipe rests on, every SADDLE_M along it, in the same four points as `bents`. A pipe close to the
## ground lies on a pier instead: two points, foot and head of one block.
static func saddles(row: Dictionary, ground: Callable) -> Array[PackedVector3Array]:
	var from := Vector3(row["from"][0], row["from"][1], row["from"][2])
	var to := Vector3(row["to"][0], row["to"][1], row["to"][2])
	var radius := float(row["radius"])
	var out: Array[PackedVector3Array] = []
	var level := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if level.length() < SADDLE_M:
		return out
	var side := Vector3.UP.cross(level.normalized())
	var count := floori(from.distance_to(to) / SADDLE_M)
	for k in count:
		var middle := from.lerp(to, (k + 0.6) / count)
		var belly := middle + Vector3.DOWN * radius * from.distance_to(to) / level.length()
		var low := _ground_at(ground, belly)
		var tall := belly.y - low
		if tall > PIER_M:
			var pair := PackedVector3Array()
			for way: float in [-1.0, 1.0]:
				var head := belly + side * way * radius * 0.62 + Vector3.DOWN * BEAM_M
				pair.append_array([Vector3(head.x, _ground_at(ground, head), head.z), head])
			out.append(pair)
		elif tall > -radius * 0.5:
			out.append(PackedVector3Array([Vector3(belly.x, low, belly.z), belly + Vector3.UP * radius * 0.7]))
	return out


static func _ground_at(ground: Callable, p: Vector3) -> float:
	return float(ground.call(p.x, p.z)) if ground.is_valid() else 0.0


## The feet of a channel's rail, one at each step. What is drawn and what is solid both stand on them.
static func rail(row: Dictionary, path: Array[Frame]) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not row.has("rail"):
		return out
	for f in path:
		if f.run >= float(row["rail"][1]) and f.run <= float(row["rail"][2]):
			out.append(f.at + f.right * signf(float(row["rail"][0])) * f.half)
	return out


## Vertical sides down to `floor_y` and a closed far end, so a ramp or a wedge has no underside to roll into.
## `closed_start` closes the near end too, for a chute that starts high in the air.
static func skirt(path: Array[Frame], floor_y: float, closed_start := false) -> Array:
	var out := []
	for i in path.size() - 1:
		for side: float in [-1.0, 1.0]:
			var a := path[i].at + path[i].right * side * path[i].half
			var b := path[i + 1].at + path[i + 1].right * side * path[i + 1].half
			out.append_array(_drop(a, b, floor_y, path[i].run))
	var ends := [path[path.size() - 1]]
	if closed_start:
		ends.append(path[0])
	for end: Frame in ends:
		out.append_array(_drop(end.at - end.right * end.half, end.at + end.right * end.half, floor_y, end.run))
	return out


## Whether `p` lies in the open space the channel encloses, clear above its own surface. Two channels
## that each drop the other's triangles found there become the union of the two.
static func holds(path: Array[Frame], p: Vector3) -> bool:
	for f in path:
		var rel := p - f.at
		var tall := depth(f)
		if rel.length_squared() > (f.half + tall + 2.0) * (f.half + tall + 2.0):
			continue
		if absf(rel.dot(f.forward)) > STEP_M:
			continue
		var across := rel.dot(f.right)
		var height := rel.dot(f.up)
		if absf(across) < f.half - 0.05 and height > rise(f, across) + 0.15 and height < tall + 1.0:
			return true
	return false


## How high the surface stands `across` metres right of the middle of the channel (left is negative).
static func rise(f: Frame, across: float) -> float:
	if f.one_sided and across < 0.0:
		return 0.0
	var r := minf(f.wall, f.half / (sin(BANK) + cos(BANK)))
	var flat := f.half - r * (sin(BANK) + cos(BANK))
	var out := absf(across) - flat
	if out <= 0.0:
		return 0.0
	if out <= r * sin(BANK):
		return r - sqrt(r * r - out * out)
	return r * (1.0 - cos(BANK)) + (out - r * sin(BANK)) * tan(BANK)


## The radius of the wall's foot on one side: -1 is the left one, which a channel can do without.
static func foot(f: Frame, side: float) -> float:
	return 0.0 if f.one_sided and side < 0.0 else minf(f.wall, f.half / (sin(BANK) + cos(BANK)))


static func flat(f: Frame, side: float) -> float:
	return f.half - foot(f, side) * (sin(BANK) + cos(BANK))


## Where a ball at speed settles across the channel at each step, and where slow water does: x is the place, y the
## half width, then the same for the water. Both ride up the outside of a bend, as far as their speed carries them.
## A `sheet` of water covers the plate instead, up to SHEET_RIM_M under a wall's lip. What is drawn and what pushes
## both come from here.
static func lanes(path: Array[Frame], sheet := false) -> Array[Vector4]:
	var raw: Array[Vector4] = []
	for i in path.size():
		var f := path[i]
		var a := path[maxi(0, i - 2)]
		var b := path[mini(path.size() - 1, i + 2)]
		var bend := (b.forward - a.forward) / maxf(0.1, b.run - a.run)
		var ball := _settle(f, bend, BALL_MPS)
		var water := _sheet(f) if sheet else _settle(f, bend, WATER_MPS)
		raw.append(Vector4(ball.x, ball.y, water.x, water.y))
	var out: Array[Vector4] = []
	for i in raw.size():
		var sum := Vector4.ZERO
		var n := 0
		for k in range(maxi(0, i - 9), mini(raw.size(), i + 10)):
			sum += raw[k]
			n += 1
		out.append(sum / n)
	return out


static func _sheet(f: Frame) -> Vector2:
	var left := minf(-f.half * 0.5, along_plate(f, -f.half) + SHEET_RIM_M)
	var right := maxf(f.half * 0.5, along_plate(f, f.half) - SHEET_RIM_M)
	return Vector2((left + right) * 0.5, (right - left) * 0.5)


static func _settle(f: Frame, bend: Vector3, mps: float) -> Vector2:
	var pull := Vector3.DOWN * GRAVITY - bend * mps * mps
	var aside := pull.dot(f.right)
	var lean := atan2(absf(aside), maxf(0.1, -pull.dot(f.up)))
	var r := foot(f, aside)
	var high := flat(f, aside) + r * minf(lean, BANK) + r * 0.45 * smoothstep(BANK, PI * 0.5, lean)
	var on_wall := smoothstep(0.06, 0.45, lean) if r > 0.3 else 0.0
	return Vector2(signf(aside) * high * on_wall, lerpf(f.half * 0.42, maxf(2.4, r * 0.62), on_wall))


## How far from the middle a spot `across` the channel lies, measured along the plate as `lanes` does.
static func along_plate(f: Frame, across: float) -> float:
	var side := -1.0 if across < 0.0 else 1.0
	var r := foot(f, side)
	var past := absf(across) - flat(f, side)
	if past <= 0.0 or r <= 0.001:
		return across
	var arc := r * sin(BANK)
	return side * (flat(f, side) + (r * asin(past / r) if past <= arc else r * BANK + (past - arc) / cos(BANK)))


static func _drop(a: Vector3, b: Vector3, floor_y: float, run: float) -> Array:
	var low_a := Vector3(a.x, minf(a.y, floor_y), a.z)
	var low_b := Vector3(b.x, minf(b.y, floor_y), b.z)
	var out := []
	for t in [[a, b, low_b], [a, low_b, low_a]]:
		if (t[1] - t[0]).cross(t[2] - t[0]).length_squared() > 0.000001:
			out.append([t[0], t[1], t[2], run])
	return out


static func _direction(heading_deg: float, pitch_deg: float) -> Vector3:
	var h := deg_to_rad(heading_deg)
	var p := deg_to_rad(pitch_deg)
	return Vector3(sin(h) * cos(p), sin(p), cos(h) * cos(p))


static func _frame(at: Vector3, heading: float, pitch: float, half: float, wall: float, run: float,
		bank: float) -> Frame:
	var f := Frame.new()
	f.at = at
	f.forward = _direction(heading, pitch)
	var h := deg_to_rad(heading)
	f.right = Vector3(cos(h), 0.0, -sin(h))
	f.up = f.forward.cross(f.right).normalized()
	var tilt := deg_to_rad(bank)
	var level := f.right
	f.right = level * cos(tilt) + f.up * sin(tilt)
	f.up = f.up * cos(tilt) - level * sin(tilt)
	f.half = half
	f.wall = wall
	f.run = run
	return f
