extends SceneTree

# On the hand-built ball the parts a player picked up stay in sight: they stand on the level ring
# while the shell under them rolls. The scrap lies on the paint and rolls with it.
# PLANT --plant-cold-kit -> [pylon_engineer: figure and ball are loaded with the park]

const Accretion := preload("res://src/build/accretion.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Parts := preload("res://src/build/parts.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const CarriedThing := preload("res://src/presentation/carried_thing.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const RunState := preload("res://src/core/run_state.gd")
const PartShapes := preload("res://src/build/part_shapes.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const HELD := 9
const SETTLE_S := 1.2
const MASS := 60.0
const HEFT := 3
const SLOW_MPS := 3.0
# The first three parts are the ones a player reads a build by. The third stands at the bottom.
const LEADS := [["ram_plow", "ballast_drum", "drop_weight"], ["gatling_heart", "long_barrel", "barrage_spring"]]
const PAST_SHELL_M := 1.38
const GROUND_M := -1.0
# The gun is measured below its barrel, in cells this wide and high. A part may touch its skin this deep.
const GUN_BELOW_M := 0.6
const CELL := Vector2(deg_to_rad(3.0), 0.04)
const SKIN_M := 0.015
const GUN_STEPS := 36

var checks := T.new("craft_ball_parts_test")


func _initialize() -> void:
	_run.call_deferred()


# Figure and ball of a hand-built pilot are loaded with the park.
func _look_at_held_ready() -> void:
	var painter: HeroAssets = HeroAssets.previewing()
	for pilot: String in HeroAssets.PILOTS:
		var ready: Array[String] = painter.shell_warm_paths_for(pilot)
		var stem := String(CraftBall.KITS.get(pilot, ""))
		if T.plant_active("--plant-cold-kit") and not stem.is_empty():
			ready.erase(CraftBall.BALL % stem)
		var wanted: Array = [] if stem.is_empty() else [CraftBall.PILOT % stem, CraftBall.BALL % stem]
		var _said: bool = checks.eq("%s: figure and ball are loaded with the park" % pilot, ready.filter(func(path: String) -> bool: return path in wanted), wanted)
	for pilot: String in CraftBall.KITS:
		var seat := Node3D.new()
		root.add_child(seat)
		var figure: Node3D = painter.fit_pilot_into(seat, pilot, Color.WHITE).get("pilot")
		var _said: bool = checks.eq("%s: the file asked for ahead of time is the figure that sits down" % pilot, painter.pilot_model(pilot), figure.scene_file_path)
		seat.free()
	painter.free()


func _run() -> void:
	var mount := Node3D.new()
	root.add_child(mount)
	var shell := Node3D.new()
	mount.add_child(shell)
	var core := MeshInstance3D.new()
	core.name = "HeroCore"
	mount.add_child(core)
	var pod := Node3D.new()
	pod.name = "HeroPod"
	mount.add_child(pod)
	var glass := RollGlass.new()
	mount.add_child(glass)
	var held := Accretion.new()
	shell.add_child(held)
	held.setup()
	CraftBall.take_over({"core": core, "pod": pod, "pilot": "pylon_engineer"})
	held.show_build(MASS, Parts.ids().slice(0, HELD), [], HEFT)
	await _roll(shell, core)
	_look(held, "picked up before the roll", pod)
	held.show_build(MASS, Parts.ids().slice(0, HELD + 1), [], HEFT)
	await _roll(shell, core)
	_look(held, "one more picked up on the way", pod)
	_look_at_scrap(held, shell)
	_look_at_paint(glass)
	checks.check("the last part counts too", held.piece_count() == HELD + 1, str(held.piece_count()))
	held.show_build(MASS, Parts.ids().slice(0, Accretion.MAX_PIECES), [], HEFT)
	await _roll(shell, core)
	_look(held, "as many as are ever drawn", pod)
	for leads: Array in LEADS:
		held.show_build(MASS, leads, [], HEFT)
		await _roll(shell, core)
		_look_at_leads(held.pieces(), leads)
	mount.free()
	_look_at_held_ready()
	await _look_at_gun()
	await _look_at_stripes()
	await _look_at_carried_thing()
	quit(checks.verdict())


func _roll(shell: Node3D, core: Node3D) -> void:
	var left := SETTLE_S
	while left > 0.0:
		await process_frame
		var step := root.get_process_delta_time()
		left -= step
		shell.rotate_x(step * 9.0)
		core.rotate_x(step * 9.0)
		BallLooks.ride(CraftBall.LOOK, shell)
	await process_frame


# The old shell cuts away whatever faces the camera, so that the pilot shows. A part on the ring hides nobody.
func _has_window(view: MeshInstance3D) -> bool:
	if view == null or view.mesh == null:
		return false
	for i in view.mesh.get_surface_count():
		var mat := view.get_active_material(i) as ShaderMaterial
		if mat != null and mat.get_shader_parameter("window") != null:
			return true
	return false


# The step a part takes out of the way of the gun's feet. The lower row takes none.
func _aside(index: int, at: Vector3, gun_turn: float) -> Vector3:
	if index >= Accretion.LEAD_PIECES and Accretion.RING_PLACES[index].y > 0.0:
		return Vector3.ZERO
	var step := Accretion.ASIDE_M * Accretion.in_the_way(atan2(at.x, at.z), gun_turn)
	return Vector3(at.x, 0.0, at.z).normalized() * step.x + Vector3.DOWN * step.y


func _look(held: Node3D, when: String, pod: Node3D) -> void:
	var gun: Node3D = pod.find_child("Gun", true, false)
	var hidden := 0
	var cut := 0
	var astray := 0.0
	var places: Array[Vector3] = []
	for piece: Node3D in held.pieces():
		for view: VisualInstance3D in piece.find_children("*", "VisualInstance3D", true, false):
			hidden += int(view.layers == 0 or not view.is_visible_in_tree())
			cut += int(_has_window(view as MeshInstance3D))
		var at := piece.global_position
		# On the ring or on the rim below it, against the shell and off the ground, but for the step aside.
		var home := at - _aside(places.size(), at, gun.global_basis.get_euler().y)
		astray = maxf(astray, maxf(home.y - CraftBall.RING_Y, -0.95 - home.y))
		astray = maxf(astray, maxf(1.05 - home.length(), home.length() - 1.27))
		places.append(at)
	checks.check("%s: all parts are drawn" % when, not places.is_empty() and hidden == 0, "%d parts, %d views hidden" % [places.size(), hidden])
	checks.check("%s: no part is cut open toward the camera" % when, cut == 0, "%d views carry the old shell's window" % cut)
	checks.check("%s: they stand on the ring or the rim below it" % when, astray < 0.01, "%.3f m off" % astray)
	var nearest := INF
	for i in places.size():
		for j in i:
			nearest = minf(nearest, places[i].distance_to(places[j]))
	checks.check("%s: each has a place of its own" % when, nearest > 0.2, "%.3f m apart" % nearest)


func _corners(view: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in view.mesh.get_surface_count():
		out.append_array(view.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX])
	return view.global_transform * out


func _cell(at: Vector3) -> Vector2i:
	return Vector2i((Vector2(atan2(at.x, at.z), at.y) / CELL).floor())


# The nearest and the farthest the gun comes to the middle, for each cell round the ball.
func _room_of(gun: MeshInstance3D) -> Dictionary[Vector2i, Vector2]:
	var room: Dictionary[Vector2i, Vector2] = {}
	for at in _corners(gun):
		if at.y < GUN_BELOW_M:
			var cell := _cell(at)
			var far := Vector2(at.x, at.z).length()
			var was: Vector2 = room.get(cell, Vector2(far, far))
			room[cell] = Vector2(minf(was.x, far), maxf(was.y, far))
	return room


func _depth_in(room: Dictionary[Vector2i, Vector2], piece: Node3D) -> float:
	var deep := 0.0
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		for at in _corners(view):
			var wall: Vector2 = room.get(_cell(at), Vector2.ZERO)
			var far := Vector2(at.x, at.z).length()
			deep = maxf(deep, minf(far - wall.x, wall.y - far))
	return deep


# The gun runs round on the ring the parts stand on. The tallest parts are the first to be in its way.
func _look_at_gun() -> void:
	var painter := HeroAssets.new()
	root.add_child(painter)
	var tuning := Tuning.new()
	tuning.apply_args(PackedStringArray(["--ball-look=" + CraftBall.LOOK]))
	painter.ctx = {"tuning": tuning}
	var ball := Node3D.new()
	root.add_child(ball)
	var rolling := Node3D.new()
	ball.add_child(rolling)
	var pod: Node3D = painter.fit_shell_into(rolling, "tarn", "", 1, {"class": Color.WHITE}, ball).pod
	var shell := Node3D.new()
	rolling.add_child(shell)
	var held := Accretion.new()
	shell.add_child(held)
	held.setup()
	var tall := Parts.ids().filter(func(id: String) -> bool: return PartShapes.own_mesh(id) != null)
	tall.sort_custom(func(a: String, b: String) -> bool: return PartShapes.own_mesh(a).get_aabb().size.y > PartShapes.own_mesh(b).get_aabb().size.y)
	held.show_build(0.0, tall.slice(0, Accretion.MAX_PIECES), [])
	var left := SETTLE_S
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()
	var gun: MeshInstance3D = pod.find_child("Gun", true, false)
	var ring: Node3D = pod.get_node("WeaponRing")
	var struck := 0
	var deepest := 0.0
	var adrift := 0.0
	var fewest := INF
	for step in GUN_STEPS:
		var turn := TAU * step / GUN_STEPS
		ring.basis = Basis(Vector3.UP, turn)
		await process_frame
		await process_frame
		adrift = maxf(adrift, absf(angle_difference(gun.global_basis.get_euler().y, turn)))
		var room := _room_of(gun)
		fewest = minf(fewest, room.size())
		for piece in held.pieces():
			var deep := _depth_in(room, piece)
			struck += int(deep > SKIN_M)
			deepest = maxf(deepest, deep)
	var poses := held.piece_count() * GUN_STEPS
	checks.check("the gun is turned all the way round while it is measured", adrift < 0.01 and fewest > 100, "%.3f rad off, %d cells at least" % [adrift, fewest])
	checks.check("no part stands in the gun, whichever way it points", poses == Accretion.MAX_PIECES * GUN_STEPS and struck == 0, "%d of %d poses, %.3f m deep" % [struck, poses, deepest])
	ball.free()
	painter.free()


# From the camera behind the ball the shell is a circle of 1 m. A part inside it is lost against the paint.
func _look_at_leads(pieces: Array[Node3D], leads: Array) -> void:
	for i in leads.size():
		var shape: MeshInstance3D = pieces[i].get_node(Accretion.SHAPE_NODE)
		var side := 0.0
		var low := INF
		for corner in shape.mesh.get_faces():
			var at := shape.global_transform * corner
			side = maxf(side, absf(at.x))
			low = minf(low, at.y)
		if i < 2:
			var _outside := checks.check("%s at the side breaks the ball's outline" % leads[i], side > PAST_SHELL_M, "%.3f m out" % side)
		else:
			var _above := checks.check("%s at the bottom stays off the ground" % leads[i], low > GROUND_M, "%.3f m from the middle" % low)


func _look_at_scrap(held: Node3D, shell: Node3D) -> void:
	var scrap: Array[MeshInstance3D] = []
	for child in held.get_children():
		if child is MeshInstance3D:
			scrap.append(child)
	var adrift := 0.0
	var low := INF
	var high := 0.0
	var inked := 0
	var edged := 0
	for i in scrap.size():
		var at := scrap[i].global_position
		adrift = maxf(adrift, at.distance_to(shell.global_transform * held.chunk_point(i)))
		low = minf(low, at.length())
		high = maxf(high, at.length())
		inked += int(scrap[i].material_override == null or scrap[i].material_override.next_pass != null)
	for cut in scrap.map(func(piece): return piece.material_override as ShaderMaterial):
		edged += int(cut == null or cut.get_shader_parameter("ink_width") != 0.0)
	checks.check("the scrap is cut at the window without a black edge", edged == 0, "%d pieces edged" % edged)
	checks.check("the shell is turned while the scrap is measured", shell.basis.get_rotation_quaternion().get_angle() > 0.2)
	checks.check("the scrap rolls with the paint", scrap.size() > 5 and adrift < 0.01, "%d pieces, %.3f m off" % [scrap.size(), adrift])
	checks.check("the scrap lies on the paint", low > 1.07 and high < 1.10, "%.3f to %.3f m from the middle" % [low, high])
	checks.check("the scrap has no ink", inked == 0, "%d pieces inked" % inked)


# Slow rolling has to show too, so the whole paint is there long before the old ball's 10 m/s.
func _look_at_paint(glass: MeshInstance3D) -> void:
	glass.show_speed(0.0, false)
	checks.check("the rolling coat rests with the ball", not glass.visible)
	glass.show_speed(SLOW_MPS, false)
	var strength: float = glass.get_instance_shader_parameter("strength")
	checks.check("the whole paint shows at a slow roll", glass.visible and strength > 0.99, "%.2f of it at %.1f m/s" % [strength, SLOW_MPS])
	checks.check("the rolling coat carries the marks", glass.coat.get_shader_parameter("marked") == 1.0)
	checks.check("Sable's stripe keeps the colour of the ground", glass.coat.get_shader_parameter("stripe") == Color.TRANSPARENT)


func _look_at_stripes() -> void:
	for pilot: String in CraftBall.KITS:
		var own: Color = CraftBall.STRIPES.get(CraftBall.KITS[pilot], Color.TRANSPARENT)
		var mount := Node3D.new()
		root.add_child(mount)
		var core := MeshInstance3D.new()
		mount.add_child(core)
		var pod := Node3D.new()
		mount.add_child(pod)
		var glass := RollGlass.new()
		mount.add_child(glass)
		CraftBall.take_over({"core": core, "pod": pod, "pilot": pilot})
		await process_frame
		await process_frame
		checks.check("%s's rolling coat wears their stripe" % pilot, glass.coat.get_shader_parameter("stripe") == own, str(glass.coat.get_shader_parameter("stripe")))
		mount.free()


class Course extends RefCounted:
	func in_play() -> bool:
		return true


# What somebody in Camp wished for hangs on the level part, where the ball hides every part it does not know.
func _look_at_carried_thing() -> void:
	var mount := Node3D.new()
	root.add_child(mount)
	var core := MeshInstance3D.new()
	mount.add_child(core)
	var pod := Node3D.new()
	mount.add_child(pod)
	var old := MeshInstance3D.new()
	old.mesh = BoxMesh.new()
	pod.add_child(old)
	CraftBall.take_over({"core": core, "pod": pod, "pilot": "pylon_engineer"})
	var run := RunState.new()
	Wishes.carry(run, "pylon_engineer")
	CarriedThing.fit({"pod": pod}, {"run": run, "flow": Course.new(), "player": {"state": {"velocity": Vector3.ZERO}}})
	var late := MeshInstance3D.new()
	late.mesh = old.mesh
	pod.add_child(late)
	var left := CraftBall.SWEEP_S * 3.0
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()
	var views := pod.get_node(CarriedThing.NODE).find_children("*", "VisualInstance3D", true, false)
	var hidden := views.filter(func(view): return view.layers == 0 or not view.is_visible_in_tree())
	checks.check("a part of the old ball gives way, early or late", old.layers == 0 and late.layers == 0)
	checks.check("the thing the ball carries stays in sight", not views.is_empty() and hidden.is_empty(), "%d of %d parts hidden" % [hidden.size(), views.size()])
	mount.free()
