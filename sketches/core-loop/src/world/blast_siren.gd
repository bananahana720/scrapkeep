extends Node3D
## The hand siren at a blast post. The ball rolls through four long arms at its own height and turns them like
## a turnstile. The shaft stands beside the ball's line and carries a slotted drum and a horn, which swings
## and shakes while it howls. A red flag and a powder box stand by it. Nothing here is solid, and every part
## thins out before the lens reaches it.

const Palette := preload("res://src/core/palette.gd")

## The shaft, seen from the middle of the ball's line: z points to the rock face.
const SHAFT := Vector3(0.0, 0.0, 2.7)
const ARMS := 4
const ARM_M := 3.0
const ARM_UP_M := 1.0
const HEAD_UP_M := 4.6
const DRUM_R := 0.85
const DRUM_M := 1.3
const SLOTS := 12
const MOUTH_R := 1.45
const HORN_M := 2.1
const PUSH_M := 4.0
## The arms run out like this once the ball is gone, and never slower than this while the siren howls.
const RUN_OUT := 0.35
const LEAST_RPS := 0.45
const HOOK_SPIN := 9.0
const SWING := 0.6
const GEAR := 2.5
const PAINT := Color(0.72, 0.56, 0.2)
const IRON := Color(0.2, 0.2, 0.22)
const WOOD := Color(0.42, 0.31, 0.21)
const BONE := Color(0.82, 0.78, 0.68)
const FLAG := Color(0.72, 0.1, 0.09)

var spin := 0.0
var turned := PI * 0.25
var _arms: Node3D
var _head: Node3D
var _drum: Node3D
var _horn: Node3D
var _howl_s := 0.0


func build() -> void:
	_arms = _node(self, SHAFT + Vector3.UP * ARM_UP_M)
	_head = _node(self, SHAFT + Vector3.UP * HEAD_UP_M)
	_drum = _node(_head, Vector3.ZERO)
	_horn = _node(_head, Vector3(0.0, 0.0, DRUM_M * 0.5))
	_pipe(self, IRON, 1.0, 1.25, 0.35, SHAFT + Vector3.UP * 0.17)
	_pipe(self, IRON, 0.2, 0.26, HEAD_UP_M - DRUM_R, SHAFT + Vector3.UP * (HEAD_UP_M - DRUM_R) * 0.5)
	_pipe(self, PAINT, 0.5, 0.62, 0.7, SHAFT + Vector3.UP * (HEAD_UP_M - DRUM_R - 0.35))
	_pipe(_arms, IRON, 0.5, 0.5, 0.5, Vector3.ZERO)
	for i in ARMS:
		var arm := _node(_arms, Vector3.ZERO)
		arm.rotation.y = TAU * i / ARMS
		var lying := Vector3(0.0, 0.0, PI * 0.5)
		_pipe(arm, WOOD, 0.1, 0.14, ARM_M - 0.7, Vector3((ARM_M - 0.7) * 0.5, 0.0, 0.0), -lying)
		_pipe(arm, BONE, 0.17, 0.17, 0.7, Vector3(ARM_M - 0.35, 0.0, 0.0), lying)
	var forward := Vector3(PI * 0.5, 0.0, 0.0)
	_pipe(_drum, IRON, DRUM_R * 0.86, DRUM_R * 0.86, DRUM_M, Vector3.ZERO, forward)
	for i in SLOTS:
		var fin := _node(_drum, Vector3.ZERO)
		fin.rotation.z = TAU * i / SLOTS
		_beam(fin, PAINT, Vector3(0.22, 0.16, DRUM_M * 0.86), Vector3(0.0, DRUM_R * 0.9, 0.0))
	for end: float in [-1.0, 1.0]:
		_pipe(_head, PAINT, DRUM_R * 1.08, DRUM_R * 1.08, 0.16, Vector3(0.0, 0.0, end * DRUM_M * 0.5), forward)
	_pipe(_horn, PAINT, 0.42, 0.42, 0.5, Vector3(0.0, 0.0, 0.25), forward)
	_bell()
	# Flag and box stand past the shaft, on the rock's side of the ball's line.
	_pipe(self, WOOD, 0.07, 0.11, 7.5, Vector3(-5.0, 3.75, 3.6))
	_cloth(Vector3(-5.0, 7.3, 3.6))
	_beam(self, WOOD, Vector3(1.7, 0.95, 1.1), Vector3(-3.0, 0.48, 3.9))
	_beam(self, IRON, Vector3(1.78, 0.12, 1.18), Vector3(-3.0, 0.72, 3.9))
	_beam(self, WOOD, Vector3(1.8, 0.14, 1.2), Vector3(-3.0, 1.0, 3.9))
	_pose()


