# smoke: solo (a fresh process loads the game in steps)
extends SceneTree

# guards: src/presentation/audio.gd setup beat_now
# PLANT --plant-early -> [it says 1 only when the park stands]
# PLANT --plant-band-unheard -> [the fight hears the band]: the sound service never answers for the beat

const Game := preload("res://src/game.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const T := preload("res://tests/support/t.gd")
const FRAMES_MAX := 6000
# A launch takes two seconds.
const LAUNCH_TICKS := 120
const BEAT_TICKS := 120

var t := T.new("first_park_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for row: Array in [
		["still loading", 0.5, false, false, false, &"coming"],
		["loaded, but the ground is not there", 1.0, false, false, false, &"coming"],
		["standing", 1.0, true, false, false, &"ready"],
		["standing on a first start, shaders still missing", 1.0, true, true, false, &"launch_anyway"],
		["nothing moved for too long", 0.5, false, false, true, &"launch_anyway"],
		["nothing moved for too long on a first start", 0.5, false, true, true, &"launch_anyway"],
	]:
		var answer: Dictionary = Game.park_answer(row[1], row[2], row[3], row[4])
		t.eq(row[0], answer.state, row[5])
		t.check(row[0] + ": 1 only with ready", (answer.share == 1.0) == (row[5] == &"ready"), str(answer))

	var game = load("res://main.tscn").instantiate()
	game.staged_boot_override = true
	game.storage_dir = "user://first-park-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(game.storage_dir)
	game.set_meta(&"intro_hold", true)
	root.add_child(game)
	await game.prepare()
	var last := 0.0
	var steps := 0
	var back := false
	var early := false
	var frames := 0
	while last < 1.0 and frames < FRAMES_MAX:
		await process_frame
		frames += 1
		var share: float = game.first_park().share
		if T.plant_active("--plant-early") and share > 0.5:
			share = 1.0
		back = back or share < last
		early = early or (share == 1.0 and not (game.gameplay_ready() and game.ctx.terrain.is_ready(1)))
		steps += int(share > last)
		last = share
	t.check("it says 1 in the end", last == 1.0, "%.2f after %d frames" % [last, frames])
	t.check("it says 1 only when the park stands", not early)
	t.check("it never goes back, and tells the way there", not back and steps > 5, "%d steps" % steps)
	if early:
		quit(t.verdict())
		return

	game.request_play("pilot")
	while game.flow.state_name() != "class_select" and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	game.pick_pilot(0)
	var ticks := 0
	while not (game.flow.in_stage() and not game.player.frozen() and not paused) and ticks < LAUNCH_TICKS:
		await physics_frame
		ticks += 1
	t.check("a launch after it hands over the ball", ticks < LAUNCH_TICKS, "%d ticks" % ticks)
	t.eq("and it still says 1", game.first_park().state, &"ready")
	await _band_leads_the_fight(game.presentation.audio)
	game.free()
	quit(t.verdict())


# The music a player hears is what the fight keeps time by: presses are on the beat of the band, and machines wait for it.
# Every other beat test hands MusicBeat a clock of its own, so none of them notices when the band is not connected.
# This game was started as a player's is, not in test mode, and nothing is touched between the band and the fight.
func _band_leads_the_fight(audio: Node) -> void:
	audio.call(&"bake_now")
	if T.plant_active("--plant-band-unheard"):
		MusicBeat.heard = Callable()
	for i in BEAT_TICKS:
		await physics_frame
		if MusicBeat.now() != Vector2.ZERO:
			break
	var _heard := t.check("the fight hears the band", MusicBeat.now() != Vector2.ZERO, str(MusicBeat.now()))
	var early := 0
	var off := 0
	var differs := 0
	for i in BEAT_TICKS:
		await physics_frame
		var since_beat: float = audio.call(&"beat_offset_s")
		var on := absf(since_beat) <= MusicBeat.window()
		differs += int(on != MusicBeat.on_time())
		early += int(on)
		off += int(not on)
	var _judged := t.check("a press is on time exactly when the band is on its beat", differs == 0 and early > 0 and off > 0,
		"%d steps on the beat, %d off it, %d judged otherwise" % [early, off, differs])
	var _waits := t.check("machines wait for the beat", MusicBeat.leads_blows())
