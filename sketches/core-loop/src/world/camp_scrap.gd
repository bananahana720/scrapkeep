extends RefCounted

# The salvage that lies about in Camp: heaps, pipes, reels, stacks and one buried piece of flume.
# Every piece starts from a seed, so it lies the same way each visit. A ball can roll up a heap.

const Kit := preload("res://src/world/camp_kit.gd")

# kind, x, z, turn in degrees, size, seed
const LIES := [
	["heap", -54.0, -37.0, 20.0, 1.25, 3], ["heap", -47.5, -41.5, 80.0, 0.8, 4], ["heap", 47.0, -35.5, 200.0, 1.05, 5],
	["heap", -63.0, 13.0, 300.0, 0.9, 6], ["heap", 15.5, -78.5, 10.0, 0.9, 8], ["heap", 25.0, 12.0, 130.0, 0.62, 9], ["heap", -21.0, 38.0, 60.0, 0.55, 10],
	["flume", 21.0, -7.0, 62.0, 1.0, 1], ["flume", 27.5, 1.0, 100.0, 0.85, 2],
	["pipes", -15.0, -66.0, 78.0, 1.0, 1], ["pipes", 33.5, -39.5, 14.0, 0.8, 2],
	["reel", -48.5, -20.5, 35.0, 1.0, 1], ["reel", 12.0, -64.0, 110.0, 0.8, 2], ["reel", -30.0, 5.5, 160.0, 0.62, 3],
	["rails", -9.5, 19.0, 74.0, 0.9, 1], ["rails", -37.0, -19.0, 134.0, 0.8, 2],
	["drums", -31.5, -31.0, 0.0, 1.0, 1], ["drums", 35.0, -22.5, 40.0, 0.9, 2], ["drums", -48.0, 5.0, 90.0, 0.9, 3], ["drums", -12.0, -69.0, 10.0, 1.0, 4],
	["wheel", 43.0, -21.0, 30.0, 1.0, 1], ["wheel", -51.0, 33.0, 200.0, 1.3, 2],
	["girder", 23.0, 38.0, 70.0, 1.0, 1], ["girder", -52.0, -9.0, 100.0, 1.2, 2],
	["derrick", 29.5, -13.0, 128.0, 1.0, 1], ["shells", 35.5, -4.5, 24.0, 1.0, 1], ["heap", 24.0, -20.5, 250.0, 0.85, 11], ["shells", -57.0, -27.0, 118.0, 0.9, 2],
]

# The crane in its own metres: how high its mast is, and where the boom ends that turns on it.
const MAST_TOP := 12.6
const BOOM_TIP := Vector3(0.0, 11.4, 10.6)


# One piece of work for each thing that lies about.
static func pieces(root: Node3D, ground) -> Array[Callable]:
	var holder := Node3D.new()
	holder.name = "Scrap"
	root.add_child(holder)
	var out: Array[Callable] = []
	for row: Array in LIES:
		out.append(_lay.bind(row, holder, ground))
	return out


static func _lay(row: Array, holder: Node3D, ground) -> void:
	var kit := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(row[0]) + int(row[5])
	var foot := func(x: float, z: float) -> float:
		var at := Vector2(x, z).rotated(-deg_to_rad(row[3])) * float(row[4]) + Vector2(row[1], row[2])
		return (ground.height(at.x, at.y) - ground.height(row[1], row[2])) / float(row[4])
	match row[0]:
		"heap": _heap(kit, rng, foot)
		"flume": _flume(kit, rng, foot)
		"pipes": _pipes(kit, rng, foot)
		"reel": _reel(kit, rng, foot)
		"rails": _rails(kit, rng, foot)
		"drums": _drums(kit, rng, foot)
		"wheel": _wheel(kit, rng, foot)
		"girder": _girder(kit, rng, foot)
		"derrick": _derrick(kit, foot)
		"shells": _shells(kit, foot)
	var at := Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), Vector3(row[1], ground.height(row[1], row[2]), row[2]))
	var lies := kit.finish(holder, "%s%d" % [String(row[0]).capitalize(), row[5]], at, true, row[4])
	if row[0] == "derrick":
		var boom := Kit.new()
		_boom(boom)
		var load_kit := Kit.new()
		_load(load_kit)
		load_kit.finish(boom.finish(lies, "Boom", Transform3D.IDENTITY, true, row[4]), "Load", Transform3D(Basis.IDENTITY, BOOM_TIP * float(row[4])), true, row[4])


