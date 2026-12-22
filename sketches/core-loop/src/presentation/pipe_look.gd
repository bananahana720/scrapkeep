extends Node3D
## Dresses a park's channels (`pipe_rows`, src/world/park/pipe_works.gd) as riveted steel on trusses. Everything is
## built along the same path the ball rolls on, so a row that bends or moves takes its plates, ribs and legs along.
## The ridden face lies exactly on the solid one; all other iron keeps outside it.

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const Iron := preload("res://src/presentation/riveted_iron.gd")

## Steps of the path to one plate, one rib and half a truss bay.
const COURSE := 3
const STRAKE_M := 2.6
const SKIN_M := 0.05
const RIB_M := 0.5
const BRACE_FROM_M := 5.0
const CHUNK := 8
## Steps to one pour of a ramp.
const POUR := 6
## One ring of a main.
const RING_M := 3.1
const GRAVITY := 26.0
const BALL_MPS := 50.0
const WATER_MPS := 17.0
const IRON_RANGE_M := 420.0
const PANES := 4
const SHARDS := 34
const SHARD_LIFE_S := 2.2

## A place on the channel's section: `s` metres round it from the middle, negative on the left.
class Spot:
	var at: Vector3
	var out: Vector3
	var across: Vector3


class Shard extends Node3D:
	var speed := Vector3.ZERO
	var spin := Vector3.ZERO
	var _age := 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age > SHARD_LIFE_S:
			queue_free()
			return
		speed.y -= GRAVITY * delta
		position += speed * delta
		rotation += spin * delta
		scale = Vector3.ONE * minf(1.0, (SHARD_LIFE_S - _age) * 4.0)


var _dice := RandomNumberGenerator.new()
var _skylights := {}


## Dresses what `works` built from `rows` and hides the grey faces it stands in for.
static func dress(works: Node3D, rows: Array, ground: Callable) -> Node3D:
	var look := (load("res://src/presentation/pipe_look.gd") as GDScript).new() as Node3D
	look.name = "PipeLook"
	works.add_child(look)
	works.kicker_broke.connect(look.shatter)
	for row: Dictionary in rows:
		var id := String(row.get("id", ""))
		if not works.has_node(id):
			continue
		match row["kind"]:
			"channel" when float(row.get("flow_mps", 0.0)) > 0.0:
				_clear(works.get_node(id))
				look.channel(row, ground)
			"channel" when row.has("skirt_to"):
				_clear(works.get_node(id))
				look.ramp(row)
			"board":
				_clear(works.get_node(id))
				look.screen(row, ground)
			"kicker":
				look.skylight(row, works.get_node(id).get_child(1))
			"pipe":
				_clear(works.get_node(id))
				look.main(row, ground)
			"crane":
				_clear(works.get_node(id))
				look.crane(row, works.crane(id))
	return look


static func _clear(built: Node) -> void:
	for grey: MeshInstance3D in built.find_children("*", "MeshInstance3D", true, false):
		grey.visible = false


func channel(row: Dictionary, ground: Callable) -> void:
	_dice.seed = hash(String(row["id"]))
	var path := PipeSweep.frames(row)
	var lanes := _lanes(path)
	var courses := (path.size() - 1) / COURSE
	var skin := Iron.new(_dice)
	var iron := Iron.new(_dice)
	for c in courses:
		var first := c * COURSE
		var last := path.size() - 1 if c == courses - 1 else first + COURSE
		_course(skin, iron, path, lanes, c, first, last)
		_rib(iron, path[first])
		if c == courses - 1:
			_rib(iron, path[last])
		if first % PipeSweep.BAY == 0 and first + PipeSweep.BAY < path.size():
			_truss_bay(iron, path[first], path[first + PipeSweep.BAY], ground)
		if (c + 1) % CHUNK == 0 or c == courses - 1:
			skin.show(self)
			iron.show(self, IRON_RANGE_M)
			skin = Iron.new(_dice)
			iron = Iron.new(_dice)
	if row.get("stilts", false):
		for bent in PipeSweep.bents(path, ground):
			var legs := Iron.new(_dice)
			_bent(legs, bent)
			legs.show(self, IRON_RANGE_M)


static func _foot(f: PipeSweep.Frame) -> float:
	return minf(f.wall, f.half / (sin(PipeSweep.BANK) + cos(PipeSweep.BANK)))


static func _flat(f: PipeSweep.Frame) -> float:
	return f.half - _foot(f) * (sin(PipeSweep.BANK) + cos(PipeSweep.BANK))


## From the middle to the lip, along the plate.
static func _reach(f: PipeSweep.Frame) -> float:
	return _flat(f) + _foot(f) * (PipeSweep.BANK + 1.0)


