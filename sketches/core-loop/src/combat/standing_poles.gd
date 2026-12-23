extends Node3D

const Augments := preload("res://src/movement/augments.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

# Sable's poles that stay. They stand where they were thrown or launched from, carry a line like
# a park anchor, and the newest three live until the park is left.
const CAP := 3
const YARD_CAP := 6
const REACH := 34.0
# How far ahead a pole lands: time to see it and hook it, whatever the speed.
const AHEAD_S := 0.8
const AHEAD_MIN := 20.0
const AHEAD_MAX := 36.0
const DROP_DEPTH := 60.0
const NEAREST := 4.0
# Short, so two quick throws are two poles.
const REST := 0.2
const HEIGHT := 5.0
const TALLEST := 40.0
# A pole reaches this far above the ball that threw it, so its line always leads up.
const ABOVE_BALL := 4.0
const HIDE_WITHIN := 6.0
const SHOW_PAST := 8.0
const WALL_OUT := Augments.MOUNT_OFFSET
const GRAB_RADIUS := 0.8
const RISE_S := 0.14
const GROUND_Y := Augments.WALKABLE_Y


class Pole:
	extends StaticBody3D
	var serial := 0
	var age := 0.0
	var out := Vector3.UP
	var length := 0.0
	var ring: MeshInstance3D
	var gap: MeshInstance3D

	func anchor_point(_hit: Vector3, _from := Vector3.ZERO) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return Vector3.ZERO

	func is_dead() -> bool:
		return is_queued_for_deletion()

	func staggered() -> bool:
		return false


var ctx
var nodes: Array[Pole] = []
var thrown := 0
var _rest := 0.0
var _serial := 0
var _body_mesh: ArrayMesh
var _ring_mesh: ArrayMesh
var _post_material: Material


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "StandingPoles"
	_post_material = PropMeshes.salvage_wear_material(Palette.COPPER, Palette.BRASS.lightened(0.18), Palette.ARC, 0.56, 0.48, 1.35, "sable_stake", 1.2)
	_body_mesh = _dressed(PropMeshes.sable_stake_body(), _post_material)
	_ring_mesh = _dressed(PropMeshes.sable_stake_ring(), Palette.unshaded(Palette.ARC))
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): fold())
	ctx.events.stage_content_cleared.connect(func(_reason: String): fold())
	ctx.events.player_died.connect(fold)
	ctx.events.run_started.connect(func(_class_id: String): fold())
	ctx.events.run_ended.connect(func(_won: bool): fold())


func _dressed(base: ArrayMesh, material: Material) -> ArrayMesh:
	var mesh: ArrayMesh = base.duplicate()
	mesh.surface_set_material(0, material)
	return mesh


func fold() -> void:
	for pole in nodes.duplicate():
		_remove(pole)
	_rest = 0.0


# All of them are spent at once, except one the ball hangs on.
func use_up() -> void:
	var held := _held()
	for pole in nodes.duplicate():
		if pole != held:
			_remove(pole)
	_mark_oldest()


func step(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	for pole in nodes:
		if pole.age < RISE_S:
			pole.age += delta
			var up := clampf(pole.age / RISE_S, 0.05, 1.0)
			pole.scale = Vector3.ONE * up
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		for pole in nodes:
			var foot: Vector3 = pole.global_position - pole.global_basis.y.normalized() * pole.length
			var near := Geometry3D.get_closest_point_to_segment(camera.global_position, pole.global_position, foot)
			pole.visible = near.distance_to(camera.global_position) > (HIDE_WITHIN if pole.visible else SHOW_PAST)


# Throws a pole along the aim. It stands in the first wall within reach, else on the floor ahead,
# as tall as the ball is high. Returns the pole, or null when there is nothing to stand in.
func can_throw(from: Vector3, aim: Vector3, speed := 0.0) -> bool:
	return not _spot(from, aim, speed).is_empty()


func _spot(from: Vector3, aim: Vector3, speed: float) -> Dictionary:
	if _rest > 0.0 or aim.length_squared() < 0.0001:
		return {}
	return landing(from, aim.normalized(), clampf(speed * AHEAD_S, AHEAD_MIN, AHEAD_MAX))


func throw(from: Vector3, aim: Vector3, speed := 0.0) -> Pole:
	var spot := _spot(from, aim, speed)
	if spot.is_empty():
		return null
	_rest = REST
	thrown += 1
	return stand(spot["point"], spot["normal"], from.y + ABOVE_BALL - spot["point"].y)


func landing(from: Vector3, dir: Vector3, ahead := AHEAD_MIN) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var hit := _ray(space, from, from + dir * REACH)
	if not hit.is_empty() and from.distance_to(hit["position"]) >= (ahead if hit["normal"].y > GROUND_Y else NEAREST):
		return {"point": hit["position"], "normal": hit["normal"]}
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return {}
	var over := from + flat.normalized() * ahead
	var wall := _ray(space, from, over)
	if not wall.is_empty():
		if from.distance_to(wall["position"]) < NEAREST:
			return {}
		return {"point": wall["position"], "normal": wall["normal"]}
	var floor_hit := _ray(space, over, over + Vector3.DOWN * DROP_DEPTH)
	return {} if floor_hit.is_empty() else {"point": floor_hit["position"], "normal": floor_hit["normal"]}


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Augments.WORLD_MASK))


