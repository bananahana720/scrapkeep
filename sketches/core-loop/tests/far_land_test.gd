extends SceneTree
# Scope: the land, lake, cloud sea and sky beyond a park's edge (far_land.gd). Each park gets its rings from files that
# exist, inside the draw budget, with nothing to bump into, and a stage that goes away while they load leaves cleanly.
# Evidence limit: headless, so no shader is compiled and no picture is judged here.

const T := preload("res://tests/support/t.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const RockBeds := preload("res://src/core/rock_beds.gd")
const MOST_TRIANGLES := 150000
const MOST_DRAWS := 6
const LAYERS := {"shape": 4, "clear": 1}

var t := T.new("far_land_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var early := Node3D.new()
	root.add_child(early)
	FarLand.stand(early, "park_dam", Environment.new())
	early.free()
	t.check("a stage may leave while its far land loads", true)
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
	FarLand.stand(stage, park, Environment.new())
	FarLand.stand(stage, park, Environment.new())
	t.eq(park + " has one far land however often its stage is entered", stage.get_child_count(), 1)
	var land := stage.get_child(0)
	var until := Time.get_ticks_msec() + 20000
	while not land.is_ready() and Time.get_ticks_msec() < until:
		await process_frame
	if not t.check(park + " far land arrives", land.is_ready()):
		stage.free()
		return
	var views := land.find_children("*", "MeshInstance3D", true, false)
	var names := views.map(func(view: Node) -> String: return String(view.name))
	var wanted := ["Collar", "Near", "Wide", "Sky"]
	var row: Dictionary = FarLand.ROWS[park]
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
				var last: int = level[1] + LAYERS.shape - 1 if map == "shape" else level[2]
				t.check("%s %s reads layers its %s map has" % [park, view.name, map], stack != null and stack.get_layers() > last)
	t.check("%s far land stays in its budget" % park, triangles <= MOST_TRIANGLES and views.size() <= MOST_DRAWS,
		"%d triangles, %d draws" % [triangles, views.size()])
	t.eq(park + " far land throws no shadow into the park", shadows, 0)
	t.check(park + " far land has nothing to bump into", land.find_children("*", "CollisionObject3D", true, false).is_empty())
	stage.free()
