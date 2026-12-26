extends Node3D

# What the Pit's cage hangs from while it is the first thing to strike: an iron frame with a wheel across the way in, the
# rope over it to the Warden, and the cage's own bright plates, which dent and fly. Drawn only: nothing here is solid.

const Hoist := preload("res://src/combat/pit_hoist.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const CageOut := preload("res://src/combat/pit_cage_out.gd")
const ClearViewProps := preload("res://src/movement/clear_view_props.gd")

# Metres out on the first ramp's side: before the foot of the ramp, so that nothing hides it from anybody who comes.
const AT := 96.0
const FLOOR_UP := 0.7
const FRAME_UP := 24.0
const FRAME_HALF := 12.5
const POST := 0.6
const WHEEL := 1.7
const ROPE := 0.3
const ROPE_PARTS := 8
const ROPE_SAG := 2.2
# Reeled in, it stands over the ramps' gantries before it comes to them.
const RISES := Vector2(92.0, 42.0)
const TAKES_UP := 0.2
# It comes in on a bow, widest soon after it starts, so far off the straight way at the most, on the side it swung to: straight in it would hide its Warden.
const BOW := 12.0
const PLATE_UP := 1.75
const PLATE_TALL := 3.5
const DENT := 0.55
const DENT_LEAN := 0.4
const FADE_SECONDS := 1.2
# Outside it is this much wider than in its shaft, so that a ball that comes from the side and swings past still meets it.
# On its way in it draws together again.
const WIDER := 2.15
const DRAWS_IN := Vector2(0.1, 0.7)
# He hangs in bars of his own, in the cage's own colours: so far out from his middle at each height under his cage's floor.
# They are the thing to hit from when he drops until he is up again.
const HIVE := [[-1.0, 3.7], [-2.2, 4.25], [-4.2, 4.3], [-6.2, 3.7], [-7.9, 2.9]]
const HIVE_BARS := 8
const HIVE_BAR := 0.3
# Its hoops, by row, and how tall each is: broad ones at both ends, so that the colour carries over the whole pit floor.
const HIVE_HOOPS := {0: 0.9, 2: 0.45, 4: 1.3}
const HIVE_LIGHTS := 0.25

var out: CageOut
var posts: Array[Node3D] = []
var post_long := 0.0
var plates: Array[Node3D] = []

var _way := Vector3.FORWARD
var _foot := Vector3.ZERO
var _wheel := Vector3.ZERO
var _rope: Array[MeshInstance3D] = []
var _rider_rope: MeshInstance3D
var _paint: StandardMaterial3D
var _shown := 0.0
var _hive: MeshInstance3D
var _hive_shown := 0.0


# `way`: from the shaft towards the frame. `land`: the height of the ground at a point, in this node's own space.
func build(way: Vector3, land: Callable, look: Look, cage: Node3D, roof: MeshInstance3D, radius: float) -> void:
	name = "CageYard"
	_way = way
	_foot = way * AT
	_foot.y = land.call(_foot) + FLOOR_UP
	_wheel = way * AT + Vector3.UP * (land.call(way * AT) + FRAME_UP)
	out = CageOut.new(_wheel.y - _foot.y)
	var side := way.cross(Vector3.UP)
	post_long = FRAME_UP + 2.0
	for hand in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = _wheel + side * FRAME_HALF * hand
		add_child(hinge)
		hinge.add_child(Look.view(Look.drum(POST, post_long, 12), look.gate_iron(), Vector3.DOWN * post_long * 0.5))
		posts.append(hinge)
	var bar := Look.view(Look.box(Vector3(FRAME_HALF * 2.0 + POST * 2.0, 1.2, 1.2)), look.gate_iron())
	bar.transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), _wheel + Vector3.UP * (WHEEL + 0.6))
	add_child(bar)
	var wheel := Look.view(Look.drum(WHEEL, 0.6, 20), look.dark_iron())
	wheel.transform = Transform3D(Basis(Quaternion(Vector3.UP, side)), _wheel)
	add_child(wheel)
	for k in ROPE_PARTS + 1:
		_rope.append(Look.view(Look.drum(ROPE, 1.0, 8), look.rope()))
		add_child(_rope[k])
	_rider_rope = Look.view(Look.drum(ROPE, 1.0, 8), look.rope())
	add_child(_rider_rope)
	ClearViewProps.mark(self)
	_paint = Look.at_lens(look.to_strike())
	roof.material_override = _paint
	_hive = Look.view(_hive_bars(), Look.at_lens(look.to_strike()))
	add_child(_hive)
	var wide := 2.0 * radius * sin(PI / Look.CAGE_SIDES) + 0.1
	for k in Look.CAGE_SIDES:
		var turn := Basis(Vector3.UP, -TAU * (k + 0.5) / Look.CAGE_SIDES - PI * 0.5)
		var plate := Look.view(Look.box(Vector3(wide, PLATE_TALL, 0.2)), _paint)
		plate.transform = Transform3D(turn, turn.z * radius * cos(PI / Look.CAGE_SIDES) + Vector3.UP * PLATE_UP)
		cage.add_child(plate)
		plates.append(plate)


