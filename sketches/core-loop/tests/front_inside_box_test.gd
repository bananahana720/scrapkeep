extends SceneTree

# Where a ball has to be for a front to open from behind, for every kind of front, in every housing
# and in none. Beside the front, on the roof, behind the back wall, against or past the outer face:
# shut. Against the inner face: open, unless there is no closed room behind the front.

const T := preload("res://tests/support/t.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")

const R := 0.92

var _t := T.new("front_inside_box_test")


func _initialize() -> void:
	_run.call_deferred()


func _make_wall(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


func _run() -> void:
	var tried := {}
	var homes: Array = [""]
	homes.append_array(SecretFronts.HOUSINGS.keys())
	for id: String in SecretFronts.FRONTS:
		for home: String in homes:
			var spec := {"front": id}
			if home != "":
				spec["housing"] = home
			var info := SecretFronts.from_spec(spec)
			if info.is_empty():
				continue
			tried[id] = true
			var shut: bool = home != "" or bool((SecretFronts.FRONTS[id] as Dictionary).get("back_wall", true))
			await _rows("%s in %s" % [id, home if home != "" else "its own room"], info, shut)
			if home == "":
				info["workshop"] = true
				await _rows("%s, a workshop" % id, info, false)
	_t.eq("every kind of front was tried", tried.size(), SecretFronts.FRONTS.size())
	quit(_t.verdict())


func _rows(name: String, info: Dictionary, shut: bool) -> void:
	var room := Node3D.new()
	root.add_child(room)
	var state := SecretFronts.build(room, info, Callable(self, "_make_wall"))
	var sz: Vector3 = state["size"]
	var sink := float(state["sink"])
	var half := sz.z * 0.5
	var side := sz.x * 0.5 + R
	var floor_y := -sink + R
	var roof_y := sz.y - sink + R
	var back := -absf((state["board_pos"] as Vector3).z) - 0.63 - R
	var near := -half - 0.9
	# [what, where, speed towards the outer face]
	var rows := [
		["along the left side wall", Vector3(-side, floor_y, near), 0.0],
		["along the right side wall", Vector3(side, floor_y, near), 6.0],
		["on the roof, just behind the front", Vector3(0.0, roof_y, near), 0.0],
		["rolling over the roof", Vector3(0.0, roof_y, -2.0), 20.0],
		["over the roof's front edge", Vector3(0.0, roof_y, -half), 0.0],
		["along the back wall", Vector3(0.0, floor_y, back), 0.0],
		["under the floor", Vector3(0.0, -sink - 1.5, near), 0.0],
		["slowly against the outer face", Vector3(0.0, floor_y, half + R), -7.0],
		["resting against the outer face", Vector3(0.0, floor_y, half + R), 0.0],
		["past the front's corner at 40 m/s", Vector3(side, floor_y, half + R), 0.0],
		["down the side past the corner at 40 m/s", Vector3(side, floor_y, near), -40.0],
		["up the side past the corner at 40 m/s", Vector3(-side, floor_y, near), 40.0],
	]
	for row: Array in rows:
		_t.check("%s: shut to a ball %s" % [name, row[0]], not SecretFronts.opens_from_inside(state, row[1], row[2]),
			"at %s" % row[1])
	for x: float in [0.0, sz.x * 0.5 - R]:
		_t.check("%s: a ball against the inner face %s" % [name, "opens it" if shut else "finds no room to be shut in"],
			SecretFronts.opens_from_inside(state, Vector3(x, floor_y, -half - 1.0), 0.0) == shut)
	_t.check("%s: not for a ball rolling away from it" % name,
		not SecretFronts.opens_from_inside(state, Vector3(0.0, floor_y, -half - 1.0), -3.0))
	room.queue_free()
	await process_frame