static func _spot(f: PipeSweep.Frame, s: float) -> Spot:
	var side := -1.0 if s < 0.0 else 1.0
	var r := _foot(f)
	var past := absf(s) - _flat(f)
	var lean := clampf(past / r, 0.0, PipeSweep.BANK) if r > 0.001 else 0.0
	var x := absf(s)
	var y := 0.0
	if past > 0.0:
		var up_lip := maxf(0.0, past - r * PipeSweep.BANK)
		x = _flat(f) + r * sin(lean) + up_lip * cos(PipeSweep.BANK)
		y = r * (1.0 - cos(lean)) + up_lip * sin(PipeSweep.BANK)
	var out := Spot.new()
	out.at = f.at + f.right * side * x + f.up * y
	out.out = f.up * cos(lean) - f.right * side * sin(lean)
	out.across = f.right * cos(lean) + f.up * side * sin(lean)
	return out


## Where a ball at speed settles across the channel at each step, and where slow water does: x is the place, y the
## half width, then the same for the water. Both ride up the outside of a bend, as far as their speed carries them.
static func _lanes(path: Array[PipeSweep.Frame]) -> Array[Vector4]:
	var raw: Array[Vector4] = []
	for i in path.size():
		var f := path[i]
		var a := path[maxi(0, i - 2)]
		var b := path[mini(path.size() - 1, i + 2)]
		var bend := (b.forward - a.forward) / maxf(0.1, b.run - a.run)
		var ball := _settle(f, bend, BALL_MPS)
		var water := _settle(f, bend, WATER_MPS)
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


static func _settle(f: PipeSweep.Frame, bend: Vector3, mps: float) -> Vector2:
	var pull := Vector3.DOWN * GRAVITY - bend * mps * mps
	var aside := pull.dot(f.right)
	var lean := atan2(absf(aside), maxf(0.1, -pull.dot(f.up)))
	var r := _foot(f)
	var high := _flat(f) + r * minf(lean, PipeSweep.BANK) + r * 0.45 * smoothstep(PipeSweep.BANK, PI * 0.5, lean)
	var on_wall := smoothstep(0.06, 0.45, lean) if r > 0.3 else 0.0
	return Vector2(signf(aside) * high * on_wall, lerpf(f.half * 0.42, maxf(2.4, r * 0.62), on_wall))


## One course of plates, and the thick edge that carries their lips.
func _course(skin: Iron, iron: Iron, path: Array[PipeSweep.Frame], lanes: Array[Vector4], c: int, first: int,
		last: int) -> void:
	var mid := path[(first + last) / 2]
	var cuts := _strakes(mid, c)
	for k in cuts.size() - 1:
		var wide: float = (cuts[k + 1] - cuts[k]) * _reach(mid)
		var tone := iron.tone(Iron.Rivets.EDGE, Iron.Paint.TEAL)
		var under := iron.tone(Iron.Rivets.EDGE, Iron.Paint.IRON, 0.6)
		var edge := k == 0 or k == cuts.size() - 2
		if edge and _foot(mid) > 1.2:
			tone.a = (Iron.Paint.CREAM if (c / 2) % 2 == 0 else Iron.Paint.TEAL) / 8.0
		var of := Vector2(path[last].run - path[first].run, wide)
		var cols := maxi(1, ceili(wide / 0.9)) if _foot(mid) > 0.3 else 1
		var top := []
		var low := []
		for i in range(first, last + 1):
			var f := path[i]
			for j in cols + 1:
				var s := lerpf(cuts[k], cuts[k + 1], float(j) / cols) * _reach(f)
				var spot := _spot(f, s)
				var uv := Vector2(f.run - path[first].run, wide * j / cols)
				top.append(skin.ridden(spot.at, spot.out, f.forward, spot.across, uv, of, tone, f.run, s, lanes[i]))
				low.append(iron.point(spot.at - spot.out * SKIN_M, -spot.out, f.forward, spot.across, uv, of, under))
		for i in last - first:
			for j in cols:
				var a := i * (cols + 1) + j
				var b := a + cols + 1
				skin.quad(top[a], top[b], top[b + 1], top[a + 1])
				iron.quad(low[a], low[b], low[b + 1], low[a + 1])
	for side: float in [-1.0, 1.0]:
		_rim(iron, path, first, last, side, c)


## Where the seams between plates lie across a course, as shares of the way from the middle to a lip. Flat ground is
## cut in even strakes, shifted by half on every other course; a wall is cut where its curve starts and ends.
static func _strakes(f: PipeSweep.Frame, c: int) -> PackedFloat32Array:
	var flat := _flat(f)
	var reach := _reach(f)
	var out := PackedFloat32Array()
	var count := maxi(1, roundi(flat * 2.0 / STRAKE_M))
	var gap := flat * 2.0 / count
	var shift := gap * 0.5 if c % 2 == 1 and count > 1 else 0.0
	out.append(-flat)
	for k in range(0 if shift > 0.0 else 1, count):
		out.append(-flat + shift + gap * k)
	out.append(flat)
	var curve := _foot(f) * PipeSweep.BANK
	if _foot(f) > 0.3:
		var parts := maxi(1, roundi(curve / STRAKE_M))
		for k in range(1, parts + 1):
			out.append(flat + curve * k / parts)
			out.insert(0, -flat - curve * k / parts)
		out.append(reach)
		out.insert(0, -reach)
	for k in out.size():
		out[k] /= reach
	return out


