extends SceneTree

# smoke: fixed-fps=60
# What is drawn of the Hanging Isle's keel is what a ball meets: the outermost rock and iron and the tip's collider lie
# within 0.3 m of each other, from the ground it stands in up to 70 m above it. No edge that is not drawn catches a
# ball: one that grazes the rock comes out with the line and the speed it has past the same body without edges, at 14, 20
# and 28 m/s and at 60, 90 and 120 Hz. And the rock never closes round a ball that is where the mountain comes to stand.
# Nowhere does the rock show through the iron that lies on it, and nothing on the mountain, its winches or its ropes'
# ties is painted orange or red: those colours mean danger here.
# Not planted here: for the rule about closing take the check of the tip's own room out of isle_rig.gd's _harden.
# PLANT --plant-cone -> [what is drawn is solid], [what is solid is drawn]: the plain cone it had before
# PLANT --plant-rib -> [60 Hz, 14 m/s: a ball that grazes the rock keeps the line and speed of smooth rock]: ribs of 0.25 m that are not drawn
# PLANT --plant-bulge -> [the iron lies over the rock]: rock that swells 0.25 m
# PLANT --plant-orange -> [iw_tie wears no orange and no red]: a copper collar

const T := preload("res://tests/support/t.gd")
const IsleRig := preload("res://src/world/park/isle_rig.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const IsleCrown := preload("res://src/presentation/isle_crown.gd")
const MODELS := "res://assets/models/"
const PAINTED := ["park/landmark_sky_island", "park/landmark_sky_island_mid", "park/landmark_sky_island_far",
	"park/landmark_sky_island_detail1", "park/landmark_sky_island_detail2", "world_three/iw_winch",
	"world_three/iw_winch_one_broken", "world_three/iw_winch_both_broken", "world_three/iw_tie"]
const GROUND := 46.0
const APART := 60.0
# The rock is under the ground up to here at least, in the isle's own metres.
const FLOOR_Y := -109.4
const CASES := 24
const DEEP := [0.1, 0.3, 0.6]
const FINE := 360
const SPREAD := 4

var t := T.new("isle_tip_solid_test")


class Bowl:
	func surface_moved() -> void:
		pass

	func height(_x: float, _z: float) -> float:
		return GROUND

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		out.resize(points.size())
		out.fill(GROUND)
		return out


func _initialize() -> void:
	_run.call_deferred()


func _solid() -> ConcavePolygonShape3D:
	var scene: Node = load("res://assets/models/park/landmark_sky_island_tip.glb").instantiate()
	var out: ConcavePolygonShape3D = scene.find_children("*", "CollisionShape3D", true, false)[0].shape
	scene.free()
	return out


# The same body without its edges: finely cut, each radius the mean of its surroundings.
func _smooth(solid: ConcavePolygonShape3D) -> ConcavePolygonShape3D:
	var tree := _tree(solid.get_faces())
	var rows: Array[PackedVector3Array] = []
	for k in 25:
		var y := FLOOR_Y - 2.0 + 0.25 * k
		var reach := PackedFloat32Array()
		for n in FINE:
			reach.append(_reach(tree, TAU * n / FINE, y))
		var row := PackedVector3Array()
		for n in FINE + 1:
			var sum := 0.0
			for d in range(-SPREAD, SPREAD + 1):
				sum += reach[posmod(n + d, FINE)]
			row.append(Vector3.BACK.rotated(Vector3.UP, TAU * n / FINE) * sum / (2 * SPREAD + 1) + Vector3.UP * y)
		rows.append(row)
	var faces := PackedVector3Array()
	for k in rows.size() - 1:
		for n in FINE:
			faces.append_array([rows[k][n], rows[k + 1][n], rows[k + 1][n + 1], rows[k][n], rows[k + 1][n + 1], rows[k][n + 1]])
	var out := ConcavePolygonShape3D.new()
	out.backface_collision = solid.backface_collision
	out.set_faces(faces)
	return out


# A sharp upright rib that nobody sees, every ten degrees.
func _ribbed(solid: ConcavePolygonShape3D) -> ConcavePolygonShape3D:
	var tree := _tree(solid.get_faces())
	var faces := solid.get_faces()
	for n in 36:
		var a := TAU * n / 36.0
		var out := Vector3.BACK.rotated(Vector3.UP, a) * (_reach(tree, a, FLOOR_Y + 1.0) + 0.25)
		var side := Vector3.RIGHT.rotated(Vector3.UP, a) * 0.05
		for edge in [-side, side]:
			var low := Vector3.UP * (FLOOR_Y - 1.0)
			var high := Vector3.UP * (FLOOR_Y + 3.0)
			faces.append_array([low, out + low + edge, out + high + edge, low, out + high + edge, high])
		faces.append_array([out - side + Vector3.UP * (FLOOR_Y - 1.0), out - side + Vector3.UP * (FLOOR_Y + 3.0), out + side + Vector3.UP * (FLOOR_Y + 3.0)])
	var ribbed := ConcavePolygonShape3D.new()
	ribbed.backface_collision = true
	ribbed.set_faces(faces)
	return ribbed


static func _tree(faces: PackedVector3Array) -> TriangleMesh:
	var tree := TriangleMesh.new()
	tree.create_from_faces(faces)
	return tree


# How far from the axis the outermost surface lies.
static func _reach(tree: TriangleMesh, a: float, y: float) -> float:
	var way := Vector3.BACK.rotated(Vector3.UP, a)
	var hit := tree.intersect_ray(way * 200.0 + Vector3.UP * y, -way)
	return Vector2(hit.position.x, hit.position.z).length() if not hit.is_empty() else 0.0


func _run() -> void:
	physics_interpolation = false
	var solid := _solid()
	_matches(solid)
	_iron_on_top()
	_no_danger_colours()
	await _rolls(solid)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _comes_down(solid, hz, true)
		await _comes_down(solid, hz, false)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


# Both ways round: nothing drawn in front of what is solid, nothing solid in front of what is drawn.
func _matches(solid: ConcavePolygonShape3D) -> void:
	if T.plant_active("--plant-cone"):
		var ring := PackedVector3Array()
		for n in 13:
			ring.append(Vector3(0, -69.5, 20.8).rotated(Vector3.UP, TAU * n / 12.0))
		var cone := PackedVector3Array()
		for n in 12:
			cone.append_array([IsleRig.TIP_LOCAL, ring[n], ring[n + 1]])
		solid.set_faces(cone)
	var scene: Node = load("res://assets/models/park/landmark_sky_island.glb").instantiate()
	var mesh: Mesh = (scene.find_child("landmark_sky_island", true, false) as MeshInstance3D).mesh
	var faces := PackedVector3Array()
	for surface in mesh.get_surface_count():
		# The waterfall is no part of the keel.
		if mesh.surface_get_material(surface).resource_name == "falling_water":
			continue
		var arrays := mesh.surface_get_arrays(surface)
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			faces.append(arrays[Mesh.ARRAY_VERTEX][i])
	scene.free()
	var trees := [_tree(faces), _tree(solid.get_faces())]
	for way in 2:
		var off := 0
		var most := 0.0
		var asked := 0
		for row in 66:
			for n in 90:
				var a := TAU * (n + 0.1) / 90.0
				var y := FLOOR_Y + 0.6 + row
				var here := _reach(trees[way], a, y)
				# Beside the edge of a bar the two may change a hand's breadth apart. Behind the bars the solid is filled.
				var least := INF
				var largest := 0.0
				for d: Vector2 in [Vector2.ZERO, Vector2(-0.03, 0), Vector2(0.03, 0), Vector2(0, -0.3), Vector2(0, 0.3)]:
					var there := _reach(trees[1 - way], a + d.x, y + d.y)
					least = minf(least, there)
					largest = maxf(largest, there)
				var gap := maxf(least - here, here - largest)
				asked += 1
				most = maxf(most, gap)
				if gap > 0.3:
					off += 1
		t.check("what is %s" % ["drawn is solid", "solid is drawn"][way], off * 200 <= asked and most < [0.5, 1.0][way],
				"%d of %d places more than 0.3 m apart, at most %.2f m" % [off, asked, most])


# The line of light along the middle of each stay and rail lies over the rock everywhere, not only at its fixing points.
func _iron_on_top() -> void:
	var scene: Node = load("res://assets/models/park/landmark_sky_island.glb").instantiate()
	var mesh: Mesh = (scene.find_child("landmark_sky_island", true, false) as MeshInstance3D).mesh
	var rock := PackedVector3Array()
	var lines := []
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kind := mesh.surface_get_material(surface).resource_name
		if kind == "elastomer":
			for i in order:
				rock.append(points[i])
		elif kind == "steel":
			var paint: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for i in order.size():
				var a := order[i]
				var b := order[i - i % 3 + (i + 1) % 3]
				# Grey and light at both ends: the middle of a bar.
				if minf(paint[a].b, paint[b].b) > 0.28 and maxf(points[a].y, points[b].y) < -30.0:
					lines.append([points[a], points[b]])
	scene.free()
	var tree := _tree(rock)
	var swell := 0.25 if T.plant_active("--plant-bulge") else 0.0
	var under := 0
	var most := -INF
	for line: Array in lines:
		for k in 9:
			var at: Vector3 = line[0].lerp(line[1], k / 8.0)
			var over := _reach(tree, atan2(at.x, at.z), at.y) + swell - Vector2(at.x, at.z).length()
			most = maxf(most, over)
			under += int(over > 0.0)
	t.check("the iron lies over the rock", lines.size() > 60 and under == 0, "%d places of %d lines under it, the rock at most %.2f m over the iron" % [under, lines.size(), most])


# Brown wood stays below this: orange and red are purer.
static func _means_danger(paint: Color) -> bool:
	return (paint.h < 0.11 or paint.h > 0.95) and paint.s > 0.55 and paint.v > 0.3


func _no_danger_colours() -> void:
	for path: String in PAINTED:
		var scene: Node = load(MODELS + path + ".glb").instantiate()
		var seen := 0
		var found := {}
		for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			for surface in view.mesh.get_surface_count():
				var arrays := view.mesh.surface_get_arrays(surface)
				if arrays[Mesh.ARRAY_COLOR] == null:
					continue
				for paint: Color in arrays[Mesh.ARRAY_COLOR]:
					seen += 1
					var shown := paint.linear_to_srgb()
					if T.plant_active("--plant-orange") and seen % 50 == 0:
						shown = Color("b77843")
					if _means_danger(shown):
						found["%s #%s" % [view.name, shown.to_html(false)]] = true
		scene.free()
		t.check("%s wears no orange and no red" % path.get_file(), seen > 100 and found.is_empty(), "%d points, %s" % [seen, found.keys()])
	var isle := Node3D.new()
	root.add_child(isle)
	var crown := IsleCrown.dress(isle, Vector3(0, 0, -400))
	var under := (crown.get_node("TerraceBeams") as MeshInstance3D).material_override as ShaderMaterial
	var tint: Color = under.get_shader_parameter("tint")
	t.check("nor does the disc under its rim", tint.s < 0.2, "#%s" % tint.to_html(false))
	isle.free()


# Many balls at once, each past a mountain of its own that is turned another way; half of the mountains are the smooth one.
func _rolls(solid: ConcavePolygonShape3D) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(6000, 2, 400)
	deck.add_child(plate)
	deck.position = Vector3(0, GROUND - 1.0, 0)
	world.add_child(deck)
	var rock := _ribbed(solid) if T.plant_active("--plant-rib") else solid
	var tree := _tree(solid.get_faces())
	var shapes := [_smooth(solid), rock]
	var balls := []
	for n in CASES * 2:
		var case := n / 2
		var turn := TAU * case / CASES
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		var shape := CollisionShape3D.new()
		shape.shape = shapes[n % 2]
		body.add_child(shape)
		world.add_child(body)
		var foot := Vector3(APART * (n - CASES), GROUND, 0)
		body.global_transform = Transform3D(Basis(Vector3.UP, turn), foot + Vector3.DOWN * FLOOR_Y)
		var player := Player.new()
		var events := Events.new()
		world.add_child(events)
		world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(Tuning.new(), events, foot + Vector3(8, 1, -12))
		# It would cut so deep into the rock's outline if it rolled on.
		var aside: float = _reach(tree, PI / 2.0 - turn, FLOOR_Y + 1.0) + 1.0 - DEEP[case % DEEP.size()]
		balls.append({"player": player, "foot": foot, "aside": aside})
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed in [14.0, 20.0, 28.0]:
			for ball in balls:
				ball.player.reset_to(ball.foot + Vector3(ball.aside, 1.02, -12.0), Vector3.BACK * speed)
			for tick in int(hz * 26.0 / speed):
				await physics_frame
			var bend := 0.0
			var lost := 0.0
			var inside := 0
			for case in CASES:
				var plain: Vector3 = balls[case * 2].player.state.velocity
				var past: Vector3 = balls[case * 2 + 1].player.state.velocity
				bend = maxf(bend, rad_to_deg(absf(Vector2(past.x, past.z).angle_to(Vector2(plain.x, plain.z)))))
				lost = maxf(lost, absf(past.length() / plain.length() - 1.0))
				inside += int((balls[case * 2 + 1].player.shown_position() - balls[case * 2 + 1].foot).length() < 7.0)
			t.check("%d Hz, %.0f m/s: a ball that grazes the rock keeps the line and speed of smooth rock" % [hz, speed],
					bend < 8.0 and lost < 0.04 and inside == 0, "%d balls, at most %.1f degrees and %.1f %% off" % [CASES, bend, lost * 100.0])
	Engine.physics_ticks_per_second = rate
	world.free()


# The whole landing with the rig's own code. In the air: a ball falls where the mountain comes to stand, too far aside for
# the road to mind it. On the ground: a ball lies at its foot, and the road waits until it has rolled away.
func _comes_down(solid: ConcavePolygonShape3D, hz: int, flying: bool) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(600, 2, 600)
	deck.add_child(plate)
	deck.position = Vector3(0, GROUND - 1.0, 520)
	world.add_child(deck)
	var island := Node3D.new()
	island.position = Vector3(0, 200, 520)
	world.add_child(island)
	var shape := CollisionShape3D.new()
	shape.shape = solid
	var rig = IsleRig.attach(island, shape)
	var player := Player.new()
	var events := Events.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, Vector3(-40, GROUND + 1.0, 440))
	player.reset_to(Vector3(-40, GROUND + 1.0, 440), Vector3(0.3, 0, 1) * 16.0)
	rig.bring_to(rig.HANGING, Bowl.new(), player)
	await physics_frame
	rig.bring_to(rig.FALLING, Bowl.new(), player)
	var end := GROUND - IsleRig.STUCK_M
	var ticks := 0
	while rig.tip_point().y > end + 0.01 and ticks < hz * 14:
		await physics_frame
		ticks += 1
		var tip: Vector3 = rig.tip_point()
		if tip.y < end + 30.0 and tip.y > end + 0.01:
			var out := Vector3.RIGHT * signf(tip.x)
			player.reset_to(Vector3(tip.x, GROUND, tip.z) + (out * 17.5 + Vector3.UP * 45.0 if flying else Vector3(0, 1.02, -5.5)), Vector3.ZERO)
	var foot: Vector3 = rig.tip_point()
	var label := "%d Hz, ball %s" % [hz, "in the air" if flying else "at the foot"]
	t.near("%s: the mountain stands" % label, foot.y, end, 0.02)
	var tree := _tree(solid.get_faces())
	var closed := false
	var deep := -INF
	for tick in hz * 5:
		await physics_frame
		if rig.tip.collision_layer != 0:
			closed = true
			var local: Vector3 = player.shown_position() - island.global_position
			if local.y < -20.0:
				deep = maxf(deep, _reach(tree, atan2(local.x, local.z), local.y) - Vector2(local.x, local.z).length())
	if flying:
		t.check("%s: the rock does not close round it" % label, closed and deep < 0.0, "%.1f m into the rock" % deep)
	else:
		t.check("%s: the road waits" % label, not closed)
		for push in 6:
			if closed:
				break
			player.reset_to(player.shown_position(), Vector3.FORWARD * 26.0)
			for tick in hz * 2:
				await physics_frame
				closed = closed or rig.tip.collision_layer != 0
		t.check("%s: and rises once the ball has rolled away" % label, closed and world.get_node_or_null("KeelRoad") != null)
	# Then straight at the mountain and its heap: it stops the ball, holds it nowhere and lets none in.
	for speed in [14.0, 20.0, 28.0] if flying else []:
		player.reset_to(Vector3(foot.x, GROUND + 1.1, foot.z - 30.0), Vector3.BACK * speed)
		var near := INF
		for tick in hz * 6:
			await physics_frame
			near = minf(near, (player.shown_position() - foot).slide(Vector3.UP).length())
		var left := (player.shown_position() - foot).slide(Vector3.UP).length()
		t.check("%s: at %.0f m/s nobody gets into the mountain or stays at it" % [label, speed], near > 4.0 and left > 8.0,
				"%.2f m from its middle, %.2f m after 6 s" % [near, left])
	world.free()
