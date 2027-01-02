extends Node

# What each of the company adds to Camp once they are home. A row is a pilot's id and what they do
# to the yard; it is called on every walk in, with the hub, and must be safe to call again.
# Moss needs no row: the kettle has been on since before anyone came back.

const Kit := preload("res://src/world/camp_kit.gd")
const Layout := preload("res://src/world/camp_layout.gd")

const PROP_SCALE := 1.4
const ADDS := {
	"pylon_engineer": {"model": "res://assets/models/camp/people/seat_sable.glb", "at": Vector2(-19.5, -1.5), "yaw": 35.0},
	"runner_gunner": {"model": "res://assets/models/camp/people/seat_rivet.glb", "at": Vector2(-17.0, 2.5), "yaw": 12.0},
	"demolitions_caster": {"model": "res://assets/models/camp/people/seat_kest.glb", "at": Vector2(-23.0, -10.5), "yaw": 45.0},
	"tarn": {"model": "res://assets/models/camp/people/seat_tarn.glb", "at": Vector2(-8.0, -9.0), "yaw": -20.0},
	"tally": {"model": "res://assets/models/camp/people/seat_tally.glb", "at": Vector2(-32.0, 6.5), "yaw": 88.0},
	"remembered_cannon": {"model": "res://assets/models/camp/people/seat_cannon.glb", "at": Vector2(-9.5, 2.5), "yaw": 165.0},
	"line_splicer": {"model": "res://assets/models/camp/people/seat_patch.glb", "at": Vector2(-24.5, -21.0), "yaw": 140.0},
}

var hub


static func attach(to: Node) -> void:
	var company := new()
	company.name = "Company"
	company.hub = to
	var hub_root: Node = to.get("root")
	hub_root.add_child(company)
	var _walk_sig: int = Signal(to, "walk_entered").connect(company.settle)


func settle() -> void:
	for id: String in hub.crew_standing():
		if ADDS.has(id):
			_place_corner(hub, id)


static func _place_corner(to: Node, id: String) -> void:
	var node_name := "Company_" + id
	var hub_root: Node = to.get("root") if to != null else null
	if hub_root == null or hub_root.has_node(node_name):
		return
	var row: Dictionary = ADDS.get(id, {})
	var path := String(row.get("model", ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var model := scene.instantiate() as Node3D
	if model == null:
		return
	model.name = node_name
	_strip(model)
	Kit.dress(model)
	var at: Vector2 = row["at"]
	var xf := Layout.place(Vector3(at.x, float(to.call("plaza_top", at)), at.y), deg_to_rad(float(row["yaw"])))
	model.transform = xf.scaled_local(Vector3.ONE * PROP_SCALE)
	hub_root.add_child(model)


static func _strip(node: Node) -> void:
	for body: Node in node.find_children("*", "CollisionObject3D", true, false):
		body.free()
	for shape: Node in node.find_children("*", "CollisionShape3D", true, false):
		shape.free()
	for light: Node in node.find_children("*", "Light3D", true, false):
		light.free()