static func _hive_bars() -> ArrayMesh:
	var faces := PackedVector3Array()
	var point := func(k: float, row: Array) -> Vector3: return Vector3.RIGHT.rotated(Vector3.UP, TAU * k / HIVE_BARS) * row[1] + Vector3.UP * row[0]
	for k in HIVE_BARS:
		Look.beam(faces, HIVE.map(func(row: Array) -> Vector3: return point.call(k, row)), HIVE_BAR, HIVE_BAR, Vector3.RIGHT.rotated(Vector3.UP, TAU * k / HIVE_BARS))
	for at: int in HIVE_HOOPS:
		var row: Array = HIVE[at]
		Look.beam(faces, range(HIVE_BARS * 2 + 1).map(func(k: int) -> Vector3: return point.call(k * 0.5, row)), HIVE_BAR, HIVE_HOOPS[at], Vector3.UP)
	return Look.skin(faces, true)


# Where the cage is drawn now, its floor at the origin of the answer. `home`: where it belongs at its Warden.
func cage_place(home: Vector3) -> Transform3D:
	var angle := out.lean.length()
	var turn := Basis.IDENTITY
	if angle > 0.0001:
		turn = Basis(Vector3(out.lean.x, 0.0, out.lean.y).normalized().cross(Vector3.UP), angle)
	var hung := Transform3D(turn, _wheel + turn * (Vector3.DOWN * (_wheel.y - _foot.y)))
	var share := out.way_in()
	if share <= 0.0:
		return hung
	var r := AT * (1.0 - share)
	var way := Vector3(_way.x * r, lerpf(_foot.y, home.y, smoothstep(RISES.x, RISES.y, r)), _way.z * r)
	var side := _way.cross(Vector3.UP)
	way += side * BOW * sin(PI * sqrt(share)) * (1.0 if out.sent.dot(Vector2(side.x, side.z)) >= 0.0 else -1.0)
	return hung.interpolate_with(Transform3D(Basis.IDENTITY, way), smoothstep(0.0, TAKES_UP, share))


# How much wider than in its shaft the cage is now: what is drawn and what a ball meets.
func wide() -> float:
	return lerpf(WIDER, 1.0, smoothstep(DRAWS_IN.x, DRAWS_IN.y, out.way_in()))


func at_rest_place() -> Vector3:
	return _foot


