# smoke: bots timeout=3600s (six parks rolled over by tools/qa/snag_sweep.gd in child processes, three at a time, about 30 minutes)
extends SceneTree

# No low edge of a park throws a fast ball up. A ball of 26 m/s rolls over every piece at each place where it stands low
# over what is under it, however tall it is elsewhere; where the ball goes up faster than 3 m/s and no ramp is drawn, the
# edge lacks a run-out (src/world/run_out.gd). So a new part is checked as soon as it stands in a park.
# tests/snag_sweep_test.gd plants the edges that the probe must find.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Probe := preload("res://tools/qa/snag_probe.gd")
const T := preload("res://tests/support/t.gd")

# Each park and into how many runs its pieces are shared out.
const PARKS := {"park_dam": 2, "park_flume": 1, "park_pit": 2, "park_sinkhole": 3, "park_islands": 1, "park_crown": 1}
const WALL_S := 3000.0
# What throws a ball up today and how fast at most, in m/s. The list only gets shorter: a piece that is not in it, or that
# throws harder than it did, is red. What is repaired comes out.
const KNOWN := {
	"park_dam": {
		"Activities/Find_dam_shift_radio/SecretHousing_w1_pump_hut/w1_pump_hut_solid": 5.0,
		"Activities/Secret_spillway_dam_vault/SecretHousing_w1_pier/w1_pier_solid": 12.0,
		"PipeWorks/grate_slide": 8.0,
		"PipeWorks/hall_race": 12.0,
		"PipeWorks/high_kick": 13.0,
		"PipeWorks/outlet_pond": 5.0,
		"PipeWorks/red_ramp": 15.0,
		"PipeWorks/return_wall": 15.0,
		"PipeWorks/spill_chute": 6.0,
		# From the front it is the launch it looks like. Only its side walls, up to 1.9 m, throw a ball that hits them.
		"World/Pigs_headrace_pigs/Hump": 17.0,
	},
	"park_flume": {
		"FlumeChute/Legs": 6.0,
		# This and the next two kickers: the plate launches a ball that comes up it. The side is a wall that starts at nothing and grows to 3 m.
		"Park_forecourt_pad_kicker": 14.0,
		"Park_mesa_entry_kicker": 14.0,
		"Park_spill_leap_kicker": 11.0,
		# A trough 2 m deep over a cliff. A ball that comes over the cliff's notch meets the outside of its near wall.
		"Park_pour_channel": 5.0,
	},
	"park_crown": {
		# Five rock needles, 9 m high. The ball hits the rock that is drawn, some of them in the air at 4 to 5 m over the ground.
		"Park_drum_post_e": 13.0,
		"Park_landing_gate_e": 4.0,
		"Park_landing_gate_w": 4.0,
		"Park_landing_post_w": 9.0,
		"Park_yard_post_s": 12.0,
	},
	"park_pit": {
		"Blasts/Blast_west_face_top0": 7.0,
		"Blasts/Blast_west_face_wall1": 7.0,
		"Blasts/Blast_west_face_wall2": 7.0,
		"Landmark_headframe": 5.0,
		"Park_conveyor_gallery": 18.0,
		"RescueSites/CounterweightRescue/Sill": 6.0,
	},
	"park_sinkhole": {
		# Its slab runs out into the ground. What still throws is the corner of its wall behind it, 4.6 m/s without the run-out.
		"Activities/Find_sinkhole_caisson_radio/SecretHousing_w2_column_nook/w2_column_nook_solid": 4.0,
		"Contraptions/corkscrew_1": 11.0,
		"Contraptions/great_room_catch": 10.0,
		"Contraptions/mouth_wing_east": 4.0,
		"Contraptions/ring_tube_1": 10.0,
		"Contraptions/ring_tube_2": 6.0,
		"Contraptions/ring_tube_3": 17.0,
		"Destructible_sink_crosscut_jamb_e": 8.0,
		"Destructible_sink_crosscut_jamb_w": 7.0,
		"DigScenery/BasaltCliffs/BasaltCliff_0_basalt_cliff_a/Solid": 7.0,
		"DigScenery/BasaltCliffs/BasaltCliff_1_basalt_cliff_b/Solid": 17.0,
		"DigScenery/BasaltCliffs/BasaltCliff_2_basalt_stand_a/Solid": 10.0,
		"DigScenery/BasaltCliffs/BasaltCliff_3_basalt_stand_a/Solid": 17.0,
		"Natural_west_roof_cave_in": 10.0,
		"Park_bore_rails": 17.0,
		"Park_skylight_1": 17.0,
		"Park_skylight_2": 17.0,
		"Park_skylight_3": 14.0,
	},
}

var _t := T.new("low_edges_test")


func _initialize() -> void:
	var jobs := []
	var files := {}
	var home := OS.get_user_data_dir()
	for park: String in PARKS:
		files[park] = []
		for i: int in PARKS[park]:
			files[park].append(home.path_join("%s-%d.json" % [park, i]))
			jobs.append({"script": "res://tools/qa/snag_sweep.gd", "fps": 15, "args": ["--table=park", "--map=" + park, "--fast_only=1",
				"--low_only=1", "--shard=%d/%d" % [i, PARKS[park]], "--out=" + files[park][-1]]})
	var runs := ChildRuns.run(jobs, WALL_S, 3)
	for park: String in PARKS:
		_judge(park, files[park], runs.slice(0, PARKS[park]))
		runs = runs.slice(PARKS[park])
	quit(_t.verdict())


func _judge(park: String, files: Array, runs: Array) -> void:
	var lanes := 0
	var skipped := 0
	var worst := {}
	for i in files.size():
		var read = JSON.parse_string(FileAccess.get_file_as_string(files[i])) if FileAccess.file_exists(files[i]) else null
		if not _t.check("%s, part %d, is rolled to the end" % [park, i + 1], runs[i].code == 0 and read is Dictionary and bool(read.complete),
				String(runs[i].log).right(300) if runs[i].code != 0 else ""):
			return
		lanes += int(read.fast_run)
		skipped += int(read.fast_skipped)
		for place: Dictionary in read.throw_places:
			var piece := _name_of(String(place.hit))
			if float(place.up) > float(worst.get(piece, {"up": 0.0}).up):
				worst[piece] = place
	print("  %s: %d lanes over low edges, %d skipped" % [park, lanes, skipped])
	_t.check("%s: low edges are found and most lanes roll" % park, lanes > 0 and lanes > 4 * skipped)
	var known: Dictionary = KNOWN.get(park, {})
	var thrown := {}
	for piece: String in worst:
		if float(worst[piece].up) > float(known.get(piece, Probe.THROW_MPS)):
			thrown[piece] = "%.1f at %s" % [worst[piece].up, worst[piece].at]
	for piece: String in known:
		if not worst.has(piece):
			print("  %s: %s throws no ball any more, take it out of KNOWN" % [park, piece])
	_t.check("%s: no other low edge throws a ball of %.0f m/s up faster than %.0f m/s" % [park, Probe.FAST_MPS, Probe.THROW_MPS], thrown.is_empty(), str(thrown))


# A piece's name in its park, without the holders that every piece has and the names the engine makes up. A channel's
# sides count as the channel: on their shared edge either of the two may be the one that is hit.
static func _name_of(path: String) -> String:
	var parts := []
	for part in path.trim_prefix("/root/").split("/"):
		if not part.begins_with("@") and not part.begins_with("Stage") and part not in ["ParkRows", "Collider"] and not part.ends_with("_sides"):
			parts.append(part)
	return "/".join(parts)
