extends Node3D

const Augments := preload("res://src/movement/augments.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Kit := preload("res://src/world/camp_kit.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const Dressing := preload("res://src/world/kit_dressing.gd")
const SalvageMesh := preload("res://src/world/camp_salvage_mesh.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

# The thing somebody in Camp wishes for, on its post in a park. Touch the post or hook it, and the thing comes
# loose and rides behind the ball for the rest of the run. A run that is won brings it home, after one that is lost
# it is back on its post.

const POST_M := 2.7
const ARM_M := 0.75
# How far under the top of the post the thing hangs.
const DROP_M := 0.25
# In a park the post stands taller than in Camp, clear above the ball, and the thing sways on it.
const TALL := 1.6
const SWAY := 0.16
const SWAY_HZ := 0.45
# On its post it is larger than on the ball, so that it can be told from afar.
const ROOM := Vector3(1.0, 1.1, 1.0)
# One that sits on a bare pole has the open air round it, and slips over the pole's end.
const ROOM_ON_TOP := Vector3(1.3, 1.6, 1.3)
const SLIP_M := 0.2
# The wind turns it: radians a second, and how much that comes and goes.
const BREEZE := 1.7
const GUST := 0.9
const TOUCH_M := 2.1
const TOUCH_HIGH_M := 5.0
const HOOK_M := 2.2
const BITE_M := 1.0
const FALL_S := 0.45
# The star of light on polished metal, so that it is found from afar.
const FLASH := Color("ffc58a")
const FLASH_M := 1.5
const GLINT_S := 2.2
const GLINT_SHARP := 10.0
# The bright edge round such a thing, so that it stands out of the ground behind it between two glints as well.
const EDGE := Color("ffe2a8")
const EDGE_M := 0.035
# What is left of it when nothing moves: a still gleam.
const GLEAM := 0.3
# A seat on its pole is tipped towards the road, so that whoever comes along looks into its pan, and it nods on its spring.
const LEAN := 0.68
const NOD := 0.10
const NOD_HZ := 0.55
const SPIKE_M := 0.14
# In Camp a seat lies on the end of a sprung iron arm: where the arm turns, how long it is, and how steep it stands with
# nobody on the seat and with somebody.
const HINGE := Vector3(0.0, 0.2, 0.74)
const LEAF_M := 0.82
const LIGHT := 0.4
const LADEN := 0.18
# How far above its foot one sits on it, as tools/blender/camp/tractor_seat.py makes it.
const SIT_M := 0.27
const PLATE_M := 0.03

static var _edges := {}

var ctx
var _id := ""
var _map := ""
var _stand: Node3D
var _bite: StaticBody3D
var _star: MeshInstance3D
var _at_middle := Vector3.ZERO
var _clock := 0.0
var _left := Vector3.INF


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "WishThing"
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): _enter())
	ctx.events.grapple_fired.connect(_on_hooked)
	ctx.events.run_ended.connect(func(won: bool): Wishes.run_over(ctx, won))


# A post with an arm and a hook at its end, foot at `at`, or a bare pole for what sits on top.
static func post(parent: Node3D, at: Transform3D, id: String, pole := POST_M) -> Node3D:
	var kit := Kit.new()
	if stands(id):
		kit.rod(Vector3.ZERO, Vector3.UP * pole, 0.125, "timber", 10, 0.09)
		kit.rod(Vector3.UP * (pole - 0.42), Vector3.UP * (pole - 0.30), 0.112, "iron")
		if is_seat(id):
			_brace(kit, pole)
		else:
			kit.rod(Vector3.UP * pole, Vector3.UP * (pole + SPIKE_M), 0.045, "worn")
		var bare := kit.finish(parent, "WishPost", at)
		bare.set_meta("pole", pole)
		return bare
	kit.rod(Vector3.ZERO, Vector3.UP * pole, 0.07, "timber")
	kit.rod(Vector3(0.0, pole - 0.12, 0.0), Vector3(ARM_M, pole - 0.12, 0.0), 0.035, "iron")
	kit.rod(Vector3(0.0, pole - 0.62, 0.0), Vector3(ARM_M * 0.62, pole - 0.14, 0.0), 0.025, "iron")
	kit.rod(Vector3(ARM_M, pole - 0.1, 0.0), Vector3(ARM_M, pole - DROP_M, 0.0), 0.02, "iron")
	var armed := kit.finish(parent, "WishPost", at)
	armed.set_meta("pole", pole)
	return armed


