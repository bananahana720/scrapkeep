extends Node3D
# What stands round the great ball in its last bowl: paving and terraces, the polished ring, the walled mouths, the arcade on the
# rim, the stack over the hearth, the spout over the basin, the vault at the end of the climb, and the sky with the morning in it.
# A drawing only. Everything a ball could reach lies on the ground or stands where a solid is. The mouths alone have none.

const GreatBout := preload("res://src/world/great_bout.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const BOWL: Shader = preload("res://assets/shaders/great_bowl.gdshader")
const SKY: Shader = preload("res://assets/shaders/great_sky.gdshader")
const FALL: Shader = preload("res://assets/shaders/great_fall.gdshader")
const RIM: PackedScene = preload("res://assets/models/world_four/great_rim.glb")
const STACK: PackedScene = preload("res://assets/models/world_four/great_stack.glb")
const SPOUT: PackedScene = preload("res://assets/models/world_four/great_spout.glb")
const VAULT: PackedScene = preload("res://assets/models/world_four/great_vault.glb")
const POST: PackedScene = preload("res://assets/models/world_four/great_post.glb")
const BRICKS: PackedScene = preload("res://assets/models/world_four/great_mouth.glb")
const WallInLumps := preload("res://src/presentation/wall_in_lumps.gd")
# The frame of a mouth is that of the park's walled ways.
const FRAME: PackedScene = preload("res://assets/models/park/track_mouth.glb")

# The bays of the arcade, once round from the far end of the climb. W stands, B lost the crown of its arch, A is a pier alone, and
# a dot is open: the two ways, the stack and the spout. An arch ends on the pier before it, so after a dot comes an A.
const BAYS := "..AWWBWWBWWW.AWWBWWAWWW...AWBWWWBWWW.AWWWBWWAWW."
const KINDS := {"W": "Whole", "B": "Ruin", "A": "Ruin"}
# The model Ruin holds both rare bays, so that they are one draw. By its colour each instance shows one of them: blue is the
# broken arch, alpha the pier alone (track_finish.gdshader). Every other model is all alpha.
const SHOWS := {"W": Color(1, 1, 1, 1), "B": Color(1, 1, 1, 0), "A": Color(1, 1, 0, 1)}
const RIM_M := 229.2
const RIM_Y := 111.0
const STACK_AT := Vector3(-245.0, 104.0, 0.0)
const SPOUT_AT := Vector3(232.0, 110.0, 0.0)
# Where the lip of the trough is, how wide its water falls and how far out it lands.
const LIP_AT := Vector3(217.8, 115.4, 0.0)
const FALL_WIDE_M := 1.5
const FALL_OUT_M := 5.0
const FALL_BITS := 12
# The front of the stone is here when it breaks a mouth open.
const DOOR_M := 137.0
const SILL_M := -1.0
# The glaze keeps so much light of its own that a shut mouth is never a black hole.
const GLAZE_SHINES := 0.30
const SKY_M := 1300.0
const SKY_AT := Vector3(0.0, 0.0, 150.0)
# The morning seen through the hole in the vault.
const HOLE_DAY_UP_M := 55.3
const HOLE_DAY_M := 6.0
# How far on the morning is: as each phase begins, more for each open mouth, at the end of the climb, and when it comes in.
const DAWN := [0.10, 0.22, 0.42, 0.55]
const DAWN_MOUTH := 0.06
const DAWN_TOP := 0.85
const DAWN_S := 9.0
# So long the light behind a mouth takes to come up, and that of the ring to go.
const MOUTH_S := 0.8

var dawn := 0.0
var doors: Array[MeshInstance3D] = []
# What a door comes apart into.
var lumps := WallInLumps.Lumps.new()
var _to := 0.0
var _ring := 0.0
var _ring_to := 0.0
var _ways := Vector3.ZERO
var _ways_to := Vector3.ZERO
var _behind := Vector3.ZERO
var _behind_to := Vector3.ZERO
var _bowl := ShaderMaterial.new()
var _sky := ShaderMaterial.new()
var _hole := ShaderMaterial.new()


func setup(ground: GreatGround, plan: Dictionary) -> void:
	var last: Array = plan.climb[-1]
	var end := Vector3(last[0], ground.height(last[0], last[2]), last[2])
	_lay_ground(ground, plan, end)
	lumps.read(BRICKS)
	for mouth: Array in plan.bout.mouths:
		_wall_up(Vector2(mouth[0], mouth[1]).normalized() * DOOR_M, ground)
	_crown()
	_roof(end)
	_lay_sky()


# A phase begins with these mouths still shut, or a climb with so much of it done, 0 to 1.
func begin(phase: int, shut: Array, climbed: float) -> void:
	_ring_to = 1.0 if phase == GreatBout.GROOVE else 0.0
	_behind_to = Vector3.ZERO
	_ways_to = Vector3.ZERO
	for i in doors.size():
		doors[i].visible = phase < GreatBout.THROWN and shut[i]
		if not shut[i] or phase >= GreatBout.THROWN:
			_behind_to[i] = 1.0
		elif phase == GreatBout.FREE:
			_ways_to[i] = 1.0
	if phase == GreatBout.THROWN:
		climb(climbed)
	else:
		_to = DAWN[phase]


func open(mouth: int) -> void:
	doors[mouth].visible = false
	_behind_to[mouth] = 1.0
	_ways_to[mouth] = 0.0
	_to += DAWN_MOUTH


func climb(done: float) -> void:
	_to = lerpf(DAWN[GreatBout.THROWN], DAWN_TOP, done)


func let_day_in() -> void:
	_to = 1.0


func _process(delta: float) -> void:
	if dawn != _to:
		dawn = move_toward(dawn, _to, delta / DAWN_S)
		_show_dawn()
	if _ring != _ring_to:
		_ring = move_toward(_ring, _ring_to, delta / MOUTH_S)
		_bowl.set_shader_parameter("ring_lit", _ring)
	if _ways != _ways_to:
		_ways = _ways.move_toward(_ways_to, delta / MOUTH_S)
		_bowl.set_shader_parameter("way_lit", _ways)
	if _behind != _behind_to:
		_behind = _behind.move_toward(_behind_to, delta / MOUTH_S)
		_bowl.set_shader_parameter("lit", _behind)


func _show_dawn() -> void:
	_sky.set_shader_parameter("day", dawn)
	_hole.set_shader_parameter("day", dawn)
	_bowl.set_shader_parameter("dawn", dawn)


func _lay_ground(ground: GreatGround, plan: Dictionary, end: Vector3) -> void:
	var moving := 0.0 if MotionPrefs.reduced_motion else 1.0
	_bowl.shader = BOWL
	var mouths: Array = plan.bout.mouths
	_bowl.set_shader_parameter("mouths", PackedVector2Array(mouths.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1]))))
	_bowl.set_shader_parameter("door_m", DOOR_M)
	_bowl.set_shader_parameter("end_room", end)
	_bowl.set_shader_parameter("round_m", plan.bout.ring)
	_bowl.set_shader_parameter("hearth", _patch(plan.fires[0]))
	_bowl.set_shader_parameter("basin", _patch(plan.pools[0]))
	_bowl.set_shader_parameter("water_y", plan.pools[0].y)
	_bowl.set_shader_parameter("motion", moving)
	ground.dress(_bowl)


