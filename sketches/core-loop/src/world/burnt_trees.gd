extends Node3D

# Trees that lightning has struck: bare black trunks with a jagged top and one long pale scar where the bark flew off.
# Only a park whose row in park_growth.gd has `struck` grows them. They are charcoal. The ball never feels one: it bursts
# into splinters at the first touch, at any speed, and leaves a low jagged stump that has no body.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const Flora := preload("res://src/world/flora.gd")
const ParkGrowth := preload("res://src/core/park_growth.gd")
const Splinters := preload("res://src/world/splinters.gd")

const NAME := "BurntTrees"
const SKINS := ["res://assets/plants/w1_bark_grey.png", "res://assets/plants/w1_bark_grey_n.png"]
const SIDES := 9
# The scar runs up this part of a trunk's round.
const SCAR_SIDES := 1
const COAL := Color(0.16, 0.16, 0.17)
const SCAR := Color(0.62, 0.6, 0.56)
const PALE := Color(0.85, 0.83, 0.78)
const EARTH := Color(0.7, 0.67, 0.62)
const UV_M := 1.4
# The ball touches a trunk this much further out than its radius at the foot.
const TOUCH_M := 0.05
# How high the points of a stump stand, by turns. The ball goes over it, so no more than it may sink into.
const STUMP_M: Array[float] = [0.28, 0.06, 0.2, 0.04, 0.26, 0.1, 0.22, 0.05, 0.16]
const STUMP_HEART_M := 0.02
# The soot of a burst for each metre of its height, no more than the most.
const SOOT_SHARE := 0.45
const SOOT_MOST_M := 2.8
# Trees are looked up by the square of the park the ball is in.
const CELL_M := 12.0
const BALL_MOST_M := 2.0
# Each kind by its limbs: the points of the middle line, the radius at each of them, and whether it carries the scar ("pale": it is bare all round, "earth": it is no wood). The
# first one is the trunk. All in metres.
const KINDS := {
	"spike": [
		[[Vector3(0, -0.6, 0), Vector3(0.05, 1.6, 0.0), Vector3(0.25, 4.2, 0.1), Vector3(0.3, 6.6, 0.3), Vector3(0.7, 8.6, 0.35)], [0.62, 0.44, 0.33, 0.22, 0.05], true],
		[[Vector3(0.2, 3.7, 0.1), Vector3(1.3, 4.7, 0.5), Vector3(1.7, 5.9, 0.4)], [0.17, 0.11, 0.03], false],
		[[Vector3(0.28, 5.3, 0.2), Vector3(-0.7, 6.1, -0.2), Vector3(-1.0, 7.0, 0.0)], [0.13, 0.08, 0.02], false],
	],
	"fork": [
		[[Vector3(0, -0.6, 0), Vector3(-0.1, 1.3, 0.05), Vector3(-0.05, 2.3, 0.0), Vector3(-0.05, 2.9, 0.0)], [0.72, 0.52, 0.45, 0.05], true],
		[[Vector3(-0.08, 1.7, 0.0), Vector3(-0.25, 2.5, 0.05), Vector3(-1.0, 4.0, 0.2), Vector3(-1.3, 5.7, 0.1), Vector3(-2.0, 7.0, 0.4)], [0.38, 0.37, 0.25, 0.16, 0.03], true],
		[[Vector3(0.0, 1.7, 0.0), Vector3(0.18, 2.5, -0.03), Vector3(0.9, 3.7, -0.2), Vector3(1.5, 5.0, -0.1)], [0.38, 0.34, 0.22, 0.04], false],
		[[Vector3(-1.1, 4.5, 0.2), Vector3(-2.2, 5.0, -0.3), Vector3(-2.9, 5.8, -0.2)], [0.13, 0.08, 0.02], false],
	],
	"stub": [
		[[Vector3(0, -0.6, 0), Vector3(0.0, 1.0, 0.05), Vector3(0.15, 2.3, 0.1), Vector3(0.5, 3.5, 0.0)], [0.66, 0.5, 0.42, 0.06], true],
		[[Vector3(0.05, 1.6, 0.05), Vector3(-0.8, 2.2, 0.2), Vector3(-1.2, 2.9, 0.1)], [0.15, 0.09, 0.02], false],
	],
	# A road stake: its foot is charred, its head is pale, so that the road's edge shows in the shade too. The earth is heaped where it was driven in.
	"stake": [
		[[Vector3(0, -0.5, 0), Vector3(0.02, 0.5, 0.0), Vector3(0.05, 1.0, 0.0)], [0.21, 0.19, 0.18], false],
		[[Vector3(0.05, 1.0, 0.0), Vector3(0.07, 1.45, 0.0), Vector3(0.08, 1.6, 0.0)], [0.2, 0.19, 0.03], "pale"],
		[[Vector3(0.04, -0.15, 0.03), Vector3(0.04, 0.02, 0.03), Vector3(0.02, 0.17, 0.01), Vector3(0.0, 0.27, 0.0)], [0.8, 0.52, 0.34, 0.2], "earth"],
	],
}

