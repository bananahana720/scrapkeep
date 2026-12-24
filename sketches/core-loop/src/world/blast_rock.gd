extends RefCounted
## What the player sees of a rock face that is blasted: five slabs that break along uneven lines, a front of
## boulders that comes off row by row, and loose stones that stay. Only a picture: no part of it is solid.
##
## Every corner is measured from the block's own origin, so the bedding of the rock runs on from piece to
## piece. Two pieces that touch take their common corners from the same function, so there is no gap at rest.
## Every pose is a function of the time since the first shot.

const ModelKit := preload("res://src/world/model_kit.gd")
const Palette := preload("res://src/core/palette.gd")

const ROCK_SLOT := "world_rock_loose"
const TOP_UP_M := 0.05
const DEEP_M := 20.8
const FRONT_M := 3.5
const SLAB_ALONG := 40
const SLAB_BACK := 6
const SLAB_DOWN := 6
## The top reaches this far back over the bench and comes down onto it there, so no edge shows.
const APRON_M := 0.8
const COLS := 11
const ROWS := 5
## How much narrower a boulder is at its back than at its face.
const TAPER := 0.68
const GRAVITY := 16.0
## How far the shots push the front out before it falls.
const BULGE_M := 0.7
const SINK_S := 1.1
const HOLE_GAP_M := 5.0
const STONES_EACH := 80
const STONE_MODELS := {
	"res://assets/models/rubble/w2_block_a_lod2.glb": Vector2(0.14, 0.5),
	"res://assets/models/rubble/w2_block_b_lod2.glb": Vector2(0.14, 0.5),
	"res://assets/models/rubble/w2_block_c_lod2.glb": Vector2(0.18, 0.6),
	"res://assets/models/rubble/w2_stone_a_lod1.glb": Vector2(0.5, 1.7),
	"res://assets/models/rubble/w2_stone_b_lod1.glb": Vector2(0.6, 1.9),
}

class Chunk extends RefCounted:
	var node: MeshInstance3D
	var mid := Vector3.ZERO
	var shot_s := 0.0
	var go_s := 0.0
	var land_s := 0.0
	var bulge := 0.0
	var fly := Vector3.ZERO
	var axis := Vector3.RIGHT
	var turn := 0.0
	var sink := 0.0


class Stones extends RefCounted:
	var view: MultiMeshInstance3D
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	var turn := PackedVector3Array()
	var size := PackedFloat32Array()


class Pieces extends RefCounted:
	var at := PackedVector3Array()
	var normal := PackedVector3Array()
	var paint := PackedColorArray()


var _place := Transform3D.IDENTITY
var _turf: Material
var _ground: Callable
var _size := Vector3.ZERO
var _slide_at := 0.0
var _run_s := 1.0
var _slabs: Array[MeshInstance3D] = []
var _chunks: Array[Chunk] = []
var _holes: Array[MultiMeshInstance3D] = []
var _stones: Array[Stones] = []
var _soft := FastNoiseLite.new()
var _block := FastNoiseLite.new()


## Draws the block at `place` (x across, y above its top, z forward). `tops` are the bodies its slabs ride on,
## back to front. `cuts` holds shots, shot_gap_s, slide_at_s, run_m and run_s, and `ground` gives the bare
## ground's height under a point of the world. The top is painted with `turf`, the ground beside it. The same
## `key` breaks the same way.
func build(parent: Node3D, place: Transform3D, size: Vector3, tops: Array[Node3D], cuts: Dictionary, ground: Callable, turf: Material, key: int) -> void:
	_place = place
	_ground = ground
	_turf = turf
	_size = size
	_slide_at = cuts.slide_at_s
	_run_s = cuts.run_s
	_soft.seed = key
	_soft.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_soft.frequency = 0.11
	_soft.fractal_octaves = 2
	_block.seed = key + 1
	_block.noise_type = FastNoiseLite.TYPE_CELLULAR
	_block.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	_block.frequency = 0.24
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	for k in tops.size():
		_slab(tops[k], k, tops.size())
	_front(parent, rng, float(cuts.shot_gap_s) * int(cuts.shots) / ROWS)
	_drill(parent, int(cuts.shots))
	_scatter(parent, rng, float(cuts.run_m), ground)
	# The caller may be bound into it, and it is not asked again.
	_ground = Callable()
	pose(-1.0)


## The holes of row `k` have gone off.
func shot(k: int) -> void:
	_holes[k].visible = false


## Everything where it is `t` seconds after the first shot.
func pose(t: float) -> void:
	for chunk in _chunks:
		_pose_chunk(chunk, t)
	for pile in _stones:
		pile.view.visible = t >= _slide_at
		if pile.view.visible:
			_pose_stones(pile, t - _slide_at)


## Only the loose stones, lying where they end.
func rest() -> void:
	for slab in _slabs:
		slab.visible = false
	for row in _holes:
		row.visible = false
	pose(INF)



