# smoke: solo timeout=300s
extends SceneTree

# Every ground warning, on flat ground, on a 30 degree slope and inside a pipe: the lit floor and
# the floor that really hits are the same floor, and no flat part of it floats or is buried.
# PLANT --plant-wider-hit -> [the hit reaches further than the mark]
# PLANT --plant-light-thin -> [the light keeps to a thin level band]
# PLANT --plant-sunk-part -> [a flat part of a mark lies under the ground]

const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Metres either side of an outline where mark and hit may differ.
const EDGE_M := 0.35
# Metres a flat part of a mark may lie over or under the floor.
const OFF_M := 0.3
const STEP_M := 0.5

var t := T.new("mark_surface_test")


class Ground extends RefCounted:
	var shape := "flat"
	const PIPE_R := 8.0

	func height(_x: float, z: float) -> float:
		if shape == "slope":
			return z * tan(deg_to_rad(30.0))
		if shape == "pipe":
			var across := minf(absf(z), PIPE_R * 0.95)
			return PIPE_R - sqrt(PIPE_R * PIPE_R - across * across)
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for shape in ["flat", "slope", "pipe"]:
		var ground := Ground.new()
		ground.shape = shape
		# In the middle of the floor, and aimed at a ball part of the way up the side.
		for z in [0.0, 4.0]:
			for kind in _kinds():
				_case("%s z=%d %s" % [shape, int(z), kind[0]], ground, kind[1], Vector3(0.0, 0.0, z))
	quit(t.verdict())


func _kinds() -> Array:
	var out := []
	for type in [Threat.Type.INSTANT, Threat.Type.PROJECTILE]:
		out.append(["ring type %d" % type, func(w, g, at): return Telegraph.ring(w, g, type, at, 6.0)])
	out.append(["ground strike ring", func(w, g, at): return Telegraph.ring(w, g, Threat.Type.INSTANT, at, 6.0, 3.5, Palette.HAZARD, true)])
	out.append(["neutral ring", func(w, g, at): return Telegraph.ring(w, g, Threat.Type.INSTANT, at, 6.0, 3.5, Palette.SAND)])
	out.append(["wave", func(w, g, at): return Telegraph.wave(w, g, at, 9.0, 8.0, 0.5)])
	for heading in [Vector3.RIGHT, Vector3.BACK]:
		for type in [Threat.Type.LANE, Threat.Type.INSTANT]:
			out.append(["street type %d toward %s" % [type, heading], func(w, g, at): return Telegraph.lane(w, g, type, at, heading, 10.0, 4.0)])
		for type in [Threat.Type.INSTANT, Threat.Type.PROJECTILE]:
			out.append(["slice type %d toward %s" % [type, heading], func(w, g, at): return Telegraph.wedge(w, g, type, at, heading, 8.0, 40.0)])
	out.append(["boss pool", func(w, g, at): return _hazard(w, g, at, func(h, c): h.commit_annulus("pool", Threat.Type.INSTANT, c, Vector2(0.0, 7.0), 3.5, 1.0, 0.5))])
	out.append(["boss ring", func(w, g, at): return _hazard(w, g, at, func(h, c): h.commit_annulus("band", Threat.Type.INSTANT, c, Vector2(3.0, 8.0), 3.5, 1.0, 0.5))])
	out.append(["boss slice", func(w, g, at): return _hazard(w, g, at, func(h, c): h.commit_sector("slice", Threat.Type.INSTANT, c, Vector2(2.0, 8.0), 0.3, 1.8, 3.5, 1.0, 0.5))])
	out.append(["boss sweep", func(w, g, at): return _hazard(w, g, at, func(h, c): h.commit_sector("sweep", Threat.Type.WAVE, c, Vector2(2.0, 8.0), -0.9, 0.9, 3.5, 1.0, 2.0))])
	out.append(["boss street", func(w, g, at): return _hazard(w, g, at, func(h, c): h.commit_lane("street", Threat.Type.LANE, c, Vector3.RIGHT, 3.0, 10.0, 2.5, 3.5, 1.0, 0.5))])
	return out


