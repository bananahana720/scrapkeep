extends SceneTree

# Rule (WHATS-LEFT unit 5, HIGHDRAFT-SOUND): the Highdraft's four event cues are rows of their
# own, not aliases of the generic family cues, so the Fleet anvil, the boiler, the Mind's quote
# and the Mind's wrong note each sound unlike their Spillway and Dig cousins, and each Highdraft
# park hears at least four event sounds no Spillway or Dig park plays.
#
# And what a player hears: every event that can run in those two parks (park_events.gd) warns and
# lands with a sound that no other event of any park has. Plant, must turn this red:
# --plant-mute (one running event loses its landing sound).
#
# Evidence limit: synth fallback rows and baked recipes only. Rendered per-stage stingers (PR
# #12, assets/audio/stingers/3_*) override these where present; how either reads in a firefight
# is Andrew's ear at the sitting.

const MusicRows := preload("res://src/presentation/music_rows.gd")
const Bank := preload("res://src/presentation/sfx_bank.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const ParkEvents := preload("res://src/core/park_events.gd")
const T := preload("res://tests/support/t.gd")

const OWN := {"drop_fleet_anvil": "drop_fleet", "drop_boiler": "drop_industrial",
	"riser_mind_quote": "riser_ancient", "drop_mind_wrong": "drop_ancient"}
const MOTIFS := ["sable", "rivet", "kest", "tarn", "tally", "cannon"]
const HIGHDRAFT := ["park_crown", "park_islands"]
const LOWER := ["park_dam", "park_flume", "park_pit", "park_sinkhole"]
const MIN_SAMPLES := Harmony.RATE / 20

var _failures := 0
var _checks := 0


func _report(label: String, ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _signature(row: Dictionary) -> String:
	return str([row.get("voice", ""), row.get("notes", []), row.get("accent", ""), row.get("sound", "")])


func _initialize() -> void:
	# A context from another world: the Highdraft's Mind cues still speak as the Mind.
	var context := {"ancient": "reactor", "motif": "tarn", "theme": 2}
	for id in OWN:
		_report("own row", not MusicRows.CUES[id].has("alias"), "%s: %s" % [id, MusicRows.CUES[id]])
		var own := MusicRows.cue(id, context)
		var generic := MusicRows.cue(OWN[id], context)
		_report("sounds unlike its generic cue", _signature(own) != _signature(generic), "%s %s vs %s %s" % [id, _signature(own), OWN[id], _signature(generic)])
		_report("same danger as its generic cue", MusicRows.danger(id) == MusicRows.danger(OWN[id]), id)
		if own.has("sound"):
			_report("bank bakes it", Bank.has_recipe(own.sound) and Bank.samples(own.sound).size() > MIN_SAMPLES, "%s -> %s" % [id, own.sound])
		_report("trim names a bank level", Bank.has_recipe(own.trim_sound), "%s -> %s" % [id, own.trim_sound])
	var quote := MusicRows.cue("riser_mind_quote", context)
	var notes: Array = []
	for cell in Harmony.mind_quote("tarn"):
		notes.append(int(cell[1]))
	_report("the quote is the Mind playing the pilot's hook", quote.notes == notes and quote.voice == Harmony.motif("mind").voice, str(quote))
	var wrongs := {}
	for motif in MOTIFS:
		var wrong := MusicRows.cue("drop_mind_wrong", {"motif": motif})
		_report("wrong note per pilot", wrong.sound == "mind_wrong_" + motif and Bank.has_recipe(wrong.sound), str(wrong.get("sound", "")))
		wrongs[Bank.samples(wrong.sound)] = true
	_report("each pilot's wrong note differs", wrongs.size() == MOTIFS.size(), "%d distinct of %d" % [wrongs.size(), MOTIFS.size()])
	_report("the wrong note is not the quote", Bank.samples("mind_wrong_tarn") != Bank.samples("mind_tarn"), "mind_wrong_tarn vs mind_tarn")
	# The scorecard's count stays at the 9 cues each park names; what changes is whose they are.
	var elsewhere := {}
	for park in LOWER:
		for sound in _park_sounds(park):
			elsewhere[sound] = true
	for park in HIGHDRAFT:
		var own := _park_sounds(park).filter(func(sound): return not elsewhere.has(sound))
		_report("Highdraft-only event sounds", own.size() >= OWN.size(), "%s: %d of its cues heard in no Spillway or Dig park" % [park, own.size()])
	_running_events_have_their_own()
	# sketch:smoke needs the suite verdict line (tests/support/t.gd verdict()), not just the exit code.
	if _failures == 0:
		print("highdraft_cues_test: PASS (%d checks)" % _checks)
	else:
		print("highdraft_cues_test: FAIL (%d of %d checks)" % [_failures, _checks])
	quit(0 if _failures == 0 else 1)


func _running_events_have_their_own() -> void:
	# Which events sound like what, in all six parks. Two barges of one park may share their sound.
	var used := {}
	for park in LOWER + HIGHDRAFT:
		for event in _events(park):
			for phase in event.get("music_cue", {}):
				used.get_or_add(_sound_of(event, phase), {})["%s %s" % [park, event.kind]] = true
	for park in HIGHDRAFT:
		var running := _events(park).filter(func(event): return _can_run(park, event.id))
		_report("some event can run", not running.is_empty(), "%s: %s" % [park, running.map(func(event): return event.id)])
		if T.plant_active("--plant-mute"):
			running[0].music_cue.erase("land")
		for event in running:
			for phase in ["telegraph", "land"]:
				var named: bool = MusicRows.CUES.has(event.get("music_cue", {}).get(phase, ""))
				var users: Array = used[_sound_of(event, phase)].keys() if named else []
				_report("a running event has its own %s sound" % phase, users.size() == 1, "%s %s: %s, used by %s" % [park, event.id,
					event.get("music_cue", {}).get(phase, "none"), users])


func _can_run(park: String, id: String) -> bool:
	return not ParkEvents.OFF.get(park, []).has(id) or ParkEvents.BY_HAND.get(park, []).has(id)


func _events(park: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % park)).event_rows


func _sound_of(event: Dictionary, phase: String) -> String:
	return _signature(MusicRows.cue(String(event.music_cue[phase]), {"ancient": "mind", "motif": "tarn", "theme": 2}))


func _park_sounds(park: String) -> Array:
	var sounds := {}
	for event in _events(park):
		for phase in event.get("music_cue", {}):
			sounds[_sound_of(event, phase)] = true
	return sounds.keys()