# What somebody did to make a seat stay up there: three struts at the pole's foot, and an iron strap round them.
static func _brace(kit, pole: float) -> void:
	for k in 3:
		var out := Vector3(sin(k * TAU / 3.0 + 0.4), 0.0, cos(k * TAU / 3.0 + 0.4))
		kit.bar(out * 0.62 - Vector3.UP * 0.05, out * 0.05 + Vector3.UP * 0.85, 0.11, 0.07, "plank")
	kit.rod(Vector3.UP * 0.74, Vector3.UP * 0.84, 0.135, "iron")


# The arm for a seat, its foot behind, and an empty bolt plate at its end.
static func arm(parent: Node3D, at: Transform3D) -> Node3D:
	var foot := Kit.new()
	foot.box(Vector3(0.42, 0.05, 0.36), Transform3D(Basis.IDENTITY, Vector3(HINGE.x, 0.025, HINGE.z)), "plate")
	for side: float in [-1.0, 1.0]:
		foot.bar(Vector3(side * 0.09, 0.0, HINGE.z), Vector3(side * 0.09, HINGE.y + 0.06, HINGE.z), 0.03, 0.12, "iron")
		foot.rod(Vector3(side * 0.15, 0.04, HINGE.z), Vector3(side * 0.15, 0.09, HINGE.z), 0.03, "worn", 6)
	foot.rod(HINGE - Vector3.RIGHT * 0.14, HINGE + Vector3.RIGHT * 0.14, 0.035, "worn", 8)
	var stand := foot.finish(parent, "WishPost", at)
	var leaf := Kit.new()
	var last := Vector3.ZERO
	for k in range(1, 7):
		var t := k / 6.0
		var next := Vector3(0.0, -0.09 * sin(t * PI), -LEAF_M * t)
		leaf.bar(last, next, 0.17, 0.034, "worn")
		if k < 5:
			leaf.bar(last - Vector3.UP * 0.036, next - Vector3.UP * 0.036, 0.15, 0.030, "iron")
		if k < 3:
			leaf.bar(last - Vector3.UP * 0.070, next - Vector3.UP * 0.070, 0.13, 0.028, "plate")
		last = next
	leaf.rod(last, last + Vector3.UP * PLATE_M, 0.13, "worn", 12)
	leaf.finish(stand, "Leaf", Transform3D(Basis.IDENTITY, HINGE))
	give(stand, 0.0)
	return stand


# Lets the arm sink under a weight, 0 not at all and 1 as far as it goes, with the seat on it if there is one. Says where
# one sits on it, seen from the foot.
static func give(stand: Node3D, much: float) -> Vector3:
	var steep := lerpf(LIGHT, LADEN, much)
	(stand.get_node("Leaf") as Node3D).rotation.x = steep
	var end := HINGE + Vector3(0.0, sin(steep), -cos(steep)) * LEAF_M + Vector3.UP * PLATE_M
	var thing := stand.get_node_or_null("Thing") as Node3D
	if thing == null:
		return end
	# Its file has the foot at the origin, and looks along +Z like every model.
	var model := thing.get_child(0) as Node3D
	thing.basis = Basis(Vector3.UP, PI)
	thing.position = end - thing.basis * model.position
	return thing.transform * model.transform * Vector3(0.0, SIT_M, 0.0)