## Where each loose stone ends.
func ends() -> PackedVector3Array:
	var all := PackedVector3Array()
	for pile in _stones:
		all.append_array(pile.to)
	return all


# --- the shape of the break ---

func _top(x: float, z: float) -> float:
	var up := TOP_UP_M + 0.06 * _soft.get_noise_2d(x * 2.0, z * 2.0)
	if z > 4.0:
		return up
	var bench := float(_ground.call(_place * Vector3(x, 0.0, -APRON_M))) - _place.origin.y + 0.015
	return lerpf(clampf(bench, -0.6, 0.6), up, smoothstep(-APRON_M, 4.0, z))


func _side(way: float, z: float, y: float) -> float:
	return way * (_size.z * 0.5 + 0.55 * _soft.get_noise_3d(z * 1.4, y * 1.4, way * 90.0) + 0.3 * _block.get_noise_3d(z, y, way * 90.0))


# The break behind slab `b`, or its own old edge at the back. The last one lies behind the front boulders.
func _cut(b: int, many: int, x: float, y: float) -> float:
	var ragged := 1.5 * _soft.get_noise_3d(x * 1.3, y * 0.5, b * 60.0) + 0.75 * _block.get_noise_3d(x, y, b * 60.0)
	if b == 0:
		return -APRON_M
	if b == many:
		return _size.x - FRONT_M + ragged * 0.35
	return _size.x * b / many + ragged


func _face(x: float, y: float) -> float:
	return _size.x + 0.5 * _soft.get_noise_2d(x * 1.2, y * 1.2 + 200.0) + 0.55 * _block.get_noise_2d(x, y * 1.5 + 200.0)


func _row_edge(r: int, x: float) -> float:
	if r == 0:
		return -DEEP_M
	if r == ROWS:
		return 0.0
	return -_size.y * (1.0 - float(r) / ROWS) + 1.5 * _soft.get_noise_2d(x * 1.5, r * 70.0 + 600.0)


# --- slabs ---

func _slab(body: Node3D, k: int, many: int) -> void:
	var out := Pieces.new()
	var lid := Pieces.new()
	var top: Array[PackedVector3Array] = []
	for j in SLAB_BACK + 1:
		var line := PackedVector3Array()
		for i in SLAB_ALONG + 1:
			var x := _size.z * (float(i) / SLAB_ALONG - 0.5)
			var z := lerpf(_cut(k, many, x, 0.0), _cut(k + 1, many, x, 0.0), float(j) / SLAB_BACK)
			line.append(_corner(i, x, z, 0.0))
		top.append(line)
	_sheet(lid, top, Vector3.UP, false)
	for b in [k, k + 1]:
		var wall: Array[PackedVector3Array] = []
		for m in SLAB_DOWN + 1:
			var y := -DEEP_M * m / SLAB_DOWN
			var line := PackedVector3Array()
			for i in SLAB_ALONG + 1:
				var x := _size.z * (float(i) / SLAB_ALONG - 0.5)
				line.append(_corner(i, x, _cut(b, many, x, y), y))
			wall.append(line)
		_sheet(out, wall, Vector3.BACK if b > k else Vector3.FORWARD, false)
	for way: float in [-1.0, 1.0]:
		var x := way * _size.z * 0.5
		var wall: Array[PackedVector3Array] = []
		for m in SLAB_DOWN + 1:
			var y := -DEEP_M * m / SLAB_DOWN
			var line := PackedVector3Array()
			for j in SLAB_BACK + 1:
				var z := lerpf(_cut(k, many, x, y), _cut(k + 1, many, x, y), float(j) / SLAB_BACK)
				line.append(_corner(0 if way < 0.0 else SLAB_ALONG, x, z, y))
			wall.append(line)
		_sheet(out, wall, Vector3(way, 0.0, 0.0), true)
	var node := _mesh(out, body, lid)
	node.position = Vector3(0.0, 0.0, -_size.x * k / many)
	_slabs.append(node)


func _corner(i: int, x: float, z: float, y: float) -> Vector3:
	var at := x
	if i == 0 or i == SLAB_ALONG:
		at = _side(signf(x), z, y)
	return Vector3(at, _top(x, z) if y == 0.0 else y, z)


# --- the front ---

