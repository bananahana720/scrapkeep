extends RefCounted
## The water wheel of a big turbine, lifted out and stood on posts: a crown with a bore and bolt holes, a band round
## the outside, and twisted blades between them. Everything is measured in radii of the band, so one row field sets
## the size.

const Iron := preload("res://src/presentation/riveted_iron.gd")

const BLADES := 13
const AROUND := 78
## Profiles as (distance from the axle, height over the band's foot).
const BAND := [Vector2(0.885, 0.0), Vector2(0.93, 0.0), Vector2(0.965, 0.18), Vector2(0.985, 0.40), Vector2(0.99, 0.47),
	Vector2(1.04, 0.47), Vector2(1.04, 0.55), Vector2(0.965, 0.55), Vector2(0.94, 0.40), Vector2(0.905, 0.18), Vector2(0.885, 0.0)]
const CROWN := [Vector2(0.25, 0.42), Vector2(0.31, 0.42), Vector2(0.40, 0.66), Vector2(0.62, 0.89), Vector2(0.97, 0.98),
	Vector2(1.01, 0.98), Vector2(1.01, 1.06), Vector2(0.94, 1.08), Vector2(0.62, 1.13), Vector2(0.55, 1.19), Vector2(0.27, 1.19),
	Vector2(0.25, 1.16), Vector2(0.25, 0.42)]
## Where a blade is cast to the crown and to the band, from the edge the water met to the one it left by.
const BLADE_CROWN := [Vector2(0.965, 0.985), Vector2(0.62, 0.90), Vector2(0.41, 0.67), Vector2(0.31, 0.45)]
const BLADE_BAND := [Vector2(0.97, 0.54), Vector2(0.945, 0.40), Vector2(0.91, 0.18), Vector2(0.885, 0.03)]
const WRAP := Vector2(1.05, 0.72)
const BLADE_ALONG := 9
const BLADE_ACROSS := 6
const BLADE_THICK := 0.016
const BOLTS := 16
const BOLT_RING := 0.41
const BOLT_R := 0.036
const POSTS := 6
const POST_R := 0.042
const PAD := 1.12
const PAD_M := 0.5
const LOW_M := 1.1
const LANE_M := 4000.0
## How far the water's shine is worn through the dirt, on the outside and between the blades.
const SHINE := 0.40
const DULL := 0.32
const BLADE_SHINE := Vector2(0.46, 0.20)


