extends RefCounted

# The timber that holds the Flume's trough up: a cradle and a pair of raking legs under every bent, cut down to the
# wall where the trough's wall is low. Models are read on the main thread, bake() runs on the course's worker, view() is
# the main thread's again. Every piece of the trestle is one mesh, so a span that falls takes its timber along.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const BEAM := preload("res://src/presentation/trough_beam.gdshader")
const CRADLE := preload("res://assets/models/world_one/trough_cradle.glb")
const BOARDS_AH := preload("res://assets/textures/surfaces/trough_staves_ah.webp")
const BOARDS_NR := preload("res://assets/textures/surfaces/trough_staves_nr.webp")
const BAND := preload("res://assets/models/world_one/trough_band.glb")
const LEGS := {
	12.0: preload("res://assets/models/world_one/trough_legs_12.glb"),
	24.0: preload("res://assets/models/world_one/trough_legs_24.glb"),
	48.0: preload("res://assets/models/world_one/trough_legs_48.glb"),
}
# A beam from one post to the other that drops by more than this is a brace. The bolt in the middle of a pair of them sits
# as far over their lower ends.
const BRACE_M := 3.2
# The legs hang under the cradle's cap beam.
const LEGS_TOP := Vector3(0.0, -1.62, 0.0)
# The cheek posts end this far over the wall they hold, and a wall this high keeps the whole cradle.
const OVER_RIM_M := 0.2
const FULL_WALL_M := 9.0
const FAR_M := 620.0
# The trough's own inner face. What the cradle has further in would stand in the ball's way and stop nothing.
const INSIDE_M := 7.12
const INSIDE_MID := Vector2(1.0, 7.0)
# A face this square to its beam is a sawn end.
const END := 0.7
const WELD_M := 0.004
# A leg snaps along a slant this steep, so its ends are long splinters and not sawn faces.
const SLANT := 1.5
const TORN := 0.7
const STAVE_M := Vector3(0.55, 5.0, 0.14)
const SPLINTER_M := Vector3(0.09, 1.0, 0.03)
# The cradle's own outrigger holds the walkway, right of the trough. This is how high its rail stands on a full wall, and
# how far down a low wall takes it.
const OUTRIGGER_M := 8.5
const RAIL_M := 8.39
const WALK_DOWN_M := 6.8
const STUB_M := Vector2(7.0, 7.25)
# Middle, half size: across and up.
const BEARERS := [[9.1, 7.15, 0.09, 0.11], [10.8, 7.15, 0.09, 0.11]]
const PLANKS := [[9.05, 7.29, 0.27, 0.035], [9.63, 7.29, 0.27, 0.035], [10.21, 7.29, 0.27, 0.035], [10.79, 7.29, 0.27, 0.035]]
const RAILS := [[11.02, 7.80, 0.045, 0.07], [11.02, 8.32, 0.06, 0.06]]
const POST := [11.02, 7.06, 8.32, 0.07]
const CORNERS: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]
const PLANK_GONE := 0.07
const RAIL_GONE := 0.05

# What stays on the ground under it.
var feet: RefCounted
var _cradle: Array[Dictionary] = []
var _outrigger: Array[Dictionary] = []
var _legs := {}
var _band: Array[Dictionary] = []
var _materials := {}


func _init() -> void:
	for surface in _surfaces(CRADLE):
		var parts := _parted(surface)
		_cradle.append(parts[0])
		_outrigger.append(parts[1])
		for i in parts[0].points.size():
			parts[0].points[i] = _outside(parts[0].points[i])
	_band = _surfaces(BAND)
	feet = load("res://src/presentation/trough_feet.gd").new()
	for tall: float in LEGS:
		_legs[tall] = _surfaces(LEGS[tall])


# `bents`: {"frame": where the trough's floor line crosses it, X to the right, "tall": metres down to the lower foot,
# "walls": how high the left and the right wall stand there, "wet": how wet its left and its right side are}. One with
# "band" is only an iron hoop, one with "walk" a stretch of the walkway. Null when there are none.
func bake(bents: Array) -> ArrayMesh:
	var by_slot := {}
	for bent: Dictionary in bents:
		if bent.has("walk"):
			_walk_into(by_slot, bent)
			continue
		_cradle_into(by_slot, bent)
		if bent.has("band") or float(bent.tall) < -LEGS_TOP.y:
			continue
		for surface: Dictionary in standing(bent):
			_add(by_slot, surface, (bent.frame as Transform3D) * Transform3D(Basis.IDENTITY, LEGS_TOP), bent.get("wet", Vector2.ZERO))
	return mesh_of(by_slot)


