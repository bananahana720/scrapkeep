extends Node3D

# The end of a run on the ball itself: the shell bursts into curved plates, away from the blow, and the
# pilot drops out of it onto the ground. It plays on while the world stands still behind the picture.

const BallDents := preload("res://src/presentation/ball_dents.gd")
const Handmade := preload("res://src/core/handmade.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const RollingShell := preload("res://src/movement/rolling_shell.gd")
const ShellBurst := preload("res://src/presentation/shell_burst.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Long enough to come down from a high flight.
const LIFE_S := 4.0
const ENAMEL := "res://assets/textures/pbr/nb3_workshop_enamel_painted"
const GRAVITY := 26.0
const THICK := 0.09
const SMOOTH := 2
const OUT := 5.2
const UP := 4.6
const PUSH := 4.0
const BOUNCE := 0.32
const GRIP := 0.55
const REST := 0.12
# How far the seat hangs under the middle of the ball.
const SEAT := 0.62
const STEP := 1.0 / 60.0
const CREAM := Color("e9dcbd")
const INSIDE := Color("2a2f33")
const BARE := Color("a8a196")
# A plate with dents on it has more corners, so that they keep their shape.
const SMOOTH_DENTED := 3
# The ends of a run. Any other state has a whole ball again.
const BROKEN_IN := ["dead", "summary"]

var _ctx
var _plates: Array[MeshInstance3D] = []
var _speed: Array[Vector3] = []
var _spin: Array[Vector3] = []
var _burst: ShellBurst
var _paint: StandardMaterial3D
var _shell: Node3D
var _pod: Node3D
var _pod_was := Transform3D.IDENTITY
var _pod_fall := 0.0
var _floor := 0.0
var _t := LIFE_S
var _owed := 0.0


func setup(ctx_ref) -> void:
	_ctx = ctx_ref
	name = "BallBreak"
	process_mode = Node.PROCESS_MODE_ALWAYS
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_paint = _enamel()
	LoosePaint.own(_paint, 0.0, true)
	set_process(false)
	_ctx.events.player_died.connect(func(): burst(_blow_from()))
	_ctx.events.flow_changed.connect(func(state: String):
		if state not in BROKEN_IN:
			mend())


# A plate in the paint of a breaking ball, for the warm-up: no other thing in the game wears it.
static func warm_views() -> Array[Node3D]:
	var plate := MeshInstance3D.new()
	plate.mesh = _plate_mesh(_cut_shell()[0], CREAM)
	plate.material_override = _enamel()
	LoosePaint.own(plate.material_override, 0.0)
	var spray := ShellBurst.new()
	spray.show()
	return [plate, spray]


func broken() -> bool:
	return _shell != null


func plates() -> Array[MeshInstance3D]:
	return _plates


# `from` is where the blow came from, or INF when nobody knows.
func burst(from: Vector3) -> void:
	if broken():
		return
	var player = _ctx.player
	var at: Vector3 = player.shown_position()
	global_transform = Transform3D(Basis.IDENTITY, at)
	_floor = _ground_at(at)
	_shell = player.roll_node().get_parent()
	_pod = player.pod_mount()
	_pod_was = _pod.transform
	_pod_fall = 0.0
	_shell.visible = false
	var away := at - from if from.is_finite() else Vector3.ZERO
	away = Vector3(away.x, 0.0, away.z).normalized()
	_make_plates(player.class_color())
	for i in _plates.size():
		var out: Vector3 = _plates[i].position.normalized()
		_speed[i] = out * OUT + away * PUSH + Vector3.UP * (UP * (0.55 + 0.45 * fposmod(i * 0.618, 1.0)))
		_spin[i] = out.cross(Vector3.UP + away * 0.4).normalized() * (5.0 + 6.0 * fposmod(i * 0.381, 1.0))
	_t = 0.0
	_owed = 0.0
	if _still():
		while _t < LIFE_S:
			_step(STEP)
		return
	if _burst == null:
		_burst = ShellBurst.new()
		_burst.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_burst)
	_burst.fire(at, 1.3, false)
	set_process(true)


func mend() -> void:
	if not broken():
		return
	if is_instance_valid(_shell):
		_shell.visible = true
	if is_instance_valid(_pod):
		_pod.transform = _pod_was
	_shell = null
	_pod = null
	for plate in _plates:
		plate.queue_free()
	_plates.clear()
	_speed.clear()
	_spin.clear()
	set_process(false)


func _blow_from() -> Vector3:
	var last = _ctx.spawner.get("last_player_hit") if _ctx.spawner != null else null
	var blow: Dictionary = last if last is Dictionary else {}
	return blow["from"] if blow.get("from") is Vector3 else Vector3.INF


func _ground_at(point: Vector3) -> float:
	var ground: float = _ctx.terrain.ground_below(point) if _ctx.terrain != null else NAN
	return ground if is_finite(ground) else global_position.y - Tuning.RADIUS


func _still() -> bool:
	return _ctx.camera != null and _ctx.camera.reduced_motion


func _process(delta: float) -> void:
	_owed += delta / maxf(Engine.time_scale, 0.01)
	while _owed >= STEP and _t < LIFE_S:
		_owed -= STEP
		_step(STEP)
	if _t >= LIFE_S:
		set_process(false)


func _step(delta: float) -> void:
	_t += delta
	var flying := false
	for i in _plates.size():
		var plate := _plates[i]
		var v := _speed[i]
		if v == Vector3.ZERO:
			continue
		v.y -= GRAVITY * delta
		flying = true
		plate.position += v * delta
		var turn := _spin[i].length()
		if turn > 0.01:
			plate.basis = Basis(_spin[i] / turn, turn * delta) * plate.basis
		var ground := _ground_at(plate.global_position) - global_position.y
		if plate.position.y < ground + REST:
			plate.position.y = ground + REST
			v = Vector3(v.x * GRIP, -v.y * BOUNCE, v.z * GRIP)
			_spin[i] *= GRIP
			if v.length() < 0.9:
				v = Vector3.ZERO
		_speed[i] = v
	if is_instance_valid(_pod):
		_pod_fall += GRAVITY * delta
		var seat := _floor + SEAT
		flying = flying or _pod.global_position.y > seat
		_pod.global_position.y = maxf(seat, _pod.global_position.y - _pod_fall * delta)
	if not flying:
		_t = LIFE_S


func _make_plates(paint: Color) -> void:
	var cuts := _cut_shell()
	var dents := _dents_now()
	for i in cuts.size():
		var plate := MeshInstance3D.new()
		plate.mesh = _plate_mesh(cuts[i], paint if i % 3 != 1 else CREAM, dents)
		plate.material_override = _paint
		plate.position = _middle(cuts[i])
		_plates.append(plate)
		_speed.append(Vector3.ZERO)
		_spin.append(Vector3.ZERO)
		add_child(plate)


# The dents of the run, turned the way the shell lay when it burst.
func _dents_now() -> Array:
	var shell := HeroAssets.rolling_shell(_ctx.player)
	if shell == null or not Handmade.dents:
		return []
	var turn := shell.global_basis.orthonormalized()
	var out := BallDents.kept(_ctx.run.extra.get(BallDents.KEY))
	for row in out:
		var at := turn * Vector3(row[0], row[1], row[2])
		row[0] = at.x
		row[1] = at.y
		row[2] = at.z
	return out


# The scanned enamel of the workshop, tinted by the colours of each plate.
static func _enamel() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.normal_enabled = true
	paint.normal_texture = load(ENAMEL + "_normal.png")
	paint.roughness_texture = load(ENAMEL + "_roughness.png")
	paint.uv1_triplanar = true
	paint.uv1_scale = Vector3.ONE * 0.8
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint


# Eight eighths of a ball, each cut once from a corner to the far side, at a different place each time.
static func _cut_shell() -> Array[Array]:
	var out: Array[Array] = []
	var eighths := RollingShell.triangles(1.0, 0)
	for i in range(0, eighths.size(), 3):
		var turn := i / 3
		var a := eighths[i + turn % 3]
		var b := eighths[i + (turn + 1) % 3]
		var c := eighths[i + (turn + 2) % 3]
		var cut := b.slerp(c, 0.36 + 0.28 * fposmod(turn * 0.618, 1.0))
		out.append([a, b, cut])
		out.append([a, cut, c])
	return out


static func _middle(corners: Array) -> Vector3:
	return (corners[0] + corners[1] + corners[2]).normalized() * Tuning.RADIUS * 0.9


static func _plate_mesh(corners: Array, paint: Color, dents := []) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var middle := _middle(corners)
	var rows := 1 << (SMOOTH if dents.is_empty() else SMOOTH_DENTED)
	var inner := Tuning.RADIUS - THICK
	var worn := {}
	var coat := func(n: Vector3) -> Color:
		if not worn.has(n):
			worn[n] = paint.lerp(BARE, BallDents.worn_at(dents, n))
		return worn[n]
	var spot := func(row: int, col: int) -> Vector3:
		return (corners[0] * float(rows - row) + corners[1] * float(row - col) + corners[2] * float(col)).normalized()
	var add := func(p: Vector3, n: Vector3, c: Color) -> void:
		points.append(p - middle)
		normals.append(n)
		colors.append(c)
	var rim: Array[Vector3] = []
	for row in rows:
		for col in row + 1:
			var tris := [[spot.call(row, col), spot.call(row + 1, col), spot.call(row + 1, col + 1)]]
			if col < row:
				tris.append([spot.call(row, col), spot.call(row + 1, col + 1), spot.call(row, col + 1)])
			for tri in tris:
				for n in tri:
					add.call(n * Tuning.RADIUS, n, coat.call(n))
				for k in [2, 1, 0]:
					add.call(tri[k] * inner, -tri[k], INSIDE)
	for row in rows:
		rim.append(spot.call(row, 0))
	for col in rows:
		rim.append(spot.call(rows, col))
	for row in rows:
		rim.append(spot.call(rows - row, rows - row))
	for i in rim.size():
		var p := rim[i]
		var q := rim[(i + 1) % rim.size()]
		var side := q.cross(p).normalized()
		for corner in [p * inner, q * inner, q * Tuning.RADIUS, p * inner, q * Tuning.RADIUS, p * Tuning.RADIUS]:
			add.call(corner, side, Palette.SAND)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
