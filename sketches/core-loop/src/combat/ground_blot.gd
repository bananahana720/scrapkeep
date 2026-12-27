extends RefCounted

# The soft dark patch under something that stands on the ground. It is there in
# the shade too, where the sun throws no shadow and things seem to float.
const DARK := 0.62
const LIFT := 0.05
const SEEN_M := 90.0

static var _paint: StandardMaterial3D
static var _sheet: PlaneMesh


static func _reset() -> void:
	_paint = null
	_sheet = null


static func under(holder: Node3D) -> MeshInstance3D:
	var blot := view()
	blot.top_level = true
	holder.add_child(blot)
	return blot


static func view() -> MeshInstance3D:
	if _paint == null:
		_make()
	var blot := MeshInstance3D.new()
	blot.name = "GroundBlot"
	blot.mesh = _sheet
	blot.material_override = _paint
	blot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blot.visibility_range_end = SEEN_M
	return blot


# Flat on the ground at `at`, `size` metres across. gone: 1 when what it belongs
# to is too high up to darken the ground any more. It shrinks away till then.
static func lay(blot: MeshInstance3D, at: Vector3, normal: Vector3, size: Vector2, turn := 0.0, gone := 0.0) -> void:
	var lie := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, turn)
	var wide := (size * (1.0 - clampf(gone, 0.0, 1.0))).maxf(0.01)
	blot.global_transform = Transform3D(lie * Basis.from_scale(Vector3(wide.x, 1.0, wide.y)), at + normal * LIFT)
	blot.visible = gone < 1.0


static func _make() -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(0, 0, 0, DARK), Color(0, 0, 0, DARK * 0.72), Color(0, 0, 0, 0)])
	var soft := GradientTexture2D.new()
	soft.width = 64
	soft.height = 64
	soft.gradient = fade
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	_paint = StandardMaterial3D.new()
	_paint.resource_name = "GroundBlot"
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.albedo_texture = soft
	_sheet = PlaneMesh.new()
	_sheet.size = Vector2.ONE
