extends Node3D

# What a fender field looks like: an iron post with a coil round its foot, a bound timber drum on it, a worn cream skin
# stretched over its top, and a cream flag that stands up once the drum has been struck. The struck skin dents, swings
# back and throws off the dust that lay on it. Built once; a frame only moves it.

const Craft := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Shower := preload("res://src/world/salvage_shower.gd")

const VIEW_END_M := 600.0
# Low enough that the ball meets the barrel and not the spring under it.
const DRUM_LOW := 0.9
const DRUM_TALL := 5.2
const CAP_Y := 6.3
const COILS := 4
const LEAN_G := 95.0
const LEAN_DAMP := 2.6
const LEAN_MAX := 1.05
const LEAN_KICK := 9.5
const HOP_MPS := 11.0
const HOP_G := 34.0
const SIGN_LEAN := 0.5
# A struck drum is behind the player at once. The ones still waiting hop in turn ahead, where the player looks.
const CALL_MPS := 8.0
const CALL_AFTER_S := 0.15
const CALL_GAP_S := 0.12
const FLAG_S := 0.18
const FLAG_DOWN := -2.6
# A drum never fills the picture of the player who struck it.
const LENS_M := 5.0
# The skin's own answer, in metres over the hoop: flat at the hit, swung out, at rest again.
const SKIN_R := 1.42
const SKIN_REST := 0.3
const SKIN_FLAT := 0.03
const SKIN_OUT := 1.25
const SKIN_S := 0.2
const SKIN_OUT_AT := 0.4
const DUST_S := 0.34
const DUST_PUFFS := 34
const DUST_FROM_R := 1.7
const DUST_REACH_M := 1.7
const DUST_RISE_M := 0.75
const DUST_JUMP := 9.0
const DUST_SIZE := Vector2(0.9, 1.9)
# The ground here, dried on the skin.
const DUST_TINT := Color(0.80, 0.62, 0.42)


class Drum extends Node3D:
	var head: Node3D
	var flag: Node3D
	var skin: Node3D
	var dust: MultiMeshInstance3D
	# Since the last hit on this drum.
	var struck := INF
	var rest := Vector2.ZERO
	var lean := Vector2.ZERO
	var spin := Vector2.ZERO
	var hop := 0.0
	var rise := 0.0
	var up := false
	var raised := 0.0
	var call := 0.0


var _drums: Array[Drum] = []


# `leaning` holds the way a drum leans at rest, by its number.
func build(feet: Array[Vector3], leaning: Dictionary, dress: Callable) -> void:
	name = "FenderView"
	for i in feet.size():
		var drum := Drum.new()
		drum.name = "Fender%d" % (i + 1)
		add_child(drum)
		drum.position = feet[i]
		_shape(drum, dress, leaning.has(i))
		if leaning.has(i):
			var way: Vector3 = leaning[i]
			drum.rest = Vector2(way.x, way.z) * SIGN_LEAN
			drum.lean = drum.rest
		_drums.append(drum)
		_skin(drum)
		_pose(drum)


func _shape(drum: Drum, dress: Callable, is_sign: bool) -> void:
	var iron: Material = dress.call("penstock_iron")
	var rubber := Craft.weathered_material(Palette.CHARCOAL, 0.95, 0.0)
	var cream := Craft.weathered_material(Palette.LEDGER_CREAM, 0.8, 0.0)
	_part(drum, _cyl("post", 0.28, 0.28, 3.2), iron, 1.4)
	for k in COILS:
		_part(drum, _cyl("coil", 0.72, 0.72, 0.16), iron, 0.3 + k * 0.3)
	drum.head = Node3D.new()
	drum.add_child(drum.head)
	_part(drum.head, _cyl("drum", 1.5, 1.6, DRUM_TALL), dress.call("timber_beam"), DRUM_LOW + DRUM_TALL * 0.5)
	for k in 3:
		_part(drum.head, _cyl("band", 1.78, 1.78, 0.5), rubber, DRUM_LOW + 0.5 + k * 2.0)
	_part(drum.head, _cyl("cap", 1.75, 1.6, 0.5), cream, CAP_Y)
	drum.skin = _part(drum.head, Craft.cached_mesh("fender_skin", _stretch_skin), cream, CAP_Y + 0.24)
	drum.dust = _ring_of_dust()
	drum.dust.position.y = CAP_Y + 0.25
	drum.head.add_child(drum.dust)
	if is_sign:
		return
	drum.flag = Node3D.new()
	drum.flag.position.y = CAP_Y + 0.2
	drum.head.add_child(drum.flag)
	_part(drum.flag, _cyl("staff", 0.09, 0.09, 2.4), iron, 1.2)
	var cloth := _part(drum.flag, Craft.cached_mesh("fender_flag", _cut_flag), cream, 1.75)
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _cyl(key: String, low: float, high: float, tall: float) -> ArrayMesh:
	return Craft.cached_mesh("fender_" + key, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Craft.bevel_cyl(st, Vector3.ZERO, low, high, tall, 20, minf(0.08, tall * 0.2))
		return st.commit())


