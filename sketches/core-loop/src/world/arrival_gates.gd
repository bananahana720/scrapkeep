extends MultiMeshInstance3D

const Director := preload("res://src/world/director.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# The open centre frames the incoming body. The squat, tall and broad profiles
# stay distinct without colour and never use the solid floor of an attack.
const STANDARD := {"size": Vector2(1.3, 3.35), "light": Color("e5c69c")}
const PROFILES := {
	"chaser": {"size": Vector2(1.12, 3.1), "light": Color("78cbef")},
	"lobber": {"size": Vector2(1.23, 4.65), "light": Color("ff9670")},
	"swarm_remnant": {"size": Vector2(1.65, 1.6), "light": Color("68e0c9")},
	"plated_brute": {"size": Vector2(1.95, 3.8), "light": Color("e5c69c")},
}
const INK := Color(0.046, 0.064, 0.095)
const STEEL := Color(0.22, 0.31, 0.4)

var _sites := PackedVector2Array()
var _anchors: Array[Transform3D] = []


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A consumed slot can be reassigned to the opposite side of the arena.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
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
	_anchors.resize(count)
	for i in count:
		var warning: Dictionary = arrivals[i]
		var at: Vector2 = warning.at
		if i >= kept or _sites[i] != at:
			var origin: Vector3 = terrain.drop_point(at.x, at.y, 0.0) + Vector3.UP * 0.22
			var front := Vector3(toward.x - origin.x, 0.0, toward.z - origin.z)
			var basis_at := Basis.looking_at(front) if not front.is_zero_approx() else Basis.IDENTITY
			_sites[i] = at
			_anchors[i] = Transform3D(basis_at, origin)
		var profile: Dictionary = PROFILES.get(Director.KIND_NAMES[warning.kind], STANDARD)
		var size: Vector2 = profile.size
		var elapsed := 1.0 - float(warning.left) / Director.ARRIVAL
		var delay := fposmod(at.x * 0.17 + at.y * 0.31, 0.2)
		var rise := 1.0 if MotionPrefs.reduced_motion else smoothstep(delay, 0.86, elapsed)
		var radius := lerpf(2.25, size.x, rise)
		var height := lerpf(0.62, size.y, rise)
		var scale_at := Vector3(radius, height, radius)
		multimesh.set_instance_transform(i, _anchors[i].scaled_local(scale_at))
		multimesh.set_instance_color(i, profile.light.srgb_to_linear())
	multimesh.visible_instance_count = count


static func _gate() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	surface.set_material(material)
	return surface.commit()


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	surface.set_color(color)
	for vertex in [a, b, c, a, c, d]:
		surface.add_vertex(vertex)