# A cone of plates, bars and tubes that slid down on each other, the long ones sticking out.
static func _heap(kit: Kit, rng: RandomNumberGenerator, foot: Callable) -> void:
	const WIDE := 4.2
	const HIGH := 2.1
	for k in 84:
		var t := sqrt(rng.randf())
		var around := rng.randf() * TAU
		var out := Vector3(cos(around), 0.0, sin(around))
		var at := out * WIDE * t
		at.y = foot.call(at.x, at.z) + HIGH * pow(1.0 - t, 1.25) + rng.randf_range(-0.12, 0.10)
		# Lies along the slope of the heap, turned any way in it.
		var up := (Vector3.UP + out * 0.62 * (1.0 - 0.5 * t) + Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35))).normalized()
		var side := up.cross(Vector3(rng.randf_range(-1, 1), 0.1, rng.randf_range(-1, 1))).normalized()
		var lie := Transform3D(Basis(side, up, side.cross(up)), at)
		var way := lie.basis.z
		var pick := rng.randf()
		if pick < 0.30:
			_bent_plate(kit, rng, lie, Vector2(rng.randf_range(0.7, 1.8), rng.randf_range(0.6, 1.5)), "plate" if rng.randf() < 0.75 else "iron")
		elif pick < 0.52:
			var long := rng.randf_range(0.8, 2.3)
			kit.angle(at - way * long * 0.5, at + way * long * 0.5, rng.randf_range(0.10, 0.2), "iron", up)
		elif pick < 0.70:
			var long := rng.randf_range(0.4, 1.7)
			var r := rng.randf_range(0.06, 0.26)
			kit.tube(at - way * long * 0.5, at + way * long * 0.5, r, r * 0.84, "plate" if r > 0.14 else "iron")
		elif pick < 0.82:
			var long := rng.randf_range(0.7, 1.9)
			kit.bar(at - way * long * 0.5, at + way * long * 0.5, rng.randf_range(0.14, 0.24), 0.12, "timber", false, up)
		elif pick < 0.92:
			_wheel_at(kit, lie * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), rng.randf_range(0.28, 0.6), "iron")
		else:
			kit.box(Vector3(rng.randf_range(0.3, 0.7), rng.randf_range(0.2, 0.5), rng.randf_range(0.3, 0.8)), lie, "iron")
	for k in 4:
		var a := rng.randf() * TAU
		var from := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.4, 1.6) + Vector3.UP * 0.7
		var to := from + Vector3(cos(a + 0.5) * rng.randf_range(0.6, 1.8), rng.randf_range(1.3, 2.2), sin(a + 0.5) * rng.randf_range(0.6, 1.8))
		if k % 2 == 0:
			kit.angle(from, to, 0.17, "iron")
		else:
			kit.tube(from, to, 0.11, 0.09, "iron")
	kit.mound(WIDE * 0.92, WIDE * 0.25, HIGH * 0.72, foot)


static func _bent_plate(kit: Kit, rng: RandomNumberGenerator, lie: Transform3D, size: Vector2, of: String) -> void:
	var bend := rng.randf_range(-0.5, 0.5)
	var curl := rng.randf_range(-0.4, 0.4)
	var rows := []
	for j in 5:
		var line := []
		for i in 5:
			var u := i / 4.0 - 0.5
			var v := j / 4.0 - 0.5
			line.append(lie * Vector3(u * size.x, bend * u * u * size.x + curl * maxf(0.0, u + v) * 0.5, v * size.y))
		rows.append(line)
	kit.plate(rows, 0.035, of)