## `ball` and `speed` are the ball's middle and velocity seen from this post.
func step(delta: float, ball: Vector3, speed: Vector3, howls: bool) -> void:
	var way := Vector2(ball.x - SHAFT.x, ball.z - SHAFT.z)
	if way.length() < PUSH_M and absf(ball.y - ARM_UP_M) < 2.0 and Vector2(speed.x, speed.z).length() > 1.0:
		# The arms go exactly as fast as the ball goes round the shaft.
		spin = (way.y * speed.x - way.x * speed.z) / maxf(1.0, way.length_squared())
	else:
		spin *= exp(-RUN_OUT * delta)
		if howls and absf(spin) < TAU * LEAST_RPS:
			spin = TAU * LEAST_RPS * (signf(spin) if spin != 0.0 else 1.0)
		elif not howls and absf(spin) < 0.4:
			spin = move_toward(spin, 0.0, delta)
	turned = fposmod(turned + spin * delta, TAU)
	_howl_s = _howl_s + delta if howls else 0.0
	_pose()


## The hook has hauled on the arms.
func haul() -> void:
	spin = HOOK_SPIN


## Which way the horn points, off the rock face, in radians.
func horn_swing() -> float:
	return _head.rotation.y if _head != null else 0.0


func _pose() -> void:
	_arms.rotation.y = turned
	_drum.rotation.z = turned * GEAR
	_head.rotation = Vector3(0.0, SWING * sin(_howl_s * 1.3), 0.0)
	var shake := 0.05 * sin(_howl_s * 47.0) if _howl_s > 0.0 else 0.0
	_horn.scale = Vector3(1.0 + shake, 1.0 + shake, 1.0 - shake)
	_head.position = SHAFT + Vector3.UP * (HEAD_UP_M + shake * 0.4)


static func _node(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node


static func _show(parent: Node3D, mesh: Mesh, colour: Color, at: Vector3, turn: Vector3, open := false) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var paint := Palette.solid(colour)
	Palette.fade_scenery(paint)
	if open:
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = paint
	parent.add_child(node)
	node.position = at
	node.rotation = turn


static func _pipe(parent: Node3D, colour: Color, top: float, bottom: float, long: float, at: Vector3, turn := Vector3.ZERO) -> void:
	var pipe := CylinderMesh.new()
	pipe.top_radius = top
	pipe.bottom_radius = bottom
	pipe.height = long
	pipe.radial_segments = 16
	pipe.rings = 0
	_show(parent, pipe, colour, at, turn)


static func _beam(parent: Node3D, colour: Color, size: Vector3, at: Vector3) -> void:
	var beam := BoxMesh.new()
	beam.size = size
	_show(parent, beam, colour, at, Vector3.ZERO)


# The horn flares like a trumpet: narrow for most of its length, then wide at once.
func _bell() -> void:
	const RINGS := 7
	const SIDES := 20
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in RINGS + 1:
		var u := float(j) / RINGS
		for i in SIDES + 1:
			var a := TAU * i / SIDES
			st.add_vertex(Vector3(cos(a), sin(a), 0.0) * lerpf(0.36, MOUTH_R, pow(u, 2.4)) + Vector3.BACK * (0.4 + HORN_M * u))
	for j in RINGS:
		for i in SIDES:
			var k := j * (SIDES + 1) + i
			for corner: int in [k, k + SIDES + 1, k + 1, k + 1, k + SIDES + 1, k + SIDES + 2]:
				st.add_index(corner)
	st.generate_normals()
	_show(_horn, st.commit(), PAINT, Vector3.ZERO, Vector3.ZERO, true)
	var lip := TorusMesh.new()
	lip.inner_radius = MOUTH_R - 0.08
	lip.outer_radius = MOUTH_R + 0.08
	lip.rings = 24
	lip.ring_segments = 8
	_show(_horn, lip, BONE, Vector3(0.0, 0.0, 0.4 + HORN_M), Vector3(PI * 0.5, 0.0, 0.0))


func _cloth(at: Vector3) -> void:
	const FOLDS := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in FOLDS + 1:
		var u := float(i) / FOLDS
		var drift := Vector3(-2.3 * u, -0.35 * u * u, 0.22 * sin(u * 7.0))
		st.add_vertex(drift)
		st.add_vertex(drift + Vector3.DOWN * lerpf(1.5, 0.9, u))
	for i in FOLDS:
		for corner: int in [0, 2, 1, 1, 2, 3]:
			st.add_index(i * 2 + corner)
	st.generate_normals()
	_show(self, st.commit(), FLAG, at, Vector3.ZERO, true)
