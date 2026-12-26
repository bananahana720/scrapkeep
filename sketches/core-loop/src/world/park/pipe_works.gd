extends Node3D
## Builds a park's `pipe_rows`: ramps and chutes (swept channels), glass kickers that shatter once
## ridden, standing pipes, flat boards and bridge cranes. Greybox: one colour each for the way out, what moves and
## what breaks, and grey for the rest.

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const GantryCrane := preload("res://src/world/park/gantry_crane.gd")
const Heavy := preload("res://src/core/heavy.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")

const GROUP := "pipe_works"
## Rows that serve only the Warden's fight. They sink with it, so that the way out lies free. They are named here and not
## in the layout or the stage rows, because the baked ground hangs on those.
const WITH_WARDEN := ["return_wall"]

## Every row stands. `ground` answers the terrain height at (x, z).
signal built(rows: Array, ground: Callable)
## A ridden kicker gave way. `carried` is the ball's velocity as it left.
signal kicker_broke(id: String, carried: Vector3)
## A row gave way for good: nothing of it is solid any more. `seen`: somebody may be looking.
signal sank(id: String, seen: bool)

const IRON_NORMAL := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_normal.png")
const IRON_ROUGH := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_roughness.png")
const TINTS := {
	"plain": Color(0.42, 0.44, 0.47),
	"way_out": Color(0.10, 0.75, 0.70),
	"moves": Color(1.0, 0.72, 0.05),
	"breaks": Color(0.95, 0.20, 0.55),
}
const KINDS := ["channel", "kicker", "pipe", "board", "crane", "post", "prop", "runner"]
const BAND_M := 4.0
## Water drags a ball this close above the channel's surface. Under its floor it is dry.
const WET_M := 1.8
## The longest edge of a triangle left beside a hole.
const CUT_EDGE_M := 1.2
## A ball counts as in the channel this far along from the nearest frame, and this far past the floor's edge.
const ALONG_M := PipeSweep.STEP_M * 2.0
const BESIDE_M := 1.0
const PUSH_MPS2 := 14.0
## How fast water in a bend brings the ball's travel round to the channel's heading, per second.
const CARRY_RATE := 4.0
## After a driver has steered against the water it takes the ball round the bend again within this long.
const TAKES_BACK_S := 0.2
## A steering key held less than this is not a hand on the wheel.
const HAND := 0.15
## Past the edge of the water its push fades over this, about a ball's radius.
const SHORE_M := 0.8
const HOOK_R := 1.4
const HOOK_SOLID_R := 1.3
## The friction of what stands upright. A ball that meets a wall at a slant slides on along it; at full friction it stops.
const WALL_GRIP := 0.2
const RAIL_THICK_M := 0.2


class Kicker:
	var id := ""
	var scrap := 0
	var path: Array
	var shape: CollisionShape3D
	var mesh: MeshInstance3D
	var ridden := false
	var intact := true


## A channel's frames, and a box round every place in it: a ball outside is in no part of the channel.
class Way:
	var path: Array
	var bounds: AABB

	func _init(frames: Array) -> void:
		path = frames
		bounds = AABB(path[0].at, Vector3.ZERO)
		for f: PipeSweep.Frame in path:
			var wide := f.half + BESIDE_M
			var reach := f.forward.abs() * ALONG_M + f.right.abs() * wide \
				+ f.up.abs() * (PipeSweep.rise(f, wide) + WET_M)
			bounds = bounds.expand(f.at - reach).expand(f.at + reach)
		# Room for rounding, so that the box never decides.
		bounds = bounds.grow(0.1)

	## The frame where a ball touches the channel, or -1 when it is elsewhere, in the air or underneath.
	func place(ball: Vector3) -> int:
		if not bounds.has_point(ball):
			return -1
		var best := 0
		for i in path.size():
			if path[i].at.distance_squared_to(ball) < path[best].at.distance_squared_to(ball):
				best = i
		var near: PipeSweep.Frame = path[best]
		var rel := ball - near.at
		var across := rel.dot(near.right)
		if absf(rel.dot(near.forward)) > ALONG_M or absf(across) > near.half + BESIDE_M:
			return -1
		var height := rel.dot(near.up) - PipeSweep.rise(near, across)
		return best if height >= 0.0 and height <= WET_M else -1