# A length of the old flume, half sunk in the ground: staves in a half round, iron ribs over them.
static func _flume(kit: Kit, rng: RandomNumberGenerator, foot: Callable) -> void:
	const R := 1.7
	const LONG := 7.6
	var tip := Basis(Vector3.BACK, 0.22) * Basis(Vector3.RIGHT, -0.05)
	for k in 15:
		var a := deg_to_rad(lerpf(172.0, 368.0, k / 14.0))
		var out := Vector3(cos(a), sin(a), 0.0)
		var from := -LONG * 0.5 + rng.randf_range(-0.5, 0.35)
		var to := LONG * 0.5 + rng.randf_range(-0.9, 0.3)
		if k in [2, 3]:
			to -= 2.6
		var mid := out * R + Vector3(0.0, 0.0, (from + to) * 0.5)
		kit.box(Vector3(0.35, 0.09, to - from), Transform3D(tip * Basis(out.cross(Vector3.BACK).normalized(), out, Vector3.BACK).orthonormalized(), tip * mid + Vector3.UP * 0.95), "plank", k % 3 == 0)
	for z: float in [-3.0, -1.0, 1.0, 3.0]:
		for k in 12:
			var a := deg_to_rad(lerpf(168.0, 372.0, k / 12.0))
			var b := deg_to_rad(lerpf(168.0, 372.0, (k + 1) / 12.0))
			kit.bar(tip * Vector3(cos(a) * (R + 0.09), sin(a) * (R + 0.09), z) + Vector3.UP * 0.95, tip * Vector3(cos(b) * (R + 0.09), sin(b) * (R + 0.09), z) + Vector3.UP * 0.95, 0.12, 0.07, "iron")
	for k in 3:
		var x := 2.6 + k * 0.5
		var z := rng.randf_range(-2.5, 1.5)
		kit.box(Vector3(0.34, 0.09, rng.randf_range(2.0, 3.6)), Transform3D(Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)), Vector3(x, foot.call(x, z) + 0.05 + 0.03 * k, z)), "plank")


static func _pipes(kit: Kit, rng: RandomNumberGenerator, foot: Callable) -> void:
	var lays := [Vector2(-1.05, 0.5), Vector2(0.02, 0.5), Vector2(1.08, 0.5), Vector2(-0.5, 1.42), Vector2(0.56, 1.42)]
	for k in lays.size():
		var long := rng.randf_range(3.4, 5.2)
		var slip := rng.randf_range(-0.6, 0.6)
		var y: float = lays[k].y + foot.call(lays[k].x, 0.0) - 0.02
		kit.tube(Vector3(lays[k].x, y, slip - long * 0.5), Vector3(lays[k].x + rng.randf_range(-0.05, 0.05), y, slip + long * 0.5), 0.52, 0.47, "plate", 20, true)
		kit.tube(Vector3(lays[k].x, y, slip + long * 0.5 - 0.09), Vector3(lays[k].x, y, slip + long * 0.5), 0.62, 0.47, "iron", 20)
	for x: float in [-1.75, 1.78]:
		kit.box(Vector3(0.24, 0.4, 0.5), Transform3D(Basis(Vector3.BACK, 0.2), Vector3(x, foot.call(x, 0.6) + 0.12, 0.6)), "timber")
	var x := -2.9
	kit.tube(Vector3(x, foot.call(x, -1.0) + 0.46, -1.7), Vector3(x - 0.5, foot.call(x, 0.8) + 0.44, 0.9), 0.52, 0.47, "plate", 20, true)


static func _reel(kit: Kit, rng: RandomNumberGenerator, foot: Callable) -> void:
	const R := 1.35
	var y: float = foot.call(0.0, 0.0) + R - 0.06
	for x: float in [-0.62, 0.62]:
		kit.rod(Vector3(x - 0.06, y, 0.0), Vector3(x + 0.06, y, 0.0), R, "timber", 26, -1.0, true)
		kit.tube(Vector3(x - 0.075, y, 0.0), Vector3(x + 0.075, y, 0.0), R + 0.03, R - 0.05, "iron", 26)
		kit.rod(Vector3(x - 0.11, y, 0.0), Vector3(x + 0.11, y, 0.0), 0.26, "iron", 14)
		for k in 6:
			var a := k * TAU / 6.0
			kit.rod(Vector3(x - 0.1, y + sin(a) * 0.62, cos(a) * 0.62), Vector3(x + 0.1, y + sin(a) * 0.62, cos(a) * 0.62), 0.045, "iron", 6)
	for k in 12:
		var from := -0.55 + k * 0.092
		kit.rod(Vector3(from, y, 0.0), Vector3(from + 0.085, y, 0.0), 0.93 + 0.035 * sin(k * 2.3), "worn", 22, -1.0, false, false)
	var last := Vector3(0.2, foot.call(0.2, 0.9) + 0.06, 0.95)
	for k in 9:
		var at := Vector3(0.2 + 0.35 * sin(k * 0.9), 0.0, 1.0 + k * 0.32)
		at.y = foot.call(at.x, at.z) + 0.04
		kit.rod(last, at, 0.045, "worn", 6)
		last = at


