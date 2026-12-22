extends SceneTree
# Scope: the land, lake, cloud sea and sky beyond a park's edge (far_land.gd). Each park gets its rings from files that
# exist, inside the draw budget, with nothing to bump into, and a stage that goes away while they load leaves cleanly.
# Evidence limit: headless, so no shader is compiled and no picture is judged here.

const T := preload("res://tests/support/t.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const RockBeds := preload("res://src/core/rock_beds.gd")
const MOST_TRIANGLES := 150000
# All slices in every direction, and the most one 75 degree view may draw.
const MOST_SLICES := 30
const MOST_DRAWS := 16
const LAYERS := {"shape": 4, "clear": 1}

var t := T.new("far_land_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var early := Node3D.new()
	root.add_child(early)
	var guest := MeshInstance3D.new()
	FarLand.stand(early, "park_dam", Environment.new(), [guest] as Array[MeshInstance3D])
	early.free()
	t.check("a stage that leaves while its far land loads takes the waiting guests with it", not is_instance_valid(guest))
	var other := Node3D.new()
	root.add_child(other)
	FarLand.stand(other, "no_such_park", Environment.new())
	t.eq("a map without a row gets no far land", other.get_child_count(), 0)
	other.free()
	for park: String in FarLand.ROWS:
		await _park(park)
	var strip := FarLand.bed_strip().get_image()
	var off := 0.0
	for i in strip.get_height():
		var bed := RockBeds.at(Vector3(0.0, (i + 0.5) / strip.get_height() * RockBeds.PERIOD, 0.0))
		var got := strip.get_pixel(0, i)
		off = maxf(off, maxf(absf(got.r - bed.color.r), absf(got.a - bed.hardness)))
	t.check("the far rock's strip is the near cliffs' bed table", off < 0.002, str(off))
	quit(t.verdict())


func _park(park: String) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var sun := DirectionalLight3D.new()
	var bounce := Node3D.new()
	bounce.name = "GroundBounce"
	sun.add_child(bounce)
	stage.add_child(sun)
	var air := Environment.new()
	air.fog_enabled = true
	air.fog_density = 0.0002
	FarLand.stand(stage, park, air)
	FarLand.stand(stage, park, air)
	t.eq(park + " has one far land however often its stage is entered", stage.get_child_count(), 2)
	var land := stage.get_child(1)
	for i in 3:
		await process_frame
	land.finish()
	if not t.check(park + " far land arrives", land.is_ready()):
		stage.free()
		return
	var views := land.find_children("*", "MeshInstance3D", true, false)
	var names := views.map(func(view: Node) -> String: return String(view.name))
	var row: Dictionary = FarLand.ROWS[park]
	var wanted := ["Sky"]
	if row.has("land"):
		wanted.append_array(["Collar", "Near", "Wide"])
	if row.has("lake"):
		wanted.append("Lake")
	if row.has("sea"):
		wanted.append("CloudSea")
	for each: String in wanted:
		t.check("%s has its %s" % [park, each], each in names, str(names))
	var triangles := 0
	var shadows := 0
	for view: MeshInstance3D in views:
		for s in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(s)
			var index = arrays[Mesh.ARRAY_INDEX]
			triangles += (index.size() if index != null and not index.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
		shadows += int(view.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if FarLand.LEVELS.has(String(view.name)):
			var level: Array = FarLand.LEVELS[String(view.name)]
			for map: String in LAYERS:
				var stack := view.material_override.get_shader_parameter(map) as Texture2DArray
				var last: int = maxi(level[1] + LAYERS.shape - 1, level[3]) if map == "shape" else level[2]
				t.check("%s %s reads layers its %s map has" % [park, view.name, map], stack != null and stack.get_layers() > last)
	air.fog_density = 0.003
	land.follow_light()
	var clear := PackedStringArray()
	for view: MeshInstance3D in views:
		if view.material_override is ShaderMaterial and not is_equal_approx(view.material_override.get_shader_parameter("park_fog"), 0.003):
			clear.append(view.name)
		if row.has("sea") and String(view.name) in ["CloudSea", "Collar", "Near", "Wide"]:
			t.check("%s %s knows the shape of the cloud sea" % [park, view.name], view.material_override.get_shader_parameter("sea_shape") is Texture2DArray)
	t.check(park + " a dust storm in the park reaches all the land and sky beyond it", clear.is_empty(), ", ".join(clear))
	t.check("%s far land stays in its budget" % park, triangles <= MOST_TRIANGLES and views.size() <= MOST_SLICES,
		"%d triangles, %d pieces" % [triangles, views.size()])
	if row.has("land"):
		_looking_round(park, land, views)
	t.eq(park + " far land throws no shadow into the park", shadows, 0)
	t.check(park + " far land has nothing to bump into", land.find_children("*", "CollisionObject3D", true, false).is_empty())
	_taken_apart(park, land, views)
	stage.free()


# A park the ball has left is freed piece by piece over many frames, and its land is still in the tree meanwhile.
func _taken_apart(park: String, land: Node3D, views: Array) -> void:
	var slices := views.filter(func(view: MeshInstance3D) -> bool:
		return view.material_override is ShaderMaterial and view.material_override.get_shader_parameter("half_m") != null)
	if slices.is_empty():
		return
	slices[0].free()
	var left := slices.slice(1)
	for view: MeshInstance3D in left:
		view.visible = false
	land.show_slices([])
	t.check(park + " far land still draws while a park is taken apart", left.all(func(view): return view.visible))


# Only slices in view are drawn, and a slice in view is never dropped: every corner of its ground is tried.
func _looking_round(park: String, land: Node3D, views: Array) -> void:
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 900.0
	root.add_child(camera)
	camera.position = Vector3(120, 60, -90)
	var most := 0
	var missing := PackedStringArray()
	for heading in range(0, 360, 30):
		camera.rotation = Vector3(-0.03, deg_to_rad(heading), 0)
		var sides := camera.get_frustum().slice(2)
		land.show_slices(sides)
		var drawn := 0
		for view: MeshInstance3D in views:
			drawn += int(view.visible)
			if view.visible:
				continue
			for point: Vector3 in view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var at := view.global_transform * point
				if sides.all(func(side: Plane) -> bool: return not side.is_point_over(at)):
					missing.append("%s at %d" % [view.get_parent().name, heading])
					break
		most = maxi(most, drawn)
	camera.free()
	t.check("%s draws only the slices in view" % park, most <= MOST_DRAWS, "%d draws of %d" % [most, views.size()])
	t.check("%s never drops ground the player can see" % park, missing.is_empty(), ", ".join(missing))
