extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Braid := preload("res://assets/shaders/island_braid.gdshader")

const JERK_M := 13.0
# What flies where a blow meets the ground: how many pieces, how large a patch, how fast, and their surface.
const DEBRIS := {
	"pluck": {"bits": 34, "piece": Vector3(0.09, 0.8, 0.09), "patch": Vector3(1.2, 0.1, 22), "speed": 11.0, "skin": "w1_mooring_rope"},
	"ballast": {"bits": 30, "piece": Vector3(0.55, 0.45, 0.5), "patch": Vector3(2.2, 0.2, 2.2), "speed": 15.0, "skin": "nb3_w3_cloud_stone"},
}
# None of it is drawn this close to the lens, and it is whole from here on.
const CLEAR_M := Vector2(10, 15)
const SKIN := "res://assets/textures/pbr/%s_%s.png"
const MODEL := "res://assets/models/world_three/iw_%s.glb"

var eye: Node3D
var _shapes := {}
var _iron := _dye(Color.WHITE)
var _rims: Array[MeshInstance3D] = []
var _ropes: Array[Node3D] = []
var _lines: Array[MeshInstance3D] = []
var _strands: Array[Rope] = []
var _tail: Array[MeshInstance3D] = []
var _winches: Array[Node3D] = []
var _runs := PackedFloat32Array()
var _debris := {}
var _tops: Array = []
var _wind: Node3D
var _dark := _dye(Palette.CHARCOAL)
var _gold := _dye(Palette.AMBER)
var _shine := _dye(Palette.ANCIENT)


static func _dye(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Braid
	mat.set_shader_parameter("dye", color)
	return mat


# Single-mesh pieces share their geometry. The jointed winch and ballast
# keep their authored hierarchy, including the two separate teeth.
func _shape(key: String) -> Mesh:
	if not _shapes.has(key):
		var scene := load(MODEL % key) as PackedScene
		var model := scene.instantiate()
		var pieces := model.find_children("*", "MeshInstance3D", true, false)
		_shapes[key] = pieces[0].mesh
		model.free()
	return _shapes[key]


func _hardware(key: String) -> Node3D:
	var scene := load(MODEL % key) as PackedScene
	var model := scene.instantiate() as Node3D
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.material_override = _iron
	return model


func build(terrain, feet: Array, tops: Array) -> void:
	name = "Moorings"
	top_level = true
	global_transform = Transform3D.IDENTITY
	_tops = tops
	for i in feet.size():
		var foot: Vector3 = feet[i]
		var deck: float = terrain.height(foot.x, foot.z)
		var on_deck := deck > foot.y - 8.0
		if on_deck:
			foot.y = deck
		var rope := Node3D.new()
		rope.name = "Braid%d" % (i + 1)
		add_child(rope)
		_ropes.append(rope)
		var cords := Rope.new()
		cords.name = "Cords"
		rope.add_child(cords)
		cords.build(foot, tops[i])
		_strands.append(cords)
		_lines.append(_mesh(rope, _shape("tie"), _iron, "Tie"))
		var drum := _hardware("winch")
		drum.name = "Winch"
		rope.add_child(drum)
		drum.position = foot + Vector3.UP * 2.0
		# A rope that comes up out of the cloud is tied somewhere below it.
		drum.visible = on_deck
		_winches.append(drum)
		_runs.append(0.0)
	for kind: String in DEBRIS:
		_debris[kind] = [_bits(DEBRIS[kind]), _puffs(DEBRIS[kind])]
		for part: CPUParticles3D in _debris[kind]:
			add_child(part)
	_wind = Node3D.new()
	_wind.name = "Updraft"
	add_child(_wind)
	_wind.visible = false
	for i in 6:
		var streak := _mesh(_wind, CylinderMesh.new(), _shine, "Stream")
		streak.scale = Vector3(0.12, 3.5, 0.12)
	eye = Node3D.new()
	eye.name = "Eye"
	add_child(eye)
	for i in 3:
		var diameter := 26 - 4 * i
		var metal := _dye(Color.WHITE)
		metal.set_shader_parameter("eye_radius", diameter * 0.5)
		var rim := _mesh(eye, _shape("eye_ring_%d" % diameter), metal, "Iris")
		rim.position.z = i * 0.9
		_rims.append(rim)


func pose(point: Vector3, ball: Vector3, gone: Array[bool], hits: int, opened: bool, rig) -> void:
	eye.global_position = point
	var aim := ball - point
	if aim.cross(Vector3.UP).length() > 0.1:
		eye.look_at(point + aim, Vector3.UP, true)
	for i in _ropes.size():
		_rims[i].visible = i >= hits
		var light := (1.9 if opened else 0.45) if i == hits else 0.0
		_rims[i].material_override.set_shader_parameter("inner_light", light)
		if _ropes[i].visible and is_instance_valid(rig):
			_span(_lines[i], _tops[i], rig.tie_point(_tops[i]), 9.0)


func advance(delta: float) -> void:
	for i in _strands.size():
		_strands[i].advance(delta)
		# A drum whose rope is gone runs free and slows down.
		if _runs[i] > 0.01:
			_runs[i] *= exp(-0.7 * delta)
			_winches[i].rotate_object_local(Vector3.RIGHT, _runs[i] * delta)


func updraft(ball: Vector3, active: bool, clock: float) -> void:
	_wind.visible = active
	if active:
		_wind.position = ball
		for i in 6:
			var streak := _wind.get_child(i) as Node3D
			streak.position = Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6.0 + clock) * 8.0
			streak.position.y = fposmod(clock * 16.0 + 7.0 * i, 24.0) - 4.0


