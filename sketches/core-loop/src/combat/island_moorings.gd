extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Lash := preload("res://src/combat/island_lash.gd")
const Ballast := preload("res://src/combat/island_ballast.gd")
const Winch := preload("res://src/combat/island_winch.gd")
const Braid := preload("res://assets/shaders/island_braid.gdshader")
const Middle := preload("res://assets/shaders/ring_middle.gdshader")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const JERK_M := 13.0
# Round the outside of a wheel's ring, which is 7 m to its rim, so the way through it stays free.
const HOOP_R := 8.0
const HOOP_THICK_M := 0.6
const RING_R := 7.0
const HOOP_APART_M := 2.2
const HOOP_BANDS := 6
const HOOP_TURN := 0.5
const HOOP_FALLS_S := 0.9
# The iron eye (iw_tie.glb): from its middle to the outside of its plate, and from the rope's end to there.
const PLATE_M := 6.2
const EYE_M := PLATE_M + 4.5
# The rope without a winch is drawn down to here: under the lowest cloud, and inside the rock of the deck before the gap.
const UNDER_THE_CLOUD_Y := -70.0
# What flies where a blow meets the ground, and where a rope is cut: how many pieces, how large a patch, how fast, and their surface.
const DEBRIS := {
	"pluck": {"bits": 34, "puffs": 52, "piece": Vector3(0.09, 0.8, 0.09), "patch": Vector3(1.2, 0.1, 22), "skin": "w1_mooring_rope"},
	"cut": {"bits": 30, "puffs": 14, "piece": Vector3(0.09, 1.1, 0.09), "patch": Vector3(1.0, 2.4, 1.0), "skin": "w1_mooring_rope"},
	"ballast": {"bits": 30, "puffs": 26, "piece": Vector3(0.55, 0.45, 0.5), "patch": Vector3(2.2, 0.2, 2.2), "skin": ""},
	"knock": {"bits": 9, "puffs": 3, "piece": Vector3(0.09, 0.8, 0.09), "patch": Vector3(0.8, 0.8, 0.8), "skin": "w1_mooring_rope"},
	# A drum gives nothing: a little dust that stays low, and no splinter flies.
	"drum": {"bits": 0, "puffs": 12, "piece": Vector3.ONE, "patch": Vector3(1.6, 0.4, 0.4), "skin": "", "mps": Vector2(2, 5)},
}
# It all flies on the way the ball rolls and faster than most balls, so that it never comes between ball and lens.
const BITS_MPS := Vector2(22, 34)
const PUFFS_MPS := Vector2(16, 28)
# None of it is drawn this close to the lens, and it is whole from here on. The ball is seen from 7 to 9 m away.
const CLEAR_M := Vector2(4, 7)
const MODEL := "res://assets/models/world_three/iw_%s.glb"

var eye: Node3D
var _shapes := {}
var _iron := _dye(Color.WHITE)
var _rims: Array[MeshInstance3D] = []
var _ropes: Array[Node3D] = []
var _lines: Array[MeshInstance3D] = []
var _strands: Array[Rope] = []
var _tail: Array[MeshInstance3D] = []
var _winches: Array[Winch] = []
# One hemp hoop for each rope, on the ring of the wheel that leads to it. It turns while its rope holds.
var _hoops := {}
# For each wheel the sign in the middle of its ring, and the ropes it leads to.
var _middles: Array[Dictionary] = []
var _debris := {}
# Particles that stand where they are needed and are thrown in so many ticks.
var _placed := {}
# Two, because one may still be drawn in when the next is thrown.
var _lashes: Array[Lash] = [Lash.new(), Lash.new()]
var _ballast := Ballast.new()
# Where the ropes hold on to the mountain while it hangs upright, and what knows how it hangs.
var _holds: Array = []
var _rig
var _wind: Node3D
var _dark := _dye(Palette.CHARCOAL)
var _gold := _dye(Palette.AMBER)
var _shine := _dye(Palette.ANCIENT)