## A rolled angle along the lip: a flat top that a crew could stand on, and a deep face outside.
func _rim(iron: Iron, path: Array[PipeSweep.Frame], first: int, last: int, side: float, c: int) -> void:
	var tone := iron.tone(Iron.Rivets.ROWS, Iron.Paint.CREAM if (c / 2) % 2 == 0 else Iron.Paint.TEAL)
	var face := iron.tone(Iron.Rivets.EDGE, Iron.Paint.TEAL, 0.9)
	var length := path[last].run - path[first].run
	# Corners of the profile, metres out from the lip and up along it.
	var outline := [Vector2(0.0, 0.0), Vector2(0.0, 0.10), Vector2(0.42, 0.10), Vector2(0.42, -0.62), Vector2(0.36, -0.62),
		Vector2(0.36, -0.02), Vector2(0.05, -0.02)]
	var inside := iron.tone(Iron.Rivets.NONE, Iron.Paint.TEAL, 0.6)
	for k in outline.size() - 1:
		var wide: float = (outline[k + 1] - outline[k]).length()
		var turn: Vector2 = (outline[k + 1] - outline[k]).normalized()
		var of := Vector2(length, wide)
		var ring := []
		for i in range(first, last + 1):
			var f := path[i]
			var lip := _spot(f, _reach(f) * side)
			var up := lip.across * side
			var away := -lip.out
			for j in 2:
				var corner: Vector2 = outline[k + j]
				ring.append(iron.point(lip.at + away * corner.x + up * corner.y, up * turn.x - away * turn.y, f.forward,
					away * turn.x + up * turn.y, Vector2(f.run - path[first].run, wide * j), of,
					tone if k < 2 else face if k == 2 else inside))
		for i in last - first:
			iron.quad(ring[i * 2], ring[i * 2 + 2], ring[i * 2 + 3], ring[i * 2 + 1])


## A T-shaped rib under the plates, from lip to lip.
func _rib(iron: Iron, f: PipeSweep.Frame) -> void:
	var reach := _reach(f)
	var steps := maxi(2, ceili(reach * 2.0 / 1.3))
	var web := iron.tone(Iron.Rivets.EDGE, Iron.Paint.IRON, 0.62)
	var foot := iron.tone(Iron.Rivets.ROWS, Iron.Paint.IRON, 0.7)
	for k in steps:
		var a := _spot(f, lerpf(-reach, reach, float(k) / steps))
		var b := _spot(f, lerpf(-reach, reach, float(k + 1) / steps))
		var a_top := a.at - a.out * SKIN_M
		var b_top := b.at - b.out * SKIN_M
		var a_low := a.at - a.out * (SKIN_M + RIB_M)
		var b_low := b.at - b.out * (SKIN_M + RIB_M)
		for way: float in [-1.0, 1.0]:
			var off := f.forward * way
			iron.flat(a_top + off * 0.02, b_top - a_top, a_low - a_top, off, web)
			iron.flat(a_low + off * 0.13, b_low - a_low, off * -0.13, a.out, foot)
		iron.flat(a_low - f.forward * 0.13 - a.out * 0.025, b_low - a_low, f.forward * 0.26, -a.out, foot)


## One bay of the two trusses that carry the channel, with the frame that keeps them apart. Where the ground is too
## near for a truss the upper chords alone run on.
func _truss_bay(iron: Iron, a: PipeSweep.Frame, b: PipeSweep.Frame, ground: Callable) -> void:
	var deep := PipeSweep.room_for_truss(a, ground) and PipeSweep.room_for_truss(b, ground)
	var tops := []
	var lows := []
	for side: float in [-1.0, 1.0]:
		var top_a := PipeSweep.chord(a, side)
		var top_b := PipeSweep.chord(b, side)
		iron.bar(top_a, top_b, Vector3.UP, 0.34, 0.40)
		tops.append([top_a, top_b])
		if not deep:
			continue
		var low_a := top_a + Vector3.DOWN * PipeSweep.TRUSS_M
		var low_b := top_b + Vector3.DOWN * PipeSweep.TRUSS_M
		lows.append([low_a, low_b])
		var out := (top_b - top_a).cross(Vector3.UP).normalized()
		var mid_low := (low_a + low_b) * 0.5
		iron.bar(low_a, low_b, Vector3.UP, 0.34, 0.36)
		iron.bar(top_a, mid_low, out, 0.26, 0.24)
		iron.bar(mid_low, top_b, out, 0.26, 0.24)
		iron.bar(top_a, low_a, out, 0.22, 0.22)
		iron.bar(top_b, low_b, out, 0.22, 0.22)
		iron.gusset(top_a, top_b - top_a, out, 1.15, 0.72)
		iron.gusset(mid_low, low_b - low_a, out, 1.25, 0.70)
		iron.gusset(low_a, low_b - low_a, out, 0.80, 0.60)
	if deep:
		iron.bar(lows[0][0], lows[1][0], Vector3.UP, 0.24, 0.24)
		iron.strap(tops[0][0], lows[1][0], a.forward, 0.16)
		iron.strap(tops[1][0], lows[0][0], a.forward, 0.16)
		iron.strap(lows[0][0], lows[1][1], Vector3.UP, 0.14)
		iron.strap(lows[1][0], lows[0][1], Vector3.UP, 0.14)