# A bent that breaks, in its own frame: its cradle, then upper and lower half of the left leg, then of the right one.
# The legs snap at `knee_y`, and every beam between them in the middle.
func bake_broken(bent: Dictionary, knee_y: float) -> Array[ArrayMesh]:
	var cradle := {}
	_cradle_into(cradle, {"walls": bent.walls, "frame": Transform3D.IDENTITY})
	var out: Array[ArrayMesh] = [mesh_of(cradle)]
	var kept := standing(bent)
	for way: float in [-1.0, 1.0]:
		var slant := Vector3(0.0, 1.0, SLANT * way).normalized()
		for half: float in [1.0, -1.0]:
			var by_slot := {}
			for surface: Dictionary in kept:
				var side := _clipped(surface, Plane(Vector3(way, 0.0, 0.0), 0.0))
				_add(by_slot, _clipped(side, Plane(slant * half, (knee_y - LEGS_TOP.y) * slant.y * half)), Transform3D(Basis.IDENTITY, LEGS_TOP))
			out.append(mesh_of(by_slot))
	return out


# A long thin splinter of a board, pointed at both ends, a metre long.
func bake_splinter() -> ArrayMesh:
	var half := SPLINTER_M * 0.5
	var ring := [Vector3(-half.x, -half.y * 0.5, 0.0), Vector3(0.0, -half.y * 0.2, half.z), Vector3(half.x, half.y * 0.4, 0.0), Vector3(0.0, half.y * 0.1, -half.z)]
	var splinter := empty()
	for i in 4:
		for tip: float in [1.0, -1.0]:
			var corners := PackedVector3Array([Vector3(half.x * 0.3, half.y * tip, 0.0), ring[posmod(i + 1, 4)], ring[i]] if tip > 0.0 else [Vector3(-half.x * 0.4, half.y * tip, 0.0), ring[i], ring[posmod(i + 1, 4)]])
			var normal := (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
			for corner: Vector3 in corners:
				splinter.points.append(corner)
				splinter.normals.append(normal)
				splinter.colors.append(Color.WHITE)
				splinter.grains.append(Vector2(corner.y, corner.x + corner.z))
				splinter.lucks.append(Vector2(0.4, 0.0))
	return mesh_of({"timber": splinter})


# One stave of the trough, its length along Y and its width along X.
func bake_stave() -> ArrayMesh:
	var stave := empty()
	board(stave, Transform3D(Basis.IDENTITY, Vector3.DOWN * STAVE_M.y * 0.5), Transform3D(Basis.IDENTITY, Vector3.UP * STAVE_M.y * 0.5),
		Vector2(STAVE_M.x, STAVE_M.z) * 0.5, Vector2(STAVE_M.x, STAVE_M.z) * 0.5, 0.35, true)
	return mesh_of({"timber": stave})


# A post or a beam that has broken off, its length along Y. Both its ends are torn on a slant.
func bake_beam(size: Vector3) -> ArrayMesh:
	var beam := empty()
	var half := Vector2(size.x, size.z) * 0.5
	board(beam, Transform3D(Basis(Vector3.RIGHT, TORN), Vector3.DOWN * size.y * 0.5), Transform3D(Basis(Vector3.BACK, TORN), Vector3.UP * size.y * 0.5), half, half * 0.8, 0.6, true)
	return mesh_of({"timber_beam": beam})


# The dust of a piece that goes: a node to add once, and blow() for each time.
func puff() -> GPUParticles3D:
	return FxLibrary.build("timber_dust")


func blow(puff_node: GPUParticles3D, at: Vector3) -> void:
	FxLibrary.fire(puff_node, "timber_dust", "trestle_wrecked", puff_node.amount, at)


func _cradle_into(by_slot: Dictionary, bent: Dictionary) -> void:
	for surface in _band if bent.has("band") else _cradle:
		_add(by_slot, _cut(surface, bent.walls), bent.frame, bent.get("wet", Vector2.ZERO))
	if not bent.has("band"):
		for surface in _outrigger:
			_add(by_slot, surface, bent.frame.translated_local(Vector3.UP * _walk_at(bent.walls)))


static func _walk_at(walls: Vector2) -> float:
	return clampf(walls.y - RAIL_M, -WALK_DOWN_M, 0.0)


# From one place to the next: bearers, planks and rails, some of them long gone. "to" is the next place in this one's frame.
func _walk_into(by_slot: Dictionary, walk: Dictionary) -> void:
	var into: Dictionary = by_slot.get_or_add("timber", empty())
	var a: Transform3D = walk.frame.translated_local(Vector3.UP * _walk_at(walk.walls))
	var b: Transform3D = ((walk.frame as Transform3D) * (walk.to as Transform3D)).translated_local(Vector3.UP * _walk_at(walk.to_walls))
	var k := 0
	for row: Array in BEARERS + PLANKS + RAILS:
		var luck := fposmod(sin(float(walk.walk) * 12.9898 + k * 78.233) * 43758.5453, 1.0)
		k += 1
		if luck < (0.0 if row in BEARERS else (PLANK_GONE if row in PLANKS else RAIL_GONE)):
			continue
		var at := Vector3(row[0], float(row[1]) + (luck - 0.5) * 0.03, 0.0)
		var half := Vector2(row[2], row[3])
		_beam(into, a * at, b * at, a.basis.x, half, luck)
	_beam(into, a * Vector3(POST[0], POST[1], 0.0), a * Vector3(POST[0], POST[2], 0.0), a.basis.x, Vector2(POST[3], POST[3]), 0.7)


# A straight beam from `from` to `to`. `half` is half its width along `wide` and half its thickness.
static func _beam(into: Dictionary, from: Vector3, to: Vector3, wide: Vector3, half: Vector2, luck: float) -> void:
	var up := (to - from).normalized()
	var across := (wide - up * wide.dot(up)).normalized()
	var basis := Basis(across, up, across.cross(up))
	board(into, Transform3D(basis, from), Transform3D(basis, to), half, half, luck, true)


# A block between two frames, whose Y runs from one to the other. `half` is half its size along their X and Z. UV is
# metres from `from` and metres across.
static func board(into: Dictionary, from: Transform3D, to: Transform3D, half: Vector2, half_to: Vector2, luck: float, ends: bool) -> void:
	var long := from.origin.distance_to(to.origin)
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for c: Vector2 in CORNERS:
		low.append(from * Vector3(c.x * half.x, 0.0, c.y * half.y))
		high.append(to * Vector3(c.x * half_to.x, 0.0, c.y * half_to.y))
	var round_m := 0.0
	for i in 4:
		var j := posmod(i + 1, 4)
		var wide := low[i].distance_to(low[j])
		var normal := (high[i] - low[i]).cross(low[j] - low[i]).normalized()
		var grain := [Vector2(0.0, round_m), Vector2(long, round_m), Vector2(long, round_m + wide), Vector2(0.0, round_m + wide)]
		var face := [low[i], high[i], high[j], low[j]]
		if normal.dot((low[i] + low[j]) * 0.5 - from.origin) < 0.0:
			normal = -normal
			for n: int in [0, 1, 2, 0, 2, 3]:
				_corner(into, face[n], normal, grain[n], Vector2(luck, 0.0), Color.WHITE)
		else:
			for n: int in [0, 2, 1, 0, 3, 2]:
				_corner(into, face[n], normal, grain[n], Vector2(luck, 0.0), Color.WHITE)
		round_m += wide
	if not ends:
		return
	for top in 2:
		var face := high if top == 1 else low
		var normal := (to.origin - from.origin).normalized() * (1.0 if top == 1 else -1.0)
		var turned := (face[1] - face[0]).cross(face[2] - face[0]).dot(normal) > 0.0
		for n: int in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
			_corner(into, face[n], normal, Vector2(long * top, 0.0) + CORNERS[n] * 0.1, Vector2(luck, 1.0), Color.WHITE)


static func mesh_of(by_slot: Dictionary) -> ArrayMesh:
	if by_slot.is_empty():
		return null
	var mesh := ArrayMesh.new()
	for slot: String in by_slot:
		if by_slot[slot].points.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = by_slot[slot].points
		arrays[Mesh.ARRAY_NORMAL] = by_slot[slot].normals
		arrays[Mesh.ARRAY_COLOR] = by_slot[slot].colors
		arrays[Mesh.ARRAY_TEX_UV] = by_slot[slot].grains
		arrays[Mesh.ARRAY_TEX_UV2] = by_slot[slot].lucks
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, slot)
	return mesh