func _front(parent: Node3D, rng: RandomNumberGenerator, row_s: float) -> void:
	for r in ROWS:
		var edges := PackedFloat32Array([-_size.z * 0.5])
		for c in range(1, COLS):
			edges.append(_size.z * ((c + (rng.randf() - 0.5) * 0.7) / COLS - 0.5))
		edges.append(_size.z * 0.5)
		for c in COLS:
			var chunk := Chunk.new()
			chunk.node = _boulder(parent, r, c, edges)
			var box := chunk.node.mesh.get_aabb()
			chunk.mid = box.get_center()
			chunk.bulge = BULGE_M * rng.randf_range(0.5, 1.2)
			chunk.shot_s = r * row_s
			chunk.go_s = _slide_at + 0.13 * r + rng.randf() * 0.14
			var half := box.size.length() * 0.36
			chunk.fly = Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(0.0, 2.6), rng.randf_range(3.5, 8.0))
			var fall := maxf(0.05, chunk.mid.y + _size.y - half * 0.6)
			chunk.land_s = (chunk.fly.y + sqrt(chunk.fly.y * chunk.fly.y + 2.0 * GRAVITY * fall)) / GRAVITY
			chunk.axis = Vector3(1.0, rng.randf_range(-0.4, 0.4), rng.randf_range(-0.5, 0.5)).normalized()
			chunk.turn = rng.randf_range(0.5, 2.1)
			chunk.sink = half * 2.4
			_chunks.append(chunk)


func _boulder(parent: Node3D, r: int, c: int, edges: PackedFloat32Array) -> MeshInstance3D:
	const ALONG := 5
	const UP := 4
	var fronts: Array[PackedVector3Array] = []
	var backs: Array[PackedVector3Array] = []
	var mid := Vector2((edges[c] + edges[c + 1]) * 0.5, -_size.y * (1.0 - (r + 0.5) / ROWS))
	for j in UP + 1:
		var fore := PackedVector3Array()
		var aft := PackedVector3Array()
		for i in ALONG + 1:
			var v := float(j) / UP
			var left := _crack(r, c, edges, v)
			var right := _crack(r, c + 1, edges, v)
			var x := lerpf(left, right, float(i) / ALONG)
			var y := lerpf(_row_edge(r, x), _row_edge(r + 1, x), v)
			var back := _size.x - FRONT_M - 0.7
			var lid := r == ROWS - 1 and j == UP
			fore.append(Vector3(x, _top(x, _size.x) if lid else y, _face(x, y)))
			# The back is hidden until the boulder turns over. Only the top row keeps its full lid.
			var slim := Vector2(x, y) if lid else mid + (Vector2(x, y) - mid) * TAPER
			var rough := 0.0 if lid else 0.8 * _block.get_noise_2d(x * 1.7, y * 1.7 + 900.0)
			aft.append(Vector3(slim.x, _top(x, back) if lid else slim.y, back + rough))
		fronts.append(fore)
		backs.append(aft)
	var out := Pieces.new()
	_sheet(out, fronts, Vector3.BACK, true)
	_sheet(out, backs, Vector3.FORWARD, false)
	_sheet(out, [fronts[0], backs[0]], Vector3.DOWN, false)
	var top := Pieces.new()
	_sheet(top if r == ROWS - 1 else out, [fronts[UP], backs[UP]], Vector3.UP, false)
	for i: int in [0, ALONG]:
		var near := PackedVector3Array()
		var far := PackedVector3Array()
		for j in UP + 1:
			near.append(fronts[j][i])
			far.append(backs[j][i])
		_sheet(out, [near, far], Vector3.LEFT if i == 0 else Vector3.RIGHT, i == 0 and c == 0 or i > 0 and c == COLS - 1)
	return _mesh(out, parent, top)


# The crack left of boulder `c`, `v` of the way up the row.
func _crack(r: int, c: int, edges: PackedFloat32Array, v: float) -> float:
	var y := -_size.y * (1.0 - (r + v) / ROWS)
	if c == 0 or c == COLS:
		return _side(signf(edges[c]), _size.x, y)
	return edges[c] + 1.3 * _soft.get_noise_2d(y * 1.6, c * 50.0 + r * 9.0)


func _pose_chunk(chunk: Chunk, t: float) -> void:
	var gone := t - chunk.go_s
	chunk.node.visible = gone < chunk.land_s + SINK_S
	if not chunk.node.visible:
		return
	var at := chunk.mid
	if t > chunk.shot_s:
		at.z += chunk.bulge * (1.0 - exp(-7.0 * (t - chunk.shot_s)))
	var angle := 0.0
	if gone > 0.0:
		var air := minf(gone, chunk.land_s)
		at += chunk.fly * air + Vector3.DOWN * GRAVITY * 0.5 * air * air
		var down := gone - air
		at += Vector3(chunk.fly.x, 0.0, chunk.fly.z) * 0.3 * (1.0 - exp(-3.0 * down))
		at.y -= chunk.sink * smoothstep(0.0, SINK_S, down)
		angle = chunk.turn * (air + 0.25 * (1.0 - exp(-4.0 * down)))
	var turned := _place.basis * Basis(chunk.axis, angle)
	chunk.node.transform = Transform3D(turned, _place * at - turned * chunk.mid)