## Two laced columns under a cross beam, braced against each other above the height a ball rolls through.
func _bent(iron: Iron, bent: PackedVector3Array) -> void:
	var side := Vector3(bent[2].x - bent[0].x, 0.0, bent[2].z - bent[0].z).normalized()
	var ahead := side.cross(Vector3.UP)
	for k in [0, 2]:
		iron.laced(bent[k], bent[k + 1], side, ahead, PipeSweep.LEG_M)
		iron.strap(bent[k] - ahead * 0.8 + Vector3.UP * 0.05, bent[k] + ahead * 0.8 + Vector3.UP * 0.05, Vector3.UP, 1.6)
	var beam := Vector3.UP * PipeSweep.BEAM_M * 0.5
	iron.bar(bent[1] + beam - side * 1.1, bent[3] + beam + side * 1.1, Vector3.UP, 0.5, PipeSweep.BEAM_M)
	var free := minf(bent[1].y - bent[0].y, bent[3].y - bent[2].y) - BRACE_FROM_M
	if free < 2.5:
		return
	var bays := maxi(1, roundi(free / (bent[2] - bent[0]).length()))
	for k in bays:
		var low := BRACE_FROM_M + free * k / bays
		var high := BRACE_FROM_M + free * (k + 1) / bays - 0.3
		var at := func(leg: int, up: float) -> Vector3: return bent[leg] + Vector3.UP * up
		iron.bar(at.call(0, low), at.call(2, high), ahead, 0.22, 0.26)
		iron.bar(at.call(2, low), at.call(0, high), ahead, 0.22, 0.26)
		iron.bar(at.call(0, low), at.call(2, low), Vector3.UP, 0.28, 0.32)


## A ramp of poured concrete: painted deck, an iron angle along each edge, and side walls of panels set back between
## piers, so that nothing stands out past the solid face.
func ramp(row: Dictionary) -> void:
	_dice.seed = hash(String(row["id"]))
	var path := PipeSweep.frames(row)
	var floor_y := float(row["skirt_to"])
	var deck := Iron.new(_dice)
	var walls := Iron.new(_dice)
	var iron := Iron.new(_dice)
	for first in range(0, path.size() - 1, POUR):
		var last := mini(first + POUR, path.size() - 1)
		_deck(deck, path, first, last)
		for side: float in [-1.0, 1.0]:
			for from in range(first, last, COURSE):
				_rim(iron, path, from, mini(from + COURSE, last), side, from / COURSE)
			_side_wall(walls, path[first], path[last], side, floor_y)
	deck.show(self, 0.0, Iron.concrete())
	walls.show(self, 0.0, Iron.concrete())
	iron.show(self, IRON_RANGE_M)


func _deck(deck: Iron, path: Array[PipeSweep.Frame], first: int, last: int) -> void:
	var slabs := maxi(1, roundi(path[first].half / 4.0))
	for k in slabs:
		var look := deck.pour(Iron.Scan.STAINED if k % 2 == 0 else Iron.Scan.CRACKED, 1.0, true)
		var of := Vector2(path[last].run - path[first].run, path[first].half * 2.0 / slabs)
		var ends := PackedInt32Array()
		for i in range(first, last + 1):
			var f := path[i]
			for j in 2:
				var s := lerpf(-f.half, f.half, float(k + j) / slabs)
				ends.append(deck.ridden(f.at + f.right * s, f.up, f.forward, f.right, Vector2(f.run - path[first].run, of.y * j), of, look,
					f.run, s, Vector4(0.0, f.half * 0.34, f.half, 0.0)))
		for i in last - first:
			deck.quad(ends[i * 2], ends[i * 2 + 2], ends[i * 2 + 3], ends[i * 2 + 1])


