extends RefCounted
## Geometry of a swept channel: a floor and two quarter-round walls carried along a path of legs.
## A row gives `at`, `heading_deg`, `pitch_deg`, `half`, `wall`, `bank_deg` and `legs`; each leg is
## [length_m, turn_deg, end_pitch_deg, end_half_m, end_wall_m, end_bank_deg]. Turn, pitch, width, wall
## and bank change evenly over a leg, so a path never has a kink. Heading 0 runs toward +z and 90 toward
## +x. A positive bank turns the section about the path, raising its right-hand side. `walls: "right"`
## leaves the left side flat, for a curved wall along one side of a deck. `rail: [side, from_m, to_m]` stands a rail
## upright on the left (-1) or right (1) edge over that stretch of the path. `hem_to` is the height of the ground
## beside a channel that lies almost flush with it: see `hem`. `back: [slope_deg, upright_to_m, full_from_m, floor_y]`
## fills the space behind the left lip: see `back`.

const RunOut := preload("res://src/world/run_out.gd")

const STEP_M := 1.0
const ARC := 6
## The wall never leans past this. The ball keeps its travel on faces up to about 63 degrees and takes a
## full impact on anything steeper, so a 60 degree bank turns it without costing speed.
const BANK := PI / 3.0
## Steps from one panel point of the trusses under a channel to the next, and from one pair of legs to the next.
const BAY := 6
const BENT := BAY * 3
const LEG_M := 0.9
const RAIL_M := 1.6
const BEAM_M := 0.8
const CHORD_DROP_M := 0.8
## The wall under the end of a ramp stops this far below its floor. Level with it, its upper edge made a ball hop that
## rolled on to the next floor.
const END_UNDER_M := 0.05
const TRUSS_M := 2.4
## Under a truss a ball has room to roll, or there is no truss.
const HEADROOM_M := 2.6
const SADDLE_M := 18.0
## A block carries a pipe up to this height, legs carry it above.
const PIER_M := 7.0
const PIER_LONG_M := 2.4
## The upright part of a wall's back leans this much for each metre of its height. It is drawn in this many plates.
const BACK_LEAN := 0.08
const BACK_PARTS := 8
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


static func surface(path: Array[Frame]) -> Array:
	var out := []
	for i in path.size() - 1:
		var near := section(path[i])
		var far := section(path[i + 1])
		for k in near.size() - 1:
			var run := path[i].run
			out.append([near[k], far[k], far[k + 1], run])
			out.append([near[k], far[k + 1], near[k + 1], run])
	return out.filter(func(t): return (t[1] - t[0]).cross(t[2] - t[0]).length_squared() > 0.000001)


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


## Vertical sides from the lip down to `floor_y` and a closed far end, so a ramp or a wedge has no underside to roll into
## and a curved wall no hollow behind it that holds a ball.
## `closed_start` closes the near end too, for a chute that starts high in the air. No side stands under a `hem`: its
## upper edge would kick a ball that rolls over it.
static func skirt(path: Array[Frame], floor_y: float, closed_start := false, hem_y := -INF) -> Array:
	var out := []
	for i in path.size() - 1:
		for side: float in [-1.0, 1.0]:
			if _runs_out(path[i], side, hem_y) and _runs_out(path[i + 1], side, hem_y):
				continue
			var a := lip(path[i], side)
			var b := lip(path[i + 1], side)
			out.append_array(_drop(a, b, floor_y, path[i].run))
	var ends := [path[path.size() - 1]]
	if closed_start:
		ends.append(path[0])
	for end: Frame in ends:
		var top := end.at + Vector3.DOWN * END_UNDER_M
		out.append_array(_drop(top - end.right * end.half, top + end.right * end.half, floor_y, end.run))
	return out


## Where a side without a wall lies a little over `ground_y`, its floor runs out so flat until it is under the ground: a
## ball at speed is thrown up by an edge of a few centimetres. The solid and the drawing both take it.
static func hem(path: Array[Frame], ground_y: float) -> Array:
	var out := []
	for i in path.size() - 1:
		for side: float in [-1.0, 1.0]:
			var a := lip(path[i], side)
			var b := lip(path[i + 1], side)
			var c := _hem_foot(path[i + 1], side, ground_y)
			var d := _hem_foot(path[i], side, ground_y)
			if a.distance_to(d) + b.distance_to(c) < 0.01:
				continue
			if side < 0.0:
				out.append_array([[a, d, c, path[i].run], [a, c, b, path[i].run]])
			else:
				out.append_array([[a, b, c, path[i].run], [a, c, d, path[i].run]])
	return out


## What fills the space behind a wall that leans over whoever rolls there: from its left lip down to `floor_y`, upright
## along the first metres of the path and from `full_from_m` on a bank of `slope_deg`, which a ball rolls up and over. The
## solid and the drawing both take it, in pairs of triangles.
static func back(row: Dictionary, path: Array[Frame]) -> Array:
	var out := []
	if not row.has("back"):
		return out
	var rows: Array[PackedVector3Array] = []
	for f in path:
		rows.append(_down_the_back(f, row["back"]))
	for i in path.size() - 1:
		for k in rows[i].size() - 1:
			var a := rows[i][k]
			var b := rows[i + 1][k]
			var c := rows[i + 1][k + 1]
			var d := rows[i][k + 1]
			out.append_array([[a, d, c, path[i].run], [a, c, b, path[i].run]])
	return out


static func _down_the_back(f: Frame, shape: Array) -> PackedVector3Array:
	var edge := lip(f, -1.0)
	var over := maxf(0.0, edge.y - float(shape[3]))
	var lies := smoothstep(float(shape[1]), float(shape[2]), f.run)
	var reach := over * lerpf(BACK_LEAN, 1.0 / tan(deg_to_rad(float(shape[0]))), lies)
	var away := -Vector3(f.right.x, 0.0, f.right.z).normalized()
	var out := PackedVector3Array()
	for k in BACK_PARTS + 1:
		var share := float(k) / BACK_PARTS
		out.append(edge + away * reach * share + Vector3.DOWN * over * share)
	return out


static func _runs_out(f: Frame, side: float, ground_y: float) -> bool:
	return lip(f, side).y - ground_y <= RunOut.FROM_M and foot(f, side) <= 0.01


static func _hem_foot(f: Frame, side: float, ground_y: float) -> Vector3:
	var edge := lip(f, side)
	var over := edge.y - ground_y
	if over <= 0.0 or not _runs_out(f, side, ground_y):
		return edge
	var level := Vector3(f.right.x, 0.0, f.right.z).normalized() * side
	return edge + level * over / RunOut.SLOPE + Vector3.DOWN * over


## The upper edge of the channel on that side (-1 left, 1 right).
static func lip(f: Frame, side: float) -> Vector3:
	return f.at + f.right * side * f.half + f.up * rise(f, side * f.half)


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
