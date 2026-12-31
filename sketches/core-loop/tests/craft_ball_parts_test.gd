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
# These hang lowest in the third place, at the bottom.
const LOW := ["ballast_drum", "quick_spool", "halo_rig", "arc_coil", "slag_rounds"]
const LOW_STEPS := 18
const EVERY := 4
# Poses of 864 in which these may still graze the gun, and how deep. The step ends before the first is clear of it, and
# the second stands in the lower row, which never steps.
const GRAZES := {"load_dividend": 1, "gatling_heart": 2}
const GRAZE_M := 0.05
# Slopes the ball stands on, how many ways each faces and the gun points, and how deep a part may touch the ground.
const SLOPES: Array[float] = [15.0, 30.0, 45.0, 90.0]
const FACINGS := 8
const GUN_WAYS := 4
const TOUCH_M := 0.005
const JUMP_DEG := 2.0

var checks := T.new("craft_ball_parts_test")


func _initialize() -> void:
	_run.call_deferred()


# Figure and ball of a hand-built pilot are loaded with the park.
func _look_at_held_ready() -> void:
	var painter: HeroAssets = HeroAssets.previewing()
	var switches: Tuning = painter.ctx.tuning
	var _set: bool = switches.set_option(Tuning.BALL_LOOK_KEY, CraftBall.LOOK)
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


# Only a part near a foot of the gun may stand farther out. The lower row never does.
func _may_step(index: int, at: Vector3, gun_turn: float) -> bool:
	if index >= Accretion.LEAD_PIECES and Accretion.RING_PLACES[index].y > 0.0:
		return false
	return Accretion.GUN_FEET.any(func(foot: Vector2) -> bool: return absf(angle_difference(atan2(at.x, at.z), gun_turn + foot.x)) < Accretion.ASIDE_FAR)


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
		# On the ring or on the rim below it, against the shell and off the ground.
		astray = maxf(astray, maxf(at.y - CraftBall.RING_Y, -0.95 - at.y))
		var most := 1.27 + (Accretion.ASIDE_MOST if _may_step(places.size(), at, gun.global_basis.get_euler().y) else 0.0)
		astray = maxf(astray, maxf(1.05 - at.length(), at.length() - most))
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


class Sweep extends RefCounted:
	var poses := 0
	var struck := {}
	var deepest := 0.0
	var adrift := 0.0
	var fewest := INF
	var low := INF
	var lowest := ""


# Turns the gun all the way round past these parts. Without `whole` only the third part is measured, against the ground.
func _sweep(pod: Node3D, held: Accretion, parts: Array, whole := true) -> Sweep:
	held.show_build(0.0, parts, [])
	var left := SETTLE_S if whole else 0.0
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()
	for piece in held.pieces():
		piece.scale = Vector3.ONE
	var gun: MeshInstance3D = pod.find_child("Gun", true, false)
	var ring: Node3D = pod.get_node("WeaponRing")
	var seen := Sweep.new()
	var steps := GUN_STEPS if whole else LOW_STEPS
	for step in steps:
		var turn := TAU * step / steps
		ring.basis = Basis(Vector3.UP, turn)
		await process_frame
		await process_frame
		seen.adrift = maxf(seen.adrift, absf(angle_difference(gun.global_basis.get_euler().y, turn)))
		var room: Dictionary[Vector2i, Vector2] = {}
		if whole:
			room = _room_of(gun)
			seen.fewest = minf(seen.fewest, room.size())
		var measured: Array[int] = [2]
		if whole:
			measured.assign(range(held.piece_count()))
		for i: int in measured:
			seen.poses += 1
			for view: MeshInstance3D in held.pieces()[i].find_children("*", "MeshInstance3D", true, false):
				for at in _corners(view):
					if at.y < seen.low:
						seen.low = at.y
						seen.lowest = "%s in place %d" % [parts[i], i]
			if whole:
				var deep := _depth_in(room, held.pieces()[i])
				seen.deepest = maxf(seen.deepest, deep)
				if deep > SKIN_M:
					seen.struck[parts[i]] = seen.struck.get(parts[i], 0) + 1
	return seen


# The gun runs round on the ring the parts stand on. The tallest parts are the first to be in its way.
func _look_at_gun() -> void:
	var painter := HeroAssets.new()
	root.add_child(painter)
	var tuning := Tuning.new()
	var _known := tuning.apply_args(PackedStringArray(["--ball-look=" + CraftBall.LOOK]))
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
	var mixed := range(0, Parts.ids().size(), EVERY).map(func(i: int) -> String: return Parts.ids()[i])
	var sets: Dictionary[String, Array] = {"the tallest parts": tall, "every fourth part": mixed}
	var grazes: Dictionary[String, Dictionary] = {"the tallest parts": {}, "every fourth part": GRAZES}
	for which: String in sets:
		var seen := await _sweep(pod, held, sets[which].slice(0, Accretion.MAX_PIECES))
		var _turned := checks.check("%s: the gun is turned all the way round while it is measured" % which, seen.adrift < 0.01 and seen.fewest > 100, "%.3f rad off, %d cells at least" % [seen.adrift, seen.fewest])
		var over := seen.struck.keys().filter(func(id: String) -> bool: return seen.struck[id] > grazes[which].get(id, 0))
		var _clear := checks.check("%s: none stands in the gun, whichever way it points" % which, seen.poses == Accretion.MAX_PIECES * GUN_STEPS and over.is_empty() and seen.deepest < GRAZE_M, "%s of %d poses, %.3f m deep" % [seen.struck, seen.poses, seen.deepest])
		var _above := checks.check("%s: none touches the ground" % which, seen.low > GROUND_M, "%.3f m from the middle, %s" % [seen.low, seen.lowest])
	for part: String in LOW:
		var seen := await _sweep(pod, held, tall.filter(func(id: String) -> bool: return id != part).slice(0, 2) + [part], false)
		var _above := checks.check("%s at the bottom stays off the ground, whichever way the gun points" % part, seen.adrift < 0.01 and seen.poses == LOW_STEPS and seen.low > GROUND_M, "%.3f m from the middle" % seen.low)
	_look_at_return(held, ball.global_basis, tall.slice(0, Accretion.MAX_PIECES))
	var lowest := tall.filter(func(id: String) -> bool: return id not in LOW).slice(0, HELD - 1)
	var _at := lowest.insert(2, "halo_rig")
	_look_at_slopes(pod, held, lowest)
	ball.free()
	painter.free()