static func _dye(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Braid
	mat.set_shader_parameter("dye", color)
	return mat


# Single-mesh pieces share their geometry.
func _shape(key: String) -> Mesh:
	if not _shapes.has(key):
		var scene := load(MODEL % key) as PackedScene
		var model := scene.instantiate()
		var pieces := model.find_children("*", "MeshInstance3D", true, false)
		_shapes[key] = pieces[0].mesh
		model.free()
	return _shapes[key]


# Each rope runs along the line from its foot through its top. `holds` says where on the rock it ends: on that line or
# beside it. Without them it ends at its top.
func build(terrain, feet: Array, tops: Array, holds: Array = []) -> void:
	name = "Moorings"
	top_level = true
	global_transform = Transform3D.IDENTITY
	_holds = holds if not holds.is_empty() else tops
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
		var line: Vector3 = (tops[i] - foot).normalized()
		cords.build(foot, foot + line * ((_holds[i] - foot).dot(line) - EYE_M), on_deck, UNDER_THE_CLOUD_Y)
		_strands.append(cords)
		_lines.append(_mesh(rope, _shape("tie"), _iron, "Tie"))
		# It is moved each drawn frame.
		_lines[i].physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var winch := Winch.new()
		winch.build(_iron)
		rope.add_child(winch)
		winch.position = foot + Vector3.UP * Winch.MIDDLE_M
		# A rope that comes up out of the cloud is tied somewhere below it.
		winch.set_there(on_deck)
		_winches.append(winch)
	_hang_on()
	for lash in _lashes:
		add_child(lash)
	add_child(_ballast)
	for kind: String in DEBRIS:
		_debris[kind] = [_puffs(DEBRIS[kind])]
		if DEBRIS[kind].bits > 0:
			_debris[kind].append(_bits(DEBRIS[kind]))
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
	_rig = rig
	for i in _ropes.size():
		_rims[i].visible = i >= hits
		var light := (1.9 if opened else 0.45) if i == hits else 0.0
		_rims[i].material_override.set_shader_parameter("inner_light", light)


# Each drawn frame, after the mountain has moved.
func _process(_delta: float) -> void:
	_hang_on()


# Every eye sits on the rock, whichever way it leans, and the rope's end goes with it. That holds for a cut one too.
func _hang_on() -> void:
	for i in _strands.size():
		var hold := hold_of(i)
		var up := _strands[i].way_up(hold)
		_strands[i].hold_at(hold - up * EYE_M)
		_span(_lines[i], hold - up * EYE_M, hold - up * (EYE_M - 9.0), 9.0)


# The middle of a drawn rope at this height, for the fight: where the mountain stands in this tick, not between two.
func middle_of(index: int, height: float) -> Vector3:
	var hold: Vector3 = _rig.stands(_holds[index]) if is_instance_valid(_rig) else _holds[index]
	return _strands[index].middle_at(height, hold - _strands[index].way_up(hold) * EYE_M)


# Where on the rock the eye of this rope belongs now.
func hold_of(index: int) -> Vector3:
	return _rig.carried(_holds[index]) if is_instance_valid(_rig) else _holds[index]


# Where the plate of its drawn eye is.
func eye_plate(index: int) -> Vector3:
	return _lines[index].global_transform * Vector3(0.0, PLATE_M, 0.0)


# And where the rope runs into it.
func eye_foot(index: int) -> Vector3:
	return _lines[index].global_transform * Vector3(0.0, PLATE_M - EYE_M, 0.0)


func advance(delta: float) -> void:
	_throw_placed()
	for lash in _lashes:
		lash.advance(delta)
	_ballast.advance(delta)
	_turn_hoops(delta)
	for i in _strands.size():
		_strands[i].advance(delta)
		_winches[i].advance(delta)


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


# A ball went into the rope and did not part it.
func knock(index: int, at: Vector3, way: Vector3, terrain) -> void:
	_strands[index].shiver(at, way)
	burst("knock", at, way, way, terrain)


# So a glance at a wheel says how many ropes it still leads to. One without a hoop leads nowhere.
func hang_hoops(wheels: Array) -> void:
	for wheel: Dictionary in wheels:
		_middles.append({"sign": _middle(wheel), "ropes": wheel.ropes})
		for k in wheel.ropes.size():
			var hoop := Node3D.new()
			hoop.name = "Hoop%d" % (wheel.ropes[k] + 1)
			add_child(hoop)
			var way: Vector3 = wheel.way.normalized()
			hoop.transform = Transform3D(Basis.looking_at(way), wheel.mouth - way * HOOP_APART_M * (k + 0.5))
			var turning := Node3D.new()
			hoop.add_child(turning)
			var round_it := _ring(turning, HOOP_R + HOOP_THICK_M, HOOP_R - HOOP_THICK_M, Ballast.scanned("w1_mooring_rope", 0.0), "Hemp")
			round_it.rotation.x = PI * 0.5
			for i in HOOP_BANDS:
				var a := TAU * i / HOOP_BANDS
				var band := _mesh(turning, CylinderMesh.new(), _dark, "Tar")
				band.position = Vector3(cos(a), sin(a), 0.0) * HOOP_R
				band.rotation.z = a
				band.scale = Vector3(HOOP_THICK_M * 1.25, 0.9, HOOP_THICK_M * 1.25)
			_hoops[wheel.ropes[k]] = {"hoop": hoop, "turning": turning, "at": hoop.position, "falls": -1.0}


# The rope to go for now, or -1 for none.
func call_rope(index: int) -> void:
	for i in _strands.size():
		_strands[i].beckon(i == index)


# A pilot aims through a ring, not at its rim. Its face is turned to where a ball comes from.
func _middle(wheel: Dictionary) -> MeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = Middle
	look.set_shader_parameter("light", Palette.LEDGER_CREAM)
	look.set_shader_parameter("hem", Palette.CHARCOAL)
	look.set_shader_parameter("beat", 0.0 if MotionPrefs.reduced_motion else 1.0)
	look.set_shader_parameter("strength", FlashGuard.info(1.0) if FlashGuard.on else 1.0)
	var card := QuadMesh.new()
	card.size = Vector2.ONE * RING_R * 2.0
	var shown := _mesh(self, card, look, "RingMiddle")
	shown.transform = Transform3D(Basis.looking_at(wheel.way.normalized()), wheel.mouth)
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shown


# Whether the hoop of this rope still hangs at its wheel.
func hoop_hangs(index: int) -> bool:
	return _hoops.has(index) and _hoops[index].falls < 0.0


func _turn_hoops(delta: float) -> void:
	for row: Dictionary in _hoops.values():
		if row.falls < 0.0:
			if not MotionPrefs.reduced_motion:
				row.turning.rotate_z(HOOP_TURN * delta)
			continue
		row.falls = minf(row.falls + delta, HOOP_FALLS_S)
		var t: float = row.falls / HOOP_FALLS_S
		row.hoop.position = row.at + Vector3.DOWN * HOOP_R * 2.4 * t * t
		row.hoop.visible = t < 1.0


# The winch a ball has just hit, or -1.
func winch_hit(at: Vector3, before: Vector3, after: Vector3) -> int:
	for i in _winches.size():
		if _winches[i].was_hit(at, before, after):
			return i
	return -1


# Dust where the ball met it: before the ball as the lens sees it, and it rises where it is.
func knock_drum(at: Vector3, way: Vector3) -> void:
	for part: CPUParticles3D in _debris["drum"]:
		part.global_transform = Transform3D(Basis.looking_at(way), at + way * Tuning.RADIUS)
		part.direction = Vector3.UP
		part.reset_physics_interpolation()
		_placed[part] = 2


# How far up this rope a shiver is, or -1.
func shiver_at(index: int) -> float:
	return _strands[index].shiver_at()


# The rope parts where the ball went through, and the jerk goes through the ones that still hold.
func part_braid(index: int, at: Vector3, across: Vector3) -> void:
	_strands[index].part(at)
	_winches[index].run_free(14.0)
	if _hoops.has(index):
		_hoops[index].falls = 0.0
	for row in _middles:
		row.sign.visible = row.ropes.any(func(i: int) -> bool: return not _strands[i].parted)
	for i in _strands.size():
		if not _strands[i].parted:
			_strands[i].jerk(across * JERK_M)


func break_chain(at: Vector3) -> void:
	_wind.visible = false
	for rope in _ropes:
		rope.visible = false
	for winch in _winches:
		winch.set_there(false)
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


func throw_lash(foot: Vector3, along: Vector3, terrain, warn: float) -> void:
	var free := _lashes[0] if _lashes[0].age() >= _lashes[1].age() else _lashes[1]
	free.throw(foot, along, terrain, warn)


func drop_ballast(spot: Vector3, way: Vector3, warn: float) -> void:
	_ballast.fall(spot, way, warn)


func call_back() -> void:
	for lash in _lashes:
		lash.call_back()
	_ballast.call_back()


# Splinters or chips and low dust, thrown up where a blow met the ground: to both sides and on ahead of the ball, so
# that none of it flies between the ball and the lens behind it.
func burst(kind: String, at: Vector3, along: Vector3, way: Vector3, terrain) -> void:
	if kind == "ballast":
		_ballast.shatter(terrain)
	var level := along.slide(Vector3.UP).normalized()
	var turned := Basis.looking_at(level)
	var patch: Vector3 = DEBRIS[kind].patch
	var from := at + way * 5.0 + level * patch.z * level.dot(way) + Vector3.UP * 0.3
	for part: CPUParticles3D in _debris[kind]:
		part.global_transform = Transform3D(turned, from)
		part.direction = turned.inverse() * (Vector3.UP * 0.4 + way)
		part.reset_physics_interpolation()
		_placed[part] = 2


# Particles start where their node was a tick ago. So they are placed first and thrown in the next tick.
func _throw_placed() -> void:
	for part: CPUParticles3D in _placed.keys():
		_placed[part] -= 1
		if _placed[part] == 0:
			_placed.erase(part)
			part.restart()
			part.emitting = true


static func _bits(row: Dictionary) -> CPUParticles3D:
	var piece := PrismMesh.new()
	piece.size = row.piece
	piece.material = Ballast.scanned(row.skin, 0.0) if row.skin != "" else Ballast.granite()
	var bits := _thrown(row, piece, "Bits")
	bits.amount = row.bits
	bits.lifetime = 1.1
	bits.spread = 32.0
	bits.initial_velocity_min = BITS_MPS.x
	bits.initial_velocity_max = BITS_MPS.y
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
	look.distance_fade_min_distance = CLEAR_M.x
	look.distance_fade_max_distance = CLEAR_M.y
	var card := QuadMesh.new()
	card.material = look
	var puffs := _thrown(row, card, "Puffs")
	puffs.amount = row.puffs
	puffs.lifetime = 0.9
	puffs.spread = 34.0
	puffs.gravity = Vector3.ZERO
	var mps: Vector2 = row.get("mps", PUFFS_MPS)
	puffs.initial_velocity_min = mps.x
	puffs.initial_velocity_max = mps.y
	puffs.damping_min = 8.0
	puffs.damping_max = 14.0
	puffs.scale_amount_min = 1.8
	puffs.scale_amount_max = 4.0
	puffs.color = Palette.SAND
	puffs.color_ramp = Gradient.new()
	puffs.color_ramp.offsets = PackedFloat32Array([0.0, 0.1, 1.0])
	puffs.color_ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	return puffs


static func _thrown(row: Dictionary, piece: Mesh, label: String) -> CPUParticles3D:
	var part := CPUParticles3D.new()
	part.name = label
	part.mesh = piece
	part.one_shot = true
	part.emitting = false
	part.explosiveness = 1.0
	part.local_coords = false
	part.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	part.emission_box_extents = row.patch
	return part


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
