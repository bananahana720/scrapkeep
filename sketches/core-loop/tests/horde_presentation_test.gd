# smoke: fixed-fps=60
# PLANT --plant-long-toast -> [The pickup toast expires on time in a horde]
extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const Band := preload("res://src/presentation/ace_sequencer.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("horde_presentation_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for fps in [60, 90, 120]:
		for period in [512, 1024]:
			_t.eq("Music keeps up at %d fps with %d-frame blocks" % [fps, period], _missed_blocks(fps, period), 0)
	_t.check("The device test hears starvation when the game falls behind", _missed_blocks(60, 512, 384) > 0)
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.tuning.set_option("music", "synth")
	var audio = game.presentation.audio
	audio.bake_now()
	# Somebody who has driven before: the first driving lesson would hold every message back.
	for i in 3:
		game.hud.profile.add_use("roll")
	game.flow.press_start()
	var menu_lead: int = audio.music_lead_frames()
	_t.eq("The pilot screen can play through a long stage load", _missed_blocks(60, 512, 2048, menu_lead, 1.25), 0)
	_t.check("The same load empties the play queue", _missed_blocks(60, 512, 2048, Band.QUEUE_TARGET, 1.25) > 0)
	game.flow.choose_class(0)
	_t.eq("During play the band responds within the usual lead", audio.music_lead_frames(), Band.QUEUE_TARGET)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	game.presentation.flourish.stop_all()
	game.hud.launch_card.hide()
	var ball: Vector3 = game.player.shown_position()
	for i in 60:
		var at := ball + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 60.0) * 20.0
		game.combat.spawn_enemy("chaser", at).set_hitstop_frozen(true)
	for i in 12:
		await process_frame
	_t.check("The horde is active and audio is ready", game.combat.spatial_hash.size() >= 60 and audio.sound_ready)
	var start_sample: int = audio.engine.clock
	game.hud.toast("Rivet Hull", Color.WHITE, "diamond", 3, 1.0 if T.plant_active("--plant-long-toast") else 0.0)
	_t.eq("The short pickup toast is taken", game.hud.toast_on_screen(), "Rivet Hull")
	# The first push of a run is shown longer, so this is the second.
	game.player.show_kick(Vector3.UP)
	game.player.show_kick(Vector3.UP)
	var hero = game.presentation.hero_assets
	var pilot := hero.shell_of(game.player).get("pilot") as Node
	var driver = Reactions.driver_of(pilot)
	_t.check("The pilot receives the impact cue", driver != null and hero.pilot_impulse("player_hit") > 0)
	var field = game.build.field
	var ice_at := ball + Vector3.RIGHT * 8.0
	field.register_material("water", func(_p: Vector3) -> Dictionary: return {"surface_y": ice_at.y})
	var slab: Dictionary = field.frost_patch(ice_at)
	_t.check("The frost reaction made a slab", not slab.is_empty())
	if not slab.is_empty():
		slab["left"] = minf(0.55, slab["fade"])
	var showed := false
	var winced := false
	var faded := false
	var start_tick := Engine.get_physics_frames()
	var elapsed := 0.0
	while elapsed < 0.6:
		await process_frame
		elapsed += game.get_process_delta_time()
		showed = showed or game.player.indicator.shapes.has("kick")
		if driver != null:
			winced = winced or float(driver.current_weights().get("wince_squint", 0.0)) > 0.25
		if not slab.is_empty() and is_instance_valid(slab["body"]):
			var mesh := slab["body"].get_node("RimeSlabMesh") as MeshInstance3D
			faded = faded or mesh.material_override.albedo_color.a < 0.8
	_t.check("The pilot winces during the impact", winced)
	_t.check("Melting ice shows its warning before it disappears", faded)
	_t.check("The player keeps simulating", Engine.get_physics_frames() > start_tick)
	_t.check("Aiming marks appear and clear while fighting a horde",
		showed and not game.player.indicator.shapes.has("kick"), "appeared=%s" % showed)
	# It waits while a lesson has the card or the ball flies. Its own time runs from when it is drawn.
	var drawn := 0.0
	while elapsed < 6.0 and game.hud.toast_on_screen() == "Rivet Hull":
		await process_frame
		elapsed += game.get_process_delta_time()
		if game.hud.find_children("*", "Label", true, false).any(func(label): return label.text == "Rivet Hull" and label.is_visible_in_tree()):
			drawn += game.get_process_delta_time()
	_t.check("The pickup toast expires on time in a horde", drawn > 0.1 and drawn < 0.5 and game.hud.toast_on_screen() != "Rivet Hull",
		"drawn for %.2f s, gone after %.2f s" % [drawn, elapsed])
	_t.check("The band advances during a horde", audio.engine.clock > start_sample,
		"from %d to %d" % [start_sample, audio.engine.clock])
	game.free()
	await process_frame
	quit(_t.verdict())


func _missed_blocks(fps: int, period: int, limit := 8192, target := Band.QUEUE_TARGET, gap := 0.05) -> int:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = Band.RATE
	gen.buffer_length = Audio.GEN_BUFFER
	var playback := gen.instantiate_playback() as AudioStreamGeneratorPlayback
	playback.start(0.0)
	var capacity := playback.get_frames_available()
	var samples := PackedVector2Array()
	var device := 0.0
	var game := 0.0
	for frame in fps * 3:
		while device < game:
			playback.mix_audio(1.0, period)
			device += period / AudioServer.get_mix_rate()
		var refill := mini(limit, Band.frames_to_pump(playback, capacity, target))
		if refill > 0:
			samples.resize(refill)
			playback.push_buffer(samples)
		game += gap if frame == fps else 1.0 / fps
	return playback.get_skips()
