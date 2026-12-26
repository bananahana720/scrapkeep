extends Node3D

# A crew's sign: a picture of what waits here, built the way its world's crews build. Steel: the
# picture in cream enamel on a dark plate that turns on its pipe to face the ball, one caged lamp
# over it. Boards: a three-sided box of painted
# planks on a square timber, the shape sawn out, oiled paper behind the cut and a lantern inside. Pennant: the shape sewn on a
# streaming cloth from a stayed mast, a caged lamp on top. All read from any side.
# Lamp on: something waits here. Lamp blinking: it is running. Lamp out and the sign hanging by a
# bolt: done.
# The post has no collision. A slow ball makes it lean over and swing back, a fast one lays it down.

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Lean := preload("res://src/core/lean.gd")
const Pennant := preload("res://assets/shaders/crew_pennant.gdshader")

enum {WAITING, RUNNING, DONE}

# Wide enough that the picture is told apart from 90 m, before the road has gone past it.
const WIDTH_M := 3.2
const CENTRE_M := 6.6
# Smaller than this it is a stake beside a pickup, seen from close by on every side.
const FACING_M := 1.5
const BACKING := 1.3
const ENAMEL := Color("20272a")
# The plate hangs on the side of its pipe that faces the ball, so the pipe never runs across the picture.
const PLATE_OUT_M := SignMeshes.PIPE_RADIUS_M + 0.1
const TURN_SHARE := 0.06
const BLINK_HZ := 0.8
# Swung about its one remaining bolt until the shape's middle hangs under it.
const HANG_RAD := 0.95
const BOLT := 0.36
const FALL_SECONDS := 0.8
const FALL_RAD := 1.5
# From this speed on the ball lays it down. It goes over at once, not only once its own weight pulls.
const FALL_MPS := 10.0
const FALL_PUSH := 0.4
const FALL_ON := 0.5
const LEANS := 0.3
const KNOCK_M := Tuning.RADIUS + SignMeshes.PIPE_RADIUS_M + 0.1
const LAMP_COLOR := Palette.LEDGER_CREAM
const LAMP_ENERGY := 2.2
# The lit paper in the boards is far wider than a bulb, so it burns lower or the shape blooms away.
const LANTERN_ENERGY := 0.7
const PENNANT_HANG_RAD := -1.35
const TIMBER := Color("6e4c32")
const CLOTH := Color("4a4238")
# Hoops on the post, from the foot up, say how far the place has woken. Over each hoop a drum grows as it fills.
const BANDS := 5
const BAND_FOOT_M := 0.6
const BAND_M := 0.62
const HOOP_M := 0.2

var state := WAITING
var shape := "disc"
var style := "steel"
var fallen := false

var _width := WIDTH_M
var _centre := CENTRE_M
var _lean: Node3D
var _swing: Lean
var _post: MeshInstance3D
var _head: Node3D
var _hinge: Node3D
var _plates: Node3D
var _lamp: MeshInstance3D
var _bulb: StandardMaterial3D
var _glow := LAMP_COLOR
var _flag: Node3D
var _fall := 0.0
var _fall_axis := Vector3.RIGHT
var _blink := 0.0
var _wind := Vector3.RIGHT
var _face_light := 0.0
var _front := Vector3.ZERO
var _spar: Node3D
var _stays: Array[Node3D] = []
var _collar: Node3D
var _stirred: Array[ShaderMaterial] = []
var _bands: Array[Node3D] = []
var _drums: Array[Node3D] = []


# `how` is the world's row: its "sign" names the build, its "wind" turns a pennant. "face_light" is how strongly the lamp
# lights the picture of a plate that stands in the shade. "front" is the way the road comes: a box of boards then shows its
# picture that way only, and the two sides that would be seen edge-on are plain planks.
static func make(glyph: String, tint: Color, width := WIDTH_M, centre := CENTRE_M, how := {}) -> Node3D:
	var made := new()
	made.shape = glyph
	made.style = String(how.get("sign", "steel"))
	made._wind = how.get("wind", Vector3.RIGHT)
	made._face_light = float(how.get("face_light", 0.0))
	made._front = how.get("front", Vector3.ZERO)
	made._width = width
	made._build(tint)
	made.set_height(centre)
	return made


