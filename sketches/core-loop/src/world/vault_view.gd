extends Node3D

# What the strongroom looks like: a block of poured concrete left standing alone, a round steel door as tall as a house
# in it, its ring of brass bolts, and behind it an open room with bars of bullion along one wall. Built once.
# The door's key frames: a knocked bolt shoots out of its socket and falls; the door jolts in its frame at each knock;
# freed, it waits a blink, then swings in on its hinge, past the wall, and settles against it. A burst skips the wait.

const Craft := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Shower := preload("res://src/world/salvage_shower.gd")

const VIEW_END_M := 900.0
const SIDES := 40
# The bore's middle stands so high that the road runs through it flush, HALF_WAY_M wide to each side for a ball.
const BORE_R := 8.0
const BORE_Y := 6.6
const HALF_WAY_M := 5.6
const DOOR_R := 8.5
const DOOR_THICK := 1.3
# It hangs behind the wall and fills the bore, so it can swing in.
const DOOR_Z := 2.85
const WALL := Vector3(29.0, 21.0, 3.0)
# The strongroom behind the wall: how wide inside, how high its side walls stand, how long.
const ROOM := Vector3(22.0, 9.0, 18.0)
const SIDE_M := 1.4
# The lane guides before the door: a ball that comes in beside the bore is led into it at a flat angle, not stopped.
# Each ends in a round post.
const GUIDE := Vector3(0.9, 2.3, 19.0)
const GUIDE_OUT_M := 7.6
const GUIDE_IN_M := 4.0
const GUIDE_POST_R := 0.75
const WORN_M: Array[float] = [0.0, 0.9, 2.1, 3.6]
const OPEN_RAD := 1.62
const WAIT_S := 0.22
# The door as a heavy thing on a spring: how hard it is driven open, how soon it rests, how hard each way starts it.
const PULL := 26.0
const DAMP := 6.5
const BURST_KICK := 11.0
const JOLT_M := 0.28
const JOLT_S := 0.16
const BOLT_MPS := 15.0
const BOLT_G := 26.0
const BOLT_S := 1.1

var _hinge: Node3D
var _bolts: Array[MeshInstance3D] = []
var _flight: Array[float] = []
var _jolt := INF
var _wait := -1.0
var _swing := 0.0
var _turn := 0.0
var _moving := false


func build(count: int, dress: Callable) -> void:
	name = "VaultView"
	var stone: Material = dress.call("dam_concrete")
	var steel := Craft.weathered_material(Color("5f676b"), 0.45, 0.7, 0.0, "vault_steel")
	var dark := Craft.weathered_material(Palette.CHARCOAL, 0.7, 0.4)
	var brass := Craft.weathered_material(Palette.BRASS, 0.35, 0.75, 0.0, "vault_brass")
	var gold := Craft.weathered_material(Palette.CUT_GOLD, 0.3, 0.8, 0.35, "vault_gold", false)
	_part(self, _mesh("wall", _wall), stone)
	_part(self, _mesh("rim", func(st: SurfaceTool) -> void:
		Craft.bevel_ring(st, Vector3.ZERO, BORE_R - 0.1, BORE_R + 1.1, 0.7, SIDES, 0.08, 0.5, _faced(-WALL.z * 0.5 - 0.1))), dark)
	_part(self, _mesh("room", _room), stone)
	_part(self, _mesh("bullion", _bullion), gold)
	_part(self, _mesh("guides", _guides), steel)
	_part(self, _mesh("rails", _rails), brass)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = Vector3(-DOOR_R, BORE_Y, DOOR_Z)
	add_child(_hinge)
	_part(_hinge, _mesh("door", _door), steel)
	_part(_hinge, _mesh("wheel", _wheel), brass)
	for i in count:
		var bolt := _made(_hinge, _mesh("bolt", func(st: SurfaceTool) -> void:
			Craft.bevel_cyl(st, Vector3.ZERO, 0.8, 0.65, 3.0, 12, 0.08)), brass)
		bolt.transform = _bolt_home(i, count)
		_bolts.append(bolt)
		_flight.append(-1.0)


static func _mesh(key: String, draw: Callable) -> ArrayMesh:
	return Craft.cached_mesh("vault_" + key, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		draw.call(st)
		st.generate_tangents()
		return st.commit())


func _part(parent: Node3D, mesh: ArrayMesh, mat: Material) -> void:
	var _kept := _made(parent, mesh, mat)


func _made(parent: Node3D, mesh: ArrayMesh, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.visibility_range_end = VIEW_END_M
	parent.add_child(part)
	return part


# Things made round an upright axis, turned to face the road.
static func _faced(z: float, x := 0.0, y := BORE_Y) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, y, z))


