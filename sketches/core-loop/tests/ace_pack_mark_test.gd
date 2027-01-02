extends SceneTree

const MusicCredit := preload("res://src/presentation/music_credit.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const T := preload("res://tests/support/t.gd")

# A pack whose audio was made with ACE Music v1 Flash names it as made_with in its own manifest, so
# the game credits ACE Music wherever the pack plays (licenses/ACE-Music-v1-Flash-Community-License.txt,
# section 3). The mark is all the game reads of a pack's maker, so MADE_WITH_ACE is the record the
# marks are checked against: a pack installed or repacked with --made-with ace-music-v1-flash joins it.
#   - every listed pack's own manifest credits ACE Music, read the way the game reads it;
#   - each boss record credits ACE Music, as it plays the pack its fight opens on.
# The manifests are committed; no Oggs are read.
# PLANT --plant-lost-mark -> [every pack made with ACE Music credits it from its own manifest]

const ACE := "ace-music-v1-flash"
const MADE_WITH_ACE := [
	"anthem_brindle", "anthem_brindle_heavy", "anthem_brindle_heavier",
	"anthem_gate_crane", "anthem_gate_crane_dancehall", "anthem_gate_crane_heavy",
	"miniboss", "miniboss_heavy",
	"champion_hype", "anthem_champion",
	"anthem_haul_skip", "anthem_haul_skip_heavy",
	"anthem_waking", "anthem_waking_heavy", "anthem_waking_heavier",
	"anthem_cable_tender", "anthem_cable_tender_heavy",
	"anthem_mind", "anthem_mind_heavy", "anthem_mind_heavier",
	"event_arena",
]
const STRIPPED := "user://ace_pack_mark_test/"

var _t := T.new("ace_pack_mark_test")


func _initialize() -> void:
	MusicCredit.reset_for_tests()
	var credit: Dictionary = MusicCredit.TOOLS[ACE]
	var lost := []
	for pack in MADE_WITH_ACE:
		var manifest := _manifest(pack)
		if MusicCredit.of_manifest(manifest) != credit:
			lost.append("%s says %s" % [pack, var_to_str(MusicCredit.made_with(manifest))])
	_t.eq("every pack made with ACE Music credits it from its own manifest", lost, [])
	_t.eq("Heavyweight credits ACE Music", MusicCredit.of_track("miniboss"), credit)
	for boss in TuneRows.BOSSES:
		_t.eq("the boss-%s record credits ACE Music" % boss, MusicCredit.of_track("boss-" + boss), credit)
	MusicCredit.reset_for_tests()
	quit(_t.verdict())


# The pack's committed manifest; under --plant-lost-mark the first pack's is a copy without its mark.
func _manifest(pack: String) -> String:
	var path := MusicCredit.PACKS + pack + "/manifest.json"
	if pack != MADE_WITH_ACE[0] or not T.plant_active("--plant-lost-mark"):
		return path
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	parsed.erase("made_with")
	DirAccess.make_dir_recursive_absolute(STRIPPED + pack)
	var copy := STRIPPED + pack + "/manifest.json"
	FileAccess.open(copy, FileAccess.WRITE).store_string(JSON.stringify(parsed, " "))
	return copy