class Flow:
	var way: Way
	var speed := 0.0
	var push := 0.0
	var carry := 0.0
	## While a boost lasts, the water goes on pushing up to this speed.
	var boost_speed := 0.0
	var boost_push := 0.0
	## On a surface without grip a brake holds next to nothing, so there the water lets go of a ball that brakes.
	var yields := false
	## Where the water lies at each frame of the path, as PipeSweep.lanes says. Empty: from wall to wall.
	var wet: Array[Vector4] = []
	## The first metres of a path that begins under its neighbour's end push nothing.
	var from_m := 0.0



var _flows: Array[Flow] = []
## How much of its swing round a bend the water has, 0 while the driver steers against it.
var _swing := 1.0
## A channel's hole that a breakable covers: its id -> [the whole surface's shape, the holed one's].
var _lids := {}
var _channels := {}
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
		"post": ["at", "from_y"],
		"prop": ["at", "model"],
		"runner": ["at", "radius", "tilt_deg"],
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
			"prop", "runner":
				var spot := Node3D.new()
				spot.name = String(row["id"])
				add_child(spot)
				spot.position = Vector3(row["at"][0], row["at"][1], row["at"][2])
				spot.rotation.y = deg_to_rad(float(row.get("yaw_deg", 0.0)))
				if row.has("solid"):
					var size := Vector3(row["solid"][0], row["solid"][1], row["solid"][2])
					_box(spot, Vector3.UP * size.y * 0.5, size, "plain", true)
					if row["kind"] == "runner":
						Heavy.mark(spot.get_child(-1) as Node3D, "metal", size.y, [])
			"crane":
				var crane := GantryCrane.new()
				crane.name = String(row["id"])
				add_child(crane)
				crane.setup(row, player, _box)
				_cranes[String(row["id"])] = crane
	ClearViewProps.mark(self)
	_rows = rows
	add_to_group(GROUP)
	built.emit(rows, ground)


## What it was built from, as `built` gives it.
func plan() -> Array:
	return [_rows, _ground]


func crane(id: String) -> Node3D:
	return _cranes.get(id)


## The breakables that still cover a hole in a channel.
func lids() -> Array:
	return _lids.keys()


## A lid gave way: the channel under it is open.
func open_lid(id: String) -> void:
	_lids[id][0].set_deferred("disabled", true)
	_lids[id][1].set_deferred("disabled", false)
	_lids.erase(id)


## Takes rows out of the ball's way for good. What is solid goes at once, and a ball on it falls by its own weight.
func sink(ids: Array, seen: bool) -> void:
	for id: String in ids:
		if not stands(id):
			continue
		var body := get_node(id) as StaticBody3D
		body.collision_layer = 0
		for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
			shape.set_deferred("disabled", true)
		body.queue_free()
		_channels.erase(id)
		sank.emit(id, seen)


func stands(id: String) -> bool:
	return has_node(id) and not get_node(id).is_queued_for_deletion()


## The ball it was built for.
func rider() -> Node3D:
	return _player


## The channel a ball at `ball` rolls in, or nothing.
func channel_under(ball: Vector3) -> String:
	for id: String in _channels:
		if _channels[id].place(ball) >= 0:
			return id
	return ""


func kicker_intact(id: String) -> bool:
	for k in _kickers:
		if k.id == id:
			return k.intact
	return false


func _ready() -> void:
	# After the ball has read its keys, so that a hand on them counts in the same step.
	process_physics_priority = 1


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var ball: Vector3 = _player.ball_position()
	_push_along(ball, _player.state.velocity, _player.state.boost_cooldown > 0.0, delta)
	for k in _kickers:
		if not k.intact:
			continue
		var on := _over(k.path, ball)
		if k.ridden and not on:
			_shatter(k, _player.state.velocity)
		k.ridden = on