# The middle line of a lane guide at the ground, from its foot at the door outward. Those inside lead a ball that comes
# back the other way. On the hinge's side the open door stands where that one is, so it is not drawn.
static func guide(side: float, inside := false) -> Transform3D:
	var way := 1.0 if inside else -1.0
	var from := Vector3(side * (HALF_WAY_M + GUIDE.x * 0.5), 0.0, way * WALL.z * 0.5)
	var to := from + Vector3(side * (GUIDE_IN_M if inside else GUIDE_OUT_M), 0.0, way * GUIDE.z)
	return Transform3D(Basis.looking_at(to - from), (from + to) * 0.5)


static func _guides(st: SurfaceTool) -> void:
	for side: float in [-1.0, 1.0]:
		Craft.bevel_box(st, Vector3(0.0, GUIDE.y * 0.5, 0.0), GUIDE, 0.1, 0.5, guide(side))
	Craft.bevel_box(st, Vector3(0.0, GUIDE.y * 0.5, 0.0), GUIDE, 0.1, 0.5, guide(1.0, true))


static func _rails(st: SurfaceTool) -> void:
	for side: float in [-1.0, 1.0]:
		Craft.bevel_box(st, Vector3(0.0, GUIDE.y + 0.15, 0.0), Vector3(GUIDE.x + 0.3, 0.4, GUIDE.z), 0.1, 0.5, guide(side))
		Craft.bevel_cyl(st, Vector3(0.0, GUIDE.y * 0.5 + 0.2, -GUIDE.z * 0.5), GUIDE_POST_R, GUIDE_POST_R, GUIDE.y + 0.4, 16, 0.1, 0.5, guide(side))


# The front wall with its round bore. Its upper corners are broken off, the way a wrecker left them.
static func _wall(st: SurfaceTool) -> void:
	var half := WALL.x * 0.5
	var z := WALL.z * 0.5
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var in_a := Vector2(cos(a), sin(a)) * BORE_R + Vector2(0.0, BORE_Y)
		var in_b := Vector2(cos(b), sin(b)) * BORE_R + Vector2(0.0, BORE_Y)
		var out_a := _edge(a, half)
		var out_b := _edge(b, half)
		for face: float in [-z, z]:
			Craft.quad(st, Vector3(in_a.x, in_a.y, face), Vector3(out_a.x, out_a.y, face), Vector3(out_b.x, out_b.y, face), Vector3(in_b.x, in_b.y, face), Vector3(0.0, 0.0, face))
		var mid := Vector2(cos((a + b) * 0.5), sin((a + b) * 0.5))
		Craft.quad(st, Vector3(in_a.x, in_a.y, -z), Vector3(in_b.x, in_b.y, -z), Vector3(in_b.x, in_b.y, z), Vector3(in_a.x, in_a.y, z), Vector3(-mid.x, -mid.y, 0.0))
		var along := out_b - out_a
		Craft.quad(st, Vector3(out_a.x, out_a.y, -z), Vector3(out_b.x, out_b.y, -z), Vector3(out_b.x, out_b.y, z), Vector3(out_a.x, out_a.y, z), Vector3(along.y, -along.x, 0.0))
	for side: float in [-1.0, 1.0]:
		Craft.bevel_box(st, Vector3(side * (half - 1.2), 7.0, -z - 0.5), Vector3(2.4, 14.0, 1.4), 0.18)
		Craft.bevel_box(st, Vector3(side * (half - 1.2), 0.5, -z - 1.2), Vector3(3.4, 1.4, 2.4), 0.2)


# Where a ray from the bore's middle leaves the wall.
static func _edge(turn: float, half: float) -> Vector2:
	var way := Vector2(cos(turn), sin(turn))
	var reach := INF
	if absf(way.x) > 0.001:
		reach = half / absf(way.x)
	if absf(way.y) > 0.001:
		reach = minf(reach, ((WALL.y - BORE_Y) if way.y > 0.0 else BORE_Y + 1.0) / absf(way.y))
	var out := way * reach + Vector2(0.0, BORE_Y)
	var worn := 1.9 * sin(turn * 7.0) * sin(turn * 3.0 + 1.0) if way.y > 0.35 else 0.0
	return out + way * minf(0.0, worn - (2.6 if absf(out.x) > half - 2.5 and way.y > 0.35 else 0.0))


static func _room(st: SurfaceTool) -> void:
	var z := (WALL.z + ROOM.z) * 0.5
	for side: float in [-1.0, 1.0]:
		for k in 4:
			var tall := ROOM.y - WORN_M[k] * (1.0 if side < 0.0 else 0.7)
			var long := ROOM.z / 4.0
			Craft.bevel_box(st, Vector3(side * (ROOM.x + SIDE_M) * 0.5, tall * 0.5, z - ROOM.z * 0.5 + long * (k + 0.5)), Vector3(SIDE_M, tall, long), 0.1)


static func _bullion(st: SurfaceTool) -> void:
	for k in 6:
		for row in 4 - absi(k - 2):
			var at := Vector3(ROOM.x * 0.5 - 0.9, 0.35 + row * 0.62, WALL.z * 0.5 + 1.9 + k * 2.3)
			Craft.bevel_box(st, at, Vector3(1.3 - row * 0.12, 0.56, 1.9 - row * 0.2), 0.09)


