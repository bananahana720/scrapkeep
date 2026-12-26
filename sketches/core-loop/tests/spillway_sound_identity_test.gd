extends SceneTree

# PLANT --plant-no-rows -> [01 park_flume names at least one event row]
# PLANT --plant-other-world -> [02 park_flume head_gate_sluice lands on a sound of world 1's own]
# PLANT --plant-twin -> [06 park_flume head_gate_sluice is the only row of its park with its sound]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SpillwayStory := preload("res://src/presentation/spillway_story.gd")
const T := preload("res://tests/support/t.gd")

# World 1 unit 18, "Spillway sound identity". Rules:
#   events   every event row the dam and the flume have lands on an id no other world's park and no
#            shared family drop plays, that no second row of its park lands on, and that has a designed
#            file in its own zone (1_1 dam, 1_2 flume); a telegraph is a shared family riser or the
#            dam siren. How many events a park has is the park's choice, but a park without any is named.
#   stings   each spillway_story row has a sting file; starting the row plays it once on the cue
#            log as kind story_sting, and the moment's generic bus sound is ducked, not doubled
# Evidence limit: files, rows and the cue log; how the sounds read in play is the sitting's ear.

const PARKS := {"park_dam": "1_1", "park_flume": "1_2"}
const PARK_DIR := "res://src/world/park/"
# Layouts that are no place a player goes to.
const NOT_A_PLACE := ["park_test"]
# The family drops any world may play, by the id _resolve returns. rim_lightning keeps stinger_lightning
# on purpose (unit 18 spec).
const SHARED := ["drop_flood", "drop_fleet", "drop_ancient", "drop_industrial", "drop_collapse", "drop_boiler", "stinger_lightning"]
const KEPT := ["stinger_lightning"]
const RISERS := ["riser_natural", "riser_fleet", "riser_ancient", "riser_industrial", "riser_dam_siren"]
const MIN_SAMPLE_BYTES := 8000

var _t := T.new("spillway_sound_identity_test")


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _resolve(id: String) -> String:
	var seen := {}
	while MusicRows.CUES.has(id) and MusicRows.CUES[id].has("alias") and not seen.has(id):
		seen[id] = true
		id = String(MusicRows.CUES[id]["alias"])
	return id


func _events(park: String) -> Array:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PARK_DIR + park + ".json"))
	var rows: Array = parsed["event_rows"] if parsed is Dictionary else []
	return rows


# The same rows, with the fault a --plant flag asks for in the last row of the last park.
func _judged(park: String, elsewhere: Dictionary) -> Array:
	var rows := _events(park)
	if park != PARKS.keys().back():
		return rows
	if T.plant_active("--plant-no-rows"):
		return []
	if T.plant_active("--plant-other-world"):
		rows.back()["music_cue"]["land"] = elsewhere.keys().filter(func(land): return not land in SHARED)[0]
	if T.plant_active("--plant-twin"):
		rows.back()["music_cue"]["land"] = rows.front()["music_cue"]["land"]
	return rows


func _land(row: Dictionary) -> String:
	return _resolve(String(row.get("music_cue", {}).get("land", "")))


# {land id: true} over every event row of the other worlds' parks.
func _lands_elsewhere() -> Dictionary:
	var out := {}
	var parks := 0
	for file in DirAccess.get_files_at(PARK_DIR):
		var park := file.get_basename()
		if file.get_extension() != "json" or PARKS.has(park) or park in NOT_A_PLACE:
			continue
		parks += 1
		for row in _events(park):
			out[_land(row)] = true
	_t.check("00 the other worlds' event rows were read", parks > 0 and not out.is_empty(), "%d parks, %d sounds" % [parks, out.size()])
	return out


func _file_bytes(zone: String, cue: String) -> int:
	var file := FileAccess.open("res://assets/audio/stingers/%s/%s.wav" % [zone, cue], FileAccess.READ)
	return file.get_length() if file != null else -1


