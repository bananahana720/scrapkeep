extends SceneTree
# smoke: timeout=90s fixed-fps=60
# guards: src/presentation/audio.gd setup beat_now
# PLANT --plant-band-unheard -> [the fight hears the band]: the sound service never answers for the beat

# The music a player hears is what the fight keeps time by: presses are on the beat of the band, and machines wait for it.
# Every other beat test hands MusicBeat a clock of its own, so none of them notices when the band is not connected.
# This one starts the game as a player does, not in test mode, and touches nothing between the band and the fight.

@warning_ignore_start("return_value_discarded", "unsafe_method_access")
const Audio := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("beat_reaches_fight_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.table = "beyond"
	root.add_child(game)
	while game.flow == null or game.presentation == null or game.presentation.audio == null:
		await process_frame
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var audio: Audio = game.presentation.audio
	audio.bake_now()
	if T.plant_active("--plant-band-unheard"):
		MusicBeat.heard = Callable()
	for i in 120:
		await physics_frame
		if MusicBeat.now() != Vector2.ZERO:
			break
	_t.check("the fight hears the band", MusicBeat.now() != Vector2.ZERO, str(MusicBeat.now()))
	var early := 0
	var off := 0
	var differs := 0
	for i in 120:
		await physics_frame
		var on: bool = absf(audio.beat_offset_s()) <= MusicBeat.window()
		differs += int(on != MusicBeat.on_time())
		early += int(on)
		off += int(not on)
	_t.check("a press is on time exactly when the band is on its beat", differs == 0 and early > 0 and off > 0,
		"%d steps on the beat, %d off it, %d judged otherwise" % [early, off, differs])
	_t.check("machines wait for the beat", MusicBeat.leads_blows())
	game.free()
	quit(_t.verdict())
