extends SceneTree

# smoke: fixed-fps=60
# The winches of the Islands' ropes are as solid as they look. A ball meets the drawn iron and timber, wherever it comes
# from. It bounces off, is shut in nowhere, and can always leave. When the rope is cut the drum turns, but nothing solid
# moves, so a ball that leans on it stays where it is. None of its three models has a part in plain paint (--plant-plain).

const T := preload("res://tests/support/t.gd")
const Winch := preload("res://src/combat/island_winch.gd")
const Moorings := preload("res://src/combat/island_moorings.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Augments := preload("res://src/movement/augments.gd")

const DRAWN := 1 << 19
const APART := 90.0
# How far solid and drawing may differ where a ball touches.
const FIT_M := 0.32
# The hole in the drum's lid, the iron round it from its underside to its highest rib, and how far the winch reaches.
const HOLE_M := 4.35
const LID_FROM := 4.0
const LID_TO := 4.75
const DRUM_M := 11.9

class Floor:
	func height(_x: float, z: float) -> float:
		return 0.0 if z > -50.0 else -60.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for point in points:
			out.append(height(point.x, point.y))
		return out

var t := T.new("isle_winch_test")
var world: Node3D


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	physics_interpolation = false
	_dressed()
	await _fits()
	await _stops()
	await _lets_go()
	await _stands_still()
	_goes_through_the_lid()
	quit(t.verdict())


# Whole or broken, every part of it is ash, worn iron or hemp, with a grain and edges to wear.
func _dressed() -> void:
	for state: String in ["", "_one_broken", "_both_broken"]:
		var model: Node = load(Winch.MODEL.replace(".glb", state + ".glb")).instantiate()
		var plain: Array[String] = []
		var parts := 0
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for surface in view.mesh.get_surface_count():
				parts += 1
				var slot := view.mesh.surface_get_material(surface).resource_name
				var arrays := view.mesh.surface_get_arrays(surface)
				var laid: bool = arrays[Mesh.ARRAY_TEX_UV] != null and arrays[Mesh.ARRAY_TEX_UV2] != null and arrays[Mesh.ARRAY_TANGENT] != null
				if not Winch.LOOKS.has(slot) or not laid or T.plant_active("--plant-plain"):
					plain.append("%s %s" % [view.name, slot])
		model.free()
		t.check("winch%s: no part is plain paint" % state, parts == 6 and plain.is_empty(), "%d parts, plain: %s" % [parts, plain])
	var winch := Winch.new()
	winch.build(null)
	var bare := 0
	for view: MeshInstance3D in winch.find_children("*", "MeshInstance3D", true, false):
		for surface in view.mesh.get_surface_count():
			bare += int(view.get_active_material(surface) as ShaderMaterial == null)
	t.check("the winch wears it", bare == 0, "%d parts bare" % bare)
	winch.free()


func _open() -> void:
	world = Node3D.new()
	root.add_child(world)
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(4000, 2, 4000)
	deck.add_child(plate)
	deck.position.y = -1.0
	world.add_child(deck)


func _winch(at: Vector3) -> Winch:
	var winch := Winch.new()
	winch.build(null)
	world.add_child(winch)
	winch.position = at + Vector3.UP * Winch.MIDDLE_M
	if T.plant_active("--plant-hollow"):
		winch.collision_layer = 0
	return winch


func _ball(at: Vector3, speed: Vector3) -> Player:
	var player := Player.new()
	var events := Events.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, at)
	player.reset_to(at, speed)
	return player


