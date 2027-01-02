extends RefCounted
# Nothing loose, burst or thrown is drawn nearer to the lens than its own size: a plate that flies along before the lens
# would be all there is in the picture. The paint ends where a machine's starts to thin (WornPaint.LENS_FADE),
# only for a large piece further off. The paint does it alone, so nothing is stepped and nothing pops.
# It never reaches the ball: a piece beside or behind the ball is whole, however near the lens has come.
# Only the drawing changes: what flies, hits and lies does so as ever.

const WornPaint := preload("res://src/core/worn_paint.gd")
# Gone nearer than the first figure, whole beyond the second, in metres.
const LENS_FADE := WornPaint.LENS_FADE
# As good as a clean cut: a broad side that stands in a deeper band is a sheet of dots.
const BAND_M := 0.05
# Glass and sparks are see-through and fade without dots, so they may take their time.
const SOFT_M := 1.75
# On a shader that blends, for it cannot be asked.
const BLENDS := &"blends"
# Whole at the latest this far on the lens side of the ball.
const BEFORE_BALL_M := 1.5
# Pieces of nearly one size share a paint, and the lens has to move this much before the paints follow it.
const STEP_M := 0.5
const LENS_STEP_M := 0.25
const A_PICTURE := 40
# A larger one is a building.
const LARGEST_M := 7.0
const FIELD := &"lens_fade"
# All that wears such a paint as a piece.
const PIECES := &"loose_piece"
# What a paint stands at that can thin, on all that is not loose.
const WHOLE := Vector2(-1.0, 0.0)
# Paints that are mixed at every break would pile up here. The oldest goes first.
const KEPT := 256

# By the paint and how much further off it thins: [the paint, its thinning copy].
static var _copies: Dictionary[Vector2i, Array] = {}
# Every paint that thins here, by its id: [the paint, where it would be whole if the ball were far off, where it is now,
# whether it is worn as long as the game runs].
static var _thins: Dictionary[int, Array] = {}
static var _most := INF
static var _refused := {}
# The same rows in a list, how many of them have yet to follow the lens, and the last one that did.
static var _rows: Array = []
static var _behind := 0
static var _next := 0


static func reset_for_tests() -> void:
	_copies.clear()
	_most = INF
	# A paint worn as long as the game runs stays with its owner, who tells of it only once.
	for id in _thins.keys():
		var row: Array = _thins[id]
		if row[3]:
			row[2] = row[1]
			_thin(row[0], row[1])
		else:
			_thins.erase(id)
	_refused.clear()
	_rows = []
	_behind = 0
	_next = 0


# Once a picture: how far the ball is from the lens. INF when there is none in it. So many paints follow in one picture,
# the others in the next ones.
static func look(ball_m: float) -> void:
	var most := maxf(floorf((ball_m - BEFORE_BALL_M) / LENS_STEP_M) * LENS_STEP_M, LENS_STEP_M) if is_finite(ball_m) else INF
	if most != _most:
		_most = most
		_behind = _thins.size()
	if _behind == 0:
		return
	if _rows.size() != _thins.size():
		_rows = _thins.values()
	# Always on from where the last picture stopped, so that none is left out while the lens keeps moving.
	for i in mini(A_PICTURE, _behind):
		_next = (_next + 1) % _rows.size()
		var row: Array = _rows[_next]
		var whole := minf(row[1], most)
		if row[2] != whole:
			row[2] = whole
			_thin(row[0], whole)
	_behind = maxi(_behind - A_PICTURE, 0)


# The shaders of loose pieces that cannot thin: they lack loose_fade.gdshaderinc or their paint does not set FIELD.
static func refused() -> Array:
	return _refused.keys()


# How many paints were copied so far.
static func made() -> int:
	return _copies.size()


# How much further off than a machine's a piece of this size starts to thin.
static func clearance(size: float) -> float:
	return ceilf(clampf(size - LENS_FADE.x, 0.0, LARGEST_M - LENS_FADE.x) / STEP_M) * STEP_M


# For all that flies as one piece.
static func wear(piece: Node3D, size := 0.0) -> void:
	_dress(piece, size)
	piece.add_to_group(PIECES)


static func _dress(piece: Node3D, size: float) -> void:
	var views := views_of(piece)
	var more := clearance(size if size > 0.0 else size_of(piece, views))
	for view: GeometryInstance3D in views:
		wear_view(view, more + LENS_FADE.x)


# For one view alone, without what hangs on it.
static func wear_view(view: GeometryInstance3D, size: float) -> void:
	var more := clearance(size)
	if view.material_override != null:
		view.material_override = of(view.material_override, more)
	elif view is MeshInstance3D and view.mesh != null:
		for i in view.mesh.get_surface_count():
			view.set_surface_override_material(i, of(view.get_active_material(i), more))
	elif view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.mesh != null and view.multimesh.mesh.get_surface_count() == 1:
		view.material_override = of(view.multimesh.mesh.surface_get_material(0), more)


