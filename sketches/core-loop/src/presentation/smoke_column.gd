extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Impostor := preload("res://src/presentation/landmark_impostor.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Billows := preload("res://src/presentation/smoke_column.gdshader")
const Plume := preload("res://src/presentation/smoke_plume.gdshader")
const CaveVault := preload("res://src/presentation/cave_vault.gd")
const FlareStack := preload("res://src/presentation/flare_stack.gd")

enum Phase { SLEEPING, AWAKE, CLEARING }

const APPROACH := {"wind": Vector3(-245, 0, -30), "shade": Color("66798d"), "light_side": Color("fff0d0"), "foot": Color("cf6937"), "storm": 0.0}
const PLUMES := {
	1: {
		"rise": Vector3(-470, 850, 50), "wind": Vector3(-145, 0, -30), "width": 2.2, "surge": 0.72,
		"shade": Color("28191b"), "light_side": Color("774332"), "foot": Color("ff891d"), "heat": 1.0, "storm": 0.0,
	},
	2: {"wind": Vector3(110, 0, -30), "shade": Color("171b2d"), "light_side": Color("877e80"), "foot": Color("ff651b"), "storm": 0.0},
	3: {"wind": Vector3(110, 0, -30), "shade": Color("323752"), "light_side": Color("b1c4dd"), "foot": Color("739ebb"), "storm": 1.0},
	4: {"wind": Vector3(60, 0, 40), "width": 0.6, "shade": Color("1a1c2c"), "light_side": Color("6c7488"), "foot": Color("ff8a3c"), "heat": 0.6, "storm": 0.0},
}
# What a landmark with a thin top changes: the smoke starts small at the tip itself and is drawn back over the axis as it climbs.
# `look` is a shader of its own, `billows` how many cards it gets. `night` holds what is different under a night sky. `flare` puts a FlareStack under it: from where, seen from the smoke's home, and how high. `tip` then counts from the pipe's foot.
const TIPS := {
	"spire": {"tip": Vector3(2.7, 2.0, 2.3), "width": 0.6, "neck": 3.5, "crowd": 2.0, "shown": 0.008},
	# Dark smoke off the flame of a flare pipe, which stands on the hoist house between the Dam's two towers.
	"dam": {"look": Plume, "tip": Vector3(-5.0, 38.0, -1.0), "rise": Vector3(-564, 1020, 60), "wind": Vector3(-534, 0, -36), "width": 3.24, "neck": 1.6, "crowd": 1.6, "shown": 0.012, "billows": 48,
		"shade": Color("1c191b"), "light_side": Color("5e4a42"), "foot": Color("1c1614"), "pale": Color("737378"), "lit": 0.05,
		# At night only the flame lights it, so only near its foot. Above it is a shape against the sky.
		"night": {"shade": Color("0a0e18"), "light_side": Color("121a2e"), "foot": Color("7a4c24"), "pale": Color("2a3858"), "lit": 0.055},
		"flare": {"from": Vector3(0, 15, 1.9), "high": 18.0}},
}
# A sky darker than this right overhead is a night sky. The Dam's nights stay under 0.15, its days over 0.33.
const NIGHT_SKY := 0.25
const BILLOWS := 18
const CLEAR_S := 6.0
const RISE := Vector3(0, 330, 0)
const SIGHT_M := 150.0
const EDGE_IN_M := 10.0
const CARD_SIZE := Vector2(420.0, 120.0)
const CARD_SINK := 0.12
const CARD_COLS := 24
const CARD_HAZE := Color("9eb0bd")
const TERRACOTTA := Color("b8664a")
const FLUME_WATER := Color("4fa9a6")
const TRESTLE := Color("4a3a30")
const CARD_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION.z = POSITION.w * 0.999999;
#else
	POSITION.z = 0.0;
#endif
}
void fragment() {
	float edge_x = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float edge_y = smoothstep(0.0, 0.28, UV.y) * smoothstep(1.0, 0.56, UV.y);
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(edge_x * edge_y * 0.42, 0.0, 0.42);
}
"""
const CARD_PRIORITY := -2
const COLUMN_PRIORITY := -1

const CARD_SHADER_META := "_smoke_card_shader"

var home := Vector3.ZERO
var radius := 0.0
var view: MeshInstance3D
var card: MeshInstance3D
var flare: FlareStack
var card_home := Transform3D.IDENTITY
var card_radius := 0.0
var _material: ShaderMaterial
var _stage: int
var _phase := Phase.SLEEPING
var _pressure := 0.0
var _travel := 0.0
var _release := 0.0
var _storm := 0.0
var _rise := RISE
var _wind := Vector3.ZERO
var _billows := BILLOWS


static func enter_stage(ctx, stage: int) -> void:
	if ctx.get("terrain") == null or not ctx.terrain.has_method("map_for"):
		return
	var map = ctx.terrain.map_for(stage)
	if map == null or not "park" in map or map.park.is_empty():
		return
	var world: int = ctx.stages.world_of(stage)
	if not PLUMES.has(world):
		return
	var root: Node3D = ctx.terrain.geometry_root(stage)
	var column = root.get_node_or_null("WardenSmoke")
	# Under a roof the smoke only shows through the hole right above, end on, as a ball in the sky.
	if column == null and not CaveVault.PARKS.has(map.park.map):
		# The approach points to the next destination. The fight is at the landmark.
		var top: Array = map.park.landmark.sight_top
		var stack: Dictionary = map.park.landmark.get("smoke", {})
		column = new()
		column.name = "WardenSmoke"
		column.home = Vector3(top[0], top[1] - 16.0, top[2]) if stack.is_empty() else _vec(stack.at)
		column._build()
		root.add_child(column)
	# A run that goes on after its Warden fell finds the sky clear.
	var won: bool = ctx.get("given") != null and ctx.given.taken(ctx.flow.WARDEN_BEATEN)
	var look := WorldLook.stage_look(stage, world, map.park.map, map.park, ctx.flow.stage_look_id())
	var angles: Vector3 = look.sun_rotation
	var sun := Basis.from_euler(angles * (PI / 180.0)).z
	if column != null:
		var plume: Dictionary = PLUMES[world].merged(TIPS.get(map.park.landmark.kind, {}), true)
		if (look.get("grade", {}).get("top", Color.WHITE) as Color).get_luminance() < NIGHT_SKY:
			plume.merge(plume.get("night", {}), true)
		column.start(ctx.events, stage, _plume_of(plume, map.park.landmark.get("smoke", {})), sun, won)
	var approach = root.get_node_or_null("SpillwayScenery/SmokeColumn")
	if approach != null:
		approach.start(ctx.events, stage, APPROACH, sun, won)


# A landmark whose row names a chimney smokes from there, as high and as wide as that chimney draws.
static func _plume_of(plume: Dictionary, stack: Dictionary) -> Dictionary:
	if stack.is_empty():
		return plume
	return plume.merged({"rise": Vector3.UP * float(stack.rise_m), "wind": _vec(stack.wind),
		"width": float(stack.width), "foot": Color(String(stack.foot))}, true)


static func _vec(from: Array) -> Vector3:
	return Vector3(from[0], from[1], from[2])


func start(events, stage: int, plume: Dictionary, sun: Vector3, won := false) -> void:
	_stage = stage
	_phase = Phase.SLEEPING
	_pressure = 0.0
	_travel = 0.0
	_release = 0.0
	_storm = plume.storm
	_rise = plume.get("rise", RISE)
	_wind = plume.wind
	var width: float = plume.get("width", 1.0)
	var surge: float = plume.get("surge", 0.23)
	_material.shader = plume.get("look", Billows)
	var billows: int = plume.get("billows", BILLOWS)
	if billows != _billows:
		_billows = billows
		view.mesh = column_mesh(billows)
	_material.set_shader_parameter("cards", float(billows))
	_material.set_shader_parameter("rise", _rise)
	_material.set_shader_parameter("width", width)
	_material.set_shader_parameter("surge", surge)
	_material.set_shader_parameter("heat", plume.get("heat", 0.0))
	_material.set_shader_parameter("wind", _wind)
	_material.set_shader_parameter("tip", plume.get("tip", Vector3.ZERO) + plume.get("flare", {}).get("from", Vector3.ZERO))
	_material.set_shader_parameter("neck", plume.get("neck", 14.0))
	_material.set_shader_parameter("crowd", plume.get("crowd", 1.0))
	_material.set_shader_parameter("shown", plume.get("shown", 0.05))
	# Include the final drift of the released steam and the expanded billboard corners.
	var end := _rise + _wind * 1.74 + Vector3.UP * 72.0
	var margin := 110.0 * width * (1.0 + surge)
	view.custom_aabb = AABB(Vector3.ZERO, end).abs().grow(margin)
	radius = end.length() + margin * 1.4
	view.show()
	for key in ["shade", "light_side", "foot"]:
		_material.set_shader_parameter(key, plume[key])
	for key in ["pale", "lit"]:
		_material.set_shader_parameter(key, plume.get(key))
	_material.set_shader_parameter("to_sun", sun)
	if plume.has("flare"):
		if flare == null:
			flare = FlareStack.new()
			flare.build(plume.flare.high)
			flare.top_level = true
			add_child(flare)
		flare.transform = Transform3D(Basis.IDENTITY, home + plume.flare.from)
		flare.start(won)
	if not events.warden_engaged.is_connected(_engage):
		events.warden_engaged.connect(_engage)
		events.beacon_unsealed.connect(_clear)
	if won:
		_phase = Phase.CLEARING
		_release = 1.0
		view.hide()
		return
	advance(0.0)


func _engage(stage: int) -> void:
	if stage == _stage and _phase == Phase.SLEEPING:
		_phase = Phase.AWAKE


func _clear(stage: int) -> void:
	if stage == _stage:
		_phase = Phase.CLEARING


func advance(delta: float) -> void:
	if _release >= 1.0:
		return
	var motion := 0.025 if MotionPrefs.reduced_motion else 1.0
	if _phase == Phase.AWAKE:
		_pressure = move_toward(_pressure, 1.0, delta / 1.25)
	elif _phase == Phase.CLEARING:
		_release = minf(1.0, _release + delta / CLEAR_S)
		if is_equal_approx(_release, 1.0):
			_release = 1.0
			view.hide()
	_travel = fmod(_travel + delta * motion * lerpf(0.017, 0.045, _pressure), 1.0)
	if flare != null:
		flare.burn(delta, _pressure, _release * CLEAR_S)
	var glow := maxf(0.0, 1.0 - absf(fmod(_travel * 5.0, 1.0) - 0.5) * 14.0)
	_material.set_shader_parameter("lightning", FlashGuard.spike(0.0, _storm * glow * glow * motion))
	_material.set_shader_parameter("motion", motion)
	_material.set_shader_parameter("travel", _travel)
	_material.set_shader_parameter("pressure", _pressure)
	_material.set_shader_parameter("release", _release)


static func _cached_shader(meta_key: String, source: String) -> Shader:
	var loop := Engine.get_main_loop()
	if loop != null and loop.has_meta(meta_key):
		var cached: Variant = loop.get_meta(meta_key)
		if cached is Shader:
			return cached as Shader
	var shader := Shader.new()
	shader.code = source
	if loop != null:
		loop.set_meta(meta_key, shader)
	return shader


static func place(parent: Node3D, map, height: Callable) -> Node3D:
	if not "approach" in map or map.approach.is_empty() or not map.approach.has("smoke"):
		return null
	var smoke: Vector2 = map.approach["smoke"]
	var edge := ParkTerrain.HALF - EDGE_IN_M
	var column := new()
	column.name = "SmokeColumn"
	column.home = Vector3(smoke.x, float(height.call(Vector2(clampf(smoke.x, -edge, edge), clampf(smoke.y, -edge, edge)))), smoke.y)
	column._build(0.32)
	column._build_card(map, height, edge)
	parent.add_child(column)
	return column


func sight_point(fraction := SIGHT_M / RISE.y) -> Vector3:
	return home + _rise * fraction + _wind * fraction * fraction


func _build(strength := 1.0) -> void:
	view = MeshInstance3D.new()
	view.name = "Column"
	view.top_level = true
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.mesh = column_mesh()
	_material = ShaderMaterial.new()
	_material.shader = Billows
	_material.set_shader_parameter("erosion", FxLibrary.erosion_atlas())
	_material.set_shader_parameter("strength", strength)
	_material.render_priority = COLUMN_PRIORITY
	view.material_override = _material
	add_child(view)
	view.transform = Transform3D(Basis.IDENTITY, home)


func _build_card(map, height: Callable, edge: float) -> void:
	var park = map.get("park") if map is Object else null
	var approach = park.get("approach", {}) if park is Dictionary else {}
	var row = approach.get("far_card") if approach is Dictionary else null
	if not row is Dictionary:
		return
	var at := Vector2(float(row["at"][0]), float(row["at"][1]))
	var size := CARD_SIZE
	if row.has("size"):
		size = Vector2(float(row["size"][0]), float(row["size"][1]))
	var yaw := deg_to_rad(float(row.get("yaw_deg", 0.0)))
	var foot := float(height.call(Vector2(clampf(at.x, -edge, edge), clampf(at.y, -edge, edge))))
	if absf(at.x) > edge and absf(at.y) > edge:
		foot = minf(foot, minf(
			float(height.call(Vector2(0.0, clampf(at.y, -edge, edge)))),
			float(height.call(Vector2(clampf(at.x, -edge, edge), 0.0)))))
	if (absf(at.x) > edge or absf(at.y) > edge) and foot > 80.0:
		return
	card = MeshInstance3D.new()
	card.name = "FarCard"
	card.top_level = true
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.mesh = far_card_mesh(size)
	var material := ShaderMaterial.new()
	material.shader = _cached_shader(CARD_SHADER_META, CARD_SHADER)
	material.render_priority = CARD_PRIORITY
	card.material_override = material
	add_child(card)
	for v: Vector3 in card.mesh.get_faces():
		card_radius = maxf(card_radius, v.length())
	card_home = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, foot - size.y * CARD_SINK, at.y))
	card.transform = card_home


static func far_card_mesh(size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := size.x
	var h := size.y
	var ridge := TERRACOTTA.lightened(0.18).lerp(CARD_HAZE, 0.72)
	var wall := TERRACOTTA.lerp(CARD_HAZE, 0.42)
	var shade := TERRACOTTA.darkened(0.3).lerp(CARD_HAZE, 0.38)
	_profile(st, w, h, func(t: float) -> float: return h * (0.86 + 0.08 * sin(t * 7.0 + 1.3) + 0.04 * sin(t * 19.0)), ridge, ridge, -2.0)
	_profile(st, w, h, func(t: float) -> float: return h * (0.62 + 0.1 * _step(sin(t * 5.0 + 0.4)) + 0.05 * _step(sin(t * 13.0))), shade, wall, 0.0)
	var water := FLUME_WATER.lerp(CARD_HAZE, 0.3)
	var lip := Palette.TURQUOISE.lightened(0.15).lerp(CARD_HAZE, 0.3)
	var chute := [Vector2(-0.3, 0.6), Vector2(-0.14, 0.53), Vector2(0.03, 0.48), Vector2(0.17, 0.38), Vector2(0.27, 0.24), Vector2(0.33, 0.14)]
	for i in range(chute.size() - 1):
		var a: Vector2 = chute[i] * Vector2(w, h)
		var b: Vector2 = chute[i + 1] * Vector2(w, h)
		_quad(st, Vector3(a.x, a.y - h * 0.055, 1.0), Vector3(b.x, b.y - h * 0.055, 1.0), Vector3(b.x, b.y, 1.0), Vector3(a.x, a.y, 1.0), water, h)
		_quad(st, Vector3(a.x, a.y, 1.2), Vector3(b.x, b.y, 1.2), Vector3(b.x, b.y + h * 0.012, 1.2), Vector3(a.x, a.y + h * 0.012, 1.2), lip, h)
		if i > 0:
			var x := a.x
			_quad(st, Vector3(x - w * 0.004, 0.0, 0.6), Vector3(x + w * 0.004, 0.0, 0.6), Vector3(x + w * 0.004, a.y - h * 0.05, 0.6), Vector3(x - w * 0.004, a.y - h * 0.05, 0.6), TRESTLE, h)
	return st.commit()


static func _step(x: float) -> float:
	return clampf(x * 3.0, -1.0, 1.0)


static func _profile(st: SurfaceTool, w: float, h: float, top: Callable, low: Color, high: Color, z: float) -> void:
	for k in CARD_COLS:
		var t0 := float(k) / CARD_COLS
		var t1 := float(k + 1) / CARD_COLS
		var x0 := (t0 - 0.5) * w
		var x1 := (t1 - 0.5) * w
		var e0 := _taper(t0)
		var e1 := _taper(t1)
		var y0: float = float(top.call(t0)) * e0
		var y1: float = float(top.call(t1)) * e1
		var mid := high.lerp(low, 0.35)
		_quad(st, Vector3(x0, 0.0, z), Vector3(x1, 0.0, z), Vector3(x1, h * 0.3 * e1, z), Vector3(x0, h * 0.3 * e0, z), low, h, w)
		_quad(st, Vector3(x0, h * 0.3 * e0, z), Vector3(x1, h * 0.3 * e1, z), Vector3(x1, y1, z), Vector3(x0, y0, z), mid if k % 2 == 0 else high, h, w)


static func _taper(t: float) -> float:
	return smoothstep(0.0, 1.0, clampf(minf(t, 1.0 - t) * 4.0, 0.0, 1.0))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, h := 120.0, w := 420.0) -> void:
	st.set_color(Color(color.srgb_to_linear(), 1.0))
	for v in [a, b, c, a, c, d]:
		st.set_uv(Vector2(clampf(v.x / maxf(w, 1.0) + 0.5, 0.0, 1.0), clampf(v.y / maxf(h, 1.0), 0.0, 1.0)))
		st.add_vertex(v)


static func column_mesh(billows := BILLOWS) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in billows:
		var h := float(i) / billows
		var seed := Vector2(fmod(i * 2.4, TAU), fmod(i * 0.618, 1.0))
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			st.set_uv(uv)
			st.set_uv2(seed)
			st.add_vertex(Vector3(uv.x - 0.5, h, uv.y - 0.5))
	return st.commit()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	advance(delta)
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	if camera != null:
		show_for(camera.global_position, camera.far)


func show_for(eye: Vector3, far: float) -> Transform3D:
	var at := Impostor.about_eye(Transform3D(Basis.IDENTITY, home), radius, eye, far)
	view.global_transform = at
	if card != null:
		card.global_transform = Impostor.about_eye(card_home, card_radius, eye, far)
	return at