## `grip` is the friction of a row's surface. A channel that turns a fast ball wants none: the ball's spin is still that
## of its old heading, and the grip that brings it round takes the difference out of its speed.
func _build_channel(row: Dictionary, paths: Dictionary) -> void:
	var path: Array[PipeSweep.Frame] = paths[row["id"]]
	var way := Way.new(path)
	_channels[String(row["id"])] = way
	var whole := PipeSweep.surface(path)
	var tris := whole
	for hole: Array in row.get("holes", []):
		tris = _cut(tris, hole)
	var tint := String(row.get("tint", "plain"))
	var body := _solid(String(row["id"]), _closed(tris, row, paths), tint)
	if row.has("grip"):
		body.physics_material_override = PhysicsMaterial.new()
		body.physics_material_override.friction = float(row["grip"])
	_build_rail(body, PipeSweep.rail(row, path))
	if row.has("skirt_to"):
		# With the grip of a floor, a ball pressed into the corner of two sides stays there whatever the keys say.
		var skirt := PipeSweep.skirt(path, float(row["skirt_to"]), row.get("closed_start", false), float(row.get("hem_to", -INF)))
		var sides := _solid(body.name + "_sides", skirt, tint)
		sides.physics_material_override = PhysicsMaterial.new()
		sides.physics_material_override.friction = WALL_GRIP
		sides.reparent(body, false)
	if row.has("lid"):
		# While the lid holds, the ball rolls on the uncut surface: the seam round a hole throws it.
		var under := _shape(_closed(whole, row, paths))
		body.add_child(under)
		var holed := body.get_child(0) as CollisionShape3D
		holed.disabled = true
		_lids[String(row["lid"])] = [under, holed]
	if float(row.get("flow_mps", 0.0)) > 0.0:
		var flow := Flow.new()
		flow.way = way
		flow.from_m = float(row.get("flow_from_m", 0.0))
		flow.speed = float(row["flow_mps"])
		flow.push = float(row.get("push", PUSH_MPS2))
		flow.carry = float(row.get("carry", 0.0))
		flow.yields = float(row.get("grip", 1.0)) <= 0.0
		flow.boost_speed = float(row.get("boost_mps", 0.0))
		flow.boost_push = float(row.get("boost_push", 0.0))
		if row.get("wet_only", false):
			flow.wet = PipeSweep.lanes(path, row.get("sheet", false))
		_flows.append(flow)
	if not row.get("stilts", false):
		return
	var legs := _legs_body(String(row["id"]))
	for bent in PipeSweep.bents(path, _ground):
		for k in [0, 2]:
			_leg(legs, bent[k], bent[k + 1])


## A rail has no friction, so a ball that meets it at a slant keeps all of its speed along it.
func _build_rail(channel: StaticBody3D, feet: PackedVector3Array) -> void:
	if feet.size() < 2:
		return
	var up := Vector3.UP * PipeSweep.RAIL_M
	var tris := []
	for i in feet.size() - 1:
		var out := (feet[i + 1] - feet[i]).cross(Vector3.UP).normalized() * RAIL_THICK_M * 0.5
		for face: Array in [[out, out + up], [-out, -out + up], [-out + up, out + up]]:
			var a := feet[i] + (face[0] as Vector3)
			var b := feet[i + 1] + (face[0] as Vector3)
			var c := feet[i + 1] + (face[1] as Vector3)
			var d := feet[i] + (face[1] as Vector3)
			tris.append_array([[a, b, c, float(i)], [a, c, d, float(i)]])
	var rail := _solid(channel.name + "_rail", tris, "plain")
	rail.physics_material_override = PhysicsMaterial.new()
	rail.physics_material_override.friction = 0.0
	rail.reparent(channel, false)


## A channel's surface as it meets its neighbours: less what lies inside a channel it merges with, plus
## its run-out and the bank behind its wall.
func _closed(tris: Array, row: Dictionary, paths: Dictionary) -> Array:
	var out := tris.duplicate()
	for other: String in row.get("merges", []):
		out = out.filter(func(t): return not PipeSweep.holds(paths[other], (t[0] + t[1] + t[2]) / 3.0))
	if row.has("hem_to"):
		out.append_array(PipeSweep.hem(paths[row["id"]], float(row["hem_to"])))
	out.append_array(PipeSweep.back(row, paths[row["id"]]))
	return out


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


