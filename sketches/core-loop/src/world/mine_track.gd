extends RefCounted
## A mine cart's track as it lies on the ground: two rusty rails, their tops ground grey by wheels, on old dark sleepers half sunk in the gravel.

## From rail to rail: the distance between the wheels of the carts (WHEEL_X in pit_ore_cart.py).
const GAUGE_M := 1.44
const RUN_M := 4.0
## Where the ground leaves a run of rail by more than this, the run is halved, down to the shortest one.
const BEND_M := 0.05
const SHORTEST_RUN_M := 0.25
const RUST := Color(0.62, 0.38, 0.25)
const RAIL_SIDE := Color(0.44, 0.31, 0.24)
const RAIL_TOP := Color(0.76, 0.78, 0.81)
const SLEEPER_GAP_M := 0.8
const SLEEPER_SIZE := Vector3(2.3, 0.18, 0.24)
## Takes the warmth out of the fresh beam in the scan: timber that has lain in the sun for years.
const WORN := Color(0.64, 0.79, 1.0)
## The share of sleepers the gravel has closed over.
const BURIED := 0.08
## Two tracks closer than this lie on one line.
const ONE_LINE_M := 0.12
## A shorter piece of timber than this is left out beside an older track.
const SHORTEST_M := 0.5
const TEXTURES := "res://assets/textures/pbr/%s_%s.png"
## A switch's bends are drawn out over this far before and after the corner.
const SWITCH_EASE_M := 7.0
## The first sleeper of its own lies this much further from the older track than the last shared one: the length of a gap.
const FORK_ROOM_M := 0.08
## The stand of a switch, box by box: where its middle lies, how big it is, how far it leans, how worn.
const STAND_IRON: Array[Array] = [
	[Vector3(0.0, 0.32, 0.0), Vector3(0.24, 0.5, 0.24), 0.0, 0.8],
	[Vector3(-0.42, 0.74, 0.0), Vector3(1.3, 0.07, 0.07), -0.5, 0.9],
	[Vector3(-0.98, 1.05, 0.0), Vector3(0.3, 0.3, 0.3), -0.5, 0.5],
	[Vector3(0.0, 1.0, 0.0), Vector3(0.06, 1.0, 0.06), 0.0, 0.8],
	[Vector3(0.0, 1.55, 0.0), Vector3(0.5, 0.5, 0.04), 0.785, 1.7],
]
const STAND_TIMBER: Array[Array] = [
	[Vector3(-1.0, 0.0, -0.4), Vector3(3.4, 0.2, 0.26), 0.0, 0.8], [Vector3(-1.0, 0.0, 0.4), Vector3(3.4, 0.2, 0.26), 0.0, 0.9],
]


## The place `along` metres down a track seen from above. It leaves `from`, turns at each of `bends` and runs on along
## `onward`. A turn is a curve that starts and ends `ease` metres from its corner.
static func way(from: Vector2, bends: PackedVector2Array, onward: Vector2, along: float, ease := 0.0) -> Vector2:
	var corner_at := 0.0
	var start := from
	for bend in bends:
		corner_at += start.distance_to(bend)
		start = bend
		if absf(along - corner_at) < ease:
			var before := _straight(from, bends, onward, corner_at - ease)
			var after := _straight(from, bends, onward, corner_at + ease)
			var share := (along - corner_at + ease) / (2.0 * ease)
			return before.lerp(bend, share).lerp(bend.lerp(after, share), share)
	return _straight(from, bends, onward, along)


static func _straight(from: Vector2, bends: PackedVector2Array, onward: Vector2, along: float) -> Vector2:
	var left := along
	var start := from
	for bend in bends:
		var leg := start.distance_to(bend)
		if left <= leg:
			return start + (bend - start) / leg * left
		left -= leg
		start = bend
	return start + onward * left