# A stiff pennant, thick enough to be seen from both sides.
static func _cut_flag() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Craft.bevel_box(st, Vector3(0.75, 0.0, 0.0), Vector3(1.5, 0.95, 0.06), 0.02)
	return st.commit()


# A shallow dome one metre high; its height is what a frame changes.
static func _stretch_skin() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 5
	const SIDES := 24
	for ring in RINGS + 1:
		var out := float(ring) / RINGS
		for side in SIDES + 1:
			var turn := TAU * side / SIDES
			var way := Vector3(cos(turn), 0.0, sin(turn))
			st.set_normal((way * 2.0 * out / SKIN_R + Vector3.UP).normalized())
			st.set_uv(Vector2(way.x, way.z) * out)
			st.add_vertex(way * out * SKIN_R + Vector3.UP * (1.0 - out * out))
	for ring in RINGS:
		for side in SIDES:
			var a := ring * (SIDES + 1) + side
			var b := a + SIDES + 1
			for k: int in [a, a + 1, b, b, a + 1, b + 1]:
				st.add_index(k)
	st.generate_tangents()
	return st.commit()


static func _ring_of_dust() -> MultiMeshInstance3D:
	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_colors = true
	puffs.mesh = Craft.cached_mesh("fender_dust", func() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, QuadMesh.new().get_mesh_arrays())
		return mesh)
	puffs.instance_count = DUST_PUFFS
	var view := MultiMeshInstance3D.new()
	view.multimesh = puffs
	view.material_override = Craft.cached_material("fender_dust", _dust_material)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3(-5.0, -2.0, -5.0), Vector3(10.0, 5.0, 10.0))
	view.visible = false
	return view


static func _dust_material() -> Material:
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.85))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var soft := GradientTexture2D.new()
	soft.width = 32
	soft.height = 32
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = fade
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft
	return mat


func _part(parent: Node3D, mesh: ArrayMesh, mat: Material, y: float) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	view.position.y = y
	view.visibility_range_end = VIEW_END_M
	parent.add_child(view)
	return view


# `away` points from the ball to the drum. Struck dead on it goes the way the ball goes.
func strike(i: int, away: Vector3, velocity: Vector3, flag_up: bool) -> void:
	var drum := _drums[i]
	var way := Vector2(velocity.x, velocity.z).normalized()
	var off := (Vector2(away.x, away.z).normalized() + way).normalized()
	var calm := 0.45 if MotionPrefs.reduced_motion else 1.0
	drum.spin += off * LEAN_KICK * calm
	drum.rise = HOP_MPS * calm
	drum.struck = 0.0
	_skin(drum)
	if flag_up and not drum.up:
		drum.up = true
		_call_next()


func _call_next() -> void:
	var after := CALL_AFTER_S
	for drum in _drums:
		if drum.flag != null and not drum.up:
			drum.call = after
			after += CALL_GAP_S


func stand_up() -> void:
	for drum in _drums:
		drum.up = false
		drum.raised = 0.0
		drum.call = 0.0
		drum.struck = INF
		_skin(drum)
		_pose(drum)


func stand_won() -> void:
	for drum in _drums:
		if drum.flag != null:
			drum.up = true
			drum.raised = 1.0
			_pose(drum)


