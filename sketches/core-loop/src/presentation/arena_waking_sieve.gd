extends Node3D

const Floors := preload("res://src/boss/waking_floors.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const Stage := preload("res://src/boss/waking_stage.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")

const Win := preload("res://src/presentation/arena_waking_win.gd")
const Machine := preload("res://src/presentation/arena_waking_machine.gd")
const HelpArrow := preload("res://src/presentation/help_arrow.gd")
const Cracks := preload("res://src/presentation/arena_waking_cracks.gd")

var _machine := Machine.new()
var _cracks := Cracks.new()
# What the shader of the deck draws round each strike point: where, whole or broken, how bright.
var _rings: Array[Vector4] = []
var _rings_on := 0
var _dial := -1
var _boards: Array[Node3D] = []
var _board_frames: Array[Transform3D] = []
var _crown: Node3D
var leaves := {}
var _tools: Node3D
var _hump: Node3D
var _bolt: Node3D
var _broom: Node3D
var _slab: Node3D
var _brood: Array[Node3D] = []
var _flung := {}
var _ramp: StaticBody3D
var _chips: Array[Node3D] = []
var _burst := Vector3.ZERO
var _life := 0.0
var _duration := 0.0
var _iron := _metalwork("quarry_iron")
# Worn cream paint is the one sign for what the player can use: the leaves' rings, which the
# deck's own shader draws, the ramp, the help. Lit, it says that this one can go now.
var _paint := _worn_cream(0.22)
var _paint_lit := _worn_cream(0.95)
var _dark := _metalwork("basalt_stone")


const Props := preload("res://src/core/craft_prop_meshes.gd")
const Dig := preload("res://src/presentation/dig_scenery.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const SKINS := [
	{"slot": "quarry_iron", "pitch": 1.08, "gauge": 0.20, "color": Color("d0efff")},
	{"slot": "timber_strut", "pitch": 1.65, "gauge": 0.44, "color": Color("fff4c2")},
	{"slot": "basalt_stone", "pitch": 3.2, "gauge": 0.87, "color": Color("b3bfcc")},
]
const PAIRS := 12
const DRUM_YIELDS := 3.0
# How high the bars bow over the drum, and how much of that goes when they are pressed.
const BOW := 1.78
const YIELDS := 0.85
# How much of the glow is left under a marked bite.
const EMBERS := 0.12
const OPEN_HOLDS := 0.4
const BEAT := 0.7
const ROW := 16
const LOOSE := 42
const CURLS := 8
const CURL_STEPS := 8
const DRUM_HEIGHT := 10.5
# How far the last bolt goes in, down onto the planks.
const BOLT_DRIVEN := 1.8
var _curls: Array[MeshInstance3D] = []
var _curl_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _planks: StandardMaterial3D
var _iron_vc: StandardMaterial3D
var _planks_vc: StandardMaterial3D
var _dark_vc: StandardMaterial3D
var _hot_dim: StandardMaterial3D
var _tip: Node3D
var _shell: Node3D
var _clutch: Node3D
var _pressed := 0.0
var _ember := 1.0
# How far the whole floor shows that it can go, how hard it is shaken by that, and how long it still holds on.
var _cart_was: Array[Vector3] = []
var _cart_look: Array[float] = []
var _open: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _beat := 0.0
var _open_left: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _ore: Array[Node3D] = []
var _bolts: Array[Node3D] = []
var _teeth: Array[Node3D] = []
var _row: Array[Node3D] = []
var _loose: MultiMeshInstance3D
var _spots: MultiMeshInstance3D
var _loose_at: Array[Transform3D] = []
var _dust: Array[Node3D] = []
var _guide := HelpArrow.new()
var _chute: Node3D
var _deck_mesh: ArrayMesh
var _win := Win.new()
var _hopped := 0.0
var _puffs: Array[CPUParticles3D] = []
var _puff := 0
var _answer := -1
var _answer_left := 0.0


static func _worn_cream(glow: float) -> StandardMaterial3D:
	var mat := Palette.solid(Color("e6d6a8"), glow)
	mat.roughness = 0.86
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _metalwork(slot: String) -> StandardMaterial3D:
	var cfg: Dictionary = Dig.NB3_W2_PBR[slot]
	var path := "res://assets/textures/pbr/%s" % cfg.prefix  # gone-name-ok
	var mat := StandardMaterial3D.new()
	mat.resource_name = slot
	mat.albedo_texture = load(path + "_albedo.png")
	mat.normal_enabled = true
	mat.normal_texture = load(path + "_normal.png")
	mat.normal_scale = cfg.normal
	mat.roughness_texture = load(path + "_roughness.png")
	mat.roughness = cfg.rough
	mat.metallic = cfg.metal
	mat.albedo_color = cfg.tint
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / cfg.tile
	return mat


func _surface(k: int) -> ShaderMaterial:
	var data: Dictionary = SKINS[k - 1]
	var skin: StandardMaterial3D = [_iron, _planks, _dark][k - 1]
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/presentation/arena_waking_sieve.gdshader")
	m.set_shader_parameter("stone", skin.albedo_texture)
	m.set_shader_parameter("surface_normal", skin.normal_texture)
	m.set_shader_parameter("rough", skin.roughness_texture)
	m.set_shader_parameter("metal", skin.metallic)
	m.set_shader_parameter("tile", Dig.NB3_W2_PBR[data.slot].tile)
	m.set_shader_parameter("pitch", data.pitch)
	m.set_shader_parameter("gauge", data.gauge)
	m.set_shader_parameter("tint", data.color)
	m.set_shader_parameter("pattern", k)
	m.set_shader_parameter("below", Cracks.PALE)
	m.set_shader_parameter("paint", _paint_lit.albedo_color)
	m.set_shader_parameter("open_colour", EventKinds.state_color("open"))
	m.set_shader_parameter("strength", Guard.info(1.0))
	return m


static func prepare_models() -> void:
	Machine.prepare_models()


static func warm_models() -> bool:
	return Machine.warm_models()


static func settle_models() -> void:
	Machine.settle_models()


func _vc_mat(base: StandardMaterial3D, rough := -1.0, metal := -1.0) -> StandardMaterial3D:
	var m := base.duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	m.uv1_world_triplanar = false
	if rough >= 0.0:
		m.roughness = rough
	if metal >= 0.0:
		m.metallic = metal
	return m


func _load_waking_glb(stem: String) -> PackedScene:
	return Machine.take_model(stem)


func _put_waking_glb(stem: String, parent: Node3D, at := Vector3.ZERO, fade := false) -> Node3D:
	var packed := _load_waking_glb(stem)
	if packed == null:
		push_error("arena_waking_sieve: missing GLB " + stem)
		return Node3D.new()
	var node := packed.instantiate() as Node3D
	parent.add_child(node)
	node.position = at
	var iron_m := _debris_finish(_iron_vc) if fade else _iron_vc
	var wood_m := _debris_finish(_planks_vc) if fade else _planks_vc
	var rock_m := _debris_finish(_dark_vc) if fade else _dark_vc
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for s in view.mesh.get_surface_count():
			var mat := view.mesh.surface_get_material(s)
			var slot := String(mat.resource_name) if mat != null else ""
			if slot == "lamp":
				view.set_surface_override_material(s, _hot_dim)
			elif slot == "timber":
				view.set_surface_override_material(s, wood_m)
			elif slot == "rock":
				view.set_surface_override_material(s, rock_m)
			else:
				view.set_surface_override_material(s, iron_m)
	return node


func _ensure_vc_mats() -> void:
	if _iron_vc != null:
		return
	if _planks == null:
		_planks = _metalwork("timber_strut")
	_iron_vc = _vc_mat(_iron, 0.58, 0.50)
	_planks_vc = _vc_mat(_planks)
	_dark_vc = _vc_mat(_dark)
	_hot_dim = Palette.solid(Color("ff8736"), 0.92)


func _tool_detail() -> void:
	_ensure_vc_mats()
	# Armoured Ø15 m drum + Ø8 m Crown + 12 moving teeth + 12 crisp hex pins from waking_crown_back.glb
	var crown_glb := _put_waking_glb("waking_crown_back", _hump)
	var shell_nd := crown_glb.find_child("Shell", true, false) as Node3D
	_shell = shell_nd if shell_nd != null else Node3D.new()
	var crown_nd := crown_glb.find_child("Crown", true, false) as Node3D
	_crown = crown_nd if crown_nd != null else Node3D.new()
	_tip = _nut(_crown, 0.1, Vector3.UP * 1.43, _iron_vc)
	_tip.visible = false
	for i in PAIRS:
		var tn := crown_glb.find_child("Tooth_%d" % i, true, false) as Node3D
		if tn != null:
			_teeth.append(tn)
		var pn := crown_glb.find_child("Pin_%d" % i, true, false) as Node3D
		if pn != null:
			_bolts.append(pn)
		var axis := Vector3.BACK.rotated(Vector3.UP, TAU * i / PAIRS)
		var speck := _nut(_hump, 0.16 + 0.07 * (i % 3), axis * 4.7, _dark)
		_dust.append(speck)
	# Loose ore rides the grating, rising in a wave above the travelling head.
	for i in 48:
		var side := 0.15 + 0.19 * fposmod(i * 0.618, 1.0)
		var rock := _box(_tools, Vector3(side * 1.5, side, side), Vector3.ZERO, _dark if i % 4 else _iron)
		rock.rotation = Vector3(i, i * 1.3, i * 0.35)
		_ore.append(rock)
	# Cast knuckle, telescoping spars, 18 m timber brush, and 24 spring tines from waking_broom.glb
	var broom_glb := _put_waking_glb("waking_broom", _broom)
	# It stops to turn, and may do so right between the eye and the ball.
	ClearViewProps.mark(broom_glb)
	var ck := broom_glb.find_child("Clutch", true, false) as Node3D
	_clutch = ck if ck != null else Node3D.new()
	_chute = _put_waking_glb("waking_chute", _tools, Vector3(0.0, 0.0, 32.6))
	add_child(_guide)
	for side in [-1, 1]:
		_box(_guide, Vector3(2.7, 0.38, 0.46), Vector3(side * 1.0, 0, 0), _paint_lit).rotation.z = side * 0.66


func _working(f: Floors, k: int) -> void:
	var t := f.age if not Motion.reduced_motion else 0.0
	var warn := f.bite_left > 0.0
	_shell.rotation.y = t * 0.46
	_crown.rotation.y = 0.65 * t + f.bite_rise * 2.3
	_crown.position.y = 0.55 + 1.55 * smoothstep(0.0, 0.45, f.bite_rise)
	_clutch.rotation.y = f.broom * 3.0
	for i in _ore.size():
		var rock := _ore[i]
		rock.visible = k < 3
		if k < 3:
			var a := i * 2.4
			var p := Vector3(sin(a), 0, cos(a)) * (7 + (i * 7) % 22)
			var rise := 1.0 - smoothstep(3.0, 10.0, p.distance_to(f.hump))
			rock.position = p + Vector3.UP * (0.14 + rise * (1.62 + absf(sin(9.0 * t + a)) * 1.85))
	_tip.rotation.y = t * 0.52
	_tip.position.y = 1.2 + 0.18 * sin(t * 4.0)
	for i in PAIRS:
		var jump := sin(t * (28.0 if warn else 6.0) + i)
		_bolts[i].position.y = 2.0 + absf(jump) * (1.85 if warn else 0.55)
		_bolts[i].rotation.x = jump * 0.55
		_teeth[i].position.y = 1.2 + (maxf(0.0, 1.0 - f.bite_left) if warn else 0.05 * jump)
		_teeth[i].rotation.x = -0.38 if warn else 0.25
		var lift := fposmod(t * 1.6 + i * 0.37, 1.0)
		_dust[i].position.y = 1.7 + 15.5 * lift * (1 - lift)
	_chute.visible = k == 3
	_broom.position.y = maxf(0, 2.0 - f.age) * 1.4 + sin(PI * f.reversing / Floors.REVERSE_TIME) * 2.5
	var goal := f.guide_at() + Vector3.UP * _tools.position.y
	_guide.want(f.guided and not f.riding, to_global(goal))
	_guide.position = goal + Vector3.UP * (HelpArrow.OVER_M + sin(t * 4.0) * 0.6)
	_guide.rotation.y = t * 1.8


# The help stays off the ball that `ball` places.
func help_minds(ball: Callable) -> void:
	_guide.ball = ball


# Where the help points while its V can not stand there, else INF.
func help_lost_at() -> Vector3:
	return _guide.lost_at()


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.position = at
	parent.add_child(view)
	return view


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var box := Props.bevel_prop_box(size)
	return _mesh(parent, box, at, mat)


func _ring(parent: Node3D, r: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var hoop := TorusMesh.new()
	hoop.inner_radius = r - 0.11
	hoop.outer_radius = r + 0.11
	hoop.rings = 36
	hoop.ring_segments = 6
	return _mesh(parent, hoop, at, mat)


func _nut(parent: Node3D, r: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var nut := CylinderMesh.new()
	nut.radial_segments = 6
	nut.height = r * 0.7
	nut.top_radius = r
	nut.bottom_radius = r
	return _mesh(parent, nut, at, mat)


func build_floor(body: StaticBody3D, k: int, y: float, radius: float) -> void:
	var rows := []
	var points := PackedVector3Array()
	for i in 10:
		var a := (i / 9.0 - 0.5) * Floors.ARC
		points.append(Vector3(sin(a), 0, cos(a)) * radius)
	points.append(Vector3.ZERO)
	var wedge := ConvexPolygonShape3D.new()
	var volume := points.duplicate()
	for p in points:
		volume.append(p + Vector3.DOWN * Floors.THICKNESS)
	wedge.points = volume
	if _deck_mesh == null:
		_deck_mesh = wedge_faces(points)
		_planks = _metalwork("timber_strut")
	_ensure_vc_mats()
	var rib_packed := _load_waking_glb("waking_steel_rib")
	var shell := _surface(k)
	# The layer beneath the visible grating stays dark until the fall.
	var backing := CylinderMesh.new()
	backing.top_radius = radius
	backing.bottom_radius = radius
	backing.height = 0.3
	backing.radial_segments = 54
	var well := Node3D.new()
	body.add_child(well)
	well.name = "CatchTray"
	_mesh(well, backing, Vector3.UP * (y - 3.1), _dark)
	for i in Floors.LEAVES:
		var collision := CollisionShape3D.new()
		collision.shape = wedge
		collision.rotation.y = i * Floors.ARC
		collision.position.y = y
		body.add_child(collision)
		var leaf := Node3D.new()
		leaf.name = "Leaf%d" % i
		body.add_child(leaf)
		leaf.position.y = y
		var skin := shell.duplicate() as ShaderMaterial
		var screen := _mesh(leaf, _deck_mesh, Vector3.ZERO, skin)
		if rib_packed != null:
			var rib := _put_waking_glb("waking_steel_rib", screen, Vector3(-0.17, 0.0, 0.0))
			rib.rotation.y = Floors.ARC * 0.5
		screen.rotation.y = i * Floors.ARC
		var center := Floors.spoke(i) * Floors.RING
		var nut := _put_waking_glb("waking_leaf_fastener", leaf, center)
		leaf.visible = k == 1
		var staple := _put_waking_glb("waking_patch", leaf)
		staple.hide()
		var jaws := Node3D.new()
		leaf.add_child(jaws)
		for side in [-1, 1]:
			_box(jaws, Vector3(2.4, 0.24, 0.56), Vector3(side * 0.92, 0, 0), _paint_lit).rotation.z = side * 0.62
		jaws.hide()
		rows.append({"leaf": leaf, "screen": screen, "nut": nut,
			"skin": skin, "patch": staple, "jaws": jaws, "state": Floors.WHOLE})
	leaves[k] = rows


static func wedge_faces(points: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var down := Vector3.DOWN * Floors.THICKNESS
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var tris := [a, b, a + down, b, b + down, a + down]
		if not a.is_zero_approx() and not b.is_zero_approx():
			# Subdivide the casting so the advancing crown visibly bows its ribs.
			for band in 20:
				var outer := (band + 1) / 20.0
				var inner := band / 20.0
				tris.append_array([b * outer, a * outer, a * inner])
				if band > 0:
					tris.append_array([b * outer, a * inner, b * inner])
		for p: Vector3 in tris:
			st.set_uv(Vector2(p.x, p.z + p.y) / 4.0)
			st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func line_shaft(radius: float) -> void:
	# Back the irregular cut faces where the camera can see between ledges.
	var lining := CylinderMesh.new()
	lining.radial_segments = 64
	lining.top_radius = radius
	lining.bottom_radius = radius
	lining.height = 88
	lining.cap_bottom = false
	lining.cap_top = false
	lining.flip_faces = true
	var stone := _mesh(self, lining, Vector3.UP * 16, _dark)
	stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# A falling slab or flung fitter can pass through the chase camera.
func _debris_finish(source: StandardMaterial3D) -> StandardMaterial3D:
	var mat := source.duplicate() as StandardMaterial3D
	Palette.fade_scenery(mat)
	return mat


func _build_brood() -> void:
	_ensure_vc_mats()
	for i in Floors.LEAVES:
		var bug := _put_waking_glb("waking_fitter", _tools)
		bug.name = "Cart_%d" % i
		ClearViewProps.mark(bug)
		for c_idx in 3:
			var cap := bug.find_child("Cap_%d" % c_idx, true, false) as Node3D
			if cap != null:
				cap.visible = c_idx == (i % 3)
		_brood.append(bug)
		_cart_was.append(Vector3.ZERO)
		_cart_look.append(0.0)


func lay_walk(from: float, up: float) -> void:
	_win.lay_walk(from, up)


func light_machine(eye: OmniLight3D, furnace: OmniLight3D) -> void:
	_machine.light(eye, furnace)


func build_tools() -> void:
	_tools = Node3D.new()
	add_child(_tools)
	_hump = Node3D.new()
	_tools.add_child(_hump)
	_broom = Node3D.new()
	_broom.name = "Broom"
	_tools.add_child(_broom)
	_build_brood()
	_tool_detail()
	add_child(_machine)
	_tools.add_child(_cracks)
	add_child(_win)
	_machine.build(_iron, _dark)
	for i in ROW:
		var fang := _teeth[i % _teeth.size()].duplicate() as Node3D
		_tools.add_child(fang)
		fang.hide()
		_row.append(fang)
	_strew_bolts()
	_fill_puffs()
	_slab = _put_waking_glb("waking_falling_slab", self, Vector3.ZERO, true)
	for i in 18:
		var chip := _box(self, Vector3(0.24, 0.27, 1.3), Vector3.ZERO, _planks if i % 3 == 0 else _iron)
		ClearViewProps.mark(chip)
		chip.hide()
		_chips.append(chip)
	_ramp = StaticBody3D.new()
	_ramp.collision_layer = 0
	_ramp.collision_mask = 0
	add_child(_ramp)
	_ramp.hide()
	var faces := PackedVector3Array()
	var step := Floors.RAMP_ARC / Floors.RAMP_STEPS
	for j in Floors.RAMP_STEPS:
		var a := j * step
		var b := a + step
		var middle := (a + b) * 0.5
		var lo := _edge(a, -1)
		var hi := _edge(a, 1)
		var lo_next := _edge(b, -1)
		var hi_next := _edge(b, 1)
		faces.append_array([lo, lo_next, hi, hi, lo_next, hi_next])
		var frame := Basis(Vector3.UP, middle)
		# Shear the last castings inward. Keep the plank ends on the
		# exact same radial seams as the continuous collision surface.
		frame.x = (_edge(b, 0) - _edge(a, 0)) / (step * Floors.ENTRY)
		var at := _edge(middle, 0)
		var board := _put_waking_glb("waking_climb_plank", _ramp, at)
		board.basis = frame
		_boards.append(board)
		_board_frames.append(board.transform)
		for side in [-1, 1]:
			if j % 2 == 0:
				var arrow := _box(board, Vector3(0.36, 0.1, 4.2), Vector3(0, 0.09, side * 1.75 - 2.1), _paint_lit)
				arrow.rotation.y = -side * 0.42
		if j % 4 == 2:
			var rise := at.y + 0.4
			_box(_ramp, Vector3(1.2, rise, 4.5), at - Vector3.UP * rise * 0.5, _iron_vc).rotation.y = middle
	faces.append_array(_curl())
	var foot := foot_faces()
	faces.append_array(foot)
	_mesh(_ramp, _foot_mesh(foot), Vector3.ZERO, _iron).name = "FootWalls"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.name = "ClimbFaces"
	_ramp.add_child(collision)
	var end := _edge(Floors.RAMP_ARC, 0)
	_ring(_ramp, 1.6, end, _iron_vc)
	# High in the wall the eye hangs outside of it. Whatever of the climb is before the ball opens.
	# So does the bolt at its end, or it covers the ball just before the last hit.
	_bolt = _put_waking_glb("waking_climb_bolt", _ramp, end + Vector3.UP * 1.8)
	for view: MeshInstance3D in _bolt.find_children("*", "MeshInstance3D", true, false):
		view.material_override = _paint
	# It stands on a plate over the whole width of the planks. Wherever the ball comes up, it meets that.
	_box(_bolt, Vector3(0.7, 1.0, Floors.RAMP_WIDTH - 0.6), Vector3.DOWN * 0.9, _paint).rotation.y = Floors.RAMP_ARC
	ClearViewProps.mark(_ramp)


# The outer wall of the climb: one smooth face to roll on, in eight lengths that come
# with their planks, and a worn cream line along the top.
func _curl() -> PackedVector3Array:
	var all := PackedVector3Array()
	var per := Floors.RAMP_STEPS / CURLS
	for part in CURLS:
		var faces := PackedVector3Array()
		var line := PackedVector3Array()
		for j in range(part * per, (part + 1) * per):
			var a := float(j) * Floors.RAMP_ARC / Floors.RAMP_STEPS
			var b := a + Floors.RAMP_ARC / Floors.RAMP_STEPS
			if Floors.curl_share(b) <= 0.0:
				continue
			for i in CURL_STEPS:
				_quad(faces, _curl_at(a, i), _curl_at(b, i), _curl_at(a, i + 1), _curl_at(b, i + 1))
			var up := Vector3.UP * 0.22
			_quad(line, _curl_at(a, CURL_STEPS), _curl_at(b, CURL_STEPS), _curl_at(a, CURL_STEPS) + up, _curl_at(b, CURL_STEPS) + up)
		all.append_array(faces)
		if faces.is_empty():
			_curls.append(null)
			continue
		var wall := _mesh(_ramp, _foot_mesh(faces), Vector3.ZERO, _curl_wood())
		_mesh(wall, _foot_mesh(line), Vector3.ZERO, _cream_line())
		_curls.append(wall)
	return all


static func _quad(into: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	into.append_array([a, b, c, c, b, d])


static func _curl_at(angle: float, i: int) -> Vector3:
	var turn := Floors.CURL_TURN * i / CURL_STEPS
	var off := Floors.curl_from(angle) + sin(turn) * Floors.CURL_RADIUS
	return _edge(angle, off / (Floors.RAMP_WIDTH * 0.5)) \
		+ Vector3.UP * (1.0 - cos(turn)) * Floors.CURL_RADIUS * Floors.curl_share(angle)


func _curl_wood() -> StandardMaterial3D:
	if _curl_mat == null:
		_curl_mat = _planks.duplicate()
		_curl_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _curl_mat


func _cream_line() -> StandardMaterial3D:
	if _line_mat == null:
		_line_mat = _paint_lit.duplicate()
		_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _line_mat


func _fill_puffs() -> void:
	var fleck := BoxMesh.new()
	fleck.size = Vector3(0.22, 0.22, 0.22)
	fleck.material = _debris_finish(_dark)
	for i in 4:
		var puff := CPUParticles3D.new()
		puff.mesh = fleck
		puff.emitting = false
		puff.one_shot = true
		puff.explosiveness = 0.95
		puff.amount = 9
		puff.lifetime = 0.7
		puff.direction = Vector3.UP
		puff.spread = 70.0
		puff.initial_velocity_min = 3.0
		puff.initial_velocity_max = 8.0
		puff.gravity = Vector3.DOWN * 16.0
		puff.top_level = true
		add_child(puff)
		_puffs.append(puff)


# Bolts of three broken floors lie about the last one. They look like litter
# until the ground knocks.
# Long bolts that lie on their side in plain iron. They must not look like the brass nuts of the floors above:
# those ask for a slam, and here there is nothing to hit but the end of the climb.
func _strew_bolts() -> void:
	var mesh := _long_bolt()
	_loose = MultiMeshInstance3D.new()
	_loose.name = "LooseBolts"
	_loose.multimesh = MultiMesh.new()
	_loose.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_loose.multimesh.mesh = mesh
	_loose.multimesh.instance_count = LOOSE
	_loose.material_override = _iron
	add_child(_loose)
	# What stays on the deck when they jump. Without it nobody sees that they are in the air.
	_spots = MultiMeshInstance3D.new()
	_spots.name = "BoltShadows"
	_spots.multimesh = MultiMesh.new()
	_spots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_spots.multimesh.mesh = _spot_mesh(mesh.get_aabb())
	_spots.multimesh.instance_count = LOOSE
	_spots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_loose.add_child(_spots)
	for i in LOOSE:
		var a := i * 2.399963
		var r := 4.0 + 25.0 * sqrt((i + 0.5) / LOOSE)
		var frame := Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * (0.85 + 0.1 * (i % 4)))
		_loose_at.append(Transform3D(frame, Vector3(sin(a) * r, 0.02, cos(a) * r)))
	_place_bolts(0.0)
	_loose.hide()


static func _long_bolt() -> ArrayMesh:
	var st := SurfaceTool.new()
	var lying := Basis(Vector3.RIGHT, PI * 0.5)
	for piece: Array in [[0.2, 1.9, 12, 0.0], [0.4, 0.34, 6, 1.0]]:
		var rod := CylinderMesh.new()
		rod.top_radius = piece[0]
		rod.bottom_radius = piece[0]
		rod.height = piece[1]
		rod.radial_segments = piece[2]
		rod.rings = 1
		st.append_from(rod, 0, Transform3D(lying, Vector3(0, 0.34, piece[3])))
	return st.commit()


# Whether this part of the last scene is before the player's eyes: a few of the loose bolts for
# the knock, machine and hammer for everything else.
func finale_seen(what: String, eye: Camera3D) -> bool:
	if eye == null:
		return true
	var view := eye.global_transform
	var half := Stage.half_of(eye)
	if what != "knock":
		return Stage.in_picture(view, half, _machine.face_at()) and Stage.in_picture(view, half, _machine.finale_props()[0])
	var seen := 0
	for bolt in loose_bolts():
		seen += int(bolt.distance_to(view.origin) < 32.0 and Stage.in_picture(view, half, bolt))
	return seen >= 4


func loose_bolts() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for at in _loose_at:
		out.append(_loose.global_transform * at.origin)
	return out


func take_stage(ball: Vector3, travel: Vector3, eye: Camera3D) -> void:
	_machine.take_stage(ball, travel, eye)


func set_stage(at: Vector3) -> void:
	_machine.set_stage(at)


func _place_bolts(up: float) -> void:
	for i in _loose_at.size():
		var at := _loose_at[i]
		if up > 0.0:
			at.origin.y += up * (0.8 + 0.13 * (i % 4))
			at.basis = at.basis.rotated(Vector3.RIGHT.rotated(Vector3.UP, i * 2.0), up * 0.35)
		_loose.multimesh.set_instance_transform(i, at)
		_spots.multimesh.set_instance_transform(i, _loose_at[i].scaled_local(Vector3.ONE * (1.0 - 0.12 * up)))


static func _spot_mesh(bounds: AABB) -> Mesh:
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	fall.colors = PackedColorArray([Color(0.03, 0.03, 0.05, 0.62), Color(0.03, 0.03, 0.05, 0.45), Color(0.03, 0.03, 0.05, 0.0)])
	var soft := GradientTexture2D.new()
	soft.gradient = fall
	soft.width = 64
	soft.height = 64
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark.albedo_texture = soft
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * maxf(bounds.size.x, bounds.size.z) * 1.35
	disc.material = dark
	return disc


# The low end of the climb is closed down to the deck. A ball that rolls under
# the planks meets the prow and leaves to the side instead of being pinned.
static func foot_faces() -> PackedVector3Array:
	var faces := PackedVector3Array()
	var steps := 12
	for side: float in [-1.0, 1.0]:
		for j in 2 * steps:
			var tops := []
			for i in [j, j + 1]:
				var along := minf(i / float(steps), 1.0) * Floors.FOOT_ARC
				var prow := maxf(i / float(steps) - 1.0, 0.0)
				tops.append(_edge(along + prow * Floors.PROW_ARC, side * (1.0 - prow)))
			var a: Vector3 = tops[0]
			var b: Vector3 = tops[1]
			var low_a := Vector3(a.x, 0.0, a.z)
			var low_b := Vector3(b.x, 0.0, b.z)
			# They face outwards, to the ball and to the eye.
			if side < 0.0:
				faces.append_array([a, low_a, b, b, low_a, low_b])
			else:
				faces.append_array([a, b, low_a, b, low_b, low_a])
	return faces


static func _foot_mesh(faces: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in faces:
		st.set_uv(Vector2(p.x + p.z, p.y) / 4.0)
		st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _edge(angle: float, side: float) -> Vector3:
	var radial := Vector3(sin(angle), 0, cos(angle))
	return radial * (Floors.radius_at(angle) + side * Floors.RAMP_WIDTH * 0.5) + Vector3.UP * Floors.RAMP_HEIGHT * angle / Floors.RAMP_ARC


func raise_ramp(line: Vector3) -> void:
	_ramp.rotation.y = atan2(line.x, line.z)
	_ramp.collision_layer = 1
	_ramp.show()


# The last bolt goes in, in the tick of the blow. Light runs out from its foot along the floor.
func drive_home(f: Floors) -> void:
	_bolt.position = _ramp.basis.inverse() * (Machine.seat(f) + Vector3.DOWN * BOLT_DRIVEN)
	_guide.want(false, Vector3.ZERO)
	_slab.hide()
	_machine.drive_home(f)
	_win.run_light(Machine.seat(f))
	scatter(Machine.seat(f), 0.0, true)


# Everything after the blow, for one clock. The ramp goes, so the ball falls free of it.
func play_finale(f: Floors, scene: Finale) -> void:
	# Retire the collision before lowering it, so neither the run-out nor its
	# camera catches a beam.
	var gone := scene.clock / 0.85
	if gone >= 0.5:
		_ramp.collision_layer = 0
	_ramp.position.y = -(Floors.RAMP_HEIGHT + 8.0) * smoothstep(0.5, 1.0, gone)
	_ramp.visible = gone < 1.0
	_machine.play_finale(f, scene)
	var up := scene.hop()
	if up != _hopped:
		_hopped = up
		_place_bolts(up)


# The way out, open with the win.
func open_way_out(ball: Vector3, travel: Vector3, gaze: Vector3, far: float) -> void:
	_win.open_door(Win.door_place(ball, travel, gaze, _machine.finale_at(), far))


func way_out_at() -> Vector3:
	return _win.door_at()


func ball_left(ball: Vector3, travel: Vector3) -> bool:
	return _win.passed(ball, travel)


func floor_light() -> float:
	return _win.light_reach()


func face_at() -> Vector3:
	return _machine.face_at()


func machine_bows() -> float:
	return _machine.bows()


func goal_lit() -> bool:
	return _machine.goal_lit()


func finale_props() -> Array[Vector3]:
	return _machine.finale_props()


func bolts_up() -> float:
	return _hopped


# Where the scene plays, so its sounds come from there.
func finale_at() -> Vector3:
	return to_global(_machine.finale_at())


# Where a line of fire meets the machine's armour or a leaf's ring, or INF. Nothing here
# has a body, so the shots ask.
func shot_meets(from: Vector3, to: Vector3) -> Vector3:
	var best := Vector3.INF
	for part: Array in [[_machine.face_at(), 5.4], [_hump.global_position if _hump.is_visible_in_tree() else Vector3.INF, 6.5]]:
		var centre: Vector3 = part[0]
		if not centre.is_finite():
			continue
		var near := Geometry3D.get_closest_point_to_segment(centre, from, to)
		if near.distance_to(centre) < part[1] and near.distance_to(from) < best.distance_to(from):
			best = near + (from - near).normalized() * float(part[1]) * 0.8
	return best


# Dust off the armour, and the ring of the leaf that counts next lights up for a moment.
func answer_shot(at: Vector3, leaf: int, seconds := 0.7) -> void:
	var puff := _puffs[_puff % _puffs.size()]
	_puff += 1
	puff.global_position = at
	puff.restart()
	_answer = leaf
	_answer_left = seconds


func scatter(at: Vector3, y: float, broken: bool) -> void:
	_burst = at + Vector3.UP * y
	_duration = 1.0 if broken else 0.6
	_life = _duration


func _physics_process(dt: float) -> void:
	if _life <= 0.0:
		return
	_life -= dt
	var t := _duration - _life
	for i in _chips.size():
		var chip := _chips[i]
		chip.visible = _life > 0.0
		chip.position = _burst + Vector3(sin(i * 2.4) * 6, (10 + i % 4) - 15 * t, cos(i * 2.4) * 6) * t
		chip.rotation = Vector3(t * i, i, t * 3)


func _lay_planks(f: Floors) -> void:
	var front := (f.built_angle + Floors.LAID_AHEAD) * Floors.RAMP_STEPS / Floors.RAMP_ARC
	for i in _boards.size():
		var board := _boards[i]
		var lift := smoothstep(-2.0, 2.0, i - front)
		board.visible = lift < 1.0
		if board.visible:
			board.transform = _board_frames[i]
			board.position.y += lift * 4.0
			if not Motion.reduced_motion:
				board.rotate_object_local(Vector3.RIGHT, lift * 0.6)
	for part in _curls.size():
		if _curls[part] != null:
			_curls[part].visible = part * Floors.RAMP_STEPS / float(CURLS) < front + 1.0


# The row of teeth that breaks through the deck along a committed lane. It is
# gone again within half a second and never stands on the deck between blows.
func _strike_row(f: Floors) -> void:
	var since := 1.0 - f.bite_rise
	var up := smoothstep(0.0, 0.07, since) * (1.0 - smoothstep(0.16, 0.42, since))
	var on := f.current_floor() == 2 and f.bite_rise > 0.0 and up > 0.0
	for i in _row.size():
		var along := (i + 0.5) * f.lane_length / _row.size()
		var at := f.lane_from + f.lane_dir * along
		# They break through around the ball and never stand in front of it.
		_row[i].visible = on and at.distance_to(f.ball_at) > 2.4
		if _row[i].visible:
			_row[i].position = at + Vector3.UP * lerpf(-2.4, 0.2, up)
			_row[i].rotation = Vector3(-0.3, atan2(f.lane_dir.x, f.lane_dir.z), 0.0)


# It lies under a deck that only looks bowed, so it goes down under the weight of the ball. Else
# the ball would roll about inside it.
func _press_drum(f: Floors) -> void:
	# Before a bite the bars lie flat, so the mark on them can be read.
	var on := 1.0 if f.bite_left > 0.0 else 1.0 - smoothstep(8.0, 11.5, f.ball_at.distance_to(f.hump))
	_pressed = move_toward(_pressed, on, get_physics_process_delta_time() * 5.0)
	_ember = move_toward(_ember, EMBERS if f.bite_left > 0.0 else 1.0, get_physics_process_delta_time() * 6.0)
	_machine.bank_fire(_ember)


# Ready to go: the seams of that one plate turn to the colour of open, and the whole grid jumps in
# one beat. The others stay dark, so the light says which one. It stays until the floor goes or the
# plate is mended.
func _show_open(f: Floors, k: int) -> void:
	var delta := get_physics_process_delta_time()
	var was := says_open()
	for i in Floors.LEAVES:
		# On the first floor the machine wanders in and out of reach of its plate. The light does not flicker with it.
		_open_left[i] = OPEN_HOLDS if f.opening < 0 and f.ready(i) else _open_left[i] - delta
		_open[i] = move_toward(_open[i], float(_open_left[i] > 0.0 and f.opening < 0), delta * 6.0)
	if says_open() and not was:
		_beat = 1.0
	_beat = move_toward(_beat, 0.0, delta / BEAT)
	var shake := 0.0 if Motion.reduced_motion else 0.35 * _beat * sin(_beat * 24.0)
	for i in Floors.LEAVES:
		var skin: ShaderMaterial = leaves[k][i].skin
		skin.set_shader_parameter("open", _open[i] * lerpf(0.45, 1.0, _ember))
		skin.set_shader_parameter("beat", _beat * _beat)
		skin.set_shader_parameter("shake", shake)


# On the floors where a cracked plate waits for a second blow. On the third the broom does the rest.
func _show_cracks(f: Floors, k: int) -> void:
	for i in Floors.LEAVES:
		_cracks.step(i, k < 3 and f.leaves[i] == Floors.CRACK, f.target(i), _open[i], get_physics_process_delta_time())
		leaves[k][i].skin.set_shader_parameter("lit", _cracks.lit(i))
		leaves[k][i].skin.set_shader_parameter("sag", _cracks.sag(i))


# 0 no ring, 1 whole, 2 broken in three. A torn plate is done: its ring comes back when it can go.
static func ring_kind(f: Floors, i: int) -> int:
	match f.leaves[i]:
		Floors.OPEN:
			return 0
		Floors.TORN:
			return int(f.ready(i))
		Floors.CRACK:
			return 2
		Floors.WHOLE, Floors.PATCH:
			pass
	return 1


func ring_lit(i: int) -> bool:
	return _rings.size() > i and _rings[i].w > 0.5


# How many plates lie open and how many are missing, painted round the middle of the second floor.
func _show_dial(f: Floors, k: int) -> void:
	if k != 2 or f.lamps() == _dial:
		return
	_dial = f.lamps()
	for row: Dictionary in leaves[k]:
		row.skin.set_shader_parameter("dial_of", Floors.TEARS)
		row.skin.set_shader_parameter("dial_done", _dial)


# A ring may reach over a seam, so every plate knows all six.
func _show_rings(f: Floors, k: int) -> void:
	var now: Array[Vector4] = []
	for i in Floors.LEAVES:
		var at := f.target(i)
		var bright := f.ready(i) or (i == _answer and _answer_left > 0.0)
		now.append(Vector4(at.x, at.z, ring_kind(f, i), float(bright)))
	if now == _rings and k == _rings_on:
		return
	_rings = now
	_rings_on = k
	for i in Floors.LEAVES:
		var mine: Array[Vector4] = []
		for ring in now:
			var at := Vector3(ring.x, 0.0, ring.y).rotated(Vector3.UP, -i * Floors.ARC)
			mine.append(Vector4(at.x, at.z, ring.z, ring.w))
		leaves[k][i].skin.set_shader_parameter("rings", mine)


# A cart looks where it drives. The one that stands keeps its look.
func _cart_heading(i: int, at: Vector3) -> float:
	var way := at - _cart_was[i]
	_cart_was[i] = at
	if way.length_squared() > 0.0001:
		_cart_look[i] = lerp_angle(_cart_look[i], atan2(way.x, way.z), 0.2)
	return _cart_look[i]


func says_open() -> bool:
	return _open.max() > 0.0


# How far the bars stand above the deck there while they are pressed flat.
func bars_over(at: Vector3, hump: Vector3) -> float:
	var away := Vector2(at.x - hump.x, at.z - hump.z).length()
	return BOW * (1.0 - YIELDS) * (1.0 - smoothstep(1.5, 9.5, away))


# On the second floor the drum stands on edge behind the rail like a wheel.
func _seat_drum(f: Floors, k: int) -> void:
	_hump.visible = k == 1 or k == 2
	if k == 2:
		var into := -f.hump.normalized()
		_hump.position = f.hump + Vector3.UP * (DRUM_HEIGHT - 14.0 * (1.0 - smoothstep(0.0, 1.6, f.age))) \
			+ into * (1.4 * smoothstep(0.0, 1.0, f.bite_left) if f.bite_left > 0.0 else -0.8 * f.bite_rise)
		var turn := atan2(f.hump.x, f.hump.z) * Floors.DRUM_RAIL / Floors.DRUM_SIZE
		_hump.basis = Basis(into.cross(Vector3.UP).normalized(), into, Vector3.UP).orthonormalized() * Basis(Vector3.UP, turn)
	else:
		_hump.position = f.hump + Vector3.UP * (-0.16 + 0.16 * sin(f.age * 6.0) - DRUM_YIELDS * _pressed)
		_hump.basis = Basis.IDENTITY


func pose(f: Floors, y: float, gaze := Vector3.FORWARD) -> void:
	_answer_left -= get_physics_process_delta_time()
	_machine.work(f, y, gaze)
	_win.seat_walk(y)
	_tools.position.y = y
	var k := f.current_floor()
	_working(f, k)
	_strike_row(f)
	_loose.visible = k == 0
	_slab.visible = f.debris_left > 0
	# Under the climb it comes loose from the planks themselves.
	var over := f.ramp_height(f.debris) - f.debris.y - 1.4 if k == 0 else 0.0
	_slab.position = f.debris + Vector3.UP * (y + minf(f.debris_left * 8.0, over if over > 0.0 else INF) + 0.4)
	_tools.visible = k > 0
	if k == 0:
		_lay_planks(f)
		_bolt.position = _ramp.basis.inverse() * Machine.seat(f)
		return
	_press_drum(f)
	_show_open(f, k)
	_seat_drum(f, k)
	_show_cracks(f, k)
	_show_rings(f, k)
	_show_dial(f, k)
	_broom.visible = k == 3
	_broom.rotation.y = f.broom
	if k == 3:
		var arm := Vector3.BACK.rotated(Vector3.UP, f.broom)
		for i in Floors.LEAVES:
			var direction := arm.rotated(Vector3.UP, -i * Floors.ARC)
			leaves[k][i].skin.set_shader_parameter("brush", Vector2(direction.x, direction.z))
	for i in Floors.LEAVES:
		var row: Dictionary = leaves[k][i]
		var state: int = f.leaves[i]
		var at := f.target(i)
		var work := f.ready(i)
		row.leaf.visible = true
		if k < 3:
			var local := f.hump.rotated(Vector3.UP, -i * Floors.ARC)
			row.skin.set_shader_parameter("crown", Vector2(local.x, local.z))
			row.skin.set_shader_parameter("ember", _ember)
			row.skin.set_shader_parameter("bow", BOW * (1.0 - YIELDS * _pressed))
		if row.state != state:
			row.state = state
			if k == 3 and state == Floors.TORN:
				_flung[i] = f.age
			row.skin.set_shader_parameter("seam", state)
			var hit := at.rotated(Vector3.UP, -i * Floors.ARC)
			row.skin.set_shader_parameter("impact", Vector2(hit.x, hit.z))
			row.patch.position = at + Vector3.UP * 0.11
			row.patch.rotation.y = i * Floors.ARC
			row.nut.visible = state != Floors.TORN
		var fixing: bool = k == 2 and not f.repairs.is_empty() and f.repairs.front() == i
		row.patch.visible = state == Floors.PATCH or fixing
		if fixing:
			row.patch.scale.x = clampf(f.patched(), 0.01, 1.0)
		elif state == Floors.PATCH:
			row.patch.scale.x = 1.0
		if f.opening >= 0:
			row.leaf.get_parent().get_node("CatchTray").hide()
		var bump := maxf(0.0, 1.0 - at.distance_to(f.hump) / 14.0) if k < 3 else 0.0
		var knock := absf(sin(f.age * 32.0)) if f.bite_left > 0 and not Motion.reduced_motion else 0.0
		row.nut.position = at + Vector3.UP * (bump * (0.4 + knock) * (1.0 - _pressed) + _cracks.hop(i, f.age) - _cracks.sag(i))
		row.screen.rotation.x = -bump * 0.009
		if state == Floors.OPEN:
			# The chosen casting tears off first and drops ahead of the ball.
			var elapsed := _duration - _life
			row.screen.position.y = -elapsed * (18.0 + elapsed * 22.0)
			row.screen.rotation.z = elapsed * 1.6
			row.nut.hide()
			row.patch.hide()
		# An open leaf is done. Its ring goes, and comes back when the floor can go.
		row.jaws.visible = work
		row.jaws.position = at + Vector3.UP * (2.6 + sin(f.age * 5.0) * 0.32)
		row.jaws.rotation.y = f.age * 1.4
		var bug := _brood[i]
		bug.visible = i < f.brood.size() and f.brood[i] != Vector3.ZERO
		if k == 3 and _flung.has(i):
			var travel := clampf((f.age - float(_flung[i])) / 1.1, 0.0, 1.0)
			bug.visible = travel < 1.0
			var start := Floors.spoke(i) * Floors.RING
			bug.position = start.lerp(Vector3.BACK * 34, travel) + Vector3.UP * (0.7 + 20 * travel * (1.0 - travel))
			bug.rotation.z = TAU * travel
		elif bug.visible:
			# A blow makes them jump, one a little after the other, and turn about in the air.
			var hop := sin(PI * clampf((Floors.SHAKEN - f.shaken - i * 0.03) / 0.45, 0.0, 1.0)) if f.shaken > 0.0 else 0.0
			bug.position = f.brood[i] + Vector3.UP * (0.6 + sin(f.age * 9.0 + i) * 0.14 + 2.6 * hop)
			bug.rotation.y = _cart_heading(i, f.brood[i])
