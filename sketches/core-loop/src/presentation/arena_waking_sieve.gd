extends Node3D

const Floors := preload("res://src/boss/waking_floors.gd")
const Palette := preload("res://src/core/palette.gd")

const Machine := preload("res://src/presentation/arena_waking_machine.gd")

var _machine := Machine.new()
var _boards: Array[Node3D] = []
var _board_frames: Array[Transform3D] = []
var _landing: Node3D
var _crown := Node3D.new()
var leaves := {}
var _tools: Node3D
var _hump: Node3D
var _bolt: Node3D
var _broom: Node3D
var _mark: Node3D
var _slab: Node3D
var _brood: Array[Node3D] = []
var _flung := {}
var _ramp: StaticBody3D
var _chips: Array[Node3D] = []
var _burst := Vector3.ZERO
var _life := 0.0
var _duration := 0.0
var _iron := _metalwork("quarry_iron")
var _gold := Palette.solid(Color("ffd87e"), 0.7)
var _mint := Palette.solid(Color("52eaf1"), 1.0)
var _danger := Palette.solid(Color("ff740e"), 1.5)
var _dark := _metalwork("basalt_stone")


const Props := preload("res://src/core/craft_prop_meshes.gd")
const Dig := preload("res://src/presentation/dig_scenery.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const SKINS := [
	{"slot": "quarry_iron", "pitch": 1.08, "gauge": 0.20, "color": Color("d0efff")},
	{"slot": "timber_strut", "pitch": 1.65, "gauge": 0.44, "color": Color("fff4c2")},
	{"slot": "basalt_stone", "pitch": 3.2, "gauge": 0.87, "color": Color("ffa992")},
]
const PAIRS := 12
var _planks: StandardMaterial3D
var _tip: Node3D
var _shell: Node3D
var _clutch: Node3D
var _ore: Array[Node3D] = []
var _hot := Palette.solid(Color("ff8736"), 2.4)

var _trail: Node3D
var _bolts: Array[Node3D] = []
var _teeth: Array[Node3D] = []
var _dust: Array[Node3D] = []
var _guide: Node3D
var _chute: Node3D
var _deck_mesh: ArrayMesh


static func _metalwork(slot: String) -> StandardMaterial3D:
	var cfg: Dictionary = Dig.NB3_W2_PBR[slot]
	var path := "res://assets/textures/pbr/%s" % cfg.prefix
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
	m.set_shader_parameter("strength", Guard.info(1.0))
	return m


# One draw per cast frame, including its bolted flanges and the underside ties.
static func _frame() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := Transform3D(Basis(Vector3.UP, Floors.ARC * 0.5), Vector3.ZERO)
	Props.bevel_box(st, Vector3(-0.17, -0.24, 15), Vector3(0.42, 0.68, 29.8), 0.055, 1.0, edge)
	for n in range(3, 30, 2):
		Props.bevel_cyl(st, Vector3(-0.17, 0.13, n), 0.16, 0.16, 0.11, 6, 0.018, 1.0, edge)
	for n in range(5, 28, 5):
		Props.bevel_box(st, Vector3(0, -0.73, n), Vector3(n * 1.12, 0.18, 0.55), 0.04)
	st.index()
	return st.commit()