func _hazard(world: Node, ground: Ground, at: Vector3, commit: Callable) -> Node3D:
	var hazard := Hazard.new()
	hazard.ground = func(p: Vector3) -> float: return ground.height(p.x, p.z)
	commit.call(hazard, Vector3(at.x, ground.height(at.x, at.z), at.z))
	world.add_child(hazard)
	return hazard


func _case(name: String, ground: Ground, make: Callable, at: Vector3) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var mark: Node3D = make.call(world, ground, at)
	if mark.has_method("set_progress"):
		mark.age = 1.0
		mark.set_progress(0.5)
	else:
		mark.step(0.5)
	var light: GeometryInstance3D = mark.light()
	if T.plant_active("--plant-light-thin"):
		light.set_instance_shader_parameter("band", Vector4(-0.1, 0.1, -1.0, 0.2))
		light.set_instance_shader_parameter("slope", Vector2.ZERO)
	if T.plant_active("--plant-sunk-part"):
		var sunk := MeshInstance3D.new()
		sunk.mesh = PlaneMesh.new()
		sunk.position = Vector3(at.x, ground.height(at.x, at.z) - 1.0, at.z)
		world.add_child(sunk)
	_agreement(name, ground, mark, light, at)
	_flat_parts(name, ground, world)
	if mark.has_method("set_progress"):
		mark.age = 2.0
		mark.set_progress(1.0)
		_flat_parts(name + " as it lands", ground, world)
	world.free()


func _agreement(name: String, ground: Ground, mark: Node3D, light: GeometryInstance3D, at: Vector3) -> void:
	var unmarked := []
	var harmless := []
	var hits := 0
	var reach := 14.0
	var steps := int(2.0 * reach / STEP_M)
	for i in steps + 1:
		for j in steps + 1:
			var x := at.x - reach + i * STEP_M + 0.07
			var z := at.z - reach + j * STEP_M + 0.11
			var seen := _lit(light, ground, Vector3(x, ground.height(x, z), z))
			if seen.edge:
				continue
			var ball := Vector3(x, ground.height(x, z) + Tuning.RADIUS, z)
			if T.plant_active("--plant-wider-hit"):
				ball = ball.lerp(Vector3(at.x, ball.y, at.z), 0.2)
			var hit: bool = mark.contains(ball)
			hits += int(hit)
			if hit and not seen.lit:
				unmarked.append(Vector2(x, z))
			elif seen.lit and not hit:
				harmless.append(Vector2(x, z))
	t.check(name + ": something is hit", hits > 0)
	t.check(name + ": every spot that hits is lit", unmarked.is_empty(),
		"%d of %d hit spots are dark, first %s" % [unmarked.size(), hits, unmarked.slice(0, 1)])
	t.check(name + ": every lit spot hits", harmless.is_empty(),
		"%d lit spots do not hit, first %s" % [harmless.size(), harmless.slice(0, 1)])


