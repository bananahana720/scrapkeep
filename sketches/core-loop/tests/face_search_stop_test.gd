# smoke: timeout=120s
extends SceneTree

const FaceSearch := preload("res://src/combat/face_search.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const T := preload("res://tests/support/t.gd")

# Whoever closes the game or continues a run does not wait for the search of a shape with many corners, and a search
# that was given up leaves no half answer behind.
#
# PLANT --plant-waits-for-it -> [leaving gives up the shape being searched]

# About 20 s of searching.
const CORNERS := 300

var _t := T.new("face_search_stop_test")


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var many := _ball(CORNERS)
	var search: Variant = FaceSearch.new()
	if T.plant_active("--plant-waits-for-it"):
		var real: GDScript = load("res://src/combat/face_search.gd")
		var bent := GDScript.new()
		bent.source_code = real.source_code.replace("_gives_up = true", "_gives_up = false")
		@warning_ignore("return_value_discarded")
		_t.check("(premise) the planted fault is in", bent.source_code != real.source_code and bent.reload() == OK)
		search = bent.new()
	@warning_ignore("unsafe_method_access")
	search.search([many] as Array[PackedVector3Array])
	@warning_ignore("unsafe_method_access")
	while search.waiting() > 0:
		await process_frame
	@warning_ignore("return_value_discarded")
	_t.check("(premise) the search runs", not SectorCarver.convex_kept(many))
	# A search that was waited for would have kept its answer.
	@warning_ignore("unsafe_method_access")
	search.finish()
	@warning_ignore("return_value_discarded")
	_t.check("leaving gives up the shape being searched", not SectorCarver.convex_kept(many))
	var few := _ball(12)
	@warning_ignore("unsafe_method_access")
	search.search([few] as Array[PackedVector3Array])
	while not SectorCarver.convex_kept(few):
		await process_frame
	@warning_ignore("return_value_discarded")
	_t.eq("the next search runs to its end", SectorCarver.convex_faces(few).size(), SectorCarver.convex_faces_uncached(few).size())
	@warning_ignore("unsafe_method_access")
	search.finish()
	quit(_t.verdict())


# Corners spread evenly over a ball, so that every one is a corner of the hull.
func _ball(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in count:
		var height := 1.0 - 2.0 * (i + 0.5) / count
		var turn := i * PI * (3.0 - sqrt(5.0))
		@warning_ignore("return_value_discarded")
		out.append(Vector3(cos(turn) * sqrt(1.0 - height * height), height, sin(turn) * sqrt(1.0 - height * height)) * 5.0)
	return out
