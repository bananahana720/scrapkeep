extends RefCounted
# A round glass in the floor with its iron ring, laid down on the ground as it is. heat_works.gd says how bright its shaft burns.

const GlassWare := preload("res://src/presentation/glass_ware.gd")
const GroundLie := preload("res://src/world/ground_lie.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const KIT := preload("res://assets/models/kilns/yard_eye.glb")
const GLASS := preload("res://assets/shaders/eye_glass.gdshader")

# The ring is made for a glass this wide.
const RING_FOR_M := 30.0
# The glass lies so far over the ground: under the ring's inner lip, and flush for a ball.
const OVER_M := 0.06
const ROUND := 72
const DEEP := 16
const REST := 0.12
const BLOW := 3.0
# The light is at the rim so long after a blow.
const RUNS_S := 0.18


static func view(r: Dictionary, ground: Callable) -> Node3D:
	var frame: Transform3D = r.frame
	var foot: float = frame.origin.y - r.size.y * 0.5
	var out := MeshInstance3D.new()
	out.mesh = GroundLie.mesh(_round(r.size.x * 0.5), Transform3D.IDENTITY, _laid(frame, foot, r.size.y * 0.5 - OVER_M, ground))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = GLASS
	look.set_shader_parameter("radius", r.size.x * 0.5)
	look.set_shader_parameter("light", REST)
	look.set_shader_parameter("share", 0.0)
	look.set_shader_parameter("runs", HeatWorks.EYE_FADE_S / RUNS_S)
	out.material_override = look
	var ring := MeshInstance3D.new()
	var iron: Mesh = GlassWare.parts(KIT)["Ring"]
	var share: float = r.size.x / RING_FOR_M
	ring.mesh = GroundLie.mesh(iron, Transform3D(Basis.from_scale(Vector3(share, 1.0, share)), Vector3.ZERO), _laid(frame, foot, r.size.y * 0.5, ground))
	out.add_child(ring)
	out.transform = frame
	return out


# A point of the level piece, in the row's own metres, on the ground there.
static func _laid(frame: Transform3D, foot: float, down_m: float, ground: Callable) -> Callable:
	return func(p: Vector3) -> Vector3:
		var at := frame * p
		var over: float = ground.call(at.x, at.z) - foot if ground.is_valid() else 0.0
		return p + Vector3.UP * (over - down_m)


static func _round(radius: float) -> ArrayMesh:
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	skin.set_normal(Vector3.UP)
	skin.add_vertex(Vector3.ZERO)
	for j in range(1, DEEP + 1):
		for i in ROUND:
			var turn := TAU * i / ROUND
			skin.add_vertex(Vector3(cos(turn), 0.0, sin(turn)) * radius * j / DEEP)
	for i in ROUND:
		var next := (i + 1) % ROUND
		for k: int in [0, 1 + i, 1 + next]:
			skin.add_index(k)
		for j in range(1, DEEP):
			var near := 1 + (j - 1) * ROUND
			var far := near + ROUND
			for k: int in [near + i, far + i, far + next, near + i, far + next, near + next]:
				skin.add_index(k)
	return skin.commit()


# `share` is how much of a blow still lights it.
static func burn(view_of: GeometryInstance3D, share: float) -> void:
	var look: ShaderMaterial = view_of.material_override
	var light := FlashGuard.spike(REST, REST + BLOW * share)
	var before: float = look.get_shader_parameter("share")
	if share != before:
		if share > before:
			look.set_shader_parameter("peak", share)
		look.set_shader_parameter("share", share)
	if look.get_shader_parameter("light") != light:
		look.set_shader_parameter("light", light)
