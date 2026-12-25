extends SceneTree

# smoke: fixed-fps=60
# What counts in the Islands' last fight and what does not: a drum answers a blow with a dead thud, a wheel shows how many
# ropes it still leads to, and the wheel to take is named as a place to go to.
# PLANT --plant-mute -> [a ball that runs into the drum has hit it]
# PLANT --plant-touchy -> [a ball that rolls by has not hit it]
# PLANT --plant-kept -> [each wheel has a hoop for each rope it leads to]
# PLANT --plant-loose -> [every hoop is held by an iron of its wheel]
# PLANT --plant-flank -> [the flanks of the ring are free for the high sign]
# PLANT --plant-deaf -> [the high sign of a wheel that runs hears how far the ball is]
# PLANT --plant-early -> [the high sign stands bare until the wheels are started]
# PLANT --plant-gone -> [the posts stay in the park when the fight is over]
# PLANT --plant-stuck -> [the high sign runs as long as its wheel leads to a rope]
# PLANT --plant-shut -> [every part of the big wheels opens before the camera]
# PLANT --plant-bright -> [a wheel that takes nobody is dark]
# PLANT --plant-dumb -> [only the rope that is to be cut is taut]
# PLANT --plant-yarns-stay -> [what a rope sheds is gone when the rope is thin]
# PLANT --plant-swell -> [a lump runs up the rope that is to be cut]
# PLANT --plant-gap -> [a lump is to be seen on the rope to cut at every moment]
# PLANT --plant-late -> [the first lump leaves the foot when the rope is called]
# PLANT --plant-aside -> [the hoops hang on the park's own rings]