static func _rails(kit: Kit, rng: RandomNumberGenerator, foot: Callable) -> void:
	for z: float in [-1.7, 1.7]:
		kit.box(Vector3(2.4, 0.26, 0.3), Transform3D(Basis(Vector3.UP, rng.randf_range(-0.1, 0.1)), Vector3(0.0, foot.call(0.0, z) + 0.1, z)), "timber")
	for k in 7:
		var row := 0 if k < 4 else 1
		var x := -0.75 + (k if row == 0 else k - 4) * 0.48 + row * 0.22
		var y: float = 0.23 + row * 0.24 + foot.call(0.0, 0.0)
		var slip := rng.randf_range(-0.35, 0.35)
		var lie := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.03, 0.03)), Vector3(x, y, slip))
		kit.box(Vector3(0.26, 0.045, 6.2), lie, "iron")
		kit.box(Vector3(0.05, 0.16, 6.2), lie * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 0.0)), "iron")
		kit.box(Vector3(0.13, 0.07, 6.2), lie * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0)), "worn")
	kit.solid_box(Vector3(2.2, 0.7, 6.2), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0)))


static func _drums(kit: Kit, rng: RandomNumberGenerator, foot: Callable) -> void:
	for k in 4:
		var at := Vector3([0.0, 1.0, 0.45, -1.35][k], 0.0, [0.0, 0.25, -0.9, 0.9][k])
		at.y = foot.call(at.x, at.z)
		var lying := k == 3
		var axis := Vector3.UP if not lying else Vector3(cos(0.6), 0.02, sin(0.6))
		var base := at + (Vector3.UP * 0.42 if lying else Vector3.DOWN * 0.04)
		kit.rod(base, base + axis * 1.3, 0.43, "plate", 22, -1.0, true)
		for t: float in [0.02, 0.43, 0.86, 1.28]:
			kit.tube(base + axis * (t - 0.02), base + axis * (t + 0.02), 0.455, 0.4, "iron", 22)


static func _wheel(kit: Kit, rng: RandomNumberGenerator, foot: Callable) -> void:
	# A sheave from a headframe, leaning on what is left of its bearing.
	var lean := Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(0.0, foot.call(0.0, 0.0) + 1.55, 0.0))
	_wheel_at(kit, lean, 1.75, "iron")
	kit.box(Vector3(1.0, 1.1, 0.9), Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.1, foot.call(0.0, -1.2) + 0.42, -1.15)), "concrete", true)
	kit.solid_rod(lean * Vector3(0.0, 0.0, -0.15), lean * Vector3(0.0, 0.0, 0.15), 1.75)


# A spoked wheel in the plane of its own x and y.
static func _wheel_at(kit: Kit, at: Transform3D, radius: float, of: String) -> void:
	var deep := maxf(0.05, radius * 0.13)
	kit.tube(at * Vector3(0, 0, -deep * 0.5), at * Vector3(0, 0, deep * 0.5), radius, radius * 0.86, of, 26 if radius > 1.0 else 16)
	kit.rod(at * Vector3(0, 0, -deep), at * Vector3(0, 0, deep), radius * 0.17, of, 12)
	for k in 6:
		var a := k * TAU / 6.0 + 0.2
		var way := Vector3(cos(a), sin(a), 0.0)
		kit.bar(at * (way * radius * 0.1), at * (way * radius * 0.9), radius * 0.1, radius * 0.06, of, false, at.basis.z.normalized())


