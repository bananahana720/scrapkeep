extends RefCounted

const Kit := preload("res://src/build/shape_kit.gd")

# What a dear piece looks like on its hook. Each one says what it does by its outline alone, so it can be told from the
# others across a yard, and none of them glows: the amber lamp is the goal's. About 4.4 m tall, middle at the origin.

const FUSE := "fuse"
const PAIR := "pair"
const CROWN := "crown"
const THINGS := [preload("res://src/build/relic_things.gd"), preload("res://src/build/relic_things_2.gd"), preload("res://src/build/relic_things_3.gd")]
const SHAPES := {"quick_fuse": FUSE, "spare_cell": PAIR, "crown_cell": CROWN}

const CORD := [Vector3(0.0, -0.95, 0.0), Vector3(-0.8, -0.5, 0.1), Vector3(-0.45, 0.2, 0.0), Vector3(0.25, 0.1, -0.1), Vector3(0.7, 0.6, 0.0)]
const CORD_R := 0.26
const CORD_STEPS := 24
# From this share of the cord on, it has burnt.
const BURNT := 0.7
const SPIKES := 13
const SPIKE_M := 1.1
const POINTS := 6


static func ids() -> Array:
	return THINGS.reduce(func(all: Array, things: GDScript) -> Array: return all + things.IDS, SHAPES.keys())


# Null for a relic that has no shape of its own yet.
static func build(relic_id: String, brass: Material, cream: Material, dark: Material) -> Node3D:
	if not relic_id in ids():
		return null
	var piece := Node3D.new()
	for things: GDScript in THINGS:
		things.add(piece, relic_id, brass, cream, dark)
	match SHAPES.get(relic_id):
		FUSE:
			_fuse(piece, brass, cream, dark)
		PAIR:
			_pair(piece, brass, cream, dark)
		CROWN:
			_crown(piece, brass, cream, dark)
	return Kit.weld(piece)


# Something burning down: a keg, a thick cord that curls out of it, and the burst at the cord's end.
static func _fuse(piece: Node3D, brass: Material, cream: Material, dark: Material) -> void:
	Kit.tin(piece, 1.2, 1.2, 1.2, Vector3(0.0, -1.6, 0.0), brass)
	for y: float in [-1.95, -1.25]:
		Kit.tin(piece, 1.28, 1.28, 0.28, Vector3(0.0, y, 0.0), cream)
	Kit.tin(piece, 0.42, 0.55, 0.35, Vector3(0.0, -0.9, 0.0), dark)
	var way := Curve3D.new()
	for i in CORD.size():
		var lean: Vector3 = (CORD[mini(i + 1, CORD.size() - 1)] - CORD[maxi(i - 1, 0)]) / 6.0
		way.add_point(CORD[i], -lean, lean)
	var burnt := int(CORD_STEPS * BURNT)
	var long_way := way.get_baked_length()
	Kit.cord(piece, func(share: float) -> Vector3: return way.sample_baked(long_way * BURNT * share), burnt, CORD_R, brass)
	Kit.cord(piece, func(share: float) -> Vector3: return way.sample_baked(long_way * lerpf(BURNT, 1.0, share)), CORD_STEPS - burnt, CORD_R, dark)
	var end: Vector3 = CORD[-1] + Vector3(0.1, 0.2, 0.0)
	Kit.ball(piece, 0.55, end, dark)
	for i in SPIKES:
		# Spread evenly over a ball, long and pale and short and dark in turn: one of the two stands out on any ground.
		var up := 1.0 - 2.0 * (i + 0.5) / SPIKES
		var turn := i * PI * (3.0 - sqrt(5.0))
		var out := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
		var far := i % 2 == 0
		var long := SPIKE_M if far else SPIKE_M * 0.75
		var spike := Kit.tin(piece, 0.02, 0.36, long, end + out * (0.4 + long * 0.5), cream if far else dark)
		spike.basis = Basis(Quaternion(Vector3.UP, out))


# A second cell beside the first, the same as the first, in one strap.
static func _pair(piece: Node3D, brass: Material, cream: Material, dark: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * 1.12
		Kit.tin(piece, 0.86, 0.86, 3.1, Vector3(x, -0.25, 0.0), brass)
		Kit.tin(piece, 0.94, 0.94, 0.4, Vector3(x, -1.75, 0.0), cream)
		Kit.tin(piece, 0.94, 0.94, 0.4, Vector3(x, 1.2, 0.0), cream)
		Kit.tin(piece, 0.36, 0.42, 0.6, Vector3(x, 1.65, 0.0), dark)
		Kit.tin(piece, 0.48, 0.48, 0.16, Vector3(x, 1.98, 0.0), brass)
	for z: float in [-0.95, 0.95]:
		Kit.box(piece, Vector3(2.6, 0.5, 0.14), Vector3(0.0, -0.3, z), dark)


# A crown of cells: they stand round a low drum and lean outward, each with a ball on its tip.
static func _crown(piece: Node3D, brass: Material, cream: Material, dark: Material) -> void:
	Kit.tin(piece, 1.5, 1.35, 0.9, Vector3(0.0, -1.6, 0.0), brass)
	Kit.tin(piece, 1.62, 1.62, 0.3, Vector3(0.0, -1.2, 0.0), cream)
	Kit.tin(piece, 1.45, 1.45, 0.2, Vector3(0.0, -2.1, 0.0), dark)
	for i in POINTS:
		var turn := TAU * i / POINTS
		var out := Vector3(sin(turn), 0.0, cos(turn))
		var long := 2.6 if i % 2 == 0 else 1.9
		var lean := (Vector3.UP + out * 0.32).normalized()
		var foot := out * 1.15 + Vector3.DOWN * 1.2
		var cell := Kit.tin(piece, 0.36, 0.36, long, foot + lean * long * 0.5, brass)
		cell.basis = Basis(Quaternion(Vector3.UP, lean))
		Kit.ball(piece, 0.46, foot + lean * (long + 0.2), cream)
