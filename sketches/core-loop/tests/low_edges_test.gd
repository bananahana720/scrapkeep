# smoke: bots timeout=900s (four parks rolled over by tools/qa/snag_sweep.gd in child processes, about 100 s each)
extends SceneTree

# No low piece of a park throws a fast ball up. A ball of 26 m/s rolls over every piece that is low enough to ride over,
# along and across; where it goes up faster than 3 m/s and no ramp is drawn, the piece has an edge without a run-out
# (src/world/run_out.gd). So a new part is checked as soon as it stands in a park.
# tests/snag_sweep_test.gd plants the edges that the probe must find.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Probe := preload("res://tools/qa/snag_probe.gd")
const T := preload("res://tests/support/t.gd")

# The two Dig parks join when their low pieces have run-outs.
const PARKS := ["park_dam", "park_flume", "park_islands", "park_crown"]
const WALL_S := 600.0

var _t := T.new("low_edges_test")


func _initialize() -> void:
	var jobs := []
	var home := OS.get_user_data_dir()
	for park: String in PARKS:
		jobs.append({"script": "res://tools/qa/snag_sweep.gd", "fps": 15, "args": ["--table=park", "--map=" + park, "--fast_only=1", "--low_only=1",
			"--out=" + home.path_join(park + ".json")]})
	var runs := ChildRuns.run(jobs, WALL_S, 3)
	for i in PARKS.size():
		_judge(PARKS[i], runs[i], home.path_join(PARKS[i] + ".json"))
	quit(_t.verdict())


func _judge(park: String, run: Dictionary, file: String) -> void:
	var read = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if not _t.check("%s is rolled to the end" % park, run.code == 0 and read is Dictionary and bool(read.complete), String(run.log).right(300) if run.code != 0 else ""):
		return
	print("  %s: %d low pieces, %d lanes, %.0f s" % [park, read.pieces_in_shard, read.fast_run, run.seconds])
	_t.check("%s: its low pieces are found and most lanes roll" % park, read.pieces_in_shard > 0 and read.fast_run > 4 * read.fast_skipped)
	var thrown := {}
	for place: Dictionary in read.throw_places:
		thrown["%s at %s" % [String(place.hit).get_slice("/ParkRows/", 1), place.at]] = place.up
	_t.check("%s: no low edge throws a ball of %.0f m/s up faster than %.0f m/s" % [park, Probe.FAST_MPS, Probe.THROW_MPS], thrown.is_empty(), str(thrown))