# A ball is brought up from all sides along the floor. Where the solid stops it, how far is it from what is drawn?
func _fits() -> void:
	_open()
	var winch := _winch(Vector3.ZERO)
	var drawn := StaticBody3D.new()
	drawn.collision_layer = DRAWN
	world.add_child(drawn)
	for view: MeshInstance3D in winch.find_children("*", "MeshInstance3D", true, false):
		var shape := CollisionShape3D.new()
		shape.shape = view.mesh.create_trimesh_shape()
		shape.shape.backface_collision = true
		drawn.add_child(shape)
		shape.global_transform = view.global_transform
	await physics_frame
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	var ask := PhysicsShapeQueryParameters3D.new()
	var round := SphereShape3D.new()
	ask.shape = round
	var off := 0
	var met := 0
	var most := 0.0
	for k in 120:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 120.0)
		for aside in range(-12, 13, 3):
			var from := way.cross(Vector3.UP) * float(aside) - way * 26.0 + Vector3.UP * 1.02
			round.radius = Tuning.RADIUS
			ask.transform = Transform3D(Basis.IDENTITY, from)
			ask.motion = way * 52.0
			ask.collision_mask = Augments.WORLD_MASK
			var part := space.cast_motion(ask)[0]
			if part >= 1.0:
				continue
			met += 1
			ask.transform.origin = from + way * 52.0 * part
			ask.motion = Vector3.ZERO
			ask.collision_mask = DRAWN
			round.radius = Tuning.RADIUS + FIT_M
			var far := space.intersect_shape(ask, 1).is_empty()
			round.radius = Tuning.RADIUS - FIT_M
			var deep := not space.intersect_shape(ask, 1).is_empty()
			if far or deep:
				off += 1
				most = maxf(most, ask.transform.origin.length())
	t.check("a ball on the floor touches what is drawn", met > 700 and off == 0, "%d of %d places more than %.2f m off" % [off, met, FIT_M])
	world.free()


func _stops() -> void:
	_open()
	var balls := []
	for k in 24:
		var middle := Vector3((k - 12) * APART, 0, 0)
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 24.0)
		_winch(middle)
		balls.append([_ball(middle - way * 24.0 + Vector3.UP * 1.02, way * 28.0), middle, INF])
	for tick in 150:
		await physics_frame
		for row in balls:
			row[2] = minf(row[2], (row[0].shown_position() - row[1]).slide(Vector3.UP).length())
	var near: float = balls.map(func(row): return row[2]).min()
	var least: float = balls.map(func(row): return (row[0].shown_position() - row[1]).slide(Vector3.UP).length()).min()
	t.check("no ball rolls into a winch", near > Winch.COIL_R, "%.1f m from its middle" % near)
	t.check("and none stays at it", least > near + 1.0, "%.1f m after 2.5 s" % least)
	world.free()


# Let go over the lid, the corners of the raft, the gear and the lever. Whoever still lies there drives off.
func _lets_go() -> void:
	_open()
	var balls := []
	for spot: Vector2 in [Vector2(0, 0), Vector2(5, 3), Vector2(9.0, 8.9), Vector2(-9.0, 8.9), Vector2(9.0, -8.9), Vector2(-9.0, -8.9), Vector2(11.0, 10.8),
			Vector2(11.4, 4.2), Vector2(11.4, -4.2), Vector2(12.6, 0.5), Vector2(12.6, 2.4), Vector2(-12.3, -3.5), Vector2(-12.0, -2.4), Vector2(-12.0, -4.6), Vector2(7.8, 11.9), Vector2(0, 11.9)]:
		var middle := Vector3(balls.size() * APART - 600.0, 0, 0)
		_winch(middle)
		balls.append([_ball(middle + Vector3(spot.x, 8.5, spot.y), Vector3.ZERO), middle, spot])
	for tick in 60 * 3:
		await physics_frame
	for row in balls:
		var out: Vector3 = (row[0].shown_position() - row[1]).slide(Vector3.UP)
		row[0].drive_basis = Basis.looking_at(out.normalized() if out.length() > 0.5 else Vector3.BACK)
		row[0].source.hold = {"move": Vector2(0, 1)}
	for tick in 60 * 5:
		await physics_frame
	var held := balls.filter(func(row) -> bool: return (row[0].shown_position() - row[1]).slide(Vector3.UP).length() < 18.0)
	t.check("a ball that falls on it can always leave", held.is_empty(), str(held.map(func(row): return row[2])))
	world.free()