# The mesh that carries the shape, for a sign of that style and width.
static func face(glyph: String, width: float, how: String) -> ArrayMesh:
	match how:
		"boards":
			return SignMeshes.board(glyph, width)
		"pennant":
			return SignMeshes.plate(glyph, width * 0.85)
	return SignMeshes.plate(glyph, width)


func _build(tint: Color) -> void:
	_lean = Node3D.new()
	_lean.name = "Lean"
	add_child(_lean)
	_post = _timber() if style == "boards" else post_piece(1.0)
	_post.name = "Post"
	_lean.add_child(_post)
	_head = Node3D.new()
	_head.name = "Head"
	_lean.add_child(_head)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = Vector3(0.0, _width * 0.45, 0.0) if style == "pennant" else Vector3(BOLT, BOLT, 0.0) * _width
	_head.add_child(_hinge)
	_bulb = StandardMaterial3D.new()
	if style == "boards":
		_glow = tint.lerp(LAMP_COLOR, 0.3)
	_bulb.emission_enabled = true
	_bulb.emission = _glow
	match style:
		"boards":
			_plates = _lantern_box(tint)
		"pennant":
			_plates = _pennant(tint)
			_rig_mast()
		_:
			_plates = _enamel(tint) if _width > FACING_M else _plate_pair("Plate", shape, tint, _width)
			_weld()
	_plates.position = -_hinge.position + Vector3.BACK * (PLATE_OUT_M if _turns() else 0.0)
	_hinge.add_child(_plates)
	if style != "boards":
		_cage_lamp()
	_swing = Lean.new(_lean, LEANS)
	_light(true)
	set_process(false)


func _ready() -> void:
	add_to_group(MotionPrefs.FOLLOWERS)
	comfort_changed()
	if style == "pennant":
		global_rotation = Vector3(0.0, atan2(-_wind.z, _wind.x), 0.0)


func _cage_lamp() -> void:
	var lamp_size := _width * 0.13
	var cage := _part("Cage", SignMeshes.cage(lamp_size), _iron())
	cage.position.y = _width * 0.5 * (BACKING if _turns() else 1.0) + lamp_size * 1.4
	_head.add_child(cage)
	_lamp = _part("Lamp", SignMeshes.bulb(lamp_size), _bulb)
	_lamp.position.y = cage.position.y
	_head.add_child(_lamp)


# The picture on both faces of one dark plate with a cream edge.
func _enamel(tint: Color) -> Node3D:
	var plate := Node3D.new()
	plate.name = "Plate"
	var paint := _cut_away(PropMeshes.weathered_material(tint, 0.6, 0.0, _face_light))
	var mesh := face(shape, _width, style)
	for turn in 2:
		var view := _part("Sheet%d" % turn, mesh, paint)
		view.basis = Basis(Vector3.UP, turn * PI)
		view.position.z = 0.045 - turn * 0.09
		plate.add_child(view)
	var side := _width * BACKING
	plate.add_child(_part("Edge", PropMeshes.cached_mesh("crew_sign_edge:%.2f" % side, _backing_mesh.bind(side + 0.2, 0.05)), paint))
	plate.add_child(_part("Backing", PropMeshes.cached_mesh("crew_sign_backing:%.2f" % side, _backing_mesh.bind(side, 0.09)),
			_cut_away(PropMeshes.weathered_material(ENAMEL, 0.5, 0.1))))
	return plate


# Rust bleeds where the plates are welded to the pipe, and at the pipe's foot.
func _weld() -> void:
	var rust := _cut_away(PropMeshes.weathered_material(Palette.RUST, 0.9, 0.25))
	var mesh := PropMeshes.cached_mesh("crew_sign_collar", _collar_mesh)
	_collar = _part("Collar", mesh, rust)
	_head.add_child(_collar)
	_collar.position.y = -_width * 0.5 * (BACKING if _turns() else 1.0)
	_lean.add_child(_part("Foot", mesh, rust))


