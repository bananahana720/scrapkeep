extends Node3D

# What a fender field looks like: an iron post with a coil round its foot, a bound timber drum on it, a worn cream cap
# and a cream flag that stands up once the drum has been struck. Built once; a frame only moves it.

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


class Drum extends Node3D:
	var head: Node3D
	var flag: Node3D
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
	_part(drum.head, _cyl("cap", 1.75, 1.4, 0.5), cream, CAP_Y)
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


# The post bends from its foot, and the drum rides up it on the coil.
func _pose(drum: Drum) -> void:
	var turn := drum.lean.length()
	drum.basis = Basis(Vector3(drum.lean.y, 0.0, -drum.lean.x).normalized(), turn) if turn > 0.0001 else Basis.IDENTITY
	drum.head.position.y = drum.hop
	if drum.flag != null:
		drum.flag.visible = drum.raised > 0.0
		drum.flag.rotation.z = FLAG_DOWN * (1.0 - smoothstep(0.0, 1.0, drum.raised))
