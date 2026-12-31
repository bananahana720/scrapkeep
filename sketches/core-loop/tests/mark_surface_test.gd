# smoke: solo timeout=300s
extends SceneTree

# Every ground warning, on flat ground, on a 30 degree slope and inside a pipe: the lit floor and
# the floor that really hits are the same floor, and no flat part of it floats or is buried.
# PLANT --plant-wider-hit -> [flat z=0 ring type 0: every spot that hits is lit]
# PLANT --plant-light-thin -> [pipe z=0 ring type 0: every spot that hits is lit]
# PLANT --plant-sunk-part -> [flat z=0 ring type 0: no flat part floats or is buried]
# Then two places of the Flume, its Warden's pit and a cliff's foot, where marks once stood up
# the walls: light and paint stop where the blow stops, and nothing stands up from the floor. The
# way out's arrows lie on the floor there too.
# PLANT --plant-uncapped -> [Warden's pit, lit ring: it stops where the blow stops]
# PLANT --plant-rails -> [Warden's pit, lit ring: nothing stands up from the floor]
# PLANT --plant-uncut-arrows -> [Warden's pit, the way out into the wall: no arrow stands up]

const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Reach := preload("res://src/combat/reach.gd")
const Game := preload("res://src/game.gd")
const Lit := preload("res://tests/support/lit.gd")
const StopWarning := preload("res://src/presentation/stop_warning.gd")

const PLACES := {"Warden's pit": Vector3(220.5, -13.0, 518.2), "cliff's foot": Vector3(34.5, 0.9, 153.2)}
# A painted line lies no higher than this over the ground under it; a post or a rail stands higher.
const LAID_M := 0.6
# An arrowhead on a bank as steep as a wall rises no more than this from end to end.
const ARROW_TALL_M := 0.7
# How far over CLIMB_M the edge of a line may lie.
const SLACK_M := 0.5
# How far over CLIMB_M the light's window may open, above ground the blow reaches.
const WINDOW_M := 1.3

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
	await _places()
	quit(t.verdict())


func _places() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	while not game.ctx.terrain.rows_ready(2):
		await process_frame
	game.process_mode = Node.PROCESS_MODE_DISABLED
	var ground = game.ctx.spawner.ground
	if T.plant_active("--plant-rails"):
		Threat.set_look("classic")
	for place: String in PLACES:
		await _place(place, ground, PLACES[place])
	# The arrows feel for the floor with rays, which a disabled park does not answer.
	game.process_mode = Node.PROCESS_MODE_INHERIT
	await physics_frame
	await physics_frame
	for place: String in PLACES:
		_arrows(place, game, ground, PLACES[place])
	game.free()


# Toward the highest ground 8 m off: the wall.
func _wall_way(ground, at: Vector3) -> Vector3:
	var wall := Vector3.RIGHT
	var high := -INF
	for i in 16:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
		var height: float = Telegraph.ground_under(ground, at + way * 8.0)
		if height > high:
			high = height
			wall = way
	return wall


# The way out from each place, into the wall and away from it.
func _arrows(name: String, game, ground, at: Vector3) -> void:
	StopWarning.cut_arrows = not T.plant_active("--plant-uncut-arrows")
	var stop := StopWarning.new()
	stop.setup(game)
	stop.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(stop)
	var ball := Vector3(at.x, Telegraph.ground_under(ground, at) + Tuning.RADIUS, at.z)
	var wall := _wall_way(ground, at)
	for way: Array in [["into the wall", wall], ["away from it", -wall]]:
		var label := "%s, the way out %s" % [name, way[0]]
		var arrows: Array = stop.way_out(stop.ground_path(ball, atan2(way[1].x, way[1].z)))
		var off := 0.0
		var tall := 0.0
		for arrow: Array in arrows:
			var low := INF
			var top := -INF
			for corner: Vector3 in arrow[1]:
				off = maxf(off, absf(corner.y - Telegraph.ground_under(ground, corner)))
				low = minf(low, corner.y)
				top = maxf(top, corner.y)
			tall = maxf(tall, top - low)
		t.check(label + ": arrows are drawn", not arrows.is_empty(), "%d arrowheads" % arrows.size())
		t.check(label + ": every arrow point lies on the floor", off <= LAID_M, "%.2f m from it" % off)
		t.check(label + ": no arrow stands up", tall <= ARROW_TALL_M, "%.2f m tall" % tall)
	stop.free()
	StopWarning.cut_arrows = true