# Three planked faces, the shape sawn out of each, around one lantern. It reads from every side.
func _lantern_box(tint: Color) -> Node3D:
	var box := Node3D.new()
	box.name = "Plate"
	var side := _width * SignMeshes.BOARD_MARGIN
	var inset := side / (2.0 * sqrt(3.0))
	# Old paint, dark enough that the lit cut stands out of it.
	var paint := _cut_away(PropMeshes.weathered_material(ENAMEL, 0.85, 0.0, 0.0, "", false))
	var mesh := face(shape, _width, style)
	for turn in 3:
		var view := _part("Sheet%d" % turn, mesh if turn == 0 or _front == Vector3.ZERO else SignMeshes.plain_board(_width), paint)
		view.basis = Basis(Vector3.UP, turn * TAU / 3.0)
		view.position = view.basis.z * inset
		box.add_child(view)
	var wood := _cut_away(PropMeshes.weathered_material(TIMBER, 0.9, 0.0, 0.0, "", false))
	var lid := PropMeshes.cached_mesh("crew_sign_lid:%.2f" % side, _lid_mesh.bind(side))
	for end: float in [-0.5, 0.5]:
		var cap := _part("Lid", lid, wood)
		cap.position.y = end * side
		box.add_child(cap)
	var sides := 3 if _front == Vector3.ZERO else 1
	_lamp = _part("Lamp", PropMeshes.cached_mesh("crew_sign_screens:%s:%.2f:%d" % [shape, _width, sides], _screens_mesh.bind(shape, _width, sides)), _bulb)
	box.add_child(_lamp)
	for turn in 2:
		var wedge := _part("Wedge%d" % turn, PropMeshes.cached_mesh("crew_sign_wedge", _wedge_mesh), wood)
		wedge.basis = Basis(Vector3.UP, turn * PI) * Basis(Vector3.BACK, -0.5)
		wedge.position = Basis(Vector3.UP, turn * PI) * Vector3(0.24, 0.12, 0.0)
		_lean.add_child(wedge)
	if _front != Vector3.ZERO:
		_head.rotation.y = atan2(_front.x, _front.z)
	return box


func _pennant(tint: Color) -> Node3D:
	var flag_cloth := Node3D.new()
	flag_cloth.name = "Plate"
	var length := _width * 1.65
	var along := SignMeshes.PIPE_RADIUS_M + _width * 0.47
	var emblem := _part("Sheet0", face(shape, _width, style), _stirring(tint, along, length))
	emblem.position.x = along
	flag_cloth.add_child(emblem)
	var cloth := _part("Cloth", SignMeshes.cloth(length, _width * 0.95), _stirring(CLOTH, SignMeshes.PIPE_RADIUS_M, length))
	cloth.position.x = SignMeshes.PIPE_RADIUS_M
	flag_cloth.add_child(cloth)
	return flag_cloth