static func _door(st: SurfaceTool) -> void:
	Craft.bevel_cyl(st, Vector3.ZERO, DOOR_R, DOOR_R - 0.35, DOOR_THICK, SIDES, 0.12, 0.5, _faced(-DOOR_THICK * 0.5, DOOR_R, 0.0))
	Craft.bevel_ring(st, Vector3.ZERO, DOOR_R - 1.9, DOOR_R - 1.5, 0.5, SIDES, 0.06, 0.5, _faced(-DOOR_THICK - 0.1, DOOR_R, 0.0))
	Craft.bolt_ring(st, Vector3(0.0, -DOOR_THICK - 0.05, 0.0), DOOR_R - 0.7, 28, 0.2, 0.2, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(DOOR_R, 0.0, -DOOR_THICK * 2.0)))
	for y: float in [-3.2, 3.2]:
		Craft.bevel_box(st, Vector3(0.7, y, -DOOR_THICK * 0.6), Vector3(3.2, 1.3, 1.5), 0.12)


static func _wheel(st: SurfaceTool) -> void:
	Craft.bevel_ring(st, Vector3.ZERO, 2.3, 2.85, 0.45, 24, 0.06, 0.5, _faced(-DOOR_THICK - 0.75, DOOR_R, 0.0))
	Craft.bevel_cyl(st, Vector3.ZERO, 0.8, 0.6, 1.2, 14, 0.06, 0.5, _faced(-DOOR_THICK - 0.5, DOOR_R, 0.0))
	for k in 3:
		Craft.bevel_box(st, Vector3.ZERO, Vector3(5.0, 0.36, 0.36), 0.04, 0.5, Transform3D(Basis(Vector3.BACK, PI * k / 3.0), Vector3(DOOR_R, 0.0, -DOOR_THICK - 0.75)))


# Bolts stand round the door's upper half, where a player sees them over the ball.
static func _bolt_home(i: int, count: int) -> Transform3D:
	var turn := lerpf(PI * 1.02, -PI * 0.02, float(i) / maxi(1, count - 1))
	var out := Vector3(cos(turn), sin(turn), 0.0)
	return Transform3D(Basis(Vector3.BACK, turn - PI * 0.5), Vector3(DOOR_R, 0.0, -DOOR_THICK - 0.35) + out * (BORE_R - 1.5))


func knock(from: int, to: int) -> void:
	_jolt = 0.0
	_moving = true
	for i in range(to, from):
		_flight[i] = 0.0


func swing(burst: bool) -> void:
	_moving = true
	_wait = 0.0 if burst else WAIT_S
	if burst:
		_swing = BURST_KICK
		for i in _flight.size():
			if _flight[i] < 0.0:
				_flight[i] = 0.0


func spill(clean: bool) -> void:
	for side: float in ([-1.0, 1.0] if clean else [1.0]):
		Shower.spill(self, Vector3(side * 7.0, 2.5, 9.0))


func stand_open() -> void:
	_turn = OPEN_RAD
	_wait = -1.0
	_hinge.rotation.y = -_turn
	for bolt in _bolts:
		bolt.visible = false


func step(delta: float, _left: int) -> void:
	if not _moving:
		return
	_moving = false
	if _jolt < JOLT_S:
		_jolt += delta
		_moving = true
	var push := 0.0 if _jolt >= JOLT_S or MotionPrefs.reduced_motion else sin(PI * _jolt / JOLT_S) * JOLT_M
	_hinge.position.z = DOOR_Z + push
	for i in _bolts.size():
		if _flight[i] >= 0.0 and _flight[i] < BOLT_S:
			_moving = true
			_flight[i] += delta
			_fly(i)
	if _wait >= 0.0:
		_moving = true
		_wait -= delta
		if _wait < 0.0:
			_wait = -2.0
	if _wait == -2.0:
		_swing += ((OPEN_RAD - _turn) * PULL - _swing * DAMP) * delta
		_turn += _swing * delta
		_moving = true
		if absf(_swing) < 0.01 and absf(OPEN_RAD - _turn) < 0.005:
			_wait = -1.0
		_hinge.rotation.y = -_turn


# A bolt goes out the way it points and toward the player, turning over, and falls.
func _fly(i: int) -> void:
	var bolt := _bolts[i]
	var t := _flight[i]
	bolt.visible = t < BOLT_S
	var home := _bolt_home(i, _bolts.size())
	var out := home.basis.y * BOLT_MPS * 0.6 + Vector3(0.0, 0.0, -BOLT_MPS)
	bolt.transform = Transform3D(home.basis.rotated(Vector3.RIGHT, t * 9.0), home.origin + out * t + Vector3.DOWN * BOLT_G * 0.5 * t * t)