var _wood: ShaderMaterial
var _torn: ShaderMaterial
var _soot: ShaderMaterial
var _ground: Callable
var _standing: Array[Dictionary] = []		# { at, reach, high, pose, batch, index, stumps, kind, size }
# How high each stump stands that a broken tree has left.
var _stumps: Array[float] = []
# The bark's two pictures: those still asked for, and those that have come.
var _asked := {}
var _skins := {}
# Another thread cuts the wood while the park goes on: the task, what it cuts of each kind, the batches that wait for it, and
# the splinters.
var _cutting := -1
var _cuts := {}
var _batches := {}
var _pieces := {}
var _cells := {}		# a square of the park -> the trees a ball in it can touch


static func hook(terrain) -> void:
	terrain.stage_built.connect(_on_stage_built.bind(weakref(terrain)))
	# The first park can stand behind the title before anybody listens.
	for stage in range(1, terrain.maps.size() + 1):
		if terrain.is_ready(stage):
			_on_stage_built(stage, weakref(terrain))


static func _on_stage_built(stage: int, terrain_ref: WeakRef) -> void:
	var terrain = terrain_ref.get_ref()
	if terrain == null or not "park" in terrain.map_for(stage):
		return
	var rows := rows_of(ParkGrowth.of(terrain.map_for(stage).park["map"]))
	var root: Node3D = terrain.geometry_root(stage)
	if not rows.is_empty() and not root.has_node(NAME):
		build(root, rows, terrain.ground_callable(stage))


# Every tree and stake of a park, from its row in park_growth.gd.
static func rows_of(growth: Dictionary) -> Array:
	var rows: Array = growth.get("struck", []) + growth.get("on_way", [])
	for way: Array in growth.get("stakes", []):
		var from := Vector2(way[0], way[1])
		var to := Vector2(way[2], way[3])
		var aside := from.direction_to(to).orthogonal() * float(way[4])
		var count := int(from.distance_to(to) / float(way[5])) + 1
		for i in count:
			for side: float in [-1.0, 1.0]:
				# People drove them in by eye.
				var at := from.lerp(to, float(i) / (count - 1)) + aside * side * (1.0 + 0.05 * sin(i * 2.7 + side))
				rows.append(["stake", at.x, at.y, (i * 73 + int(side) * 40) % 360, 1.0 + 0.12 * sin(i * 1.9 + side)])
	return rows


# `rows` are [kind, x, z, turn in degrees, size]; `ground` is (x, z, lift) -> Vector3.
static func build(parent: Node3D, rows: Array, ground: Callable) -> Node3D:
	var holder := new()
	holder.name = NAME
	holder._ground = ground
	parent.add_child(holder)
	for kind: String in KINDS:
		holder._stand(kind, rows.filter(func(row: Array) -> bool: return row[0] == kind), ground)
	for skin: String in SKINS:
		BackgroundLoads.claim(holder._asked, skin)
	# One task for all of them: two threads must not run the same new line at once.
	holder._cutting = WorkerThreadPool.add_task(_cut.bind(holder._cuts), false, "burnt trees")
	return holder


func _init() -> void:
	add_to_group(Flora.GROUP)


func standing() -> int:
	return _standing.size()


func stumps() -> Array[float]:
	return _stumps


# The foot of one that still stands.
func next_standing() -> Vector3:
	return _standing[0].at if not _standing.is_empty() else Vector3.INF


# The wind and the ball bend no charcoal.
func push_from(_centre: Vector3, _radius: float) -> void:
	pass


# The trees the ball touches burst. Returns where.
func roll_through(centre: Vector3, radius: float, velocity: Vector3) -> Array[Vector3]:
	var broken: Array[Vector3] = []
	for tree: Dictionary in (_cells.get(_cell(centre.x, centre.z), []) as Array).duplicate():
		var at: Vector3 = tree.at
		var off := Vector2(centre.x - at.x, centre.z - at.z)
		if off.length() > radius + float(tree.reach) or centre.y - radius > at.y + float(tree.high) or centre.y + radius < at.y:
			continue
		_standing.erase(tree)
		for cell: Vector2i in _cells_round(tree):
			(_cells[cell] as Array).erase(tree)
		(tree.batch as MultiMesh).set_instance_transform(tree.index, Transform3D(Basis.from_scale(Vector3.ZERO), at))
		(tree.stumps as MultiMesh).set_instance_transform(tree.index, tree.pose)
		_stumps.append(STUMP_M.max() * float(tree.size))
		_burst(tree, centre, radius, velocity)
		broken.append(at)
	return broken