func _run() -> void:
	var elsewhere := _lands_elsewhere()
	for park in PARKS:
		var zone: String = PARKS[park]
		var rows := _judged(park, elsewhere)
		_t.check("01 %s names at least one event row" % park, not rows.is_empty(), "" if not rows.is_empty() else "%s has no event row, so nothing here judges it" % park)
		for row in rows:
			var land := _land(row)
			var telegraph := _resolve(String(row.get("music_cue", {}).get("telegraph", "")))
			_t.check("02 %s %s lands on a sound of world 1's own" % [park, row.id], land != "" and (land in KEPT or not (land in SHARED or elsewhere.has(land))), land)
			_t.check("06 %s %s is the only row of its park with its sound" % [park, row.id],
				rows.filter(func(other): return _land(other) == land).size() == 1, land)
			_t.check("03 %s %s: land %s is a row with a designed file in %s" % [park, row.id, land, zone],
				MusicRows.CUES.has(land) and not MusicRows.CUES[land].has("alias") and _file_bytes(zone, land) > MIN_SAMPLE_BYTES,
				"%d bytes" % _file_bytes(zone, land))
			_t.check("04 %s %s: telegraph %s is a family riser" % [park, row.id, telegraph], telegraph in RISERS, telegraph)
			var played := MusicRows.cue(land, {"stage": zone.replace("_", "-")})
			_t.check("05 %s %s: the stage plays the zone file, not the synth row" % [park, row.id],
				bool(played.get("stinger", false)) and String(played.sound) == SfxBank.stinger_id(zone, land), str(played.get("sound", "")))
	for row_id in SpillwayStory.ROWS:
		var sting: String = SpillwayStory.STINGS.get(row_id, "")
		_t.check("10 %s has a sting file in 1_1" % row_id, sting != "" and _file_bytes("1_1", sting) > MIN_SAMPLE_BYTES, "%s %d bytes" % [sting, _file_bytes("1_1", sting)])
	await _stings()
	quit(_t.verdict())


func _stings() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	var audio = game.presentation.audio
	var player = game.presentation.flourish
	audio.set_process(false)
	audio.bake_now()
	_t.check("20 the audio director is ready", audio.sound_ready, "")
	for row_id in SpillwayStory.ROWS:
		player.stop_all()
		audio.cue_log.clear()
		player.play(row_id)
		var sound := SfxBank.stinger_id("1_1", SpillwayStory.STINGS[row_id])
		var hits: Array = audio.cue_log.filter(func(entry): return entry[0] == "story_sting")
		_t.check("21 %s starts one sting on the cue log" % row_id, hits.size() == 1 and hits[0][1] == sound and hits[0][2] == "now", str(hits))
	# The generic sound of the same moment is ducked as logged, not just in the helper afterwards.
	# Rivet's cage: the bus fact reaches audio before the story node, so audio opens the duck window
	# itself for the quest before the generic fanfare plays.
	player.stop_all()
	audio._story_until_ms = 0
	audio.cue_log.clear()
	audio.play("rescue_completed")
	var plain: Array = audio.cue_log.filter(func(entry): return entry[0] == "rescue_completed" and entry[2] == "now")
	_t.check("22 a plain rescue_completed logs its volume", plain.size() == 1, str(plain))
	var plain_db := float(plain[0][5]) if plain.size() == 1 else 0.0
	audio._last_start.clear()
	audio.cue_log.clear()
	game.events.rescue_completed.emit("rivet")
	await process_frame
	await process_frame
	var entries: Array = audio.cue_log
	var sting_at := entries.find_custom(func(entry): return entry[0] == "story_sting")
	var generic_at := entries.find_custom(func(entry): return entry[0] == "rescue_completed" and entry[2] == "now")
	_t.check("23 the sting and the generic rescue sound both log once", sting_at >= 0 and generic_at >= 0, str(entries))
	if generic_at >= 0:
		_t.near("24 the generic rescue sound is logged duck dB below its plain volume", float(entries[generic_at][5]), plain_db + audio.STORY_DUCK_DB, 0.01)
	_t.check("25 run_started and stage_entered are ducked too, an unrelated kind is not",
		audio.story_duck_db("run_started") < 0.0 and audio.story_duck_db("stage_entered") < 0.0 and audio.story_duck_db("hit_thwack") == 0.0, "")
	player.stop_all()
	game.free()
	await _frames(2)