# One riveted lattice girder that fell across the yard long ago.
static func _girder(kit: Kit, _rng: RandomNumberGenerator, foot: Callable) -> void:
	const LONG := 6.4
	var y0: float = foot.call(0.0, -LONG * 0.5) + 0.05
	var y1: float = foot.call(0.0, LONG * 0.5) + 0.02
	for x: float in [-0.32, 0.32]:
		for high: float in [0.06, 0.62]:
			kit.angle(Vector3(x, y0 + high, -LONG * 0.5), Vector3(x, y1 + high, LONG * 0.5), 0.15, "iron")
		for k in 8:
			var a := -LONG * 0.5 + k * LONG / 8.0
			var b := a + LONG / 8.0
			var ya := lerpf(y0, y1, a / LONG + 0.5)
			var yb := lerpf(y0, y1, b / LONG + 0.5)
			kit.bar(Vector3(x, ya + (0.08 if k % 2 == 0 else 0.6), a), Vector3(x, yb + (0.6 if k % 2 == 0 else 0.08), b), 0.03, 0.09, "plate")
	for k in 5:
		var z := -LONG * 0.5 + 0.3 + k * (LONG - 0.6) / 4.0
		kit.box(Vector3(0.7, 0.5, 0.03), Transform3D(Basis.IDENTITY, Vector3(0.0, lerpf(y0, y1, z / LONG + 0.5) + 0.34, z)), "plate")
	kit.solid_box(Vector3(0.8, 0.72, LONG), Transform3D(Basis.IDENTITY, Vector3(0.0, (y0 + y1) * 0.5 + 0.34, 0.0)))


# Four corner angles laced on every side, thinner towards `to`.
static func _lattice(kit: Kit, from: Vector3, to: Vector3, wide: float, tip: float, bays: int, side: Vector3) -> void:
	var way := (to - from).normalized()
	var x := side.normalized()
	var y := way.cross(x).normalized()
	var corner := func(bay: int, k: int) -> Vector3:
		var t := float(bay) / bays
		var half := lerpf(wide, tip, t) * 0.5
		return from.lerp(to, t) + x * half * (1.0 if k in [0, 3] else -1.0) + y * half * (1.0 if k < 2 else -1.0)
	for k in 4:
		kit.angle(corner.call(0, k), corner.call(bays, k), 0.13, "iron", x)
	for bay in bays:
		for k in 4:
			var turn := (k + 1) % 4
			kit.angle(corner.call(bay, k if bay % 2 == 0 else turn), corner.call(bay + 1, turn if bay % 2 == 0 else k), 0.07, "iron", x)
			kit.angle(corner.call(bay + 1, k), corner.call(bay + 1, turn), 0.06, "iron", way)


# The yard's own crane: a mast on two stiff legs. Its boom turns on the mast, and the load hangs from the boom's tip.
static func _derrick(kit: Kit, foot: Callable) -> void:
	const TOP := MAST_TOP
	var mast := Vector3(0.0, 1.0, 0.0)
	kit.box(Vector3(2.9, 1.5, 2.9), Transform3D(Basis(Vector3.UP, 0.05), Vector3(0.0, 0.25, 0.0)), "concrete", true)
	kit.rod(Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.24, 0.0), 0.95, "iron", 20)
	_lattice(kit, mast, Vector3(0.0, TOP, 0.0), 1.0, 0.62, 10, Vector3.RIGHT)
	kit.rod(Vector3(0.0, TOP - 0.1, 0.0), Vector3(0.0, TOP + 0.55, 0.0), 0.34, "iron", 14)
	for side: float in [-1.0, 1.0]:
		var stand := Vector3(side * 5.4, 0.0, -6.2)
		stand.y = foot.call(stand.x, stand.z)
		kit.box(Vector3(1.5, 1.2, 1.5), Transform3D(Basis(Vector3.UP, side * 0.7), stand + Vector3.UP * 0.2), "concrete", true)
		_lattice(kit, stand + Vector3.UP * 0.6, Vector3(0.0, TOP - 0.2, 0.0), 0.5, 0.36, 9, Vector3(side, 0.0, 0.85))
	# The hoist at the foot: a drum of rope between two cheeks, its engine beside it.
	for x: float in [-0.75, 0.75]:
		kit.rod(Vector3(x - 0.06, 1.75, -1.0), Vector3(x + 0.06, 1.75, -1.0), 0.62, "iron", 18)
	kit.rod(Vector3(-0.7, 1.75, -1.0), Vector3(0.7, 1.75, -1.0), 0.36, "worn", 18)
	kit.box(Vector3(0.9, 0.9, 1.1), Transform3D(Basis.IDENTITY, Vector3(1.4, 1.35, -0.6)), "plate")