const T := preload("res://tests/support/t.gd")
const Winch := preload("res://src/combat/island_winch.gd")
const Moorings := preload("res://src/combat/island_moorings.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

class Sign extends Node3D:
	var runs := false

	var away := INF

	func run(on: bool) -> void:
		runs = on

	func break_at(_point: Vector3) -> void:
		pass

	func ball_away(metres: float) -> void:
		away = metres

class Floor:
	func height(_x: float, _z: float) -> float:
		return 0.0

var t := T.new("isle_reads_test")
var world: Node3D


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	physics_interpolation = false
	world = Node3D.new()
	root.add_child(world)
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(4000, 2, 4000)
	deck.add_child(plate)
	deck.position.y = -1.0
	world.add_child(deck)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _drum(hz)
	Engine.physics_ticks_per_second = rate
	_calls()
	for hz in [60, 90, 120]:
		_always_a_lump(hz)
	_wheels()
	_wheel_houses()
	quit(t.verdict())


# Real balls against the real solid. How often did one of them hit it?
func _drum(hz: int) -> void:
	var winch := Winch.new()
	winch.build(null)
	world.add_child(winch)
	winch.position = Vector3.UP * Winch.MIDDLE_M
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	ball.source = Intent.Scripted.new()
	ball.setup(Tuning.new(), events, Vector3(60, 1, 0))
	for row: Array in [["runs into the drum", Vector3(0, 0, 30), Vector3.FORWARD * 20.0, true], ["comes from the side", Vector3(-32, 0, 1), Vector3.RIGHT * 14.0, true],
			["rolls by", Vector3(18.0, 0, 30), Vector3.FORWARD * 20.0, false], ["stands beside it", Vector3(0, 0, 16), Vector3.ZERO, false],
			["lands beside it", Vector3(17.0, 9, 0), Vector3.ZERO, false]]:
		ball.reset_to(row[1] + Vector3.UP * Tuning.RADIUS * 1.05, row[2])
		await physics_frame
		var before: Vector3 = ball.state.velocity
		var met := 0
		for tick in 2 * hz:
			await physics_frame
			var now: Vector3 = ball.state.velocity
			met += int(winch.was_hit(ball.shown_position(), before, now))
			before = now
		if T.plant_active("--plant-mute"):
			met = 0
		if T.plant_active("--plant-touchy"):
			met += 1
		t.check("a ball that %s has %s hit it (%d Hz)" % [row[0], "" if row[3] else "not", hz], (met > 0) == row[3], "%d times" % met)
	ball.free()
	events.free()
	winch.free()


# The big wheels by the park's cables, on the park's own ground: how high a deck lies decides where one stands. The two
# starting rings have covered wheels of their own, and smash_groups_test sees to those.
func _wheel_houses() -> void:
	var stood := Node3D.new()
	root.add_child(stood)
	var land = Terrain.new(Park.new())
	land.build(stood)
	var map = land.maps[0]
	for wheel: Dictionary in Islands.WHEELS:
		var foot := Vector2(wheel.mouth.x, wheel.mouth.z)
		t.check("a covered wheel of the park's own stands by the starting ring (%s)" % wheel.first, map.park["smash_rows"].any(func(row: Dictionary) -> bool:
			return row.has("wheel") and foot.distance_to(Vector2(row["wheel"][0], row["wheel"][1])) < 40.0))
	var wheels := Scenery.build_park(stood, map, null, land.ground_callable(1)).find_child("HdBullwheels", true, false)
	if t.check("big wheels stand by the other cables", wheels != null and wheels.get_child_count() > 0):
		var looked := 0
		var shut: Array[String] = []
		for view: MultiMeshInstance3D in wheels.get_children():
			for s in view.multimesh.mesh.get_surface_count():
				var look: Material = view.material_override if view.material_override != null else view.multimesh.mesh.surface_get_material(s)
				looked += 1
				if T.plant_active("--plant-shut") and s == 0:
					look = StandardMaterial3D.new()
				if not (look is ShaderMaterial and "chase_cut(" in look.shader.code):
					shut.append("%s %d" % [view.name, s])
		t.check("every part of the big wheels opens before the camera", looked >= 5 and shut.is_empty(), "%d looked at, shut: %s" % [looked, shut])
	stood.free()


# The one rope that is to be cut pulls taut and stays so. The others hang slack and nothing runs up them.
func _calls() -> void:
	var ropes := Moorings.new()
	world.add_child(ropes)
	ropes.build(Floor.new(), Islands.FEET, Islands.TOPS)
	var cords := func(index: int): return ropes.get_node("Braid%d/Cords" % (index + 1))
	var shed := ropes.find_children("Shed*", "CPUParticles3D", true, false)
	for called in [1, 2, -1]:
		ropes.call_rope(called)
		for k in 20:
			ropes.advance(0.1)
		var least := [1.0, 1.0, 1.0]
		var most := [0.0, 0.0, 0.0]
		var ran := [0, 0, 0]
		var untrue := 0
		for k in 60:
			ropes.advance(0.1)
			var runs := false
			for i in 3:
				var alive: float = 0.0 if T.plant_active("--plant-dumb") else cords.call(i).alive()
				least[i] = minf(least[i], alive)
				most[i] = maxf(most[i], alive)
				var lump: bool = cords.call(i).lump_height() > -INF or T.plant_active("--plant-swell")
				ran[i] += int(lump)
				runs = runs or lump
				# Slack or taut, the fight takes the rope for where it is drawn.
				var slack: Vector3 = ropes.sag_of(i, 90.0)
				untrue += int((slack.length() > 3.0) != (i != called))
			untrue += int(shed.any(func(part: CPUParticles3D) -> bool: return part.emitting != runs))
		t.eq("only the rope that is to be cut is taut, at every moment (%d)" % called, [least, most].map(func(row: Array) -> Array: return row.map(func(v: float) -> bool: return v > 0.99)),
				[[called == 0, called == 1, called == 2], [called == 0, called == 1, called == 2]])
		t.check("a lump runs up the rope that is to be cut, and up no other (%d)" % called,
				range(3).all(func(i: int) -> bool: return ran[i] == (60 if i == called else 0)), str(ran))
		t.eq("the slack ropes sag, and dust flies only where a lump runs (%d)" % called, untrue, 0)
	# The ball rolls along beside the called rope with the lens behind it: the rope is thin, and so is what it sheds.
	var lens := Camera3D.new()
	world.add_child(lens)
	lens.make_current()
	ropes.call_rope(1)
	var bits: CPUParticles3D = shed.filter(func(part: CPUParticles3D) -> bool: return part.mesh is PrismMesh)[0]
	var sizes: Array[float] = []
	for far: float in [400.0, 16.0]:
		var up := (Islands.slice_at(1, 110.0) - Islands.slice_at(1, 90.0)).normalized()
		lens.position = Islands.slice_at(1, 90.0) + up.cross(Vector3.UP).normalized() * far
		cords.call(1).heed(lens.position + up * 8.0, up)
		for k in 20:
			ropes.advance(0.1)
		sizes.append(1.0 if T.plant_active("--plant-yarns-stay") else bits.scale_amount_max)
	t.check("what a rope sheds is gone when the rope is thin", sizes[0] > 0.9 and sizes[1] < 0.01, str(sizes))
	lens.free()
	ropes.call_rope(1)
	ropes.part_braid(1, Islands.slice_at(1, 90.0), Vector3.RIGHT)
	for k in 20:
		ropes.advance(0.1)
	t.check("a rope that is gone calls nobody", cords.call(1).alive() == 0.0 and cords.call(1).lump_height() == -INF)
	ropes.free()


# A minute on each rope as it hangs in the fight. A lump is to be seen where the rope is above the bowl, out of the hole in
# the winch's lid and not yet in the throat of the eye. There it has its full size.
func _always_a_lump(hz: int) -> void:
	for called in 3:
		var ropes := Moorings.new()
		world.add_child(ropes)
		ropes.build(Floor.new(), Islands.FEET, Islands.TOPS, Islands.HOLDS)
		var cords: Array = range(3).map(func(i: int): return ropes.get_node("Braid%d/Cords" % (i + 1)))
		if T.plant_active("--plant-gap"):
			cords[called].every_s = 3.0
		for k in hz:
			ropes.advance(1.0 / hz)
		ropes.call_rope(called)
		for k in hz / 2 if T.plant_active("--plant-late") else 1:
			ropes.advance(1.0 / hz)
		var paint: ShaderMaterial = cords[called].material_override
		var foot: Vector3 = paint.get_shader_parameter("foot")
		var head: Vector3 = paint.get_shader_parameter("head")
		var first: float = cords[called].lump_height()
		t.check("the first lump leaves the foot when the rope is called (rope %d, %d Hz)" % [called + 1, hz],
				first >= foot.y and first < lerpf(foot.y, head.y, 0.02), "%.1f m up" % (first - foot.y))
		for k in 2 * hz:
			ropes.advance(1.0 / hz)
		var up := (head - foot).normalized().y
		var low := maxf(46.0, foot.y + 14.6 * up)
		var high := head.y - 18.0 * up
		var bare := 0
		var elsewhere := 0
		for tick in 60 * hz:
			ropes.advance(1.0 / hz)
			var thickest := 1.0
			var y := low
			while y <= high and thickest < 1.55:
				thickest = maxf(thickest, cords[called].swell_at(y))
				y += 2.5 * up
			bare += int(thickest < 1.55)
			for i in 3:
				elsewhere += int(i != called and (cords[i].lump_height() > -INF or cords[i].alive() > 0.0))
		t.eq("a lump is to be seen on the rope to cut at every moment of a minute (rope %d, %d Hz)" % [called + 1, hz], bare, 0)
		t.eq("a slack rope never has one (rope %d is called, %d Hz)" % [called + 1, hz], elsewhere, 0)
		ropes.free()


# An iron passes over each hoop and a bow goes round its rope, and no iron stands in the way through the ring.
func _irons(ropes: Node) -> void:
	for wheel: Dictionary in Islands.WHEELS:
		var irons: MeshInstance3D = null
		for view: MeshInstance3D in ropes.find_children("HoopIrons*", "MeshInstance3D", true, false):
			if view.global_position.distance_to(wheel.mouth) < 0.01:
				irons = view
		var points: PackedVector3Array = irons.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var inner := INF
		var beside := 9.0 if T.plant_active("--plant-flank") else 0.0
		for p in points:
			inner = minf(inner, Vector2(p.x, p.y).length())
			beside = maxf(beside, absf(p.x))
		t.check("the flanks of the ring are free for the high sign (%s)" % wheel.first, beside < 6.0, "%.2f m" % beside)
		t.check("no iron stands in the way through the ring (%s)" % wheel.first, inner > 7.0, "%.2f m" % inner)
		for index: int in wheel.ropes:
			var hoop: Node3D = ropes.get_node("Hoop%d" % (index + 1))
			var z: float = (irons.global_transform.affine_inverse() * hoop.global_position).z + (9.0 if T.plant_active("--plant-loose") else 0.0)
			var over := false
			var under := false
			for p in points:
				var r := Vector2(p.x, p.y).length()
				over = over or (absf(p.z - z) < 1.3 and r > Moorings.HOOP_R + Moorings.HOOP_THICK_M)
				under = under or (absf(p.z - z) < 1.3 and r < Moorings.HOOP_R - 0.7 * Moorings.HOOP_THICK_M)
			t.check("every hoop is held by an iron of its wheel (hoop %d)" % (index + 1), over and under)


func _wheels() -> void:
	var machines := Contraptions.new()
	root.add_child(machines)
	machines.setup(ParkMap.new("res://src/world/park/park_islands.json"),
			func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, 46.0 + lift, z), 24.0, 26.0)
	var driver := Islands.new()
	var ropes := Moorings.new()
	world.add_child(ropes)
	ropes.build(Floor.new(), Islands.FEET, Islands.TOPS)
	ropes.hang_hoops(Islands.WHEELS)
	var signs := {}
	for wheel: Dictionary in Islands.WHEELS:
		signs[wheel.first] = Sign.new()
		ropes.hang_sign(wheel.first, signs[wheel.first])
		t.check("the high sign stands bare until the wheels are started (%s)" % wheel.first, not signs[wheel.first].runs and not T.plant_active("--plant-early"))
	ropes.start_signs()
	_irons(ropes)
	for wheel: Dictionary in Islands.WHEELS:
		var ring := machines.find_child(wheel.first + "_ShackleRing", true, false) as Node3D
		var mouth: Vector3 = wheel.mouth + (Vector3.RIGHT * 3.0 if T.plant_active("--plant-aside") else Vector3.ZERO)
		var turned := absf(ring.global_basis.z.normalized().dot(wheel.way.normalized()))
		t.check("the hoops hang on the park's own rings (%s)" % wheel.first, ring.global_position.distance_to(mouth) < 0.01 and turned > 0.999, "%.4f" % turned)
	for cut in [-1, 2, 1, 0]:
		if cut >= 0:
			driver.gone[cut] = true
			ropes.part_braid(cut, Islands.slice_at(cut, 90.0), Vector3.RIGHT)
		driver.run_cables(machines)
		for k in 20:
			ropes.advance(0.1)
		if driver.cuts() == Islands.FEET.size():
			break
		for wheel: Dictionary in Islands.WHEELS:
			var left: int = wheel.ropes.filter(func(i: int) -> bool: return not driver.gone[i]).size()
			var seen: int = wheel.ropes.filter(func(i: int) -> bool: return (ropes.get_node("Hoop%d" % (i + 1)) as Node3D).visible).size()
			if T.plant_active("--plant-kept"):
				seen = wheel.ropes.size()
			t.eq("each wheel has a hoop for each rope it leads to (%s, %s gone)" % [wheel.first, driver.gone], seen, left)
			signs[wheel.first].away = INF
			ropes.pose(Vector3.UP * 100.0, wheel.mouth + Vector3.BACK * 40.0, driver.gone, 0, false, null)
			t.eq("the high sign of a wheel that runs hears how far the ball is (%s, %s gone)" % [wheel.first, driver.gone],
					absf(signs[wheel.first].away - 40.0) < 0.01 and not T.plant_active("--plant-deaf"), left > 0)
			t.eq("the high sign runs as long as its wheel leads to a rope (%s, %s gone)" % [wheel.first, driver.gone],
					signs[wheel.first].runs or T.plant_active("--plant-stuck"), left > 0)
			var ring := machines.find_child(wheel.first + "_ShackleRing", true, false) as Node3D
			var over: Material = (ring.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_overlay
			var laid: String = over.shader.resource_path.get_file() if over is ShaderMaterial else ""
			if T.plant_active("--plant-bright") and laid.begins_with("ring_dark"):
				laid = ""
			t.check("a wheel that takes nobody is dark, one that runs is bare (%s, %s gone)" % [wheel.first, driver.gone],
					laid == ("" if left > 0 else "ring_dark.gdshader"), laid)
	var events := Events.new()
	root.add_child(events)
	ropes.leave_signs(machines, events.stage_entered)
	ropes.free()
	var left := get_nodes_in_group(Moorings.SIGN_GROUP).filter(func(board: Node) -> bool: return not board.runs and not T.plant_active("--plant-gone"))
	t.eq("the posts stay in the park when the fight is over, bare", left.size(), 2)
	events.stage_entered.emit(5, false)
	t.eq("they go when the park is entered again", get_nodes_in_group(Moorings.SIGN_GROUP).filter(func(board: Node) -> bool: return not board.is_queued_for_deletion()).size(), 0)
	events.free()
	var again := Moorings.new()
	world.add_child(again)
	again.build(Floor.new(), Islands.FEET, Islands.TOPS)
	again.hang_hoops(Islands.WHEELS)
	for wheel: Dictionary in Islands.WHEELS:
		again.hang_sign(wheel.first, Sign.new())
	t.eq("a new fight takes the old ones away", get_nodes_in_group(Moorings.SIGN_GROUP).filter(func(board: Node) -> bool: return not board.is_queued_for_deletion()).size(), 2)
	machines.free()
	again.free()
