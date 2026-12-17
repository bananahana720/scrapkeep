extends RefCounted

# Fight packs that carry a written lead-in, for tests. A stand-in keeps a shipped pack's manifest
# and swaps its one clip for a chirp of 8 bars at 400 bpm past a 4096-frame pre-roll
# (tests/fixtures/ace_stub/lead_in.ogg, no music): bars 1 to N are the lead-in, played once, and
# the clip loops bars N+1 to 8. The chirp's pitch never repeats, so a loop that lands a sample off
# shows in its sound. The stand-ins sit in their own stub stem tree (MusicRows.stem_dir), so the
# game plays one wherever it would play the pack, and no other test sees them.
#
# The fixture is the chirp encoded to the clip's exact length:
# ffmpeg -f lavfi -i "aevalsrc=exprs='0.5*sin(2*PI*(220*t+180*t*t))':s=44100:d=5" \
#   -af atrim=end_sample=215776 -ac 1 -c:a libvorbis -q:a 0 lead_in.ogg

const AceStub := preload("res://tests/support/ace_stub.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")

const CHIRP := "res://tests/fixtures/ace_stub/lead_in.ogg"
const TREE := "ace_lead_in_stub"
const BEAT := 6615
const BAR := 4 * BEAT
const ENTRY := 4096
const BARS := 8
const SAMPLES := ENTRY + BARS * BAR


# Plays the stub tone tree for every pack, from a tree of its own.
static func install() -> void:
	AceStub.install(TREE)


# The loop point of a stand-in with a lead-in of lead_bars.
static func loop_offset(lead_bars: int) -> int:
	return ENTRY + lead_bars * BAR


# Stands a pack in with a lead-in of lead_bars (0: it loops from where it starts). Each lead-in
# length plays its own copy of the chirp, since a stream read once keeps its first loop point.
static func stand_in(id: String, lead_bars: int) -> void:
	var shipped := MusicRows.take_manifest(id)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(shipped))
	var file := "lead_in_%d.ogg" % lead_bars
	pack["clips"] = {"main": {"bpm": 400, "beat": BEAT, "bar": BAR, "beats_per_bar": 4, "bars": BARS,
		"entry": ENTRY, "exit": SAMPLES, "loop": true, "loop_offset": loop_offset(lead_bars),
		"loop_to_bar": lead_bars + 1, "sample_count": SAMPLES, "key": pack.get("key", "C"), "key_offset": 0,
		"files": {"drums": file, "bass": file, "other": file}}}
	pack["sections"]["main"]["clip"] = "main"
	var dir := MusicRows.stem_dir.path_join(shipped.get_base_dir().get_file())
	DirAccess.make_dir_recursive_absolute(dir)
	var chirp := FileAccess.open(dir.path_join(file), FileAccess.WRITE)
	chirp.store_buffer(FileAccess.get_file_as_bytes(CHIRP))
	chirp.close()
	var out := FileAccess.open(dir.path_join("manifest.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(pack, " "))
	out.close()


# Puts the shipped pack back.
static func remove(id: String) -> void:
	var dir := MusicRows.stem_dir.path_join(MusicRows.take_manifest(id).get_base_dir().get_file())
	DirAccess.remove_absolute(dir.path_join("manifest.json"))