# Out over the heap, held by its stays.
static func _boom(kit: Kit) -> void:
	const TOP := MAST_TOP
	const TIP := BOOM_TIP
	var heel := Vector3(0.0, 1.7, 0.75)
	_lattice(kit, heel, heel.lerp(TIP, 0.86), 0.6, 0.86, 10, Vector3.RIGHT)
	_lattice(kit, heel.lerp(TIP, 0.86), TIP, 0.86, 0.3, 2, Vector3.RIGHT)
	for x: float in [-0.16, 0.0, 0.16]:
		kit.rod(Vector3(x, TOP + 0.35, 0.0), TIP + Vector3(x, 0.1, 0.0), 0.022, "iron", 5)
	for z: float in [-0.12, 0.12]:
		kit.rod(TIP + Vector3(z - 0.05, 0.0, 0.0), TIP + Vector3(z + 0.05, 0.0, 0.0), 0.36, "iron", 16)
	kit.rod(TIP, heel + Vector3(0.0, 0.3, 0.0), 0.02, "iron", 5)


# Counted from the boom's tip, a little askew on the hook: the runner of a turbine.
static func _load(kit: Kit) -> void:
	var hook := Vector3(0.0, 6.6 - BOOM_TIP.y, 0.0)
	for x: float in [-0.1, 0.1]:
		kit.rod(Vector3(x, 0.0, 0.0), hook + Vector3(x, 0.5, 0.0), 0.02, "iron", 5)
	kit.box(Vector3(0.36, 0.7, 0.24), Transform3D(Basis.IDENTITY, hook + Vector3.UP * 0.3), "iron")
	var hung := Transform3D(Basis(Vector3(1.0, 0.0, 0.4).normalized(), 0.16), hook - Vector3.UP * 2.0)
	for k in 3:
		var a := k * TAU / 3.0
		kit.rod(hook, hung * Vector3(cos(a) * 1.25, 0.35, sin(a) * 1.25), 0.025, "iron", 5)
	kit.rod(hung * Vector3(0.0, -0.75, 0.0), hung * Vector3(0.0, 0.7, 0.0), 0.42, "worn", 16, 0.26)
	for high: float in [0.32, -0.5]:
		kit.rod(hung * Vector3(0.0, high - 0.07, 0.0), hung * Vector3(0.0, high + 0.07, 0.0), 1.42 if high > 0.0 else 1.12, "plate", 26)
	for k in 13:
		var a := k * TAU / 13.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var along := Vector3(-sin(a), 0.0, cos(a))
		var rows := []
		for j in 4:
			var t := j / 3.0
			var line := []
			for i in 3:
				line.append(hung * (out * lerpf(0.4, lerpf(1.36, 1.06, t), i / 2.0) + along * (0.5 * t * t + 0.16 * i * (1.0 - t)) + Vector3.UP * lerpf(0.28, -0.46, t)))
			rows.append(line)
		kit.plate(rows, 0.04, "iron")


# Three old boiler shells: two side by side in the dirt, one rolled up on them.
static func _shells(kit: Kit, foot: Callable) -> void:
	const R := 1.45
	for row: Array in [[-1.55, R * 0.86, 0.0, 6.2, 0.04], [1.5, R * 0.84, 0.7, 5.4, -0.05], [-0.02, R * 2.62, 0.4, 4.9, 0.09]]:
		var ground: float = foot.call(row[0], row[2])
		var middle := Vector3(row[0], row[1] + ground, row[2])
		var way := Vector3(sin(row[4]), 0.0, cos(row[4])) * float(row[3]) * 0.5
		kit.tube(middle - way, middle + way, R, R - 0.07, "plate", 26, true)
		for t: float in [0.0, 0.34, 0.68, 1.0]:
			var on := (middle - way).lerp(middle + way, t)
			kit.tube(on - way.normalized() * 0.09, on + way.normalized() * 0.09, R + 0.05, R - 0.1, "iron", 26)
		# One end still has its tube sheet.
		var end := middle - way * 0.96
		kit.rod(end, end - way.normalized() * 0.05, R - 0.08, "iron", 26)
		for ring: Array in [[0.4, 6], [0.8, 12], [1.12, 17]]:
			for k in int(ring[1]):
				var a: float = k * TAU / float(ring[1])
				var at := end - way.normalized() * 0.08 + Vector3(cos(a) * ring[0], sin(a) * ring[0], 0.0)
				kit.rod(at, at - way.normalized() * 0.04, 0.1, "worn", 8)
