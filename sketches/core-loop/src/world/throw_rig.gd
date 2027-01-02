extends Node3D

# What one throwing machine looks like, and how it shows what it does: the belt runs over its rollers, the buffer's
# springs give and come back, the stamps drop, the tipple tips over. Each kind has an outline of its own.
# Only a picture: the solids are throw_line.gd's, and no piece here is one.

const PartBox := preload("res://src/core/part_box.gd")
const ThrowLook := preload("res://src/world/throw_look.gd")

const BEAM_TONE := Color(0.8, 0.8, 0.8)
const DEEP := Color(0.35, 0.35, 0.37)
# How long each kind moves after a hit.
const MOVE_S := {"belt": 1.0, "buffer": 0.75, "stamp": 1.2, "tipple": 1.0}
const BELT_MPS := 5.0
const BELT_RUSH := 19.0
const BAND_R := 0.5
const BAND_Z := -0.14
const ROLLER_R := 0.3
const ROLLER_GAP := 2.4
const SPRING_FOOT := -1.4
const SPRING_M := 1.9
const STAMP_DROP := 4.0
const TIP := 0.5
const HOOP_AT := Vector3(0.0, 3.2, -2.2)
const HOOP_R := 3.2

# Everything a hit moves; the round plate rides on it.
var part: Node3D

var _look: ThrowLook
var _kind := ""
var _size := Vector3.ZERO
var _age := INF
var _run := 0.0
var _rollers: MultiMesh
var _spots: Array[Vector3] = []
var _springs: Node3D
var _wheel: Node3D


func setup(kind: String, size: Vector3, look: ThrowLook) -> void:
	name = "Rig"
	_kind = kind
	_size = size
	_look = look
	part = Node3D.new()
	part.name = "Part"
	add_child(part)
	call("_" + kind)


func hit() -> void:
	_age = 0.0


# How far in front of the machine's middle the round plate hangs, and whether a hit takes it along.
func plate_z() -> float:
	return _size.z * 0.5 + (-0.29 if _kind == "belt" else 0.05)


func plate_host() -> Node3D:
	return self if _kind == "stamp" else part


# The same at any frame rate: every place is read off the age of the hit.
func step(delta: float) -> void:
	if _kind == "belt":
		_run_belt(delta)
	if _age == INF:
		return
	_age += delta
	var over: bool = _age >= MOVE_S[_kind]
	match _kind:
		"belt":
			part.position.z = 0.0 if over else 0.35 * sin(PI * minf(_age / 0.3, 1.0))
		"buffer":
			var out := 0.0 if over else _spring(_age)
			part.position.z = out
			_springs.scale.z = (SPRING_M + out) / SPRING_M
		"stamp":
			part.position.y = 0.0 if over else -STAMP_DROP * _drop(_age)
			_wheel.rotation.x = part.position.y / 0.9
		"tipple":
			var lean := 0.0 if over else TIP * minf(_age / 0.12, 1.0) * (1.0 - smoothstep(0.35, 1.0, _age))
			var turn := Basis(Vector3.RIGHT, lean)
			part.transform = Transform3D(turn, HOOP_AT - turn * HOOP_AT)
	if over:
		_age = INF


# It gives first, then it throws, then it swings out.
static func _spring(age: float) -> float:
	if age < 0.08:
		return -0.4 * sin(PI * age / 0.08)
	var t := age - 0.08
	return 1.1 * exp(-6.0 * t) * sin(TAU * t / 0.34) * (1.0 - smoothstep(0.45, 0.67, t))


# It falls, lies, and is lifted slowly.
static func _drop(age: float) -> float:
	return minf(age / 0.1, 1.0) ** 2 if age < 0.1 else 1.0 - smoothstep(0.3, 1.2, age)