func _side_wall(walls: Iron, a: PipeSweep.Frame, b: PipeSweep.Frame, side: float, floor_y: float) -> void:
	var out := a.right * side
	var pier := 0.7
	var length := a.at.distance_to(b.at)
	for part: Vector3 in [Vector3(0.0, pier, 0.0), Vector3(pier, length, 0.3)]:
		var near := a.at.lerp(b.at, part[0] / length) + out * (a.half - part[2])
		var far := a.at.lerp(b.at, part[1] / length) + out * (a.half - part[2])
		if maxf(near.y, far.y) <= floor_y + 0.05:
			continue
		var low_near := Vector3(near.x, floor_y, near.z)
		var low_far := Vector3(far.x, floor_y, far.z)
		var along := (low_far - low_near).normalized()
		var of := Vector2(low_near.distance_to(low_far), maxf(near.y, far.y) - floor_y)
		var look := walls.pour(Iron.Scan.BOARDS if part[2] == 0.0 else Iron.Scan.LAYERS, 1.0 if part[2] == 0.0 else 0.85)
		var up := Vector3.UP
		walls.quad(walls.point(low_near, out, along, up, Vector2.ZERO, of, look), walls.point(low_far, out, along, up, Vector2(of.x, 0.0), of, look),
			walls.point(far, out, along, up, Vector2(of.x, far.y - floor_y), of, look), walls.point(near, out, along, up, Vector2(0.0, near.y - floor_y), of, look))
		if part[2] > 0.0:
			for corner: Array in [[low_near, near, along], [low_far, far, -along]]:
				if corner[1].y - floor_y > 0.1:
					walls.flat(corner[0], corner[1] - corner[0], out * part[2], corner[2], walls.pour(Iron.Scan.BOARDS, 0.8))


## A concrete splash wall: smooth towards the water, ribbed behind, on lattice towers.
func screen(row: Dictionary, ground: Callable) -> void:
	_dice.seed = hash(String(row["id"]))
	var middle := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var half := Vector3(row["size"][0], row["size"][1], row["size"][2]) * 0.5
	var slab := Iron.new(_dice)
	var iron := Iron.new(_dice)
	var bays := maxi(1, roundi(half.x * 2.0 / 7.5))
	var rows := maxi(1, roundi(half.y * 2.0 / 6.0))
	var step := Vector3(half.x * 2.0 / bays, half.y * 2.0 / rows, 0.0)
	var corner := middle - half
	for k in bays:
		for n in rows:
			var at := corner + Vector3(step.x * k, step.y * n, 0.0)
			slab.flat(at, Vector3(step.x, 0.0, 0.0), Vector3(0.0, step.y, 0.0), Vector3.FORWARD, slab.pour(Iron.Scan.LAYERS if (k + n) % 3 else Iron.Scan.STAINED))
			slab.flat(at + Vector3(0.0, 0.0, half.z * 2.0), Vector3(step.x, 0.0, 0.0), Vector3(0.0, step.y, 0.0), Vector3.BACK, slab.pour(Iron.Scan.BOARDS, 0.8))
	for y: float in [-half.y, half.y]:
		slab.flat(middle + Vector3(-half.x, y, -half.z), Vector3(half.x * 2.0, 0.0, 0.0), Vector3(0.0, 0.0, half.z * 2.0), Vector3(0.0, y, 0.0), slab.pour(Iron.Scan.BOARDS))
	for x: float in [-half.x, half.x]:
		slab.flat(middle + Vector3(x, -half.y, -half.z), Vector3(0.0, 0.0, half.z * 2.0), Vector3(0.0, half.y * 2.0, 0.0), Vector3(x, 0.0, 0.0), slab.pour(Iron.Scan.BOARDS))
	for k in bays + 1:
		var x := corner.x + step.x * k
		iron.bar(Vector3(x, middle.y - half.y, middle.z + half.z + 0.45), Vector3(x, middle.y + half.y, middle.z + half.z + 0.45), Vector3.BACK, 0.5, 0.9)
		if k % 3 != 0:
			continue
		var z := middle.z + half.z + 0.9
		var foot := Vector3(x, float(ground.call(x, z)), z)
		var sections := maxi(1, roundi((middle.y - half.y - foot.y) / 9.0))
		var head := Vector3(x, middle.y - half.y + 1.0, z)
		for n in sections:
			iron.laced(foot.lerp(head, float(n) / sections), foot.lerp(head, float(n + 1) / sections), Vector3.RIGHT, Vector3.BACK, 1.6)
	for y: float in [-0.7, 0.0, 0.7]:
		iron.bar(middle + Vector3(-half.x, half.y * y, half.z + 1.0), middle + Vector3(half.x, half.y * y, half.z + 1.0), Vector3.UP, 0.4, 0.5)
	slab.show(self, 0.0, Iron.concrete())
	iron.show(self, IRON_RANGE_M)