## `passes`: the pipe hangs where balls come down, so they fly on through it. Its piers stay solid.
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


## A standing hook to swing round: a mast up to a ball the harpoon takes.
func _build_post(row: Dictionary) -> void:
	var at := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var foot := float(row["from_y"])
	var knob := StaticBody3D.new()
	knob.name = String(row["id"])
	knob.collision_layer = Augments.WORLD_MASK
	knob.collision_mask = 0
	knob.add_to_group(Augments.ANCHOR_GROUP)
	knob.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = HOOK_SOLID_R
	shape.shape = sphere
	knob.add_child(shape)
	var view := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = HOOK_SOLID_R
	mesh.height = HOOK_SOLID_R * 2.0
	view.mesh = mesh
	view.material_override = _material("moves")
	knob.add_child(view)
	GantryCrane.attach_grab(knob, HOOK_R)
	_box(knob, Vector3(0.0, (foot - at.y) * 0.5, 0.0), Vector3(0.6, at.y - foot, 0.6), "moves", false)
	add_child(knob)
	knob.position = at


static func _shape(tris: Array) -> CollisionShape3D:
	var faces := PackedVector3Array()
	for t: Array in tris:
		faces.append_array([t[0], t[1], t[2]])
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	return shape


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
	body.add_child(_shape(tris))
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
		if size.y > minf(size.x, size.z):
			body.physics_material_override = PhysicsMaterial.new()
			body.physics_material_override.friction = WALL_GRIP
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
		material.normal_enabled = true
		material.normal_texture = IRON_NORMAL
		material.roughness_texture = IRON_ROUGH
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE * 0.25
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if tint == "vertex":
			material.vertex_color_use_as_albedo = true
		else:
			material.albedo_color = TINTS[tint]
		_materials[tint] = material
	return _materials[tint]


## Water runs down a channel and pushes whatever sits in it, up to the water's own speed. It is a
## force and only ever adds: a ball already faster than the water keeps all of its speed. A row with
## `carry` also swings the ball round the channel's bends, but never against the driver's hand. A row
## with `wet_only` pushes where its water is drawn and leaves the ball alone on the dry plate beside
## it. In one without `grip` it does not push a ball that brakes. One channel at a time, so two that lap do not add up.
func _push_along(ball: Vector3, velocity: Vector3, boosting: bool, delta: float) -> void:
	_swing = move_toward(_swing, 1.0, delta / TAKES_BACK_S)
	for flow in _flows:
		var i := flow.way.place(ball)
		if i < 0:
			continue
		var near: PipeSweep.Frame = flow.way.path[i]
		if near.run < flow.from_m:
			continue
		var share := 1.0
		if not flow.wet.is_empty():
			var off := absf(PipeSweep.along_plate(near, (ball - near.at).dot(near.right)) - flow.wet[i].z)
			share = 1.0 - smoothstep(flow.wet[i].w, flow.wet[i].w + SHORE_M, off)
		var turn := _round_the_bend(velocity, near.forward, flow.carry)
		if _hand().dot(turn) < 0.0:
			_swing = 0.0
		var accel := turn * _swing
		var along := velocity.dot(near.forward)
		if flow.yields and _player.intent.brake_held:
			pass
		elif along < flow.speed:
			accel += near.forward * flow.push
		elif boosting and along < flow.boost_speed:
			accel += near.forward * flow.boost_push
		if accel * share == Vector3.ZERO:
			continue
		_player.add_external_accel(accel * share)
		return


## Which way the driver's steering keys pull, or nothing while none is held.
func _hand() -> Vector3:
	var aside: float = _player.intent.move.x
	return _player.drive_basis.x * aside if absf(aside) >= HAND else Vector3.ZERO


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
	kicker_broke.emit(k.id, carried)
	if _run != null and k.scrap > 0:
		var middle: PipeSweep.Frame = k.path[k.path.size() / 2]
		_run.add_scrap(k.scrap, middle.at)