func _tool_detail() -> void:
	# Overlapping iron scales surround a hot flywheel below the actual holes.
	_shell = Node3D.new()
	_hump.add_child(_shell)
	_nut(_shell, 7.5, Vector3.DOWN * 3.1, _dark)
	for ring_radius in [4.4, 5.6, 6.9]:
		_ring(_shell, ring_radius, Vector3.UP * 0.24, _hot)
	for i in 16:
		var angle := TAU * i / 16.0
		var axis := Vector3(sin(angle), 0, cos(angle))
		var scale_plate := _box(_shell, Vector3(1.54, 0.65, 5.6), axis * 5.4, _iron)
		scale_plate.rotation = Vector3(0.26, angle, 0.0)
		_nut(_shell, 0.32, axis * 5.3 + Vector3.UP * 0.47, _hot)
	# Loose ore rides the grating, rising in a wave above the travelling head.
	for i in 48:
		var side := 0.15 + 0.19 * fposmod(i * 0.618, 1.0)
		var rock := _box(_tools, Vector3(side * 1.5, side, side), Vector3.ZERO, _dark if i % 4 else _iron)
		rock.rotation = Vector3(i, i * 1.3, i * 0.35)
		_ore.append(rock)
	# The moving crown pushes a row of captive pins out of their collars.
	_hump.add_child(_crown)
	_tip = _nut(_crown, 2.3, Vector3.UP * 1.43, _iron)
	_ring(_tip, 1.4, Vector3.UP * 0.78, _gold)
	_nut(_tip, 0.76, Vector3.UP * 0.83, _dark)
	for i in PAIRS:
		var axis := Vector3.BACK.rotated(Vector3.UP, TAU * i / PAIRS)
		var tooth := _box(_crown, Vector3(1.17, 2.24, 1.1), axis * 3.25, _iron)
		tooth.rotation.y = TAU * i / PAIRS
		_teeth.append(tooth)
		var bolt := _nut(_hump, 0.39, axis * 4.35, _gold)
		_bolts.append(bolt)
		var speck := _nut(_hump, 0.16 + 0.07 * (i % 3), axis * 4.7, _dark)
		_dust.append(speck)
	# Cast knuckle and two offset telescoping spars above the brush head.
	_clutch = _nut(_broom, 1.8, Vector3(0, 1.65, 9.1), _iron)
	_ring(_clutch, 1.25, Vector3.UP * 0.65, _hot)
	_nut(_clutch, 0.78, Vector3.UP * 0.95, _dark)
	for side in [-1, 1]:
		_box(_broom, Vector3(0.74, 0.95, 10.0), Vector3(side * 0.65, 1.18, 4.5), _iron)
		_box(_broom, Vector3(0.31, 0.5, 17.8), Vector3(side * 0.73, 1.32, 18.0), _gold)
	for i in 6:
		_box(_broom, Vector3(2.1, 1.16, 0.25), Vector3(0, 1.04, 10.3 + i * 3), _dark)
	# Spring tines rake the loose metal ahead of the arm.
	for i in 24:
		var tine := _box(_broom, Vector3(0.34, 1.22, 0.43), Vector3(0.84, 0.65, 9.35 + i * 0.75), _iron)
		tine.rotation.z = -0.41
	_ring(_broom, 2.7, Vector3.UP * 1.1, _gold)
	_nut(_broom, 2.45, Vector3.UP * 0.63, _iron)
	_trail = Node3D.new()
	_tools.add_child(_trail)
	for i in 9:
		_box(_trail, Vector3(1.3, 0.08, 0.42), Vector3(0, 0.09, 10 + i * 2), _danger).rotation.y = -0.6
	_chute = Node3D.new()
	_tools.add_child(_chute)
	for i in range(-3, 4):
		_box(_chute, Vector3(1.47, 0.34, 6.0), Vector3(1.5 * i, 0.84, 32.6), _iron).rotation.x = -0.38
	for side in [-1, 1]:
		_box(_chute, Vector3(0.44, 1.15, 6), Vector3(5.4 * side, 1.4, 32.6), _gold).rotation.x = -0.38
	_guide = Node3D.new()
	add_child(_guide)
	for side in [-1, 1]:
		_box(_guide, Vector3(2.7, 0.38, 0.46), Vector3(side * 1.0, 0, 0), _mint).rotation.z = side * 0.66