## A skylight on a sloping iron tray. The glass and its crossed orange bars hang from `view`, which goes when the ball
## breaks it. The tray stays.
func skylight(row: Dictionary, view: MeshInstance3D) -> void:
	_dice.seed = hash(String(row["id"]))
	var path := PipeSweep.frames(row)
	view.mesh = null
	var tray := Iron.new(_dice)
	var bars := Iron.new(_dice)
	var panes := Iron.new(_dice)
	var a := path[0]
	var b := path[path.size() - 1]
	var orange := Iron.Paint.ORANGE
	for side: float in [-1.0, 1.0]:
		for i in path.size() - 1:
			var p := path[i].at + path[i].right * side * a.half
			var q := path[i + 1].at + path[i + 1].right * side * a.half
			tray.flat(Vector3(p.x, a.at.y - 0.05, p.z), Vector3(q.x - p.x, 0.0, q.z - p.z), Vector3.UP * maxf(0.12, q.y - a.at.y), a.right * side,
				tray.tone(Iron.Rivets.ROWS, Iron.Paint.TEAL))
			bars.bar(p + path[i].up * 0.02, q + path[i].up * 0.02, path[i].up, 0.24, 0.1, orange, 1.0)
	tray.flat(b.at - b.right * b.half - Vector3.UP * (b.at.y - a.at.y), b.right * b.half * 2.0, Vector3.UP * (b.at.y - a.at.y), b.forward,
		tray.tone(Iron.Rivets.ROWS, Iron.Paint.TEAL))
	for share: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var f := path[roundi(share * (path.size() - 1))]
		bars.bar(f.at - f.right * f.half, f.at + f.right * f.half, f.up, 0.18, 0.08, orange, 1.0)
	for turn: float in [-1.0, 1.0]:
		for half in 2:
			var from := path[half * (path.size() - 1) / 2]
			var to := path[(half + 1) * (path.size() - 1) / 2]
			bars.bar(from.at - from.right * from.half * turn, to.at + to.right * to.half * turn, from.up, 0.3, 0.09, orange, 1.0)
	for i in path.size() - 1:
		for k in PANES:
			var f := path[i]
			var next := path[i + 1]
			var wide := f.right * f.half * 2.0 / PANES
			panes.flat(f.at - f.right * f.half + wide * k + f.up * 0.01, next.at - f.at, wide, f.up, panes.tone(Iron.Rivets.NONE, orange))
	tray.show(self)
	bars.show(view)
	panes.show(view, 0.0, Iron.glass())
	_skylights[String(row["id"])] = path


## Panes and bars fly on with the ball and fall. Nothing of it is solid.
func shatter(id: String, carried: Vector3) -> void:
	var path: Array[PipeSweep.Frame] = _skylights[id]
	for i in SHARDS:
		var f := path[_dice.randi_range(0, path.size() - 1)]
		var piece := Iron.new(_dice)
		var x := Vector3(_dice.randf_range(0.4, 1.3), 0.0, _dice.randf_range(-0.3, 0.3))
		var y := Vector3(_dice.randf_range(-0.2, 0.2), 0.0, _dice.randf_range(0.25, 0.9))
		var glass := i % 4 != 0
		if glass:
			piece.flat(-(x + y) * 0.5, x, y, Vector3.UP, piece.tone(Iron.Rivets.NONE, Iron.Paint.ORANGE))
			piece.flat(-(x + y) * 0.5, x, y, Vector3.DOWN, piece.tone(Iron.Rivets.NONE, Iron.Paint.ORANGE))
		else:
			piece.strap(-x * 1.4, x * 1.4, Vector3.UP, 0.2, Iron.Paint.ORANGE)
		var shard := Shard.new()
		add_child(shard)
		shard.position = f.at + f.right * _dice.randf_range(-f.half, f.half) + f.up * 0.2
		shard.speed = carried * _dice.randf_range(0.15, 0.6) + Vector3(_dice.randf_range(-5.0, 5.0), _dice.randf_range(2.0, 9.0), _dice.randf_range(-4.0, 4.0))
		shard.spin = Vector3(_dice.randf_range(-9.0, 9.0), _dice.randf_range(-4.0, 4.0), _dice.randf_range(-9.0, 9.0))
		piece.show(shard, 0.0, Iron.glass() if glass else Iron.steel())


## A main the size of a house: rings of bent plates that lap over each other like the joints of a telescope, a band
## at every second lap. A row with `cut` true ends in the ragged edge the cutters left.
func main(row: Dictionary, ground: Callable) -> void:
	_dice.seed = hash(String(row["id"]))
	var from := Vector3(row["from"][0], row["from"][1], row["from"][2])
	var to := Vector3(row["to"][0], row["to"][1], row["to"][2])
	var radius := float(row["radius"])
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.BACK).normalized()
	var up := side.cross(along)
	var rings := roundi(from.distance_to(to) / RING_M)
	var length := from.distance_to(to) / rings
	var shell := Iron.new(_dice)
	for k in rings:
		var start := from + along * length * k
		var cut := k == rings - 1 and bool(row.get("cut", false))
		_ring(shell, start, along * length, side, up, radius + (0.0 if k % 2 == 0 else 0.028), k, cut)
		if k % 2 == 0:
			_band(shell, start, along, side, up, radius + 0.03)
		if (k + 1) % CHUNK == 0 or k == rings - 1:
			shell.show(self)
			shell = Iron.new(_dice)


