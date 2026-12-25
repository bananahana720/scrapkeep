extends RefCounted
# A beaten Warden is taller than any room the chase camera has, and the ball may roll right through him. All of him goes
# as one while he is in the way, before the lens or the ball reaches him, and comes back behind them. Only his shadow
# stays. The camera and the ball know nothing of it.
# He goes evenly: a clear twin writes his depth first and his paint after it, so only his outer side shows, thinner and
# thinner. No dots, no far side, no inside.

const PaintKeep := preload("res://src/core/paint_keep.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const DEPTH := preload("res://src/presentation/wreck_depth.gdshader")

const GOES_S := 0.18
const COMES_S := 0.45
const HOLD_S := 0.25
# So far ahead of the ball and of the lens it looks. More than he takes to go.
const AHEAD_S := 0.26
# How near he may come to the line from the lens to the ball, to the ball's way and to the lens's own way, in metres.
const BESIDE := Vector3(1.4, 1.6, 2.5)
# Once gone he stays so until he is this much further off.
const LEAVES := 1.5
# A reset places the ball. Nothing rolls this fast.
const FASTEST := 90.0
# After everything else that is clear.
const LAST := 110

static var _bones := {}

# 1: whole. 0: only his shadow.
var kept := 1.0
var _parts: Array[Dictionary] = []
var _hold := 0.0
var _body: Node3D
var _ball := Vector3.INF
var _eye := Vector3.INF
var _at := Vector3.INF


static func _reset() -> void:
	_bones.clear()


# The room of each bone's share of a mesh, in the mesh's own space at rest. Reading it takes a moment, so it is asked for
# while the Warden is dressed.
static func learn(body: Node3D) -> void:
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and part.skin != null:
			_rooms_of(part.mesh)
		for i in part.mesh.get_surface_count() if part.mesh != null else 0:
			var paint := part.get_active_material(i) as StandardMaterial3D
			if paint != null:
				PaintKeep.hold(_clear(paint))


# `gone`: he was hidden at the lens when he fell.
func _init(body: Node3D, gone := false) -> void:
	_body = body
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null:
			_parts.append({"part": part, "shadow": part.cast_shadow, "layers": 0})
	if gone:
		kept = 0.0
		_hold = HOLD_S
		_show()


func step(eye: Vector3, ahead: Vector3, ball: Vector3, delta: float) -> void:
	# He may still be falling, right onto them.
	var at := _body.global_position
	var falls := _way(_at, at, delta)
	var rolls := _way(_ball, ball, delta) - falls
	var flies := _way(_eye, eye, delta) - falls
	_ball = ball
	_eye = eye
	_at = at
	_hold = HOLD_S if _in_the_way(eye, ahead, ball, rolls, flies) else maxf(0.0, _hold - delta)
	var was := kept
	kept = move_toward(kept, 0.0, delta / GOES_S) if _hold > 0.0 else move_toward(kept, 1.0, delta / COMES_S)
	if kept != was or (kept > 0.0 and kept < 1.0):
		_show()


# A picture of its own, such as an ending, shows him whole.
func show_whole() -> void:
	_hold = 0.0
	_ball = Vector3.INF
	_eye = Vector3.INF
	if kept < 1.0:
		kept = 1.0
		_show()


# Whether anything of him but his shadow is drawn.
func seen() -> bool:
	return kept > 0.0


# What he fills just now, bone by bone.
func rooms() -> Array[AABB]:
	var out: Array[AABB] = []
	for row in _parts:
		var part: MeshInstance3D = row.part if is_instance_valid(row.part) else null
		if part == null or not part.is_visible_in_tree():
			continue
		var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D if part.skin != null else null
		var bones: Dictionary = _rooms_of(part.mesh) if skeleton != null else {}
		if bones.is_empty():
			out.append(part.global_transform * part.get_aabb())
			continue
		for bind: int in bones:
			if bind >= part.skin.get_bind_count():
				continue
			var bone := part.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skeleton.find_bone(part.skin.get_bind_name(bind))
			if bone >= 0:
				out.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * part.skin.get_bind_pose(bind) * (bones[bind] as AABB))
	return out


