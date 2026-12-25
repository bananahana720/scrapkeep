extends RefCounted

# What stands when the ball runs into it because it is too heavy. The mark on its body says what it is made of and what is
# drawn of it, so that one place answers for all of them (heavy_knock.gd).

const META := "heavy"


# stuff: metal, wood or rock. tall: its height in metres, `top` of them over the body's own middle. drawn: the nodes that
# give under a blow. later: a faster or heavier ball would break it.
static func mark(body: Node3D, stuff: String, tall: float, drawn: Array[Node3D], later := false, top := -1.0) -> void:
	body.set_meta(META, {"stuff": stuff, "tall": tall, "top": top if top >= 0.0 else tall * 0.5, "drawn": drawn, "later": later})


# A picture that is made after the body.
static func draw(body: Node3D, node: Node3D) -> void:
	if body.has_meta(META):
		(body.get_meta(META)["drawn"] as Array[Node3D]).append(node)


static func of(body: Node) -> Dictionary:
	return body.get_meta(META) if body != null and body.has_meta(META) else {}


# What hangs under a body to be seen.
static func views(body: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child: Node in body.get_children():
		if child is Node3D and not child is CollisionShape3D and not child is CollisionObject3D:
			out.append(child)
	return out