func pluck(index: int, direction: Vector3, progress: float) -> void:
	var pull := sin(PI * progress) * cos(TAU * progress)
	_strands[index].bend(direction * pull * 12.0)


# The rope parts where the ball went through, and the jerk goes through the ones that still hold.
func part_braid(index: int, at: Vector3, across: Vector3) -> void:
	_strands[index].part(at)
	_runs[index] = 14.0
	for i in _strands.size():
		if not _strands[i].parted:
			_strands[i].jerk(across * JERK_M)


func break_chain(at: Vector3) -> void:
	_wind.visible = false
	for rope in _ropes:
		rope.visible = false
	for i in 15:
		var link := _ring(self, 1.65, 1.05, _gold if i % 4 == 0 else _dark, "LooseLink")
		link.position = at
		_tail.append(link)


func tumble(point: Vector3, t: float) -> void:
	var previous := eye.global_position
	eye.global_position = point
	eye.rotation = Vector3(-TAU * t, 0.0, PI * t)
	eye.scale = Vector3.ONE * (1.0 - 0.6 * smoothstep(0.08, 0.8, t))
	# Pay out the links in sequence. A stretched link follows its neighbour,
	# while a slack one drops into the cloud.
	var anchor := point
	for i in _tail.size():
		var link := _tail[i]
		var old := link.position
		var slack := Vector3.UP * (1.0 - smoothstep(0.0, 0.32, t)) * 3.0
		var axis := (old - anchor + slack + Vector3.DOWN * 0.06).normalized()
		if axis.length_squared() < 0.5:
			axis = (previous - point).normalized()
		if axis.length_squared() < 0.5:
			axis = Vector3.UP
		link.position = anchor + axis * 2.0
		var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
		var normal := side.rotated(axis, PI * 0.5 * (i % 2))
		link.basis = Basis(axis * 1.55, normal, axis.cross(normal))
		anchor += axis * 4.0


# Splinters or chips and low dust, thrown up where a blow met the ground.
func burst(kind: String, at: Vector3, along: Vector3) -> void:
	var flat := along.slide(Vector3.UP)
	for part: CPUParticles3D in _debris[kind]:
		part.global_transform = Transform3D(Basis.looking_at(flat) if flat.length() > 0.1 else Basis.IDENTITY, at + Vector3.UP * 0.3)
		part.restart()
		part.emitting = true


static func _bits(row: Dictionary) -> CPUParticles3D:
	var piece := PrismMesh.new()
	piece.size = row.piece
	var look := StandardMaterial3D.new()
	look.albedo_texture = load(SKIN % [row.skin, "albedo"])
	look.normal_enabled = true
	look.normal_texture = load(SKIN % [row.skin, "normal"])
	look.roughness_texture = load(SKIN % [row.skin, "roughness"])
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	var bits := _thrown(row, piece, look, "Bits")
	bits.amount = row.bits
	bits.lifetime = 1.1
	bits.spread = 48.0
	bits.gravity = Vector3.DOWN * 24.0
	bits.angle_max = 360.0
	bits.scale_amount_min = 0.6
	bits.scale_amount_max = 1.5
	bits.particle_flag_rotate_y = true
	return bits


static func _puffs(row: Dictionary) -> CPUParticles3D:
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 1.0])
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var look := StandardMaterial3D.new()
	look.albedo_texture = soft
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 1.5
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	var puffs := _thrown(row, QuadMesh.new(), look, "Puffs")
	puffs.amount = 26
	puffs.lifetime = 0.9
	puffs.spread = 80.0
	puffs.gravity = Vector3.ZERO
	puffs.initial_velocity_min = 1.0
	puffs.initial_velocity_max = 5.0
	puffs.damping_min = 3.0
	puffs.damping_max = 5.0
	puffs.scale_amount_min = 1.8
	puffs.scale_amount_max = 4.0
	puffs.color = Palette.SAND
	puffs.color_ramp = Gradient.new()
	puffs.color_ramp.offsets = PackedFloat32Array([0.0, 0.1, 1.0])
	puffs.color_ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	return puffs


static func _thrown(row: Dictionary, piece: PrimitiveMesh, look: StandardMaterial3D, label: String) -> CPUParticles3D:
	look.distance_fade_min_distance = CLEAR_M.x
	look.distance_fade_max_distance = CLEAR_M.y
	piece.material = look
	var part := CPUParticles3D.new()
	part.name = label
	part.mesh = piece
	part.one_shot = true
	part.emitting = false
	part.explosiveness = 1.0
	part.local_coords = false
	part.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	part.emission_box_extents = row.patch
	part.direction = Vector3.UP
	part.initial_velocity_min = row.speed * 0.4
	part.initial_velocity_max = row.speed
	return part


func weight() -> Node3D:
	var stone := _hardware("ballast")
	add_child(stone)
	return stone


static func _span(part: MeshInstance3D, a: Vector3, b: Vector3, length: float) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	part.transform = Transform3D(Basis(x, (b - a) / length, x.cross(y)), a.lerp(b, 0.5))


static func _ring(parent: Node, outer: float, inner: float, mat: Material, label: String) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.outer_radius = outer
	ring.inner_radius = inner
	ring.rings = 32
	ring.ring_segments = 8
	return _mesh(parent, ring, mat, label)


static func _mesh(parent: Node, shape: Mesh, mat: Material, label: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	if shape is CylinderMesh:
		shape.top_radius = 1.0
		shape.bottom_radius = 1.0
		shape.radial_segments = 8
	piece.mesh = shape
	piece.material_override = mat
	parent.add_child(piece, true)
	return piece