func _run_belt(delta: float) -> void:
	var speed := BELT_MPS + (BELT_RUSH * exp(-4.0 * _age) if _age < INF else 0.0)
	_run += speed * delta
	_look.canvas().uv1_offset.x = -fposmod(_run / ThrowLook.ARROW_GAP, 1.0)
	for i in _spots.size():
		var thick := BAND_R / ROLLER_R if i < 2 else 1.0
		var turn := Basis(Vector3.UP, fposmod(_run / (ROLLER_R * thick), TAU))
		_rollers.set_instance_transform(i, Transform3D(turn.scaled(Vector3(thick, 1.0, thick)), _spots[i]))
	_wheel.rotation.y = fposmod(_run / 1.3, TAU)


# A canvas belt on edge: a long low frame of timber with a row of roller heads along its top.
func _belt() -> void:
	var half := _size.x * 0.5
	var still := ThrowLook.Weld.new()
	var beam := _look.beam()
	var post := _look.post()
	var iron := _look.iron()
	still.box(beam, Vector3(_size.x - 0.3, 0.4, 1.1), Vector3(0.0, 0.2, -0.25), Basis.IDENTITY, BEAM_TONE)
	still.box(beam, Vector3(_size.x - 0.6, 0.42, 0.34), Vector3(0.0, 3.35, -1.05), Basis.IDENTITY, BEAM_TONE)
	still.box(beam, Vector3(_size.x - 0.6, 0.3, 0.3), Vector3(0.0, 1.7, -1.05), Basis.IDENTITY, BEAM_TONE)
	var bays := 7
	for i in bays + 1:
		var x := lerpf(-half + 0.6, half - 0.6, float(i) / bays)
		still.box(post, Vector3(0.42, 3.7, 0.42), Vector3(x, 1.85, -1.0), Basis.IDENTITY, BEAM_TONE)
		still.bar(post, Vector3(x, 0.1, -1.75), Vector3(x, 2.7, -1.15), 0.3, 0.3, BEAM_TONE)
		still.box(iron, Vector3(0.62, 0.2, 0.62), Vector3(x, 3.35, -1.02))
	# The housings the two end drums stand in.
	for side: float in [-1.0, 1.0]:
		var x := side * (half - 0.62)
		still.box(iron, Vector3(1.35, 0.32, 1.3), Vector3(x, 4.5, -0.2))
		still.box(iron, Vector3(1.35, 0.3, 1.3), Vector3(x, 0.42, -0.2))
		still.box(_look.cream(), Vector3(1.4, 0.14, 1.36), Vector3(x, 4.72, -0.2))
		still.box(iron, Vector3(0.3, 3.9, 0.3), Vector3(x + side * 0.5, 2.1, -0.75))
		still.rivets(iron, Vector3(x - 0.6, 4.5, 0.45), Vector3(x + 0.6, 4.5, 0.45), 4, Vector3.BACK)
	still.mount(self, "Frame")
	var cloth := MeshInstance3D.new()
	cloth.name = "Canvas"
	cloth.mesh = ThrowLook.band(_look.canvas(), half - 0.62, BAND_R, 0.6, 3.66)
	cloth.position.z = BAND_Z
	part.add_child(cloth)
	for side: float in [-1.0, 1.0]:
		_spots.append(Vector3(side * (half - 0.62), 0.0, BAND_Z))
	var count := int((_size.x - 3.0) / ROLLER_GAP)
	for i in count:
		_spots.append(Vector3((i - (count - 1) * 0.5) * ROLLER_GAP, 0.0, BAND_Z + BAND_R - ROLLER_R - 0.02))
	var roller := ThrowLook.Weld.new()
	roller.rod(iron, Vector3(0.0, 0.42, 0.0), Vector3(0.0, 3.72, 0.0), ROLLER_R - 0.02, 12)
	roller.rod(iron, Vector3(0.0, 3.72, 0.0), Vector3(0.0, 4.35, 0.0), 0.4, 6)
	# One light bar across the head shows that it turns.
	roller.box(_look.cream(), Vector3(0.7, 0.1, 0.24), Vector3(0.0, 4.38, 0.0))
	_rollers = MultiMesh.new()
	_rollers.transform_format = MultiMesh.TRANSFORM_3D
	_rollers.mesh = roller.mesh()
	_rollers.instance_count = _spots.size()
	var places: Array[Transform3D] = []
	for spot in _spots:
		places.append(Transform3D(Basis.IDENTITY, spot))
	_rollers.custom_aabb = PartBox.round_all(_rollers.mesh, places)
	var view := MultiMeshInstance3D.new()
	view.name = "Rollers"
	view.multimesh = _rollers
	view.custom_aabb = AABB(Vector3(-half, 0.0, -1.0), Vector3(_size.x, 5.0, 2.0))
	add_child(view)
	# The wheel that drives it lies on the housing at the far end.
	_wheel = Node3D.new()
	_wheel.position = Vector3(-half + 0.9, 5.2, -0.3)
	add_child(_wheel)
	_spoked(Vector3.UP, 1.25, 0.34)
	_run_belt(0.0)