## Lays the track under `parent`. `place` gives the ground's transform at a distance along it, -Z the way it runs.
## `older` holds the middle lines of tracks that lie there already. Where both run on one line only the older one is
## laid, and where this one swings out of it, its sleepers reach only as far as the older ones leave room.
## At a `forks` it lays none there at all, share() draws the older ones out under both.
## Returns this track's own middle line.
static func lay(parent: Node3D, place: Callable, from_m: float, to_m: float, seed_of: int, older: Array[PackedVector2Array] = [], forks := false) -> PackedVector2Array:
	var rails: Array[Transform3D] = []
	var line := PackedVector2Array()
	var along := from_m
	while along < to_m:
		var a: Vector3 = place.call(along).origin
		line.append(Vector2(a.x, a.z))
		var b: Vector3 = place.call(minf(along + RUN_M, to_m)).origin
		if _aside((a + b) * 0.5, older).length() >= ONE_LINE_M:
			_run(place, along, minf(along + RUN_M, to_m), rails)
		along += RUN_M
	var end: Vector3 = place.call(to_m).origin
	line.append(Vector2(end.x, end.z))
	_draw(parent, "Rails", _rail_mesh(), _material("nb3_w2_quarry_iron", Color.WHITE), rails, [])
	var sleepers: Array[Transform3D] = []
	var tints: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_of
	along = from_m
	while along < to_m:
		var skew := Basis(Vector3.UP, rng.randf_range(-0.06, 0.06)) * Basis(Vector3.BACK, rng.randf_range(-0.012, 0.012))
		var lie := Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.07, 0.0), 0.0)
		var grey := rng.randf_range(0.62, 1.0)
		var tint := Color(grey, grey * rng.randf_range(0.93, 1.0), grey * rng.randf_range(0.86, 1.0))
		var bed: Transform3D = place.call(along)
		var aside := _aside(bed.origin, older)
		var shared := forks and aside.length() < SLEEPER_SIZE.x + FORK_ROOM_M
		var long := minf(1.0, aside.length() / SLEEPER_SIZE.x)
		if rng.randf() >= BURIED and long * SLEEPER_SIZE.x > SHORTEST_M and not shared:
			var out := signf(aside.dot(Vector2(bed.basis.x.x, bed.basis.x.z))) * (1.0 - long) * SLEEPER_SIZE.x * 0.5
			sleepers.append(bed * Transform3D(skew * Basis.from_scale(Vector3(long, 1.0, 1.0)), lie + Vector3(out, 0.0, 0.0)))
			tints.append(tint)
		along += SLEEPER_GAP_M * rng.randf_range(0.88, 1.12)
	var timber := BoxMesh.new()
	timber.size = SLEEPER_SIZE
	_draw(parent, "Sleepers", timber, _material("w2_timber_beam", WORN), sleepers, tints)
	return line


# Both rails from one distance to another, in pieces short enough to follow the ground over an edge.
static func _run(place: Callable, from_m: float, to_m: float, rails: Array[Transform3D]) -> void:
	var a: Vector3 = place.call(from_m).origin
	var b: Vector3 = place.call(to_m).origin
	var half := (from_m + to_m) * 0.5
	if to_m - from_m > SHORTEST_RUN_M and absf(place.call(half).origin.y - (a.y + b.y) * 0.5) > BEND_M:
		_run(place, from_m, half, rails)
		_run(place, half, to_m, rails)
		return
	var run := Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
	for side: float in [-0.5, 0.5]:
		rails.append(run * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, a.distance_to(b))), Vector3(side * GAUGE_M, 0.0, 0.0)))