func stand(face: Vector3, normal: Vector3, height := HEIGHT) -> Pole:
	while nodes.size() >= cap():
		_remove(_oldest_free())
	var out := normal.normalized()
	var along := Vector3.UP if out.y > GROUND_Y else out
	var length := clampf(height, HEIGHT, TALLEST) if out.y > GROUND_Y else WALL_OUT
	var pole := Pole.new()
	pole.out = out
	pole.length = length
	_serial += 1
	pole.serial = _serial
	pole.name = "Pole%d" % _serial
	# The handle layer lets the hook's aim help find it; nothing that rolls or shoots reads either.
	pole.collision_layer = Augments.STAKE_MASK | Augments.GRAPPLE_HANDLE_MASK
	pole.collision_mask = 0
	for group in [Augments.STAKE_GROUP, Augments.ANCHOR_GROUP, Augments.WORLD_ANCHOR_GROUP]:
		pole.add_to_group(group)
	var grab := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = GRAB_RADIUS
	capsule.height = length + GRAB_RADIUS
	grab.shape = capsule
	grab.position = Vector3.DOWN * length * 0.5
	pole.add_child(grab)
	_dress(pole, length)
	add_child(pole)
	pole.global_transform = Transform3D(_upright(along), face + along * length)
	nodes.append(pole)
	_mark_oldest()
	return pole


func _dress(pole: Pole, length: float) -> void:
	var shaft := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.09
	tube.bottom_radius = 0.15
	tube.height = length
	tube.radial_segments = 10
	tube.material = _post_material
	shaft.mesh = tube
	shaft.position = Vector3.DOWN * length * 0.5
	pole.add_child(shaft)
	var head := MeshInstance3D.new()
	head.mesh = _body_mesh
	head.scale = Vector3.ONE * 1.5
	pole.add_child(head)
	pole.ring = MeshInstance3D.new()
	pole.ring.mesh = _ring_mesh
	pole.ring.scale = Vector3.ONE * 2.2
	pole.ring.position = Vector3.DOWN * 0.3
	pole.add_child(pole.ring)
	pole.gap = MeshInstance3D.new()
	pole.gap.mesh = _ring_mesh
	pole.gap.scale = Vector3.ONE * 1.5
	pole.gap.position = Vector3.DOWN * 1.1
	pole.add_child(pole.gap)


# The next pole to go wears one ring, the others two, so the count reads without colour.
func _mark_oldest() -> void:
	var oldest: Pole = _oldest_free() if nodes.size() >= cap() else null
	for pole in nodes:
		pole.gap.visible = pole != oldest


func _held() -> Node3D:
	var kit = ctx.player.kit
	return kit.anchor_body if kit.hooked and is_instance_valid(kit.anchor_body) else null


func _oldest_free() -> Pole:
	var held := _held()
	for pole in nodes:
		if pole != held:
			return pole
	return nodes[0]


func _yard() -> bool:
	return ctx.player.tree.knob("yard_poles")


func cap() -> int:
	return YARD_CAP if _yard() else CAP


# Poles still on the rack. With the whole yard for poles none are carried.
func left() -> int:
	return 0 if _yard() else maxi(0, CAP - nodes.size())


func owns(body) -> bool:
	return is_instance_valid(body) and body is Pole and nodes.has(body)


func _remove(pole: Pole) -> void:
	nodes.erase(pole)
	pole.collision_layer = 0
	pole.queue_free()


static func _upright(up: Vector3) -> Basis:
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(side, up, side.cross(up)).orthonormalized()
