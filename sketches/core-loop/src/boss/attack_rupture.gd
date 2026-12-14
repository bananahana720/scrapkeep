extends MultiMeshInstance3D

const Hazard := preload("res://src/boss/hazard.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

enum Kind { BURROW, FALL, BORE, LANCE, WAVE }
const PROFILES := {
	"burrow": Kind.BURROW, "cave_in": Kind.FALL, "bore": Kind.BORE,
	"lane": Kind.LANCE, "split_lane": Kind.LANCE, "rush": Kind.WAVE, "plate": Kind.WAVE,
}

var _hazard: Hazard
var _material := ShaderMaterial.new()


# Read only committed colliders. A dodge must not steer a lane after it has been marked.
class Motion:
	var wind := 0.0
	var recoil := 0.0
	var family := ""
	var target := Vector3.ZERO

	func sample(warden, attacks: Array) -> void:
		wind = 0.0
		recoil = 0.0
		family = ""
		target = Vector3.ZERO
		if not is_instance_valid(warden) or warden.staggered():
			return
		wind = warden.charge_fraction()
		recoil = 1.0 - smoothstep(0.0, 0.46, warden.seconds_since_pulse())
		var lead: Hazard
		for attack in attacks:
			for hazard in attack["hazards"]:
				if not is_instance_valid(hazard) or hazard.is_done():
					continue
				if hazard.is_live():
					var strike := 1.0 - smoothstep(0.0, 0.75, hazard.live_fraction())
					if strike <= recoil:
						continue
					recoil = strike
				else:
					if hazard.warn_fraction() <= wind:
						continue
					wind = hazard.warn_fraction()
					if recoil > 0.0:
						continue
				lead = hazard
				family = attack["family"]
		wind *= 1.0 - recoil
		if lead != null:
			target = lead.centre + lead.heading * lead.length if lead.shape == Hazard.Shape.LANE else lead.centre


static func attach(hazard: Hazard, family: String) -> void:
	var view = new()
	view.name = "AttackRupture"
	hazard.add_child(view)
	view.build(hazard, PROFILES[family])


func build(hazard: Hazard, kind: Kind) -> void:
	_hazard = hazard
	global_position = hazard.centre
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = preload("res://src/boss/attack_rupture.gdshader")
	_material.set_shader_parameter("kind", kind)
	material_override = _material
	var lane := hazard.shape == Hazard.Shape.LANE
	var sector := hazard.shape == Hazard.Shape.SECTOR
	var arc := hazard.a_to - hazard.a_from if sector else TAU
	var radius := (hazard.r_in + hazard.r_out) * 0.5
	var span := hazard.back + hazard.length if lane else radius * absf(arc)
	var count := clampi(ceili(span / 1.25), 9, 64)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = PropMeshes.cached_mesh("attack_rupture", _shard)
	multimesh.instance_count = count * 2
	var bounds := AABB()
	for i in multimesh.instance_count:
		var t := (float(i >> 1) + 0.5) / count
		var hand := -1.0 if i % 2 == 0 else 1.0
		var weight := fposmod(float(i) * 0.618034, 1.0)
		var angle := hazard.a_from + arc * t
		var dir := hazard.heading if lane else Vector3(cos(angle), 0.0, sin(angle))
		var at: Vector3
		if lane:
			at = dir * lerpf(-hazard.back, hazard.length, t) + hazard.side() * hand * hazard.half_width * (0.36 + weight * 0.24)
		else:
			at = dir * lerpf(hazard.r_in, hazard.r_out, 0.5 + hand * (0.16 + 0.12 * weight))
		at.y = hazard.ground_at(hazard.centre + at) - hazard.centre.y + 0.1
		var height := hazard.reach * (0.42 + 0.50 * weight)
		var width := minf(0.45, 0.38 * span / count)
		var basis := Basis.looking_at(dir, Vector3.UP).scaled_local(Vector3(width, height, width))
		multimesh.set_instance_transform(i, Transform3D(basis, at))
		multimesh.set_instance_custom_data(i, Color(t, weight, 0.5 + 0.5 * hand, 1.0))
		bounds = bounds.expand(at)
	multimesh.custom_aabb = bounds.grow(hazard.reach + 0.5)
	_sync()


func _physics_process(_delta: float) -> void:
	_sync()


func _sync() -> void:
	visible = not _hazard.is_done()
	if visible:
		_material.set_shader_parameter("timing", Vector4(_hazard.warn_fraction(), _hazard.live_fraction(),
			1.0 if _hazard.is_live() else 0.0, 1.0 if MotionPrefs.reduced_motion else 0.0))
		_material.set_shader_parameter("energy", FlashGuard.spike(1.0, 2.8))


static func _shard() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 5.0)
		var c := Vector3(0.0, 0.62, -0.14) + a * 0.78
		var d := Vector3(0.0, 0.62, -0.14) + b * 0.78
		var tip := Vector3(0.0, 1.0, -0.52)
		for v in [a, c, b, c, d, b, c, tip, d]:
			st.set_uv(Vector2(float(i) / 5.0, v.y))
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
