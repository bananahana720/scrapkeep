extends Node3D
## Builds a park's `pipe_rows`: ramps and chutes (swept channels), glass kickers that shatter once
## ridden, standing pipes, flat boards and bridge cranes. Greybox: one colour each for the way out, what moves and
## what breaks, and grey for the rest.

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const GantryCrane := preload("res://src/world/park/gantry_crane.gd")
const Augments := preload("res://src/movement/augments.gd")

const GROUP := "pipe_works"

## Every row stands. `ground` answers the terrain height at (x, z).
signal built(rows: Array, ground: Callable)
## A ridden kicker gave way. `carried` is the ball's velocity as it left.
signal kicker_broke(id: String, carried: Vector3)

const TINTS := {
	"plain": Color(0.42, 0.44, 0.47),
	"way_out": Color(0.10, 0.75, 0.70),
	"moves": Color(1.0, 0.72, 0.05),
	"breaks": Color(0.95, 0.20, 0.55),
}
const KINDS := ["channel", "kicker", "pipe", "board", "crane"]
const BAND_M := 4.0


class Kicker:
	var id := ""
	var scrap := 0
	var path: Array
	var shape: CollisionShape3D
	var mesh: MeshInstance3D
	var ridden := false
	var intact := true


class Flow:
	var body: StaticBody3D
	var path: Array
	var speed := 0.0


var _flows: Array[Flow] = []
var _kickers: Array[Kicker] = []
var _cranes := {}
var _materials := {}
var _player: Node3D
var _run: Object
var _ground: Callable
var _rows: Array = []


static func validate_row(row: Dictionary) -> String:
	if String(row.get("id", "")) == "":
		return "no id"
	var kind := String(row.get("kind", ""))
	if not KINDS.has(kind):
		return "unknown kind " + kind
	var need: Array = {"channel": ["at", "legs"], "kicker": ["at", "legs"],
		"pipe": ["from", "to", "radius"],
		"board": ["at", "size"],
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
				_box(self, Vector3(row["at"][0], row["at"][1], row["at"][2]),
					Vector3(row["size"][0], row["size"][1], row["size"][2]), String(row.get("tint", "plain")), true)
				get_child(-1).name = String(row["id"])
			"crane":
				var crane := GantryCrane.new()
				crane.name = String(row["id"])
				add_child(crane)
				crane.setup(row, player, _box)
				_cranes[String(row["id"])] = crane
	_rows = rows
	add_to_group(GROUP)
	built.emit(rows, ground)


## What it was built from, as `built` gives it.
func plan() -> Array:
	return [_rows, _ground]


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
	for flow in _flows:
		flow.body.constant_linear_velocity = _tangent(flow.path, ball) * flow.speed
	for k in _kickers:
		if not k.intact:
			continue
		var on := _over(k.path, ball)
		if k.ridden and not on:
			_shatter(k, _player.state.velocity)
		k.ridden = on


func _build_channel(row: Dictionary, paths: Dictionary) -> void:
	var path: Array[PipeSweep.Frame] = paths[row["id"]]
	var tris := PipeSweep.surface(path)
	for other: String in row.get("merges", []):
		tris = tris.filter(func(t): return not PipeSweep.holds(paths[other], (t[0] + t[1] + t[2]) / 3.0))
	if row.has("skirt_to"):
		tris.append_array(PipeSweep.skirt(path, float(row["skirt_to"])))
	var tint := String(row.get("tint", "plain"))
	var body := _solid(String(row["id"]), tris, tint)
	if float(row.get("flow_mps", 0.0)) > 0.0:
		var flow := Flow.new()
		flow.body = body
		flow.path = path
		flow.speed = float(row["flow_mps"])
		flow.body.constant_linear_velocity = path[0].forward * flow.speed
		_flows.append(flow)
	if not row.get("stilts", false):
		return
	var legs := _legs_body(String(row["id"]))
	for bent in PipeSweep.bents(path, _ground):
		for k in [0, 2]:
			_leg(legs, bent[k], bent[k + 1])


func _legs_body(id: String) -> StaticBody3D:
	var legs := StaticBody3D.new()
	legs.name = id + "_legs"
	legs.collision_layer = Augments.WORLD_MASK
	legs.collision_mask = 0
	add_child(legs)
	return legs


func _leg(legs: StaticBody3D, foot: Vector3, head: Vector3, size := Vector3.ZERO) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size if size != Vector3.ZERO else Vector3(PipeSweep.LEG_M, head.y - foot.y, PipeSweep.LEG_M)
	shape.shape = box
	shape.position = (foot + head) * 0.5
	legs.add_child(shape)
	return shape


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
	var legs := _legs_body(String(row["id"]))
	for rest in PipeSweep.saddles(row, _ground):
		if rest.size() == 4:
			for k in [0, 2]:
				_leg(legs, rest[k], rest[k + 1])
		else:
			var level := Vector3(along.x, 0.0, along.z).normalized()
			var pier := _leg(legs, rest[0], rest[1], Vector3(radius * 2.1, rest[1].y - rest[0].y, PipeSweep.PIER_LONG_M))
			pier.basis = Basis(Vector3.UP.cross(level), Vector3.UP, level)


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


## Water runs down the path and drags whatever touches it, by contact and nothing else. A channel is
## one body, because a ball at speed catches on the joint between two, so its surface takes the
## path's direction where the ball is.
static func _tangent(path: Array, p: Vector3) -> Vector3:
	var near: PipeSweep.Frame = path[0]
	for f: PipeSweep.Frame in path:
		if f.at.distance_squared_to(p) < near.at.distance_squared_to(p):
			near = f
	return near.forward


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
	kicker_broke.emit(k.id, carried)
	if _run != null and k.scrap > 0:
		var middle: PipeSweep.Frame = k.path[k.path.size() / 2]
		_run.add_scrap(k.scrap, middle.at)
