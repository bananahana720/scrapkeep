extends Node3D
# The glass places of a HeatWorks: hot glass on its pipes, what a burst leaves of it, and everything else that is glass or
# belongs to it. The rules are in heat_works.gd, the models in tools/blender/kilns/.

const HeatWorks := preload("res://src/world/heat_works.gd")
const GlassWare := preload("res://src/presentation/glass_ware.gd")
const GlassHall := preload("res://src/presentation/glass_hall.gd")
const GlassEye := preload("res://src/presentation/glass_eye.gd")
const SaltPans := preload("res://src/presentation/salt_pans.gd")
const GATHER := preload("res://assets/models/kilns/glass_gather.glb")
const MOLTEN := preload("res://assets/shaders/molten_glass.gdshader")

# Where the pipe's nose is in the glass, in shares of its width.
const NOSE := Vector3(0.0, -0.46, 0.38)
const STAND_SEEN_M := 180.0
# Bubbles stand so near to each other that a fast ball bursts the next one while the pieces of the last still fly.
const EMITTERS := 3
const PIECES := 22
const PIECES_S := 1.3
# So long the glass takes to be blown again, from this share of its size.
const BLOWN_S := 0.9
const BLOWN_FROM := 0.18

# For each bubble: its row "r", the glass "hot", what is "left" of it once it has burst, and how far it is "blown".
var _bubbles: Array[Dictionary] = []
var _pieces: Array[GPUParticles3D] = []
var _next := 0
var _hall := GlassHall.new()
var _ground := Callable()


func _ready() -> void:
	top_level = true


# Everything that stays. What comes and goes with its row is made by view(). `ground` gives the height at x and z, if there is any.
func dress(works: HeatWorks, ground: Callable) -> void:
	_ground = ground
	_hall.name = "GlassHall"
	add_child(_hall)
	_hall.dress(works.rows, ground)
	var pans := SaltPans.new()
	add_child(pans)
	pans.dress(works.rows, ground)
	var stands: Array[Transform3D] = []
	for r in works.rows:
		if r.kind == "bubble":
			stands.append(_foot(r).translated_local(Vector3.BACK * NOSE.z * r.size.x))
	if stands.is_empty():
		return
	var _stands := GlassWare.many(self, GlassWare.parts(GATHER)["Stand"], stands, STAND_SEEN_M)
	for i in EMITTERS:
		_pieces.append(_burst())
	var _heard := works.popped.connect(_shatter)


# The picture of a row, where it belongs, or null for a row that is none of this.
func view(r: Dictionary) -> Node3D:
	if r.kind == "bubble":
		return _gather(r)
	if GlassHall.is_pane(r):
		return GlassHall.pane(r)
	if GlassHall.is_bench(r):
		return GlassHall.bench(r)
	if r.kind == "eye":
		return GlassEye.view(r, _ground)
	return null


# What gives light besides the rows themselves, as heat_view.gd shares it out.
func lights() -> Array:
	return _hall.lights()


# The foot of a row, on the ground.
static func _foot(r: Dictionary) -> Transform3D:
	var frame: Transform3D = r.frame
	return frame.translated_local(Vector3.DOWN * r.size.y * 0.5)


# Where the glass of a bubble hangs, and how wide it is. The model is a metre across.
static func glass_at(r: Dictionary) -> Transform3D:
	var frame: Transform3D = r.frame
	return frame.translated_local(Vector3.UP * (r.size.y - r.size.x) * 0.5).scaled_local(Vector3.ONE * r.size.x)


func _gather(r: Dictionary) -> MeshInstance3D:
	var kit := GlassWare.parts(GATHER)
	var hot := MeshInstance3D.new()
	hot.mesh = kit["Gather"]
	hot.material_override = GlassWare.shaded("molten", MOLTEN)
	var left := MeshInstance3D.new()
	left.mesh = kit["Cooled"]
	left.material_override = GlassWare.stuff("glass_thick")
	left.visible = false
	add_child(left)
	left.transform = glass_at(r)
	for glass: MeshInstance3D in [hot, left]:
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hot.transform = left.transform
	_bubbles.append({"r": r, "hot": hot, "left": left, "blown": 1.0})
	return hot


func _burst() -> GPUParticles3D:
	var out := GPUParticles3D.new()
	out.amount = PIECES
	out.lifetime = PIECES_S
	out.one_shot = true
	out.explosiveness = 1.0
	out.emitting = false
	out.local_coords = false
	out.draw_pass_1 = GlassWare.parts(GATHER)["Shard"]
	out.material_override = GlassWare.shaded("flying", GlassWare.COOLING)
	(out.material_override as ShaderMaterial).set_shader_parameter("flies", true)
	out.visibility_aabb = AABB(Vector3.ONE * -12.0, Vector3.ONE * 24.0)
	var way := ParticleProcessMaterial.new()
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 0.6
	way.spread = 180.0
	way.direction = Vector3.UP
	way.initial_velocity_min = 4.0
	way.initial_velocity_max = 11.0
	way.gravity = Vector3(0.0, -16.0, 0.0)
	way.particle_flag_align_y = true
	way.scale_min = 0.16
	way.scale_max = 0.5
	# Hot when it flies off, clear when it lands.
	var heat := Gradient.new()
	heat.offsets = PackedFloat32Array([0.0, 0.75])
	heat.colors = PackedColorArray([Color.WHITE, Color.BLACK])
	var ramp := GradientTexture1D.new()
	ramp.gradient = heat
	way.color_ramp = ramp
	out.process_material = way
	add_child(out)
	return out


func _shatter(at: Vector3) -> void:
	var out := _pieces[_next]
	_next = (_next + 1) % _pieces.size()
	out.global_position = at + Vector3.UP
	out.restart()


func show_now(delta: float, at: Vector3) -> void:
	_hall.show_now(delta, at)
	for b in _bubbles:
		var r: Dictionary = b.r
		var left: MeshInstance3D = b.left
		if left.visible != r.open:
			left.visible = r.open
			b.blown = 0.0
		if b.blown < 1.0 and not r.open:
			b.blown = minf(1.0, b.blown + delta / BLOWN_S)
			var hot: MeshInstance3D = b.hot
			var share := lerpf(BLOWN_FROM, 1.0, smoothstep(0.0, 1.0, float(b.blown)))
			# It grows from the pipe's nose, not from its own middle.
			hot.global_transform = glass_at(r).translated_local(NOSE * (1.0 - share)).scaled_local(Vector3.ONE * share)
