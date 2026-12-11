# smoke: fixed-fps=60
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("horde_presentation_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.tuning.set_option("music", "synth")
	var audio = game.presentation.audio
	audio.bake_now()
	game.flow.press_start()
	game.flow.choose_class(0)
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
	game.hud.toast("Rivet Hull", Color.WHITE, "diamond", 3, 0.0)
	_t.eq("The short pickup toast is on screen", game.hud.toast_on_screen(), "Rivet Hull")
	game.player.face_tags.append({"point": ball + Vector3.UP, "left": 0.25})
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
		showed = showed or game.player.indicator.shapes.has("faces")
		if driver != null:
			winced = winced or float(driver.current_weights().get("wince_squint", 0.0)) > 0.25
		if not slab.is_empty() and is_instance_valid(slab["body"]):
			var mesh := slab["body"].get_node("RimeSlabMesh") as MeshInstance3D
			faded = faded or mesh.material_override.albedo_color.a < 0.8
	_t.check("The pilot winces during the impact", winced)
	_t.check("Melting ice shows its warning before it disappears", faded)
	_t.check("The player keeps simulating", Engine.get_physics_frames() > start_tick)
	_t.check("Aiming marks appear and clear while fighting a horde",
		showed and not game.player.indicator.shapes.has("faces"), "appeared=%s" % showed)
	_t.check("The pickup toast expires on time in a horde", game.hud.toast_on_screen() != "Rivet Hull")
	_t.check("The band advances during a horde", audio.engine.clock > start_sample,
		"from %d to %d" % [start_sample, audio.engine.clock])
	game.free()
	await process_frame
	quit(_t.verdict())
