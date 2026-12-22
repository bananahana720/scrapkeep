extends SceneTree

# Kit models laid along the ground (kit_dressing.gd): the length from one point to the other, the face to the right
# of that way, the top leaning back; the Dam's lining lies on its wall, neither buried nor a metre off it; and the
# slot's hook hangs where a ball off the step can take it, grapple rays alone meeting it, drawn or not.

const KitDressing := preload("res://src/world/kit_dressing.gd")
const GraphTool := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const STEP_EDGE := Vector2(16.0, -101.0)
const HIGH_M := 8.0
const OFF_WALL_M := 1.2
const BURIED_M := 0.15

var t := preload("res://tests/support/t.gd").new("kit_dressing_test")


class Slope:
	func height(_x: float, z: float) -> float:
		return z * 0.1


class Baked:
	var grid: PackedFloat32Array

	func height(x: float, z: float) -> float:
		return Terrain.grid_height(grid, x, z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var laid := KitDressing.place({"from": [5, 0], "to": [5, -40], "lean_deg": 20.0}, Slope.new())
	t.check("it runs along the ground", (laid * Vector3(-20, 0, 0)).distance_to(Vector3(5, 0, 0)) < 0.15 and (laid * Vector3(20, 0, 0)).distance_to(Vector3(5, -4, -40)) < 0.15)
	t.check("its face looks to the right of its way", (laid.basis * Vector3.FORWARD).x < -0.9, str(laid.basis * Vector3.FORWARD))
	t.check("its top leans back", (laid * Vector3(0, HIGH_M, 0)).x > 5.0 + 2.0)
	t.check("and is no mirror image", laid.basis.determinant() > 0.99)
	var ground := Baked.new()
	ground.grid = GraphTool.load_bake("res://assets/park/park_dam")["ground"]
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var rows := KitDressing.rows_in(park)
	for row in rows.filter(func(r: Dictionary) -> bool: return float(r.lean_deg) > 0.0):
		var slab := KitDressing.place(row, ground)
		var least := INF
		var most := -INF
		for along in range(-20, 21, 4):
			for up in range(1, int(HIGH_M)):
				var at: Vector3 = slab * Vector3(along, up, 0)
				var x := at.x
				while ground.height(x, at.z) < at.y and x < at.x + 6.0:
					x += 0.05
				if x == at.x:
					while ground.height(x, at.z) > at.y:
						x -= 0.05
				least = minf(least, x - at.x)
				most = maxf(most, x - at.x)
		t.check("%s lies on its wall" % row.id, least > -BURIED_M and most < OFF_WALL_M, "%.2f to %.2f m before it" % [least, most])
	var hook: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r.id == "slot_hook")[0]
	for draw in [true, false]:
		var rig := KitDressing.new()
		root.add_child(rig)
		rig.setup({"terrain": ground}, hook, draw)
		var bites := rig.find_children("*", "StaticBody3D", true, false)
		t.eq("drawn %s: the hook is one hold" % draw, bites.size(), 1)
		var at: Vector3 = rig.transform * (bites[0] as Node3D).position
		var over: float = at.y - ground.height(at.x, at.z)
		t.check("drawn %s: it hangs clear over the slot's floor" % draw, over > 8.0 and over < 20.0, "%.1f m" % over)
		var step := Vector3(STEP_EDGE.x, ground.height(STEP_EDGE.x, STEP_EDGE.y) + 1.0, STEP_EDGE.y)
		t.check("drawn %s: within a rope of the step's edge" % draw, step.distance_to(at) < Tuning.new().f("rope_range"), "%.1f m" % step.distance_to(at))
		t.eq("drawn %s: only grapple rays meet it" % draw, bites[0].collision_layer, Augments.GRAPPLE_HANDLE_MASK)
		await physics_frame
		await physics_frame
		var eye := step + Vector3(0, 3, -8)
		var aim := Augments.grapple_target(rig.get_world_3d().direct_space_state, eye, eye.direction_to(at), step, 45.0, 4.0,
			Augments.WORLD_MASK, false)
		t.check("drawn %s: a grapple aimed from the step takes it" % draw, aim.get("body") == bites[0], str(aim))
		rig.free()
	quit(t.verdict())