# Whether somebody sits on it in Camp.
static func is_seat(id: String) -> bool:
	return Wishes.row(id).get("does", "") == "sit"


static func stands(id: String) -> bool:
	return bool(Wishes.row(id).get("stands", false))


# A cap with a blade turns in the wind on its pole. What only stands there does not.
static func turns(id: String) -> bool:
	return stands(id) and Wishes.row(id).get("does", "") == "spin"


static func breeze(clock: float) -> float:
	return BREEZE + GUST * sin(clock * 0.8) * sin(clock * 0.31 + 1.0)


# The thing of a wish, hung from its top at the origin and no larger than `room`, with nothing in it that the ball or
# the hook could touch. Null when there is no such file.
static func view(id: String, room: Vector3, clean := false, on_ball := false) -> Node3D:
	var path := String(Wishes.row(id).get("model", ""))
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null:
		push_warning("wish %s: no model at '%s'" % [id, path])
		return null
	var model := scene.instantiate() as Node3D
	_disarm(model)
	Kit.dress(model, clean, on_ball)
	var coat := String(Wishes.row(id).get("coat", ""))
	if coat != "" and Kit.MATERIALS.has(coat):
		var dressed: Material = Kit.carried(coat) if on_ball else Kit.polished(coat) if clean else Kit.material(coat)
		for mesh_view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for i in mesh_view.mesh.get_surface_count():
				if mesh_view.get_surface_override_material(i) == null:
					mesh_view.set_surface_override_material(i, dressed)
	var box := AABB()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var at := Transform3D.IDENTITY
		var up: Node = mesh
		while up != model:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		var part: AABB = at * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	var size := box.size.max(Vector3.ONE * 0.001)
	var scaled := minf(room.x / size.x, minf(room.y / size.y, room.z / size.z))
	var top := Vector3(box.get_center().x, box.end.y, box.get_center().z)
	model.transform = Transform3D(Basis.from_scale(Vector3.ONE * scaled), -top * scaled)
	var holder := Node3D.new()
	holder.name = "Thing"
	holder.set_meta("high", box.size.y * scaled)
	holder.add_child(model)
	return holder


static func _disarm(model: Node3D) -> void:
	var solid: Array = model.find_children("*", "CollisionObject3D", true, false)
	if model is CollisionObject3D:
		solid.append(model)
	for body: CollisionObject3D in solid:
		body.collision_layer = 0
		body.collision_mask = 0
		for shape in body.get_children().filter(func(child): return child is CollisionShape3D or child is CollisionPolygon3D):
			shape.free()


# Puts the thing on a post made above. `clean`: somebody has rubbed its metal bright.
static func hang(on: Node3D, id: String, clean := false) -> Node3D:
	if on.has_node("Leaf"):
		var seat := view(id, ROOM, clean)
		if seat != null:
			on.add_child(seat)
			give(on, 0.0)
		return seat
	var thing := view(id, ROOM_ON_TOP if stands(id) else ROOM, clean)
	if thing != null:
		thing.position = Vector3.UP * (float(on.get_meta("pole")) - SLIP_M + float(thing.get_meta("high"))) if stands(id) else Vector3(ARM_M, float(on.get_meta("pole")) - DROP_M, 0.0)
		if is_seat(id):
			nod(on, thing, id, 0.0)
		on.add_child(thing)
		if glints(id):
			add_edge(thing)
	return thing


# Tips a seat on its pole, the foot of its spring staying where it is.
static func nod(on: Node3D, thing: Node3D, id: String, clock: float) -> void:
	thing.basis = Basis(Vector3.UP, deg_to_rad(float(Wishes.row(id).get("face", 0.0)))) * Basis(Vector3.RIGHT, LEAN + NOD * sin(clock * TAU * NOD_HZ) * sin(clock * 0.31 + 1.0))
	thing.position = Vector3.UP * float(on.get_meta("pole")) - thing.basis * (thing.get_child(0) as Node3D).position


