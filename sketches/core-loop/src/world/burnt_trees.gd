extends Node3D

# Trees that lightning has struck: bare black trunks with a jagged top and one long pale scar where the bark flew off.
# Only a park whose row in park_growth.gd has `struck` grows them. They are charcoal. The ball never feels one: it bursts
# at the first touch, at any speed, and nothing of it is left standing.

const Flora := preload("res://src/world/flora.gd")
const ParkGrowth := preload("res://src/core/park_growth.gd")

const NAME := "BurntTrees"
const BARK := "res://assets/plants/w1_bark_grey"
const SIDES := 9
# The scar runs up this part of a trunk's round.
const SCAR_SIDES := 2
const COAL := Color(0.16, 0.16, 0.17)
const SCAR := Color(0.85, 0.83, 0.78)
const UV_M := 1.4
# The ball touches a trunk this much further out than its radius at the foot.
const TOUCH_M := 0.05
# Each kind by its limbs: the points of the middle line, the radius at each of them, and whether it carries the scar ("pale": it is bare all round). The
# first one is the trunk. All in metres.
const KINDS := {
	"spike": [
		[[Vector3(0, -0.6, 0), Vector3(0.05, 1.6, 0.0), Vector3(0.25, 4.2, 0.1), Vector3(0.3, 6.6, 0.3), Vector3(0.7, 8.6, 0.35)], [0.62, 0.44, 0.33, 0.22, 0.05], true],
		[[Vector3(0.2, 3.7, 0.1), Vector3(1.3, 4.7, 0.5), Vector3(1.7, 5.9, 0.4)], [0.17, 0.11, 0.03], false],
		[[Vector3(0.28, 5.3, 0.2), Vector3(-0.7, 6.1, -0.2), Vector3(-1.0, 7.0, 0.0)], [0.13, 0.08, 0.02], false],
	],
	"fork": [
		[[Vector3(0, -0.6, 0), Vector3(-0.1, 1.3, 0.05), Vector3(-0.05, 2.6, 0.0)], [0.72, 0.52, 0.46], true],
		[[Vector3(-0.05, 2.3, 0.0), Vector3(-1.0, 4.0, 0.2), Vector3(-1.3, 5.7, 0.1), Vector3(-2.0, 7.0, 0.4)], [0.33, 0.25, 0.16, 0.03], true],
		[[Vector3(0.0, 2.3, 0.0), Vector3(0.9, 3.7, -0.2), Vector3(1.5, 5.0, -0.1)], [0.32, 0.22, 0.09], false],
		[[Vector3(-1.1, 4.5, 0.2), Vector3(-2.2, 5.0, -0.3), Vector3(-2.9, 5.8, -0.2)], [0.13, 0.08, 0.02], false],
	],
	"stub": [
		[[Vector3(0, -0.6, 0), Vector3(0.0, 1.0, 0.05), Vector3(0.15, 2.3, 0.1), Vector3(0.5, 3.5, 0.0)], [0.66, 0.5, 0.42, 0.06], true],
		[[Vector3(0.05, 1.6, 0.05), Vector3(-0.8, 2.2, 0.2), Vector3(-1.2, 2.9, 0.1)], [0.15, 0.09, 0.02], false],
	],
	# A road stake: its foot is charred, its head is pale, so that the road's edge shows in the shade too.
	"stake": [
		[[Vector3(0, -0.5, 0), Vector3(0.02, 0.5, 0.0), Vector3(0.05, 1.0, 0.0)], [0.21, 0.19, 0.18], false],
		[[Vector3(0.05, 1.0, 0.0), Vector3(0.07, 1.45, 0.0), Vector3(0.08, 1.6, 0.0)], [0.2, 0.19, 0.03], "pale"],
	],
}

var _wood: ShaderMaterial
var _standing: Array[Dictionary] = []		# { at, reach, high, batch, index }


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
	parent.add_child(holder)
	for kind: String in KINDS:
		holder._stand(kind, rows.filter(func(row: Array) -> bool: return row[0] == kind), ground)
	return holder


func _init() -> void:
	add_to_group(Flora.GROUP)


func standing() -> int:
	return _standing.size()


# The foot of one that still stands.
func next_standing() -> Vector3:
	return _standing[0].at if not _standing.is_empty() else Vector3.INF


# The wind and the ball bend no charcoal.
func push_from(_centre: Vector3, _radius: float) -> void:
	pass


