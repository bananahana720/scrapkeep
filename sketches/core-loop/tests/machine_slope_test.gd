extends SceneTree
# smoke: fixed-fps=60 timeout=240s
# On slopes of 10, 20 and 30 degrees, facing up the slope and across it, every crew machine lies along the ground with all
# four sides as near to it as on the level, and a rolling ball meets its hull about where it is drawn. A kind that stops
# tilting earlier (MachineBody.TILT_STOP) stands off a steeper slope by the rest. None is drawn further from its hull than MOST_APART.
# --plant-tilted-twice tips every machine by the slope once more.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const SLOPES := [10.0, 20.0, 30.0]
# Where the ball waits, and so where the machines look: up the slope, or across it.
const LOOKS := {"up": Vector3.RIGHT, "across": Vector3.BACK}
const OFF_DEG := 3.0
const OFF_LEVEL_M := 0.05
const OFF_CONTACT_M := 0.05
# From below the ball rolls in under a wide upright hull: so much further than the lean, in metres, on a slope of so many degrees.
const UNDER_THE_HULL := {"prop_crew": {20.0: 0.05, 30.0: 1.1}}
# The hull stays upright while the drawing leans: so far, in metres, its corner that ends up furthest from its place on the
# drawing may be, looking up a slope of so many degrees or across it.
const MOST_APART := {
	"chaser": {"up": {10.0: 2.34, 20.0: 2.68, 30.0: 2.68}, "across": {10.0: 0.52, 20.0: 1.05, 30.0: 1.05}},
	"lobber": {"up": {10.0: 0.83, 20.0: 1.69, 30.0: 1.69}, "across": {10.0: 0.83, 20.0: 1.69, 30.0: 1.70}},
	"hooker": {"up": {10.0: 0.77, 20.0: 1.53, 30.0: 1.91}, "across": {10.0: 0.77, 20.0: 1.53, 30.0: 1.91}},
	"ramp_flipper": {"up": {10.0: 0.77, 20.0: 1.52, 30.0: 1.93}, "across": {10.0: 0.77, 20.0: 1.51, 30.0: 1.94}},
	"mag_trapper": {"up": {10.0: 1.23, 20.0: 2.47, 30.0: 3.10}, "across": {10.0: 0.78, 20.0: 1.58, 30.0: 2.00}},
	"foreman": {"up": {10.0: 1.11, 20.0: 2.27, 30.0: 2.26}, "across": {10.0: 1.11, 20.0: 2.27, 30.0: 2.27}},
	"drill_crew": {"up": {10.0: 1.33, 20.0: 2.58, 30.0: 3.18}, "across": {10.0: 0.85, 20.0: 1.71, 30.0: 2.15}},
	"burrower": {"up": {10.0: 0.77, 20.0: 1.53, 30.0: 1.94}, "across": {10.0: 0.77, 20.0: 1.54, 30.0: 1.94}},
	"lamp_swarm": {"up": {10.0: 0.77, 20.0: 1.52, 30.0: 1.93}, "across": {10.0: 0.77, 20.0: 1.51, 30.0: 1.89}},
	"prop_crew": {"up": {10.0: 1.64, 20.0: 3.29, 30.0: 4.11}, "across": {10.0: 1.45, 20.0: 2.83, 30.0: 3.44}},
}
const APART_M := 0.03
# So long it is held where it came to rest before it is measured: a landing or a step still rocks it.
const RESTED := 45
# It goes to its own place on the island, whatever it is spawned on.
const PICKS_ITS_PLACE := ["dispatcher"]
const GAP_M := 5.5
const BALL_M := 22.0
const SOLID := 1 << 27
const DRAWN := 1 << 28
const START := 8.0
const SIDES_ROUND := 8
const SIDES := ["left", "right", "front", "back"]

var t := T.new("machine_slope_test")
var game
var query := PhysicsShapeQueryParameters3D.new()


