extends RefCounted

# Which tool made a pack's audio, read from the pack's own manifest ("made_with"), and the credit
# that tool's licence asks the player to see. A pack without "made_with" carries no credit.
# NOTICE at the project root holds the same notice text; music_credit_test.gd keeps them equal.

const MusicRows := preload("res://src/presentation/music_rows.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")

const PACKS := "res://assets/music_ace/"
const LINE := "Made with %s (%s)"
const ABOUT := "Some music made with %s (%s)"
const NAME := "%s (%s)"
const TOOLS := {
	"ace-music-v1-flash": {
		"name": "ACE Music",
		"address": "acemusic.ai",
		"link": "https://acemusic.ai",
		"notice": "ACE Music v1 Flash is licensed under the ACE Music v1 Flash Community License Agreement, Copyright © 2026 TimeDomain, Inc. All Rights Reserved.",
	},
}

# A folder that stands in for assets/music_ace/ (tests point it at a fixture).
static var pack_root := ""
static var _made_with := {}
static var _tracks := {}
# How many manifests the main thread had to read itself.
static var read_in_place := 0
# The worker task that reads every manifest once, -1 when none runs, and what it has found.
static var _reading := -1
static var _found := {}
static var _all_read := false


static func reset_for_tests() -> void:
	release()
	_reading = -1
	_found.clear()
	_all_read = false
	pack_root = ""
	_made_with.clear()
	_tracks.clear()
	read_in_place = 0


static func of_track(id: String) -> Dictionary:
	if not _tracks.has(id):
		_tracks[id] = of_manifest(manifest_of_track(id))
	return _tracks[id]


static func of_manifest(manifest_path: String) -> Dictionary:
	return TOOLS.get(made_with(manifest_path), {})


static func made_with(manifest_path: String) -> String:
	if manifest_path == "":
		return ""
	_take()
	if not _made_with.has(manifest_path):
		_made_with[manifest_path] = _read_made_with(manifest_path)
		read_in_place += 1
	return _made_with[manifest_path]


static func line(credit: Dictionary) -> String:
	return "" if credit.is_empty() else LINE % [credit["name"], credit["address"]]


static func name_line(credit: Dictionary) -> String:
	return "" if credit.is_empty() else NAME % [credit["name"], credit["address"]]


static func about_line(credit: Dictionary) -> String:
	return "" if credit.is_empty() else ABOUT % [credit["name"], credit["address"]]


# The credit of each tool that made at least one pack on disk, in TOOLS order.
static func on_disk() -> Array[Dictionary]:
	var tools := {}
	for pack in pack_folders():
		var tool := made_with(PACKS + pack + "/manifest.json")
		if TOOLS.has(tool):
			tools[tool] = true
	var out: Array[Dictionary] = []
	for tool in TOOLS:
		if tools.has(tool):
			out.append(TOOLS[tool])
	return out


# There are 150 small files, and the disk may keep the game waiting for any of them. A tune can be found in the middle
# of a fight, so a worker reads them all while the game starts.
static func read_ahead() -> void:
	if _reading < 0 and not _all_read:
		_reading = WorkerThreadPool.add_task(_read_all.bind(_found), false, "music credits")


static func all_read() -> bool:
	_take()
	return _all_read


# Waits for the worker: for leaving the game.
static func release() -> void:
	if _reading >= 0:
		if WorkerThreadPool.wait_for_task_completion(_reading) != OK:
			push_error("the worker that reads the music credits is gone")
		_keep()


static func _take() -> void:
	if _reading >= 0 and WorkerThreadPool.is_task_completed(_reading):
		release()


static func _keep() -> void:
	_reading = -1
	_all_read = true
	_made_with.merge(_found)


# For the worker: it touches nothing but `into`.
static func _read_all(into: Dictionary) -> void:
	for pack in pack_folders():
		into[PACKS + pack + "/manifest.json"] = _read_made_with(PACKS + pack + "/manifest.json")


# One name line per tool that made at least one pack on disk, for the closing credits.
static func roll_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for credit in on_disk():
		out.append(name_line(credit))
	return out


static func pack_folders() -> PackedStringArray:
	var out := PackedStringArray()
	for root in _roots():
		for pack in DirAccess.get_directories_at(root):
			if not pack in out:
				out.append(pack)
	return out


# The pack a jukebox record or radio take plays, as spin() and radio_play() in audio.gd pick it.
static func manifest_of_track(id: String) -> String:
	var take := RadioTakes.take(id)
	if not take.is_empty():
		var own := MusicRows.take_manifest(id)
		return own if own != "" else manifest_of_track(String(take["parent"]))
	var row := TuneRows.row(id)
	if row.is_empty():
		return ""
	var source: Dictionary = row["source"]
	match String(source["kind"]):
		"menu":
			var named := MusicRows.take_manifest(id)
			return named if named != "" else MusicRows.take_manifest(String(source["pack"]))
		"boss":
			return MusicRows.take_manifest(String(source["boss"]))
		"pack":
			return MusicRows.take_manifest(String(source.get("pack", id)))
	return str(MusicRows.ROWS.get(String(source["zone"]), {}).get("ace_manifest", ""))


static func _roots() -> PackedStringArray:
	if pack_root != "":
		return PackedStringArray([ProjectSettings.globalize_path(pack_root)])
	var out := PackedStringArray()
	for root in [ProjectSettings.globalize_path(PACKS), OS.get_executable_path().get_base_dir().path_join("music_ace")]:
		if DirAccess.dir_exists_absolute(root):
			out.append(root)
	return out


static func _resolve(manifest_path: String) -> String:
	if pack_root == "":
		return MusicRows.resolve_manifest(manifest_path)
	var file := ProjectSettings.globalize_path(pack_root).path_join(manifest_path.trim_prefix(PACKS))
	return file if manifest_path.begins_with(PACKS) and FileAccess.file_exists(file) else ""


# A mark the credits cannot read: "made_with" is present but is not a tool TOOLS knows by name.
# Returns the mark as written, or "" when the pack has no mark or a sound one.
static func mark_fault(manifest_path: String) -> String:
	var manifest := _marked_manifest(manifest_path)
	if not manifest.has("made_with"):
		return ""
	var mark = manifest["made_with"]
	return "" if mark is String and TOOLS.has(mark) else JSON.stringify(mark)


static func _read_made_with(manifest_path: String) -> String:
	var mark = _marked_manifest(manifest_path).get("made_with", "")
	return mark if mark is String else ""


# The pack's manifest, read only when it holds a "made_with" key at all.
static func _marked_manifest(manifest_path: String) -> Dictionary:
	var file := _resolve(manifest_path)
	if file == "":
		return {}
	var text := FileAccess.get_file_as_string(file)
	if not text.contains("\"made_with\""):
		return {}
	var parsed = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}
