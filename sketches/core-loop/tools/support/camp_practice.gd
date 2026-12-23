extends RefCounted

# The practice yard, its ring and the time trial are off Camp's map and their code is kept. This stands them on
# a floor of their own high over a real camp hub, so their rules are still held to.

const Sandbox := preload("res://src/world/camp_sandbox.gd")
const Ring := preload("res://src/world/camp_ring.gd")
const Trial := preload("res://src/world/camp_trial.gd")
const AT := Vector3(0.0, 140.0, 0.0)
const FLOOR_M := 160.0


static func stand(hub) -> Node:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(FLOOR_M, 4.0, FLOOR_M)
	shape.shape = slab
	floor_body.add_child(shape)
	hub.root.add_child(floor_body)
	floor_body.position = AT - Vector3.UP * 2.0
	hub.place_piece("camp_sandbox_yard", Transform3D(Basis.IDENTITY, AT))
	var entry: Vector3 = hub.to_local_point(hub.socket("camp_sandbox_yard", "entry").origin)
	var inward := (AT - entry).normalized()
	hub.place_piece("camp_call_box", Transform3D(Basis.IDENTITY, Vector3(entry.x, AT.y, entry.z) + inward * 5.0 + inward.cross(Vector3.UP) * 5.0))
	Sandbox.attach(hub)
	Ring.attach(hub)
	return hub.root.get_node("CampSandbox")


# On the floor that stand() laid.
static func stand_trial(hub) -> Node:
	for stem: String in [Trial.TRACK, Trial.ARCH]:
		hub.place_piece(stem, Transform3D(Basis.IDENTITY, AT + Vector3(0.0, 0.0, 60.0)))
	Trial.attach(hub)
	return hub.root.get_node("CampTrial")