# `hung`: the floor of his cage, that he hangs under. `eye`: the ring on the cage's roof. `rider`: the top of the Warden. `sheave`: the wheel over him.
func pose(eye: Vector3, rider: Vector3, sheave: Vector3, tied: bool, hung: Vector3) -> void:
	_hive.position = hung
	_rider_rope.visible = tied
	Look.span(_rider_rope, rider, sheave)
	var away := out.stage != CageOut.Stage.HOME and tied
	for part in _rope:
		part.visible = away
	if not away:
		return
	var reeled := smoothstep(0.0, TAKES_UP, out.way_in())
	var top := (_wheel + Vector3.UP * WHEEL).lerp(eye, reeled)
	Look.span(_rope[ROPE_PARTS], eye, _wheel.lerp(eye + Vector3.UP * 0.1, reeled))
	var taut := clampf(out.since_ram * 0.6, 0.0, 1.0)
	var sag := ROPE_SAG * taut * (1.0 - reeled) + 0.7 * sin(out.since_ram * 40.0) * exp(-4.0 * out.since_ram) if out.since_ram < 8.0 else ROPE_SAG
	var from := top
	for k in ROPE_PARTS:
		var share := (k + 1.0) / ROPE_PARTS
		var to := top.lerp(rider, share) + Vector3.DOWN * sag * 4.0 * share * (1.0 - share)
		Look.span(_rope[k], from, to)
		from = to


func hive() -> MeshInstance3D:
	return _hive


func topple(lean: Basis, middle: Vector3) -> void:
	_hive.transform = Transform3D(lean, middle + lean * (_hive.position - middle))


# The plate a ball coming this way meets is bent in, and those beside it a little.
func dent(velocity: Vector3) -> void:
	var from := -velocity.slide(Vector3.UP).normalized()
	for plate in plates:
		if not is_instance_valid(plate):
			continue
		var share := clampf((plate.basis.z.normalized().dot(from) - 0.5) * 2.0, 0.0, 1.0)
		plate.position -= plate.basis.z * DENT * share
		plate.basis = plate.basis * Basis(Vector3.RIGHT, DENT_LEAN * share)


# The plates that come off when the lid springs: every second one.
func loose_plates() -> Array[Node3D]:
	var loose: Array[Node3D] = []
	for k in range(0, plates.size(), 2):
		loose.append(plates[k])
		plates[k] = null
	return loose


# All that is still on his cage: its plates, and his bars in as many pieces as they have sides.
func break_up() -> Array:
	var parts: Array = plates.filter(func(plate) -> bool: return is_instance_valid(plate))
	plates.clear()
	for k in HIVE_BARS:
		var faces := PackedVector3Array()
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / HIVE_BARS)
		Look.beam(faces, HIVE.map(func(row: Array) -> Vector3: return side * row[1] + Vector3.UP * row[0]), HIVE_BAR, HIVE_BAR, side)
		for at: int in HIVE_HOOPS:
			var row: Array = HIVE[at]
			Look.beam(faces, range(3).map(func(j: int) -> Vector3: return side.rotated(Vector3.UP, TAU * j * 0.5 / HIVE_BARS) * row[1] + Vector3.UP * row[0]), HIVE_BAR, HIVE_HOOPS[at], Vector3.UP)
		var bar := Look.view(Look.skin(faces, true), _hive.material_override)
		bar.transform = _hive.transform
		add_child(bar)
		parts.append(bar)
	_hive.visible = false
	return parts


# Bright while it is the thing to strike, then plain worn steel.
# `pales`: how much of their colour his bars have lost for a moment.
func step(delta: float, to_strike: bool, beat: float, open: bool, pales := 0.0) -> void:
	_hive_shown = move_toward(_hive_shown, 1.0 if open else 0.0, delta / HIVE_LIGHTS)
	(_hive.material_override as StandardMaterial3D).albedo_color = Look.WORN_STEEL.lerp(Look.TO_STRIKE, _hive_shown * (1.0 - pales))
	_shown = move_toward(_shown, 1.0 if to_strike else 0.0, delta / FADE_SECONDS)
	_paint.albedo_color = Look.WORN_STEEL.lerp(Look.TO_STRIKE, _shown) * (1.0 + beat * _shown)


# Whether he himself is painted as the thing to strike now.
func hive_bright() -> bool:
	return _hive_shown > 0.5


func bright() -> bool:
	return _shown > 0.5
