extends SceneTree

const T := preload("res://tests/support/t.gd")
const Park := preload("res://src/world/park/park_recipes.gd")
const Launch := preload("res://src/world/launch.gd")
const Activity := preload("res://src/world/activity_view.gd")
const Gates := preload("res://src/build/reward_gates.gd")

# The meteor crater recipe, placed whole.
const CRATER_ROW := {"id": "row_crater_ending", "element": "crater_bowl", "recipe": "crater_ending", "budget": "park_large",
	"at": [0.0, 0.0], "y": 0.0, "yaw_deg": 0.0, "size": [359.4, 60.0, 359.4]}

var t := T.new("world_wow_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, 0, z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	for landform in ["slickrock", "sky_island"]:
		_grove(holder, landform)
	var outcrop := {"id": "shelf", "element": "anchor_field", "landform": "slickrock", "at": [0, 0],
		"size": [200, 2, 200], "yaw_deg": 0, "recipe": "anchor_hoodoo", "y": null}
	var field := Park.place_anchor_field(outcrop, holder)
	var near := field.find_children("*", "MultiMeshInstance3D", true, false).filter(func(v): return v.visibility_range_begin == 0)
	var meshes := {}
	for batch in near:
		meshes[batch.multimesh.mesh] = true
	t.check("low shelves keep two silhouettes in four spatial batches", meshes.size() == 2 and near.size() <= 4, str(near.size()))
	var launch := Launch.new()
	holder.add_child(launch)
	launch.setup()
	var slope := func(x: float, z: float) -> float: return x * 0.12 + z * 0.08
	var point := launch.mark_landing(Vector3.UP * 12.0, Vector3(17, 15, -9), slope)
	t.eq("clear flight to the projected mark", launch.landing_rings(), 0)
	var marks := launch.find_children("*", "MeshInstance3D", true, false).filter(func(v): return v.visible)
	if t.eq("one touchdown mark", marks.size(), 1):
		var mark := marks[0] as MeshInstance3D
		t.check("paint follows predicted contact", mark.mesh is ArrayMesh and mark.material_override is ShaderMaterial and mark.position.distance_to(point) < 1.0)
		var error := 0.0
		for p in mark.transform * mark.mesh.get_faces():
			error = maxf(error, absf(p.y - slope.call(p.x, p.z)))
		t.check("mark hugs the slope", error < 0.25, str(error))
		launch.clear_landing()
		t.check("mark clears on arrival", not mark.visible)
	var activity := Activity.new()
	holder.add_child(activity)
	activity.build("ambush_altar", 9.0)
	var post := activity.sign_post.get_node("Lean/Post") as MeshInstance3D
	var picture := activity.sign_post.get_node("Lean/Head/Hinge/Plate/Sheet0") as MeshInstance3D
	var seen := post.is_visible_in_tree() and picture.is_visible_in_tree() and post.mesh.get_surface_count() > 0 and picture.mesh.get_surface_count() > 0
	var pipe: AABB = post.global_transform * post.get_aabb()
	var plate: AABB = picture.global_transform * picture.get_aabb()
	t.check("the site's mast and its picture are there and in sight", seen and activity.sign_post.lamp_lit())
	t.check("the mast stands on the ground and carries the picture", absf(pipe.position.y) < 0.5 and pipe.end.y > plate.position.y, "mast %s, picture %s" % [pipe, plate])
	t.check("the mast is thin and never taller than its sign", pipe.size.x < 1.0 and pipe.end.y <= activity.sign_post.top_height() and activity.sign_post.top_height() < 11.0, "mast %s, picture %s" % [pipe, plate])
	var crater := Park.place(CRATER_ROW, holder)
	var features := {}
	for view: MeshInstance3D in crater.find_children("*", "MeshInstance3D", true, false):
		if view.is_visible_in_tree() and view.mesh is ArrayMesh:
			features[view.mesh] = true
	t.check("impact bowl has distinct formations", features.size() >= 6)
	var crown: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	for row in crown.park_rows:
		if row.recipe != "net_deck":
			continue
		var bridge := Park.place(row, holder)
		var net := bridge.find_child("net_deck", true, false) as MeshInstance3D
		t.check("Crown loads a cutout net on its actual deck", net != null and net.get_active_material(0) is ShaderMaterial)
		t.check("deck carries tension hardware", bridge.find_children("*", "MeshInstance3D", true, false).size() > 3)
		break
	var gates := Gates.new()
	holder.add_child(gates)
	gates.setup(Flat.new())
	gates.open(["impact_driver", "brace_frame"], Vector3.ZERO, Vector3.FORWARD)
	var thresholds := gates.find_children("*", "MeshInstance3D", true, false).filter(func(v): return v.material_override is ShaderMaterial and v.mesh.get_aabb().size.y > 5.0)
	if t.eq("two open thresholds", thresholds.size(), 2):
		gates.set_gate_state(0, "locked")
		t.eq("only the live gate shimmers", thresholds.filter(func(v): return v.is_visible_in_tree()).size(), 1)
	holder.free()
	quit(t.verdict())


func _grove(holder: Node3D, landform: String) -> void:
	var row := {"id": "bend", "element": "anchor_field", "landform": landform, "at": [0, 0],
		"size": [180, 14, 120], "yaw_deg": 25, "recipe": "anchor_hoodoo", "y": null}
	var lane := [{"a": Vector2(-150, -150), "b": Vector2(150, 150), "half": Park.ROUTE_LANE_HALF_M}]
	var posts := Park.anchor_posts(row, lane)
	t.eq(landform + " layout repeats", posts, Park.anchor_posts(row, lane))
	var closest := INF
	var offsets := {}
	for p in posts:
		var gap := absf(p.x - p.y) / sqrt(2.0)
		closest = minf(closest, gap)
		if gap < Park.ROUTE_LANE_HALF_M + 10.0:
			offsets[snappedf(gap, 0.5)] = true
	t.check(landform + " route edge staggers outside lane", closest >= Park.ROUTE_LANE_HALF_M + 4.0 and offsets.size() >= 3)
	var field := Park.place_anchor_field(row, holder, Callable(), lane)
	var near := 0
	var meshes := {}
	for batch in field.find_children("*", "MultiMeshInstance3D", true, false):
		if batch.visibility_range_begin == 0:
			near += batch.multimesh.instance_count
			meshes[batch.multimesh.mesh] = true
	t.eq(landform + " draws each post once", near, posts.size())
	t.check(landform + " mixes silhouettes", meshes.size() >= 2)
