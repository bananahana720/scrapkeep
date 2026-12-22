extends Node3D
## Builds a park's `pipe_rows`: ramps and chutes (swept channels), glass kickers that shatter once
## ridden, standing pipes, flat boards and bridge cranes. Greybox: one colour each for the way out, what moves and
## what breaks, and grey for the rest.

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const GantryCrane := preload("res://src/world/park/gantry_crane.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")

const TINTS := {
	"plain": Color(0.42, 0.44, 0.47),
	"way_out": Color(0.10, 0.75, 0.70),
	"moves": Color(1.0, 0.72, 0.05),
	"breaks": Color(0.95, 0.20, 0.55),
}
const KINDS := ["channel", "kicker", "pipe", "board", "crane", "post"]
const BAND_M := 4.0
const STILT_EVERY_M := 16.0
## Water drags a ball whose underside is this close to the channel's surface.
const WET_M := 1.8
## The longest edge of a triangle left beside a hole.
const CUT_EDGE_M := 1.2
const PUSH_MPS2 := 14.0
## How fast water in a bend brings the ball's travel round to the channel's heading, per second.
const CARRY_RATE := 4.0
const SHARDS := 14
const SHARD_LIFE_S := 1.1
const HOOK_R := 1.4


class Kicker:
	var id := ""
	var scrap := 0
	var path: Array
	var shape: CollisionShape3D
	var mesh: MeshInstance3D
	var ridden := false
	var intact := true


class Flow:
	var path: Array
	var speed := 0.0
	var push := 0.0
	var carry := 0.0


var _flows: Array[Flow] = []
var _kickers: Array[Kicker] = []
var _cranes := {}
var _shards: Array = []
var _materials := {}
var _player: Node3D
var _run: Object
var _ground: Callable


static func validate_row(row: Dictionary) -> String:
	if String(row.get("id", "")) == "":
		return "no id"
	var kind := String(row.get("kind", ""))
	if not KINDS.has(kind):
		return "unknown kind " + kind
	var need: Array = {"channel": ["at", "legs"], "kicker": ["at", "legs"],
		"pipe": ["from", "to", "radius"],
		"board": ["at", "size"],
		"post": ["at", "from_y"],
		"crane": ["x", "rails_x", "rail_y", "hook_y", "park_z", "travel_z", "share", "drag", "brake", "return_s", "return_speed"]}[kind]
	for key: String in need:
		if not row.has(key):
			return "no " + key
	if row.has("tint") and not TINTS.has(row["tint"]):
		return "unknown tint " + str(row["tint"])
	return ""


## `ground` answers the terrain height at (x, z); `run` takes the scrap a shattered kicker pays.
func build(rows: Array, player: Node3D, run: Object, ground: Callable) -> void:
	_player = player
	_run = run
	_ground = ground
	var paths := {}
	for row: Dictionary in rows:
		var why := validate_row(row)
		if why != "":
			push_warning("pipe_works: %s refused: %s" % [row.get("id", "?"), why])
		elif row["kind"] == "channel":
			paths[row["id"]] = PipeSweep.frames(row)
	for row: Dictionary in rows:
		if validate_row(row) != "":
			continue
		match row["kind"]:
			"channel":
				_build_channel(row, paths)
			"kicker":
				_build_kicker(row)
			"pipe":
				_build_pipe(row)
			"board":
				var holder := Node3D.new()
				holder.name = String(row["id"])
				add_child(holder)
				holder.position = Vector3(row["at"][0], row["at"][1], row["at"][2])
				holder.rotation.y = deg_to_rad(float(row.get("yaw_deg", 0.0)))
				_box(holder, Vector3.ZERO, Vector3(row["size"][0], row["size"][1], row["size"][2]),
					String(row.get("tint", "plain")), true)
			"post":
				_build_post(row)
			"crane":
				var crane := GantryCrane.new()
				crane.name = String(row["id"])
				add_child(crane)
				crane.setup(row, player, _box)
				_cranes[String(row["id"])] = crane
	ClearViewProps.mark(self)


func crane(id: String) -> Node3D:
	return _cranes.get(id)


func kicker_intact(id: String) -> bool:
	for k in _kickers:
		if k.id == id:
			return k.intact
	return false


func _physics_process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var ball: Vector3 = _player.ball_position()
	_push_along(ball, _player.state.velocity)
	for k in _kickers:
		if not k.intact:
			continue
		var on := _over(k.path, ball)
		if k.ridden and not on:
			_shatter(k, _player.state.velocity)
		k.ridden = on


func _process(delta: float) -> void:
	for shard in _shards.duplicate():
		shard[2] -= delta
		if shard[2] <= 0.0:
			shard[0].queue_free()
			_shards.erase(shard)
			continue
		shard[1].y -= 26.0 * delta
		(shard[0] as Node3D).position += shard[1] * delta
		(shard[0] as Node3D).rotate_x(delta * 9.0)


