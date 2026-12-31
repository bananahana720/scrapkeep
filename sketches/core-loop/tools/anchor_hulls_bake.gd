extends SceneTree

# Works out the solids of the anchor posts from their drawn meshes and writes them beside the table they follow, so that
# no park does it while somebody plays. Run it after tools/blender/park/anchor_fit.py:
#   godot --headless --path . -s res://tools/anchor_hulls_bake.gd

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")


func _initialize() -> void:
	var lines: Array[String] = []
	var fits: Dictionary = ParkRecipes.anchor_fit_table().get("fits", {})
	for recipe: String in ParkRecipes.ANCHOR_KITS:
		for path: String in ParkRecipes.anchor_paths(recipe):
			for entry: Dictionary in fits.get(path.get_file().get_basename(), []):
				var tall := float(entry["size"])
				var hulls: Array = ParkRecipes.work_out_hulls(path, tall, entry["boxes"])
				var rows := hulls.map(func(hull: ConvexPolygonShape3D) -> Array: return [] if hull == null else _flat(hull.points))
				lines.append("%s: %s" % [JSON.stringify(ParkRecipes.anchor_hull_key(path, tall)), JSON.stringify(rows, "")])
	var file := FileAccess.open(ParkRecipes.ANCHOR_HULLS_PATH, FileAccess.WRITE)
	if file == null or not file.store_string("{\n%s\n}\n" % ",\n".join(lines)):
		printerr("anchor_hulls_bake: %s cannot be written" % ParkRecipes.ANCHOR_HULLS_PATH)
		quit(1)
		return
	print("anchor_hulls_bake: %d posts" % lines.size())
	quit(0)


# To a tenth of a millimetre: finer than anybody rolls, and the file stays small.
func _flat(points: PackedVector3Array) -> Array:
	var out: Array[float] = []
	for point in points:
		for axis in 3:
			out.append(snappedf(point[axis], 0.0001))
	return out
