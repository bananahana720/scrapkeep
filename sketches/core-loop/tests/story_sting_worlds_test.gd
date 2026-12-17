extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const FlourishRows := preload("res://src/presentation/flourish_rows.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SpillwayStory := preload("res://src/presentation/spillway_story.gd")
const T := preload("res://tests/support/t.gd")

# Every world's story beats play that world's own designed stings (tools/ace/spillway_stingers.py). Rules:
#   files     every beat in SpillwayStory.STINGS and WORLD_STINGS resolves to a sting file that exists, in the
#             first stinger folder of the world its flourish row names (World 1's rows name none)
#   world 1   the Spillway's five beats resolve to the 1_1 files they always have
#   own sound each shared gesture is a different file in each world
#   fallback  a world with no file for a gesture plays World 1's, so a checkout without the files keeps a sting
#   play      starting any beat logs its own world's sting once as kind story_sting, from the boot bake
# Evidence limit: files, rows and the cue log; how the stings sound is the listening page and the sitting's ear.

const HOME := {1: "1_1", 2: "2_1", 3: "3_1"}
const WORLD_1 := {
	"cold_open": "stinger:1_1/sting_cold_open",
	"rivet_freed": "stinger:1_1/sting_rivet_cage",
	"flume_warden_reveal": "stinger:1_1/sting_warden_reveal",
	"bowl_handoff": "stinger:1_1/sting_bowl_handoff",
	"spillway_clear": "stinger:1_1/sting_spillway_clear",
}
const SHARED := ["sting_cold_open", "sting_rivet_cage", "sting_warden_reveal", "sting_bowl_handoff"]
const MIN_SAMPLES := 4000

var _t := T.new("story_sting_worlds_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_files()
	await _plays()
	quit(_t.verdict())


func _beats() -> Array:
	return SpillwayStory.STINGS.keys() + SpillwayStory.WORLD_STINGS.keys()


func _world(beat: String) -> int:
	return int(FlourishRows.row(beat).get("world_id", SpillwayStory.WORLD))


func _files() -> void:
	_t.eq("00 World 2 and World 3 have four story beats each",
		[2, 3].map(func(w): return SpillwayStory.WORLD_STINGS.keys().filter(func(b): return _world(b) == w).size()), [4, 4])
	for beat in _beats():
		var world := _world(beat)
		var id := SpillwayStory.sting_id(beat)
		_t.check("01 %s resolves to a sting in world %d's folder %s" % [beat, world, HOME[world]],
			id.begins_with("%s%s/" % [SfxBank.STINGER_PREFIX, HOME[world]]), id)
		_t.check("02 %s's sting file exists and has audio" % beat,
			SfxBank.file_exists(id) and SfxBank.file_samples(id).size() > MIN_SAMPLES, id)
	for beat in WORLD_1:
		_t.eq("03 World 1's %s plays the file it always has" % beat, SpillwayStory.sting_id(beat), WORLD_1[beat])
	for gesture in SHARED:
		var files := {}
		for world in HOME:
			files[FileAccess.get_sha256(SfxBank.file_path(SpillwayStory.world_sting(world, gesture)))] = world
		_t.eq("04 %s is a different file in each world" % gesture, files.size(), HOME.size())
	_t.eq("05 a world with no file for a gesture plays World 1's",
		SpillwayStory.world_sting(2, "sting_spillway_clear"), WORLD_1["spillway_clear"])


func _plays() -> void:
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
	_t.check("10 the audio director is ready", audio.sound_ready, "")
	var booted := Audio._sound_ids()
	for beat in _beats():
		player.stop_all()
		audio.cue_log.clear()
		player.play(beat)
		var want := SpillwayStory.sting_id(beat)
		var hits: Array = audio.cue_log.filter(func(entry): return entry[0] == "story_sting")
		_t.check("11 %s starts its own world's sting once" % beat,
			hits.size() == 1 and hits[0][1] == want and hits[0][2] == "now"
				and want.begins_with("%s%s/" % [SfxBank.STINGER_PREFIX, HOME[_world(beat)]]), str(hits))
		_t.check("12 %s's sting is baked at startup, not on its first play" % beat, want in booted, want)
	player.stop_all()
	game.free()
	for i in 2:
		await process_frame