# The trees the ball touches burst. Returns where.
func roll_through(centre: Vector3, radius: float, velocity: Vector3) -> Array[Vector3]:
	var broken: Array[Vector3] = []
	for i in range(_standing.size() - 1, -1, -1):
		var tree := _standing[i]
		var at: Vector3 = tree.at
		var off := Vector2(centre.x - at.x, centre.z - at.z)
		if off.length() > radius + float(tree.reach) or centre.y - radius > at.y + float(tree.high) or centre.y + radius < at.y:
			continue
		_standing.remove_at(i)
		(tree.batch as MultiMesh).set_instance_transform(tree.index, Transform3D(Basis.from_scale(Vector3.ZERO), at))
		_burst(at, float(tree.high), velocity)
		broken.append(at)
	return broken


func _stand(kind: String, rows: Array, ground: Callable) -> void:
	if rows.is_empty():
		return
	var trunk: Array = KINDS[kind][0]
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _mesh_of(kind)
	batch.instance_count = rows.size()
	for i in rows.size():
		var row: Array = rows[i]
		var at: Vector3 = ground.call(float(row[1]), float(row[2]), 0.0)
		var size := float(row[4])
		batch.set_instance_transform(i, Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])).scaled(Vector3.ONE * size), at))
		_standing.append({"at": at, "reach": float(trunk[1][1]) * size + TOUCH_M, "high": (trunk[0][-1] as Vector3).y * size, "batch": batch, "index": i})
	var view := MultiMeshInstance3D.new()
	view.name = kind.capitalize()
	view.multimesh = batch
	add_child(view)


func _mesh_of(kind: String) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for limb: Array in KINDS[kind]:
		_limb(tool, limb[0], limb[1], limb[2])
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(_charred())
	return tool.commit()


static func _limb(tool: SurfaceTool, line: Array, radii: Array, scar: Variant) -> void:
	var pale := SIDES if scar is String else SCAR_SIDES if scar else 0
	var along := 0.0
	for k in line.size() - 1:
		var next := along + (line[k + 1] as Vector3).distance_to(line[k])
		for s in SIDES:
			var paint := SCAR if s < pale else COAL
			var quad := [_rim(line, radii, k, s, along), _rim(line, radii, k + 1, s, next), _rim(line, radii, k + 1, s + 1, next), _rim(line, radii, k, s + 1, along)]
			for corner: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(paint)
				tool.set_uv(quad[corner][1])
				tool.set_uv2(Vector2.ZERO)
				tool.add_vertex(quad[corner][0])
		along = next


# A corner of the ring round point `k`: burnt wood is hollowed here and swollen there.
static func _rim(line: Array, radii: Array, k: int, s: int, along: float) -> Array:
	var turn := TAU * (s % SIDES) / SIDES
	var rough := 1.0 + 0.16 * sin((s % SIDES) * 2.3 + k * 1.7)
	return [(line[k] as Vector3) + Vector3(cos(turn), 0.0, sin(turn)) * float(radii[k]) * rough, Vector2(float(s) / SIDES, along / UV_M)]


func _charred() -> ShaderMaterial:
	if _wood == null:
		_wood = ShaderMaterial.new()
		_wood.shader = Flora.BARK
		_wood.set_shader_parameter("albedo_tex", load(BARK + ".png"))
		_wood.set_shader_parameter("normal_tex", load(BARK + "_n.png"))
		_wood.set_shader_parameter("sway", 0.0)
		_wood.set_shader_parameter("flutter", 0.0)
	return _wood


# Lumps of charcoal thrown on the way the ball was going, from the whole height of the tree.
func _burst(at: Vector3, high: float, velocity: Vector3) -> void:
	var lump := BoxMesh.new()
	lump.size = Vector3(0.34, 0.5, 0.26)
	lump.material = _charred()
	var bits := CPUParticles3D.new()
	bits.mesh = lump
	bits.color = COAL
	bits.one_shot = true
	bits.explosiveness = 1.0
	bits.amount = clampi(int(high * 4.0), 8, 30)
	bits.lifetime = 1.3
	bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	bits.emission_box_extents = Vector3(0.3, high * 0.45, 0.3)
	bits.direction = (velocity * 0.12 + Vector3.UP * 2.0).normalized()
	bits.spread = 50.0
	bits.initial_velocity_min = 2.0
	bits.initial_velocity_max = 7.0
	bits.angular_velocity_min = -400.0
	bits.angular_velocity_max = 400.0
	bits.particle_flag_rotate_y = true
	bits.gravity = Vector3.DOWN * 14.0
	bits.scale_amount_min = 0.3
	bits.scale_amount_max = 1.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.7, 0.9))
	shrink.add_point(Vector2(1.0, 0.0))
	bits.scale_amount_curve = shrink
	bits.position = at + Vector3.UP * high * 0.5
	add_child(bits)
	bits.finished.connect(bits.queue_free)
	bits.emitting = true
