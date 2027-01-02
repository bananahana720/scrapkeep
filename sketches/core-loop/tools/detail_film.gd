@warning_ignore_start("return_value_discarded", "integer_division", "unsafe_property_access")
extends SceneTree

# Rolls a camera past a park's loose rocks and draws every picture twice: with the steps of detail the game uses and with
# none. The difference is all a player could notice; where it jumps from one picture to the next, a step pops.
# godot --path sketches/core-loop --resolution 960x540 --script res://tools/detail_film.gd -- --out=<folder>
#   [--map=park_dam] [--from=x,z] [--to=x,z] [--frames=90] [--step=1.0] [--high=3] [--sun=35] [--first=0]
# The ground and the cliffs wear a plain coat: their own takes a processor without a graphics card a minute for a picture.
# Ends with film.json: the share of every picture that differs.
# It counts no triangles: this renderer counts a batch as if it held one thing.

const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const GROUND_CELLS := 200
const GROUND_STEP_M := 2.0
const NOTICED := 24		# of 255: a smaller difference in a pixel is not seen in motion

var _args := {"map": "park_dam", "from": "-90,20", "to": "40,62", "frames": "90", "step": "1.0", "high": "3", "sun": "35", "first": "0", "pixels": "1", "out": ""}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	_film.call_deferred()


func _film() -> void:
	var id: String = _args.map
	var holder := Node3D.new()
	root.add_child(holder)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color(0.62, 0.7, 0.78)
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.6, 0.66, 0.75)
	air.environment.ambient_light_energy = 0.5
	holder.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, float(_args.sun), 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 180.0
	holder.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 3000.0
	holder.add_child(camera)
	camera.make_current()
	var render := ParkTerrain.make_render(holder, "Land", id)
	var land := ParkTerrain.new()
	holder.add_child(land)
	land.start(id, Terrain.map_named(id, 0), false, render)
	# Seen once, the land puts the park's rock scans on the card.
	render.show()
	render.hide()
	_plain(holder, land)
	root.mesh_lod_threshold = float(_args.pixels)
	var views: Array = land.find_child("Rubble", true, false).find_children("*", "MultiMeshInstance3D", true, false)
	var held: Array = views.map(func(view: GeometryInstance3D) -> float: return view.lod_bias)
	var from := _spot("from")
	var way := (_spot("to") - from).normalized()
	var rows := []
	var y := -INF
	for i in range(int(_args.first), int(_args.first) + int(_args.frames)):
		var at := from + way * float(_args.step) * i
		var high := Terrain.grid_height(land.heights, at.x, at.y, land.holes, land.under) + float(_args.high)
		y = high if y == -INF else lerpf(y, high, 0.25)
		camera.look_at_from_position(Vector3(at.x, y, at.y), Vector3(at.x + way.x * 20.0, y - 3.0, at.y + way.y * 20.0))
		var shots: Array[Image] = []
		var row := {"frame": i}
		for full: bool in [false, true]:
			for k in views.size():
				views[k].lod_bias = 1e7 if full else held[k]
			for wait in 2:
				await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
			shots[-1].convert(Image.FORMAT_RGB8)
			shots[-1].save_png("%s/%s_%03d.png" % [_args.out, "full" if full else "steps", i])
		row["differs"] = _differs(shots[0].get_data(), shots[1].get_data())
		rows.append(row)
		printerr(row)
	FileAccess.open("%s/film.json" % _args.out, FileAccess.WRITE).store_string(JSON.stringify(rows))
	quit()


func _plain(holder: Node3D, land: Node3D) -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = Color(0.5, 0.33, 0.23)
	coat.roughness = 1.0
	for tile: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		if tile.get_parent() is CliffSkin:
			tile.material_override = coat
	var middle := ((_spot("from") + _spot("to")) * 0.5).round()
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_smooth_group(0)
	for i in GROUND_CELLS + 1:
		for j in GROUND_CELLS + 1:
			var at := middle + Vector2(i - GROUND_CELLS / 2, j - GROUND_CELLS / 2) * GROUND_STEP_M
			made.add_vertex(Vector3(at.x, Terrain.grid_height(land.heights, at.x, at.y, land.holes, land.under), at.y))
	for i in GROUND_CELLS:
		for j in GROUND_CELLS:
			var k := i * (GROUND_CELLS + 1) + j
			for corner: int in [k, k + GROUND_CELLS + 1, k + 1, k + 1, k + GROUND_CELLS + 1, k + GROUND_CELLS + 2]:
				made.add_index(corner)
	made.generate_normals()
	var floor_view := MeshInstance3D.new()
	floor_view.mesh = made.commit()
	floor_view.material_override = coat
	holder.add_child(floor_view)


func _spot(key: String) -> Vector2:
	var at: PackedFloat64Array = String(_args[key]).split_floats(",")
	return Vector2(at[0], at[1])


static func _differs(a: PackedByteArray, b: PackedByteArray) -> float:
	var n := 0
	for i in range(0, a.size(), 3):
		if maxi(absi(a[i] - b[i]), maxi(absi(a[i + 1] - b[i + 1]), absi(a[i + 2] - b[i + 2]))) > NOTICED:
			n += 1
	return n * 3.0 / a.size()
