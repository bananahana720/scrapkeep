extends StaticBody3D

# The winch that holds the foot of one of the mountain's ropes: a drum lying on a raft of timbers, with a gear on one side
# and a brake lever on the other. It is as solid as it looks. Only the drum turns, about its own upright axis, and its
# solid is round about that axis: so nothing solid ever moves, and a ball that leans on it is not pushed.
# All heights are over the floor the winch stands on. The pieces go deeper than the model, because the floor falls away.

const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Paint := preload("res://assets/shaders/island_winch.gdshader")
const MODEL := "res://assets/models/world_three/iw_winch.glb"
const PICTURE := "res://assets/textures/pbr/%s_%s.png"
# What each part of the model is made of, by the name of its slot: the ash of the park's beams, the bronze's hammered
# picture as worn iron, and the hemp of the great ropes, one turn of its picture round each coil.
const LOOKS := {
	"ash_beam": {"picture": "w3_ash_beam", "per_m": Vector2(0.3, 0.3), "iron": 0.0, "relief_depth": 1.3},
	"cast_bronze": {"picture": "w3_cast_bronze", "per_m": Vector2(0.42, 0.42), "iron": 1.0, "relief_depth": 0.8},
	"tarred_rope": {"picture": "w1_mooring_rope", "per_m": Vector2(1.0, 3.0), "iron": 0.0, "relief_depth": 1.2},
}

# The middle of the model stands so high over the floor.
const MIDDLE_M := 2.0
const DEEP := -2.2
# Over the bands' iron and under the heads of their bolts: a ball that grazes the drum meets one smooth round.
const BAND_R := 11.8
const FLANGE_R := 11.2
const TOP := 4.5
# The rope on the drum, and the brake band over a part of it, lie deeper than the bands.
const COIL_R := 10.85
const BRAKE_R := 11.35
# The brake band is open here, in degrees about the upright axis.
const BRAKE_FROM := -117.0
const BRAKE_TO := 117.0
# The raft's timbers end at several depths. On the gear's side and the lever's side one face covers them.
const RAFT := Vector2(11.82, 11.5)
const DECK := 1.05
const GEAR := Vector3(11.6, 2.9, 0.0)

# A ball this near its iron and timber touches it, and one that loses so much speed there has hit it.
const TOUCH_M := 0.45
const HIT_MPS := 4.0
const REACH := Vector2(13.35, 12.2)

var drum: Node3D
var _speed := 0.0


func _init() -> void:
	name = "Winch"
	collision_layer = Augments.WORLD_MASK
	collision_mask = 0


# `plain` paints what has no look of its own.
func build(plain: Material) -> void:
	var looks := {}
	for slot: String in LOOKS:
		looks[slot] = _look(LOOKS[slot])
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in view.mesh.get_surface_count():
			var slot := view.mesh.surface_get_material(surface).resource_name
			view.set_surface_override_material(surface, looks.get(slot, plain))
	add_child(model)
	drum = model.find_child("Drum", true, false)
	for points: PackedVector3Array in _pieces():
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		_solid(shape, Vector3.DOWN * MIDDLE_M)
	for row: Array in [[BAND_R, DEEP, 1.04], [COIL_R, 1.0, 3.5], [BAND_R, 3.46, 4.04], [FLANGE_R, 4.0, TOP]]:
		var shape := CylinderShape3D.new()
		shape.radius = row[0]
		shape.height = row[2] - row[1]
		_solid(shape, Vector3.UP * ((row[1] + row[2]) * 0.5 - MIDDLE_M))


static func _look(row: Dictionary) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = Paint
	for part: Array in [["picture", "albedo"], ["relief", "normal"], ["grain", "roughness"]]:
		made.set_shader_parameter(part[0], load(PICTURE % [row.picture, part[1]]))
	for key: String in ["per_m", "iron", "relief_depth"]:
		made.set_shader_parameter(key, row[key])
	return made


# A winch whose rope is gone has nothing left to hold: the drum runs free and slows down.
func run_free(speed: float) -> void:
	_speed = speed


func advance(delta: float) -> void:
	if _speed > 0.01:
		_speed *= exp(-0.7 * delta)
		drum.rotate_object_local(Vector3.UP, _speed * delta)