func _working(f: Floors, k: int) -> void:
	var t := f.age if not Motion.reduced_motion else 0.0
	var warn := f.bite_left > 0.0
	_shell.rotation.y = t * 0.46
	_crown.rotation.y = 0.65 * t + f.bite_rise * 2.3
	_crown.position.y = 0.55 + 1.55 * smoothstep(0.0, 0.45, f.bite_rise)
	_landing.visible = f.back_left > 0.0
	if _landing.visible:
		_landing.position = f.back_at - Vector3.UP * (1.0 + 8.0 * (1.0 - smoothstep(0.0, 0.42, f.back_left)))
		_landing.rotation.y = t * 1.95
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
		_teeth[i].position.y = 1.2 + (1.0 - f.bite_left if warn else 0.05 * jump)
		_teeth[i].rotation.x = -0.38 if warn else 0.25
		var lift := fposmod(t * 1.6 + i * 0.37, 1.0)
		_dust[i].position.y = 1.7 + 15.5 * lift * (1 - lift)
	_trail.visible = k == 3
	_chute.visible = k == 3
	_trail.rotation.y = f.broom + f.broom_rate()
	_broom.position.y = maxf(0, 2.0 - f.age) * 1.4 + sin(PI * f.reversing / Floors.REVERSE_TIME) * 2.5
	_guide.visible = f.guided
	_guide.position = f.work_at() + Vector3.UP * (_tools.position.y + 3.4 + sin(t * 4.0) * 0.6)
	_guide.rotation.y = t * 1.8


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
	var frame := Props.cached_mesh("waking_leaf_frame", _frame)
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
		_mesh(screen, frame, Vector3.ZERO, _iron)
		screen.rotation.y = i * Floors.ARC
		var center := Floors.spoke(i) * Floors.RING
		var nut := _nut(leaf, 1.13, center, _iron)
		_ring(nut, 0.78, Vector3.UP * 0.4, _gold)
		_box(nut, Vector3(1.5, 0.14, 0.24), Vector3.UP * 0.43, _dark)
		leaf.visible = k == 1
		var ring := _ring(leaf, 3.8, center, _gold)
		var staple := Node3D.new()
		leaf.add_child(staple)
		for j in range(-1, 2):
			_box(staple, Vector3(6.2, 0.22, 0.41), Vector3(0, 0, j * 2), _iron)
			for side in [-1, 1]:
				_nut(staple, 0.18 + (j + 1) * 0.07, Vector3(side * 2.5, 0.15, j * 2), _gold)
		staple.hide()
		var jaws := Node3D.new()
		leaf.add_child(jaws)
		for side in [-1, 1]:
			_box(jaws, Vector3(2.4, 0.24, 0.56), Vector3(side * 0.92, 0, 0), _mint).rotation.z = side * 0.62
		jaws.hide()
		rows.append({"leaf": leaf, "screen": screen, "ring": ring, "nut": nut,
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
	var iron := _debris_finish(_iron)
	var mint := _debris_finish(_mint)
	var gold := _debris_finish(_gold)
	var dark := _debris_finish(_dark)
	for i in Floors.LEAVES:
		var bug := _nut(_tools, 1.1, Vector3.ZERO, dark)
		_nut(bug, 0.42 + 0.2 * (i % 3), Vector3.UP * 0.65, mint)
		_brood.append(bug)
		_ring(bug, 0.86, Vector3.UP * 0.25, iron)
		for side in [-1, 1]:
			_box(bug, Vector3(0.44, 0.64, 1.93), Vector3(side * 0.95, -0.19, 0), iron)
			_nut(bug, 0.18, Vector3(side * 0.53, 0.37, 0.8), gold)


func light_machine(eye: OmniLight3D, furnace: OmniLight3D) -> void:
	_machine.light(eye, furnace)


func build_tools() -> void:
	_tools = Node3D.new()
	add_child(_tools)
	_hump = _nut(_tools, 4.0, Vector3.ZERO, _iron)
	_ring(_hump, 3.2, Vector3.UP * 1.4, _dark)
	_broom = Node3D.new()
	_tools.add_child(_broom)
	_box(_broom, Vector3(1.5, 1.15, 18), Vector3(0, 1.15, 18), _planks)
	_box(_broom, Vector3(0.48, 0.21, 18), Vector3(0, 1.77, 18), _danger)
	for i in 10:
		_box(_broom, Vector3(0.6, 0.15, 1.6), Vector3(0, 0.1, 9.0 + 2 * i), _gold).rotation.y = 0.55
	_build_brood()
	_mark = _ring(_tools, 5, Vector3.ZERO, _danger)
	_tool_detail()
	add_child(_machine)
	_machine.build(_iron, _dark)
	_landing = _shell.duplicate() as Node3D
	add_child(_landing)
	for r in [3.0, 5.0, 7.0]:
		_ring(_landing, r, Vector3.UP * 1.24, _hot)
	for i in 12:
		var arm := Vector3.BACK.rotated(Vector3.UP, TAU * i / 12.0)
		_box(_landing, Vector3(0.48, 0.18, 5.7), arm * 4 + Vector3.UP * 1.05, _iron).rotation.y = TAU * i / 12.0
	_slab = _box(_tools, Vector3(6, 0.6, 5), Vector3.ZERO, _debris_finish(_iron))
	for i in 18:
		var chip := _box(self, Vector3(0.24, 0.27, 1.3), Vector3.ZERO, _gold if i % 3 == 0 else _iron)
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
		var plank := _planks if j % 3 else _dark
		var size := Vector3(step * Floors.ENTRY, Floors.THICKNESS, Floors.RAMP_WIDTH)
		var board := _box(_ramp, size, at - frame.y * size.y * 0.5, plank)
		board.basis = frame
		_boards.append(board)
		_board_frames.append(board.transform)
		for side in [-1, 1]:
			var edge: float = Floors.RAMP_WIDTH * side * 0.46
			_box(board, Vector3(step * (Floors.ENTRY + edge) + 0.04, 0.72, 1.0), Vector3(0, 0.1, edge), _iron)
			if j % 2 == 0:
				_nut(board, 0.23, Vector3(0, 0.48, edge), _gold)
				var arrow := _box(board, Vector3(0.36, 0.1, 5.4), Vector3(0, 0.49, side * 2.3), _mint)
				arrow.rotation.y = -side * 0.42
		if j % 4 == 2:
			var rise := at.y + 0.4
			_box(_ramp, Vector3(1.2, rise, 4.5), at - Vector3.UP * rise * 0.5, _iron).rotation.y = middle
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	_ramp.add_child(collision)
	var end := _edge(Floors.RAMP_ARC, 0)
	_ring(_ramp, 1.6, end, _iron)
	_bolt = _nut(_ramp, 1.2, end + Vector3.UP * 1.8, _gold)
	_nut(_bolt, 0.58, Vector3.DOWN * 1.2, _iron)
	_box(_bolt, Vector3(1.2, 0.1, 0.21), Vector3.UP * 0.42, _iron)


static func _edge(angle: float, side: int) -> Vector3:
	var radial := Vector3(sin(angle), 0, cos(angle))
	return radial * (Floors.radius_at(angle) + side * Floors.RAMP_WIDTH * 0.5) + Vector3.UP * Floors.RAMP_HEIGHT * angle / Floors.RAMP_ARC


func raise_ramp(line: Vector3) -> void:
	_ramp.rotation.y = atan2(line.x, line.z)
	_ramp.collision_layer = 1
	_ramp.show()


func seat_bolt(f: Floors, t: float) -> void:
	var bolt := f.bolt_at(t)
	# Seating the bolt releases the lift. Retire its collision before
	# lowering it, so neither the run-out nor its camera catches a beam.
	if t >= 0.5:
		_ramp.collision_layer = 0
	_ramp.position.y = -(Floors.RAMP_HEIGHT + 8.0) * smoothstep(0.5, 1.0, t)
	_machine.seat(bolt + _ramp.position, t)
	_bolt.position = _ramp.basis.inverse() * bolt
	_bolt.rotation.y = t * TAU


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
	var front := (f.built_angle + 0.70) * Floors.RAMP_STEPS / Floors.RAMP_ARC
	for i in _boards.size():
		var board := _boards[i]
		var lift := smoothstep(-2.0, 2.0, i - front)
		board.visible = lift < 1.0
		if board.visible:
			board.transform = _board_frames[i]
			board.position.y += lift * 4.0
			if not Motion.reduced_motion:
				board.rotate_object_local(Vector3.RIGHT, lift * 0.6)


func pose(f: Floors, y: float) -> void:
	_machine.work(f, y)
	_tools.position.y = y
	var k := f.current_floor()
	_working(f, k)
	if _landing.visible:
		_landing.position.y += y
	_tools.visible = k > 0
	if k == 0:
		_lay_planks(f)
		_bolt.position = _ramp.basis.inverse() * f.bolt_at()
		return
	_hump.visible = k < 3
	_hump.position = f.hump + Vector3.UP * (-0.16 + 0.16 * sin(f.age * 6.0))
	_mark.visible = f.bite_left > 0 or f.debris_left > 0
	_mark.position = f.hump if f.bite_left > 0 else f.debris
	_slab.visible = f.debris_left > 0
	_slab.position = f.debris + Vector3.UP * f.debris_left * 8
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
			row.ring.position = at
		var fixing: bool = k == 2 and not f.repairs.is_empty() and f.repairs.front() == i
		row.patch.visible = state == Floors.PATCH or fixing
		if fixing:
			row.patch.scale.x = clampf(f.fitted / Floors.PATCH_SECONDS, 0.01, 1.0)
		elif state == Floors.PATCH:
			row.patch.scale.x = 1.0
		if f.opening >= 0:
			row.leaf.get_parent().get_node("CatchTray").hide()
		var bump := maxf(0.0, 1.0 - at.distance_to(f.hump) / 14.0) if k < 3 else 0.0
		var knock := absf(sin(f.age * 32.0)) if f.bite_left > 0 and not Motion.reduced_motion else 0.0
		row.nut.position = at + Vector3.UP * bump * (0.4 + knock)
		row.screen.rotation.x = -bump * 0.009
		if state == Floors.OPEN:
			# The chosen casting tears off first and drops ahead of the ball.
			var elapsed := _duration - _life
			row.screen.position.y = -elapsed * (18.0 + elapsed * 22.0)
			row.screen.rotation.z = elapsed * 1.6
			row.ring.hide()
			row.nut.hide()
			row.patch.hide()
		row.jaws.visible = work
		row.jaws.position = at + Vector3.UP * (2.6 + sin(f.age * 5.0) * 0.32)
		row.jaws.rotation.y = f.age * 1.4
		row.ring.material_override = _mint if work else (_danger if state == Floors.CRACK else _gold)
		row.ring.scale.y = 3.0 if work else 1.0
		var bug := _brood[i]
		bug.visible = i < f.brood.size() and f.brood[i] != Vector3.ZERO
		if k == 3 and _flung.has(i):
			var travel := clampf((f.age - float(_flung[i])) / 1.1, 0.0, 1.0)
			bug.visible = travel < 1.0
			var start := Floors.spoke(i) * Floors.RING
			bug.position = start.lerp(Vector3.BACK * 34, travel) + Vector3.UP * (0.7 + 20 * travel * (1.0 - travel))
			bug.rotation.z = TAU * travel
		elif bug.visible:
			bug.position = f.brood[i] + Vector3.UP * (0.6 + sin(f.age * 9.0 + i) * 0.14)
