extends Node3D
## A rock face the player blasts: a crank, a siren, rows of shots, and the block comes down as a slope.
##
## The slope is part of the baked ground from the start (the park rows `blast_fill` and `blast_slope`),
## hidden inside the block, so no solid ever rises. The block's top is one plate hinged at its back
## edge: it tilts down and away from a ball riding on it until it has sunk through the slope, which then
## carries the ball. Nothing here writes the ball's velocity. Every pose is a function of the time since
## the crank was turned, so a blast is the same at any physics rate.

const HazardHits := preload("res://src/world/events/hazard_hits.gd")

const BALL_R := 1.0
const PLATE_M := 2.0
const WALL_M := 3.0
const SHOTS := 6
const SHOT_GAP_S := 0.25
## The rock starts to move while the last rows are still going.
const SLIDE_AT_S := 1.0
const SLIDE_S := 2.0
## The plate ends this far under the foot of the slope, so the ground takes over everywhere.
const SINK_M := 3.0
## Loose rock runs on over the bench in front: how far, how long, and how hard it shoves.
const RUN_M := 24.0
const RUN_S := 1.9
const RUN_WAVE_M := 5.0
const RUN_HARM := 12.0
const RUN_PUSH := 55.0
const CRUSH_HARM := 240.0
const CRANK_SIZE := Vector3(1.4, 1.8, 1.4)
const STONES := 260
const HOLE_GAP_M := 5.0

enum Phase { WHOLE, SIREN, FIRING, SLIDING, DOWN }

## What the sound and picture hang on: "crank", "siren", "shot" (once per row), "slide", "rest".
signal moment(blast_id: String, what: String, at: Vector3)


class Face extends RefCounted:
	var id := ""
	var origin := Vector3.ZERO
	var basis := Basis.IDENTITY
	var size := Vector3.ZERO
	var siren_s := 9.0
	var phase := Phase.WHOLE
	var t := 0.0
	var shots := 0
	var crank_id := ""
	var post := Vector3.ZERO
	var plate: AnimatableBody3D
	var walls: Array[StaticBody3D] = []
	var skins: Array[Node3D] = []
	var holes: Array[MultiMeshInstance3D] = []
	var stones: MultiMeshInstance3D
	var stone_from := PackedVector3Array()
	var stone_to := PackedVector3Array()
	var stone_turn := PackedVector3Array()
	var stone_size := PackedFloat32Array()
	var struck := {}
	var ball_struck := false

	func world(local: Vector3) -> Vector3:
		return origin + basis * local

	func local(point: Vector3) -> Vector3:
		return basis.inverse() * (point - origin)

	func fired_s() -> float:
		return t - siren_s

	func end_angle() -> float:
		return atan2(size.y + SINK_M, size.x)

	func angle() -> float:
		var u := clampf((fired_s() - SLIDE_AT_S) / SLIDE_S, 0.0, 1.0)
		return end_angle() * u * u


var _ctx := {}
var _faces: Array[Face] = []
var _done := {}


## ctx: height, lid, player, pieces and, when present, combat harm, sfx, seed and draw.
## `done` keeps the ids of the faces already down in this stage and is written to.
func build(rows: Array, ctx: Dictionary, done: Dictionary) -> void:
	teardown()
	_ctx = ctx
	_done = done
	for row: Dictionary in rows:
		var f := _make(row)
		_faces.append(f)
		if _done.has(f.id):
			_finish(f)


func teardown() -> void:
	for f in _faces:
		_lid(f, false)
	_faces.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


func step(delta: float) -> void:
	for f in _faces:
		if f.phase == Phase.WHOLE or f.phase == Phase.DOWN:
			continue
		f.t += delta
		_advance(f, delta)


## Turns the crank. False when this face is already going or gone.
func crank(id: String) -> bool:
	var f := _face(id)
	if f == null or f.phase != Phase.WHOLE:
		return false
	f.phase = Phase.SIREN
	f.t = 0.0
	moment.emit(id, "crank", f.post)
	moment.emit(id, "siren", f.post)
	return true


func phase_of(id: String) -> int:
	var f := _face(id)
	return f.phase if f != null else -1


## Seconds until the first shot, below zero once it has gone. INF while nobody has turned the crank.
func fuse_left(id: String) -> float:
	var f := _face(id)
	return f.siren_s - f.t if f != null and f.phase != Phase.WHOLE else INF