# A point of a thing, so far down from its top.
static func _down(thing: Node3D, part: float) -> Vector3:
	return thing.transform * (Vector3.DOWN * float(thing.get_meta("high")) * part)


# The same shape a little larger, seen only where it stands out behind the thing.
static func add_edge(thing: Node3D) -> void:
	# The edge grows in the file's own metres, and the thing was drawn to fit.
	var grown := snappedf(EDGE_M / maxf((thing.get_child(0) as Node3D).scale.x, 0.01), 0.005)
	if not _edges.has(grown):
		var edge := SalvageMesh.paint(true)
		edge.albedo_color = EDGE
		edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		edge.vertex_color_use_as_albedo = false
		edge.cull_mode = BaseMaterial3D.CULL_FRONT
		edge.grow = true
		edge.grow_amount = grown
		_edges[grown] = edge
	for mesh: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = _edges[grown]


static func reset_for_tests() -> void:
	_edges = {}


# Four thin points, full in the middle and gone at their ends.
static func add_flash(post: Node3D) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var tip := Vector3(cos(k * PI / 4.0), sin(k * PI / 4.0), 0.0) * (FLASH_M if k % 2 == 0 else FLASH_M * 0.16)
		var next := Vector3(cos((k + 1) * PI / 4.0), sin((k + 1) * PI / 4.0), 0.0) * (FLASH_M if k % 2 == 1 else FLASH_M * 0.16)
		for corner: Array in [[Vector3.ZERO, 1.0], [next, 0.0], [tip, 0.0]]:
			tool.set_color(Color(FLASH, corner[1]))
			tool.add_vertex(corner[0])
	var look := SalvageMesh.paint(true)
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	look.disable_fog = true
	var star := MeshInstance3D.new()
	star.name = "Flash"
	star.mesh = tool.commit()
	star.material_override = look
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star.visible = false
	post.add_child(star)
	return star


# Puts the star before the thing, on the side the lens is on, and makes it so bright: 0 to 1.
static func shine(star: MeshInstance3D, thing: Node3D, bright: float) -> void:
	var lens := star.get_viewport().get_camera_3d()
	star.visible = lens != null and bright > 0.02
	if not star.visible:
		return
	var way: Vector3 = (star.get_parent() as Node3D).global_transform.affine_inverse() * lens.global_position - thing.position
	way.y = 0.0
	star.position = _down(thing, 0.42) + way.normalized() * 0.75
	star.scale = Vector3.ONE * bright


# A hanging thing of polished metal catches the light each time it swings round.
static func glint(clock: float, still: bool) -> float:
	return FlashGuard.info(GLEAM if still else pow(maxf(cos(clock * TAU / GLINT_S), 0.0), GLINT_SHARP))


static func glints(id: String) -> bool:
	return bool(Wishes.row(id).get("glints", false))


# Where it can be taken now, or nothing.
func waits_at() -> Variant:
	return _stand.global_position if _id != "" and is_instance_valid(_stand) else null


# From where the ball took the thing just now, asked once; INF when it was not taken but only came back with the run.
func left_from() -> Vector3:
	var from := _left
	_left = Vector3.INF
	return from


# The middle of the thing on its post, where the hook takes it.
func hook_at() -> Vector3:
	return _stand.to_global(_at_middle)


func _clear() -> void:
	_id = ""
	for part: Node in [_bite, _stand]:
		if is_instance_valid(part):
			if part.get_parent() == self:
				remove_child(part)
			part.queue_free()
	_bite = null
	_stand = null
	_star = null


func refresh() -> void:
	_enter()


