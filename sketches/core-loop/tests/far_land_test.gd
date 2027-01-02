extends SceneTree
# guards: src/presentation/far_land.gd _exit_tree
# Scope: the land, lake, cloud sea and sky beyond a park's edge (far_land.gd). Each park gets its rings from files that
# exist, inside the draw budget, with nothing to bump into, and a stage that goes away while they load leaves cleanly.
# PLANT --plant-signs-adrift -> [the mine behind the first lip stands on its rock]
# PLANT --plant-day-sky-at-night -> [park_dam sky beyond the park is a night shift's own]
# PLANT --plant-no-peak -> [a peak stands straight ahead at the far end of the bowl]
# Evidence limit: headless, so no shader is compiled and no picture is judged here.

const T := preload("res://tests/support/t.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const Palette := preload("res://src/core/palette.gd")
const RockBeds := preload("res://src/core/rock_beds.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const MOST_TRIANGLES := 150000
# All slices in every direction, and the most one 75 degree view may draw.
const MOST_SLICES := 30
const MOST_DRAWS := 16
# A park in the clouds: some hundred pillars, each with its trees, and what a view of them may cost in triangles.
const MOST_HIGH_TRIANGLES := 200000
const MOST_PILLARS := 140
const OPEN_AIR := 150.0
const DECKS := {
	"park_islands": [Vector2(-344, -88), Vector2(-56, -768), Vector2(56, -768), Vector2(328, -88), Vector2(328, 56), Vector2(176, 624),
		Vector2(48, 720), Vector2(-48, 720), Vector2(-192, 592), Vector2(-344, 144)],
	"park_crown": [Vector2(-296, -248), Vector2(-64, -768), Vector2(64, -768), Vector2(296, -480), Vector2(296, -336), Vector2(264, 200),
		Vector2(112, 544), Vector2(32, 600), Vector2(-32, 600), Vector2(-112, 544), Vector2(-296, -112)],
}
const MOST_HIGH_DRAWS := 110
# The lowest the calm cloud lies under a park (far_cloud.gdshaderinc).
const CALM_FLOOR := -55.0
# A ball that falls off a deck is back up from here at the latest.
const CAUGHT_Y := -6.0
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
	await _ending_sun("park_sinkhole")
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
	# A lamp in a view of its own, later in the tree than the park's sun.
	var yard := SubViewport.new()
	yard.own_world_3d = true
	var lamp := DirectionalLight3D.new()
	lamp.light_color = Color(0.2, 0.3, 0.6)
	lamp.light_energy = 0.1
	lamp.rotation = Vector3(-0.5, 2.0, 0.0)
	lamp.add_child(bounce.duplicate())
	yard.add_child(lamp)
	root.add_child(yard)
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
		wanted.append_array(["Pillar", "Trees", "Wide"] if row.has("sea") else ["Collar", "Near", "Wide"])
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
		if row.has("sea") and String(view.name) in ["CloudSea", "Pillar", "Wide"]:
			t.check("%s %s knows the shape of the cloud sea" % [park, view.name], view.material_override.get_shader_parameter("sea_shape") is Texture2DArray)
	t.check(park + " a dust storm in the park reaches all the land and sky beyond it", clear.is_empty(), ", ".join(clear))
	if row.has("haze_most"):
		var unheld: Array = views.filter(func(view: MeshInstance3D) -> bool:
			var paint := view.material_override as ShaderMaterial
			return String(view.name) in ["CloudSea", "Pillar", "Wide"] and paint.get_shader_parameter("air_most") != row.haze_most)
		var _held: bool = t.check(park + " holds its haze to the row's most on cloud and stone", unheld.is_empty(), str(unheld))
	_own_sky(park, land, views, air)
	_own_sun(park, views, sun)
	yard.free()
	if row.has("sea"):
		_pillars(park, land, views)
	else:
		t.check("%s far land stays in its budget" % park, triangles <= MOST_TRIANGLES and views.size() <= MOST_SLICES,
		"%d triangles, %d pieces" % [triangles, views.size()])
	_signs(park, land)
	if row.has("land"):
		_looking_round(park, land, views)
	t.eq(park + " far land throws no shadow into the park", shadows, 0)
	t.check(park + " far land has nothing to bump into", land.find_children("*", "CollisionObject3D", true, false).is_empty())
	_inside(park, land, row)
	_taken_apart(park, land, views)
	stage.free()


# The closing pictures have a view of their own, and its sun carries no GroundBounce.
func _ending_sun(park: String) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	var stage := Node3D.new()
	view.add_child(stage)
	var sun := DirectionalLight3D.new()
	sun.name = "EndingSun"
	sun.light_color = Color(0.9, 0.5, 0.2)
	stage.add_child(sun)
	FarLand.stand(stage, park, Environment.new())
	var land := stage.get_child(1) as FarLand
	for i in 3:
		await process_frame
	land.finish()
	var sky := land.get_node_or_null("Sky") as MeshInstance3D
	var got: Variant = (sky.material_override as ShaderMaterial).get_shader_parameter("sun_colour") if sky != null else null
	var _lit: bool = t.check("far land in the closing pictures takes their sun", got == sun.light_color, str(got))
	view.free()


# The far land is lit by the park's own sun, or by what the park's row sets instead.
func _own_sun(park: String, views: Array, sun: DirectionalLight3D) -> void:
	var row: Dictionary = FarLand.ROWS[park]
	var own: Dictionary = row.get("sun", {})
	var way := Basis.from_euler(own.rotation * (PI / 180.0)).z if own.has("rotation") else sun.global_basis.z
	var far: ShaderMaterial = views.filter(func(view: MeshInstance3D) -> bool: return view.name == "Sky")[0].material_override
	var got := [far.get_shader_parameter("sun_colour"), far.get_shader_parameter("sun_energy"), far.get_shader_parameter("sun_way")]
	var _lit: bool = t.check(park + " far land takes its light from the park's sun, not a lamp in another view",
		got == [own.get("colour", sun.light_color), own.get("energy", sun.light_energy), way], str(got))


# A look that brings its own sky darkens the scan, and the next ordinary day gives it back as it was.
func _own_sky(park: String, land: Node3D, views: Array, air: Environment) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = Palette.TIME_SKY
	air.sky = Sky.new()
	air.sky.sky_material = paint
	var night := WorldLook.stage_look(1, 1, "park_dam", {}, "dam_night")
	for look: Dictionary in [night, WorldLook.stage_look(1, 1, "park_dam")]:
		var values := WorldLook.grade(look)
		if "--plant-day-sky-at-night" in OS.get_cmdline_user_args():
			values["shader_parameter/own_sky"] = 0.0
		for key: String in values:
			paint.set(key, values[key])
		land.follow_light()
		var wrong := PackedStringArray()
		for view: MeshInstance3D in views:
			var far := view.material_override as ShaderMaterial
			if far == null:
				continue
			var own: bool = far.get_shader_parameter("own_sky") == 1.0 and far.get_shader_parameter("own_top") == night.grade.top \
				and far.get_shader_parameter("own_energy") == night.grade.energy
			if own != (look == night):
				wrong.append(view.name)
		t.check(park + (" sky beyond the park is a night shift's own" if look == night else " sky beyond the park is the scan itself by day"),
			wrong.is_empty(), ", ".join(wrong))


# How far a point lies outside an outline, 0 inside.
static func _off(outline: PackedVector2Array, at: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(at, outline):
		return 0.0
	var near := INF
	for i in outline.size():
		near = minf(near, at.distance_to(Geometry2D.get_closest_point_to_segment(at, outline[i], outline[(i + 1) % outline.size()])))
	return near


# Stone stands: every foot is under the cloud, no two of a kind stand side by side, and any view keeps its budget.
func _pillars(park: String, land: Node3D, views: Array) -> void:
	var pillars := []
	for view: MeshInstance3D in views:
		var paint := view.material_override as ShaderMaterial
		if paint != null and paint.shader.resource_path.ends_with("far_pillar.gdshader") and paint.get_shader_parameter("solid") is Texture3D:
			pillars.append(view)
	t.check(park + " has a forest of pillars", pillars.size() >= 60 and pillars.size() <= MOST_PILLARS, str(pillars.size()))
	var hanging := PackedStringArray()
	var twins := PackedStringArray()
	for view: MeshInstance3D in pillars:
		if (view.global_transform * view.mesh.get_aabb()).position.y > CALM_FLOOR:
			hanging.append(str(view.position))
		var beside := INF
		var other: MeshInstance3D
		for each: MeshInstance3D in pillars:
			var far := view.position.distance_to(each.position)
			if each != view and far < beside:
				beside = far
				other = each
		if other.material_override == view.material_override and beside < 200.0:
			twins.append(str(view.position))
	t.check(park + " hangs no stone in the air", hanging.is_empty(), ", ".join(hanging))
	t.check(park + " never shows the same pillar twice side by side", twins.is_empty(), ", ".join(twins))
	# No straight way from deck to deck leaves this outline, and a ball in the air needs room beside it.
	land.show_levels(Vector3(0, 99000, 0))
	var in_the_way := PackedStringArray()
	for view: MeshInstance3D in pillars:
		var near := INF
		for corner: Vector3 in view.mesh.get_faces():
			var at := view.global_transform * corner
			if at.y > CALM_FLOOR:
				near = minf(near, _off(DECKS[park], Vector2(at.x, at.z)))
		if near < OPEN_AIR:
			in_the_way.append("%.0v %.0f m" % [view.position, near])
	t.check(park + " keeps the air between its decks free of far stone", in_the_way.is_empty(), ", ".join(in_the_way))
	var row: Dictionary = FarLand.ROWS[park]
	var eyes: Dictionary = row.get("peak", {})
	if not eyes.is_empty():
		_peak(pillars, eyes)
	var count := {}
	for view: MeshInstance3D in views:
		count[view.mesh] = 0
	var camera := Camera3D.new()
	camera.fov = 75.0
	root.add_child(camera)
	var worst := 0
	for place: Vector3 in [Vector3(0, 60, -640), Vector3(0, 100, 0), Vector3(400, 80, 0), Vector3(-400, 80, 200), Vector3(0, 100, 640)]:
		land.show_levels(place)
		camera.position = place
		for heading in range(0, 360, 30):
			camera.rotation = Vector3(0, deg_to_rad(heading), 0)
			land.show_slices(camera.get_frustum().slice(2))
			var drawn := 0
			for view: MeshInstance3D in views:
				if view.visible:
					if count.get(view.mesh, 0) == 0:
						count[view.mesh] = view.mesh.get_faces().size() / 3
					drawn += count[view.mesh]
			worst = maxi(worst, drawn)
	camera.free()
	t.check(park + " keeps its distance in budget whichever way one looks", worst > 0 and worst <= MOST_HIGH_TRIANGLES, "%d triangles" % worst)


# Where the row names it: looking to +z a peak stands straight ahead from one place, and the first look keeps its sky clear.
func _peak(pillars: Array, eyes: Dictionary) -> void:
	if "--plant-no-peak" in OS.get_cmdline_user_args():
		for view: MeshInstance3D in pillars:
			if Vector2(view.position.x, view.position.z - 1200.0).length() < 200.0:
				view.position.y -= 300.0
	var bowl_eye: Vector3 = eyes.ahead_from
	var first_eye: Vector3 = eyes.clear_from
	var ahead := -90.0
	var first := -90.0
	for view: MeshInstance3D in pillars:
		for corner: Vector3 in view.global_transform * view.mesh.get_faces():
			var bowl := corner - bowl_eye
			if absf(atan2(bowl.x, bowl.z)) <= deg_to_rad(4.0):
				ahead = maxf(ahead, rad_to_deg(atan2(bowl.y, Vector2(bowl.x, bowl.z).length())))
			var look := corner - first_eye
			if absf(atan2(look.x, look.z)) <= deg_to_rad(14.5):
				first = maxf(first, rad_to_deg(atan2(look.y, Vector2(look.x, look.z).length())))
	var _peak_stands: bool = t.check("a peak stands straight ahead at the far end of the bowl", ahead >= 9.0, "%.1f degrees up" % ahead)
	var _sky_clear: bool = t.check("the first look keeps its sky clear of the peak", first <= 5.0, "%.1f degrees up" % first)


# The turning wheel and the falling water: only where the row asks for them, seated in the stone, and out of reach.
func _signs(park: String, land: Node3D) -> void:
	const LIP := Vector3(45, 104, -612)
	const CLOUD_TOP := -10.0
	var found := ["Frame", "Wheel", "Fall"].filter(func(part: String) -> bool: return land.has_node(part))
	t.eq(park + " shows what the run set going only where its row says so", found.size(), 3 if FarLand.ROWS[park].has("signs") else 0)
	if found.size() < 3:
		return
	var frame: MeshInstance3D = land.get_node("Frame")
	var water: MeshInstance3D = land.get_node("Fall")
	if "--plant-signs-adrift" in OS.get_cmdline_user_args():
		frame.position.y += 12.0
		water.position.x += 14.0
	land.show_levels(LIP)
	var stones := []
	for view: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		if view.material_override is ShaderMaterial and view.material_override.shader.resource_path.ends_with("far_pillar.gdshader"):
			stones.append([view.global_transform, view.mesh.generate_triangle_mesh()])
	var under := func(from: Vector3, to: Vector3) -> bool:
		return stones.any(func(stone: Array) -> bool:
			var inside: Transform3D = stone[0].affine_inverse()
			return not stone[1].intersect_segment(inside * from, inside * to).is_empty())
	var feet := 0
	var loose := 0
	for point: Vector3 in frame.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if point.y < -2.0:
			var at := frame.global_transform * point
			feet += 1
			loose += int(not under.call(at + Vector3.UP * 90.0, at))
	t.check("the mine behind the first lip stands on its rock", feet >= 12 and loose == 0, "%d of %d feet in the air" % [loose, feet])
	var hidden := 0
	var shown := 0
	for point: Vector3 in water.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := water.global_transform * point
		if at.y > CLOUD_TOP:
			shown += 1
			hidden += int(under.call(LIP, at))
	t.check("no stone hides the falling water from the first lip", shown >= 40 and hidden == 0, "%d of %d points" % [hidden, shown])
	var near := INF
	for view: MeshInstance3D in [frame, land.get_node("Wheel"), water]:
		for point: Vector3 in view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var at := view.global_transform * point
			near = minf(near, _off(DECKS[park], Vector2(at.x, at.z)))
	t.check("mine and water keep the air round the decks free", near >= OPEN_AIR, "%.0f m" % near)
	t.check("only the wheel turns", land.get_node("Wheel").material_override.get_shader_parameter("turns") and not frame.material_override.get_shader_parameter("turns"))


# A park the ball has left is freed piece by piece over many frames, and its land is still in the tree meanwhile.
# The haze a lens sees once it is in the cloud. It lies over the whole picture, so above the cloud it must be off.
func _inside(park: String, land: Node3D, row: Dictionary) -> void:
	var haze := land.get_node_or_null("CloudInside") as MeshInstance3D
	t.eq(park + " has a haze inside its cloud, or neither", haze != null, row.has("sea"))
	if haze == null:
		return
	land.show_inside(Vector3(0.0, CAUGHT_Y, 0.0))
	t.check(park + " haze is off wherever a ball gets", not haze.visible)
	land.show_inside(Vector3(0.0, row.sea - 40.0, 0.0))
	t.check(park + " haze is on for a lens in the cloud", haze.visible)
	land.show_inside(Vector3(0.0, CAUGHT_Y, 0.0))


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
	# Stone and trees by turns.
	var pillars := land.get_children().filter(func(view: Node) -> bool:
		return view is MeshInstance3D and view.material_override is ShaderMaterial and view.material_override.get_shader_parameter("solid") != null)
	if pillars.is_empty():
		return
	var last: MeshInstance3D = pillars[-2]
	pillars[0].free()
	pillars[3].free()
	land.show_levels(last.position + Vector3(9000.0, 0.0, 0.0))
	var far := last.mesh
	land.show_levels(last.position)
	t.check(park + " pillars still change with distance while a park is taken apart", last.mesh != far)


# Only slices in view are drawn, and a slice in view is never dropped: every corner of its ground is tried.
func _looking_round(park: String, land: Node3D, views: Array) -> void:
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 900.0
	root.add_child(camera)
	camera.position = Vector3(120, 60, -90)
	var most := 0
	var high: bool = FarLand.ROWS[park].has("sea")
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
	t.check("%s draws only the slices in view" % park, most <= (MOST_HIGH_DRAWS if high else MOST_DRAWS), "%d draws of %d" % [most, views.size()])
	t.check("%s never drops ground the player can see" % park, missing.is_empty(), ", ".join(missing))