func _initialize() -> void:
	EnemyClips.headless = true
	# The walk tilts bodies too, and stands still in a run without a picture unless told so.
	EnemyMotion.headless_idle = true
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	query.shape = ball
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	for i in 3:
		await physics_frame
	var top: Vector3 = game.player.ball_position() + Vector3(0.0, 90.0, 0.0)
	for look: String in LOOKS:
		var level := await _stand(0.0, look, top)
		for slope: float in SLOPES:
			var there := await _stand(slope, look, top)
			for kind: String in there:
				_compare("%s on %d degrees, looking %s" % [kind, slope, look], level[kind], there[kind])
	game.free()
	quit(t.verdict())


func _compare(label: String, level: Dictionary, there: Dictionary) -> void:
	var off := []
	var worst := 0.0
	for i in 4:
		var by: float = there.low[i] - level.low[i]
		off.append("%s %+.2f" % [SIDES[i], by])
		worst = maxf(worst, absf(by))
	print("%s: %.1f degrees off it, %s m, a ball from %s sinks %.2f m into its %s before the hull stops it (level %.2f), clip %s" % [label, there.off, " ".join(off), there.from, there.contact, there.part, level.contact, there.clip])
	var short: float = maxf(0.0, there.degrees - rad_to_deg(MachineBody.TILT_STOP.get(there.kind, MachineBody.TILT_MAX)))
	t.check(label + " lies along it", there.floor and absf(there.off - short) < OFF_DEG, "%.1f degrees off, it stops %.1f short, on the floor %s" % [there.off, short, there.floor])
	if MOST_APART.has(there.kind):
		var apart := _apart(level, there)
		t.check(label + " is drawn near its hull", apart <= MOST_APART[there.kind][there.way][there.degrees] + APART_M, "%.2f m, at most %.2f m" % [apart, MOST_APART[there.kind][there.way][there.degrees]])
	if short > 0.0:
		return
	t.check(label + " has every side down", worst <= OFF_LEVEL_M, " ".join(off))
	t.check(label + " looks there", there.look > 0.7, "%.2f" % there.look)
	t.check(label + " has its hull turned with it", there.askew < OFF_DEG, "%.1f degrees" % there.askew)
	# The hull stays upright. A ball touches it at the height of its own middle, and there the drawing leans out by this much.
	var leans: float = Tuning.RADIUS * tan(deg_to_rad(there.degrees))
	var under: float = UNDER_THE_HULL.get(there.kind, {}).get(there.degrees, 0.0)
	t.check(label + " is hit where it is drawn", there.contact <= maxf(level.contact, 0.0) + leans + under + OFF_CONTACT_M,
		"%s, %.2f m, on the level %.2f m, it leans %.2f m, and %.2f m under its hull" % [there.part, there.contact, level.contact, leans, under])


# The hull corner that is furthest from its place on the drawing, as it was on the level.
func _apart(level: Dictionary, there: Dictionary) -> float:
	var moved: Transform3D = there.body * level.body.affine_inverse()
	var worst := 0.0
	for i in level.corners.size():
		worst = maxf(worst, there.corners[i].distance_to(moved * level.corners[i]))
	return worst


