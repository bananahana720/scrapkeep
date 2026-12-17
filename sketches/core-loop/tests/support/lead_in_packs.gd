extends RefCounted

# Stand-in fight packs, for tests: a stand-in keeps a shipped pack's manifest and swaps its one clip
# for a chirp of 8 bars at 400 bpm past a 4096-frame pre-roll (tests/fixtures/ace_stub/lead_in.ogg,
# no music). With a written build of N bars, bars 1 to N play once and the clip loops bars N+1 to
# 8; with none, it loops all 8. The chirp's pitch never repeats, so a loop that lands a sample off
# shows in its sound. Stand-in manifests sit in a folder of their own (MusicRows.stand_in_dir) and
# their stems in a stub stem tree of their own (MusicRows.stem_dir), so the game plays a stand-in
# wherever it would play the pack, whatever the shipped pack carries, and no other test sees them.
#
# The fixture is the chirp encoded to the clip's exact length:
# ffmpeg -f lavfi -i "aevalsrc=exprs='0.5*sin(2*PI*(220*t+180*t*t))':s=44100:d=5" \
#   -af atrim=end_sample=215776 -ac 1 -c:a libvorbis -q:a 0 lead_in.ogg

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const PhaseMusic := preload("res://src/presentation/phase_music.gd")

const CHIRP := "res://tests/fixtures/ace_stub/lead_in.ogg"
const TREE := "ace_lead_in_stub"
const STAND_INS := "user://ace_lead_in_stand_ins"
const BEAT := 6615
const BAR := 4 * BEAT
const ENTRY := 4096
const BARS := 8
const SAMPLES := ENTRY + BARS * BAR


# Plays the stub tone tree for every pack, from a tree of its own, and clears every stand-in an
# earlier run left behind, so each pack plays as shipped until a test stands it in.
static func install() -> void:
	AceStub.install(TREE)
	_clear(STAND_INS)
	MusicRows.stand_in_dir = STAND_INS
	PhaseMusic.reset_for_tests()
	Ace.reset_for_tests()


# Puts every pack back and stops reading stand-ins and the stub tree.
static func uninstall() -> void:
	_clear(STAND_INS)
	MusicRows.stand_in_dir = ""
	MusicRows.stem_dir = ""
	PhaseMusic.reset_for_tests()
	Ace.reset_for_tests()


# The loop point of a stand-in with a written build of build_bars.
static func loop_offset(build_bars: int) -> int:
	return ENTRY + build_bars * BAR


# A stand-in's manifest: the shipped pack's, with the chirp clip looping from loop_at (by default
# build_bars past its entry).
static func manifest(id: String, build_bars: int, loop_at := -1) -> Dictionary:
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MusicRows.take_manifest(id)))
	loop_at = loop_at if loop_at >= 0 else loop_offset(build_bars)
	var file := "lead_in_%d.ogg" % loop_at
	pack["clips"] = {"main": {"bpm": 400, "beat": BEAT, "bar": BAR, "beats_per_bar": 4, "bars": BARS,
		"entry": ENTRY, "exit": SAMPLES, "loop": true, "loop_offset": loop_at,
		"loop_to_bar": build_bars + 1, "sample_count": SAMPLES, "key": pack.get("key", "C"), "key_offset": 0,
		"files": {"drums": file, "bass": file, "other": file}}}
	pack["sections"]["main"]["clip"] = "main"
	return pack


# Stands a pack in with a written build of build_bars (0: it loops from where it starts), or with
# its loop point at loop_at. Each loop point plays its own copy of the chirp, since a stream read
# once keeps its first loop point.
static func stand_in(id: String, build_bars: int, loop_at := -1) -> void:
	var pack := manifest(id, build_bars, loop_at)
	var folder := _folder(id)
	var stems := MusicRows.stem_dir.path_join(folder)
	DirAccess.make_dir_recursive_absolute(stems)
	var chirp := FileAccess.open(stems.path_join(String(pack["clips"]["main"]["files"]["drums"])), FileAccess.WRITE)
	chirp.store_buffer(FileAccess.get_file_as_bytes(CHIRP))
	chirp.close()
	DirAccess.make_dir_recursive_absolute(STAND_INS.path_join(folder))
	var out := FileAccess.open(STAND_INS.path_join(folder).path_join("manifest.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(pack, " "))
	out.close()
	Ace.reset_for_tests()


# Stands a stage pack in on a grid of bar frames: every section keeps its row, and every clip is the
# chirp from its entry for as many whole bars as the chirp holds (8 at 400 bpm). Looping clips loop
# from their first bar; a section re-entering at a later bar re-enters at bar 1.
static func stand_in_stage(manifest_path: String, bar: int) -> void:
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	var bars := mini(BARS, (SAMPLES - ENTRY) / bar)
	var folder := manifest_path.get_base_dir().get_file()
	var stems := MusicRows.stem_dir.path_join(folder)
	DirAccess.make_dir_recursive_absolute(stems)
	for id in pack["clips"]:
		var looped := bool(pack["clips"][id]["loop"])
		var file := "lead_in_stage_%s.ogg" % ("loop" if looped else "once")
		pack["clips"][id] = {"bpm": 60.0 * 44100.0 * 4 / bar, "beat": bar / 4, "bar": bar, "beats_per_bar": 4, "bars": bars,
			"entry": ENTRY, "exit": ENTRY + bars * bar, "loop": looped, "loop_offset": ENTRY if looped else 0, "loop_to_bar": 1,
			"sample_count": ENTRY + bars * bar, "key": pack.get("key", "C"), "key_offset": 0,
			"files": {"drums": file, "bass": file, "other": file}}
		var chirp := FileAccess.open(stems.path_join(file), FileAccess.WRITE)
		chirp.store_buffer(FileAccess.get_file_as_bytes(CHIRP))
		chirp.close()
	for name in pack["sections"]:
		pack["sections"][name].erase("reenter_bar")
	DirAccess.make_dir_recursive_absolute(STAND_INS.path_join(folder))
	var out := FileAccess.open(STAND_INS.path_join(folder).path_join("manifest.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(pack, " "))
	out.close()
	Ace.reset_for_tests()


# The manifest the band of a stage plays from in a run of game.
static func stage_manifest(game: Node, stage: int) -> String:
	var tune: String = game.presentation.audio.level_tune(stage)
	if tune != "":
		return MusicRows.take_manifest(tune)
	return String(MusicRows.ROWS[MusicRows.zone_id(stage, game.ctx.get("stages"))]["ace_manifest"])


# Puts the shipped pack back: its stand-in manifest and the chirps copied for it go.
static func remove(id: String) -> void:
	var folder := _folder(id)
	DirAccess.remove_absolute(STAND_INS.path_join(folder).path_join("manifest.json"))
	var stems := MusicRows.stem_dir.path_join(folder)
	for file in DirAccess.get_files_at(stems) if DirAccess.dir_exists_absolute(stems) else PackedStringArray():
		if file.begins_with("lead_in_"):
			DirAccess.remove_absolute(stems.path_join(file))
	Ace.reset_for_tests()


static func _folder(id: String) -> String:
	return MusicRows.take_manifest(id).get_base_dir().get_file()


static func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for folder in DirAccess.get_directories_at(dir):
		for file in DirAccess.get_files_at(dir.path_join(folder)):
			DirAccess.remove_absolute(dir.path_join(folder).path_join(file))
		DirAccess.remove_absolute(dir.path_join(folder))
