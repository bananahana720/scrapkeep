extends SceneTree

const T := preload("res://tests/support/t.gd")
const MadeParts := preload("res://src/build/made_parts.gd")
const Accretion := preload("res://src/build/accretion.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Parts := preload("res://src/build/parts.gd")

const BALL_TRIANGLES := 1500
const RACK_TRIANGLES := 4000
# The room one part has on a hand-built ball's ring, in metres, and how far its clamp may reach under the seat.
const ROOM := Vector3(0.37, 0.37, 0.30)
const CLAMP_M := 0.0221
const SLACK_M := 0.001

var _t := T.new("made_parts_test")


func _initialize() -> void:
	var racks := HookRacks.new()
	for id: String in MadeParts.MADE:
		_t.check("%s is a part of the game" % id, Parts.has(id))
		var ball := MadeParts.mesh(id, false)
		var rack := MadeParts.mesh(id, true)
		var piece := Accretion.piece(id)
		var room := AABB()
		var at_rest := AABB()
		var triangles := 0
		for view: MeshInstance3D in MadeParts.on_ball(id):
			var box := view.transform * view.mesh.get_aabb()
			room = box if view.name == MadeParts.BODY else room.merge(box)
			_check_skin("%s, %s," % [id, view.name], view.mesh)
			if view.visible:
				at_rest = box if view.name == MadeParts.BODY else at_rest.merge(box)
				triangles += view.mesh.get_faces().size() / 3
			var later := view.name == MadeParts.SPARK or String(view.name) in MadeParts.GROWTH
			_t.check("%s, %s, is there from the start only if it belongs there" % [id, view.name], view.visible != later)
			view.free()
		_t.check("%s keeps within its triangles on the ball" % id, triangles <= BALL_TRIANGLES, "%d of %d" % [triangles, BALL_TRIANGLES])
		_check_skin(id + " on the rack", rack)
		_t.check("%s keeps within its triangles on the rack" % id, rack.get_faces().size() / 3 <= RACK_TRIANGLES)
		var reach := (room.position.abs()).max(room.end.abs()) * 2.0
		_t.check("%s fits its seat with all its growth" % id, reach.x <= ROOM.x + SLACK_M and room.end.y <= ROOM.y + SLACK_M and reach.z <= ROOM.z + SLACK_M
			and room.position.y >= -CLAMP_M and room.position.y <= 0.0, str(room))
		_t.check("%s is the same object on the rack" % id, at_rest.position.distance_to(rack.get_aabb().position) < 0.02
			and at_rest.end.distance_to(rack.get_aabb().end) < 0.02, "%s, rack %s" % [at_rest, rack.get_aabb()])
		var worn := piece.get_node_or_null(MadeParts.BODY) as MeshInstance3D
		_t.check("the ball carries %s itself" % id, piece.name == "Part_" + id and worn != null and worn.visible and worn.mesh == ball)
		var moving := piece.get_node_or_null(MadeParts.MOVING if piece.has_node(MadeParts.MOVING) else MadeParts.SPARK) as MeshInstance3D
		_t.check("%s has a piece that can move about its own middle" % id, moving != null and moving.position.length() > 0.02
			and moving.mesh.get_aabb().grow(SLACK_M).has_point(Vector3(0, 0, moving.mesh.get_aabb().get_center().z)))
		piece.free()
		_t.check("the rack hangs %s itself" % id, racks.hung_mesh(id) == rack)
	racks.free()
	for i in MadeParts.MADE.size():
		for k in i:
			_t.check("%s and %s are two shapes" % [MadeParts.MADE[i], MadeParts.MADE[k]], not racks_alike(MadeParts.MADE[i], MadeParts.MADE[k]))
	quit(_t.verdict())


func racks_alike(one: String, other: String) -> bool:
	return HookRacks.PartShapes.look_of(one) == HookRacks.PartShapes.look_of(other)


func _check_skin(what: String, mesh: ArrayMesh) -> void:
	_t.check("%s is one drawing" % what, mesh.get_surface_count() == 1, "%d surfaces" % mesh.get_surface_count())
	_t.check("%s wears the shared metal and carries colour and picture places" % what, mesh.surface_get_material(0) == MadeParts.material()
		and MadeParts.material().has_meta(CraftBall.FITTED) and mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR and mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV)
