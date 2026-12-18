extends MeshInstance3D

const Craft := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Spray := preload("res://src/world/salvage_shower.gdshader")

const DURATION := 1.75
const JETS := 14
const CHIPS := 108

var _age := 0.0


static func spill(parent: Node3D, at: Vector3, along := 0.0, spread := 1.0) -> void:
	if MotionPrefs.reduced_motion:
		return
	var view := new()
	view.name = "SalvageShower"
	view.mesh = Craft.cached_mesh("salvage_shower", _ribbons)
	view.material_override = Craft.cached_material("salvage_shower", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = Spray
		return mat)
	view.position = at
	view.scale = Vector3.ONE * spread
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3(-14, -9, -33), Vector3(28, 25, 66))
	view.set_instance_shader_parameter("along", along)
	view.set_instance_shader_parameter("opacity", FlashGuard.alpha(1.0))
	parent.add_child(view)


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION or MotionPrefs.reduced_motion:
		visible = false
		queue_free()
		return
	set_instance_shader_parameter("age", _age)


static func _ribbons() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in JETS + CHIPS:
		var steps := 16 if i < JETS else 1
		var n := float(i) / JETS
		var seed := fposmod(n * 7.713 + 0.296, 1.0)
		var tint := Color(0.18, 0.96, 0.92) if seed < 0.28 else Color(1.0, 0.32, 0.04).lerp(Color(1.0, 0.72, 0.12), seed)
		st.set_color(tint)
		st.set_uv2(Vector2(n, seed))
		for j in steps:
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				st.set_uv(Vector2((j + corner.x) / steps, corner.y * 2.0 - 1.0))
				st.add_vertex(Vector3(corner.x, corner.y, 0.0))
	return st.commit()