# The last flag: every drum hops, and throws a spray of scrap.
func cheer() -> void:
	for drum in _drums:
		if drum.flag == null:
			continue
		drum.rise = HOP_MPS * (0.45 if MotionPrefs.reduced_motion else 1.0)
		Shower.spill(self, drum.position + Vector3.UP * CAP_Y)


func step(delta: float, eye: Vector3) -> void:
	for drum in _drums:
		drum.visible = eye == Vector3.INF or Vector2(eye.x - drum.position.x, eye.z - drum.position.z).length() > LENS_M
		if drum.call > 0.0:
			drum.call -= delta
			if drum.call <= 0.0:
				drum.rise = CALL_MPS * (0.45 if MotionPrefs.reduced_motion else 1.0)
		if drum.struck < INF:
			drum.struck = drum.struck + delta if drum.struck < maxf(SKIN_S, DUST_S) else INF
			_skin(drum)
		if drum.up and drum.raised < 1.0:
			drum.raised = minf(1.0, drum.raised + delta / FLAG_S)
		elif drum.spin == Vector2.ZERO and drum.rise == 0.0 and drum.hop == 0.0:
			continue
		drum.spin += (drum.rest - drum.lean) * LEAN_G * delta
		drum.spin *= exp(-LEAN_DAMP * delta)
		drum.lean = (drum.lean + drum.spin * delta).limit_length(LEAN_MAX)
		drum.rise -= HOP_G * delta
		drum.hop = maxf(0.0, drum.hop + drum.rise * delta)
		if drum.hop == 0.0:
			drum.rise = maxf(0.0, -drum.rise * 0.35) if drum.rise < -2.0 else 0.0
		if drum.spin.length() < 0.02 and drum.lean.distance_to(drum.rest) < 0.004:
			drum.spin = Vector2.ZERO
			drum.lean = drum.rest
		_pose(drum)


# How far the skin stands over its hoop, `at` seconds after a hit.
static func skin_over(at: float) -> float:
	var t := at / SKIN_S
	if t >= 1.0:
		return SKIN_REST
	if t < SKIN_OUT_AT:
		return lerpf(SKIN_FLAT, SKIN_OUT, smoothstep(0.0, SKIN_OUT_AT, t))
	return lerpf(SKIN_OUT, SKIN_REST, smoothstep(SKIN_OUT_AT, 1.0, t))


func _skin(drum: Drum) -> void:
	var over := skin_over(drum.struck)
	drum.skin.scale.y = lerpf(SKIN_REST, over, 0.45 if MotionPrefs.reduced_motion else 1.0)
	drum.dust.visible = drum.struck < DUST_S
	if not drum.dust.visible:
		return
	var gone := 1.0 - exp(-DUST_JUMP * drum.struck)
	var tint := Color(DUST_TINT, 0.95 * (1.0 - smoothstep(0.35, 1.0, drum.struck / DUST_S)))
	for k in DUST_PUFFS:
		# Every other puff flies a little lower and shorter, so the ring looks thrown and not drawn.
		var odd := 0.7 if k % 2 == 1 else 1.0
		var turn := TAU * k / DUST_PUFFS
		var out := DUST_FROM_R + DUST_REACH_M * gone * odd
		var size := lerpf(DUST_SIZE.x, DUST_SIZE.y, gone) * odd
		drum.dust.multimesh.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(cos(turn) * out, DUST_RISE_M * gone * odd, sin(turn) * out)))
		drum.dust.multimesh.set_instance_color(k, tint)


# The post bends from its foot, and the drum rides up it on the coil.
func _pose(drum: Drum) -> void:
	var turn := drum.lean.length()
	drum.basis = Basis(Vector3(drum.lean.y, 0.0, -drum.lean.x).normalized(), turn) if turn > 0.0001 else Basis.IDENTITY
	drum.head.position.y = drum.hop
	if drum.flag != null:
		drum.flag.visible = drum.raised > 0.0
		drum.flag.rotation.z = FLAG_DOWN * (1.0 - smoothstep(0.0, 1.0, drum.raised))