## True once the loose rock has caught the ball.
func caught_ball(id: String) -> bool:
	var f := _face(id)
	return f != null and f.ball_struck


## Where `point` is on the block: x across, y above its top, z forward from the back edge.
func local_of(id: String, point: Vector3) -> Vector3:
	return _face(id).local(point)


func world_of(id: String, local: Vector3) -> Vector3:
	return _face(id).world(local)


func _face(id: String) -> Face:
	for f in _faces:
		if f.id == id:
			return f
	return null


# --- the whole block ---

func _make(row: Dictionary) -> Face:
	var f := Face.new()
	f.id = String(row.id)
	f.size = Vector3(row.size[0], row.size[1], row.size[2])
	f.siren_s = float(row.siren_s)
	f.basis = Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg)))
	var back := Vector3(row.at[0], 0.0, row.at[1])
	f.origin = back + Vector3.UP * _height(back - f.basis.z * 3.0)
	f.plate = AnimatableBody3D.new()
	f.plate.name = "Blast_%s_top" % f.id
	f.plate.sync_to_physics = false
	f.plate.collision_mask = 0
	f.plate.add_child(_shape(Vector3(f.size.z, PLATE_M, f.size.x), Vector3(0.0, -PLATE_M * 0.5, f.size.x * 0.5)))
	add_child(f.plate)
	f.plate.transform = Transform3D(f.basis, f.origin)
	_wall(f, Vector3(0.0, -f.size.y * 0.5, f.size.x - WALL_M * 0.5), Vector3(f.size.z, f.size.y, WALL_M))
	for side in [-1.0, 1.0]:
		_wall(f, Vector3(side * (f.size.z - WALL_M) * 0.5, -f.size.y * 0.5, f.size.x * 0.5), Vector3(WALL_M, f.size.y, f.size.x))
	_lid(f, true)
	var post := Vector3(row.post[0], 0.0, row.post[1])
	f.post = post + Vector3.UP * _height(post)
	f.crank_id = "blast_%s_crank" % f.id
	if bool(_ctx.get("draw", true)):
		_draw_block(f)
		_draw_post(f)
	if not _done.has(f.id):
		_ctx.pieces.add_piece({"id": f.crank_id, "tier": 1, "at": f.post + Vector3.UP * CRANK_SIZE.y * 0.5,
			"size": CRANK_SIZE, "yaw_deg": float(row.yaw_deg), "hp": 1.0, "scrap_reward": 0, "family": "timber",
			"on_break": func(_piece: String, _at: Vector3) -> void: crank(f.id)})
	return f