## `tilt` leans the crown over to the way the row looks. The iron goes under `wheel`, its pad under `part`.
static func stand(part: Node3D, wheel: Node3D, row: Dictionary, tilt: float, dice: RandomNumberGenerator) -> void:
	dice.seed = hash(String(row["id"]))
	var radius := float(row["radius"])
	var foot := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var ahead := Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0)))) * Vector3.BACK
	var axle := (Vector3.UP * cos(tilt) + ahead * sin(tilt)).normalized()
	var side := axle.cross(Vector3.UP).normalized()
	var turn := Basis(side, axle, side.cross(axle))
	var middle := foot + Vector3.UP * (PAD_M + LOW_M + sin(tilt) * radius * 0.93)
	var bare := Iron.new(dice)
	_spin(bare, BAND, middle, turn, radius, SHINE, 0.95)
	_spin(bare, CROWN, middle, turn, radius, DULL, 0.8)
	for n in BLADES:
		_blade(bare, middle, turn, radius, TAU * n / BLADES)
	bare.show(wheel)
	var iron := Iron.new(dice)
	for k in BOLTS:
		var out := turn * Vector3(cos(TAU * k / BOLTS), 0.0, sin(TAU * k / BOLTS))
		var at := middle + (out * BOLT_RING + axle * 1.19) * radius
		_disc(iron, at, axle, BOLT_R * radius * 1.35, 0.02, 0.6)
		_disc(iron, at, axle, BOLT_R * radius, 0.03, 0.0)
	var last_low := Vector3.ZERO
	for k in POSTS:
		var out := turn * Vector3(cos(TAU * (k + 0.5) / POSTS), 0.0, sin(TAU * (k + 0.5) / POSTS))
		var head := middle + out * radius * 0.93
		var low := Vector3(head.x, foot.y + PAD_M, head.z)
		iron.round_bar(PackedVector3Array([low, head + Vector3.UP * 0.05]), PackedFloat32Array([POST_R * radius, POST_R * radius]), 16, Iron.Paint.IRON)
		iron.box(low + Vector3.UP * 0.06, Vector3(POST_R * 2.0 * radius, 0.06, POST_R * 2.0 * radius), Basis(), Iron.Paint.IRON, Iron.Rivets.GRID)
		if k > 0:
			iron.strap(last_low + Vector3.UP * 0.5, low + Vector3.UP * (head.y - low.y) * 0.75, out, 0.16)
		last_low = low
		iron.box(head, Vector3(POST_R * 1.9 * radius, 0.07, POST_R * 2.4 * radius), turn * Basis(Vector3.UP, -TAU * (k + 0.5) / POSTS + PI * 0.5),
			Iron.Paint.IRON, Iron.Rivets.GRID)
	iron.show(wheel)
	var stone := Iron.new(dice)
	var half := radius * PAD
	var deep := Vector3.DOWN * 1.5
	for way: float in [-1.0, 1.0]:
		for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			var along := axis.cross(Vector3.UP)
			stone.flat(foot + axis * half * way - along * half + deep, along * half * 2.0, Vector3.UP * PAD_M - deep, axis * way, stone.pour(Iron.Scan.BOARDS))
	for x in 2:
		for z in 2:
			stone.flat(foot + Vector3(half * (x - 1), PAD_M, half * (z - 1)), Vector3.RIGHT * half, Vector3.BACK * half, Vector3.UP, stone.pour(Iron.Scan.STAINED))
	stone.show(part, 0.0, Iron.concrete())


static func _place(middle: Vector3, turn: Basis, radius: float, at: Vector2, angle: float) -> Vector3:
	return middle + turn * Vector3(cos(angle) * at.x, at.y, sin(angle) * at.x) * radius


## Turns a closed profile round the axle. A corner sharper than a bend keeps its edge.
static func _spin(iron: Iron, profile: Array, middle: Vector3, turn: Basis, radius: float, shine: float, open: float) -> void:
	var look := iron.tone(Iron.Rivets.NONE, Iron.Paint.IRON, open)
	var outs: Array[Vector2] = []
	for i in profile.size() - 1:
		var on := ((profile[i + 1] as Vector2) - (profile[i] as Vector2)).normalized()
		outs.append(Vector2(on.y, -on.x))
	var last := profile.size() - 1
	var run := 0.0
	for i in last:
		var before: Vector2 = outs[posmod(i - 1, last)]
		var after: Vector2 = outs[posmod(i + 1, last)]
		var ends := [outs[i], outs[i]]
		if before.dot(outs[i]) > 0.75:
			ends[0] = (before + outs[i]).normalized()
		if after.dot(outs[i]) > 0.75:
			ends[1] = (after + outs[i]).normalized()
		var length := (profile[i] as Vector2).distance_to(profile[i + 1]) * radius
		var ring := PackedInt32Array()
		for k in AROUND + 1:
			var angle := TAU * k / AROUND
			var round_way := turn * Vector3(-sin(angle), 0.0, cos(angle))
			for end in 2:
				var at: Vector2 = profile[i + end]
				var n: Vector2 = ends[end]
				var out := (turn * Vector3(cos(angle) * n.x, n.y, sin(angle) * n.x)).normalized()
				ring.append(iron.ridden(_place(middle, turn, radius, at, angle), out, round_way, out.cross(round_way),
					Vector2(angle * radius, run + length * end) + Iron.NO_EDGE * 0.5, Iron.NO_EDGE, look,
					angle * radius, run + length * end, _worn(shine)))
		for k in AROUND:
			iron.quad(ring[k * 2], ring[k * 2 + 1], ring[k * 2 + 3], ring[k * 2 + 2])
		run += length