func _place(name: String, ground, at: Vector3) -> void:
	var floor_y: float = Telegraph.ground_under(ground, at)
	at.y = floor_y
	var wall := _wall_way(ground, at)
	var high: float = Telegraph.ground_under(ground, at + wall * 8.0) - floor_y
	t.check(name + ": a wall stands beside it", high > Reach.CLIMB_M + 1.0, "highest ground 8 m off stands %.1f m over the floor" % high)
	var kinds := [
		["ring", func(w, g, p): return Telegraph.ring(w, g, Threat.Type.INSTANT, p, 9.0)],
		["street", func(w, g, p): return Telegraph.lane(w, g, Threat.Type.LANE, p - wall * 4.0, wall, 16.0, 4.0)],
		["slice", func(w, g, p): return Telegraph.wedge(w, g, Threat.Type.INSTANT, p, wall, 11.0, 40.0)],
		["wave", func(w, g, p): return Telegraph.wave(w, g, p, 11.0, 8.0, 0.5)],
		["boss ring", func(w, g, p): return _place_ring(w, g, p)],
	]
	for kind in kinds:
		# Lit, as a warning lies on the floor, then painted, as one in a crowd is.
		for lit in [true, false]:
			GroundLight.floor_light = lit
			var world := Node3D.new()
			root.add_child(world)
			var mark: Node3D = kind[1].call(world, ground, at)
			if mark.has_method("set_progress"):
				mark.set_progress(0.6)
			else:
				mark.step(0.6)
			if T.plant_active("--plant-uncapped"):
				var painter = mark.painter()
				painter.ground = func(p: Vector3) -> float: return Telegraph.ground_under(ground, p)
				painter.ground_many = Callable()
				painter.invalidate_ground()
				painter.paint(Threat.marks(mark.descriptor(), false), Threat.ALL_BUILD_LAYERS)
			await process_frame
			var label := "%s, %s %s" % [name, "lit" if lit else "painted", kind[0]]
			_stops_at_wall(label, ground, mark, floor_y)
			world.free()
	GroundLight.floor_light = true


func _place_ring(world: Node, ground, at: Vector3) -> Node3D:
	var hazard := Hazard.new()
	hazard.ground = func(p: Vector3) -> float: return Telegraph.ground_under(ground, p)
	hazard.struck_by = "brindle"
	hazard.commit_annulus("shown", Threat.Type.INSTANT, at, Vector2(0.0, 9.0), 3.5, 2.0, 0.5)
	world.add_child(hazard)
	return hazard


# Nothing of the mark lies higher up than CLIMB_M over its floor, and no paint stands up from
# the ground under it.
func _stops_at_wall(name: String, ground, mark: Node3D, floor_y: float) -> void:
	var height := func(p: Vector3) -> float: return Telegraph.ground_under(ground, p)
	# A street or a slice may lie on floor that rises gently under it.
	var walked := Reach.new()
	walked.lay(mark.descriptor(), height)
	var under := floor_y
	for post in walked.posts:
		under = maxf(under, post)
	var top := under + Reach.CLIMB_M + SLACK_M
	var shown := 0
	var climbed := -INF
	var stands := -INF
	var layers: Dictionary = mark.painter().drawn_layers()
	for layer in layers:
		for v: Vector3 in layers[layer]["vertices"]:
			shown += 1
			climbed = maxf(climbed, minf(v.y, float(height.call(v))) - floor_y)
			stands = maxf(stands, v.y - float(height.call(v)))
	var light: GeometryInstance3D = mark.light()
	if light != null and light.visible:
		# The window the light looks through: a rock ledge inside it takes the light.
		var origin: Vector4 = light.get_instance_shader_parameter("origin")
		var band: Vector4 = light.get_instance_shader_parameter("band")
		if T.plant_active("--plant-uncapped"):
			band.y = 14.0
		var window: float = origin.y + band.y
		# A disc's posts are its centre alone; up a bank the blow climbs from the floor walked to its
		# edge, which is what the ceiling holds.
		var highest := walked.ceiling + WINDOW_M
		t.check(name + ": its window opens no higher than the blow climbs", window <= highest,
			"opens %.2f m over the floor under it, at most %.2f" % [window - under, highest - under])
		var box: AABB = light.lit_box()
		var x := box.position.x
		while x <= box.end.x:
			var z := box.position.z
			while z <= box.end.z:
				var p := Vector3(x, 0.0, z)
				p.y = height.call(p)
				if Lit.covers(light, p) and Lit.takes(light, height, p):
					shown += 1
					climbed = maxf(climbed, p.y - floor_y)
				z += STEP_M
			x += STEP_M
	t.check(name + ": it shows", shown > 0, "%d points" % shown)
	t.check(name + ": it stops where the blow stops", floor_y + climbed <= top,
		"reaches %.2f m over the floor under it, at most %.2f" % [floor_y + climbed - under, Reach.CLIMB_M + SLACK_M])
	t.check(name + ": nothing stands up from the floor", stands <= LAID_M, "paint stands %.2f m over the ground" % maxf(stands, 0.0))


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
	walled = walled or at.y - floor_y > climb.x and at.y > float(light.get_instance_shader_parameter("ceiling"))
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
