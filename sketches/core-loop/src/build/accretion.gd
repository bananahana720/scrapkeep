extends Node3D

const BodyPixels := preload("res://src/core/body_pixels.gd")
const Parts := preload("res://src/build/parts.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Palette := preload("res://src/core/palette.gd")
const Synergies := preload("res://src/build/synergies.gd")
const TierMark := preload("res://src/build/tier_mark.gd")
const ModelVariants := preload("res://src/presentation/model_variants.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const PartShapes := preload("res://src/build/part_shapes.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")

signal stood_on_ring(piece: Node3D)

# Where the parts stand, the best seen first: degrees from the back to the right, and how far below the ring.
# The first three frame the pilot's window. The gaps are where the wheels and the arms' feet are.
const RING_PLACES := [
	Vector2(59.0, 0.0), Vector2(-59.0, 0.0), Vector2(0.0, 0.49),
	Vector2(36.0, 0.38), Vector2(-36.0, 0.38), Vector2(84.0, 0.0), Vector2(-84.0, 0.0),
	Vector2(62.0, 0.42), Vector2(-62.0, 0.42), Vector2(110.0, 0.0), Vector2(-110.0, 0.0),
	Vector2(95.0, 0.45), Vector2(-95.0, 0.45), Vector2(132.0, 0.0), Vector2(-132.0, 0.0),
	Vector2(121.0, 0.35), Vector2(-121.0, 0.35), Vector2(163.0, 0.0), Vector2(-163.0, 0.0),
	Vector2(150.0, 0.4), Vector2(-150.0, 0.4), Vector2(106.0, 0.65), Vector2(-106.0, 0.65), Vector2(76.0, 0.68), Vector2(-76.0, 0.68),
]
# In front of the ball a part stands farther out, or it would come through the wall behind the pilot.
const RING_FRONT := 1.12

const MAX_CHUNKS := 36
const CRAFTED_NODE := "CraftedHardware"
const SHAPE_NODE := "Shape"
# From the size on the hook to that on the ball.
const SHAPE_SIZE := 0.14
# Its foot goes into the shell, so that a round or thin one does not float.
const SHAPE_SUNK := 0.1
# A tall one is made smaller, or it reaches into the room of the weapon ring and its arch.
const SHAPE_TALLEST := 0.54
const SHAPE_ON_FOOT := 0.13
# On a shell that rolls, a part lies down flat to pass under the weapon ring, which stays level.
const FLAT := 0.08
const UNDER_RING := 0.92
const RING_ROOM := 0.15
const RISE_M := 0.14
const FOOT_UNDER_SHAPE := 0.7
# The first parts on a level ring are the ones a player reads a build by: larger, so that they break the ball's outline.
const LEAD_PIECES := 3
const LEAD_SIZE := 1.9
# They stand off the shell and lean out, so that the ball's own rim and arms do not cover them.
const LEAD_OUT := 1.14
const LEAD_LEAN := deg_to_rad(40.0)
# On the ring a shape leans out from the ball, and its face turns up to the camera behind it.
const RING_LEAN := deg_to_rad(24.0)
const RING_TIP := deg_to_rad(38.0)
const MAX_PIECES := 24
# The gun of the hand-built ball runs round on that ring, on one foot at each side and one in front: where each foot is,
# and how far from the middle it ends. A part steps out past a foot that comes near, whole within the first angle and
# not at all beyond the second. It never steps farther than ASIDE_MOST, or it would no longer belong to the ball.
const GUN_FEET: Array[Vector2] = [Vector2(PI / 2.0, 1.2), Vector2(-PI / 2.0, 1.2), Vector2(PI, 1.34)]
const ASIDE_NEAR := deg_to_rad(18.0)
const ASIDE_FAR := deg_to_rad(30.0)
const ASIDE_MOST := 0.42
const INNER_EDGE := "inner_edge"
const SLOPE_FREE := "slope_free"
# A slope under this one is level ground, and this near to the middle nothing touches it.
const LEVEL := 0.0005
const OFF_GROUND_M := 0.99
# The lean at which the lower row stands as high as the feet of the gun.
const RISEN := deg_to_rad(20.0)
const CHUNK_PER_ROOT_SCRAP := 2.2
const CHUNK_SEAT := 1.02
# On a hand-built ball the scrap lies on the rolling paint. Seated lower, the paint cuts it into dark splinters.
const CHUNK_SEAT_PROUD := 1.085
const POP_SCALE := 1.9
const POP_RATE := 12.0
const SHELL_PER_CLASS := 0.07
const FLING_SECONDS := 0.45
const LATTICE_SHELL_PER_CLASS := 0.045
const LATTICE_TWIST := 72.0 * PI / 180.0
const LATTICE_SEAT := 0.99

const RARITY_COLORS := {
	"common": Palette.COPPER,
	"rare": Palette.COBALT,
	"relic": Palette.AMBER,
	"evolved": Palette.ANCIENT,
}
const ICE := Color("c8f0ff")
const PART_GLB := "res://assets/models/item_parts/part_%s_tripo.glb"
const TAG_COLORS := {
	"frost": ICE, "arc": Palette.ARC, "kinetic": Palette.COPPER, "split": Palette.SAND,
	"spiral": Palette.AMBER, "chain": Palette.ARC, "anchor": Palette.VERDIGRIS,
	"speed": Palette.AMBER, "mass": Palette.RUST,
}

var _chunks: Array[MeshInstance3D] = []
var _pieces: Array[Node3D] = []
# What holds the weapon ring. The ring tilts with the ground, and the parts fold where it is.
var carrier: Node3D
var _weapon_ring: Node3D
var _piece_sizes: PackedFloat32Array = []
var _shown_parts: Array = []
var _held_back := {}
var _shown_synergies: Array = []
var _halos := {}
var _bearing: Node3D
var _chunk_mesh: Mesh
var _chunk_material: StandardMaterial3D
var _chunk_lined_material: Material
var _flung: Array[Dictionary] = []
var _shell_class := 1
var _shown_scale_class := -1
var _shown_scale_lattice := false
var lattice := false
# Radius and height of a level ring the parts stand on; zero while they ride the rolling shell.
var _ring := Vector2.ZERO
var _gun_turn := NAN
# How far the ring is turned against this node, which rolls.
var _level := Basis.IDENTITY
var _risen := 0.0
# How steep a slope may be before a part on a level ring meets it. Measured when a slope first asks for it.
var _slope_free := NAN
static var _layout := {}
static var _part_meshes := {}
static var _piece_materials := {}


static func reset_for_tests() -> void:
	_layout.clear()
	_part_meshes.clear()
	_piece_materials.clear()


func setup() -> void:
	name = "Accretion"
	set_notify_transform(true)
	_chunk_mesh = CraftedGear.chunk_mesh(0)
	_chunk_material = _build_chunk_material()
	if InkOutline.enabled:
		var probe := MeshInstance3D.new()
		probe.mesh = _chunk_mesh
		probe.material_override = _chunk_material
		if InkOutline.apply(probe, "pilot") > 0:
			_chunk_lined_material = probe.material_override
		probe.free()
	if InkOutline.enabled and _chunk_lined_material != null:
		for ci in CraftedGear.CHUNK_VARIANTS.size():
			InkOutline.hull(CraftedGear.chunk_mesh(ci))
	_seat_contacts()


static func _build_chunk_material() -> StandardMaterial3D:
	var mat := Palette.solid(Palette.ARC.lerp(Palette.RUST, 0.45), 0.16)
	mat.metallic = 0.34
	mat.roughness = 0.62
	mat.albedo_texture = Palette.painted_texture(128)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 3.0
	mat.vertex_color_use_as_albedo = true
	BodyPixels.mark(mat)
	return mat


static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var mat := _build_chunk_material()
	for idx in CraftedGear.CHUNK_VARIANTS.size():
		var chunk := MeshInstance3D.new()
		chunk.mesh = CraftedGear.chunk_mesh(idx)
		chunk.material_override = mat
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(chunk)
	ink(out)
	var std_common := _cached_piece_material("std:common", Palette.COPPER, 0.4, 0.60, 0.36)
	var std_rare := _cached_piece_material("std:rare", Palette.COBALT, 1.4, 0.60, 0.36)
	var part_mesh := CraftedGear.part_mesh("stat", "stat")
	for pmat: StandardMaterial3D in [std_common, std_rare, _tag_material(Palette.ARC)]:
		var crafted := MeshInstance3D.new()
		crafted.mesh = part_mesh
		crafted.material_override = pmat
		crafted.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(crafted)
	for rarity in ["rare", "relic"]:
		var foot := TierMark.foot(rarity, std_rare)
		if foot != null:
			out.append(foot)
	return out


# While a crowd fights, the scrap on the ball goes without its line.
static func plain_chunk() -> MeshInstance3D:
	var chunk := MeshInstance3D.new()
	chunk.mesh = CraftedGear.chunk_mesh(0)
	chunk.material_override = _build_chunk_material()
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return chunk


# The line round scrap on the ball. It goes on last, over whatever finish the scrap wears by then.
static func ink(views: Array[Node3D]) -> void:
	for view in views:
		InkOutline.apply(view, "pilot")


static func chunks_for(mass: float) -> int:
	return mini(MAX_CHUNKS, int(sqrt(maxf(0.0, mass)) * CHUNK_PER_ROOT_SCRAP))


static func shell_scale(heft_class: int, on_lattice := false) -> float:
	var per := LATTICE_SHELL_PER_CLASS if on_lattice else SHELL_PER_CLASS
	return 1.0 + per * float(maxi(1, heft_class) - 1)


func set_lattice(on: bool) -> void:
	lattice = on
	_fit_scale(_shell_class)
	for i in _chunks.size():
		var pt := chunk_point(i)
		_chunks[i].position = pt
		_chunks[i].basis = _facing(pt.normalized()) * Basis(Vector3.UP, float(i) * 1.3)


func chunk_point(index: int) -> Vector3:
	var dir := _slot(index, MAX_CHUNKS)
	if lattice:
		if absf(dir.y) < 0.46:
			var sy := 1.0 if dir.y >= 0.0 else -1.0
			dir = Vector3(dir.x, sy * 0.62, dir.z).normalized()
		if dir.y > 0.0 and absf(dir.z) < 0.58 and absf(dir.x) > 0.36:
			var sz := 1.0 if dir.z >= 0.0 else -1.0
			dir = Vector3(dir.x * 0.42, maxf(dir.y, 0.62), sz * 0.74).normalized()
		return lattice_snap(dir) * LATTICE_SEAT
	return dir * (CHUNK_SEAT if _ring == Vector2.ZERO else CHUNK_SEAT_PROUD)


static func lattice_layout() -> Dictionary:
	if not _layout.is_empty():
		return _layout
	var zr := 1.0 / sqrt(5.0)
	var rr := 2.0 / sqrt(5.0)
	var five: Array[Vector3] = [Vector3(0, 0, 1)]
	for k in 5:
		var a := LATTICE_TWIST + k * TAU / 5.0
		five.append(Vector3(rr * cos(a), rr * sin(a), zr))
	for k in 5:
		var a := LATTICE_TWIST + PI / 5.0 + k * TAU / 5.0
		five.append(Vector3(rr * cos(a), rr * sin(a), -zr))
	five.append(Vector3(0, 0, -1))
	var edge := INF
	for p in five.slice(1):
		edge = minf(edge, five[0].distance_to(p))
	var linked := {}
	for i in 12:
		for j in range(i + 1, 12):
			if absf(five[i].distance_to(five[j]) - edge) < 0.0001:
				linked[Vector2i(i, j)] = true
	var hubs: Array[Vector3] = []
	for p in five:
		hubs.append(Vector3(p.x, p.z, -p.y))
	var links: Array[Vector2i] = []
	for e: Vector2i in linked:
		for k in range(e.y + 1, 12):
			if linked.has(Vector2i(e.x, k)) and linked.has(Vector2i(e.y, k)):
				var f := hubs.size()
				hubs.append((hubs[e.x] + hubs[e.y] + hubs[k]).normalized())
				links.append_array([Vector2i(e.x, f), Vector2i(e.y, f), Vector2i(k, f)])
	_layout = {"hubs": hubs, "links": links}
	return _layout


static func lattice_snap(dir: Vector3) -> Vector3:
	var d := dir.normalized()
	var layout := lattice_layout()
	var hubs: Array[Vector3] = layout["hubs"]
	var best := hubs[0]
	for link: Vector2i in layout["links"]:
		var a := hubs[link.x]
		var b := hubs[link.y]
		var n := a.cross(b).normalized()
		var q := d - n * d.dot(n)
		var p := a if d.dot(a) > d.dot(b) else b
		if q.length_squared() > 0.000001:
			q = q.normalized()
			if a.cross(q).dot(n) >= 0.0 and q.cross(b).dot(n) >= 0.0:
				p = q
		if p.dot(d) > best.dot(d):
			best = p
	return best


func chunk_count() -> int:
	return _chunks.size()


func piece_count() -> int:
	return _pieces.size()


func pieces() -> Array[Node3D]:
	return _pieces


# For a ball with a level ring: its parts stand on the ring, left and right in turn. The scrap still rolls with the paint.
# Whoever asks for this calls hold_level() every frame.
func stand_on_ring(radius: float, height: float) -> void:
	var first := _ring == Vector2.ZERO
	_slope_free = NAN
	_ring = Vector2(radius, height)
	_fit_scale(_shell_class)
	for i in _pieces.size():
		if first:
			_pieces[i].scale = Vector3.ONE * _pieces[i].scale.x
			_pieces[i].set_meta(INNER_EDGE, null)  # the parts are drawn at another size here
			_pieces[i].set_meta(SLOPE_FREE, null)
			_enlarge(_pieces[i], i)
		stood_on_ring.emit(_pieces[i])
		_stand(_pieces[i], i)
	for i in _chunks.size():
		_chunks[i].position = chunk_point(i)
	_sync_chunk_materials(_is_horde_active())


func leave_ring() -> void:
	if _ring == Vector2.ZERO:
		return
	_ring = Vector2.ZERO
	_fit_scale(_shell_class)
	for i in _chunks.size():
		_chunks[i].position = chunk_point(i)
	if not _shown_parts.is_empty():
		var parts := _shown_parts.duplicate()
		_shown_parts.clear()
		_rebuild_pieces(parts)
		for p in _pieces:
			if is_instance_valid(p):
				p.scale = Vector3.ONE
		_show_worn()
	_sync_chunk_materials(_is_horde_active())


func refresh_materials() -> void:
	_sync_chunk_materials(_is_horde_active())


# This node rolls with the shell. The parts turn back by the same amount. `ground` points straight up from the ground
# the ball touches: the ring clears a slope long before the lowest parts do, so they lean on by what they still need.
func hold_level(level: Basis, gun_turn := NAN, ground := Vector3.UP) -> void:
	var ring := level.orthonormalized()
	var lean := _lean(ring.inverse() * ground)
	_risen = smoothstep(0.0, RISEN, lean.y.angle_to(Vector3.UP))
	_level = global_basis.orthonormalized().inverse() * ring * lean
	_gun_turn = gun_turn
	for i in _pieces.size():
		_stand(_pieces[i], i)


# By the steepness alone, whichever way the slope faces: so the parts never jump while the ball turns on it.
func _lean(face: Vector3) -> Basis:
	var slope := Vector3.UP.angle_to(face)
	var over := Vector3.UP.cross(face)
	if over.length() < LEVEL or _pieces.is_empty():
		return Basis.IDENTITY
	if is_nan(_slope_free):
		_slope_free = PI
		for i in _pieces.size():
			_slope_free = minf(_slope_free, _free_of(_pieces[i], i))
	return Basis(over.normalized(), maxf(0.0, slope - _slope_free))


# A point beyond the ball's own size meets the ground before the slope is square under it. The part counts at home and
# at its farthest from the middle, where it makes room for the gun. Measured once for each part.
func _free_of(part: Node3D, index: int) -> float:
	if not part.has_meta(SLOPE_FREE):
		var free := PI
		var beside_foot := deg_to_rad(RING_PLACES[index].x) - GUN_FEET[-1].x
		for at: Transform3D in [_place(part, index, NAN, 0.0), _place(part, index, beside_foot, 1.0)]:
			for view: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
				for point in at * _in_part(part, view) * view.mesh.get_faces():
					var far := point.length()
					if far > OFF_GROUND_M:
						free = minf(free, Vector3.DOWN.angle_to(point) - acos(OFF_GROUND_M / far))
		part.set_meta(SLOPE_FREE, maxf(free, 0.0))
	return part.get_meta(SLOPE_FREE)


# How far out a part at this bearing steps for a gun turned this far, if its inner edge is this far from the middle.
static func step_aside(turn: float, inner: float, gun_turn: float) -> float:
	var step := 0.0
	if is_finite(gun_turn):
		for foot in GUN_FEET:
			var near := 1.0 - smoothstep(ASIDE_NEAR, ASIDE_FAR, absf(angle_difference(turn, gun_turn + foot.x)))
			step = maxf(step, clampf(foot.y - inner, 0.0, ASIDE_MOST) * near)
	return step


# From the middle of a part to its edge on the ball's side, by the boxes of its shapes. Measured once for each part.
static func _inner_edge(part: Node3D, facing: Basis, out: Vector3) -> float:
	if not part.has_meta(INNER_EDGE):
		var edge := 0.0
		for view: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			var box := _box_in(part, view)
			for i in 8:
				edge = minf(edge, (facing * box.get_endpoint(i)).dot(out))
		part.set_meta(INNER_EDGE, edge)
	return part.get_meta(INNER_EDGE)


static func _enlarge(view: Node3D, index: int) -> void:
	var shape := view.get_node_or_null(SHAPE_NODE) as Node3D
	if shape != null and view.get_children().any(func(child: Node) -> bool: return String(child.name).begins_with("Foot_")):
		shape.position.y -= SHAPE_ON_FOOT  # the hand-built ball takes the foot away
	if shape != null and index < LEAD_PIECES:
		shape.transform = shape.transform.scaled(Vector3.ONE * LEAD_SIZE)


func _stand(piece: Node3D, index: int) -> void:
	var at := _place(piece, index, _gun_turn, _risen, piece.scale.x)
	piece.position = _level * at.origin
	piece.basis = (_level * at.basis).scaled(piece.scale)


# Where a part stands on a level ring, at its full size. The lower row hangs under the feet of the gun and steps out of
# their way only as far as a slope has `risen` it to them.
func _place(part: Node3D, index: int, gun_turn: float, risen: float, size := 1.0) -> Transform3D:
	var place: Vector2 = RING_PLACES[index % RING_PLACES.size()]
	var turn := deg_to_rad(place.x)
	var out := Vector3(sin(turn), 0.0, cos(turn))
	var lead := index < LEAD_PIECES
	var stretch := (RING_FRONT if out.z < 0.0 else (LEAD_OUT if lead else 1.0)) * sqrt(1.0 - place.y * place.y * 0.8)
	var facing := _facing(out) if part.get_node_or_null(SHAPE_NODE) == null else _shown_to_camera(turn, LEAD_LEAN if lead else RING_LEAN)
	var from_middle := _ring.x * stretch
	var steps := 1.0 if lead or place.y == 0.0 else risen
	if is_finite(gun_turn) and steps > 0.0:
		from_middle += step_aside(turn, from_middle + _inner_edge(part, facing, out) * size, gun_turn) * steps
	return Transform3D(facing, out * from_middle + Vector3.UP * (_ring.y - place.y))


# Upright as it hung on the hook, whichever side of the ball it is on.
static func _shown_to_camera(turn: float, lean: float) -> Basis:
	return Basis(Vector3.RIGHT, -RING_TIP) * Basis(Vector3.BACK, -sin(turn) * lean) * Basis(Vector3.UP, PI)


# A hand-built ball keeps its size, so nothing on it moves out with the weight.
func _fit_scale(heft_class: int) -> void:
	scale = Vector3.ONE * (shell_scale(heft_class, lattice) if _ring == Vector2.ZERO else 1.0)


func halo_visible(synergy_id: String) -> bool:
	return _halos.has(synergy_id) and (_halos[synergy_id] as Node3D).visible


func shell_class() -> int:
	return _shell_class


var _horde_cached := false
var _horde_cache_tick := -1


func _is_horde_active() -> bool:
	var tick := Engine.get_physics_frames()
	if tick == _horde_cache_tick:
		return _horde_cached
	_horde_cache_tick = tick
	var root_node = get_tree().root if is_inside_tree() else null
	_horde_cached = root_node != null and bool(root_node.get_meta("horde_active", false))
	return _horde_cached


# True while the parts stand on the level ring of a hand-built ball.
func on_ring() -> bool:
	return _ring != Vector2.ZERO


# A hand-built ball has no ink anywhere, so its scrap has none either.
func _inked() -> bool:
	return InkOutline.enabled and not on_ring() and not _is_horde_active()


func _sync_chunk_materials(horde: bool) -> void:
	if InkOutline.enabled and _chunk_lined_material != null:
		var plain := not _inked()
		var finish: Material = _chunk_material if plain else _chunk_lined_material
		for i in _chunks.size():
			var chunk := _chunks[i]
			if not is_instance_valid(chunk) or chunk.layers == 0:
				continue
			var want_mat := InkOutline.rider_material(chunk, finish, not plain)
			if chunk.material_override != want_mat:
				var base_mesh := CraftedGear.chunk_mesh(i)
				if plain:
					chunk.mesh = base_mesh
				else:
					var hulled := InkOutline.hull(base_mesh)
					chunk.mesh = hulled if hulled != null else base_mesh
				chunk.material_override = want_mat
	for piece in _pieces:
		if not is_instance_valid(piece):
			continue
		for sub in piece.get_children():
			if sub is Node3D and sub.name == "Foot":
				(sub as Node3D).visible = not horde
			elif horde and sub is MeshInstance3D:
				var mi := sub as MeshInstance3D
				if not mi.get_meta("no_ink", false):
					mi.set_meta("no_ink", true)
				if mi.material_override != null:
					mi.material_override = InkOutline.strip(mi.material_override)


# How far what the ball wears stands out from its middle, in metres.
func reach() -> float:
	var out := 0.0
	var home := global_transform.affine_inverse()
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var box := (home * mesh.global_transform) * mesh.get_aabb()
		var middle := box.get_center()
		var tip := middle.abs() + box.size * 0.5
		out = maxf(out, maxf(middle.length() + middle.normalized().abs().dot(box.size * 0.5), tip[tip.max_axis_index()]))
	return out * scale.x


func show_build(mass: float, parts: Array, synergies: Array, heft_class := 1) -> void:
	var horde := _is_horde_active()
	_sync_chunk_materials(horde)
	_shell_class = heft_class
	if heft_class != _shown_scale_class or lattice != _shown_scale_lattice:
		_shown_scale_class = heft_class
		_shown_scale_lattice = lattice
		_fit_scale(heft_class)
	var want := mini(chunks_for(mass), 6) if horde else chunks_for(mass)
	while _chunks.size() > want:
		_chunks.pop_back().queue_free()
	var parts_changed: bool = parts.size() != _shown_parts.size() or parts != _shown_parts
	if _chunks.size() < want or parts_changed:
		set_process(true)
	var chunk_cap := want
	if _is_horde_active():
		chunk_cap = mini(want, _chunks.size() + 1)
	while _chunks.size() < chunk_cap:
		_add_chunk(_chunks.size())
	if parts_changed:
		_rebuild_pieces(parts)
		_show_worn()
	if _bearing == null or synergies != _shown_synergies:
		_seat_contacts()
		_shown_synergies = synergies.duplicate()
		var seated := false
		for key in _halos:
			var halo: Node3D = _halos[key]
			halo.visible = key in synergies
			seated = seated or halo.visible
		_bearing.visible = seated


func fling(count: int, at: Vector3, fx_parent: Node3D) -> void:
	var lined := _inked() and _chunk_lined_material != null
	for i in mini(count, _chunks.size()):
		var chunk: MeshInstance3D = _chunks.pop_back()
		var from := chunk.global_position
		# Only attached scrap should be cut open toward the camera.
		if chunk.layers != 0:
			chunk.material_override = _chunk_lined_material if lined else _chunk_material
		chunk.reparent(fx_parent)
		_flung.append({"node": chunk, "from": from, "to": at, "t": 0.0})
	if not _flung.is_empty():
		set_process(true)


func flung_count() -> int:
	return _flung.size()


static func _slot(index: int, count: int, phase := 0.0) -> Vector3:
	var y := 1.0 - (float(index) + 0.5) / float(count) * 2.0
	var r := sqrt(maxf(0.0, 1.0 - y * y))
	var angle := float(index) * 2.39996 + phase
	return Vector3(cos(angle) * r, y, sin(angle) * r)


func _add_chunk(index: int) -> void:
	var chunk := MeshInstance3D.new()
	var base_mesh := CraftedGear.chunk_mesh(index)
	if _inked() and _chunk_lined_material != null:
		var hulled := InkOutline.hull(base_mesh)
		chunk.mesh = hulled if hulled != null else base_mesh
		chunk.material_override = _chunk_lined_material
	else:
		chunk.mesh = base_mesh
		chunk.material_override = _chunk_material
		if _inked():
			InkOutline.apply(chunk, "pilot")
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pt := chunk_point(index)
	chunk.position = pt
	chunk.basis = _facing(pt.normalized()) * Basis(Vector3.UP, float(index) * 1.3)
	chunk.scale = Vector3.ONE * POP_SCALE
	add_child(chunk)
	_chunks.append(chunk)


func _rebuild_pieces(parts: Array) -> void:
	var shown := mini(parts.size(), MAX_PIECES)
	var start_idx := 0
	var keep_existing := not _pieces.is_empty() and _pieces.size() <= shown
	if keep_existing:
		for i in _pieces.size():
			if i >= _shown_parts.size() or parts[i] != _shown_parts[i] or not is_instance_valid(_pieces[i]):
				keep_existing = false
				break
	if keep_existing:
		start_idx = _pieces.size()
		if start_idx > 0 and start_idx < shown:
			_pieces[start_idx - 1].scale = Vector3.ONE
	else:
		for piece in _pieces:
			if is_instance_valid(piece):
				if piece.get_parent() != null:
					piece.get_parent().remove_child(piece)
				piece.queue_free()
		_pieces.clear()
		_piece_sizes.clear()
	_shown_parts = parts.duplicate()
	_slope_free = NAN
	if start_idx >= shown:
		return
	var chunk_dirs: Array[Vector3] = []
	for chunk in _chunks:
		if is_instance_valid(chunk) and chunk.position.length_squared() > 0.0001:
			chunk_dirs.append(chunk.position.normalized())
	var piece_dirs: Array[Vector3] = []
	for i in start_idx:
		var pos := _pieces[i].position
		piece_dirs.append(pos.normalized() if pos.length_squared() > 0.0001 else Vector3.UP)
	var horde_now := _is_horde_active()
	var build_to := mini(shown, start_idx + 2) if horde_now else shown
	for i in range(start_idx, build_to):
		_append_piece(i, parts[i], chunk_dirs, piece_dirs, shown, horde_now)
	if build_to < shown:
		set_process(true)


func _append_piece(index: int, part_id: String, chunk_dirs: Array[Vector3], piece_dirs: Array[Vector3], shown: int, horde_now: bool) -> void:
	var piece := piece(part_id)
	for mesh: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if horde_now:
			mesh.set_meta("no_ink", true)
			if mesh.name == "Foot":
				mesh.visible = false
	var dir := _clear_piece_dir(index, chunk_dirs, piece_dirs)
	piece_dirs.append(dir)
	piece.position = dir * LATTICE_SEAT
	piece.basis = _facing(dir)
	if index == shown - 1:
		piece.scale = Vector3.ONE * POP_SCALE
	if _ring != Vector2.ZERO:
		_enlarge(piece, index)
	add_child(piece)
	if _ring != Vector2.ZERO:
		stood_on_ring.emit(piece)
		_stand(piece, index)  # last: it measures the piece at the size it is drawn
	_pieces.append(piece)
	_slope_free = NAN
	var _added := _piece_sizes.append(_half_width(piece))


# The box of a view as its part sees it. The part need not be in the tree yet.
static func _box_in(of: Node3D, view: MeshInstance3D) -> AABB:
	return _in_part(of, view) * view.mesh.get_aabb()


static func _in_part(of: Node3D, view: MeshInstance3D) -> Transform3D:
	var at := view.transform
	var up := view.get_parent() as Node3D
	while up != of:
		at = up.transform * at
		up = up.get_parent() as Node3D
	return at


static func _half_width(of: Node3D) -> float:
	var out := 0.0
	for view: MeshInstance3D in of.find_children("*", "MeshInstance3D", true, false):
		var box := _box_in(of, view)
		out = maxf(out, Vector2(maxf(absf(box.position.x), absf(box.end.x)), maxf(absf(box.position.z), absf(box.end.z))).length())
	return out


# How far a part stands up: 1 away from the weapon ring, 0 under it. `rise` is the height of its place over the ring.
static func standing(rise: float, half_width: float) -> float:
	var clear := absf(rise) - half_width * sqrt(maxf(0.0, 1.0 - rise * rise)) - RING_ROOM
	return smoothstep(0.0, RISE_M, clear)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _ring == Vector2.ZERO and not _pieces.is_empty():
		_pass_ring()


func _pass_ring() -> void:
	if carrier != null and not is_instance_valid(_weapon_ring):
		_weapon_ring = carrier.find_child("WeaponRing", true, false) as Node3D
	var ring_up := _weapon_ring.global_basis.y if _weapon_ring != null and _weapon_ring.is_inside_tree() else Vector3.UP
	var up := (global_basis.inverse() * ring_up).normalized()
	for i in _pieces.size():
		var part := _pieces[i]
		var wide := part.scale.x
		var out := part.position.normalized()
		var stands := standing(up.dot(out), _piece_sizes[i] * wide * scale.x)
		part.position = out * lerpf(UNDER_RING / scale.x, LATTICE_SEAT, stands)
		part.scale = Vector3(wide, wide * lerpf(FLAT, 1.0, stands), wide)


# Keeps the newest piece of a part off the ball while the part still flies to it. Every call is followed by one put_on().
func hold_back(part_id: String) -> void:
	_held_back[part_id] = int(_held_back.get(part_id, 0)) + 1


func put_on(part_id: String, pop: bool) -> void:
	_held_back[part_id] = int(_held_back.get(part_id, 0)) - 1
	if _held_back[part_id] <= 0:
		_held_back.erase(part_id)
	_show_worn(pop)


# The newest piece of a part on the ball, or null.
func piece_of(part_id: String) -> Node3D:
	for i in range(_pieces.size() - 1, -1, -1):
		if String(_shown_parts[i]) == part_id and is_instance_valid(_pieces[i]):
			return _pieces[i]
	return null


func _show_worn(pop := false) -> void:
	var held := _held_back.duplicate()
	for i in range(_shown_parts.size() - 1, -1, -1):
		var part_id := String(_shown_parts[i])
		var waits: bool = held.get(part_id, 0) > 0
		if waits:
			held[part_id] -= 1
		if i >= _pieces.size() or not is_instance_valid(_pieces[i]):
			continue
		if pop and not waits and not _pieces[i].visible:
			_pieces[i].scale = Vector3.ONE * POP_SCALE
			set_process(true)
		_pieces[i].visible = not waits


static func _clear_piece_dir(index: int, chunk_dirs: Array[Vector3], piece_dirs: Array[Vector3]) -> Vector3:
	const CANDIDATES := 144
	var best := Vector3(0.0, 0.80, 0.60).normalized()
	var best_score := 99.0
	for step in CANDIDATES:
		var t := (float(step) + 0.5) / float(CANDIDATES)
		var y := lerpf(0.92, 0.64, t / 0.65) if t < 0.65 else lerpf(-0.64, -0.90, (t - 0.65) / 0.35)
		var r := sqrt(maxf(0.0, 1.0 - y * y))
		var ang := float(step) * 2.39996 + 1.1 + float(index) * 0.37
		var cand := Vector3(cos(ang) * r, y, sin(ang) * r).normalized()
		if cand.y > 0.0 and absf(cand.x) > 0.36:
			continue
		if cand.y < 0.0 and cand.z < -0.28 and cand.y > -0.78:
			continue
		var chunk_dot := -1.0
		for occ in chunk_dirs:
			chunk_dot = maxf(chunk_dot, cand.dot(occ))
		var piece_dot := -1.0
		for p in piece_dirs:
			piece_dot = maxf(piece_dot, cand.dot(p))
		var score := maxf(chunk_dot, piece_dot * 1.18)
		if score < best_score:
			best_score = score
			best = cand
	return best


static func _facing(dir: Vector3) -> Basis:
	var up := dir.normalized()
	var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	side = (side - up * side.dot(up)).normalized()
	return Basis(side, up, side.cross(up))


static func _cached_piece_material(key: String, color: Color, glow: float, roughness: float, metallic: float) -> StandardMaterial3D:
	if _piece_materials.has(key):
		return _piece_materials[key]
	var mat := Palette.solid(color, glow)
	mat.metallic = metallic
	mat.roughness = roughness
	mat.vertex_color_use_as_albedo = true
	_piece_materials[key] = mat
	return mat


static func _tag_material(finish: Color) -> StandardMaterial3D:
	return _cached_piece_material("tag:" + finish.to_html(), finish, 0.19, 0.44, 0.45)


static func piece(part_id: String) -> Node3D:
	var d: Resource = Parts.def(part_id)
	var family: String = d.family if d != null else "stat"
	var rarity: String = ItemGen.resolve_rarity(d.rarity) if d != null else ""
	if rarity == "":
		rarity = "common"
	var color: Color = RARITY_COLORS.get(rarity, Palette.COPPER)
	var mat := _cached_piece_material("std:" + rarity, color, 1.4 if rarity != "common" else 0.4, 0.60, 0.36)
	var root := Node3D.new()
	root.name = "Part_" + part_id
	var own := _own_shape(part_id, mat)
	if own != null:
		root.add_child(own)
		var own_foot := TierMark.foot(rarity, mat)
		if own_foot != null:
			root.add_child(own_foot)
		BodyPixels.mark_all(root)
		return root
	var shape := PartShapes.own_mesh(part_id)
	if shape != null:
		root.add_child(_worn_shape(shape))
		var shape_foot := TierMark.foot(rarity, mat)
		if shape_foot != null:
			shape_foot.scale = Vector3.ONE * FOOT_UNDER_SHAPE
			root.add_child(shape_foot)
			(root.get_node(SHAPE_NODE) as Node3D).position.y += SHAPE_ON_FOOT
		BodyPixels.mark_all(root)
		return root
	var crafted := MeshInstance3D.new()
	crafted.name = CRAFTED_NODE
	crafted.mesh = CraftedGear.part_mesh(part_id, family)
	crafted.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var finish := Color.WHITE
	if d != null and not d.tags.is_empty():
		finish = TAG_COLORS.get(d.tags[0], Color.WHITE)
	crafted.set_surface_override_material(0, _tag_material(finish))
	root.add_child(crafted)
	var foot := TierMark.foot(rarity, mat)
	if foot != null:
		root.add_child(foot)
	BodyPixels.mark_all(root)
	return root


# The same thing that hung on the hook, its face to the camera behind the ball.
static func _worn_shape(mesh: Mesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = SHAPE_NODE
	view.mesh = mesh
	view.set_surface_override_material(0, WornPaint.on_ball())
	view.set_meta("no_ink", true)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := mesh.get_aabb()
	var size := minf(SHAPE_SIZE, SHAPE_TALLEST / maxf(box.size.y, 0.001))
	view.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * size), Vector3.UP * (-box.position.y * size - SHAPE_SUNK))
	return view


static func warm_part_mesh(part_id: String) -> void:
	var _mesh := PartShapes.own_mesh(part_id)
	var own := _own_shape(part_id, Palette.solid(Palette.COPPER))
	if own != null:
		own.free()


static func _own_shape(part_id: String, mat: Material) -> MeshInstance3D:
	var path := ModelVariants.only(PART_GLB % part_id)
	if path == "":
		return null
	if not _part_meshes.has(path):
		var packed := load(path) as PackedScene
		var mesh: Mesh = null
		if packed != null:
			var scene := packed.instantiate()
			var found := scene.find_children("*", "MeshInstance3D", true, false)
			mesh = (found[0] as MeshInstance3D).mesh if found.size() == 1 else null
			scene.free()
		if mesh == null:
			push_error("accretion: %s must load and hold one mesh" % path)
		_part_meshes[path] = mesh
	if _part_meshes[path] == null:
		return null
	var shape := MeshInstance3D.new()
	shape.name = "Own"
	shape.mesh = _part_meshes[path]
	shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in shape.mesh.get_surface_count():
		var base := shape.mesh.surface_get_material(i)
		if shape.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
			if base == null or base is BaseMaterial3D:
				var paint := base.duplicate() as BaseMaterial3D if base != null else StandardMaterial3D.new()
				paint.vertex_color_use_as_albedo = true
				shape.set_surface_override_material(i, paint)
		elif _bare_surface(base):
			if shape.mesh.get_surface_count() == 1:
				shape.material_override = mat
			else:
				shape.set_surface_override_material(i, mat)
	return shape


# Godot supplies an unnamed white material for GLBs exported without a material slot.
static func _bare_surface(base: Material) -> bool:
	if base == null:
		return true
	if not base is StandardMaterial3D or not base.resource_name.is_empty() or base.albedo_color != Color.WHITE \
			or base.emission_enabled or base.metallic != 0.0 or base.roughness != 1.0:
		return false
	for slot in BaseMaterial3D.TEXTURE_MAX:
		if base.get_texture(slot) != null:
			return false
	return true


func _seat_contacts() -> void:
	if _bearing != null:
		return
	_bearing = Node3D.new()
	_bearing.name = "Halo_Bearing"
	_bearing.rotation.x = 0.28
	_bearing.visible = false
	add_child(_bearing)
	var band := MeshInstance3D.new()
	band.mesh = CraftedGear.synergy_ring_mesh(1.104, 1.14, 48)
	band.material_override = Palette.solid(Palette.BRASS, 0.0, false)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bearing.add_child(band)
	var finish := Palette.solid(Color.WHITE, 0.0, false)
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.52
	finish.metallic = 0.3
	var rows := Synergies.ROWS
	for key in rows:
		var tag: String = rows[key]["tags"][0]
		var teeth := 3 if tag in ["arc", "chain", "speed"] else 2 if tag in ["frost", "anchor", "split"] else 1
		var socket := Node3D.new()
		socket.name = "Halo_" + key
		socket.rotation.y = TAU * _halos.size() / rows.size()
		socket.visible = false
		_bearing.add_child(socket)
		_halos[key] = socket
		var contact := MeshInstance3D.new()
		contact.mesh = CraftedGear.synergy_contact_mesh(TAG_COLORS.get(tag, Palette.SAND), teeth)
		contact.material_override = finish
		contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		socket.add_child(contact)


func _process(delta: float) -> void:
	var i := _flung.size() - 1
	while i >= 0:
		var fx: Dictionary = _flung[i]
		fx["t"] += delta / FLING_SECONDS
		var node = fx["node"]
		if fx["t"] >= 1.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_flung.remove_at(i)
		else:
			var t: float = fx["t"]
			node.global_position = (fx["from"] as Vector3).lerp(fx["to"], t) + Vector3.UP * 4.0 * t * (1.0 - t)
		i -= 1
	var shown_want := mini(_shown_parts.size(), MAX_PIECES)
	if _pieces.size() < shown_want:
		var chunk_dirs: Array[Vector3] = []
		for chunk in _chunks:
			if is_instance_valid(chunk) and chunk.position.length_squared() > 0.0001:
				chunk_dirs.append(chunk.position.normalized())
		var piece_dirs: Array[Vector3] = []
		for p in _pieces:
			if is_instance_valid(p) and p.position.length_squared() > 0.0001:
				piece_dirs.append(p.position.normalized())
		var horde_now := _is_horde_active()
		var step_end := mini(shown_want, _pieces.size() + (2 if horde_now else shown_want))
		for idx in range(_pieces.size(), step_end):
			_append_piece(idx, String(_shown_parts[idx]), chunk_dirs, piece_dirs, shown_want, horde_now)
		_show_worn()
	var settle := minf(1.0, POP_RATE * delta)
	var settling := _pieces.size() < shown_want
	for chunk in _chunks:
		if chunk.scale.x > 1.001:
			chunk.scale = chunk.scale.lerp(Vector3.ONE, settle)
			settling = settling or chunk.scale.x > 1.001
	for piece in _pieces:
		if piece.scale.x > 1.001:
			piece.scale = Vector3.ONE * lerpf(piece.scale.x, 1.0, settle)
			settling = settling or piece.scale.x > 1.001
	if _ring == Vector2.ZERO and not _pieces.is_empty():
		_pass_ring()
	if _flung.is_empty() and not settling:
		set_process(false)