# All of them on one slab, measured once they stand still.
func _stand(degrees: float, look: String, top: Vector3) -> Dictionary:
	var slope := deg_to_rad(degrees)
	var tilt := Basis(Vector3.BACK, slope)
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	slab.add_child(shape)
	root.add_child(slab)
	slab.global_transform = Transform3D(tilt, top - tilt.y * 0.5)
	var way: Vector3 = LOOKS[look]
	var aside := way.cross(Vector3.UP)
	game.player.body().freeze = false
	game.player.reset_to(_on(top, way * BALL_M, slope) + Vector3.UP * 1.5)
	await physics_frame
	game.player.body().freeze = true
	var units := {}
	for kind: String in MachineBody.BUILT:
		if not kind in PICKS_ITS_PLACE:
			var place := aside * (units.size() % 3 - 1) * GAP_M - way * (units.size() / 3) * GAP_M
			var unit = game.combat.spawn_enemy(kind, _on(top, place, slope) + Vector3.UP * 2.5)
			if "walk_speed" in unit:
				unit.walk_speed = 0.0
			units[kind] = unit
	for i in 120:
		await physics_frame
	# While it only watches the ball it turns what is drawn, and its hull stays as it was until it attacks. Here both face the ball.
	for kind: String in units:
		units[kind].rotation.y += units[kind].reaction_pivot.basis.get_euler().y
	for i in RESTED:
		await physics_frame
	for kind: String in units:
		var unit = units[kind]
		# A leap or a lunge leans by itself.
		for i in 600:
			if unit.machine.clip == MachineBody.REST and unit.is_on_floor():
				break
			await physics_frame
		unit.set_physics_process(false)
		# Left to itself its head looks about, and stands out further one time than the next.
		unit.machine.gaze(unit.machine.to_global(Vector3(0.0, 1.6, -BALL_M)))
	for i in RESTED:
		await physics_frame
	var found := {}
	for kind: String in units:
		var unit = units[kind]
		found[kind] = await _measure(unit, tilt, top, way)
		found[kind].merge({"kind": kind, "degrees": degrees, "way": look})
	for kind: String in units:
		units[kind].free()
	slab.free()
	return found


func _on(top: Vector3, place: Vector3, slope: float) -> Vector3:
	return top + place + Vector3.UP * place.x * tan(slope)


func _measure(unit, tilt: Basis, top: Vector3, way: Vector3) -> Dictionary:
	var machine = unit.machine
	machine.set_physics_process(false)
	if T.plant_active("--plant-tilted-twice"):
		machine.global_basis = tilt * machine.global_basis
	var askew := rad_to_deg(absf(unit.reaction_pivot.basis.get_euler().y))
	var row := {"askew": askew, "off": rad_to_deg(machine.global_basis.y.angle_to(tilt.y)), "floor": unit.is_on_floor(), "clip": machine.clip,
		"look": absf(machine.global_basis.z.slide(Vector3.UP).normalized().dot(way)), "low": [INF, INF, INF, INF]}
	var bones: Skeleton3D = machine.skeleton
	row.body = (bones.global_transform * bones.get_bone_global_pose(bones.get_parentless_bones()[0])).orthonormalized()
	row.body.origin -= unit.global_basis * unit.idle_offset
	row.corners = _corners(unit)
	var owners: Array[String] = []
	var breath: Vector3 = Vector3.ZERO if machine.grounded_idle() else unit.global_basis * unit.idle_offset
	var faces := _drawn(machine, breath, row.low, top, tilt.y, owners)
	row.merge(await _contact(unit, faces, tilt, top, owners))
	return row


# The corners of its hull. A round part gives the rims of its straight piece and its two ends.
func _corners(unit) -> PackedVector3Array:
	var out := PackedVector3Array()
	for part: int in unit.get_shape_owners():
		if unit.is_shape_owner_disabled(part):
			continue
		var at: Transform3D = unit.global_transform * unit.shape_owner_get_transform(part)
		for i: int in unit.shape_owner_get_shape_count(part):
			var shape: Shape3D = unit.shape_owner_get_shape(part, i)
			if shape is BoxShape3D:
				for k in 8:
					out.append(at * (shape.size * (Vector3(k & 1, k >> 1 & 1, k >> 2) - Vector3.ONE * 0.5)))
				continue
			var rim: float = shape.height * 0.5 - (shape.radius if shape is CapsuleShape3D else 0.0)
			for side: float in [-1.0, 1.0]:
				out.append(at * (Vector3.UP * side * shape.height * 0.5))
				for k in 8:
					out.append(at * (Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0) * shape.radius + Vector3.UP * side * rim))
	return out