# Whether assets/shaders/ground_light.gdshader lights the floor point `at`, worked from the numbers
# the light holds, and whether the point is too close to an outline to tell.
func _lit(light: GeometryInstance3D, ground: Ground, at: Vector3) -> Dictionary:
	var origin: Vector4 = light.get_instance_shader_parameter("origin")
	var extent: Vector4 = light.get_instance_shader_parameter("extent")
	var band: Vector4 = light.get_instance_shader_parameter("band")
	var fill: Vector4 = light.get_instance_shader_parameter("fill")
	var kind := int(fill.y + 0.5)
	var p := Vector2(at.x - origin.x, at.z - origin.z)
	var r := p.length()
	var d := 0.0
	var edge := false
	if origin.w < 0.5:
		d = r - extent.y
		if extent.x > 0.0:
			d = maxf(d, extent.x - r)
		var over := 0.0
		if kind == GroundLight.SWEEP:
			var a := fposmod((atan2(p.y, p.x) - extent.z) * signf(extent.w), TAU)
			over = maxf(a - absf(extent.w), a - TAU)
			over = minf(a - absf(extent.w), TAU - a)
			d = maxf(d, r * sin(clampf(a - absf(extent.w), -1.5707, 1.5707)))
			# A swept blow takes a ball whose edge is inside: one ball radius past either end.
			var past := minf(absf(a - absf(extent.w)), minf(a, TAU - a))
			edge = r * past <= Tuning.RADIUS + EDGE_M
		elif extent.w < PI - 0.001:
			over = absf(wrapf(atan2(p.y, p.x) - extent.z, -PI, PI)) - extent.w
			d = maxf(d, r * sin(clampf(over, -1.5707, 1.5707)))
	else:
		var h := Vector2(cos(extent.w), sin(extent.w))
		var along := p.dot(h)
		var across := p.dot(Vector2(-h.y, h.x))
		d = maxf(maxf(-extent.x - along, along - extent.y), absf(across) - extent.z)
	edge = edge or absf(d) < EDGE_M
	if kind == GroundLight.RING_FRONT and band.z >= 0.0:
		var off_front := absf(r - band.z) - fill.z
		edge = edge or absf(off_front) < EDGE_M
		d = maxf(d, off_front)
	var height := at.y - origin.y - (light.get_instance_shader_parameter("slope") as Vector2).dot(p)
	var middle: Vector4 = light.get_instance_shader_parameter("middle")
	var near: Vector4 = light.get_instance_shader_parameter("floor_near")
	var far: Vector4 = light.get_instance_shader_parameter("floor_far")
	var from := Vector2(middle.x, middle.y)
	var line := Vector2(middle.z, middle.w) - from
	var share := clampf((p - from).dot(line) / maxf(line.length_squared(), 0.0001), 0.0, 1.0) * 7.0
	var posts := [near.x, near.y, near.z, near.w, far.x, far.y, far.z, far.w]
	var i := mini(int(share), 6)
	var floor_y := lerpf(posts[i], posts[i + 1], share - i)
	var dx := ground.height(at.x + 0.5, at.z) - ground.height(at.x - 0.5, at.z)
	var dz := ground.height(at.x, at.z + 0.5) - ground.height(at.x, at.z - 0.5)
	var upright := 1.0 / sqrt(1.0 + dx * dx + dz * dz)
	var climb: Variant = GroundLight.shared_material().get_shader_parameter("climb")
	var aside := p.distance_to(from + line * share / 7.0)
	var walled: bool = upright < climb.y and at.y - floor_y > climb.x \
		or at.y - maxf(floor_y, origin.y) > climb.x + sqrt(1.0 - climb.y * climb.y) / climb.y * aside
	edge = edge or (absf(at.y - floor_y - climb.x) < 0.25 and absf(upright - climb.y) < 0.1)
	var lit: bool = light.visible and d <= 0.0 and height >= band.x and height <= band.y and not walled and upright > 0.12
	return {"lit": lit, "edge": edge}


# Every near-level triangle of every mesh drawn for the mark, the light's own window aside.
func _flat_parts(name: String, ground: Ground, world: Node) -> void:
	var worst := 0.0
	var where := Vector3.ZERO
	var nodes: Array = world.find_children("*", "MeshInstance3D", true, false)
	for node: MeshInstance3D in nodes:
		if node.get_script() == GroundLight or node.mesh == null or not node.is_visible_in_tree():
			continue
		var faces := node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := node.global_transform * faces[i]
			var b := node.global_transform * faces[i + 1]
			var c := node.global_transform * faces[i + 2]
			var normal := (b - a).cross(c - a)
			if normal.length() < 0.001 or absf(normal.normalized().y) < 0.8:
				continue
			var mid := (a + b + c) / 3.0
			var off := mid.y - ground.height(mid.x, mid.z)
			if absf(off) > absf(worst):
				worst = off
				where = mid
	t.check(name + ": no flat part floats or is buried", absf(worst) <= OFF_M,
		"%.2f m from the floor at %s" % [worst, where])