func _build_channel(row: Dictionary, paths: Dictionary) -> void:
	var path: Array[PipeSweep.Frame] = paths[row["id"]]
	var tris := PipeSweep.surface(path)
	for hole: Array in row.get("holes", []):
		tris = _cut(tris, hole)
	for other: String in row.get("merges", []):
		tris = tris.filter(func(t): return not PipeSweep.holds(paths[other], (t[0] + t[1] + t[2]) / 3.0))
	if row.has("skirt_to"):
		tris.append_array(PipeSweep.skirt(path, float(row["skirt_to"])))
	var tint := String(row.get("tint", "plain"))
	_solid(String(row["id"]), tris, tint)
	if float(row.get("flow_mps", 0.0)) > 0.0:
		var flow := Flow.new()
		flow.path = path
		flow.speed = float(row["flow_mps"])
		flow.push = float(row.get("push", PUSH_MPS2))
		flow.carry = float(row.get("carry", 0.0))
		_flows.append(flow)
	if not row.get("stilts", false):
		return
	var next := STILT_EVERY_M
	for f: PipeSweep.Frame in path:
		if f.run < next:
			continue
		next += STILT_EVERY_M
		var base: float = _ground.call(f.at.x, f.at.z) if _ground.is_valid() else 0.0
		var top := f.at.y - 0.6
		if top - base > 3.0:
			_box(self, Vector3(f.at.x, (top + base) * 0.5, f.at.z), Vector3(1.2, top - base, 1.2), "plain", true)


func _build_kicker(row: Dictionary) -> void:
	var path := PipeSweep.frames(row)
	var tris := PipeSweep.surface(path)
	tris.append_array(PipeSweep.skirt(path, path[0].at.y))
	var body := _solid(String(row["id"]), tris, "breaks")
	var k := Kicker.new()
	k.id = String(row["id"])
	k.scrap = int(row.get("scrap", 0))
	k.path = path
	k.shape = body.get_child(0)
	k.mesh = body.get_child(1)
	_kickers.append(k)


func _build_pipe(row: Dictionary) -> void:
	var from := Vector3(row["from"][0], row["from"][1], row["from"][2])
	var to := Vector3(row["to"][0], row["to"][1], row["to"][2])
	var radius := float(row["radius"])
	var body := StaticBody3D.new()
	body.name = String(row["id"])
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = from.distance_to(to)
	shape.shape = cylinder
	body.add_child(shape)
	var view := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = cylinder.height
	view.mesh = mesh
	view.material_override = _material(String(row.get("tint", "plain")))
	body.add_child(view)
	add_child(body)
	var along := (to - from).normalized()
	body.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, along)), (from + to) * 0.5)


## A standing hook to swing round: a mast up to a ball the harpoon takes.
func _build_post(row: Dictionary) -> void:
	var at := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var foot := float(row["from_y"])
	_box(self, Vector3(at.x, (at.y + foot) * 0.5, at.z), Vector3(0.6, at.y - foot, 0.6), "moves", false)
	var knob := StaticBody3D.new()
	knob.name = String(row["id"])
	knob.collision_layer = Augments.WORLD_MASK
	knob.collision_mask = 0
	knob.add_to_group(Augments.ANCHOR_GROUP)
	knob.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = HOOK_R
	shape.shape = sphere
	knob.add_child(shape)
	var view := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = HOOK_R
	mesh.height = HOOK_R * 2.0
	view.mesh = mesh
	view.material_override = _material("moves")
	knob.add_child(view)
	add_child(knob)
	knob.position = at


func _solid(id: String, tris: Array, tint: String) -> StaticBody3D:
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var base: Color = TINTS[tint]
	for t: Array in tris:
		var a: Vector3 = t[0]
		var normal: Vector3 = (t[2] - a).cross(t[1] - a).normalized()
		var colour := base if int(float(t[3]) / BAND_M) % 2 == 0 else base.darkened(0.3)
		faces.append_array([a, t[1], t[2]])
		normals.append_array([normal, normal, normal])
		colours.append_array([colour, colour, colour])
	var body := StaticBody3D.new()
	body.name = id
	body.collision_layer = Augments.WORLD_MASK
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = faces
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = _material("vertex")
	body.add_child(view)
	add_child(body)
	return body


## A grey box, solid when asked. With no parent it only answers the tint's material.
func _box(parent: Node3D, at: Vector3, size: Vector3, tint: String, solid: bool) -> Material:
	var material := _material(tint)
	if parent == null:
		return material
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	view.mesh = mesh
	view.material_override = material
	var holder: Node3D = view
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = Augments.WORLD_MASK
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		body.add_child(view)
		holder = body
	parent.add_child(holder)
	holder.position = at
	return material


func _material(tint: String) -> StandardMaterial3D:
	if not _materials.has(tint):
		var material := StandardMaterial3D.new()
		material.roughness = 0.85
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if tint == "vertex":
			material.vertex_color_use_as_albedo = true
		else:
			material.albedo_color = TINTS[tint]
		_materials[tint] = material
	return _materials[tint]


