extends MultiMeshInstance3D

const Director := preload("res://src/world/director.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const GateShader := preload("res://assets/shaders/horde_arrival.gdshader")

# Match the incoming tool's outline. A raised fork, a low jaw and swept wings
# can be read in silhouette, even before the last part of the rise.
enum Sign { OPEN, BARREL, FORK, SLAB, WINGS, TEETH, RING, BRACE, LINK, HORN, TUBE }
const PROFILES := {
	"chaser": {"size": Vector2(1.12, 3.1), "light": Color("78cbef"), "sign": Sign.OPEN},
	"lobber": {"size": Vector2(1.23, 4.65), "light": Color("ff9670"), "sign": Sign.BARREL},
	"mag_trapper": {"size": Vector2(1.53, 3.25), "light": Color("f8986d"), "sign": Sign.RING},
	"bola_thrower": {"size": Vector2(1.22, 3.85), "light": Color("e6bf83"), "sign": Sign.FORK},
	"hooker": {"size": Vector2(1.35, 4.1), "light": Color("efac7c"), "sign": Sign.BARREL},
	"plated_brute": {"size": Vector2(1.95, 3.8), "light": Color("e5c69c"), "sign": Sign.SLAB},
	"netcaster": {"size": Vector2(1.72, 4.28), "light": Color("a4ccdb"), "sign": Sign.FORK},
	"deflector": {"size": Vector2(1.83, 3.4), "light": Color("80c7db"), "sign": Sign.RING},
	"winch_drone": {"size": Vector2(1.28, 4.85), "light": Color("83d6e2"), "sign": Sign.WINGS},
	"gyro_jammer": {"size": Vector2(1.04, 4.8), "light": Color("d8aaf5"), "sign": Sign.RING},
	"swatter": {"size": Vector2(1.22, 2.82), "light": Color("e1bd8b"), "sign": Sign.SLAB},
	"ramp_flipper": {"size": Vector2(1.5, 2.34), "light": Color("efb66d"), "sign": Sign.BRACE},
	"catch_trap": {"size": Vector2(1.04, 2.3), "light": Color("c3dbe9"), "sign": Sign.TEETH},
	"reactor_relic": {"size": Vector2(1.74, 3.56), "light": Color("93e8d5"), "sign": Sign.SLAB},
	"swarm_remnant": {"size": Vector2(1.65, 1.6), "light": Color("68e0c9"), "sign": Sign.WINGS},
	"mind_hand": {"size": Vector2(1.45, 5.25), "light": Color("c9ade3"), "sign": Sign.FORK},
	"burrower": {"size": Vector2(1.2, 1.7), "light": Color("ffb65c"), "sign": Sign.TEETH},
	"drill_crew": {"size": Vector2(1.27, 3.14), "light": Color("f3c878"), "sign": Sign.BARREL},
	"toller": {"size": Vector2(1.7, 3.3), "light": Color("c9a866"), "sign": Sign.BRACE},
	"big_drum": {"size": Vector2(1.75, 2.7), "light": Color("b9c6d8"), "sign": Sign.RING},
	"pourer": {"size": Vector2(1.6, 2.6), "light": Color("f2c3ae"), "sign": Sign.FORK},
	"powder_car": {"size": Vector2(1.4, 2.4), "light": Color("dccab4"), "sign": Sign.RING},
	"tail_loader": {"size": Vector2(1.5, 2.2), "light": Color("d9b48a"), "sign": Sign.FORK},
	"lamp_swarm": {"size": Vector2(1.47, 3.93), "light": Color("eee69a"), "sign": Sign.WINGS},
	"line_cutter": {"size": Vector2(1.18, 3.41), "light": Color("9be0e5"), "sign": Sign.RING},
	"anchor_crew": {"size": Vector2(1.17, 3.72), "light": Color("80c3e6"), "sign": Sign.BRACE},
	"kite_drone": {"size": Vector2(1.73, 4.52), "light": Color("89e5ce"), "sign": Sign.WINGS},
	"linker": {"size": Vector2(2.3, 4.1), "light": Color("89e0cd"), "sign": Sign.LINK},
	"foreman": {"size": Vector2(1.43, 5.75), "light": Color("f9cd67"), "sign": Sign.HORN},
	"prop_crew": {"size": Vector2(2.08, 3.65), "light": Color("e8ba7c"), "sign": Sign.BRACE},
	"pit_jaw": {"size": Vector2(2.1, 1.48), "light": Color("f8ba71"), "sign": Sign.TEETH},
	"splitter": {"size": Vector2(1.6, 3.0), "light": Color("f6bc8e"), "sign": Sign.FORK},
	"ballast_heavy": {"size": Vector2(1.86, 4.34), "light": Color("8abedb"), "sign": Sign.SLAB},
	"gap_net": {"size": Vector2(1.72, 4.92), "light": Color("a6e1ea"), "sign": Sign.BRACE},
	"dispatcher": {"size": Vector2(1.8, 4.78), "light": Color("ffcf76"), "sign": Sign.TUBE},
	"jolt_layer": {"size": Vector2(1.07, 4.05), "light": Color("9adcf3"), "sign": Sign.FORK},
	"boom_tender": {"size": Vector2(1.51, 2.69), "light": Color("7bd7d4"), "sign": Sign.BRACE},
}
const INK := Color(0.046, 0.064, 0.095)
const STEEL := Color(0.22, 0.31, 0.4)

var _sites := PackedVector2Array()
var _kinds := PackedInt32Array()
var _crown_paint: ShaderMaterial
var _crowns: Dictionary[String, MultiMeshInstance3D] = {}
var _anchors: Array[Transform3D] = []


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A consumed slot can be reassigned to the opposite side of the arena.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _gate()
	multimesh.instance_count = 16
	multimesh.visible_instance_count = 0


func present(arrivals: Array, terrain, toward: Vector3) -> void:
	var count := arrivals.size()
	if count == 0 and _sites.is_empty():
		return
	var kept := mini(count, _sites.size())
	if count > multimesh.instance_count:
		multimesh.instance_count = maxi(count, multimesh.instance_count * 2)
	_sites.resize(count)
	_kinds.resize(count)
	_anchors.resize(count)
	var drawn := {}
	for i in count:
		var warning: Dictionary = arrivals[i]
		var at: Vector2 = warning.at
		var kind: String = Director.KIND_NAMES[warning.kind]
		if i >= kept or _sites[i] != at or _kinds[i] != warning.kind:
			var origin := _anchor(kind, terrain, at, warning)
			var front := Vector3(toward.x - origin.x, 0.0, toward.z - origin.z)
			var basis_at := Basis.looking_at(front) if not front.is_zero_approx() else Basis.IDENTITY
			_sites[i] = at
			_kinds[i] = warning.kind
			_anchors[i] = Transform3D(basis_at, origin)
		var profile: Dictionary = PROFILES[kind]
		var size: Vector2 = profile.size
		var elapsed := elapsed_share(warning)
		var delay := fposmod(at.x * 0.17 + at.y * 0.31, 0.2)
		var rise := 1.0 if MotionPrefs.reduced_motion else smoothstep(delay, 0.86, elapsed)
		var radius := lerpf(2.25, size.x, rise)
		var height := lerpf(0.62, size.y, rise)
		var scale_at := Vector3(radius, height, radius)
		multimesh.set_instance_transform(i, _anchors[i].scaled_local(scale_at))
		multimesh.set_instance_color(i, profile.light.srgb_to_linear())
		var affix := String(warning.get("affix", ""))
		var elite: bool = warning.get("elite", false) or not affix.is_empty()
		multimesh.set_instance_custom_data(i, Color(float(profile.sign), float(elite), 0.0, 0.0))
		if not affix.is_empty() and not EliteAffixes.row(affix).is_empty():
			var slot := int(drawn.get(affix, 0))
			_crown(affix, slot, _anchors[i].translated_local(Vector3.UP * (height + 0.36)))
			drawn[affix] = slot + 1
	multimesh.visible_instance_count = count
	for id in _crowns:
		_crowns[id].multimesh.visible_instance_count = int(drawn.get(id, 0))
		_crowns[id].visible = drawn.has(id)


## How far a warning has come, from 0 to 1. A horde has its own, longer time.
static func elapsed_share(warning: Dictionary) -> float:
	return 1.0 - float(warning.left) / float(warning.get("lead", Director.ARRIVAL))


static func _anchor(kind: String, terrain, at: Vector2, warning := {}) -> Vector3:
	if kind == "dispatcher" and terrain.has_method("perch_near"):
		var perch: Vector3 = warning["perch"] if warning.has("perch") else terrain.perch_near(Vector3(at.x, 0.0, at.y), terrain.stage)
		if perch.is_finite():
			return perch
		# Without a natural perch the dispatcher builds its own mast.
		return terrain.drop_point(at.x, at.y, Dispatcher.PERCH_HEIGHT)
	return terrain.drop_point(at.x, at.y, 0.0) + Vector3.UP * 0.22


func _crown(id: String, slot: int, pose: Transform3D) -> void:
	if not _crowns.has(id):
		if _crown_paint == null:
			_crown_paint = _crown_material()
		var batch := _crown_batch(id, _crown_paint)
		add_child(batch)
		_crowns[id] = batch
	var crowns := _crowns[id].multimesh
	if slot == 0 and crowns.instance_count < multimesh.instance_count:
		crowns.instance_count = multimesh.instance_count
	crowns.set_instance_transform(slot, pose)


static func _crown_material() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = GateShader
	paint.set_shader_parameter("is_crown", true)
	return paint


static func _crown_batch(id: String, paint: Material) -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	batch.name = "Incoming_" + id
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = EliteAffixes.crown_mesh(id)
	batch.material_override = paint
	return batch


# The crown over an elite on its way in. The gate itself stands in the park from the start.
static func warm_view(id: String) -> MultiMeshInstance3D:
	var batch := _crown_batch(id, _crown_material())
	batch.multimesh.instance_count = 1
	batch.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	return batch


static func _gate() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_uv(Vector2.ZERO)
	# Broken track at the feet, with two steel jaws closing in from the sides.
	for i in 12:
		if i % 3 == 2:
			continue
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 12.0)
		_quad(surface, a * 0.73, a, b, b * 0.73, INK)
		_quad(surface, a, a * 1.12, b * 1.12, b, Color.WHITE)
	for side: float in [-1.0, 1.0]:
		var x := Vector3.RIGHT * side
		var y := Vector3.UP
		var top := x * 0.84 + y * 0.96
		_quad(surface, x * 1.12, x * 0.76, top - x * 0.18, top + x * 0.18, INK)
		_quad(surface, x * 0.76, x * 0.65, top - x * 0.29, top - x * 0.18, STEEL)
		_quad(surface, top - x * 0.29, top + x * 0.18, top + x * 0.05 + y * 0.09, top - x * 0.42 + y * 0.09, Color.WHITE)
		_quad(surface, x * 1.12, x * 1.28, top + x * 0.34, top + x * 0.18, Color.WHITE)
		surface.set_uv(Vector2(Sign.SLAB, 0.0))
		_quad(surface, top - x * 0.35, top + x * 0.35, top + x * 0.35 + y * 0.20, top - x * 0.35 + y * 0.20, Color.WHITE)
		surface.set_uv(Vector2(Sign.FORK, 0.0))
		_quad(surface, top, top + x * 0.21, top + x * 0.36 + y * 0.36, top + x * 0.17 + y * 0.31, Color.WHITE)
		surface.set_uv(Vector2(Sign.WINGS, 0.0))
		_quad(surface, top, top + x * 0.42, top + x * 1.02 + y * 0.30, top + y * 0.12, Color.WHITE)
		surface.set_uv(Vector2(Sign.TEETH, 0.0))
		_quad(surface, top, top + y * 0.25, top - x * 0.45 + y * 0.26, top - x * 0.25, Color.WHITE)
		surface.set_uv(Vector2(Sign.BRACE, 0.0))
		_quad(surface, top, top - y * 0.18, y * 0.55, y * 0.68, Color.WHITE)
		surface.set_uv(Vector2(Sign.LINK, 0.0))
		_quad(surface, top, top + y * 0.14, y * 1.14, y, Color.WHITE)
		surface.set_uv(Vector2(Sign.HORN, 0.0))
		_quad(surface, y * 1.08, y * 1.21, top + x * 0.24 + y * 0.41, top + x * 0.24, Color.WHITE)
		surface.set_uv(Vector2(0.0, 1.0))
		_quad(surface, x * 0.76 + y * 0.49, x * 1.1 + y * 0.49, x * 1.1 + y * 0.61, x * 0.76 + y * 0.61, Color.WHITE)
		surface.set_uv(Vector2.ZERO)
	var u := Vector3.UP
	var r := Vector3.RIGHT
	surface.set_uv(Vector2(Sign.BARREL, 0.0))
	_quad(surface, r * 0.44 + u * 0.99, r * 0.76 + u * 0.99, r * 0.46 + u * 1.36, r * 0.12 + u * 1.30, Color.WHITE)
	surface.set_uv(Vector2(Sign.TUBE, 0.0))
	_quad(surface, -r + u * 1.21, r * 1.04 + u * 1.21, r * 1.04 + u, -r + u, Color.WHITE)
	_quad(surface, r * 0.7 + u, r * 1.04 + u, r * 1.04 + u * 0.52, r * 0.7 + u * 0.52, Color.WHITE)
	surface.set_uv(Vector2(Sign.RING, 0.0))
	for i in 8:
		var a := Vector2.from_angle(TAU * i / 8.0)
		var b := Vector2.from_angle(TAU * (i + 1) / 8.0)
		var inner := Vector3(a.x * 0.26, a.y * 0.095, 0.0)
		var next := Vector3(b.x * 0.26, b.y * 0.095, 0.0)
		_quad(surface, u + inner, u + next, u + next * 1.9, u + inner * 1.9, Color.WHITE)
	var material := ShaderMaterial.new()
	material.shader = GateShader
	surface.set_material(material)
	return surface.commit()


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	surface.set_color(color)
	for vertex in [a, b, c, a, c, d]:
		surface.add_vertex(vertex)