# In the ropes' own hands: one is cut, and a ball leans on its winch.
func _stands_still() -> void:
	_open()
	var ropes := Moorings.new()
	world.add_child(ropes)
	ropes.build(Floor.new(), [Vector3(0, -20, -100), Vector3.ZERO, Vector3(100, 0, 0)], [Vector3(0, 90, -100), Vector3(0, 90, 40), Vector3(60, 90, 0)])
	var winches: Array[Node] = ropes.find_children("*", "StaticBody3D", true, false)
	t.eq("each rope has a winch", winches.size(), 3)
	t.check("one that is not drawn is not there", not winches[0].visible and winches[0].collision_layer == 0)
	t.check("the others are", winches[1].visible and winches[1].collision_layer == Augments.WORLD_MASK)
	var ball := _ball(Vector3(0, 1.02, Winch.BAND_R + 1.02), Vector3.ZERO)
	for tick in 30:
		await physics_frame
	var at := ball.shown_position()
	var before: Transform3D = winches[1].global_transform
	var parts: Array = winches[1].get_children().map(func(part: Node3D) -> Transform3D: return part.global_transform)
	var drum: Basis = winches[1].drum.global_basis
	ropes.part_braid(1, Vector3(0, 40, 18), Vector3.RIGHT)
	var turned := false
	for tick in 240:
		ropes.advance(1.0 / Engine.physics_ticks_per_second)
		if T.plant_active("--plant-cartwheel"):
			winches[1].rotate_object_local(Vector3.RIGHT, 0.02)
		await physics_frame
		turned = turned or not winches[1].drum.global_basis.is_equal_approx(drum)
	t.check("the drum runs free", turned)
	t.check("about its own axis", winches[1].drum.global_basis.y.is_equal_approx(Vector3.UP), str(winches[1].drum.global_basis.y))
	t.check("nothing solid moves", winches[1].global_transform == before and winches[1].get_children().map(func(part: Node3D) -> Transform3D: return part.global_transform) == parts)
	t.check("nobody is pushed", ball.shown_position().distance_to(at) < 0.1, "%.2f m" % ball.shown_position().distance_to(at))
	ropes.break_chain(Vector3(0, 60, 0), Vector3(0, 90, 0))
	t.check("with the ropes the winches go", winches.all(func(winch) -> bool: return winch.collision_layer == 0 and not winch.visible))
	world.free()


# The drawn rope goes down through the lid's hole and touches no iron. From 20 m on it is where it always was.
# PLANT --plant-thick-neck -> [no strand lies on the lid]
# PLANT --plant-straight-neck -> [no strand lies on the lid]
func _goes_through_the_lid() -> void:
	for i in [1, 2]:
		var line: Vector3 = Islands.TOPS[i] - Islands.FEET[i]
		var steep := line.slide(Vector3.UP).length() / line.y
		var worst := 0.0
		for step in 160:
			var high := 2.0 + step * 0.125
			var beside := steep * high if T.plant_active("--plant-straight-neck") else Rope.beside(high, steep)
			var lean := atan((Rope.beside(high + 0.01, steep) - Rope.beside(high - 0.01, steep)) / 0.02)
			var thick := Islands.BRAID * (1.0 if T.plant_active("--plant-thick-neck") else Rope.thickness(high))
			for k in 36:
				var out := thick * cos(TAU * k / 36)
				var up := high - out * sin(lean)
				var away := Vector2(beside + out * cos(lean), thick * sin(TAU * k / 36)).length()
				if away > HOLE_M and away < DRUM_M and (up > LID_FROM or away > Winch.FLANGE_R - 2.4):
					worst = maxf(worst, LID_TO - up)
		t.check("no strand lies on the lid or sticks out of the drum (rope %d)" % (i + 1), worst <= 0.0, "%.2f m into the iron" % worst)
		t.near("where it is cut the rope is where it was (rope %d)" % (i + 1), Rope.beside(Islands.OFF_THE_DECK, steep), steep * Islands.OFF_THE_DECK, 0.001)
		t.near("and as thick (rope %d)" % (i + 1), Rope.thickness(Winch.TOP + 10.1), 1.0, 0.001)
		var over: Vector3 = Islands.FEET[i] + Vector3.UP * 8.0
		var land := Level.new(Islands.FEET[i].y)
		t.check("a ball over the hole touches it (rope %d)" % (i + 1), Islands.touches_rope(land, i, over))
		t.check("one over the lid's edge does not (rope %d)" % (i + 1), not Islands.touches_rope(land, i, over - line.slide(Vector3.UP).normalized() * 8.0))


class Level:
	var _y := 0.0

	func _init(y: float) -> void:
		_y = y

	func height(_x: float, _z: float) -> float:
		return _y
