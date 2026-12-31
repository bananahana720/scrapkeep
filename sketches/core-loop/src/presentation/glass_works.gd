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
# It is a pear until here and round from there on.
const ROUND_FROM := 0.45
# What is left on the pipe goes on glowing: dull after the first, clear after the second.
const DULL_S := 1.2
const CLEAR_S := 3.0
const DULL := 0.35
# A ball that goes by within so many metres swings the glass aside, by so much at most, in shares of its width.
const WIND_M := 4.5
const WIND_FROM_MS := 5.0
const WIND_PER_MS := 0.9
const SWINGS := 0.24
# It swings back in 0.8 s, once over the middle.
const STIFF := 62.0
const DAMP := 5.5

# For each bubble: its row "r", the glass "hot", what is "left" of it once it has burst, how far it is "blown",
# for how long that "cools", and how far it is pushed aside and how fast it swings.
var _bubbles: Array[Dictionary] = []
var _pieces: Array[GPUParticles3D] = []
var _next := 0
var _hall := GlassHall.new()
var _ground := Callable()
var _ball_was := Vector3.INF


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
	_bubbles.append({"r": r, "hot": hot, "left": left, "blown": 1.0, "cools": CLEAR_S, "push": Vector3.ZERO, "swings": Vector3.ZERO})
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
	var goes := (at - _ball_was) / maxf(delta, 0.0001) if _ball_was.is_finite() else Vector3.ZERO
	_ball_was = at
	for b in _bubbles:
		var r: Dictionary = b.r
		var left: MeshInstance3D = b.left
		if left.visible != r.open:
			left.visible = r.open
			b.blown = 0.0
			b.cools = 0.0
			b.push = Vector3.ZERO
			b.swings = Vector3.ZERO
		if r.open:
			_cool(b, delta)
			continue
		_swing(b, at, goes, delta)
		if b.blown < 1.0 and not r.open:
			b.blown = minf(1.0, b.blown + delta / BLOWN_S)
			var hot: MeshInstance3D = b.hot
			var share := lerpf(BLOWN_FROM, 1.0, smoothstep(0.0, 1.0, float(b.blown)))
			hot.set_instance_shader_parameter("pear", 1.0 - smoothstep(ROUND_FROM, 1.0, float(b.blown)))
			# It grows from the pipe's nose, not from its own middle.
			hot.global_transform = glass_at(r).translated_local(NOSE * (1.0 - share)).scaled_local(Vector3.ONE * share)


static func _cool(b: Dictionary, delta: float) -> void:
	if b.cools >= CLEAR_S:
		return
	b.cools = minf(CLEAR_S, b.cools + delta)
	var t: float = b.cools
	var left: MeshInstance3D = b.left
	left.set_instance_shader_parameter("warm", lerpf(1.0, DULL, t / DULL_S) if t < DULL_S else DULL * (1.0 - (t - DULL_S) / (CLEAR_S - DULL_S)))


# The wind of a ball that passes takes it along and aside, away from the ball. Then it swings back.
static func _swing(b: Dictionary, at: Vector3, goes: Vector3, delta: float) -> void:
	var hot: MeshInstance3D = b.hot
	var off := hot.global_position - at
	off.y = 0.0
	var speed := Vector2(goes.x, goes.z).length()
	var near := 1.0 - off.length() / (WIND_M + hot.global_basis.x.length() * 0.5)
	if near > 0.0 and speed > WIND_FROM_MS and speed < 200.0:
		var way := off.normalized() + Vector3(goes.x, 0.0, goes.z) / speed
		b.swings += hot.global_basis.orthonormalized().inverse() * way * near * speed * WIND_PER_MS * delta
	var push: Vector3 = b.push
	var swings: Vector3 = b.swings
	if push.length_squared() + swings.length_squared() < 0.000001:
		return
	var part := minf(delta, 0.03)
	swings += (-push * STIFF - swings * DAMP) * part
	push = (push + swings * part).limit_length(SWINGS)
	if push.length_squared() + swings.length_squared() < 0.00001:
		push = Vector3.ZERO
		swings = Vector3.ZERO
	b.push = push
	b.swings = swings
	hot.set_instance_shader_parameter("push", push)
