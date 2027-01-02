extends RefCounted

# What a recording for a listener has to hold: the real songs, or no music at all. Where a song is missing the game plays
# its built-in band, which nobody is meant to judge. A tool that records asks may_start() before it makes the game.
const MusicRows := preload("res://src/presentation/music_rows.gd")

const LIST := "res://assets/music_ace/STEMS.sha256"
# The exit code of a recording that was refused.
const REFUSED := 3

# Set before the game's sound is made: songs and band stay silent. Hits and warnings sound as ever, and so do the tuned
# notes of hits and events, which run over the effects (MusicDsp.STINGER_BUS).
static var music_off := false


# The first song file that is not there, or "".
static func missing_song() -> String:
	for line in FileAccess.get_file_as_string(LIST).split("\n", false):
		var file := line.get_slice("  ", 1).strip_edges()
		var manifest := MusicRows.resolve_manifest("res://assets/music_ace/".path_join(file.get_base_dir()).path_join("manifest.json"))
		if manifest == "" or not FileAccess.file_exists(MusicRows.stem_file(manifest, file.get_file())):
			return file
	return ""


# False when the recording must not be made. Without music it always may.
static func may_start(with_music: bool) -> bool:
	music_off = not with_music
	if not with_music:
		return true
	var missing := missing_song()
	if missing != "":
		printerr("recording refused: the song file %s is missing, and the built-in band would play in its place. Put the songs there, or record without music." % missing)
	return missing == ""


# A film is often made for its picture alone, so it may go on without the songs, but never with the band in their place.
static func film_starts() -> void:
	if music_off:
		return
	var missing := missing_song()
	if missing != "":
		music_off = true
		printerr("this film has no music: the song file %s is missing" % missing)


static func reset_for_tests() -> void:
	music_off = false
