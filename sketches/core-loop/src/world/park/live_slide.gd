extends Node3D

# A curved slide whose surface moves (park file `hall_rows`, `live_slide`), for a ball that falls onto it: `at` is the
# middle of its high edge, `heading_deg` the way it runs (0 is +z, positive turns toward -x), and the face bends from
# `steep_deg` to `flat_deg` round a drum of `radius_m`, ending on the floor. The surface travels down it at `speed_mps`
# with `grip`, slantwise by `carry_deg` as slanted rollers carry a crate; a ball is moved by touching it and by nothing
# else. Below the face it is solid, and its upright sides travel back towards the high edge at `side_mps` with
# `side_grip`, so a ball that drives into one goes round behind.
#
# Its `curb` is a low upright face on the floor beyond, moving too: from `at` it runs the way the slide does, then bends
# toward -x round `radius_m` for `turn_deg`, so a ball that lands long is turned instead of stopped.

const STEP_DEG := 2.0
const CURB_LEAD_M := 14.0
const ACROSS_STEPS := 6

var _strips: Array[Dictionary] = []


func build(row: Dictionary) -> void:
	var radius := float(row.radius_m)
	var steep := deg_to_rad(float(row.steep_deg))
	var flat := deg_to_rad(float(row.flat_deg))
	var ahead := Vector3.BACK.rotated(Vector3.UP, -deg_to_rad(float(row.heading_deg)))
	var side := ahead.cross(Vector3.UP) * float(row.across_m) * 0.5
	var axle := Vector3(float(row.at[0]), radius * cos(flat), float(row.at[1])) + ahead * radius * sin(steep)
	var face := PackedVector3Array()
	var uvs := PackedVector2Array()
	var skirt := PackedVector3Array()
	var speed := float(row.speed_mps)
	var slant := deg_to_rad(float(row.carry_deg))
	var steps := ceili(rad_to_deg(steep - flat) / STEP_DEG)
	for i in steps:
		var a := lerpf(steep, flat, float(i) / float(steps))
		var b := lerpf(steep, flat, float(i + 1) / float(steps))
		var high := axle - ahead * radius * sin(a) + Vector3.DOWN * radius * cos(a)
		var low := axle - ahead * radius * sin(b) + Vector3.DOWN * radius * cos(b)
		for k in ACROSS_STEPS:
			var l := lerpf(-1.0, 1.0, float(k) / ACROSS_STEPS)
			var r := lerpf(-1.0, 1.0, float(k + 1) / ACROSS_STEPS)
			_quad(face, high + side * l, low + side * l, low + side * r, high + side * r)
			var from := Vector2((steep - a) * radius, l * side.length())
			var to := Vector2((steep - b) * radius, r * side.length())
			for uv: Vector2 in [from, Vector2(to.x, from.y), to, from, to, Vector2(from.x, to.y)]:
				uvs.append(uv.rotated(-slant))
		for edge: Vector3 in [-side, side]:
			_quad(skirt, high + edge, low + edge, _floor(low + edge), _floor(high + edge))
	var top := axle - ahead * radius * sin(steep) + Vector3.DOWN * radius * cos(steep)
	_quad(skirt, top - side, top + side, _floor(top + side), _floor(top - side))
	var belt := _body(face, axle, float(row.grip))
	belt.constant_angular_velocity = ahead.cross(Vector3.UP) * speed * cos(slant) / radius
	belt.constant_linear_velocity = ahead.cross(Vector3.UP) * speed * sin(slant)
	var back := -ahead * float(row.side_mps)
	_body(skirt, axle, float(row.side_grip)).constant_linear_velocity = back
	var side_uvs := PackedVector2Array()
	for p in skirt:
		side_uvs.append(Vector2(p.dot(-ahead), p.y))
	_strips = [{"faces": face, "uvs": uvs, "speed_mps": speed}, {"faces": skirt, "uvs": side_uvs, "speed_mps": back.length()}]
	_curb(row.curb, ahead)


# What to draw: {faces, uvs, speed_mps}, as LiveWall gives its own.
func strips() -> Array[Dictionary]:
	return _strips


func _curb(row: Dictionary, ahead: Vector3) -> void:
	var radius := float(row.radius_m)
	var speed := float(row.speed_mps)
	var up := Vector3.UP * float(row.height_m)
	var at := Vector3(float(row.at[0]), 0.0, float(row.at[1]))
	var out := Vector3.UP.cross(ahead)
	var centre := at - out * radius
	var lead := PackedVector3Array()
	_quad(lead, at - ahead * CURB_LEAD_M, at, at + up, at - ahead * CURB_LEAD_M + up)
	var turn := PackedVector3Array()
	var uvs := PackedVector2Array()
	var steps := ceili(float(row.turn_deg) / STEP_DEG)
	for i in steps:
		var a := deg_to_rad(float(row.turn_deg)) * float(i) / float(steps)
		var b := deg_to_rad(float(row.turn_deg)) * float(i + 1) / float(steps)
		var from := centre + (out * cos(a) + ahead * sin(a)) * radius
		var to := centre + (out * cos(b) + ahead * sin(b)) * radius
		_quad(turn, from, to, to + up, from + up)
		for uv: Vector2 in [Vector2(a, 0), Vector2(b, 0), Vector2(b, 1), Vector2(a, 0), Vector2(b, 1), Vector2(a, 1)]:
			uvs.append(uv * Vector2(radius, up.y))
	_body(lead, centre, float(row.grip)).constant_linear_velocity = ahead * speed
	_body(turn, centre, float(row.grip)).constant_angular_velocity = Vector3.DOWN * speed / radius
	var lead_uvs := PackedVector2Array()
	for uv: Vector2 in [Vector2(-1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, 1), Vector2(-1, 1)]:
		lead_uvs.append(uv * Vector2(CURB_LEAD_M, up.y))
	_strips.append({"faces": lead, "uvs": lead_uvs, "speed_mps": speed})
	_strips.append({"faces": turn, "uvs": uvs, "speed_mps": speed})


func _body(faces: PackedVector3Array, axle: Vector3, grip: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var mesh := ConcavePolygonShape3D.new()
	mesh.backface_collision = true
	var local := PackedVector3Array()
	for p in faces:
		local.append(p - axle)
	mesh.set_faces(local)
	shape.shape = mesh
	body.add_child(shape)
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = grip
	# As on the live wall: the ball's own bounce is taken away, so a hard landing stays on the slide.
	body.physics_material_override.bounce = 1.0
	body.physics_material_override.absorbent = true
	add_child(body)
	body.position = axle
	return body


static func _quad(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	out.append_array([a, b, c, a, c, d])


static func _floor(p: Vector3) -> Vector3:
	return Vector3(p.x, 0.0, p.z)