# The drawn triangles as they stand, in `owners` the part each corner is on, and in `low` how near the left, right, front and
# back half come to the ground.
func _drawn(machine, breath: Vector3, low: Array, top: Vector3, up: Vector3, owners: Array[String]) -> PackedVector3Array:
	var skin: MeshInstance3D = machine.skin
	var bones: Skeleton3D = machine.skeleton
	var at: Array[Transform3D] = []
	var names: Array[String] = []
	for i in skin.skin.get_bind_count():
		var bone := skin.skin.get_bind_bone(i)
		if bone < 0:
			bone = bones.find_bone(skin.skin.get_bind_name(i))
		names.append(bones.get_bone_name(bone))
		at.append(bones.global_transform * bones.get_bone_global_pose(bone) * skin.skin.get_bind_pose(i))
	var faces := PackedVector3Array()
	for surface in skin.mesh.get_surface_count():
		var arrays := skin.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := ids.size() / points.size()
		var stood := PackedVector3Array()
		stood.resize(points.size())
		var on: Array[String] = []
		on.resize(points.size())
		for i in points.size():
			for slot in per:
				if weights[i * per + slot] > 0.5:
					stood[i] = at[ids[i * per + slot]] * points[i] - breath
					on[i] = names[ids[i * per + slot]]
			var over := (stood[i] - top).dot(up)
			var side := 0 if points[i].x < 0.0 else 1
			var end := 2 if points[i].z < 0.0 else 3
			low[side] = minf(low[side], over)
			low[end] = minf(low[end], over)
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			faces.append(stood[i])
			owners.append(on[i])
	return faces


# A ball rolls at it over the ground from its front and seven more sides: how much sooner it meets what is drawn than what stops it.
func _contact(unit, faces: PackedVector3Array, tilt: Basis, top: Vector3, owners: Array[String]) -> Dictionary:
	var proxy := StaticBody3D.new()
	proxy.collision_layer = DRAWN
	proxy.collision_mask = 0
	var shape := CollisionShape3D.new()
	var triangles := ConcavePolygonShape3D.new()
	triangles.backface_collision = true
	triangles.set_faces(faces)
	shape.shape = triangles
	proxy.add_child(shape)
	root.add_child(proxy)
	unit.collision_layer = SOLID
	await physics_frame
	var foot: Vector3 = unit.global_position + Vector3.UP * ((top - unit.global_position).dot(tilt.y) / tilt.y.y)
	var ahead: Vector3 = (-unit.machine.global_basis.z).slide(tilt.y).normalized()
	var worst := {"contact": -INF}
	for side in SIDES_ROUND:
		var from := ahead.rotated(tilt.y, TAU * side / SIDES_ROUND) * START
		query.motion = -from
		query.transform = Transform3D(Basis.IDENTITY, foot + tilt.y * (Tuning.RADIUS + 0.02) + from)
		var drawn := _reach(DRAWN)
		var early := drawn - _reach(SOLID)
		if early > worst.contact:
			worst = {"contact": early, "from": "below" if from.y < -1.0 else ("above" if from.y > 1.0 else "beside"),
				"way": from.normalized(), "ball": query.transform.origin - from.normalized() * (START - drawn)}
	query.collision_mask = DRAWN
	query.motion = Vector3.ZERO
	query.transform = Transform3D(Basis.IDENTITY, worst.ball - worst.way * 0.02)
	var touch: Vector3 = root.world_3d.direct_space_state.get_rest_info(query).get("point", worst.ball)
	var near := INF
	for i in faces.size():
		var far: float = faces[i].distance_squared_to(touch)
		if far < near:
			near = far
			worst.part = owners[i]
	proxy.free()
	unit.collision_layer = 0
	return worst


func _reach(mask: int) -> float:
	query.collision_mask = mask
	return START * (1.0 - root.world_3d.direct_space_state.cast_motion(query)[1])
