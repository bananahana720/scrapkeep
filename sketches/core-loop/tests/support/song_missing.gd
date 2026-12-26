extends RefCounted

const MusicRows := preload("res://src/presentation/music_rows.gd")

# Takes the recording of one song away, as a checkout without it has it: the synth then plays that song.
# The other songs stay where they are, seen through a folder of links. AceStub.install() comes before this.


static func without(pack: String) -> void:
	var from := MusicRows.stem_dir if MusicRows.stem_dir != "" else "res://assets/music_ace"
	var root := "user://music_without_" + pack
	DirAccess.make_dir_recursive_absolute(root)
	var dir := DirAccess.open(root)
	for name in DirAccess.get_directories_at(from):
		if name != pack and not dir.dir_exists(name):
			dir.create_link(ProjectSettings.globalize_path(from.path_join(name)), ProjectSettings.globalize_path(root.path_join(name)))
	MusicRows.stem_dir = root