# A railway buffer: an iron plate, and the arches of three great springs over it.
func _buffer() -> void:
	var half := _size.x * 0.5
	var iron := _look.iron()
	var cream := _look.cream()
	var front := ThrowLook.Weld.new()
	front.box(iron, Vector3(_size.x, _size.y - 0.1, 0.3), Vector3(0.0, _size.y * 0.5, 0.75))
	for x: float in [-half + 0.25, -half * 0.5, half * 0.5, half - 0.25]:
		front.box(iron, Vector3(0.42, _size.y - 0.7, 0.14), Vector3(x, _size.y * 0.5, 0.93))
		front.rivets(iron, Vector3(x, 0.5, 1.0), Vector3(x, _size.y - 0.5, 1.0), 7, Vector3.BACK)
	for y: float in [0.2, _size.y - 0.22]:
		front.box(cream, Vector3(_size.x + 0.02, 0.44, 0.22), Vector3(0.0, y, 0.9))
		front.rivets(iron, Vector3(-half + 0.4, y, 1.01), Vector3(half - 0.4, y, 1.01), 26, Vector3.BACK)
	for k in 3:
		front.rod(iron, Vector3((k - 1) * _size.x * 0.33, 3.2, 0.62), Vector3((k - 1) * _size.x * 0.33, 3.2, 0.3), 0.8, 20)
	front.mount(part, "Front")
	_springs = Node3D.new()
	_springs.name = "Springs"
	_springs.position.z = SPRING_FOOT
	add_child(_springs)
	var coils := ThrowLook.Weld.new()
	for k in 3:
		coils.coil(iron, Vector3((k - 1) * _size.x * 0.33, 3.2, 0.05), SPRING_M - 0.2, 2.05, 0.24, 3.5, Color(1.0, 0.98, 0.94))
	coils.mount(_springs, "Coils")
	var still := ThrowLook.Weld.new()
	for row in 4:
		still.box(_look.beam(), Vector3(_size.x * 0.84, 0.86, 0.75), Vector3(0.0, 0.45 + row * 0.88, -1.8), Basis.IDENTITY, BEAM_TONE * (0.86 + 0.07 * (row % 3)))
	for k in 3:
		var x := (k - 1) * _size.x * 0.33
		still.rod(iron, Vector3(x, 3.2, -1.62), Vector3(x, 3.2, -1.34), 0.8, 20)
		still.rod(iron, Vector3(x, 3.2, -1.6), Vector3(x, 3.2, 0.3), 0.3, 12, DEEP)
		for side: float in [-1.0, 1.0]:
			still.box(_look.post(), Vector3(0.5, 4.2, 0.4), Vector3(x + side * 1.3, 2.1, -2.3), Basis.IDENTITY, BEAM_TONE)
	still.mount(self, "Bulkhead")


