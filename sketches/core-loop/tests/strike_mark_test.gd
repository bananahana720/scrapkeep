extends SceneTree

# A mark on the ground is fitted to it and painted in the step an attack starts, so that work is written for speed.
# It must give the triangles a plain reading of the same rules gives, on every park's own ground, and a strike whose
# layers are weakened while it is painted must be the strike painted at full strength and then again weaker.

const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const GroundMark := preload("res://src/combat/ground_mark.gd")
const Creature := preload("res://src/combat/creature_counter.gd")
const Ground := preload("res://src/combat/ground.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Palette := preload("res://src/core/palette.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const SPOTS := 40
const LIFT := 0.035

var _t := T.new("strike_mark_test")
var _world := Node3D.new()
var _fit_us := [0, 0]
var _paint_us := [0, 0]
var _bent := 0
var _flat := 0
var _planes := 0
var _rough := 0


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
	var camera := Camera3D.new()
	_world.add_child(camera)
	camera.make_current()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1223
	var steps := Steps.new()
	_t.eq("a sheer step: every mark is fitted by the rules", _misfits(steps, Vector3.ZERO, rng), [])
	_strikes("a sheer step", steps, [Vector3.ZERO, Vector3(1.0, 0.0, 3.0)])
	var terrain := Terrain.new(Parks)
	terrain.build(_world)
	var ctx := Ctx.new()
	ctx.terrain = terrain
	var ground := Ground.new(ctx)
	for row in Parks.DEFS:
		terrain.use(row.stage)
		var from: Vector3 = terrain.landmark_point(row.stage)
		var to: Vector3 = terrain.beacon_point(row.stage)
		var spots: Array[Vector3] = []
		var misfits := []
		for i in SPOTS:
			var at := from.lerp(to, rng.randf()) + Vector3(rng.randf_range(-40.0, 40.0), 0.0, rng.randf_range(-40.0, 40.0))
			at.y = ground.height(at.x, at.z)
			spots.append(at)
			misfits.append_array(_misfits(ground, at, rng))
		_t.eq("%s: every mark is fitted by the rules" % row.map, misfits, [])
		_strikes(row.map, ground, spots)
	_t.check("marks were bent over uneven ground, and others left as they were", _bent > 0 and _flat > 0, "%d bent, %d flat" % [_bent, _flat])
	_t.check("strikes stood on one plane and on rough ground", _planes > 0 and _rough > 0, "%d on a plane, %d rough" % [_planes, _rough])
	print("strike_mark_test: fitting %.1f ms, was %.1f ms; a strike's mark %.1f ms, was %.1f ms" % [
		_fit_us[1] / 1000.0, _fit_us[0] / 1000.0, _paint_us[1] / 1000.0, _paint_us[0] / 1000.0])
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
		var start := Time.get_ticks_usec()
		var want := []
		for m in marks:
			want.append(m.tris if m.abs or m.has("height") or m.has("c0") or m.tris.is_empty() else plain.mesh(m.tris))
		var middle := Time.get_ticks_usec()
		var got := GroundMark.new().fit(marks, one, many, LIFT)
		_fit_us[1] += Time.get_ticks_usec() - middle
		_fit_us[0] += middle - start
		for i in marks.size():
			if want[i] == marks[i].tris:
				_flat += 1
			else:
				_bent += 1
			if got[i].tris != want[i]:
				out.append([at, marks[i].role, got[i].tris.size(), want[i].size()])
	return out


func _strikes(label: String, ground, spots: Array[Vector3]) -> void:
	var apart := []
	for at in spots:
		var start := Time.get_ticks_usec()
		var twice := Telegraph.ring(_world, ground, Threat.Type.INSTANT, at, 5.0, 2.0, Palette.HAZARD, true)
		var zone: Dictionary = twice.descriptor()
		var marks := Threat.marks(zone, false) + Threat.driven_marks(zone)
		for mark in marks:
			if Creature.STRIKE_INK.has(mark.layer):
				mark.tone.a *= Creature.STRIKE_INK[mark.layer]
		twice.painter().paint(marks, Creature.STRIKE_INK.keys())
		_paint_us[0] += Time.get_ticks_usec() - start
		var plane: bool = twice.painter().on_plane()
		_planes += int(plane)
		_rough += int(not plane)
		var want := _drawn(twice)
		var box: AABB = twice.screen_bound_box()
		twice.free()
		start = Time.get_ticks_usec()
		var once := Telegraph.ring(_world, ground, Threat.Type.INSTANT, at, 5.0, 2.0, Palette.HAZARD, true, Creature.STRIKE_INK)
		_paint_us[1] += Time.get_ticks_usec() - start
		var got := _drawn(once)
		if once.screen_bound_box() != box:
			apart.append([at, "box", once.screen_bound_box(), box])
		once.free()
		for layer in want:
			for key in want[layer]:
				if not got.has(layer) or not is_same(got[layer][key], want[layer][key]) and got[layer][key] != want[layer][key]:
					apart.append([at, layer, key])
		if got.size() != want.size():
			apart.append([at, got.keys(), want.keys()])
	_t.check("%s: a strike painted once is the strike painted twice" % label, apart.is_empty(), str(apart.slice(0, 6)))


func _drawn(ring) -> Dictionary:
	var out: Dictionary = ring.painter().drawn_layers()
	for layer in out:
		out[layer].erase("mesh_id")
	return out
