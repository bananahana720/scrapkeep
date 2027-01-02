# PLANT --plant=missing -> [no expected sound is missing]
# PLANT --plant=played -> [no sound counted as not played is played]
# PLANT --plant=extra -> [no sound is there that nobody expects]
extends SceneTree

const Synth := preload("res://src/presentation/synth.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")
const Twins := preload("res://src/presentation/sound_twins.gd")
const TwinsTest := preload("res://tests/sound_twins_test.gd")

# The sounds that come from files are the expected ones, by name. Each has a file and a level, and bakes to a buffer that is
# not silent and under 4 s. The presence sounds of the kill-first specials loop seamlessly at two bars of 129 BPM, and the
# hype drop lands where the file says it does (INTEGRATION.md section 7, items 5 and 7).

# Every sound that plays from a file of its own, by name. A new one goes on this list once something in the game plays it.
const EXPECTED := [
	# The field tools
	"field_sign", "field_withdraw",
	# The kill-first specials
	"foreman_presence", "foreman_tell", "foreman_break", "foreman_spawn", "dispatcher_presence", "dispatcher_tell",
	"dispatcher_break", "dispatcher_spawn", "splitter_presence", "splitter_tell", "splitter_break_split",
	"splitter_break_clean", "splitter_spawn", "linker_presence", "linker_tell", "linker_break", "linker_spawn",
	"jolt_layer_presence", "jolt_layer_tell", "jolt_layer_jam", "jolt_layer_fizzle", "jolt_layer_break", "hype_drop",
	# Layers a place adds to the music
	"music_layer_crown_hoodoos", "music_layer_crown_alcove", "music_layer_crown_toppled", "music_layer_crown_ramp",
	"music_layer_mind_quote_spillway",
	# Machines, and what falls in the world
	"lift_cage_arrive", "zipline_whine", "zipline_snap", "cave_in_rumble", "cave_in_debris", "prop_crew_presence",
	"prop_crew_strain", "prop_crew_collapse", "ring_out_fall", "pigs_loose", "isle_down", "offshift_sit", "pool_low_swell",
	"arena_lock_slam", "warden_gate_release", "lob_draw", "leave_spot", "thermal_updraft_swell", "net_throw_snap",
	# Blows, given and taken
	"hook_slack", "hurt", "hurt_little", "blow_slid", "blow_taken_1", "blow_taken_2", "armor_holds", "armor_gives",
	"bomb_blast_1", "bomb_blast_2", "bomb_blast_3",
	# The hoist
	"hoist_nudge", "hoist_prop_out", "hoist_miss", "hoist_struck", "hoist_through",
	# The double beat, and what answers it in each world
	"deep_beat", "beat_shake_w1_1", "beat_shake_w1_2", "beat_shake_w2_1", "beat_shake_w2_2", "beat_shake_w3_1",
	"beat_shake_w3_2", "beat_shake_w4_1", "beat_shake_w4_2",
]
# The ball's blows, layered from recordings of metal. Each has four takes at one level: the name, then _2 to _4.
const METAL: Array[String] = ["ball_blow", "ball_blow_hard", "blow_weight", "big_weight", "line_bite", "grapple_clink", "throw_plain", "pin_double_thwack"]
# Made, not played: for the ballast heavy and the gap net, which warn and strike with the shared warnings. A sound that
# something plays goes over to the list above.
const NOT_PLAYED := ["ballast_brace_tell", "ballast_brace_slam", "gap_net_charge_tell", "gap_net_charge_live"]

var _plant := ""
var _t := T.new("special_sfx_test")


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	var ids: Array = SfxBank.FILE_SOUNDS.keys()
	var listed := ids.duplicate()
	if _plant == "missing":
		listed.erase("hoist_miss")
	if _plant == "extra":
		listed.append("planted_sound")
	var expected := EXPECTED + NOT_PLAYED
	for blow in METAL:
		expected.append_array([blow, blow + "_2", blow + "_3", blow + "_4"])
	var missing := expected.filter(func(id): return not id in listed)
	var extra := listed.filter(func(id): return not id in expected)
	_t.check("no expected sound is missing", missing.is_empty(), str(missing))
	_t.check("no sound is there that nobody expects", extra.is_empty(), str(extra))
	# A sound that no row and no line of the game names is a fact of the bank alone.
	var facts := TwinsTest.universe(Twins.RELAY)
	if _plant == "played":
		facts.erase("bank:gap_net_charge_live")
	var played := NOT_PLAYED.filter(func(id): return not facts.has("bank:" + id))
	_t.check("no sound counted as not played is played", played.is_empty(), str(played))
	_t.check("signing and backing out have distinct recordings",
		SfxBank.samples("field_sign") != SfxBank.samples("field_withdraw"))
	for id in ids:
		_t.check("%s has a recipe" % id, SfxBank.has_recipe(id))
		_t.check("%s has a trim" % id, SfxBank.TRIM_DB.has(SfxBank.take_of(id)))
		var buf: PackedFloat32Array = SfxBank.samples(id)
		_t.check("%s is not silent" % id, Synth.peak(buf) > 0.5, "peak %.2f, %d samples" % [Synth.peak(buf), buf.size()])
		_t.check("%s is under 4 s" % id, buf.size() < Synth.seconds(4.0))
	for name in SfxBank.SPECIALS:
		var loop: PackedFloat32Array = SfxBank.samples(name + "_presence")
		var expect := roundi(8.0 * 60.0 / 129.0 * 44100.0)
		_t.check("%s_presence is two bars at 129 BPM" % name, absi(loop.size() - expect) <= 2, "%d samples, want %d" % [loop.size(), expect])
		var wav := SfxBank.loop_stream(name + "_presence")
		_t.check("%s_presence loops forward over the whole file" % name, wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0 and wav.loop_end == loop.size())
		var plain := SfxBank.stream(name + "_presence")
		_t.check("%s_presence loops the baked stream's own samples, leaving that stream one-shot" % name, wav != plain and wav.data == plain.data
			and plain.loop_mode == AudioStreamWAV.LOOP_DISABLED and wav.data == Synth.to_wav(loop).data)
		var step := 0.0
		for i in range(1, loop.size()):
			step = maxf(step, absf(loop[i] - loop[i - 1]))
		var wrap := absf(loop[0] - loop[loop.size() - 1])
		_t.check("%s_presence wraps without a click" % name, wrap <= step, "wrap %.4f, largest step %.4f" % [wrap, step])
	_t.check("a splitter has both breaks", SfxBank.has_recipe("splitter_break_split") and SfxBank.has_recipe("splitter_break_clean"))
	var drop: PackedFloat32Array = SfxBank.samples("hype_drop")
	var seconds := drop.size() / 44100.0
	_t.check("hype_drop runs past its drop", seconds > SfxBank.HYPE_DROP_LEAD_SECONDS + 0.5, "%.2f s, drop at %.1f s" % [seconds, SfxBank.HYPE_DROP_LEAD_SECONDS])
	var before := 0.0
	var after := 0.0
	var at := Synth.seconds(SfxBank.HYPE_DROP_LEAD_SECONDS)
	for i in range(at - 2205, at):
		before = maxf(before, absf(drop[i]))
	for i in range(at, at + 2205):
		after = maxf(after, absf(drop[i]))
	_t.check("the drop hits harder than the beat of silence before it", after > before * 2.0, "before %.2f, after %.2f" % [before, after])
	quit(_t.verdict())