func view(mesh: ArrayMesh) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.name = "Timber"
	out.mesh = mesh
	out.visibility_range_end = FAR_M
	for i in mesh.get_surface_count():
		out.set_surface_override_material(i, _material(mesh.surface_get_name(i)))
	return out


func _material(slot: String) -> ShaderMaterial:
	if not _materials.has(slot):
		var out := ShaderMaterial.new()
		out.shader = BEAM
		out.set_shader_parameter("iron", slot.contains("iron"))
		out.set_shader_parameter("lens_fade", LoosePaint.WHOLE)
		dress_shell(out)
		_materials[slot] = out
	return _materials[slot]


static func _outside(p: Vector3) -> Vector3:
	var off := Vector2(maxf(absf(p.x) - INSIDE_MID.x, 0.0), p.y - INSIDE_MID.y)
	if off.length() >= INSIDE_M or off.x == 0.0:
		return p
	off = off.normalized() * INSIDE_M
	return Vector3((off.x + INSIDE_MID.x) * signf(p.x), off.y + INSIDE_MID.y, p.z)


# The boards the trough itself is made of, cut out of scans by tools/pack_staves.py.
func dress_shell(shell: ShaderMaterial) -> void:
	shell.set_shader_parameter("boards_ah", BOARDS_AH)
	shell.set_shader_parameter("boards_nr", BOARDS_NR)