## The two faces of one blade and the round edges between them.
static func _blade(iron: Iron, middle: Vector3, turn: Basis, radius: float, from: float) -> void:
	var skin: Array[PackedVector3Array] = []
	for i in BLADE_ALONG + 1:
		var u := float(i) / BLADE_ALONG
		var line := PackedVector3Array()
		for j in BLADE_ACROSS + 1:
			var v := float(j) / BLADE_ACROSS
			var at := _on(BLADE_CROWN, u).lerp(_on(BLADE_BAND, u), v)
			line.append(_place(middle, turn, radius, at, from + lerpf(WRAP.x, WRAP.y, v) * pow(u, 1.4)))
		skin.append(line)
	var look := iron.tone(Iron.Rivets.NONE, Iron.Paint.IRON, 0.62)
	var faces := []
	for way: float in [-1.0, 1.0]:
		var ends := []
		for i in BLADE_ALONG + 1:
			var line := PackedInt32Array()
			for j in BLADE_ACROSS + 1:
				var along: Vector3 = (skin[mini(i + 1, BLADE_ALONG)][j] - skin[maxi(i - 1, 0)][j]).normalized()
				var across: Vector3 = (skin[i][mini(j + 1, BLADE_ACROSS)] - skin[i][maxi(j - 1, 0)]).normalized()
				var out := along.cross(across).normalized() * way
				var thick := BLADE_THICK * radius * (1.0 - 0.75 * pow(float(i) / BLADE_ALONG, 2.0))
				var p: Vector3 = skin[i][j] + out * thick
				var uv := Vector2(float(i) / BLADE_ALONG, float(j) / BLADE_ACROSS) * radius * 0.9
				line.append(iron.ridden(p, out, along, across, uv + Iron.NO_EDGE * 0.5, Iron.NO_EDGE, look, uv.x + from * radius, uv.y,
					_worn(lerpf(BLADE_SHINE.x, BLADE_SHINE.y, float(i) / BLADE_ALONG))))
			ends.append(line)
		for i in BLADE_ALONG:
			for j in BLADE_ACROSS:
				iron.quad(ends[i][j], ends[i + 1][j], ends[i + 1][j + 1], ends[i][j + 1])
		faces.append(ends)
	for i: int in [0, BLADE_ALONG]:
		for j in BLADE_ACROSS:
			var corners := PackedInt32Array()
			for spot: Array in [[0, j], [1, j], [1, j + 1], [0, j + 1]]:
				var p: Vector3 = iron.at[faces[spot[0]][i][spot[1]]]
				var out: Vector3 = (skin[i][int(spot[1])] - skin[1 if i == 0 else i - 1][int(spot[1])]).normalized()
				var across: Vector3 = (skin[i][j + 1] - skin[i][j]).normalized()
				corners.append(iron.ridden(p, out, across, out.cross(across), Vector2(float(spot[1]) * 0.5, float(spot[0]) * 0.1) + Iron.NO_EDGE * 0.5,
					Iron.NO_EDGE, look, float(spot[1]) * 0.5, 0.0, _worn(SHINE + 0.1)))
			iron.quad(corners[0], corners[1], corners[2], corners[3])


## A lane so wide that the whole piece is rubbed alike, `share` of the way to bright.
static func _worn(share: float) -> Vector4:
	return Vector4(sqrt(-log(share)) * LANE_M, LANE_M, 0.0, 0.0)


static func _on(line: Array, u: float) -> Vector2:
	var at := u * (line.size() - 1)
	var k := mini(int(at), line.size() - 2)
	return Vector2(line[k]).cubic_interpolate(line[k + 1], line[maxi(k - 1, 0)], line[mini(k + 2, line.size() - 1)], at - k)


static func _disc(iron: Iron, at: Vector3, out: Vector3, radius: float, proud: float, open: float) -> void:
	iron.round_bar(PackedVector3Array([at - out * 0.05, at + out * proud]), PackedFloat32Array([radius, radius]), 16, Iron.Paint.IRON, open)