# A stamp mill: a tall timber tower, five iron stamps hanging in it over a mortar of cribbed logs.
func _stamp() -> void:
	var half := _size.x * 0.5
	var iron := _look.iron()
	var beam := _look.beam()
	var post := _look.post()
	var cream := _look.cream()
	var deep := _size.z * 0.5
	var still := ThrowLook.Weld.new()
	for side: float in [-1.0, 1.0]:
		for row in 6:
			var tone := BEAM_TONE * (0.84 + 0.08 * ((row * 2 + int(side)) % 3))
			still.box(beam, Vector3(2.0, 0.96, _size.z - (0.05 if row % 2 else 0.4)), Vector3(side * (half - 1.02), 0.49 + row * 0.99, 0.0), Basis.IDENTITY, tone)
		var x := side * (half - 0.65)
		still.box(post, Vector3(0.9, 13.0, 0.9), Vector3(x, 6.5, 0.0), Basis.IDENTITY, BEAM_TONE)
		still.bar(post, Vector3(x, 5.8, -deep + 0.3), Vector3(x, 12.4, -0.5), 0.55, 0.55, BEAM_TONE)
		still.bar(post, Vector3(x, 5.8, deep - 0.3), Vector3(x, 10.4, 0.5), 0.55, 0.55, BEAM_TONE)
		for y: float in [6.6, 9.4, 12.2]:
			still.box(iron, Vector3(1.04, 0.3, 1.04), Vector3(x, y, 0.0))
		still.bar(beam, Vector3(side * (half - 1.1), 10.6, 0.0), Vector3(side * 2.6, 12.7, 0.0), 0.4, 0.4, BEAM_TONE)
	for y: float in [12.95, 9.9]:
		still.box(beam, Vector3(_size.x + 0.8, 0.85 if y > 10.0 else 0.5, 1.3 if y > 10.0 else 0.4), Vector3(0.0, y, 0.0 if y > 10.0 else -0.75), Basis.IDENTITY, BEAM_TONE)
	for row in 6:
		still.box(beam, Vector3(_size.x - 3.9, 0.96, 0.5), Vector3(0.0, 0.49 + row * 0.99, -deep + 0.35), Basis.IDENTITY, BEAM_TONE * 0.8)
	# The lip of the mortar and the iron it is lined with.
	still.box(iron, Vector3(_size.x - 3.9, 2.5, 0.6), Vector3(0.0, 1.25, deep - 0.32))
	still.box(iron, Vector3(_size.x - 3.9, 0.9, _size.z - 1.2), Vector3(0.0, 0.45, 0.0), Basis.IDENTITY, DEEP)
	still.box(cream, Vector3(_size.x + 0.02, 0.36, 0.2), Vector3(0.0, 0.3, deep - 0.06))
	for side: float in [-1.0, 1.0]:
		still.box(cream, Vector3(0.4, 5.5, 0.16), Vector3(side * (half - 0.22), 3.2, deep - 0.05))
	still.mount(self, "Tower")
	var falls := ThrowLook.Weld.new()
	for k in 5:
		var x := (k - 2) * 1.5
		falls.rod(iron, Vector3(x, 8.6, 0.0), Vector3(x, 13.9, 0.0), 0.17, 8, Color(1.0, 1.0, 1.0))
		falls.rod(iron, Vector3(x, 7.5, 0.0), Vector3(x, 9.0, 0.0), 0.66, 14)
		falls.rod(iron, Vector3(x, 6.9, 0.0), Vector3(x, 7.5, 0.0), 0.74, 14)
		falls.rod(cream, Vector3(x, 9.0, 0.0), Vector3(x, 9.22, 0.0), 0.6, 14)
		falls.rod(iron, Vector3(x, 10.9, 0.0), Vector3(x, 11.3, 0.0), 0.36, 10)
	falls.mount(part, "Stamps")
	_wheel = Node3D.new()
	_wheel.position = Vector3(half + 0.75, 12.95, 0.0)
	add_child(_wheel)
	_spoked(Vector3.RIGHT, 1.9, 0.36)


