extends RefCounted
## Geometry of a swept channel: a floor and two quarter-round walls carried along a path of legs.
## A row gives `at`, `heading_deg`, `pitch_deg`, `half`, `wall`, `bank_deg` and `legs`; each leg is
## [length_m, turn_deg, end_pitch_deg, end_half_m, end_wall_m, end_bank_deg]. Turn, pitch, width, wall
## and bank change evenly over a leg, so a path never has a kink. Heading 0 runs toward +z and 90 toward
## +x. A positive bank turns the section about the path, raising its right-hand side. `walls: "right"`
## leaves the left side flat, for a curved wall along one side of a deck.

const STEP_M := 1.0
const ARC := 6
## The wall never leans past this. The ball keeps its travel on faces up to about 63 degrees and takes a
## full impact on anything steeper, so a 60 degree bank turns it without costing speed.
const BANK := PI / 3.0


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


## Vertical sides down to `floor_y` and a closed far end, so a ramp or a wedge has no underside to roll into.
static func skirt(path: Array[Frame], floor_y: float) -> Array:
	var out := []
	for i in path.size() - 1:
		for side: float in [-1.0, 1.0]:
			var a := path[i].at + path[i].right * side * path[i].half
			var b := path[i + 1].at + path[i + 1].right * side * path[i + 1].half
			out.append_array(_drop(a, b, floor_y, path[i].run))
	var last: Frame = path[path.size() - 1]
	out.append_array(_drop(last.at - last.right * last.half, last.at + last.right * last.half, floor_y, last.run))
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