# Did a ball at this place, with this speed a tick ago and this one now, hit the winch? A graze is no hit, and neither is
# a ball that rolls by, brakes or lands on the floor beside it.
func was_hit(at: Vector3, before: Vector3, after: Vector3) -> bool:
	if collision_layer == 0:
		return false
	var to := at - global_position
	var near := Tuning.RADIUS + TOUCH_M
	if absf(to.x) > REACH.x + near or absf(to.z) > REACH.y + near or to.y > TOP + 0.3 - MIDDLE_M + near:
		return false
	var over := Vector2(to.x, to.z).length() < FLANGE_R and to.y > DECK - MIDDLE_M + near
	var way := before if over else before.slide(Vector3.UP)
	return way.length() > HIT_MPS and way.length() - after.dot(way.normalized()) >= HIT_MPS


# What is not drawn stops no ball.
func set_there(there: bool) -> void:
	visible = there
	collision_layer = Augments.WORLD_MASK if there else 0


func _solid(shape: Shape3D, at: Vector3) -> void:
	var part := CollisionShape3D.new()
	part.shape = shape
	part.position = at
	add_child(part)


# Everything on it that is not round.
static func _pieces() -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	# The lid falls a little to its edge, so that no ball comes to rest on it.
	out.append(PackedVector3Array([Vector3(0, TOP + 0.3, 0)]) + _ring(FLANGE_R, TOP, 0.0, 354.0) + _ring(5.0, TOP + 0.2, 0.0, 354.0))
	for half in 2:
		var from := lerpf(BRAKE_FROM, BRAKE_TO, 0.5 * half)
		var to := lerpf(BRAKE_FROM, BRAKE_TO, 0.5 * half + 0.5)
		out.append(PackedVector3Array([Vector3(0, 1.2, 0), Vector3(0, 3.0, 0)]) + _ring(BRAKE_R, 1.37, from, to) + _ring(BRAKE_R, 1.93, from, to)
				+ _ring(COIL_R, 2.6, from, to))
	# The raft. Its corners are closed, or a ball would drop between timbers and drum and stay there, and fall outwards.
	out.append(_box(-RAFT.x, RAFT.x, DEEP, DECK - 0.05, -RAFT.y, RAFT.y) + _box(-8.0, 8.0, 0.0, 1.3, -8.0, 8.0))
	# The ends of the four long timbers stand out, each with a slope on both sides.
	for z: float in [-1.0, 1.0]:
		for row: Array in [[4.5, 5.9, 3.7, 6.7], [10.0, RAFT.x, 9.2, RAFT.x]]:
			for x: float in [-1.0, 1.0]:
				var points := PackedVector3Array()
				for y: float in [DEEP, DECK]:
					for spot: Vector2 in [Vector2(row[0], 12.2), Vector2(row[1], 12.2), Vector2(row[2], 11.4), Vector2(row[3], 11.4)]:
						points.append(Vector3(spot.x * x, y, spot.y * z))
				out.append(points)
	# The gear: the hood over its upper half, its teeth below, and the bearing on its foot before it.
	out.append(_disc(3.8, 0.48, -4.0, 184.0))
	out.append(_disc(3.5, 0.32, 0.0, 354.0))
	var foot := PackedVector3Array()
	for z: float in [-1.0, 1.0]:
		for y: float in [DEEP, DECK]:
			for spot: Vector2 in [Vector2(11.0, 3.2), Vector2(11.85, 3.0), Vector2(12.15, 2.6), Vector2(13.05, 1.6)]:
				foot.append(Vector3(spot.x, y, spot.y * z))
	for k in 12:
		foot.append(Vector3(12.85, GEAR.y + 1.15 * sin(k * TAU / 12.0), 1.15 * cos(k * TAU / 12.0)))
	out.append(foot)
	out.append(_box(11.3, 11.95, DEEP, 0.75, 1.0, 3.95) + _box(11.3, 11.9, 2.0, 2.5, 1.0, 3.3))
	# The brake lever leans out from the raft. The gap behind it is narrower than a ball.
	out.append(_box(-13.35, -12.8, 4.1, 4.2, -3.7, -3.3) + _box(-11.9, -10.9, 0.4, 0.5, -3.7, -3.3) + _box(-11.2, -10.9, 3.6, 4.0, -3.7, -3.3))
	return out


static func _box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0),
			Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1)])


# Points on a level round about the upright axis, from +x towards +z.
static func _ring(radius: float, height: float, from: float, to: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var steps := maxi(1, roundi((to - from) / 6.0))
	for k in steps + 1:
		var a := deg_to_rad(lerpf(from, to, float(k) / steps))
		points.append(Vector3(radius * cos(a), height, radius * sin(a)))
	return points


# A part of the gear's round, so far to both sides of its middle.
static func _disc(radius: float, half: float, from: float, to: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for spot in _ring(radius, 0.0, from, to):
		for x: float in [-half, half]:
			points.append(GEAR + Vector3(x, spot.z, spot.x))
	return points
