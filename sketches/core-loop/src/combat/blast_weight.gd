extends Node3D

# What makes a demolition charge look heavy from across the park: a burnt patch on the ground, a skirt of dust thrown
# out to the edge of the blast, a hard pale burst, and a thin head of smoke that jumps clear of the ground and drifts
# off. What it throws is ShotChips' business. What the charge hit is always seen: a quarter second in, only the low dust stands
# between the ground and CLEAR_UP, and soon not even that. Nothing here gives off light or appears at full strength in one frame. All of it is drawn under
# the danger marks, and none of the smoke is drawn nearer to the eye than the ball.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")

const SLOTS := 6
const BURST := 5
const HEAD := 6
const SKIRT := 14
const PUFFS := SKIRT + BURST + HEAD
const LIFE := 1.6
const SCORCH_LIFE := 3.5
const RISE_IN := 0.1
# The burst holds this long at full strength and is gone at CLEAR_AT, when the head has its underside above CLEAR_UP:
# taller than any common machine, and than a light one still in the air.
const BURST_HOLD := 0.1
const CLEAR_AT := 0.25
const CLEAR_UP := 3.4
# How far the head goes on climbing and drifting after that, in blast reaches, so it reads across the park.
const HEAD_CLIMB := 1.5
const HEAD_DRIFT := 1.2
const HEAD_THIN := 0.5
const BURST_PALE := 0.65
# The dust skirt stays below a machine's chest however wide the charge reaches.
const DUST_TALL := 1.6
const GROUND_REACH := 2.5
# Under every danger mark and combat line.
const PRIORITY := -3

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float stand = 1.0;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 ball = vec3(0.0, -100000.0, 0.0);
varying vec3 world;
varying float seed;
varying flat vec3 centre;
varying flat vec3 up;
void vertex() {
	seed = INSTANCE_CUSTOM.x;
	if (stand > 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
	}
	centre = MODELVIEW_MATRIX[3].xyz;
	up = normalize(MODELVIEW_MATRIX[1].xyz);
	world = (INV_VIEW_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float turn = atan(p.y, p.x);
	float lumpy = length(p) + 0.1 * sin(turn * 5.0 + seed) + 0.07 * sin(turn * 9.0 - seed * 3.0);
	float body = 1.0 - smoothstep(0.82, 0.92, lumpy);
	float lit = smoothstep(-0.55, 0.65, -p.y + 0.3 * sin(p.x * 4.0 + seed * 2.0));
	vec3 tone = COLOR.rgb * mix(0.38, 1.0, mix(1.0, lit, stand));
	ALBEDO = tone * mix(1.0, 0.5, smoothstep(0.62, 0.8, lumpy) * stand);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 ray = normalize(world - eye);
	float along = dot(ball - eye, ray);
	float behind = smoothstep(0.0, 1.5, length(world - eye) - along);
	ALPHA = COLOR.a * body * mix(1.0, behind * smoothstep(3.0, 8.0, length(world - eye)), stand);
	if (stand < 0.5) {
		// The patch is burnt into ground. Where none lies close under it, past an edge or against the sky, there is no patch.
		float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		z = z * 2.0 - 1.0;
#endif
		vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
		float below = dot(hit.xyz / max(0.00001, hit.w) - centre, up);
		ALPHA *= 1.0 - smoothstep(0.8, 1.8, abs(below));
	}
}
"""

# Where the ball is, asked each frame something is showing.
var ball_at := Callable()

var _blasts: Array = []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _puffs: MultiMesh
var _scorches: MultiMesh
var _puff_look: ShaderMaterial
var _built := false


func _init() -> void:
	_rng.seed = 0xB1A57


func build() -> void:
	if _built:
		return
	_built = true
	_puff_look = _look(1.0)
	_puffs = _many(_square(), _puff_look, SLOTS * PUFFS)
	_scorches = _many(_square(Basis(Vector3.RIGHT, -PI * 0.5)), _look(0.0), SLOTS)
	for slot in SLOTS:
		_blasts.append({"t": LIFE + SCORCH_LIFE})
		_hide(slot)
	hide()
	set_process(false)


# A charge of this reach went off here.
func blast(at: Vector3, reach: float) -> void:
	build()
	var slot := _next
	_next = (_next + 1) % SLOTS
	_hide(slot)
	var ground = _ground(at)
	var bits := []
	for i in PUFFS:
		bits.append({"turn": TAU * float(i) / float(SKIRT) + _rng.randf_range(-0.2, 0.2), "out": _rng.randf_range(0.0, 1.0),
			"up": _rng.randf_range(0.0, 1.0), "seed": _rng.randf_range(0.0, TAU)})
	var wind := _rng.randf_range(0.0, TAU)
	_blasts[slot] = {"t": 0.0, "wind": Vector3(cos(wind), 0.0, sin(wind)), "at": at, "reach": reach, "ground": ground, "bits": bits}
	_draw_blast(slot)
	show()
	set_process(true)


# One view of each material, for the warm-up behind the loading cover.
func warm_views() -> Array[Node3D]:
	build()
	var out: Array[Node3D] = []
	for child in get_children():
		var view := child.duplicate() as MultiMeshInstance3D
		var many: MultiMesh = child.multimesh
		var one := MultiMesh.new()
		one.transform_format = many.transform_format
		one.use_colors = many.use_colors
		one.use_custom_data = many.use_custom_data
		one.mesh = many.mesh
		one.instance_count = 1
		one.set_instance_transform(0, Transform3D.IDENTITY)
		view.multimesh = one
		view.top_level = false
		out.append(view)
	return out


func showing() -> int:
	return _blasts.filter(func(b): return b["t"] < _length(b)).size()


# The strongest opacity and the lightest tone anything standing was last drawn with.
func drawn() -> Vector2:
	var out := Vector2.ZERO
	for b in _blasts:
		if b["t"] < _length(b):
			out = Vector2(maxf(out.x, b["strength"]), maxf(out.y, b["light"]))
	return out


# Where the burnt patches lie, as last drawn.
func patches() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for b in _blasts:
		if b["t"] < SCORCH_LIFE and b.has("lies"):
			out.append(b["lies"])
	return out


# The strongest opacity of any smoke that stood in this band above the ground when last drawn.
func covers(from_up: float, to_up: float) -> float:
	var most := 0.0
	for b in _blasts:
		if b["t"] < LIFE:
			for span: Vector3 in b["spans"]:
				if span.x < to_up and span.y > from_up:
					most = maxf(most, span.z)
	return most


func clear() -> void:
	for slot in _blasts.size():
		_blasts[slot]["t"] = LIFE + SCORCH_LIFE
		_hide(slot)
	hide()
	set_process(false)


func _process(delta: float) -> void:
	var live := false
	for slot in _blasts.size():
		var b: Dictionary = _blasts[slot]
		if b["t"] >= _length(b):
			continue
		var rising: bool = b["t"] < LIFE
		b["t"] += delta
		if b["t"] >= _length(b):
			_hide(slot)
			continue
		live = true
		if rising:
			_draw_blast(slot)
		else:
			_draw_scorch(slot, b)
	if ball_at.is_valid():
		_puff_look.set_shader_parameter("ball", ball_at.call())
	visible = live
	set_process(live)


func _length(b: Dictionary) -> float:
	return SCORCH_LIFE if b.get("ground") != null else LIFE


func _draw_blast(slot: int) -> void:
	var b: Dictionary = _blasts[slot]
	var t: float = b["t"]
	var reach: float = b["reach"]
	var at: Vector3 = b["at"]
	var ground = b["ground"]
	var foot: Vector3 = ground["at"] if ground != null else at
	var came := clampf(t / RISE_IN, 0.0, 1.0)
	var thrown := 1.0 - pow(1.0 - clampf(t / 0.34, 0.0, 1.0), 3.0)
	var jumped := 1.0 - pow(1.0 - clampf(t / CLEAR_AT, 0.0, 1.0), 2.0)
	var went_on := 1.0 - pow(1.0 - clampf((t - CLEAR_AT) / (LIFE - CLEAR_AT), 0.0, 1.0), 2.0)
	var strongest := 0.0
	var lightest := 0.0
	var spans := PackedVector3Array()
	for i in PUFFS:
		var bit: Dictionary = b["bits"][i]
		var round_way := Vector3(cos(bit["turn"]), 0.0, sin(bit["turn"]))
		var where: Vector3
		var wide: float
		var tone: Color
		var strength: float
		if i < SKIRT:
			where = foot + round_way * reach * thrown * lerpf(0.75, 1.0, bit["out"]) + Vector3.UP * (0.25 + 0.3 * bit["up"])
			wide = minf(reach * 0.45, DUST_TALL) * lerpf(0.55, 1.0, thrown) * lerpf(0.8, 1.15, bit["up"])
			tone = Palette.SANDSTONE.lerp(Palette.CHARCOAL, 0.15 + 0.2 * bit["out"])
			strength = 0.85 * (1.0 - smoothstep(0.15, 0.5, t))
		elif i < SKIRT + BURST:
			# Pale and hard-edged: the blow itself, over before the machine has moved.
			var hot := clampf(t / BURST_HOLD, 0.0, 1.0)
			where = foot + round_way * reach * 0.45 * bit["out"] * hot + Vector3.UP * (0.5 + reach * 0.4 * bit["up"] * hot)
			wide = reach * lerpf(0.4, 1.0, hot) * lerpf(0.8, 1.15, bit["out"])
			tone = Palette.CHARCOAL.lerp(Palette.SAND, BURST_PALE)
			strength = 0.95 * (1.0 - smoothstep(BURST_HOLD, CLEAR_AT, t))
		else:
			var level := float(i - SKIRT - BURST) / float(HEAD - 1)
			wide = reach * lerpf(0.75, 1.05, level) * lerpf(0.5, 1.0, jumped) * lerpf(0.85, 1.15, bit["up"])
			var under := (CLEAR_UP + 0.1 + wide * 0.5) * jumped
			where = foot + round_way * reach * 0.3 * bit["out"] + b["wind"] * reach * HEAD_DRIFT * went_on * (0.4 + 0.6 * level) \
				+ Vector3.UP * (under + reach * level * (0.6 * jumped + HEAD_CLIMB * went_on))
			# Dark below and pale at the crown, so one end of it stands out on any ground.
			tone = Palette.CHARCOAL.lerp(Palette.SAND, 0.1 + 0.55 * level)
			strength = HEAD_THIN * (1.0 - smoothstep(0.7 + 0.3 * level, LIFE, t))
		tone.a = FlashGuard.info(strength * came)
		strongest = maxf(strongest, tone.a)
		lightest = maxf(lightest, tone.get_luminance())
		spans.append(Vector3(where.y - foot.y - wide * 0.5, where.y - foot.y + wide * 0.5, tone.a))
		var index := slot * PUFFS + i
		_puffs.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * wide * (1.0 if t < LIFE else 0.0)), where))
		_puffs.set_instance_color(index, tone.srgb_to_linear())
		_puffs.set_instance_custom_data(index, Color(bit["seed"], 0.0, 0.0, 0.0))
	b["strength"] = strongest
	b["light"] = lightest
	b["spans"] = spans
	if ground != null:
		_draw_scorch(slot, b)


func _draw_scorch(slot: int, b: Dictionary) -> void:
	var t: float = b["t"]
	var came := clampf(t / RISE_IN, 0.0, 1.0)
	var burnt := Palette.CHARCOAL.darkened(0.35)
	burnt.a = FlashGuard.info(0.78 * came * (1.0 - smoothstep(SCORCH_LIFE * 0.6, SCORCH_LIFE, t)))
	var ground: Dictionary = b["ground"]
	# It goes where the ground it was burnt into goes: the hoist's skips tip under their dust.
	var body := Transform3D.IDENTITY
	if ground["on"] != null:
		if not is_instance_valid(ground["on"]) or not ground["on"].is_inside_tree():
			_scorches.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			return
		body = ground["on"].get_global_transform_interpolated()
	var up: Vector3 = (body.basis * (ground["body_up"] as Vector3)).normalized()
	var at: Vector3 = body * (ground["body_at"] as Vector3)
	var lie := Basis(Quaternion(Vector3.UP, up))
	b["lies"] = Transform3D(lie.scaled(Vector3.ONE * b["reach"] * 1.7), at + up * 0.07)
	_scorches.set_instance_transform(slot, b["lies"])
	_scorches.set_instance_color(slot, burnt.srgb_to_linear())
	_scorches.set_instance_custom_data(slot, Color(b["bits"][0]["seed"], 0.0, 0.0, 0.0))


func _ground(at: Vector3) -> Variant:
	if not is_inside_tree() or get_world_3d() == null:
		return null
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * GROUND_REACH, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return null
	var on := hit["collider"] as Node3D
	var body := on.global_transform.affine_inverse() if on != null else Transform3D.IDENTITY
	return {"at": hit["position"], "up": hit["normal"], "on": on, "body_at": body * (hit["position"] as Vector3),
		"body_up": (body.basis * (hit["normal"] as Vector3)).normalized()}


func _hide(slot: int) -> void:
	var none := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in PUFFS:
		_puffs.set_instance_transform(slot * PUFFS + i, none)
	_scorches.set_instance_transform(slot, none)


func _look(stand: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("stand", stand)
	# The burnt patch lies under the smoke.
	mat.render_priority = PRIORITY if stand > 0.5 else PRIORITY - 1
	return mat


func _square(facing := Basis()) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	for uv: Vector2 in corners:
		st.set_uv(uv)
		st.add_vertex(facing * Vector3(uv.x - 0.5, 0.5 - uv.y, 0.0))
	return st.commit()


func _many(mesh: Mesh, mat: Material, count: int) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.top_level = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Instances move far from the node, so the engine must not cull them by the node's own box.
	view.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	add_child(view)
	return many
