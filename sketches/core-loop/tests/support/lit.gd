extends RefCounted
# What a ground light takes, read from the numbers the light holds as
# assets/shaders/ground_light.gdshader reads them: `covers` is the zone's outline seen from above,
# `takes` the height window, the wall cut and the ledge cut over the surface `ground` answers.

const GroundLight := preload("res://src/combat/ground_light.gd")


static func covers(light: GeometryInstance3D, at: Vector3) -> bool:
	var origin: Vector4 = light.get_instance_shader_parameter("origin")
	var extent: Vector4 = light.get_instance_shader_parameter("extent")
	var p := Vector2(at.x - origin.x, at.z - origin.z)
	if origin.w < 0.5:
		var r := p.length()
		var full := extent.w >= PI - 0.001 or int((light.get_instance_shader_parameter("fill") as Vector4).y) == GroundLight.SWEEP
		return r <= extent.y and r >= extent.x and (full or absf(angle_difference(extent.z, p.angle())) <= extent.w)
	var heading := Vector2.from_angle(extent.w)
	var along := p.dot(heading)
	return along >= -extent.x and along <= extent.y and absf(p.dot(heading.orthogonal())) <= extent.z


static func takes(light: GeometryInstance3D, ground: Callable, at: Vector3) -> bool:
	var surface := float(ground.call(at))
	var origin: Vector4 = light.get_instance_shader_parameter("origin")
	var p := Vector2(at.x - origin.x, at.z - origin.z)
	var band: Vector4 = light.get_instance_shader_parameter("band")
	var above := surface - origin.y - (light.get_instance_shader_parameter("slope") as Vector2).dot(p)
	if above < band.x or above > band.y:
		return false
	var middle: Vector4 = light.get_instance_shader_parameter("middle")
	var near: Vector4 = light.get_instance_shader_parameter("floor_near")
	var far: Vector4 = light.get_instance_shader_parameter("floor_far")
	var from := Vector2(middle.x, middle.y)
	var line := Vector2(middle.z, middle.w) - from
	var share := clampf((p - from).dot(line) / maxf(line.length_squared(), 0.0001), 0.0, 1.0)
	var posts := [near.x, near.y, near.z, near.w, far.x, far.y, far.z, far.w]
	var i := mini(int(share * 7.0), 6)
	var floor_y := lerpf(posts[i], posts[i + 1], share * 7.0 - i) + (light.get_instance_shader_parameter("lean") as Vector2).dot(p - from)
	var dx := float(ground.call(at + Vector3(0.5, 0.0, 0.0))) - float(ground.call(at - Vector3(0.5, 0.0, 0.0)))
	var dz := float(ground.call(at + Vector3(0.0, 0.0, 0.5))) - float(ground.call(at - Vector3(0.0, 0.0, 0.5)))
	var upright := 1.0 / sqrt(1.0 + dx * dx + dz * dz)
	var climb: Vector3 = GroundLight.shared_material().get_shader_parameter("climb")
	var grade := sqrt(1.0 - climb.y * climb.y) / climb.y
	var ledge := surface - maxf(floor_y, origin.y) > climb.x + grade * p.distance_to(from + line * share)
	var over := surface - floor_y > climb.x
	var ceiling: float = light.get_instance_shader_parameter("ceiling")
	var bottom: float = light.get_instance_shader_parameter("bottom")
	var drop := minf(floor_y, origin.y) - surface > climb.x + grade * p.distance_to(from + line * share)
	var under := floor_y < 90000.0 and floor_y - surface > climb.x
	if (light.get_instance_shader_parameter("lean") as Vector2) != Vector2.ZERO and absf(surface - floor_y) > climb.x:
		return false
	return not (ledge or over and (upright < climb.y or surface > ceiling) or under and (drop or upright < climb.y or surface < bottom))