func _stirring(tint: Color, along: float, length: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Pennant
	mat.set_shader_parameter("paint", tint)
	mat.set_shader_parameter("along_m", along)
	mat.set_shader_parameter("length_m", length)
	_stirred.append(mat)
	_stir(mat)
	return mat


func _stir(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("stir", 0.33 if MotionPrefs.reduced_motion else 1.0)


func comfort_changed() -> void:
	for mat in _stirred:
		_stir(mat)
	# A running site's lamp is lit anew every frame.
	if state != RUNNING:
		_light(state != DONE)


# The spar at the head of the hoist, and two stays to the ground upwind of the cloth.
func _rig_mast() -> void:
	_spar = post_piece(1.0)
	_spar.name = "Spar"
	_spar.basis = Basis(Vector3.BACK, -PI * 0.5).scaled_local(Vector3(0.6, _width * 0.55, 0.6))
	_lean.add_child(_spar)
	for turn in 2:
		var stay := post_piece(1.0)
		stay.name = "Stay%d" % turn
		_lean.add_child(stay)
		_stays.append(stay)


# A length of the sign's own pipe, centred on its middle, for whatever else must stand or be strapped.
static func post_piece(length: float) -> MeshInstance3D:
	var view := _part("Pipe", SignMeshes.pipe(), _cut_away(_iron()))
	view.scale.y = length
	return view


func set_height(centre: float) -> void:
	_centre = centre
	_head.position.y = centre
	var top := centre + _width * 0.5
	match style:
		"boards":
			top = centre - _width * SignMeshes.BOARD_MARGIN * 0.5
		"pennant":
			top = centre + _width * 0.45 + 0.4
			_spar.position = Vector3(_width * 0.27, centre + _width * 0.45 + 0.06, 0.0)
			for turn in _stays.size():
				var foot := Vector3(-top * 0.3, 0.0, (turn * 2 - 1) * top * 0.22)
				var run := Vector3.UP * top - foot
				_stays[turn].basis = Basis(Quaternion(Vector3.UP, run.normalized())).scaled_local(Vector3(0.22, run.length(), 0.22))
				_stays[turn].position = foot + run * 0.5
	_post.position.y = top * 0.5
	_post.scale.y = top


func top_height() -> float:
	return _centre + _width * 0.5 * (BACKING if _turns() else 1.0) + _width * 0.3


func set_state(next: int) -> void:
	if next == state:
		return
	state = next
	_blink = 0.0
	_light(state != DONE)
	_hinge.rotation.z = (PENNANT_HANG_RAD if style == "pennant" else HANG_RAD) if state == DONE else 0.0
	set_process(state == RUNNING or (fallen and _fall < FALL_SECONDS) or not _swing.still())


# A second, smaller plate lower on the post: the phase a running site is in.
func flag(glyph: String, tint := Color.WHITE) -> void:
	if _flag != null:
		_flag.free()
		_flag = null
	if glyph == "":
		return
	_flag = _plate_pair("Flag", glyph, tint, _width * 0.5)
	_flag.position.y = _centre * 0.45
	_lean.add_child(_flag)


# Hoop after hoop comes up the post as `share` goes from 0 to 1, and goes again from the top. As `full` goes from
# 0 to 1 drum after drum grows out of them: one that grows is being filled now, one that stands still is kept.
func climb(share: float, full := 0.0) -> void:
	var lit := ceili(clampf(share, 0.0, 1.0) * BANDS)
	if _bands.is_empty():
		if lit == 0:
			return
		var paint := Palette.unshaded(Palette.LEDGER_CREAM)
		var top := _centre - _width * 0.5 * BACKING - BAND_M - HOOP_M
		for i in BANDS:
			var band := _part("Band%d" % i, PropMeshes.cached_mesh("crew_sign_band", _band_mesh), paint)
			band.position.y = lerpf(BAND_FOOT_M, top, float(i) / (BANDS - 1))
			_lean.add_child(band)
			_bands.append(band)
			var drum := _part("Drum%d" % i, PropMeshes.cached_mesh("crew_sign_drum", _drum_mesh), paint)
			drum.position.y = band.position.y + HOOP_M * 0.5
			_lean.add_child(drum)
			_drums.append(drum)
	for i in BANDS:
		_bands[i].visible = i < lit
		var filled := clampf(full * BANDS - i, 0.0, 1.0)
		_drums[i].visible = filled > 0.0
		_drums[i].scale.y = maxf(filled, 0.01)


func bands_lit() -> int:
	return _bands.filter(func(band): return band.visible).size()


# How much of the post stands filled, from 0 to 1.
func filled() -> float:
	return _drums.reduce(func(sum: float, drum): return sum + (drum.scale.y if drum.visible else 0.0), 0.0) / BANDS


# The way the lit picture looks that is cut into boards for one road only. Zero for a sign that is read from every side.
func lit_way() -> Vector3:
	if style != "boards" or _front == Vector3.ZERO:
		return Vector3.ZERO
	var way := _lamp.global_transform * _lamp.get_aabb().get_center() - _head.global_position
	return Vector3(way.x, 0.0, way.z).normalized()


func lamp_lit() -> bool:
	return state != DONE


func _turns() -> bool:
	return style == "steel" and _width > FACING_M


# The plate comes round to whoever is rolling up, and stops turning when the place is done.
func turn_to(ball: Vector3, steps := 1) -> void:
	if not _turns() or fallen or state == DONE or not is_inside_tree():
		return
	var way := ball - global_position
	if Vector2(way.x, way.z).length_squared() < 16.0:
		return
	_head.global_rotation.y = lerp_angle(_head.global_rotation.y, atan2(way.x, way.z), 1.0 - pow(1.0 - TURN_SHARE, steps))


# The ball at the post, going at `velocity`. True in the tick it runs into it. No body, so nothing slows it.
func brush(ball: Vector3, velocity: Vector3) -> bool:
	if fallen or not is_inside_tree():
		return false
	var off := ball - global_position
	if _swing.touched(off, velocity, KNOCK_M, _centre) <= 0.0:
		return false
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < FALL_MPS:
		_swing.knock(global_basis.inverse() * flat, flat.length() / FALL_MPS)
	else:
		# On with the ball, but mostly aside: the lens comes after the ball and must not run into it.
		var on := flat.normalized()
		var aside := on.cross(Vector3.UP)
		var way := (on * FALL_ON + aside * (1.0 if aside.dot(off) <= 0.0 else -1.0)).normalized()
		_swing.rest()
		_fall_axis = (global_basis.inverse() * Vector3.UP.cross(way)).normalized()
		fallen = true
	set_process(true)
	return true


# What the world hears of a knock on this build: iron or timber.
func knock_fact() -> String:
	return "sign_knocked" if style == "boards" else "wheel_knocked"


func _process(delta: float) -> void:
	if fallen and _fall < FALL_SECONDS:
		_fall = minf(FALL_SECONDS, _fall + delta)
		var share := _fall / FALL_SECONDS
		_lean.transform.basis = Basis(_fall_axis, FALL_RAD * share * lerpf(share, 1.0, FALL_PUSH))
	elif not fallen:
		_swing.step(delta)
	if state == RUNNING:
		_blink = fmod(_blink + delta * FlashGuard.rate(BLINK_HZ), 1.0)
		_light(FlashGuard.blink(_blink < 0.6))
	elif _fall >= FALL_SECONDS or (not fallen and _swing.still()):
		set_process(false)


func _light(lit: bool) -> void:
	_bulb.emission_energy_multiplier = FlashGuard.emit(LANTERN_ENERGY if style == "boards" else LAMP_ENERGY) if lit else 0.0
	_bulb.albedo_color = _glow if lit else Palette.CHARCOAL


func _plate_pair(part_name: String, glyph: String, tint: Color, width: float) -> Node3D:
	var pair := Node3D.new()
	pair.name = part_name
	var mesh := SignMeshes.plate(glyph, width)
	# The camera cuts through a plate that comes between it and the ball.
	var paint := _cut_away(PropMeshes.weathered_material(tint, 0.7, 0.0))
	for turn in 2:
		var view := _part("Sheet%d" % turn, mesh, paint)
		view.rotation.y = turn * PI * 0.5
		pair.add_child(view)
	return pair


static func _part(part_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = part_name
	view.mesh = mesh
	view.material_override = material
	return view


static func _iron() -> Material:
	return PropMeshes.weathered_material(Palette.CHARCOAL, 0.55, 0.55)


# One cut-away copy of each paint, kept on the paint itself so it dies with it.
static func _cut_away(paint: Material) -> Material:
	if not paint.has_meta("cut_away"):
		paint.set_meta("cut_away", ClearViewProps.material(paint))
	return paint.get_meta("cut_away")


static func _timber() -> MeshInstance3D:
	return _part("Pipe", PropMeshes.cached_mesh("crew_sign_timber", _timber_mesh),
			_cut_away(PropMeshes.weathered_material(TIMBER, 0.9, 0.0, 0.0, "", false)))


# One metre of square timber, centred on its middle.
static func _timber_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.24, 1.0, 0.24), 0.0)
	return st.commit()


static func _wedge_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.14, 0.46, 0.2), 0.02)
	return st.commit()