func _wall(f: Face, centre: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Blast_%s_wall%d" % [f.id, f.walls.size()]
	body.collision_mask = 0
	body.add_child(_shape(size, Vector3.ZERO))
	add_child(body)
	body.transform = Transform3D(f.basis, f.world(centre))
	f.walls.append(body)


static func _shape(size: Vector3, at: Vector3) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var holder := CollisionShape3D.new()
	holder.shape = box
	holder.position = at
	return holder


# --- going ---

func _advance(f: Face, delta: float) -> void:
	if f.phase == Phase.SIREN and f.t >= f.siren_s:
		f.phase = Phase.FIRING
	while f.shots < SHOTS and f.fired_s() >= f.shots * SHOT_GAP_S:
		if f.shots < f.holes.size():
			f.holes[f.shots].visible = false
		moment.emit(f.id, "shot", f.world(Vector3(0.0, -f.size.y * (1.0 - (f.shots + 0.5) / SHOTS), f.size.x)))
		f.shots += 1
	if f.phase == Phase.FIRING and f.fired_s() >= SLIDE_AT_S:
		f.phase = Phase.SLIDING
		_lid(f, false)
		for wall in f.walls:
			wall.collision_layer = 0
		if f.stones != null:
			f.stones.visible = true
		moment.emit(f.id, "slide", f.world(Vector3(0.0, 0.0, f.size.x)))
	if f.phase != Phase.SLIDING:
		return
	_pose_plate(f)
	_run_out(f, delta)
	_pose_stones(f)
	if f.fired_s() >= SLIDE_AT_S + maxf(SLIDE_S, RUN_S):
		_finish(f)
		moment.emit(f.id, "rest", f.world(Vector3(0.0, -f.size.y, f.size.x)))


func _pose_plate(f: Face) -> void:
	var a := f.angle()
	f.plate.transform = Transform3D(f.basis * Basis(Vector3.RIGHT, a), f.origin)
	# Only a ball on top is carried. One under the plate is left alone: the slope is already its floor.
	var p := f.local(_ball())
	var under := p.z > 0.0 and p.y < -p.z * tan(a) - PLATE_M * 0.5
	f.plate.collision_layer = 0 if under or a >= f.end_angle() else 1
	for k in f.skins.size():
		var skin := f.skins[k]
		skin.position = f.world(Vector3(skin.get_meta("x"), -tan(a) * float(skin.get_meta("z")), skin.get_meta("z")))


# The front of loose rock runs out over the bench. Whoever it catches is hurt once and pushed along with it.
func _run_out(f: Face, delta: float) -> void:
	var front := _run_front(f)
	if front < 0.0:
		return
	var lead := f.size.x + front
	var in_wave := func(point: Vector3) -> bool:
		var p := f.local(point)
		return absf(p.x) < f.size.z * 0.5 and p.z > lead - RUN_WAVE_M and p.z < lead + BALL_R \
				and p.y < -f.size.y + 3.0 and p.y > -f.size.y - 3.0
	if _run_speed(f) > 2.0 and in_wave.call(_ball() - Vector3.UP * BALL_R):
		_ctx.player.add_external_accel(f.basis.z * RUN_PUSH)
		if not f.ball_struck:
			f.ball_struck = true
			var hurt: Callable = _ctx.get("hurt", Callable())
			if hurt.is_valid():
				hurt.call(RUN_HARM, "blast")
	if is_inside_tree() and delta > 0.0:
		HazardHits.strike(get_tree(), in_wave, "blast", CRUSH_HARM, 14.0, f.struck,
			func(_feet: Vector3) -> Vector3: return f.basis.z + Vector3.UP * 0.4)


static func _run_front(f: Face) -> float:
	var u := clampf((f.fired_s() - SLIDE_AT_S) / RUN_S, 0.0, 1.0)
	return RUN_M * u * (2.0 - u)


static func _run_speed(f: Face) -> float:
	return 2.0 * RUN_M / RUN_S * (1.0 - clampf((f.fired_s() - SLIDE_AT_S) / RUN_S, 0.0, 1.0))


# The end state, with no harm and no moment. A retry comes straight here.
func _finish(f: Face) -> void:
	f.phase = Phase.DOWN
	_done[f.id] = true
	f.t = f.siren_s + SLIDE_AT_S + maxf(SLIDE_S, RUN_S)
	_lid(f, false)
	f.plate.collision_layer = 0
	f.plate.visible = false
	for wall in f.walls:
		wall.collision_layer = 0
	for skin in f.skins:
		skin.visible = false
	for row in f.holes:
		row.visible = false
	if f.stones != null:
		f.stones.visible = true
		_pose_stones(f)


# --- helpers ---

func _height(at: Vector3) -> float:
	return float(_ctx.height.call(at.x, at.z))


func _ball() -> Vector3:
	return _ctx.player.shown_position()


# While the block stands its top is the ground for everything that asks the terrain.
func _lid(f: Face, on: bool) -> void:
	var lid: Callable = _ctx.get("lid", Callable())
	if lid.is_valid():
		var a := f.world(Vector3(-f.size.z * 0.5, 0.0, 0.0))
		var b := f.world(Vector3(f.size.z * 0.5, 0.0, f.size.x))
		lid.call("blast_" + f.id, Rect2(a.x, a.z, 0.0, 0.0).expand(Vector2(b.x, b.z)), f.origin.y if on else -INF)


# --- grey picture ---

static func _paint(colour: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.roughness = 0.95
	return paint


func _box(size: Vector3, colour: Color, parent: Node3D, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = _paint(colour)
	parent.add_child(node)
	node.position = at
	return node


func _draw_block(f: Face) -> void:
	var rock := Color(0.52, 0.42, 0.36)
	_box(Vector3(f.size.z, PLATE_M, f.size.x), rock.lightened(0.08), f.plate, Vector3(0.0, -PLATE_M * 0.5 + 0.03, f.size.x * 0.5))
	# The sides sink with the plate in slices, so no gap opens above the slope.
	var slices := 10
	var deep := f.size.x / slices
	for k in slices:
		var z := (k + 0.5) * deep
		for side in [-1.0, 1.0]:
			_skin(f, Vector3(WALL_M, f.size.y, deep), side * (f.size.z - WALL_M) * 0.5, z, rock)
	_skin(f, Vector3(f.size.z, f.size.y, WALL_M), 0.0, f.size.x - WALL_M * 0.5, rock.darkened(0.1))
	for shot in SHOTS:
		var y := -f.size.y * (1.0 - (shot + 0.5) / SHOTS)
		var many := int(f.size.z / HOLE_GAP_M) - 1
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		var hole := BoxMesh.new()
		hole.size = Vector3(0.55, 0.55, 0.3)
		multi.mesh = hole
		multi.instance_count = many
		for i in many:
			var x := (i - (many - 1) * 0.5) * HOLE_GAP_M
			multi.set_instance_transform(i, Transform3D(f.basis, f.world(Vector3(x, y, f.size.x))))
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = _paint(Color(0.08, 0.07, 0.07))
		add_child(node)
		f.holes.append(node)
	_plan_stones(f)


func _skin(f: Face, size: Vector3, x: float, z: float, colour: Color) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.transform = Transform3D(f.basis, f.world(Vector3(x, 0.0, z)))
	holder.set_meta("x", x)
	holder.set_meta("z", z)
	_box(size, colour, holder, Vector3(0.0, -size.y * 0.5, 0.0))
	f.skins.append(holder)


func _draw_post(f: Face) -> void:
	var post := Node3D.new()
	add_child(post)
	post.transform = Transform3D(f.basis, f.post)
	_box(Vector3(0.25, 7.0, 0.25), Color(0.35, 0.27, 0.2), post, Vector3(1.6, 3.5, 0.0))
	_box(Vector3(1.8, 1.1, 0.06), Color(0.75, 0.12, 0.1), post, Vector3(2.5, 6.3, 0.0))
	_box(Vector3(1.2, 0.8, 0.8), Color(0.45, 0.34, 0.24), post, Vector3(3.2, 0.4, 0.0))


# Where each stone leaves the face and where it ends, from the run's seed: same seed, same fall.
func _plan_stones(f: Face) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(_ctx.get("seed", 0)), f.id])
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	var stone := BoxMesh.new()
	multi.mesh = stone
	multi.instance_count = STONES
	for i in STONES:
		var x := (rng.randf() - 0.5) * (f.size.z - 4.0)
		var up := rng.randf()
		f.stone_from.append(Vector3(x, -f.size.y * up, f.size.x - rng.randf() * 4.0))
		var to := f.world(Vector3(x * 1.05, 0.0, f.size.x * 0.35 + (1.0 - up * 0.7) * rng.randf() * (f.size.x * 0.65 + RUN_M)))
		to.y = _open_height(f, to) + 0.15
		f.stone_to.append(to)
		f.stone_turn.append(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		f.stone_size.append(lerpf(0.4, 1.5, rng.randf() * rng.randf()))
	f.stones = MultiMeshInstance3D.new()
	f.stones.multimesh = multi
	f.stones.material_override = _paint(Color(0.5, 0.4, 0.35))
	f.stones.visible = false
	add_child(f.stones)
	_pose_stones(f)


# The ground without the block's lid on it.
func _open_height(f: Face, at: Vector3) -> float:
	_lid(f, false)
	var y := _height(at)
	_lid(f, true)
	return y


func _pose_stones(f: Face) -> void:
	if f.stones == null:
		return
	var t := f.fired_s() - SLIDE_AT_S
	for i in STONES:
		var u := clampf(t / (RUN_S * (0.7 + 0.3 * f.stone_size[i])), 0.0, 1.0)
		var way := u * (2.0 - u)
		var from := f.world(f.stone_from[i])
		var to := f.stone_to[i]
		var at := from.lerp(to, way)
		at.y = maxf(lerpf(from.y, to.y, u * u), to.y)
		var turn := f.stone_turn[i] * (1.0 + way)
		f.stones.multimesh.set_instance_transform(i,
			Transform3D(Basis.from_euler(turn).scaled(Vector3.ONE * f.stone_size[i]), at))