# The legs of a bent without the crossed braces that would run into the ground before they reach a post: they look sawn
# off there. The posts go on down.
func standing(bent: Dictionary) -> Array:
	var legs: Array = _legs[_size(float(bent.tall) + LEGS_TOP.y)]
	if not bent.has("feet"):
		return legs
	var top: float = bent.at.y + LEGS_TOP.y
	var ground := Vector2(bent.feet[0].y - top, bent.feet[1].y - top)
	var out := []
	for surface: Dictionary in legs:
		var gone := {}
		var boxes := boxes_of(surface)
		for beam: int in boxes:
			var box: AABB = boxes[beam]
			var brace := box.size.y > BRACE_M and box.position.x < 0.0 and box.end.x > 0.0
			# The bolt where two braces cross.
			var bolt := box.size.x < 1.0 and absf(box.get_center().x) < 0.1
			if brace and box.position.y < maxf(ground.x, ground.y) or bolt and box.position.y - BRACE_M < maxf(ground.x, ground.y):
				gone[beam] = true
		out.append(surface if gone.is_empty() else _without(surface, gone))
	return out


static func boxes_of(surface: Dictionary) -> Dictionary:
	var out := {}
	for i: int in surface.points.size():
		var beam: int = surface.beams[floori(float(i) / 3)]
		var box: AABB = out.get(beam, AABB(surface.points[i], Vector3.ZERO))
		out[beam] = box.expand(surface.points[i])
	return out


static func _without(surface: Dictionary, gone: Dictionary) -> Dictionary:
	var out := {"slot": surface.slot, "beams": PackedInt32Array()}
	out.merge(empty())
	for t: int in surface.beams.size():
		if gone.has(surface.beams[t]):
			continue
		out.beams.append(surface.beams[t])
		for key: String in empty():
			out[key].append_array(surface[key].slice(t * 3, t * 3 + 3))
	return out


static func _size(tall: float) -> float:
	for size: float in LEGS:
		if size >= tall:
			return size
	return LEGS.keys().max()


# Each surface as loose triangles, named after its material.
static func _surfaces(model: PackedScene) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var root := model.instantiate()
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = part.transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var normals: PackedVector3Array = Transform3D(part.transform.basis) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			var loose := {"slot": part.mesh.surface_get_material(s).resource_name,
				"points": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray()}
			for i in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
				loose.points.append(points[i])
				loose.normals.append(normals[i])
				loose.colors.append(Color(arrays[Mesh.ARRAY_COLOR][i], 1.0) if arrays[Mesh.ARRAY_COLOR] != null else Color.WHITE)
			_lay_grain(loose)
			out.append(loose)
	root.free()
	return out