# What a break leaves behind and the lens can pass through. It lies still, so it ends where a machine starts to thin and not by
# its own size.
static func wear_left(left: Node3D) -> void:
	for view: GeometryInstance3D in views_of(left):
		wear_view(view, LENS_FADE.x)


# While a stage is built: the paint this piece will wear once it is loose. A hidden twin stands in `parent`, so that the
# engine makes the paint ready now and not in the middle of a fight. With a `size` it thins by that and not by its own.
static func prepare(piece: Node3D, parent: Node3D, size := 0.0) -> void:
	var views := views_of(piece)
	if size <= 0.0:
		size = size_of(piece, views)
	for view: GeometryInstance3D in views:
		if not view is MeshInstance3D or view.mesh == null:
			continue
		var had := _copies.size()
		var twin := MeshInstance3D.new()
		twin.mesh = view.mesh
		twin.material_override = view.material_override
		for i in view.get_surface_override_material_count():
			twin.set_surface_override_material(i, view.get_surface_override_material(i))
		_dress(twin, size)
		if _copies.size() == had:
			twin.free()
			continue
		twin.name = "LooseTwin"
		twin.visible = false
		parent.add_child(twin)


# The longest side of all of it together, as it is drawn. Of many of one kind it is one of them.
static func size_of(piece: Node3D, views: Array) -> float:
	var all := AABB()
	for view: GeometryInstance3D in views:
		var mesh: Mesh = null
		if view is MeshInstance3D:
			mesh = view.mesh
		elif view is MultiMeshInstance3D and view.multimesh != null:
			mesh = view.multimesh.mesh
		if mesh != null:
			var at := Transform3D.IDENTITY
			var up: Node = view
			while up != piece and up is Node3D:
				at = up.transform * at
				up = up.get_parent()
			var box: AABB = at * mesh.get_aabb()
			all = all.merge(box) if all.has_surface() else box
	var grown := piece.global_basis.get_scale() if piece.is_inside_tree() else piece.basis.get_scale()
	var sides := (all.size * grown).abs()
	return sides[sides.max_axis_index()]


# This paint, thinning that much further off. One that cannot thin comes back as it is.
static func of(paint: Material, more := 0.0) -> Material:
	if paint == null or _thins.has(paint.get_instance_id()):
		return paint
	if not _can(paint):
		_refused[_name_of(paint)] = true
		return paint
	var key := Vector2i(paint.get_instance_id(), roundi(more / STEP_M))
	if not _copies.has(key) or _copies[key][0] != paint:
		var copy := paint.duplicate() as Material
		copy.next_pass = of(paint.next_pass, more)
		if _copies.size() >= KEPT:
			_copies.erase(_copies.keys()[0])
		_copies[key] = [paint, copy]
		own(copy, more)
	var made: Material = _copies[key][1]
	# The ground the machines stand on changes with the stage.
	if paint == WornPaint.material():
		WornPaint.share_ground(made)
	return made


# A paint that nothing but loose pieces wears: it thins itself, no copy is made. One that `stays` is worn as long as the
# game runs and never makes room for the paints of new pieces.
static func own(paint: Material, more := 0.0, stays := false) -> void:
	if paint is BaseMaterial3D:
		paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER if paint.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	if _thins.size() >= KEPT * 2:
		for id in _thins:
			if not _thins[id][3]:
				_thins.erase(id)
				break
		_rows = []
	var far := LENS_FADE.y + more
	var whole := minf(far, _most)
	_thins[paint.get_instance_id()] = [paint, far, whole, stays]
	_thin(paint, whole)


# Where this paint thins right now. One that nothing loose wears thins where a machine does.
static func fade_of(paint: Material) -> Vector2:
	var row: Array = _thins.get(paint.get_instance_id(), [])
	return LENS_FADE if row.is_empty() else Vector2(maxf(row[2] - _band(paint), 0.0), row[2])


static func see_through(paint: Material) -> bool:
	var plain := paint as BaseMaterial3D
	return paint.has_meta(BLENDS) if plain == null else plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


static func _band(paint: Material) -> float:
	return SOFT_M if see_through(paint) else BAND_M


static func _thin(paint: Material, whole: float) -> void:
	var gone := maxf(whole - _band(paint), 0.0)
	if paint is BaseMaterial3D:
		paint.distance_fade_min_distance = gone
		paint.distance_fade_max_distance = whole
	else:
		(paint as ShaderMaterial).set_shader_parameter(FIELD, Vector2(gone, whole))


static func _name_of(paint: Material) -> String:
	if not paint is ShaderMaterial or paint.shader == null:
		return paint.get_class()
	return paint.shader.resource_path if paint.shader.resource_path != "" else "made in code: %s %s" % [paint.resource_name, paint.shader.code.left(700)]


static func _can(paint: Material) -> bool:
	return paint is BaseMaterial3D or (paint is ShaderMaterial and paint.get_shader_parameter(FIELD) is Vector2)


# All that is drawn of it.
static func views_of(piece: Node3D) -> Array:
	var views := piece.find_children("*", "GeometryInstance3D", true, false)
	if piece is GeometryInstance3D:
		views.append(piece)
	return views