func _slope(steep: float, way: float) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(way)) * Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(steep))


# The ball comes to rest on this slope the way it does in a run, without a frame of waiting.
func _stand_on(pod: Node3D, craft: CraftBall, normal: Vector3) -> void:
	for again in 2:
		var _bank := HeroAssets.update_carrier_bank(pod, normal, 100.0)
	craft.settle()


# How far any part turned, in degrees, at the largest of these steps from one slope to the next.
func _largest_turn(pod: Node3D, craft: CraftBall, held: Accretion, normals: Array[Vector3]) -> float:
	var most := 0.0
	var before: Array[Quaternion] = []
	for normal in normals:
		_stand_on(pod, craft, normal)
		var now: Array[Quaternion] = []
		for piece in held.pieces():
			now.append(piece.global_basis.get_rotation_quaternion())
		for i in before.size():
			most = maxf(most, rad_to_deg(before[i].angle_to(now[i])))
		before = now
	return most


# On a slope the ground comes up at the side. The parts lean away from it, and stand level again after it.
func _look_at_slopes(pod: Node3D, held: Accretion, parts: Array) -> void:
	var craft: CraftBall = pod.get_node(CraftBall.NODE_NAME)
	var ring: Node3D = pod.get_node("WeaponRing")
	held.show_build(0.0, parts, [])
	for piece in held.pieces():
		piece.scale = Vector3.ONE
	var deepest: Dictionary[float, float] = {}
	var worst: Dictionary[float, String] = {}
	var off := 0.0
	for gun_way in GUN_WAYS:
		_stand_on(pod, craft, Vector3.UP)
		ring.basis = Basis(Vector3.UP, TAU * gun_way / GUN_WAYS)
		craft.settle()
		var before: Array[Vector3] = []
		for piece in held.pieces():
			before.append(piece.global_position)
		for steep in SLOPES:
			for facing in FACINGS:
				var normal := _slope(steep, 360.0 * facing / FACINGS)
				_stand_on(pod, craft, normal)
				for i in held.piece_count():
					for view: MeshInstance3D in held.pieces()[i].find_children("*", "MeshInstance3D", true, false):
						for at in _corners(view):
							var reach := -(at - pod.global_position).dot(normal)
							if reach > deepest.get(steep, 0.0):
								deepest[steep] = reach
								worst[steep] = parts[i]
		_stand_on(pod, craft, Vector3.UP)
		for i in before.size():
			off = maxf(off, held.pieces()[i].global_position.distance_to(before[i]))
	for steep in SLOPES:
		var _above := checks.check("on a slope of %d degrees no part is in the ground" % steep, held.piece_count() == HELD and deepest.get(steep, INF) <= -GROUND_M + TOUCH_M, "%.3f m from the middle, %s" % [deepest.get(steep, INF), worst.get(steep, "")])
	var _back := checks.check("back on level ground the parts are where they were", held.piece_count() == HELD and off < 0.001, "%.4f m off" % off)
	var round_it: Array[Vector3] = []
	for way in 361:
		round_it.append(_slope(45.0, way))
	var turned := _largest_turn(pod, craft, held, round_it)
	var _smooth := checks.check("no part jumps while the slope turns under the ball", turned > 0.0 and turned < JUMP_DEG, "%.2f degrees at one degree" % turned)
	var up_it: Array[Vector3] = []
	for half in 181:
		up_it.append(_slope(half * 0.5, 30.0))
	turned = _largest_turn(pod, craft, held, up_it)
	var _steady := checks.check("no part jumps while the slope gets steeper", turned > 0.0 and turned < JUMP_DEG, "%.2f degrees at half a degree" % turned)
	_stand_on(pod, craft, Vector3.UP)


# The old rolling ball may still send its last level after the parts have left the ring. They come back to the same places.
func _look_at_return(held: Accretion, level: Basis, parts: Array) -> void:
	held.show_build(0.0, parts, [])
	for piece in held.pieces():
		piece.scale = Vector3.ONE
	held.hold_level(level, 0.0)
	var before: Array[Vector3] = []
	for piece in held.pieces():
		before.append(piece.global_position)
	held.leave_ring()
	held.hold_level(level, 0.0)
	var late := held.pieces().filter(func(piece: Node3D) -> bool: return piece.has_meta(Accretion.INNER_EDGE)).size()
	held.stand_on_ring(CraftBall.RING_R, CraftBall.RING_Y)
	held.hold_level(level, 0.0)
	var off := 0.0
	for i in before.size():
		off = maxf(off, held.pieces()[i].global_position.distance_to(before[i]))
	var _back := checks.check("parts that left the ring come back to the same places", before.size() == Accretion.MAX_PIECES and late >= Accretion.LEAD_PIECES and off < 0.001, "%.3f m off, %d measured in between" % [off, late])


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