# One thing in a picture, as soon as another thread has it ready: the two barks, then each kind's meshes.
func _process(_delta: float) -> void:
	if _cuts.is_empty():
		set_process(false)
	elif _wood == null or _torn == null:
		if _asked.keys().all(func(skin: String) -> bool: return BackgroundLoads.status(skin) != ResourceLoader.THREAD_LOAD_IN_PROGRESS):
			_charred() if _wood == null else _splintered()
	elif _cutting < 0 or WorkerThreadPool.is_task_completed(_cutting):
		_pieces_of(_cuts.keys()[0])


func _exit_tree() -> void:
	_wait()
	BackgroundLoads.drop_claims(_asked)


func _skin(at: int) -> Texture2D:
	if not _skins.has(at):
		_skins[at] = BackgroundLoads.take_claimed(_asked, SKINS[at])
	return _skins[at]


func _wait() -> void:
	if _cutting >= 0:
		WorkerThreadPool.wait_for_task_completion(_cutting)
		_cutting = -1


# A tree touched before its splinters are cut waits for them.
func _pieces_of(kind: String) -> ArrayMesh:
	if _cuts.has(kind):
		_wait()
		var made: Array = _cuts[kind]
		_cuts.erase(kind)
		(_batches[kind][0] as MultiMesh).mesh = _charred_mesh(made[0])
		(_batches[kind][1] as MultiMesh).mesh = _charred_mesh(made[1])
		_pieces[kind] = Splinters.mesh_of(made[2], _splintered())
	return _pieces[kind]


# Of each kind the tree, its stump and its splinters. It touches nothing but `into`, so another thread does it.
static func _cut(into: Dictionary) -> void:
	for kind: String in into:
		(into[kind][0] as Array).append_array(_trunk_of(kind))
		(into[kind][1] as Array).append_array(_stump_of(kind))
		Splinters.cut(KINDS[kind], paint_of, into[kind][2])


func _charred_mesh(surface: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	mesh.surface_set_material(0, _charred())
	return mesh


func _stand(kind: String, rows: Array, ground: Callable) -> void:
	if rows.is_empty():
		return
	var trunk: Array = KINDS[kind][0]
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.instance_count = rows.size()
	var stumps := MultiMesh.new()
	stumps.transform_format = MultiMesh.TRANSFORM_3D
	stumps.instance_count = rows.size()
	_batches[kind] = [batch, stumps]
	_cuts[kind] = [[], [], []]
	for i in rows.size():
		var row: Array = rows[i]
		var at: Vector3 = ground.call(float(row[1]), float(row[2]), 0.0)
		var size := float(row[4])
		var pose := Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])).scaled(Vector3.ONE * size), at)
		batch.set_instance_transform(i, pose)
		stumps.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), at))
		var tree := {"at": at, "reach": float(trunk[1][1]) * size + TOUCH_M, "high": (trunk[0][-1] as Vector3).y * size, "pose": pose,
			"batch": batch, "index": i, "stumps": stumps, "kind": kind, "size": size}
		_standing.append(tree)
		for cell: Vector2i in _cells_round(tree):
			(_cells.get_or_add(cell, []) as Array).append(tree)
	_show(kind.capitalize(), batch)
	_show(kind.capitalize() + "Stumps", stumps)


func _show(what: String, batch: MultiMesh) -> void:
	var view := MultiMeshInstance3D.new()
	view.name = what
	view.multimesh = batch
	add_child(view)


static func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL_M), floori(z / CELL_M))


# Every square from which a ball reaches the tree.
static func _cells_round(tree: Dictionary) -> Array[Vector2i]:
	var far := float(tree.reach) + BALL_MOST_M
	var from := _cell(tree.at.x - far, tree.at.z - far)
	var to := _cell(tree.at.x + far, tree.at.z + far)
	var out: Array[Vector2i] = []
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			out.append(Vector2i(x, z))
	return out


static func _trunk_of(kind: String) -> Array:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for limb: Array in KINDS[kind]:
		_limb(tool, limb[0], limb[1], limb[2])
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit_to_arrays()


static func _limb(tool: SurfaceTool, line: Array, radii: Array, scar: Variant) -> void:
	var along := 0.0
	for k in line.size() - 1:
		var next := along + (line[k + 1] as Vector3).distance_to(line[k])
		for s in SIDES:
			var paint := paint_of([line, radii, scar], float(s) / SIDES)
			var quad := [_rim(line, radii, k, s, along), _rim(line, radii, k + 1, s, next), _rim(line, radii, k + 1, s + 1, next), _rim(line, radii, k, s + 1, along)]
			for corner: int in [0, 2, 1, 0, 3, 2]:
				tool.set_color(paint)
				tool.set_uv(quad[corner][1])
				tool.set_uv2(Vector2.ZERO)
				tool.add_vertex(quad[corner][0])
		along = next


