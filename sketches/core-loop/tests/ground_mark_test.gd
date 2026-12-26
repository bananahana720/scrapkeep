extends SceneTree

# A mark on the ground is fitted to it in the step an attack starts, so that work is written for speed.
# It must give the triangles a plain reading of the same rules gives, on every park's own ground.

const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const GroundMark := preload("res://src/combat/ground_mark.gd")
const Ground := preload("res://src/combat/ground.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Reach := preload("res://src/combat/reach.gd")
const Palette := preload("res://src/core/palette.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const SPOTS := 40
const LIFT := 0.035

var _t := T.new("ground_mark_test")
var _plant := T.plant_active("--plant-wrong-mark")
var _plant_one_ground := T.plant_active("--plant-one-ground")
var _plant_high_paint := T.plant_active("--plant-high-paint")
var _world := Node3D.new()
var _bent := 0
var _flat := 0


class Flow:
	var in_arena := false


class Ctx:
	var terrain
	var flow := Flow.new()
	var boss = null


# A floor with a sheer step and a ridge, read point by point like an arena's.
class Steps:
	func height(x: float, z: float) -> float:
		return (6.0 if x > 1.3 else 0.0) + absf(z) * 0.4


# A bank that climbs all the way from the middle.
class Bank:
	var grade: float

	func height(x: float, _z: float) -> float:
		return maxf(0.0, x) * grade


# The rules of GroundMark, one point and one triangle at a time.
class Plain:
	var tolerance: float
	var ground: Callable
	var known := {}

	func y(p: Vector3) -> float:
		if not known.has(p):
			known[p] = ground.call(p)
		return known[p]

	func bent(a: Vector3, b: Vector3) -> bool:
		return absf((y(a) + y(b)) * 0.5 - y((a + b) * 0.5)) > tolerance

	func mesh(v: PackedVector3Array) -> PackedVector3Array:
		var out := PackedVector3Array()
		var i := 0
		while i < v.size():
			var a := v[i]
			var b := v[i + 1]
			var c := v[i + 2]
			i += 3
			if i < v.size() and v[i] == a and v[i + 1] == c:
				var d := v[i + 2]
				i += 3
				var across := bent(a, b) or bent(d, c)
				var along := bent(a, d) or bent(b, c)
				if along and not across:
					rows(out, b, c, d, a)
				elif across:
					rows(out, a, b, c, d)
				else:
					triangle(out, a, b, c, 0)
					triangle(out, a, c, d, 0)
			else:
				triangle(out, a, b, c, 0)
		return out

	func rows(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var n := maxi(2, ceili(maxf(a.distance_to(b), d.distance_to(c)) / GroundMark.STEP))
		var prev := a
		var far := d
		for i in range(1, n + 1):
			var p := a.lerp(b, float(i) / n)
			var q := d.lerp(c, float(i) / n)
			triangle(out, prev, p, q, 0)
			triangle(out, prev, q, far, 0)
			prev = p
			far = q

	func triangle(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
		var ab := bent(a, b)
		var bc := bent(b, c)
		var ca := bent(c, a)
		if not (ab or bc or ca) and absf((y(a) + y(b) + y(c)) / 3.0 - y((a + b + c) / 3.0)) <= tolerance:
			out.append_array([a, b, c])
			return
		if depth >= 6:
			return
		var x := a.distance_squared_to(b) if ab else 0.0
		var side := b.distance_squared_to(c) if bc else 0.0
		var z := c.distance_squared_to(a) if ca else 0.0
		if side > x and side >= z:
			halves(out, b, c, a, depth)
		elif z > x:
			halves(out, c, a, b, depth)
		else:
			halves(out, a, b, c, depth)

	func halves(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
		var mid := (a + b) * 0.5
		triangle(out, a, mid, c, depth + 1)
		triangle(out, mid, b, c, depth + 1)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Threat.reset_for_tests()
	SimClock.ticks = true
	root.add_child(_world)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1223
	var steps := Steps.new()
	_t.eq("a sheer step: every mark is fitted by the rules", _misfits(steps, Vector3.ZERO, rng), [])
	_t.eq("two answers that differ: what is cut is read point by point", _mixed(steps, rng), [])
	_t.eq("a cliff: paint stops as high as the blow reaches", _high_paint(steps, {-1.0: 0.0, 1.0: 0.0, 1.5: 2.0, 3.0: 2.0}), [])
	var bank := Bank.new()
	bank.grade = 1.2
	_t.eq("a steep bank: paint stops as high as the blow reaches", _high_paint(bank, {-1.0: 0.0, 1.0: 1.2, 2.5: 2.0, 3.5: 2.0}), [])
	bank.grade = 0.7
	_t.eq("a bank to roll up: paint lies on it all the way", _high_paint(bank, {1.0: 0.7, 3.5: 2.45}), [])
	var terrain := Terrain.new(Parks)
	terrain.build(_world)
	var ctx := Ctx.new()
	ctx.terrain = terrain
	var ground := Ground.new(ctx)
	for row in Parks.DEFS:
		terrain.use(row.stage)
		var from: Vector3 = terrain.landmark_point(row.stage)
		var to: Vector3 = terrain.beacon_point(row.stage)
		var misfits := []
		for i in SPOTS:
			var at := from.lerp(to, rng.randf()) + Vector3(rng.randf_range(-40.0, 40.0), 0.0, rng.randf_range(-40.0, 40.0))
			at.y = ground.height(at.x, at.z)
			misfits.append_array(_misfits(ground, at, rng))
		_t.eq("%s: every mark is fitted by the rules" % row.map, misfits, [])
	_t.check("marks were bent over uneven ground, and others left as they were", _bent > 0 and _flat > 0, "%d bent, %d flat" % [_bent, _flat])
	_world.free()
	SimClock.ticks = false
	Threat.reset_for_tests()
	quit(_t.verdict())


func _shapes(at: Vector3, rng: RandomNumberGenerator) -> Array:
	var angle := rng.randf_range(0.0, TAU)
	var out := []
	for shape: Dictionary in [
		{"type": Threat.Type.INSTANT, "form": "radial", "r_in": 0.0, "r_out": rng.randf_range(2.0, 9.0), "a0": 0.0, "a1": TAU, "ground_strike": true},
		{"type": Threat.Type.INSTANT, "form": "radial", "r_in": 3.0, "r_out": rng.randf_range(6.0, 20.0), "a0": angle, "a1": angle + 1.2},
		{"type": Threat.Type.LANE, "form": "lane", "dir": Vector3(cos(angle), 0.0, sin(angle)), "back": 0.0,
			"length": rng.randf_range(8.0, 30.0), "half_width": 1.5},
	]:
		shape.merge({"tone": Palette.HAZARD, "centre": at, "reach": 2.0, "progress": 0.0, "live": false})
		out.append(shape)
	return out


func _misfits(ground, at: Vector3, rng: RandomNumberGenerator) -> Array:
	var out := []
	var one := func(point: Vector3) -> float: return Telegraph.ground_under(ground, point)
	var many: Callable = ground.heights if ground.has_method("heights") else Callable()
	for shape in _shapes(at, rng):
		var marks := Threat.marks(shape, false) + Threat.driven_marks(shape)
		var plain := Plain.new()
		plain.tolerance = maxf(0.04, 0.32 - LIFT)
		plain.ground = one
		var want := []
		for m in marks:
			want.append(m.tris if m.abs or m.has("height") or m.has("c0") or m.tris.is_empty() else plain.mesh(m.tris))
		var got := GroundMark.new().fit(marks, one, many, LIFT - (0.2 if _plant else 0.0))
		for i in marks.size():
			if want[i] == marks[i].tris:
				_flat += 1
			else:
				_bent += 1
			if got[i].tris != want[i]:
				out.append([at, marks[i].role, got[i].tris.size(), want[i].size()])
	return out


# A ground such as a cannon's, whose answer for many points is not the one point by point: after the first reading of the
# whole mark the many points are never asked again.
func _mixed(ground, rng: RandomNumberGenerator) -> Array:
	var out := []
	var one := func(point: Vector3) -> float: return ground.height(point.x, point.z)
	for shape in _shapes(Vector3.ZERO, rng):
		for m in Threat.marks(shape, false):
			if m.abs or m.has("height") or m.has("c0") or m.tris.is_empty():
				continue
			var plain := Plain.new()
			plain.tolerance = maxf(0.04, 0.32 - LIFT)
			plain.ground = one
			var asked := [0]
			var many := func(points: PackedVector2Array) -> PackedFloat64Array:
				asked[0] += 1
				var heights := PackedFloat64Array()
				for p in points:
					heights.append(ground.height(p.x, p.y) + 3.0 * sin(p.x * 9.0) * float(asked[0] > 1))
				return heights
			var got := GroundMark.new().fit([m], one, many, LIFT, _plant_one_ground)
			if got[0].tris != plain.mesh(m.tris):
				out.append([m.role, asked[0]])
	return out


# A disc in the middle, and how high its paint must stand at some places along x. A blow from the floor reaches 2 m up a
# wall. The numbers are written out, so that a wrong one in reach.gd shows, whether it reads one point or many.
func _high_paint(ground, want: Dictionary) -> Array:
	var out := []
	var one := func(point: Vector3) -> float: return ground.height(point.x, point.z)
	var many := func(points: PackedVector2Array) -> PackedFloat64Array:
		var heights := PackedFloat64Array()
		for p in points:
			heights.append(ground.height(p.x, p.y))
		return heights
	var disc := {"type": Threat.Type.INSTANT, "form": "radial", "r_in": 0.0, "r_out": 4.0, "a0": 0.0, "a1": TAU, "centre": Vector3.ZERO}
	var points := PackedVector2Array()
	for x: float in want:
		points.append(Vector2(x, 0.0))
	for read: Callable in [Callable(), many]:
		var reach := Reach.new()
		reach.lay(disc, one, read)
		var got := reach.held_many(points, many.call(points), one, read)
		for i in points.size():
			var x := points[i].x
			var paint := got[i] + (0.4 if _plant_high_paint and want[x] == 2.0 else 0.0)
			var alone := reach.held(Vector3(x, 0.0, 0.0), ground.height(x, 0.0), one)
			if absf(paint - want[x]) > 0.01 or absf(alone - want[x]) > 0.01:
				out.append([x, paint, alone, want[x], read.is_valid()])
	return out
