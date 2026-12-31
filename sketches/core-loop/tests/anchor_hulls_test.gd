extends SceneTree

# The solids of the anchor posts are read from a file, never worked out from the drawn mesh in play, and they are what the
# drawn mesh and the fit table give today. Red after a new post or a new table: run tools/anchor_hulls_bake.gd.

const T := preload("res://tests/support/t.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")

# The file keeps tenths of a millimetre.
const NEAR_M := 0.001

var _t: T = T.new("anchor_hulls_test")


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_cast", "unsafe_call_argument")
func _initialize() -> void:
	var file: Variant = JSON.parse_string(FileAccess.get_file_as_string(ParkRecipes.ANCHOR_HULLS_PATH))
	_t.check("the file is there", file is Dictionary)
	var baked: Dictionary = file if file is Dictionary else {}
	var fits: Dictionary = ParkRecipes.anchor_fit_table().get("fits", {})
	var posts := 0
	var missing: Array[String] = []
	var stale: Array[String] = []
	for recipe: String in ParkRecipes.ANCHOR_KITS:
		var paths: Array = ParkRecipes.anchor_paths(recipe)
		for variant: int in paths.size():
			var path: String = paths[variant]
			for entry: Dictionary in fits.get(path.get_file().get_basename(), []):
				posts += 1
				var tall := float(entry["size"])
				var fit: Array = entry["boxes"]
				var key := ParkRecipes.anchor_hull_key(path, tall)
				if not baked.has(key):
					missing.append(key)
				var given: Array = ParkRecipes.anchor_hulls({"recipe": recipe, "size": [8.0, tall, 8.0]}, fit, variant)
				if not _same(given, ParkRecipes.work_out_hulls(path, tall, fit)):
					stale.append(key)
	_t.check("there are posts to look at", posts > 0, "%d" % posts)
	_t.check("the file has every post at every height", missing.is_empty(), ", ".join(missing))
	_t.eq("and no post that is gone", baked.size(), posts)
	_t.check("each is what its drawn mesh gives", stale.is_empty(), ", ".join(stale))
	quit(_t.verdict())


func _same(given: Array, want: Array) -> bool:
	if given.size() != want.size():
		return false
	for i: int in given.size():
		var a := given[i] as ConvexPolygonShape3D
		var b := want[i] as ConvexPolygonShape3D
		if (a == null) != (b == null):
			return false
		if a != null and not _reach_the_same(a.points, b.points):
			return false
	return true


# Two hulls are the same when they reach equally far whichever way one looks.
func _reach_the_same(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	for x: int in range(-2, 3):
		for y: int in range(-2, 3):
			for z: int in range(-2, 3):
				var way := Vector3(x, y, z).normalized()
				if absf(_reach(a, way) - _reach(b, way)) > NEAR_M:
					return false
	return true


func _reach(points: PackedVector3Array, way: Vector3) -> float:
	var far := -INF
	for point: Vector3 in points:
		far = maxf(far, point.dot(way))
	return far