# A corner of the ring round point `k`: burnt wood is hollowed here and swollen there.
static func _rim(line: Array, radii: Array, k: int, s: int, along: float) -> Array:
	var turn := TAU * posmod(s, SIDES) / SIDES
	var rough := 1.0 + 0.16 * sin(posmod(s, SIDES) * 2.3 + k * 1.7)
	return [(line[k] as Vector3) + Vector3(cos(turn), 0.0, sin(turn)) * float(radii[k]) * rough, Vector2(float(s) / SIDES, along / UV_M)]


func _charred() -> ShaderMaterial:
	if _wood == null:
		_wood = ShaderMaterial.new()
		_wood.shader = Flora.BARK
		_wood.set_shader_parameter("albedo_tex", _skin(0))
		_wood.set_shader_parameter("normal_tex", _skin(1))
		_wood.set_shader_parameter("sway", 0.0)
		_wood.set_shader_parameter("flutter", 0.0)
	return _wood


func _splintered() -> ShaderMaterial:
	if _torn == null:
		_torn = Splinters.bark(_skin(0), _skin(1))
	return _torn


# The colour a limb has at a share of its round.
static func paint_of(limb: Array, turn: float) -> Color:
	if limb[2] is String:
		return EARTH if limb[2] == "earth" else PALE
	return SCAR if limb[2] and fposmod(turn, 1.0) * SIDES < SCAR_SIDES else COAL


# What is left in the ground: the charred foot, torn to points, pale wood inside.
static func _stump_of(kind: String) -> Array:
	var line: Array = KINDS[kind][0][0]
	var radius: float = KINDS[kind][0][1][0]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := func(s: int, high: float, share: float) -> Array:
		var turn := TAU * posmod(s, SIDES) / SIDES
		return [Vector3(cos(turn), 0.0, sin(turn)) * radius * share + Vector3.UP * high, Vector2(float(s) / SIDES, high / UV_M)]
	var heart := [Vector3.UP * STUMP_HEART_M, Vector2(0.5, 0.5)]
	for s in SIDES:
		var here: Array = rim.call(s, STUMP_M[s], 0.85)
		var next: Array = rim.call(s + 1, STUMP_M[posmod(s + 1, SIDES)], 0.85)
		var foot: Array = rim.call(s, (line[0] as Vector3).y, 1.0)
		var foot_next: Array = rim.call(s + 1, (line[0] as Vector3).y, 1.0)
		for corner: Array in [foot, next, here, foot, foot_next, next]:
			_corner(tool, corner, COAL)
		for corner: Array in [here, next, heart]:
			_corner(tool, corner, Splinters.HEARTWOOD)
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit_to_arrays()


static func _corner(tool: SurfaceTool, corner: Array, paint: Color) -> void:
	tool.set_color(paint)
	tool.set_uv(corner[1])
	tool.set_uv2(Vector2.ZERO)
	tool.add_vertex(corner[0])


# The trunk goes to splinters on the way the ball was going.
func _burst(tree: Dictionary, centre: Vector3, radius: float, velocity: Vector3) -> void:
	var at: Vector3 = tree.at
	var way := Vector3(velocity.x, 0.0, velocity.z)
	var slope := Vector2.ZERO
	if way.length() > 0.5:
		# Over the first stretch they fly.
		var on := way * 0.6
		var rise: float = ((_ground.call(at.x + on.x, at.z + on.z, 0.0) as Vector3).y - at.y) / on.length()
		slope = Vector2(way.x, way.z).normalized() * clampf(rise, -0.6, 0.6)
	var burst := Splinters.new(_pieces_of(tree.kind), float(tree.high), velocity, slope)
	add_child(burst)
	burst.transform = tree.pose
	# The soot stands beside the ball's way and above it, and never before it.
	var size := minf(float(tree.high) * SOOT_SHARE, SOOT_MOST_M)
	var aside := way.cross(Vector3.UP).normalized()
	var spots: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var spot := centre + aside * side * (radius + size * 0.3)
		spot.y = at.y + size * 0.5
		if absf((spot - at).dot(aside)) < radius + size:
			spots.append(spot)
	if float(tree.high) > 2.0 * (radius + size):
		spots.append(at + Vector3.UP * float(tree.high) * 0.6)
	if _soot == null:
		_soot = Splinters.soot()
	burst.smoke(spots, size, at.y, _soot)
