extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const PhaseMusic := preload("res://src/presentation/phase_music.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

# The ten single-loop packs (phase_music.gd): each has a committed flat manifest with one
# looping clip on a whole-bar grid that loops from a whole bar inside the clip: its first bar, or
# the bar after a written build (loop_to_bar names it). Where the gitignored Oggs exist, the
# sequencer loads the pack, starts the boss on "main" and never schedules a Warden section.

var _t := T.new("flat_pack_test")


func _initialize() -> void:
	_rule()
	_kept_per_stand_ins()
	var loaded := 0
	for id in PhaseMusic.TRACKS:
		var path: String = PhaseMusic.manifest_of(id)
		_t.check("%s manifest is committed" % id, FileAccess.file_exists(path))
		if not FileAccess.file_exists(path):
			continue
		var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		_t.check("%s is flat with one looping clip" % id, bool(m.get("flat", false)) and m["clips"].keys() == ["main"] and bool(m["clips"]["main"]["loop"]) and m["sections"].keys() == ["main"])
		var c: Dictionary = m["clips"]["main"]
		_t.check("%s is whole bars on its grid and loops from a whole bar" % id, _whole_bars(c), "loop_offset %s, loop_to_bar %s" % [c["loop_offset"], c.get("loop_to_bar")])
		_t.check("%s starts a written build on its bar 1, with no pickup before it" % id, _build_on_bar_one(c),
			"entry %s, bar 1 at %s, loop_offset %s: move bar 1 to the entry or drop the build" % [c["entry"], Ace.downbeat(c), c["loop_offset"]])
		_t.check("%s keeps the profiles and breath the sequencer reads" % id, m["profiles"].has("full") and m["breath"].has("hard"))
		var ogg: String = path.get_base_dir().path_join("main.drums.ogg")
		if not FileAccess.file_exists(ogg):
			continue
		var ace := Ace.new(path)
		_t.check("%s loads" % id, ace.ready(), ace.missing)
		if not ace.ready():
			continue
		loaded += 1
		ace.start_boss(0)
		_t.eq("%s boss opens on main, not a pivot" % id, ace.pending.get("section", ""), "main")
		ace.advance(44100)
		ace.set_warden_state("telegraph")
		ace.set_warden_state("open")
		_t.eq("%s drop_now is refused" % id, ace.drop_now(), -1)
		var mode_before := ace.mode
		ace.warden_broken()
		ace.commit_warden()
		_t.eq("%s keeps its mode through a Warden break" % id, ace.mode, mode_before)
		var out := ace.render(8192)
		var peak := 0.0
		for f in out:
			peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
		_t.check("%s sounds" % id, peak > 0.05, "peak %.3f" % peak)
		_t.eq("%s stays on main" % id, ace.section if ace.section != "" else String(ace.pending.get("section", "")), "main")
	print("flat_pack_test: %d of %d packs had Oggs and were played" % [loaded, PhaseMusic.TRACKS.size()])
	quit(_t.verdict())


# The loop rule holds for a pack with a written build as for one without, and refuses a loop point
# off the bar or a loop_to_bar that names another bar.
func _rule() -> void:
	var plain: Dictionary = LeadIn.manifest("anthem-brindle", 0)["clips"]["main"]
	var built: Dictionary = LeadIn.manifest("anthem-brindle", 4)["clips"]["main"]
	var off_bar: Dictionary = LeadIn.manifest("anthem-brindle", 2, LeadIn.ENTRY + 5 * LeadIn.BAR / 2)["clips"]["main"]
	var misnamed := built.duplicate()
	misnamed["loop_to_bar"] = 1
	_t.check("a pack that loops from its first bar, or after a 4-bar build, keeps the loop rule", _whole_bars(plain) and _whole_bars(built))
	_t.check("a loop point off the bar, or a loop_to_bar naming another bar, breaks it", not _whole_bars(off_bar) and not _whole_bars(misnamed))
	var pickup := built.duplicate()
	pickup["downbeat"] = LeadIn.ENTRY + LeadIn.BEAT
	_t.check("a written build with a pickup before its bar 1 is refused, and the band plays no build for it",
		_build_on_bar_one(plain) and _build_on_bar_one(built) and not _build_on_bar_one(pickup)
		and Ace.build_frames_of(_one_clip_pack("pickup", pickup)) == 0 and Ace.build_frames_of(_one_clip_pack("built", built)) == 4 * LeadIn.BAR)


# Whole bars on the clip's grid, looping from bar loop_to_bar (1 when absent): a whole number of bars
# past the entry, inside the clip.
func _whole_bars(c: Dictionary) -> bool:
	var bar := int(c["bar"])
	var into := int(c["loop_offset"]) - int(c["entry"])
	var named: int = 1 if c.get("loop_to_bar") == null else int(c["loop_to_bar"])
	return bar == 4 * int(c["beat"]) and int(c["exit"]) - int(c["entry"]) == int(c["bars"]) * bar \
		and into >= 0 and into % bar == 0 and int(c["loop_offset"]) < int(c["exit"]) and named == into / bar + 1


# Writes a flat pack of the one clip under user:// and returns its manifest path.
func _one_clip_pack(name: String, clip: Dictionary) -> String:
	var dir := "user://%s_build_rule/%s" % [_t.suite, name]
	DirAccess.make_dir_recursive_absolute(dir)
	var out := FileAccess.open(dir.path_join("manifest.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify({"flat": true, "sections": {"main": {"clip": "main"}}, "clips": {"main": clip}}))
	out.close()
	return dir.path_join("manifest.json")


# A written build (a loop point past the entry) starts on bar 1: the clip's entry is its downbeat.
func _build_on_bar_one(c: Dictionary) -> bool:
	return int(c["loop_offset"]) == int(c["entry"]) or Ace.downbeat(c) == int(c["entry"])


# Which phase packs are on disk is kept per stem tree and per stand-in folder: a stand-in whose
# stems are missing is no pack on disk, though the shipped pack read before it was.
func _kept_per_stand_ins() -> void:
	LeadIn.install()
	MusicRows.stand_in_dir = ""
	var shipped := PhaseMusic.available("anthem-brindle")
	var pack := LeadIn.manifest("anthem-brindle", 0)
	pack["clips"]["main"]["files"] = {"drums": "missing.ogg", "bass": "missing.ogg", "other": "missing.ogg"}
	var folder := LeadIn.STAND_INS.path_join(MusicRows.take_manifest("anthem-brindle").get_base_dir().get_file())
	DirAccess.make_dir_recursive_absolute(folder)
	var out := FileAccess.open(folder.path_join("manifest.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(pack))
	out.close()
	MusicRows.stand_in_dir = LeadIn.STAND_INS
	var stood := PhaseMusic.available("anthem-brindle")
	LeadIn.uninstall()
	_t.check("a phase pack's availability is asked again under another stand-in folder", shipped and not stood,
		"shipped on disk: %s; stand-in with missing stems on disk: %s" % [shipped, stood])