func _ring(shell: Iron, start: Vector3, along: Vector3, side: Vector3, up: Vector3, radius: float, k: int, cut: bool) -> void:
	var x := along.normalized()
	var plates := maxi(4, roundi(TAU * radius / 3.2))
	var parts := 5
	var wide := TAU * radius / plates
	var of := Vector2(along.length() + 0.12, wide)
	for faced: float in ([1.0, -1.0] if cut else [1.0]):
		for n in plates:
			var look := shell.tone(Iron.Rivets.EDGE, Iron.Paint.TEAL if faced > 0.0 else Iron.Paint.IRON, 0.95 if faced > 0.0 else 0.35)
			var turn := TAU * (n + 0.5 * (k % 2)) / plates
			var ends := PackedInt32Array()
			for j in parts + 1:
				var angle := turn + TAU * j / plates / parts
				var out := side * cos(angle) + up * sin(angle)
				var round_way := up * cos(angle) - side * sin(angle)
				var reach := of.x
				if cut:
					reach *= 0.55 + 0.45 * sin(angle * 3.0 + 1.0) * sin(angle * 7.0) + 0.2 * sin(angle * 23.0)
				for end in 2:
					var s := reach * end
					ends.append(shell.point(start + x * s + out * (radius - (0.03 if faced < 0.0 else 0.0)), out * faced, x, round_way,
						Vector2(s, wide * j / parts), of, look))
			for j in parts:
				shell.quad(ends[j * 2], ends[j * 2 + 1], ends[j * 2 + 3], ends[j * 2 + 2])


## A rolled T round a main, where the ground pushes back.
func _band(shell: Iron, at: Vector3, along: Vector3, side: Vector3, up: Vector3, radius: float) -> void:
	var steps := 40
	var web := shell.tone(Iron.Rivets.NONE, Iron.Paint.TEAL, 0.7)
	var rim := shell.tone(Iron.Rivets.ROWS, Iron.Paint.TEAL, 1.0)
	for k in steps:
		var a := side * cos(TAU * k / steps) + up * sin(TAU * k / steps)
		var b := side * cos(TAU * (k + 1) / steps) + up * sin(TAU * (k + 1) / steps)
		for way: float in [-1.0, 1.0]:
			shell.flat(at + a * radius + along * way * 0.02, (b - a) * radius, a * 0.24, along * way, web)
		shell.flat(at + a * (radius + 0.24) - along * 0.13, (b - a) * (radius + 0.24), along * 0.26, a + b, rim)


## A bridge crane on lattice girders. What moves hangs from the crane's own moving parts.
func crane(row: Dictionary, built: Node3D) -> void:
	_dice.seed = hash(String(row["id"]))
	var rail_y := float(row["rail_y"])
	var rails: Array = row["rails_x"]
	var near := float(row["travel_z"][0]) - 4.0
	var far := float(row["travel_z"][1]) + 4.0
	var frame := Iron.new(_dice)
	for rail: float in rails:
		var inward := Vector3(signf(float(rails[0]) + float(rails[1]) - rail * 2.0), 0.0, 0.0)
		_girder(frame, Vector3(rail, rail_y - 0.7, near), Vector3(rail, rail_y - 0.7, far))
		for end: float in [near, far]:
			var foot := Vector3(rail, 0.1, end)
			var sections := roundi(rail_y / 12.0)
			for k in sections:
				frame.laced(foot + Vector3.UP * (rail_y - 5.0) * k / sections, foot + Vector3.UP * (rail_y - 5.0) * (k + 1) / sections,
					Vector3.RIGHT, Vector3.BACK, 1.6)
			var ahead := Vector3(0.0, 0.0, signf(near + far - end * 2.0))
			frame.bar(foot + Vector3.UP * (rail_y - 14.0), foot + ahead * 8.0 + Vector3.UP * (rail_y - 4.6), Vector3.RIGHT, 0.5, 0.5)
	frame.show(built)
	_bridge(row, built.get_node("Bridge"))
	_hook_block(built.hook)


## Two chords and a zigzag between them on either side, with a rail on top.
func _girder(frame: Iron, a: Vector3, b: Vector3) -> void:
	var deep := Vector3.DOWN * 4.0
	var bays := roundi(a.distance_to(b) / 4.4)
	for k in bays:
		var p := a.lerp(b, float(k) / bays)
		var q := a.lerp(b, float(k + 1) / bays)
		var mid := (p + q) * 0.5
		frame.bar(p, q, Vector3.UP, 0.55, 0.5)
		frame.bar(p + deep, q + deep, Vector3.UP, 0.5, 0.44)
		frame.bar(p, mid + deep, Vector3.RIGHT, 0.3, 0.3)
		frame.bar(mid + deep, q, Vector3.RIGHT, 0.3, 0.3)
		frame.gusset(p, q - p, Vector3.RIGHT, 1.5, 0.95)
		frame.gusset(mid + deep, q - p, Vector3.RIGHT, 1.5, 0.9)
	frame.box((a + b) * 0.5 + Vector3.UP * 0.33, Vector3(0.05, 0.08, a.distance_to(b) * 0.5), Basis.IDENTITY, Iron.Paint.IRON, Iron.Rivets.NONE)


