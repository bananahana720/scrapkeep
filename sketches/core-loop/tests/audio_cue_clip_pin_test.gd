extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const SpecialAudio := preload("res://src/presentation/special_audio.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

const LINE := "Eyes on the spillway."

const SPECIAL_CUES := [
	"foreman rammed spawn: special_spawn foreman_spawn beat",
	"foreman rammed tell: special_tell foreman_tell now",
	"foreman rammed drop: special_drop foreman_spawn beat",
	"foreman rammed break: special_break foreman_break now",
	"foreman clean spawn: special_spawn foreman_spawn beat",
	"foreman clean tell: special_tell foreman_tell now",
	"foreman clean drop: special_drop foreman_spawn beat",
	"foreman clean break: special_break foreman_break now",
	"dispatcher rammed spawn: special_spawn dispatcher_spawn beat",
	"dispatcher rammed tell: special_tell dispatcher_tell now",
	"dispatcher rammed drop: special_drop dispatcher_spawn beat",
	"dispatcher rammed break: special_break dispatcher_break now",
	"dispatcher clean spawn: special_spawn dispatcher_spawn beat",
	"dispatcher clean tell: special_tell dispatcher_tell now",
	"dispatcher clean drop: special_drop dispatcher_spawn beat",
	"dispatcher clean break: special_break dispatcher_break now",
	"splitter rammed spawn: special_spawn splitter_spawn beat",
	"splitter rammed tell: special_tell splitter_tell now",
	"splitter rammed drop: special_drop splitter_spawn beat",
	"splitter rammed break: special_break splitter_break_split now",
	"splitter clean spawn: special_spawn splitter_spawn beat",
	"splitter clean tell: special_tell splitter_tell now",
	"splitter clean drop: special_drop splitter_spawn beat",
	"splitter clean break: special_break splitter_break_clean now",
	"linker rammed spawn: special_spawn linker_spawn beat",
	"linker rammed tell: special_tell linker_tell now",
	"linker rammed drop: special_drop linker_spawn beat",
	"linker rammed break: special_break linker_break now",
	"linker clean spawn: special_spawn linker_spawn beat",
	"linker clean tell: special_tell linker_tell now",
	"linker clean drop: special_drop linker_spawn beat",
	"linker clean break: special_break linker_break now",
	"chaser rammed spawn: enemy_spawned enemy_arrive now",
	"chaser rammed tell: ",
	"chaser rammed drop: ",
	"chaser rammed break: ",
]

const CLIPS := [
	"files written: true",
	"dict loaded true",
	"dict sable|Eyes on the spillway. -> <root>/dict/sable.wav",
	"dict sable|  EYES ON THE SPILLWAY.   -> <root>/dict/sable.wav",
	"dict rivet|Eyes on the spillway. -> <root>/dict/rivet_any.wav",
	"arr loaded true",
	"arr brindle|Thank you. -> <root>/arr/voice/brindle/intro.wav",
	"arr/voice loaded true",
	"arr/voice brindle|Thank you. -> <root>/arr/voice/brindle/intro.wav",
	"keys loaded true",
	"keys tally|Hold it. -> <root>/keys/tally.wav",
	"keys kest|Go on. -> <root>/keys/kest.wav",
	"speakers loaded true",
	"speakers moss|Bench line. -> <root>/speakers/moss.wav",
	"speakers moss|Anything else. -> <root>/speakers/moss_any.wav",
	"json/named.json loaded true",
	"json/named.json sable|Eyes on the spillway. -> <root>/json/named/sable.wav",
	"json/named.json sable|  EYES ON THE SPILLWAY.   -> <root>/json/named/sable.wav",
	"nested/voice/sub loaded true",
	"nested/voice/sub sable|Eyes on the spillway. -> <root>/nested/voice/sub/deep.wav",
	"nested/voice/sub sable|  EYES ON THE SPILLWAY.   -> <root>/nested/voice/sub/deep.wav",
	"nested/voice/sub rivet|Eyes on the spillway. -> <root>/nested/up.wav",
	"nested/voice loaded true",
	"nested/voice sable|Eyes on the spillway. -> <root>/nested/voice/sub/deep.wav",
	"nested/voice sable|  EYES ON THE SPILLWAY.   -> <root>/nested/voice/sub/deep.wav",
	"nested/voice rivet|Eyes on the spillway. -> <root>/nested/up.wav",
	"abs loaded true",
	"abs sable|Eyes on the spillway. -> <root>/abs/abs.wav",
	"abs sable|  EYES ON THE SPILLWAY.   -> <root>/abs/abs.wav",
	"blank loaded false",
	"missing loaded false",
	"synth loaded false sable ",
]

class FakeCtx:
	extends RefCounted
	var events: Node

class FakeSpecial:
	extends Node3D
	signal special_tell(moment: String)
	signal died(where: Vector3, scrap: int)
	signal dispatched(add: Node3D)
	var rammed_at_ground := false

var _t := T.new("audio_cue_clip_pin_test")


func _process(_delta: float) -> bool:
	_t.eq("audio asks for the same cue at each special's spawn, tell, drop and break", _special_cues(), SPECIAL_CUES)
	_t.eq("voice_clip_for returns the same clip for every manifest shape", _clips(), CLIPS)
	var audio_names: Array = (Audio as GDScript).get_script_method_list().map(func(m): return m["name"])
	audio_names.append_array((Audio as GDScript).get_script_property_list().map(func(p): return p["name"]))
	_t.eq("audio.gd keeps its voice calls and reads no manifest of its own",
		["voice_mode", "voice_clip_for", "set_voice_mode", "_voice_clips", "_load_voice_manifest", "_ingest_voice_entries",
			"_ingest_voice_manifest", "_register_voice_clip", "_resolve_voice_file"].filter(func(n): return n in audio_names),
		["voice_mode", "voice_clip_for", "set_voice_mode"])
	var special_names: Array = (SpecialAudio as GDScript).get_script_method_list().map(func(m): return m["name"])
	_t.eq("SpecialAudio keeps its players and forwards no cue",
		["heard", "presence_player", "cue", "rammed", "is_special"].filter(func(n): return n in special_names), ["heard", "presence_player"])
	_t.eq("SfxBank keeps its files and no list of specials",
		["FILE_SOUNDS", "SPECIALS"].filter(func(n): return (SfxBank as GDScript).get_script_constant_map().has(n)), ["FILE_SOUNDS"])
	quit(_t.verdict())
	return true


func _clips() -> Array:
	var root_abs := ProjectSettings.globalize_path("user://audio_cue_clip_pin_%d" % OS.get_process_id())
	_remove(root_abs)
	var wrote := true
	for file in ["dict/sable.wav", "dict/rivet_any.wav", "dict/cannon.wav", "arr/voice/brindle/intro.wav",
			"arr/voice/brindle/alt.wav", "arr/voice/brindle/audition.wav", "arr/voice/cannon/line.wav",
			"keys/tally.wav", "keys/kest.wav", "speakers/moss.wav", "speakers/moss_any.wav",
			"json/named/sable.wav", "nested/voice/sub/deep.wav", "nested/up.wav", "abs/abs.wav"]:
		wrote = _put(root_abs.path_join(file), "RIFF") and wrote
	wrote = _put(root_abs.path_join("dict/manifest.json"), JSON.stringify({"clips": [
		{"speaker": " Sable ", "text": LINE, "file": "sable.wav"},
		{"caller": "rivet", "line": "", "path": "rivet_any.wav"},
		{"speaker": "cannon", "text": LINE, "file": "cannon.wav"},
		{"speaker": "kest", "text": LINE, "wav": "missing.wav"},
		"not a row",
	]})) and wrote
	wrote = _put(root_abs.path_join("arr/voice/manifest.json"), JSON.stringify([
		{"speaker": "brindle", "text": "Thank you.", "file": "voice/brindle/intro.wav"},
		{"speaker": "brindle", "text": "Thank you.", "file": "voice/brindle/alt.wav", "audition_only": true},
		{"speaker": "brindle", "text": "Audition take.", "file": "voice/brindle/audition.wav", "audition_only": true},
		{"speaker": "cannon", "text": LINE, "file": "voice/cannon/line.wav"},
	])) and wrote
	wrote = _put(root_abs.path_join("keys/manifest.json"), JSON.stringify({"entries": {
		"say|Tally|Hold it.": "tally.wav", "Kest": {"Go on.": "kest.wav"}, "say|cannon|Boom.": "tally.wav"}})) and wrote
	wrote = _put(root_abs.path_join("speakers/manifest.json"), JSON.stringify({"speakers": {
		" Moss ": {"Bench line.": "moss.wav", "*": "moss_any.wav"}, "cannon": {"*": "moss.wav"}}})) and wrote
	wrote = _put(root_abs.path_join("json/named.json"), JSON.stringify({"lines": [{"speaker": "sable", "text": LINE, "file": "named/sable.wav"}]})) and wrote
	wrote = _put(root_abs.path_join("nested/voice/manifest.json"), JSON.stringify([
		{"speaker": "sable", "text": LINE, "file": "sub/deep.wav"}, {"speaker": "rivet", "text": LINE, "file": "up.wav"}])) and wrote
	wrote = _put(root_abs.path_join("abs/manifest.json"), JSON.stringify([
		{"speaker": "sable", "text": LINE, "file": root_abs.path_join("abs/abs.wav")},
		{"speaker": "rivet", "text": LINE, "file": "res://missing_voice.wav"},
		{"speaker": "kest", "text": LINE, "file": root_abs.path_join("abs/gone.wav")}])) and wrote
	wrote = _put(root_abs.path_join("blank/manifest.json"), "  \n") and wrote
	var out: Array = ["files written: %s" % wrote]
	var audio := Audio.new()
	var asks := [["sable", LINE], ["sable", "  EYES ON THE SPILLWAY.  "], ["rivet", LINE], ["cannon", LINE], ["kest", LINE],
		["brindle", "Thank you."], ["brindle", "Audition take."], ["tally", "Hold it."], ["kest", "Go on."], ["cannon", "Boom."],
		["moss", "Bench line."], ["moss", "Anything else."], ["moss", ""], ["june", LINE]]
	for dir in ["dict", "arr", "arr/voice", "keys", "speakers", "json/named.json", "nested/voice/sub", "nested/voice", "abs",
			"blank", "missing"]:
		audio.set_voice_mode("tts", root_abs.path_join(dir))
		out.append("%s loaded %s" % [dir, audio.voice_manifest_loaded()])
		for ask in asks:
			var clip: String = audio.voice_clip_for(ask[0], ask[1])
			if clip != "":
				out.append("%s %s|%s -> %s" % [dir, ask[0], ask[1], clip.replace(root_abs, "<root>")])
	audio.set_voice_mode("synth", root_abs.path_join("dict"))
	out.append("synth loaded %s sable %s" % [audio.voice_manifest_loaded(), audio.voice_clip_for("sable", LINE)])
	audio.free()
	_remove(root_abs)
	return out


func _put(path: String, text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return FileAccess.file_exists(path)


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove(path.path_join(sub))
	for file in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _special_cues() -> Array:
	var events := GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = events
	var audio := Audio.new()
	audio.setup(ctx)
	audio.bake_now()
	var out: Array = []
	var cases := [["foreman", true], ["foreman", false], ["dispatcher", true], ["dispatcher", false],
		["splitter", true], ["splitter", false], ["linker", true], ["linker", false], ["chaser", true]]
	for row in cases:
		var body := FakeSpecial.new()
		root.add_child(body)
		body.rammed_at_ground = row[1]
		var head := "%s %s " % [row[0], "rammed" if row[1] else "clean"]
		out.append(head + "spawn: " + _said(audio, func(): audio._on_enemy_spawned(body, row[0])))
		out.append(head + "tell: " + _said(audio, func(): body.special_tell.emit("tell")))
		out.append(head + "drop: " + _said(audio, func(): body.dispatched.emit(null)))
		out.append(head + "break: " + _said(audio, func(): body.died.emit(Vector3.ZERO, 0)))
		body.free()
	audio.free()
	events.free()
	return out


func _said(audio: Audio, act: Callable) -> String:
	audio._last_start.clear()
	audio.cue_log.clear()
	act.call()
	return "; ".join(audio.cue_log.map(func(entry: Array): return "%s %s %s" % [entry[0], entry[1], entry[2]]))