# Finds each beam (triangles that share corners) and lays metres along its longest edge and across it.
static func _lay_grain(loose: Dictionary) -> void:
	var points: PackedVector3Array = loose.points
	var beam_of: Array[int] = []
	var at_corner := {}
	for i in points.size():
		var key := Vector3i((points[i] / WELD_M).round())
		if i % 3 == 0:
			beam_of.append(beam_of.size())
		var other: int = at_corner.get_or_add(key, i / 3)
		var a := _root(beam_of, i / 3)
		var b := _root(beam_of, other)
		beam_of[maxi(a, b)] = mini(a, b)
	var longest := {}
	for i in points.size():
		var beam := _root(beam_of, i / 3)
		var edge := points[i - 2 if i % 3 == 2 else i + 1] - points[i]
		if edge.length_squared() > (longest.get(beam, Vector3.ZERO) as Vector3).length_squared() * 1.0001:
			longest[beam] = edge
	var grains := PackedVector2Array()
	var lucks := PackedVector2Array()
	var alongs := PackedVector3Array()
	var acrosses := PackedVector3Array()
	for i in points.size():
		var beam := _root(beam_of, i / 3)
		var along: Vector3 = (longest[beam] as Vector3).normalized()
		var normal: Vector3 = loose.normals[i - i % 3]
		var ends := absf(normal.dot(along)) > END
		var across := (normal.cross(along) if not ends else normal.cross(Vector3.UP if absf(normal.y) < 0.7 else Vector3.RIGHT)).normalized()
		if ends:
			along = across.cross(normal).normalized()
		alongs.append(along)
		acrosses.append(across)
		grains.append(Vector2(points[i].dot(along), points[i].dot(across)))
		lucks.append(Vector2(fmod(beam * 0.618034 + 0.13, 1.0), 1.0 if ends else 0.0))
	loose["beams"] = PackedInt32Array(range(points.size() / 3).map(func(i: int) -> int: return _root(beam_of, i)))
	loose["grains"] = grains
	loose["lucks"] = lucks
	loose["alongs"] = alongs
	loose["acrosses"] = acrosses


static func _root(beam_of: Array[int], i: int) -> int:
	while beam_of[i] != i:
		i = beam_of[i]
	return i


# What lies on the plane's upper side. Each beam it goes through gets a face where it was cut.
static func _clipped(surface: Dictionary, plane: Plane) -> Dictionary:
	var out := {"slot": surface.slot, "beams": PackedInt32Array()}
	out.merge(empty())
	var cuts := {}
	for t: int in surface.beams.size():
		var beam: int = surface.beams[t]
		var kept: Array[Array] = []
		var edge := PackedVector3Array()
		for n in 3:
			var a := t * 3 + n
			var b := t * 3 + posmod(n + 1, 3)
			var over_a := plane.distance_to(surface.points[a])
			var over_b := plane.distance_to(surface.points[b])
			if over_a >= 0.0:
				kept.append([surface.points[a], surface.normals[a], surface.grains[a]])
			if (over_a >= 0.0) != (over_b >= 0.0):
				var share := over_a / (over_a - over_b)
				var at: Vector3 = surface.points[a].lerp(surface.points[b], share)
				kept.append([at, surface.normals[a], surface.grains[a].lerp(surface.grains[b], share)])
				edge.append(at)
		for n in range(1, kept.size() - 1):
			out.beams.append(beam)
			for corner: Array in [kept[0], kept[n], kept[n + 1]]:
				_corner(out, corner[0], corner[1], corner[2], surface.lucks[t * 3], surface.colors[t * 3])
		if edge.size() == 2:
			cuts.get_or_add(beam, {"edges": PackedVector3Array(), "luck": surface.lucks[t * 3].x, "color": surface.colors[t * 3]}).edges.append_array(edge)
	var across := plane.normal.cross(Vector3.UP if absf(plane.normal.y) < 0.7 else Vector3.RIGHT).normalized()
	var along := across.cross(plane.normal)
	for beam: int in cuts:
		var edges: PackedVector3Array = cuts[beam].edges
		var middle := Vector3.ZERO
		for p in edges:
			middle += p / edges.size()
		for i in range(0, edges.size(), 2):
			var ends: Array[Vector3] = [middle, edges[i], edges[i + 1]]
			if (ends[1] - middle).cross(ends[2] - middle).dot(-plane.normal) > 0.0:
				ends = [middle, edges[i + 1], edges[i]]
			out.beams.append(beam)
			for p: Vector3 in ends:
				_corner(out, p, -plane.normal, Vector2(p.dot(along), p.dot(across)), Vector2(cuts[beam].luck, 0.0), cuts[beam].color)
	return out


