extends SceneTree

# PLANT --plant-lift-zero -> [no ground triangle above drawn deck on 0.5m grid]
# PLANT --plant-flat-high -> [drawn deck at most 0.30m above ground where slope < 35 deg]
# Guards draped concrete decks that receive weir_apron.tres via SpillwayScenery.SANDED_DRAPE_RECIPES:
#   (a) drawn skin_lift minus solid surface is at most 0.3 m;
#   (b) on a 0.5 m grid across every deck triangle, no ground height sits above the drawn deck;
#   (c) wherever ground slope is flatter than 35 deg, drawn deck sits at most 0.30 m above ground.

const Terrain := preload("res://src/world/terrain.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const T := preload("res://tests/support/t.gd")

const TABLE := {"DEFS": [{"stage": 1, "world": 1, "map": "park_dam"}]}
const MAX_DRAWN_ABOVE_SOLID_M := 0.30
const FLAT_SLOPE_DEG := 35.0
const GRID_STEP_M := 0.5
const EXPECTED_CHECKS := 3

var _t := T.new("dam_drape_edge_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var plant_zero := "--plant-lift-zero" in OS.get_cmdline_user_args()
	var plant_flat_high := "--plant-flat-high" in OS.get_cmdline_user_args()
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.make_current()
	var terrain := Terrain.new(TABLE)
	terrain.build(world)
	terrain.use(1)
	for _i in 40:
		await physics_frame
		if terrain.rows_ready(1):
			break
	var stage1 := world.find_child("Stage1", true, false) as Node3D
	if stage1 == null:
		stage1 = world
	SpillwayScenery.dress_park_architecture(stage1)
	var park_rows := stage1.find_child("ParkRows", true, false)
	var pr1 := world.get_node_or_null("ParkRender1")
	var t3d_data = pr1.get("data") if pr1 != null else null
	var h := Callable(terrain, "height")

	var checked_rows := 0
	var worst_lift := -INF
	var bad_lifts := []
	var max_deck_above_ground := -INF
	var flat_over_count := 0
	var max_flat_above_ground := -INF
	var max_flat_at := Vector3.ZERO
	var max_flat_deg := 0.0
	var poke_count := 0
	var worst_poke := -INF
	var worst_poke_at := Vector3.ZERO
	var samples := 0
	var min_clearance := INF

	if park_rows != null:
		for row_node in park_rows.get_children():
			var recipe := String(row_node.get_meta("park_recipe", ""))
			if not (recipe in SpillwayScenery.SANDED_DRAPE_RECIPES):
				continue
			var mi := row_node.get_node_or_null(NodePath(recipe)) as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			checked_rows += 1
			var lift := 0.0 if plant_zero else (float(mi.get_instance_shader_parameter(&"skin_lift")) + (0.20 if plant_flat_high else 0.0))
			for mesh_name: String in [recipe, recipe + "_detail1", recipe + "_detail2"]:
				var vm := row_node.get_node_or_null(NodePath(mesh_name)) as MeshInstance3D
				if vm == null or vm.mesh == null:
					continue
				var vm_lift := 0.0 if plant_zero else float(vm.get_instance_shader_parameter(&"skin_lift"))
				if vm_lift > worst_lift:
					worst_lift = vm_lift
				if vm_lift < 0.0 or vm_lift > MAX_DRAWN_ABOVE_SOLID_M:
					bad_lifts.append("%s=%.3fm" % [mesh_name, vm_lift])
			var pts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
			var ntris := idx.size() / 3 if idx.size() > 0 else pts.size() / 3
			# Build a 0.5 m grid only inside each deck triangle's XZ bbox.
			for t in ntris:
				var i0 := idx[t * 3] if idx.size() > 0 else t * 3
				var i1 := idx[t * 3 + 1] if idx.size() > 0 else t * 3 + 1
				var i2 := idx[t * 3 + 2] if idx.size() > 0 else t * 3 + 2
				var a: Vector3 = mi.global_transform * pts[i0]
				var b: Vector3 = mi.global_transform * pts[i1]
				var c: Vector3 = mi.global_transform * pts[i2]
				var n := (b - a).cross(c - a).normalized()
				if absf(n.y) < 0.45:
					continue
				# 0.5 m grid inside triangle XZ bounds.
				var min_x := floorf(minf(a.x, minf(b.x, c.x)) / GRID_STEP_M) * GRID_STEP_M
				var max_x := ceilf(maxf(a.x, maxf(b.x, c.x)) / GRID_STEP_M) * GRID_STEP_M
				var min_z := floorf(minf(a.z, minf(b.z, c.z)) / GRID_STEP_M) * GRID_STEP_M
				var max_z := ceilf(maxf(a.z, maxf(b.z, c.z)) / GRID_STEP_M) * GRID_STEP_M
				var denom := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
				if absf(denom) < 0.0001:
					continue
				var gx := min_x
				while gx <= max_x + 0.001:
					var gz := min_z
					while gz <= max_z + 0.001:
						var w0 := ((b.z - c.z) * (gx - c.x) + (c.x - b.x) * (gz - c.z)) / denom
						var w1 := ((c.z - a.z) * (gx - c.x) + (a.x - c.x) * (gz - c.z)) / denom
						var w2 := 1.0 - w0 - w1
						if w0 >= -0.001 and w1 >= -0.001 and w2 >= -0.001:
							var deck_y := w0 * a.y + w1 * b.y + w2 * c.y + lift
							var ground_y := _ground_at(t3d_data, h, gx, gz)
							var clear := deck_y - ground_y
							var g_deg := _ground_slope_deg(t3d_data, gx, gz)
							samples += 1
							min_clearance = minf(min_clearance, clear)
							max_deck_above_ground = maxf(max_deck_above_ground, clear)
							if g_deg < FLAT_SLOPE_DEG:
								if clear > max_flat_above_ground:
									max_flat_above_ground = clear
									max_flat_at = Vector3(gx, ground_y, gz)
									max_flat_deg = g_deg
								if clear > MAX_DRAWN_ABOVE_SOLID_M:
									flat_over_count += 1
							if clear < 0.0:
								poke_count += 1
								if -clear > worst_poke:
									worst_poke = -clear
									worst_poke_at = Vector3(gx, ground_y, gz)
						gz += GRID_STEP_M
					gx += GRID_STEP_M

	print("dam_drape_edge: rows=%d samples=%d skin_lift=%.3fm max_above_t3d=%.3fm max_flat=%.3fm at %s (%.1fdeg) flat_over=%d min_clearance=%.3fm pokes=%d worst_poke=%.3fm at %s plant_zero=%s plant_flat_high=%s" % [
		checked_rows, samples, worst_lift, max_deck_above_ground, max_flat_above_ground, max_flat_at, max_flat_deg, flat_over_count, min_clearance, poke_count, worst_poke if poke_count > 0 else 0.0, worst_poke_at, plant_zero, plant_flat_high])
	_t.check("(a) drawn surface minus solid surface is at most %.2fm" % MAX_DRAWN_ABOVE_SOLID_M,
			checked_rows > 0 and samples > 0 and worst_lift >= 0.0 and worst_lift <= MAX_DRAWN_ABOVE_SOLID_M and bad_lifts.is_empty(),
			"rows=%d samples=%d worst_lift=%.3fm bad=%s" % [checked_rows, samples, worst_lift, bad_lifts])
	_t.check("(b) no ground triangle above drawn deck on 0.5m grid",
			checked_rows > 0 and samples > 0 and poke_count == 0,
			"samples=%d pokes=%d min_clearance=%.3fm worst_poke=%.3fm at %s" % [samples, poke_count, min_clearance, worst_poke if poke_count > 0 else 0.0, worst_poke_at])
	_t.check("(c) drawn deck at most %.2fm above ground where slope < %.0f deg" % [MAX_DRAWN_ABOVE_SOLID_M, FLAT_SLOPE_DEG],
			checked_rows > 0 and samples > 0 and flat_over_count == 0 and max_flat_above_ground <= MAX_DRAWN_ABOVE_SOLID_M,
			"flat_over=%d max_flat=%.3fm at %s (%.1fdeg)" % [flat_over_count, max_flat_above_ground, max_flat_at, max_flat_deg])
	world.free()
	_t.eq("expected check count", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())


static func _ground_at(t3d_data, h: Callable, x: float, z: float) -> float:
	if t3d_data != null:
		var ty: float = t3d_data.get_height(Vector3(x, 0.0, z))
		if not is_nan(ty):
			return ty
	return float(h.call(x, z))


static func _ground_slope_deg(t3d_data, x: float, z: float) -> float:
	if t3d_data == null:
		return 0.0
	var e := GRID_STEP_M
	var hx0: float = t3d_data.get_height(Vector3(x - e, 0.0, z))
	var hx1: float = t3d_data.get_height(Vector3(x + e, 0.0, z))
	var hz0: float = t3d_data.get_height(Vector3(x, 0.0, z - e))
	var hz1: float = t3d_data.get_height(Vector3(x, 0.0, z + e))
	if is_nan(hx0) or is_nan(hx1) or is_nan(hz0) or is_nan(hz1):
		return 0.0
	var dx := (hx1 - hx0) / (2.0 * e)
	var dz := (hz1 - hz0) / (2.0 * e)
	return rad_to_deg(atan(sqrt(dx * dx + dz * dz)))