func _drill(parent: Node3D, shots: int) -> void:
	var hole := CylinderMesh.new()
	hole.top_radius = 0.24
	hole.bottom_radius = 0.24
	hole.height = 0.5
	hole.radial_segments = 10
	hole.rings = 0
	hole.material = Palette.solid(Color(0.07, 0.06, 0.06))
	var many := int(_size.z / HOLE_GAP_M) - 1
	for k in shots:
		var y := -_size.y * (1.0 - (k + 0.5) / shots)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = hole
		multi.instance_count = many
		for i in many:
			var x := (i - (many - 1) * 0.5) * HOLE_GAP_M
			multi.set_instance_transform(i, _place * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, y, _face(x, y) - 0.12)))
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		parent.add_child(node)
		_holes.append(node)


# --- loose stones ---

func _scatter(parent: Node3D, rng: RandomNumberGenerator, run_m: float, ground: Callable) -> void:
	for path: String in STONE_MODELS:
		var shape := _stone(path)
		if shape == null:
			continue
		var sizes: Vector2 = STONE_MODELS[path]
		var pile := Stones.new()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = shape
		multi.instance_count = STONES_EACH
		for i in STONES_EACH:
			var x := (rng.randf() - 0.5) * (_size.z - 4.0)
			var up := rng.randf()
			pile.from.append(_place * Vector3(x, -_size.y * up, _size.x - rng.randf() * 4.0))
			var to := _place * Vector3(x * 1.05, 0.0, _size.x * 0.35 + (1.0 - up * 0.7) * rng.randf() * (_size.x * 0.65 + run_m))
			to.y = float(ground.call(to)) + 0.1
			pile.to.append(to)
			pile.turn.append(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
			pile.size.append(lerpf(sizes.x, sizes.y, rng.randf() * rng.randf()))
		pile.view = MultiMeshInstance3D.new()
		pile.view.multimesh = multi
		parent.add_child(pile.view)
		_stones.append(pile)


static func _stone(path: String) -> Mesh:
	var holder := Node3D.new()
	var view := ModelKit.whole(path, holder)
	var shape: Mesh = view.mesh if view != null else null
	holder.free()
	return shape


func _pose_stones(pile: Stones, t: float) -> void:
	for i in pile.size.size():
		var u := clampf(t / (_run_s * (0.75 + 0.25 * fposmod(pile.turn[i].x, 1.0))), 0.0, 1.0)
		var way := u * (2.0 - u)
		var from := pile.from[i]
		var to := pile.to[i]
		var at := from.lerp(to, way)
		at.y = maxf(lerpf(from.y, to.y, u * u), to.y)
		pile.view.multimesh.set_instance_transform(i,
			Transform3D(Basis.from_euler(pile.turn[i] * (1.0 + way)).scaled(Vector3.ONE * pile.size[i]), at))


# --- meshes ---

func _sheet(out: Pieces, lines: Array[PackedVector3Array], outward: Vector3, old: bool) -> void:
	for j in lines.size() - 1:
		for i in lines[j].size() - 1:
			var a := lines[j][i]
			var b := lines[j][i + 1]
			var c := lines[j + 1][i + 1]
			var d := lines[j + 1][i]
			if (i + j) % 2 == 0:
				_tri(out, a, b, c, outward, old)
				_tri(out, a, c, d, outward, old)
			else:
				_tri(out, a, b, d, outward, old)
				_tri(out, b, c, d, outward, old)


func _tri(out: Pieces, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, old: bool) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var corners := [a, b, c]
	if normal.dot(outward) < 0.0:
		normal = -normal
		corners = [a, c, b]
	for at: Vector3 in corners:
		out.at.append(at)
		out.normal.append(normal)
		out.paint.append(_mask(at, normal, old))


# Dust lies on the ledges. The old face is weathered dark and a fresh break is not.
func _mask(at: Vector3, normal: Vector3, old: bool) -> Color:
	var dust := 0.6 * smoothstep(0.25, 0.8, normal.y)
	return Color(dust, 0.0, clampf(0.35 + 0.5 * _soft.get_noise_2d(at.x, at.y * 0.6), 0.0, 0.8) if old else 0.0)


# The world's own rock, by the slot whose bedding stays with a piece that falls. The world dresses it, see world.gd.
func _mesh(from: Pieces, parent: Node3D, lid: Pieces) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for pieces: Pieces in [from, lid]:
		if pieces.at.is_empty():
			continue
		var parts := []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = pieces.at
		parts[Mesh.ARRAY_NORMAL] = pieces.normal
		parts[Mesh.ARRAY_COLOR] = pieces.paint
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	var rock := Palette.solid(Color(0.52, 0.42, 0.36))
	rock.resource_name = ROCK_SLOT
	mesh.surface_set_material(0, rock)
	if mesh.get_surface_count() > 1:
		mesh.surface_set_material(1, _turf)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	parent.add_child(node)
	return node
