extends SceneTree

const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# Whether a tune's pack can play depends on the folder its stems are read from. A test that
# swaps that folder for the stub tone tree, and the next test in the same batch that swaps it
# back, must each read the answer for the folder in use, never one cached for the other.

const TUNES := ["modifier-par", "modifier-curse", "secret-dig-dub"]

var t := T.new("tune_available_stem_dir_test")


func _initialize() -> void:
	var shipped_dir := MusicRows.stem_dir
	var shipped := {}
	for id in TUNES:
		shipped[id] = MusicRows.pack_on_disk(TuneMoments.manifest_of(id))
		t.eq("%s reads its shipped stems" % id, TuneMoments.available(id), shipped[id])
	AceStub.install()
	for id in TUNES:
		t.check("%s plays from the stub tone tree" % id, TuneMoments.available(id))
	MusicRows.stem_dir = shipped_dir
	for id in TUNES:
		t.eq("%s reads its shipped stems again" % id, TuneMoments.available(id), shipped[id])
	quit(t.verdict())
