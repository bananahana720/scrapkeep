extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

const REL := "spillway/manifest.json"


func _write(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{}")
	f.close()


func _remove(dir: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _initialize() -> void:
	var t := T.new("ace_export_path_test")
	var tmp := OS.get_temp_dir().path_join("ace_export_path_%d" % OS.get_process_id())
	var res_path := MusicRows.ACE_ROOT + REL
	var absent := MusicRows.ACE_ROOT + "no_such_theme/manifest.json"

	DirAccess.make_dir_recursive_absolute(tmp)
	t.eq("neither resolves to nothing", MusicRows.resolve_manifest(absent, tmp), "")
	var none := Ace.new(absent, tmp)
	t.check("neither is not ready", not none.ready() and not none.missing.is_empty(), "ready=%s missing=%s" % [none.ready(), none.missing])

	var sidecar_manifest := tmp.path_join("music_ace").path_join(absent.trim_prefix(MusicRows.ACE_ROOT))
	_write(sidecar_manifest)
	t.eq("sidecar found", MusicRows.resolve_manifest(absent, tmp), sidecar_manifest)

	_write(tmp.path_join("music_ace").path_join(REL))
	t.check("the committed manifest is in the source tree", FileAccess.file_exists(ProjectSettings.globalize_path(res_path)), res_path)
	t.eq("source tree first over sidecar", MusicRows.resolve_manifest(res_path, tmp), ProjectSettings.globalize_path(res_path))

	_remove(tmp)
	quit(t.verdict())