static func _way(from: Vector3, to: Vector3, delta: float) -> Vector3:
	if not from.is_finite() or delta <= 0.0 or from.distance_to(to) > FASTEST * delta:
		return Vector3.ZERO
	return (to - from) / delta * AHEAD_S


func _in_the_way(eye: Vector3, ahead: Vector3, ball: Vector3, rolls: Vector3, flies: Vector3) -> bool:
	var more := LEAVES if _hold > 0.0 else 0.0
	var middle := eye + ahead * eye.distance_to(ball)
	var between := (eye + ball) * 0.5
	for room in rooms():
		var beside := room.grow(BESIDE.x + more)
		if _meets(beside, eye, ball) or _meets(beside, eye, middle) \
				or _meets(room.grow(BESIDE.y + more), ball, ball + rolls) \
				or _meets(room.grow(BESIDE.y + more), between, between + (rolls + flies) * 0.5) \
				or _meets(room.grow(BESIDE.z + more), eye, eye + flies):
			return true
	return false


static func _meets(room: AABB, from: Vector3, to: Vector3) -> bool:
	return room.has_point(from) or room.intersects_segment(from, to) != null


func _show() -> void:
	for row in _parts:
		if not is_instance_valid(row.part):
			continue
		var part: MeshInstance3D = row.part
		var twin: MeshInstance3D = row.get("twin")
		if kept >= 1.0:
			part.cast_shadow = row.shadow
			if row.layers != 0:
				part.layers = row.layers
				row.layers = 0
			if twin != null:
				twin.visible = false
			continue
		# The see-through list would paint its own hole over this.
		part.remove_from_group(HordeCover.HULL_GROUP)
		if row.shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			# His fight may have taken him off his layers and give them back later.
			if part.layers != 0:
				row.layers = part.layers
			part.layers = 0
		else:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if kept <= 0.0:
			if twin != null:
				twin.visible = false
			continue
		if twin == null:
			twin = _twin(part)
			row.twin = twin
		twin.visible = part.visible
		twin.layers = row.layers if row.layers != 0 else part.layers
		twin.transform = part.transform
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as StandardMaterial3D
			var over: Material = twin.get_surface_override_material(i)
			if paint == null or over == null or over.next_pass == null:
				continue
			# His lamps may still be going out.
			var clear := over.next_pass as StandardMaterial3D
			clear.albedo_color = Color(paint.albedo_color, kept)
			# A bright lamp would shine on when the rest of him is all but gone.
			clear.emission_energy_multiplier = FlashGuard.emit(paint.emission_energy_multiplier * kept)


func _twin(part: MeshInstance3D) -> MeshInstance3D:
	var twin := MeshInstance3D.new()
	twin.name = "ClearTwin"
	twin.mesh = part.mesh
	twin.skin = part.skin
	twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in part.mesh.get_surface_count():
		var paint := part.get_active_material(i) as StandardMaterial3D
		var depth := _depth()
		if paint != null:
			depth.next_pass = _clear(paint)
		twin.set_surface_override_material(i, depth)
	part.get_parent().add_child(twin)
	var skeleton := part.get_node_or_null(part.skeleton) if part.skin != null else null
	if skeleton != null:
		twin.skeleton = twin.get_path_to(skeleton)
	return twin


static func _depth() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = DEPTH
	mat.render_priority = LAST
	return mat


static func _clear(paint: StandardMaterial3D) -> StandardMaterial3D:
	var mat := paint.duplicate() as StandardMaterial3D
	mat.next_pass = null
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = LAST + 1
	return mat


static func _rooms_of(mesh: Mesh) -> Dictionary:
	if _bones.has(mesh):
		return _bones[mesh]
	var out := {}
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
		if at.is_empty() or bones == null or weights == null or bones.is_empty():
			continue
		var each: int = bones.size() / at.size()
		for v in at.size():
			for k in each:
				if weights[v * each + k] < 0.25:
					continue
				var bone: int = bones[v * each + k]
				out[bone] = (out[bone] as AABB).expand(at[v]) if out.has(bone) else AABB(at[v], Vector3.ZERO)
	_bones[mesh] = out
	return out