func _bridge(row: Dictionary, bridge: Node3D) -> void:
	var y := float(row["rail_y"])
	var rails: Array = row["rails_x"]
	var x := float(row["x"])
	var drop := y - float(row["hook_y"])
	var steel := Iron.new(_dice)
	var yellow := Iron.Paint.YELLOW
	for z: float in [-1.35, 1.35]:
		var bays := roundi(absf(float(rails[1]) - float(rails[0])) / 5.0)
		for k in bays:
			steel.bar(Vector3(lerpf(rails[0], rails[1], float(k) / bays), y + 0.45, z), Vector3(lerpf(rails[0], rails[1], float(k + 1) / bays), y + 0.45, z),
				Vector3.UP, 0.6, 1.7, yellow)
			var post := Vector3(lerpf(rails[0], rails[1], float(k) / bays), y + 1.3, z * 1.2)
			steel.strap(post, post + Vector3.UP * 1.1, Vector3.RIGHT, 0.07, yellow)
		for high: float in [1.85, 2.4]:
			steel.strap(Vector3(rails[0], y + high, z * 1.2), Vector3(rails[1], y + high, z * 1.2), Vector3.BACK, 0.06, yellow)
	for rail: float in rails:
		steel.box(Vector3(rail, y + 0.05, 0.0), Vector3(0.38, 0.42, 2.6), Basis.IDENTITY, yellow)
		for z: float in [-2.0, 2.0]:
			steel.round_bar(PackedVector3Array([Vector3(rail - 0.14, y - 0.12, z), Vector3(rail + 0.14, y - 0.12, z)]),
				PackedFloat32Array([0.36, 0.36]), 16, Iron.Paint.IRON)
	# The trolley, its drum, and four falls of cable down to the block.
	steel.box(Vector3(x, y + 1.5, 0.0), Vector3(1.6, 0.16, 1.75), Basis.IDENTITY, yellow)
	for z: float in [-1.1, 1.1]:
		steel.box(Vector3(x, y + 2.0, z), Vector3(1.0, 0.45, 0.08), Basis.IDENTITY, yellow)
	var drum := PackedVector3Array()
	var fat := PackedFloat32Array()
	for k in 31:
		drum.append(Vector3(x, y + 2.25, lerpf(-1.0, 1.0, k / 30.0)))
		fat.append(0.62 if k in [0, 1, 29, 30] else 0.44 + 0.03 * (k % 2))
	steel.round_bar(drum, fat, 18, Iron.Paint.IRON)
	steel.box(Vector3(x + 1.1, y + 2.0, 0.5), Vector3(0.35, 0.35, 0.55), Basis.IDENTITY, Iron.Paint.TEAL)
	for corner in [Vector2(-0.42, -0.3), Vector2(0.42, -0.3), Vector2(-0.42, 0.3), Vector2(0.42, 0.3)]:
		steel.round_bar(PackedVector3Array([Vector3(x + corner.x, y + 2.1, corner.y), Vector3(x + corner.x, y - drop + 1.2, corner.y)]),
			PackedFloat32Array([0.045, 0.045]), 6, Iron.Paint.IRON)
	steel.show(bridge)


## The block at the end of the falls: two cheeks, sheaves between them, and a forged hook a ball could sit in.
func _hook_block(hook: Node3D) -> void:
	var steel := Iron.new(_dice)
	for z: float in [-0.42, 0.42]:
		steel.box(Vector3(0.0, 0.95, z), Vector3(0.85, 0.62, 0.05), Basis.IDENTITY, Iron.Paint.YELLOW, Iron.Rivets.GRID)
	for x: float in [-0.4, 0.4]:
		steel.round_bar(PackedVector3Array([Vector3(x, 1.1, -0.36), Vector3(x, 1.1, -0.06), Vector3(x, 1.1, 0.0), Vector3(x, 1.1, 0.06), Vector3(x, 1.1, 0.36)]),
			PackedFloat32Array([0.42, 0.42, 0.34, 0.42, 0.42]), 18, Iron.Paint.IRON)
	var line := PackedVector3Array([Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.05, 0.0)])
	var fat := PackedFloat32Array([0.17, 0.17])
	for k in 19:
		var turn := deg_to_rad(80.0 - 250.0 * k / 18.0)
		line.append(Vector3(cos(turn) * 0.62, -0.75 + sin(turn) * 0.62, 0.0))
		fat.append(0.17 + 0.12 * sin(PI * clampf(k / 18.0, 0.0, 1.0)) - (0.12 * (k - 14) / 4.0 if k > 14 else 0.0))
	steel.round_bar(line, fat, 12, Iron.Paint.IRON)
	steel.show(hook)