static func _corner(into: Dictionary, point: Vector3, normal: Vector3, grain: Vector2, luck: Vector2, color: Color) -> void:
	into.points.append(point)
	into.normals.append(normal)
	into.grains.append(grain)
	into.lucks.append(luck)
	into.colors.append(color)


# The cradle itself, and the beams that hold the walkway out beside it. Its short boards go: the walkway has its own.
static func _parted(surface: Dictionary) -> Array[Dictionary]:
	var reach := {}
	for i in surface.points.size():
		var beam: int = surface.beams[i / 3]
		var p: Vector3 = surface.points[i]
		var box: AABB = reach.get(beam, AABB(p, Vector3.ZERO))
		reach[beam] = box.expand(p)
	var out: Array[Dictionary] = [{"slot": surface.slot}, {"slot": surface.slot}]
	for part in out:
		part.merge(empty())
		part.merge({"alongs": PackedVector3Array(), "acrosses": PackedVector3Array()})
	for i in surface.points.size():
		var box: AABB = reach[surface.beams[i / 3]]
		var walks := box.position.x > OUTRIGGER_M and box.end.x > OUTRIGGER_M + 1.0
		var short := box.position.y > STUB_M.x and (box.end.y < STUB_M.y or box.position.x > POST[0] - 0.1 and box.size.z > 1.0)
		if walks and short:
			continue
		var into := out[1 if walks else 0]
		for key: String in ["points", "normals", "colors", "grains", "lucks", "alongs", "acrosses"]:
			into[key].append(surface[key][i])
	return out


# Takes off what stands above a low wall, and flattens what reaches through its top.
static func _cut(surface: Dictionary, walls: Vector2) -> Dictionary:
	var tops := [walls.x + OVER_RIM_M, walls.y + OVER_RIM_M]
	if minf(walls.x, walls.y) >= FULL_WALL_M:
		return surface
	var from: PackedVector3Array = surface.points
	var grains: PackedVector2Array = surface.grains
	var out := {"slot": surface.slot}
	out.merge(empty())
	for i in range(0, from.size(), 3):
		var side := 0 if from[i].x + from[i + 1].x + from[i + 2].x < 0.0 else 1
		var top: float = INF if walls[side] >= FULL_WALL_M else tops[side]
		if minf(minf(from[i].y, from[i + 1].y), from[i + 2].y) >= top:
			continue
		for k in range(i, i + 3):
			var lowered := minf(top - from[k].y, 0.0)
			out.points.append(from[k] + Vector3(0.0, lowered, 0.0))
			out.grains.append(grains[k] + Vector2(surface.alongs[k].y, surface.acrosses[k].y) * lowered)
			out.lucks.append(surface.lucks[k])
			out.normals.append(surface.normals[k])
			out.colors.append(surface.colors[k])
	return out


static func empty() -> Dictionary:
	return {"points": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(),
		"grains": PackedVector2Array(), "lucks": PackedVector2Array()}


# `wet`: how wet its left and its right side are. The shader reads it from the colour's alpha.
static func _add(by_slot: Dictionary, surface: Dictionary, frame: Transform3D, wet := Vector2.ZERO) -> void:
	if not by_slot.has(surface.slot):
		by_slot[surface.slot] = empty()
	var into: Dictionary = by_slot[surface.slot]
	into.points.append_array(frame * (surface.points as PackedVector3Array))
	into.normals.append_array(Transform3D(frame.basis) * (surface.normals as PackedVector3Array))
	if wet == Vector2.ZERO:
		into.colors.append_array(surface.colors)
	else:
		var points: PackedVector3Array = surface.points
		for i in points.size():
			var c: Color = surface.colors[i]
			into.colors.append(Color(c.r, c.g, c.b, 1.0 - (wet.x if points[i].x < 0.0 else wet.y)))
	into.grains.append_array(surface.grains)
	into.lucks.append_array(surface.lucks)