## Draws the sleepers of the track under `older` out until each carries the track that runs along `line` too. That is
## from `fork`, where the two part, up to where they lie a sleeper's length apart, short of `clear`.
static func share(older: Node3D, line: PackedVector2Array, fork: Vector2, clear: Vector2) -> void:
	var view: MultiMeshInstance3D = older.get_node("Sleepers")
	var at: Array[Transform3D] = view.get_meta("placements")
	var field := Rect2(fork, Vector2.ZERO).expand(clear).grow(SWITCH_EASE_M)
	var near: Array[PackedVector2Array] = [PackedVector2Array()]
	for point in line:
		if field.has_point(point):
			near[0].append(point)
	for i in at.size():
		var bed := at[i]
		if not field.has_point(Vector2(bed.origin.x, bed.origin.z)):
			continue
		var out := bed.basis.x.normalized()
		var apart := -_aside(bed.origin, near).dot(Vector2(out.x, out.z))
		if absf(apart) < ONE_LINE_M or absf(apart) >= SLEEPER_SIZE.x:
			continue
		at[i] = Transform3D(bed.basis * Basis.from_scale(Vector3(1.0 + absf(apart) / SLEEPER_SIZE.x, 1.0, 1.0)), bed.origin + out * apart * 0.5)
		view.multimesh.set_instance_transform(i, at[i])
	view.set_meta("placements", at)


## The lever that throws a switch, on its two long timbers. The rails lie on the -X side of `place`.
static func stand(parent: Node3D, place: Transform3D) -> void:
	for part: Array in [["LeverIron", STAND_IRON, _material("nb3_w2_quarry_iron", RUST)], ["LeverTimber", STAND_TIMBER, _material("w2_timber_beam", WORN)]]:
		var at: Array[Transform3D] = []
		var tints: Array[Color] = []
		for piece: Array in part[1]:
			at.append(place * Transform3D(Basis(Vector3.BACK, piece[2]) * Basis.from_scale(piece[1]), piece[0]))
			tints.append(Color(piece[3], piece[3], piece[3]))
		_draw(parent, part[0], BoxMesh.new(), part[2], at, tints)


# From the nearest older middle line to this point, seen from above. Far away where there is none.
static func _aside(at: Vector3, older: Array[PackedVector2Array]) -> Vector2:
	var p := Vector2(at.x, at.z)
	var best := Vector2(1000.0, 0.0)
	for line in older:
		for i in line.size() - 1:
			var way := p - Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			if way.length_squared() < best.length_squared():
				best = way
	return best


# A metre of rail, its underside on the sleepers' top: a flat foot and a narrow head, bright where wheels run.
static func _rail_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[Vector3(0.16, 0.03, 1.0), 0.035, RAIL_SIDE], [Vector3(0.075, 0.1, 1.0), 0.1, RAIL_TOP]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var faces := box.get_mesh_arrays()
		for k: int in faces[Mesh.ARRAY_INDEX]:
			var way: Vector3 = faces[Mesh.ARRAY_NORMAL][k]
			var tint: Color = part[2] if way.y > 0.5 else RAIL_SIDE
			st.set_color(tint.srgb_to_linear())
			st.set_normal(way)
			st.add_vertex(faces[Mesh.ARRAY_VERTEX][k] + Vector3.UP * float(part[1]))
	st.index()
	return st.commit()


## The pictures it wears, for whoever asks for them before they are needed.
static func files() -> Array[String]:
	var out: Array[String] = []
	for texture in ["nb3_w2_quarry_iron", "w2_timber_beam"]:
		for map in ["albedo", "normal"]:
			out.append(TEXTURES % [texture, map])
	return out


static func _material(texture: String, tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = load(TEXTURES % [texture, "albedo"])
	mat.normal_enabled = true
	mat.normal_texture = load(TEXTURES % [texture, "normal"])
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.7
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	return mat


static func _draw(parent: Node3D, part: String, mesh: Mesh, material: Material, at: Array[Transform3D], tints: Array[Color]) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = not tints.is_empty()
	multi.mesh = mesh
	multi.instance_count = at.size()
	for i in at.size():
		multi.set_instance_transform(i, at[i])
		if multi.use_colors:
			multi.set_instance_color(i, tints[i])
	var view := MultiMeshInstance3D.new()
	view.name = part
	view.multimesh = multi
	# A headless run reads no transforms back from a MultiMesh.
	view.set_meta("placements", at)
	view.material_override = material
	parent.add_child(view)