# A tipple: a tray between two iron hoops it rolls over on, inside a round cage.
func _tipple() -> void:
	var half := _size.x * 0.5
	var iron := _look.iron()
	var beam := _look.beam()
	var cream := _look.cream()
	var tray := ThrowLook.Weld.new()
	for row in 4:
		tray.box(beam, Vector3(_size.x - 0.5, 0.92, 0.34), Vector3(0.0, 0.52 + row * 0.96, 0.7), Basis.IDENTITY, BEAM_TONE * (0.86 + 0.08 * (row % 2)))
	for x: float in [-half + 0.3, -half * 0.55, half * 0.55, half - 0.3]:
		tray.box(iron, Vector3(0.4, _size.y - 0.1, 0.16), Vector3(x, _size.y * 0.5, 0.92))
		tray.rivets(iron, Vector3(x, 0.4, 1.0), Vector3(x, _size.y - 0.4, 1.0), 6, Vector3.BACK)
	tray.box(cream, Vector3(_size.x, 0.4, 0.3), Vector3(0.0, _size.y - 0.18, 0.85))
	# The floor of the tray, and what it still holds.
	tray.box(iron, Vector3(_size.x - 0.8, 0.2, 4.4), Vector3(0.0, 0.9, -1.7))
	for i in 16:
		tray.lump(_look.ore(), Vector3(lerpf(-half + 1.2, half - 1.2, (i + 0.5) / 16.0), 1.7 + 0.5 * absf(sin(i * 2.7)), -1.6 + 1.2 * sin(i * 5.1)), 1.15, i, Color(1.0, 0.94, 0.86))
	for side: float in [-1.0, 1.0]:
		var x := side * (half - 0.05)
		tray.hoop(iron, Vector3(x, HOOP_AT.y, HOOP_AT.z), Vector3.RIGHT, Vector3.UP, HOOP_R - 0.42, HOOP_R, 0.5, 36)
		tray.bar(iron, Vector3(x, HOOP_AT.y - 2.9, HOOP_AT.z), Vector3(x, HOOP_AT.y + 2.9, HOOP_AT.z), 0.26, 0.26)
		tray.bar(iron, Vector3(x, HOOP_AT.y, HOOP_AT.z - 2.9), Vector3(x, HOOP_AT.y, HOOP_AT.z + 2.9), 0.26, 0.26)
	# The bars between the hoops make a cage of it.
	for deg: float in [-62.0, -8.0, 46.0, 100.0]:
		var out := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(deg)) * (HOOP_R - 0.22) + HOOP_AT
		tray.rod(iron, out - Vector3.RIGHT * half, out + Vector3.RIGHT * half, 0.2, 10)
	for x: float in [-half * 0.36, half * 0.36]:
		tray.hoop(iron, Vector3(x, HOOP_AT.y, HOOP_AT.z), Vector3.RIGHT, Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(-90.0)), HOOP_R - 0.36, HOOP_R - 0.08, 0.3, 24, PI)
	tray.mount(part, "Tray")
	var still := ThrowLook.Weld.new()
	still.box(beam, Vector3(_size.x + 1.2, 0.36, 0.5), Vector3(0.0, 0.18, 0.2), Basis.IDENTITY, BEAM_TONE)
	still.box(beam, Vector3(_size.x + 1.2, 0.36, 0.5), Vector3(0.0, 0.18, -4.0), Basis.IDENTITY, BEAM_TONE)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.6, -3.8]:
			still.rod(iron, Vector3(side * (half - 0.4), 0.42, z), Vector3(side * (half + 0.4), 0.42, z), 0.42, 14)
	still.mount(self, "Bed")


func _spoked(axis: Vector3, radius: float, wide: float) -> void:
	var weld := ThrowLook.Weld.new()
	var flat := Vector3.BACK
	var iron := _look.iron()
	weld.hoop(iron, Vector3.ZERO, axis, flat, radius - 0.24, radius, wide, 24)
	weld.rod(iron, axis * -wide, axis * wide, 0.26, 10)
	for k in 3:
		var out := flat.rotated(axis, PI * k / 3.0) * (radius - 0.1)
		weld.bar(_look.cream() if k == 0 else iron, -out, out, 0.17, 0.17)
	weld.mount(_wheel, "Wheel")