static func _patch(row: Dictionary) -> Vector4:
	return Vector4(row.x, row.z, row.w * 0.5, row.l * 0.5)


# Glazed brick in a frame of clay blocks, both looking at the middle of the bowl.
func _wall_up(at: Vector2, ground: GreatGround) -> void:
	var foot := Vector3(at.x, ground.height(at.x, at.y) + SILL_M, at.y)
	var facing := Transform3D(Basis.looking_at(Vector3(-at.x, 0.0, -at.y), Vector3.UP, true), foot)
	var _frame := _stand(mesh_of(FRAME, "Mouth"), facing)
	var door := _stand(lumps.mesh, facing)
	door.set_instance_shader_parameter("loose", GLAZE_SHINES)
	doors.append(door)


# Where the bays of one kind stand, by their letter.
static func bays_of(kind: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in BAYS.length():
		if BAYS[i] == kind:
			var far := Vector3(sin(TAU * i / BAYS.length()), 0.0, cos(TAU * i / BAYS.length()))
			out.append(Transform3D(Basis.looking_at(-far, Vector3.UP, true), far * RIM_M + Vector3.UP * RIM_Y))
	return out


func _crown() -> void:
	for part: String in ["Whole", "Ruin"]:
		var bays: Array[Transform3D] = []
		var shows: Array[Color] = []
		for kind: String in KINDS:
			if KINDS[kind] == part:
				for bay in bays_of(kind):
					bays.append(bay)
					shows.append(SHOWS[kind])
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = mesh_of(RIM, part)
		many.instance_count = bays.size()
		for i in many.instance_count:
			many.set_instance_transform(i, bays[i])
			many.set_instance_color(i, shows[i])
		var view := MultiMeshInstance3D.new()
		view.multimesh = many
		view.material_override = GreatStone.FINISH
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)
	var _stack := _stand(mesh_of(STACK, "Stack"), Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), STACK_AT))
	var _spout := _stand(mesh_of(SPOUT, "Spout"), Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP, true), SPOUT_AT))
	var water := ShaderMaterial.new()
	water.shader = FALL
	water.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	var fall := MeshInstance3D.new()
	fall.mesh = _fall()
	fall.material_override = water
	fall.position = LIP_AT
	add_child(fall)


# From the lip toward the middle and down, as water falls.
static func _fall() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in FALL_BITS + 1:
		var t := float(i) / FALL_BITS
		for side: float in [-1.0, 1.0]:
			st.set_normal(Vector3.LEFT)
			st.set_uv(Vector2(side, 24.0 * t * t))
			st.add_vertex(Vector3(-FALL_OUT_M * t, -26.0 * t * t, side * FALL_WIDE_M * (0.8 + 0.5 * t)))
	return st.commit()


func _roof(end: Vector3) -> void:
	_stand(mesh_of(VAULT, "Vault"), Transform3D(Basis.IDENTITY, end)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disc := CylinderMesh.new()
	disc.top_radius = HOLE_DAY_M
	disc.bottom_radius = HOLE_DAY_M
	disc.height = 0.1
	_hole.shader = SKY
	_hole.set_shader_parameter("lid", 1.0)
	var view := MeshInstance3D.new()
	view.mesh = disc
	view.material_override = _hole
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = end + Vector3.UP * HOLE_DAY_UP_M
	add_child(view)


func _lay_sky() -> void:
	var dome := SphereMesh.new()
	dome.radius = SKY_M
	dome.height = SKY_M * 2.0
	dome.radial_segments = 32
	dome.rings = 16
	_sky.shader = SKY
	_sky.render_priority = -1
	var view := MeshInstance3D.new()
	view.mesh = dome
	view.material_override = _sky
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = SKY_AT
	add_child(view)
	_show_dawn()


func _stand(mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = GreatStone.FINISH
	view.transform = at
	add_child(view)
	return view


static func mesh_of(kit: PackedScene, part: String) -> Mesh:
	var scene := kit.instantiate()
	var view: MeshInstance3D = scene.find_child(part, true, false)
	var out := view.mesh
	scene.free()
	return out
