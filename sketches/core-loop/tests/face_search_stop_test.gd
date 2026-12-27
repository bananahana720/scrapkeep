# smoke: timeout=120s
extends SceneTree

const FaceSearch := preload("res://src/combat/face_search.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const T := preload("res://tests/support/t.gd")

# Whoever closes the game or continues a run does not wait for the search of a shape with many corners, and a search
# that was given up leaves no half answer behind.
#
# PLANT --plant-waits-for-it -> [leaving does not wait for the shape being searched]

const CORNERS := 300
const SOON_MS := 250.0

var _t := T.new("face_search_stop_test")


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var many := _ball(CORNERS)
	var search := FaceSearch.new()
	search.search([many])
	OS.delay_msec(100)
	_t.check("(premise) the search runs", search.waiting() == 0 and not SectorCarver.convex_kept(many))
	var from := Time.get_ticks_usec()
	if T.plant_active("--plant-waits-for-it"):
		search._join()
	search.finish()
	var took := (Time.get_ticks_usec() - from) / 1000.0
	_t.check("leaving does not wait for the shape being searched", took < SOON_MS, "%.0f ms" % took)
	_t.check("and nothing is kept of it", not SectorCarver.convex_kept(many))
	var few := _ball(12)
	search.search([few])
	while not SectorCarver.convex_kept(few):
		await process_frame
	_t.eq("the next search runs to its end", SectorCarver.convex_faces(few).size(), SectorCarver.convex_faces_uncached(few).size())
	search.finish()
	quit(_t.verdict())


# Corners spread evenly over a ball, so that every one is a corner of the hull.
func _ball(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in count:
		var height := 1.0 - 2.0 * (i + 0.5) / count
		var turn := i * PI * (3.0 - sqrt(5.0))
		out.append(Vector3(cos(turn) * sqrt(1.0 - height * height), height, sin(turn) * sqrt(1.0 - height * height)) * 5.0)
	return out
