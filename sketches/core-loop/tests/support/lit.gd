extends RefCounted
# Whether a ground light takes the surface at `at`: the height window, the wall cut and the
# ledge cut of assets/shaders/ground_light.gdshader, read from the numbers the light holds. The
# surface is the one `ground` answers the height of; what the zone itself covers is not asked.

const GroundLight := preload("res://src/combat/ground_light.gd")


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
	var floor_y := lerpf(posts[i], posts[i + 1], share * 7.0 - i)
	var dx := float(ground.call(at + Vector3(0.5, 0.0, 0.0))) - float(ground.call(at - Vector3(0.5, 0.0, 0.0)))
	var dz := float(ground.call(at + Vector3(0.0, 0.0, 0.5))) - float(ground.call(at - Vector3(0.0, 0.0, 0.5)))
	var upright := 1.0 / sqrt(1.0 + dx * dx + dz * dz)
	var climb: Vector3 = GroundLight.shared_material().get_shader_parameter("climb")
	var grade := sqrt(1.0 - climb.y * climb.y) / climb.y
	var ledge := surface - maxf(floor_y, origin.y) > climb.x + grade * p.distance_to(from + line * share)
	return not (ledge or upright < climb.y and surface - floor_y > climb.x)