func _enter() -> void:
	_clear()
	_left = Vector3.INF
	var map = ctx.terrain.map()
	_map = String(map.park.get("map", "")) if "park" in map and map.park is Dictionary else ""
	# What rides on the ball already has left its post bare.
	var gone := Wishes.carried(ctx.run)
	var id := gone if gone != "" else String(Wishes.today(ctx).get("id", ""))
	var row := Wishes.row(id)
	if _map == "" or row.get("map", "") != _map:
		return
	var at: Vector3 = ctx.terrain.drop_point(row.at.x, row.at.y, 0.0)
	_stand = post(self, Transform3D(Basis.from_scale(Vector3.ONE * TALL), at), id, float(row.get("post", POST_M)))
	if gone != "":
		return
	var thing := hang(_stand, id)
	if thing == null:
		_stand.queue_free()
		return
	_at_middle = _down(thing, 0.5)
	_add_bite()
	_star = add_flash(_stand) if glints(id) else null
	_id = id


func _add_bite() -> void:
	_bite = Dressing.Bite.new()
	_bite.name = "Bite"
	_bite.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	_bite.collision_mask = 0
	_bite.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	_bite.add_to_group(Augments.ANCHOR_GROUP)
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = BITE_M
	_bite.add_child(shape)
	add_child(_bite)
	_bite.global_position = hook_at()


func _process(delta: float) -> void:
	if _id == "":
		return
	_clock += delta
	var thing := _stand.get_node("Thing") as Node3D
	if _star != null:
		shine(_star, thing, glint(_clock, MotionPrefs.reduced_motion))
	if MotionPrefs.reduced_motion:
		return
	if is_seat(_id):
		nod(_stand, thing, _id, _clock)
		return
	if stands(_id):
		if turns(_id):
			thing.rotate_y(breeze(_clock) * delta)
		return
	thing.rotation = Vector3(SWAY * 0.6 * sin(_clock * TAU * SWAY_HZ * 0.7), 0.0, SWAY * sin(_clock * TAU * SWAY_HZ))


func _physics_process(_delta: float) -> void:
	if ctx == null or not ctx.flow.in_stage():
		return
	if _id == "":
		_drop_bite()
		return
	# A run that goes on gets back what the ball carried only once the park stands.
	if Wishes.carried(ctx.run) != "":
		_bare()
		return
	var ball: Vector3 = ctx.player.shown_position()
	var off := ball - _stand.global_position
	if Vector2(off.x, off.z).length() < TOUCH_M and off.y > -1.0 and off.y < TOUCH_HIGH_M:
		_take()
		_knock_over(ctx.player.state.velocity)


func _on_hooked(anchor: Vector3) -> void:
	if _id != "" and anchor.distance_to(hook_at()) < HOOK_M:
		_take()


# An empty post is nothing to hook. A rope that hangs on it stays until the ball lets go.
func _drop_bite() -> void:
	if is_instance_valid(_bite) and not (ctx.player.kit.hooked and ctx.player.kit.anchor_body == _bite):
		_bite.queue_free()
		_bite = null


func _take() -> void:
	Wishes.carry(ctx.run, _id, _map)
	var at: Vector3 = _stand.global_position
	_left = hook_at()
	_bare()
	var audio = ctx.root.audio() if ctx.root != null and ctx.root.has_method("audio") else null
	if audio != null:
		audio.play_at("bay_bell", at, 0.0, 1.0, "SFX", "ride_cable_clink")


# The thing is off its post, and the post stays.
func _bare() -> void:
	_id = ""
	_stand.get_node("Thing").queue_free()
	if _star != null:
		_star.queue_free()
		_star = null


# The post gives way, never the ball.
func _knock_over(way: Vector3) -> void:
	var flat := Vector3(way.x, 0.0, way.z)
	var axis := Vector3.UP.cross(flat.normalized() if flat.length() > 0.5 else Vector3.FORWARD)
	var start := _stand.basis
	var stand := _stand
	create_tween().tween_method(func(turn: float):
		if is_instance_valid(stand):
			stand.basis = Basis(axis, turn) * start, 0.0, PI * 0.47, FALL_S).set_ease(Tween.EASE_IN)
