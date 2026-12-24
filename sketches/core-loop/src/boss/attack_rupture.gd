extends MultiMeshInstance3D

const Hazard := preload("res://src/boss/hazard.gd")
const CueWarm := preload("res://src/combat/boss_cue_warm.gd")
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

	# An open Warden winds nothing. With `strikes_when_open` a mark that goes live still kicks: the
	# Mind's guard opens on the very tick its own hand lands.
	func sample(warden, attacks: Array, strikes_when_open := false) -> void:
		wind = 0.0
		recoil = 0.0
		family = ""
		target = Vector3.ZERO
		if not is_instance_valid(warden):
			return
		var open: bool = warden.staggered()
		if open and not strikes_when_open:
			return
		if not open:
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
				elif open:
					continue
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
			target = lead.centre
			if lead.shape == Hazard.Shape.LANE:
				target += lead.heading * lead.length
			elif lead.shape == Hazard.Shape.SECTOR:
				var angle := (lead.a_from + lead.a_to) * 0.5
				target += Vector3(cos(angle), 0, sin(angle)) * lead.r_out


static func prepare(host: Node) -> void:
	var sample = new()
	sample.multimesh.instance_count = 1
	sample.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	CueWarm.submit(host, sample)


static func attach(hazard: Hazard, family: String) -> void:
	var view = new()
	view.name = "AttackRupture"
	hazard.add_child(view)
	view.build(hazard, PROFILES[family])


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = preload("res://src/boss/attack_rupture.gdshader")
	material_override = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = PropMeshes.cached_mesh("attack_rupture", _shard)


func build(hazard: Hazard, kind: Kind) -> void:
	_hazard = hazard
	global_position = hazard.centre
	_material.set_shader_parameter("kind", kind)
	var lane := hazard.shape == Hazard.Shape.LANE
	var sector := hazard.shape == Hazard.Shape.SECTOR
	var arc := hazard.a_to - hazard.a_from if sector else TAU
	var radius := (hazard.r_in + hazard.r_out) * 0.5
	var span := hazard.back + hazard.length if lane else radius * absf(arc)
	var count := clampi(ceili(span / 1.25), 9, 64)
	multimesh.instance_count = count * 2
	var bounds := AABB()
	for i in multimesh.instance_count:
		var offset := fposmod(float(i) * 0.414214 + 0.17, 1.0)
		var t := (float(i >> 1) + 0.18 + 0.64 * offset) / count
		var hand := -1.0 if i % 2 == 0 else 1.0
		var weight := fposmod(float(i) * 0.618034, 1.0)
		var angle := hazard.a_from + arc * t
		var dir := hazard.heading if lane else Vector3(cos(angle), 0.0, sin(angle))
		var at: Vector3
		if lane:
			at = dir * lerpf(-hazard.back, hazard.length, t) + hazard.side() * hand * hazard.half_width * (0.12 + weight * 0.41)
		else:
			at = dir * lerpf(hazard.r_in, hazard.r_out, 0.5 + hand * (0.16 + 0.12 * weight))
		at.y = hazard.ground_at(hazard.centre + at) - hazard.centre.y + 0.1
		var height := hazard.reach * (0.32 + 0.60 * offset)
		var width := minf(0.48, 0.42 * span / count) * (0.58 + 0.42 * weight)
		var basis := Basis.looking_at(dir, Vector3.UP).scaled_local(Vector3(width, height, width * 1.45))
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
	st.set_uv2(Vector2.ZERO)
	for i in 5:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 5.0)
		var c := Vector3(0.0, 0.63 + a.z * 0.21, -0.17) + a * 0.77
		var d := Vector3(0.0, 0.63 + b.z * 0.21, -0.17) + b * 0.77
		var tip := Vector3(-0.38, 1.0, 0.47)
		# A cave-in flips this shard. Close its exposed root with a broken
		# crown so the falling rock reads from above as well as below.
		var crown := Vector3(0.21, -0.27, -0.12)
		for point in [a, c, b, c, d, b, c, tip, d, a, b, crown]:
			var v: Vector3 = point
			st.set_uv(Vector2(0.0 if v == a or v == c else (0.57 if v == tip else 1.0), v.y))
			st.add_vertex(v)
	# Splinters share the column's draw and burst only when its collider goes live.
	st.set_uv2(Vector2.ONE)
	var splinter := [Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT, Vector3(0.4, 1, 0.3)]
	for j in [0, 1, 2, 0, 3, 1, 1, 3, 2, 2, 3, 0]:
		st.set_uv(Vector2(0.5, splinter[j].y))
		st.add_vertex(splinter[j] * 0.22)
	st.generate_normals()
	return st.commit()
