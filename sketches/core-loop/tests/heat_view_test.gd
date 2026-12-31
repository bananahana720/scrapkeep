extends SceneTree

# PLANT --plant-kerb -> [a hearth is level with the ground]
# PLANT --plant-new-steam -> [steam makes nothing new]
# PLANT --plant-dark-hall -> [light falls into the hall from both sides and from above]
# PLANT --plant-wide-fire -> [the drawn edge of a fire on level ground is where it begins to burn]

# What the player sees follows what the heat works do (presentation/heat_view.gd): glass that let go is gone and comes
# back, a gate opens, a burst kiln leaves its stump, a fuse turns black, and a kiln that is fired lights up. Under a glass roof
# there is light on the floor, and nothing stands on it.

const T := preload("res://tests/support/t.gd")
const Works := preload("res://src/world/heat_works.gd")
const View := preload("res://src/presentation/heat_view.gd")
const Beds := preload("res://src/presentation/heat_beds.gd")
const Hearths := preload("res://src/presentation/hearths.gd")
const Kilns := preload("res://src/presentation/kiln_bodies.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# So near to the drawn edge of a fire it is decided whether it burns.
const EDGE_M := 0.15
# No place of the edge is farther from a flame than this.
const FLAME_NEAR_M := 2.2
# The glass hall as park_kilns.json has it: its roof panes, and half of the floor that is the ball's.
const ROOF := {"size": [78, 1, 22.8], "y": 24.4, "along": [-34.6, -11.5, 11.5, 34.5]}
const FLOOR_HALF_M := 30.0
# Over the floor, what hangs begins higher than this.
const OVER_HEAD_M := 7.0


class Ball extends RefCounted:
	var at := Vector3(0, 1, -40)
	var state := {"velocity": Vector3.ZERO}
	var kit = null

	func ball_position() -> Vector3:
		return at

	func shown_position() -> Vector3:
		return at


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("heat_view_test")
	var strays := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var ball := Ball.new()
	var works := Works.new()
	root.add_child(works)
	works.setup(ball, [{"kind": "melt", "id": "pane", "at": [0, 1, 0], "size": [8, 1, 8], "back_s": 1, "form": "glass"},
		{"kind": "fuse", "id": "fuse", "points": [[0, 1, -40], [0, 1, -60], [0, 1, -80]], "opens": "gate"},
		{"kind": "gate", "id": "gate", "at": [50, 1, 0], "size": [4, 4, 1]},
		{"kind": "bottle", "id": "bottle", "at": [100, 13, 0], "size": [22, 26, 22], "shots": 1},
		{"kind": "firing", "id": "firing", "of": [["bottle"]], "every_s": [300, 301], "rise_s": 1, "for_s": 1},
		{"kind": "bubble", "id": "bubble", "at": [0, 1.5, 300], "size": [2, 3, 2], "back_s": 9},
		{"kind": "eye", "id": "eye", "at": [200, 0, 0], "size": [30, 1, 30]}])
	works.set_physics_process(false)
	var view := View.new()
	root.add_child(view)
	view.show_works(ball, works)
	var pictures := works.get_child(works.get_child_count() - 1).get_children()
	var go := func(seconds: float) -> void:
		for i in int(seconds * 60.0):
			works.step(1.0 / 60.0)
		view._process(1.0 / 60.0)
	var kiln: Kilns = pictures[3]
	var outside: MeshInstance3D = kiln.get_node("Crown/CrownOut0")
	go.call(0.1)
	t.check("cold, all of it stands", pictures[0].visible and pictures[2].visible and kiln.get_node("Crown").visible)
	t.check("and the fuse is wax", View.burnt_bits(works.rows[1]) == 0)
	t.check("everything made for the picture is in it", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == strays)
	ball.at = Vector3(100, 1, 0)
	go.call(0.1)
	t.check("whoever is inside a kiln sees out", not outside.visible)
	ball.at = Vector3(0, 1, -40)
	go.call(0.1)
	t.check("and from outside it stands again", outside.visible)
	works.glow.value = 1.0
	go.call(0.1)
	t.check("a lit fuse is black behind the spark", View.burnt_bits(works.rows[1]) == 1)
	ball.at = Vector3(0, 2, 0)
	go.call(0.1)
	t.check("a hot ball makes the glass go", not pictures[0].visible)
	ball.at = Vector3(0, 1, 200)
	go.call(2.0)
	t.check("then it is back, and the gate is open", pictures[0].visible and not pictures[2].visible)
	var belt: MeshInstance3D = kiln.get_node("Hoops/Belt_3")
	var cold: float = belt.get_instance_shader_parameter("heat")
	works.rows[4].due = 0.0
	go.call(1.5)
	t.check("a fired kiln glows", cold == 0.0 and belt.get_instance_shader_parameter("heat") == 1.0)
	var dark := _shine(pictures[5].material_override)
	works.beat_struck(2)
	view._process(1.0 / 60.0)
	t.check("a beat lights the eye", _shine(pictures[5].material_override) > dark * 5.0)
	# A ball goes by a bubble, first beside it and then into it.
	ball.at = Vector3(3.5, 1, 296)
	view._process(1.0 / 60.0)
	for i in 20:
		ball.at.z += 0.4
		view._process(1.0 / 60.0)
	var glass: GeometryInstance3D = pictures[4]
	var push: Variant = glass.get_instance_shader_parameter("push")
	var _aside := t.check("hot glass swings aside from a ball that goes by", push is Vector3 and push.x < -0.03, str(push))
	var puffs := _steam(view)
	ball.at = Vector3(0, 1, 300)
	go.call(0.1)
	t.check("a burst bubble is gone", not pictures[4].visible)
	var _steams := t.check("and steams where it was", _steam(view) == puffs + 1, "%d clouds before, %d after" % [puffs, _steam(view)])
	ball.at = Vector3(0, 1, 200)
	works.rows[3].wait = 0.05
	go.call(0.2)
	t.check("a burst kiln leaves its stump", not kiln.get_node("Crown").visible and kiln.get_node("Stump").visible)
	works.reset()
	go.call(0.1)
	t.check("a retry finds everything whole", pictures[0].visible and pictures[2].visible and kiln.get_node("Crown").visible and View.burnt_bits(works.rows[1]) == 0)
	var made := view.get_child_count()
	for i in 5:
		works.thrown.emit(Vector3(i, 1, 0), 1.0, Vector3.UP)
		if T.plant_active("--plant-new-steam"):
			view.add_child(Node3D.new())
	t.check("steam makes nothing new", view.get_child_count() == made)
	_edges(t)
	_hearth(t)
	_hall(t)
	view.queue_free()
	works.queue_free()
	for i in 3:
		await process_frame
	quit(t.verdict())


# What is drawn of a fire ends where it begins to burn, on level ground and on a slope: the coals, and the flames all along
# the inside of their edge. The plant draws it a metre wider.
func _edges(t: T) -> void:
	var slope := func(x: float, z: float) -> float: return 20.0 + 0.2 * x - 0.15 * z
	for row: Dictionary in [{"kind": "fire", "at": [10, 1, 5], "size": [20, 4, 12], "yaw_deg": 30},
			Works.on_ground({"kind": "fire", "at": [40, -60], "size": [16, 4, 12], "yaw_deg": -40, "y": null}, slope)]:
		var where := "on a slope" if row.has("sheet") else "on level ground"
		var ball := Ball.new()
		var works := Works.new()
		works.setup(ball, [row])
		var r: Dictionary = works.rows[0]
		var half: Vector3 = r.size * 0.5
		var drawn := r.duplicate()
		if T.plant_active("--plant-wide-fire"):
			drawn.size = r.size + Vector3(2.0, 0.0, 2.0)
		var feet := Beds.feet(drawn)
		var wrong := 0
		var seen := 0
		var bare := 0
		for p in Beds.edge(drawn, 1.0):
			var out := Vector3(signf(p.x), 0, 0) if absf(p.x) / half.x > absf(p.z) / half.z else Vector3(0, 0, signf(p.z))
			for side: float in [-1.0, 1.0]:
				seen += 1
				works.glow.value = 0.0
				ball.at = r.frame * (p + Vector3.UP * Tuning.RADIUS + out * (Tuning.RADIUS + EDGE_M * side))
				works.step(1.0 / 60.0)
				wrong += int((works.glow.value > 0.0) != (side < 0.0))
			bare += int(not Array(feet).any(func(foot: Vector3) -> bool: return foot.distance_to(p) < FLAME_NEAR_M))
		var _r1 := t.check("the drawn edge of a fire %s is where it begins to burn" % where, seen > 80 and wrong == 0, "%d of %d wrong" % [wrong, seen])
		var _r2 := t.check("flames stand all along it, %s" % where, bare == 0, "%d places without" % bare)
		var _r3 := t.check("and none stands where it does not burn, %s" % where, Array(feet).all(func(foot: Vector3) -> bool: return absf(foot.x) < half.x and absf(foot.z) < half.z))
		var bed := Beds.fire(drawn)
		var coals: ShaderMaterial = bed.material_override
		var half_m: Vector2 = coals.get_shader_parameter("half_m")
		var _r4 := t.check("the coals end there too, %s" % where, half_m.is_equal_approx(Vector2(half.x, half.z)))
		bed.free()
		works.free()


# In a park a fire is a hearth: bricks all round it, bars over it, a coal hole outside, and a ball rolls over all of it.
func _hearth(t: T) -> void:
	var slope := func(x: float, z: float) -> float: return 20.0 + 0.1 * x - 0.08 * z
	var works := Works.new()
	works.setup(null, [Works.on_ground({"kind": "fire", "at": [40, -60], "size": [34, 4, 26], "yaw_deg": -40, "y": null}, slope)])
	var r: Dictionary = works.rows[0]
	var bed := Beds.fire(r, slope)
	var parts := bed.get_node_or_null("Hearth")
	var built: bool = parts != null and parts.get_child_count() >= 5 and (bed.material_override as ShaderMaterial).get_shader_parameter("rooms") == Vector2(Hearths.rooms(r.size))
	var over := Beds.sheet_over(r, slope)
	var rim := 0
	var proud := 0.0
	for at: Transform3D in Hearths.bricks(r.size, over):
		var top: Vector3 = r.frame * (at.origin + Vector3.UP * (0.1 if T.plant_active("--plant-kerb") else 0.0))
		proud = maxf(proud, top.y - slope.call(top.x, top.z))
		rim += int(absf(at.origin.x) > r.size.x * 0.5 or absf(at.origin.z) > r.size.z * 0.5)
	var round_m: float = 2.0 * (r.size.x + r.size.z)
	var _r1 := t.check("a fire in a park is a hearth somebody built", built and rim > round_m / 0.3 and Hearths.hatches(r.size, over).size() >= 2, "%d bricks round %.0f m" % [rim, round_m])
	var _r2 := t.check("a hearth is level with the ground", proud <= 0.1, "%.3f m" % proud)
	bed.free()
	works.free()


# Clouds that have just been let off.
static func _steam(view: Node3D) -> int:
	return (view._clouds as Array).filter(func(one: Dictionary) -> bool: return one.t < 0.3).size()


# How much light a glass gives off, whatever it is painted with.
static func _shine(look: Material) -> float:
	var shaded := look as ShaderMaterial
	return shaded.get_shader_parameter("light") if shaded else (look as BaseMaterial3D).emission_energy_multiplier


# Plant: --plant-dark-hall puts the hall's own lights out.
func _hall(t: T) -> void:
	var rows := ROOF.along.map(func(z: float) -> Dictionary: return {"kind": "melt", "id": "hall_pane", "form": "glass", "at": [0, ROOF.y, z], "size": ROOF.size, "back_s": 6})
	rows.append({"kind": "bubble", "id": "hall_bubble", "at": [0, 1.7, 0], "size": [2, 3.4, 2], "back_s": 9})
	rows.append({"kind": "gate", "id": "hall_bench", "at": [-27, 0.55, -6], "size": [3, 1.1, 9], "form": "post"})
	var works := Works.new()
	root.add_child(works)
	works.setup(Ball.new(), rows)
	works.set_physics_process(false)
	var view := View.new()
	root.add_child(view)
	var ball := Ball.new()
	ball.at = Vector3(0, 1, 0)
	view.show_works(ball, works)
	view._process(1.0 / 60.0)
	var pictures := works.get_child(works.get_child_count() - 1).get_children()
	for i: int in [ROOF.along.size(), ROOF.along.size() + 1]:
		var picture: MeshInstance3D = pictures[i]
		var _r1 := t.check("the %s is a made thing, no ball or box" % works.rows[i].id, not picture.mesh is PrimitiveMesh, picture.mesh.get_class())
	var lights: Array[OmniLight3D] = []
	for on in view.get_children():
		var light := on as OmniLight3D
		if light and light.visible and not T.plant_active("--plant-dark-hall"):
			lights.append(light)
	var dark := 0
	for x: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		for z: float in [-40.0, -20.0, 0.0, 20.0]:
			dark += int(not lights.any(func(light: OmniLight3D) -> bool: return Vector3(x, 0, z).distance_to(light.position) < light.omni_range))
	var _r2 := t.check("light falls into the hall from both sides and from above", dark == 0 and lights.size() >= 5, "%d of 20 places dark, %d lights" % [dark, lights.size()])
	var on_floor := []
	var house := works.find_child("GlassHall", true, false)
	var stands: Dictionary = house.get("stands") if house != null else {}
	for piece: String in stands:
		for box: AABB in stands[piece]:
			if box.position.y < OVER_HEAD_M and box.position.x < FLOOR_HALF_M and box.end.x > -FLOOR_HALF_M:
				on_floor.append("%s at %s" % [piece, box.position])
	var _r3 := t.check("nothing of the house stands on the ball's floor", on_floor.is_empty() and stands.size() >= 4, str(on_floor))
	view.queue_free()
	works.queue_free()