# A triangle of planks closing the box, its sides flush with the three faces.
static func _lid_mesh(side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := side / sqrt(3.0)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, around, around, 0.09, 3, 0.0, 0.5, Transform3D(Basis(Vector3.UP, -PI / 6.0)))
	return st.commit()


# The paper behind each sawn face, just wider than its cut.
static func _screens_mesh(glyph: String, width: float, sides: int) -> ArrayMesh:
	var side := width * SignMeshes.BOARD_MARGIN
	var paper := SignMeshes.plate(glyph, side * SignMeshes.SAWN * 1.04)
	var st := SurfaceTool.new()
	for turn in sides:
		var facing := Basis(Vector3.UP, turn * TAU / 3.0)
		st.append_from(paper, 0, Transform3D(facing, facing.z * (side / (2.0 * sqrt(3.0)) - SignMeshes.BOARD_M)))
	return st.commit()


static func _backing_mesh(side: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(side, side, thick), 0.02)
	return st.commit()


static func _band_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, BAND_M * 0.8, BAND_M * 0.8, HOOP_M, 12, 0.03)
	return st.commit()


# It stands on its foot, so that it grows upwards.
static func _drum_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.UP * BAND_M * 0.5, BAND_M * 0.7, BAND_M * 0.7, BAND_M, 12, 0.04)
	return st.commit()


static func _collar_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := SignMeshes.PIPE_RADIUS_M
	PropMeshes.bevel_cyl(st, Vector3.ZERO, radius * 2.1, radius * 1.35, 0.24, 8, 0.02)
	return st.commit()