## Water runs down a channel and pushes whatever sits in it, up to the water's own speed. It is a
## force and only ever adds: a ball already faster than the water keeps all of its speed. A row with
## `carry` also swings the ball round the channel's bends. One channel at a time, so two that lap do
## not add up.
func _push_along(ball: Vector3, velocity: Vector3) -> void:
	for flow in _flows:
		var near: PipeSweep.Frame = flow.path[0]
		for f: PipeSweep.Frame in flow.path:
			if f.at.distance_squared_to(ball) < near.at.distance_squared_to(ball):
				near = f
		var rel := ball - near.at
		var across := rel.dot(near.right)
		if absf(rel.dot(near.forward)) > PipeSweep.STEP_M * 2.0 or absf(across) > near.half + 1.0:
			continue
		# Under the floor is dry: a roof's water must not reach the ball on the ground below it.
		var height := rel.dot(near.up) - PipeSweep.rise(near, across)
		if height < 0.0 or height > WET_M:
			continue
		var accel := _round_the_bend(velocity, near.forward, flow.carry)
		if velocity.dot(near.forward) < flow.speed:
			accel += near.forward * flow.push
		if accel == Vector3.ZERO:
			continue
		_player.add_external_accel(accel)
		return


## A sideways force, at right angles to the travel, so it turns a ball without spending its speed. No
## stronger than `most`, which a driver's strafe can still beat, and none on a ball running upstream.
static func _round_the_bend(velocity: Vector3, forward: Vector3, most: float) -> Vector3:
	var travel := Vector3(velocity.x, 0.0, velocity.z)
	var ahead := Vector3(forward.x, 0.0, forward.z).normalized()
	var speed := travel.length()
	if most <= 0.0 or speed < 1.0 or travel.dot(ahead) <= 0.0:
		return Vector3.ZERO
	var along := travel / speed
	return ((ahead - along * ahead.dot(along)) * speed * CARRY_RATE).limit_length(most)


## The triangles with the hole cut out of them. A channel's floor is far wider than a hole in it, so
## a triangle that reaches the hole is quartered until its edges are short before any is dropped.
static func _cut(tris: Array, hole: Array) -> Array:
	var out: Array = []
	var waiting: Array = tris.duplicate()
	while not waiting.is_empty():
		var t: Array = waiting.pop_back()
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var reaches := minf(a.x, minf(b.x, c.x)) < float(hole[0]) + float(hole[2]) \
			and maxf(a.x, maxf(b.x, c.x)) > float(hole[0]) - float(hole[2]) \
			and minf(a.z, minf(b.z, c.z)) < float(hole[1]) + float(hole[3]) \
			and maxf(a.z, maxf(b.z, c.z)) > float(hole[1]) - float(hole[3])
		if not reaches:
			out.append(t)
		elif maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) > CUT_EDGE_M:
			var ab := a.lerp(b, 0.5)
			var bc := b.lerp(c, 0.5)
			var ca := c.lerp(a, 0.5)
			for part: Array in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
				waiting.append(part + t.slice(3))
		elif not _inside(hole, (a + b + c) / 3.0):
			out.append(t)
	return out


static func _inside(hole: Array, p: Vector3) -> bool:
	return absf(p.x - float(hole[0])) <= float(hole[2]) and absf(p.z - float(hole[1])) <= float(hole[3])


static func _over(path: Array, p: Vector3) -> bool:
	var first: PipeSweep.Frame = path[0]
	var last: PipeSweep.Frame = path[path.size() - 1]
	var along := Vector3(last.at.x - first.at.x, 0.0, last.at.z - first.at.z)
	var rel := p - first.at
	var share := rel.dot(along) / along.length_squared()
	return share >= 0.0 and share <= 1.0 and absf(rel.dot(first.right)) <= first.half + 0.6 \
		and rel.y >= 0.0 and rel.y <= (last.at.y - first.at.y) * share + 2.0


func _shatter(k: Kicker, carried: Vector3) -> void:
	k.intact = false
	k.shape.set_deferred("disabled", true)
	k.mesh.visible = false
	var first: PipeSweep.Frame = k.path[0]
	var last: PipeSweep.Frame = k.path[k.path.size() - 1]
	var centre := (first.at + last.at) * 0.5
	var length := last.run
	# The tray the glass covered stays behind as a low frame.
	for side: float in [-1.0, 1.0]:
		_box(self, Vector3(centre.x, first.at.y + 0.1, centre.z) + first.right * side * first.half,
			Vector3(0.3, 0.2, length), "breaks", false)
	for i in SHARDS:
		var shard := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.7, 0.12, 0.7)
		shard.mesh = mesh
		shard.material_override = _material("breaks")
		add_child(shard)
		var spread := Vector3((i % 4) - 1.5, 0.0, (i / 4) - 1.5)
		shard.position = centre + spread * 1.4
		_shards.append([shard, carried * 0.35 + spread * 4.0 + Vector3.UP * (6.0 + i % 3), SHARD_LIFE_S])
	if _run != null and k.scrap > 0:
		_run.add_scrap(k.scrap, centre)
