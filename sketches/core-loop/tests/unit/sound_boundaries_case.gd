extends RefCounted

const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const VoiceSynth := preload("res://src/presentation/voice_synth.gd")
const SourceScan := preload("res://tests/support/source_scan.gd")

const AUDIO_LOOKUP := "(?m)^[^\\n]*(?:presentation\\.audio\\b|get\\(\"audio\"\\)|\"presentation\", \"audio\"|get_node_or_null\\(\"Presentation\"\\)|has_method\\(\"audio\"\\)|call\\(\"audio\"\\))[^\\n]*"


static func audio_lookup_rows(t, files: Dictionary) -> Array[String]:
	var rows: Array[String] = []
	for path in files:
		for m in SourceScan.search(t, files[path], AUDIO_LOOKUP):
			rows.append("%s: %s" % [path, m.get_string(0).strip_edges()])
	rows.sort()
	return rows


func run(t) -> void:
	var files := SourceScan.sources(t, ["res://src", "res://tools"])

	var global_patterns := [
		["audio private reach", "(?:\\b|_)audio\\._(?:admit|start|flush_flow|music_pb|finish_opening|rest_task|on_node_added)\\b"],
		["music_engine private reach", "\\bengine\\._(?:bar_step|parameter_phrase_due|cadence_bar|floor|add_action)\\b"],
		["ace_sequencer private reach", "\\bace\\._parameter_danger_floor\\b"],
		["sfx_bank private reach", "\\bSfxBank\\._(?:said|motif_score)\\b"],
	]
	var presentation_patterns := [
		["event_director private park reach from presentation", "(?:\\bdirector|_park_director\\(\\))\\._park_"],
		["ultimate private beat reach from presentation", "\\bult\\._beat\\b"],
	]

	var global_hits: Array[String] = []
	var presentation_hits: Array[String] = []
	for path in files:
		var text: String = files[path]
		for row in global_patterns:
			if not SourceScan.search(t, text, row[1]).is_empty():
				global_hits.append("%s (%s)" % [path, row[0]])
		if path.begins_with("res://src/presentation/"):
			for row in presentation_patterns:
				if not SourceScan.search(t, text, row[1]).is_empty():
					presentation_hits.append("%s (%s)" % [path, row[0]])

	t.eq("src and tools have no closed sound underscore reach-ins", global_hits, [])
	t.eq("src/presentation has no event_director._park_ or ult._beat reach-ins", presentation_hits, [])

	var natural := SourceScan.text(t, "res://src/world/events/natural.gd")
	var natural_bad: Array[String] = []
	for needle in [
		"res://src/presentation/audio.gd",
		"res://src/presentation/sfx_bank.gd",
		"res://src/presentation/rows.gd",
		"res://src/presentation/harmony.gd",
		"get_signal_connection_list(\"world_fact\")",
	]:
		if natural.contains(needle):
			natural_bad.append(needle)
	t.eq("natural.gd drops audio preloads and world_fact hijack", natural_bad, [])

	var ending := SourceScan.text(t, "res://src/ui/ending_sequence.gd")
	t.check(
		"ending_sequence.gd uses play_ending_summary without touching audio.engine",
		ending.contains("audio.play_ending_summary()") and not ending.contains("audio.engine.menu_theme"),
	)

	t.eq("VoiceSynth.parse_said splits speaker and text", VoiceSynth.parse_said("say|sable|line|two"), ["sable", "line|two"])
	t.eq("VoiceSynth.parse_said handles missing text", VoiceSynth.parse_said("say|sable"), ["sable", ""])
	var method_names := (SfxBank as GDScript).get_script_method_list().map(func(m): return m["name"])
	var voice_methods := (VoiceSynth as GDScript).get_script_method_list().map(func(m): return m["name"])
	t.check(
		"SfxBank promotes motif_score and VoiceSynth owns parse_said without forwarding copies",
		method_names.has("motif_score") and not method_names.has("_motif_score") and not method_names.has("_said") and not method_names.has("parse_said")
		and voice_methods.has("parse_said") and not voice_methods.has("_said"),
	)

	var bus_index_allowed := [
		"res://src/presentation/mix_rows.gd",
		"res://src/presentation/audio.gd",
		"res://src/presentation/music_dsp.gd",
	]
	var bus_const_allowed := ["res://src/presentation/mix_rows.gd"]
	var ace_root_allowed := ["res://src/presentation/music_rows.gd"]
	var bus_const_pattern := "(?m)^[ \\t]*const\\s+[A-Za-z0-9_]+\\s*(?::\\s*(?:String|StringName)\\s*)?:?=\\s*&?[\"'](?:Master|Music|SFX|UI|Ambient|StingerMusic)[\"']"

	var src_files := SourceScan.sources(t, ["res://src"])

	var bus_index_hits: Array[String] = []
	var bus_const_hits: Array[String] = []
	var ace_root_hits: Array[String] = []
	for path in src_files:
		var text: String = src_files[path]
		if text.contains("AudioServer.get_bus_index(") and not bus_index_allowed.has(path):
			bus_index_hits.append(path)
		if not SourceScan.search(t, text, bus_const_pattern).is_empty() and not bus_const_allowed.has(path):
			bus_const_hits.append(path)
		if text.contains("res://assets/music_ace/") and not ace_root_allowed.has(path):
			ace_root_hits.append(path)

	t.eq("src has no unapproved AudioServer.get_bus_index calls", bus_index_hits, [])
	t.eq("src declares bus name constants only in mix_rows.gd", bus_const_hits, [])
	t.eq("src writes res://assets/music_ace/ only in music_rows.gd", ace_root_hits, [])

	var audio_lookup_pins: Array[String] = [
		"res://src/core/context.gd: return root.audio() if root != null and root.has_method(\"audio\") else null",
		"res://src/game.gd: return presentation.get(\"audio\") if presentation != null else null",
		"res://src/presentation/companion_body.gd: var audio = get_parent().get(\"audio\") if get_parent() != null else null",
		"res://src/presentation/spillway_story.gd: var audio = host.get(\"audio\") if host != null else null",
		"res://src/presentation/title_stage.gd: var audio = get_parent().get(\"audio\") if get_parent() != null else null",
		"res://src/presentation/title_stage.gd: var audio = get_parent().get(\"audio\") if get_parent() != null else null",
		"res://src/ui/hud.gd: var audio = game.audio() if game.has_method(\"audio\") else null",
		"res://src/world/camp_hub.gd: var audio = game.audio() if game != null and game.has_method(\"audio\") else null",
		"res://src/world/destructibles.gd: var audio: Variant = (root as Object).call(\"audio\") if root is Object and (root as Object).has_method(\"audio\") else null",
	]
	t.eq("src and tools reach the audio node only through Game.audio(), ctx.audio() and Presentation's children", audio_lookup_rows(t, files), audio_lookup_pins)
	t.eq("fixture control: each old audio lookup is a row of its own, and the owner calls are none", audio_lookup_rows(t, {
		"res://p.gd": "\tvar a = get_parent().get(\"audio\")\n\tvar b = _game.presentation.audio\n\tvar c = _game.audio()\n\treturn root.audio() if root.has_method(\"audio\") else null\n\tvar d = ctx.audio()\n\tx.call(\"audio\")\n",
	}), [
		"res://p.gd: return root.audio() if root.has_method(\"audio\") else null",
		"res://p.gd: var a = get_parent().get(\"audio\")",
		"res://p.gd: var b = _game.presentation.audio",
		"res://p.gd: x.call(\"audio\")",
	])
	t.check("an empty file list fails the audio lookup pin", audio_lookup_rows(t, {}) != audio_lookup_pins)

	var presentation := "res://src/presentation/"
	var riff_files: Array = []
	for path in src_files:
		if path.begins_with(presentation):
			riff_files.append(path.trim_prefix(presentation))
	t.check("presentation scan found scripts", riff_files.size() > 10, str(riff_files.size()))
	var found: Array = []
	for rel in riff_files:
		if rel == "wav_io.gd":
			continue
		var text: String = src_files[presentation + rel]
		if text.contains("RIFF") or text.contains("fmt "):
			found.append(rel)
	t.eq("only allowed presentation files read WAV chunks", found, ["sfx_bank.gd", "voice_synth.gd"])

	var audio_src := SourceScan.text(t, "res://src/presentation/audio.gd")
	t.check("audio.gd does not preload unused park_graph.gd", not audio_src.contains("res://src/world/park/park_graph.gd"))

	var sfx_src := SourceScan.text(t, "res://src/presentation/sfx_bank.gd")
	var sfx_voice_pattern := "(?m)^(?:static\\s+)?func\\s+(?:babble|say_|voice_|set_voice_|reset_voice_|load_voice_|keep_said|parse_said|caller_on_grid|_say|_babble|_mouth|_letter|_blip|_grumble|_caller|_moss_call|_read_wav_info)\\w*\\s*\\("
	var sfx_voice_hits: Array[String] = []
	for m in SourceScan.search(t, sfx_src, sfx_voice_pattern):
		sfx_voice_hits.append(m.get_string(0).strip_edges())
	t.eq("sfx_bank.gd declares no voice, babble, or TTS functions", sfx_voice_hits, [])

	var music_src := SourceScan.text(t, "res://src/presentation/music_engine.gd")
	var music_seam_pattern := "(?m)^(?:static\\s+)?func\\s+(?:make_lead|make_lounge_lead|_?make_counter|_?make_class_counter|shift_voicing|_place|_transpose|_answer|prepare|prepare_opening|prepare_rest|prepare_all|_prepare_|_bake_rest)\\w*\\s*\\("
	var music_seam_hits: Array[String] = []
	for m in SourceScan.search(t, music_src, music_seam_pattern):
		music_seam_hits.append(m.get_string(0).strip_edges())
	t.eq("music_engine.gd declares no phrase generator or pre-bake functions", music_seam_hits, [])
