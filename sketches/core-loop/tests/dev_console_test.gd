extends SceneTree
# guards: src/dev/dev_inspect.gd _snap_hud_bounds _snap_flash_guard

const Game := preload("res://src/game.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const DevConsole := preload("res://src/dev/dev_console.gd")
const DevLook := preload("res://src/dev/dev_look.gd")
const DevLens := preload("res://src/dev/dev_lens.gd")
const DevInspect := preload("res://src/dev/dev_inspect.gd")
const DevSession := preload("res://src/dev/dev_session.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const World := preload("res://src/world/world.gd")
const Hud := preload("res://src/ui/hud.gd")
const T := preload("res://tests/support/t.gd")
const GOAL_BACK_FRAMES := 300

var _t := T.new("dev_console_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true

	DevConsole.hook(game)
	_t.eq("the hook mounts nothing in a test or a plain launch", game.get_node_or_null("DevConsole"), null)
	game.dev = true
	DevConsole.hook(game)
	_t.eq("the hook still mounts nothing in test_mode even with dev=true", game.get_node_or_null("DevConsole"), null)

	var console := DevConsole.new()
	game.add_child(console)
	console.setup(game)
	var look: DevLook = console.look

	_t.check("every command has usage and help", console.commands.names().all(func(n: String): return console.commands.help(n) != ""), "")
	_t.check("an unknown command answers with a warning", console.commands.run_one("spwan chaser").begins_with("!"), "")
	_t.check("spawn before a run is refused, not crashed", console.commands.run_one("spawn chaser").begins_with("!"), "")

	game.flow.press_start()
	game.flow.choose_class(0)
	await process_frame
	await process_frame

	var env: Environment = look.environment()
	_t.check("the world environment is reachable", env != null, "")
	console.run("set dots 0.5")
	_t.check("a paint key on a fresh console leaves the print pass off", not look.passes_live()[DevLook.PRINT], str(look.passes_live()))
	console.run("reset dots")
	_t.check("resetting the only paint key turns the paint pass off", not look.passes_live()[DevLook.PAINT], str(look.passes_live()))

	var adjust_rest := env.adjustment_enabled
	console.run("set saturation 1.5")
	console.run("set contrast 1.3")
	await process_frame
	console.run("reset saturation")
	await process_frame
	console.run("reset contrast")
	_t.eq("two keys that share an enable flag hand it back once both reset", env.adjustment_enabled, adjust_rest)

	var shipped_exposure := env.tonemap_exposure
	console.run("set exposure 1.73")
	await process_frame
	_t.near("set exposure writes the live environment", env.tonemap_exposure, 1.73, 0.001)
	_t.check("the overridden key reads as touched", look.touched("exposure"), "")
	console.run("reset exposure")
	_t.near("reset hands the game's value back", env.tonemap_exposure, shipped_exposure, 0.001)

	for id in DevLook.PRESETS:
		var reply: String = console.commands.run_one("look %s" % id)
		_t.check("preset '%s' applies" % id, not reply.begins_with("!"), reply)
	console.run("look graphic press")
	var live: Dictionary = look.passes_live()
	_t.check("graphic press turns the paint pass on (3D under telegraphs)", live[DevLook.PAINT], str(live))
	_t.check("graphic press turns the print pass on (whole frame)", live[DevLook.PRINT], str(live))
	console.run("look shipped")
	live = look.passes_live()
	_t.check("shipped turns both passes off", not live[DevLook.PAINT] and not live[DevLook.PRINT], str(live))
	console.run("set dots 0.5")
	live = look.passes_live()
	_t.check("a paint key alone wakes only the paint pass", live[DevLook.PAINT] and not live[DevLook.PRINT], str(live))
	console.run("reset all")

	var keys: Array = look.keys()
	var seen := {}
	for key in keys:
		_t.check("look key '%s' has one home" % key, not seen.has(key), "")
		seen[key] = true

	var shipped_cam: Camera3D = game.get_viewport().get_camera_3d()
	for id in DevLens.MODES:
		var reply: String = console.commands.run_one("cam %s" % id)
		_t.check("camera '%s' switches" % id, not reply.begins_with("!"), reply)
		await process_frame
		if id != "game":
			_t.check("camera '%s' takes the view" % id, game.get_viewport().get_camera_3d() == console.lens.get_node("DevCamera"), "")
	console.run("cam game")
	_t.eq("cam game gives the view back to the chase camera", game.get_viewport().get_camera_3d(), shipped_cam)
	console.run("cam fov 40")
	_t.near("a knob set from the chase camera keeps its value", console.lens.fov, 40.0)
	_t.eq("a knob set from the chase camera takes the view", console.lens.mode, "orbit")
	console.run("cam game")
	console.run("cam iso")
	await process_frame
	_t.eq("iso is orthographic", console.lens.get_node("DevCamera").projection, Camera3D.PROJECTION_ORTHOGONAL)
	console.run("cam game")

	var before: int = console.fight.living().size()
	_t.check("spawn chaser 3 answers", not console.commands.run_one("spawn chaser 3").begins_with("!"), "")
	await process_frame
	_t.eq("three chasers join the fight", console.fight.living().size(), before + 3)
	_t.check("an enemy prefix resolves when unique", not console.commands.run_one("spawn lobb").begins_with("!"), "")
	await process_frame
	console.run("clear")
	await process_frame
	await process_frame
	_t.eq("clear leaves no ordinary enemy standing", console.fight.living().size(), 0)
	_t.check("the world 1 kind list is not empty and holds the chaser", "chaser" in console.fight.kinds(1), "")

	var prior_hook: Callable = game.run.defend_hook
	console.run("god on")
	var hp: float = game.run.hp
	game.run.damage(25.0, "dev_console_test")
	_t.near("god mode takes no hull", game.run.hp, hp)
	console.run("god off")
	_t.eq("god off hands back the defend hook it replaced", game.run.defend_hook, prior_hook)
	game.run.damage(5.0, "dev_console_test")
	_t.check("god off lets hits land again", game.run.hp < hp, "%s < %s" % [game.run.hp, hp])

	console.run("time 0.25")
	_t.near("time scale applies", Engine.time_scale, 0.25)
	console.run("time 1")
	_t.near("time scale resets", Engine.time_scale, 1.0)
	game.toggle_pause()
	console.run("time 0")
	game.toggle_pause()
	_t.check("closing the pause menu during a freeze keeps the world frozen", paused, "")
	console.run("time 1")
	_t.check("unfreezing after the pause menu closed runs the world again", not paused, "")
	console.run("time 0")
	game.toggle_pause()
	console.run("time 1")
	_t.check("unfreezing under an open pause menu keeps the game paused", paused, "")
	game.toggle_pause()
	_t.check("closing that pause menu runs the world again", not paused, "")

	console.run("look riso zine")
	console.run("set exposure 1.4")
	var id := "dev-console-test-%d" % OS.get_process_id()
	var baked: String = console.commands.run_one("bake %s" % id)
	_t.check("bake saves a look file", not baked.begins_with("!"), baked)
	console.run("reset all")
	var loaded: String = console.commands.run_one("load %s" % id)
	_t.check("load reads the baked look back", not loaded.begins_with("!"), loaded)
	_t.near("the baked print value survives the round trip", look.value("riso"), float(DevLook.PRESETS["riso zine"].filter.riso), 0.001)
	_t.near("the baked light value survives the round trip", look.value("exposure"), 1.4, 0.001)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DevLook.LOOK_DIR.path_join(id + ".json")))
	console.run("look blueprint")
	console.commands.run_one("bake %s" % id)
	console.run("reset all")
	_t.check("reset all clears the blueprint tint", not look.passes_live()[DevLook.PRINT], str(look.passes_live()))
	console.commands.run_one("load %s" % id)
	_t.check("the blueprint tint survives a bake and load", look.snapshot().has("tint") and look.passes_live()[DevLook.PRINT], str(look.snapshot()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DevLook.LOOK_DIR.path_join(id + ".json")))
	console.run("reset all")

	_t.check("a name with 'wait' in it is a plain command", not DevConsole.needs_script("bake wait-room"), "")
	_t.check("a chain with a still in it runs as a script", DevConsole.needs_script("cam iso; shot a"), "")

	console.set_open(true)
	_t.check("opening holds the game's own input", not game.is_processing_input(), "")
	_t.check("opening keeps the console's own input", console.is_processing_input(), "")
	console.set_open(false)
	_t.check("closing gives input back", game.is_processing_input(), "")
	game.set_menu_held(true)
	console.set_open(true)
	_t.check("the console holds the menu while open", game.menu_held(), "")
	game.set_menu_held(false)
	console.set_open(false)
	_t.check("a menu that closed while the console was open stays closed", not game.menu_held(), "")
	console.set_open(true)
	game.set_menu_held(true)
	console.set_open(false)
	_t.check("a menu that opened while the console was open stays held", game.menu_held(), "")
	game.set_menu_held(false)

	var late := Node.new()
	game.add_child(late)
	late.set_process_input(false)
	console.set_open(true)
	late.set_process_input(true)
	console.run("status")
	await process_frame
	_t.check("a node that wakes its input while the console is open is held", not late.is_processing_input(), "")
	console.set_open(false)
	_t.check("that node gets its input back on close", late.is_processing_input(), "")
	late.free()

	await _test_structured_and_fight(game, console)
	await _test_inspect_and_assertions(game, console)
	await _test_visual_probes_and_camp(game, console)
	await _test_agent(console)

	Engine.time_scale = 1.0
	console.free()
	game.free()

	await _test_session()
	await process_frame
	await _test_boot_dev_console(true)
	await _test_boot_dev_console(false)
	quit(_t.verdict())


func _test_structured_and_fight(game, console) -> void:
	var schema: Array = console.commands.schema()
	_t.check("commands.schema() lists all registered commands", schema.size() == console.commands.names().size() and schema.size() > 25, str(schema.size()))
	var help_res: Dictionary = console.commands.run_one_detailed("help json")
	_t.check("help json returns structured data array", help_res.ok and help_res.data is Array and help_res.data.size() == schema.size(), str(help_res))
	var bad_res: Dictionary = console.commands.run_one_detailed("not_a_cmd")
	_t.check("unknown detailed command returns ok=false", not bad_res.ok and bad_res.tone == "warn", str(bad_res))

	_t.check("seed sets override", console.commands.run_one_detailed("seed 42").ok, "")
	_t.check("stage jumps to stage 2", console.commands.run_one_detailed("stage 2").ok and game.run.stage == 2, "")
	await process_frame
	_t.check("retry succeeds from stage 2", console.commands.run_one_detailed("retry").ok, "")
	await process_frame
	console.commands.run_one("pick 1")
	await process_frame
	_t.check("assert state stage passes after stage retry", console.commands.run_one_detailed("assert state stage").ok, "")

	_t.check("warp spawn moves safely", console.commands.run_one_detailed("warp spawn").ok, "")
	_t.check("warp beacon moves safely", console.commands.run_one_detailed("warp beacon").ok, "")
	_t.check("warp ahead moves safely", console.commands.run_one_detailed("warp ahead 5").ok, "")
	_t.check("vel applies", console.commands.run_one_detailed("vel 2 0 0").ok, "")
	_t.check("speed applies", console.commands.run_one_detailed("speed 12").ok, "")
	_t.check("press holds a real player action", console.commands.run_one_detailed("press forward 0.6").ok and Input.is_action_pressed("cl_forward"), "")
	_t.check("press keeps the asked strength", is_equal_approx(Input.get_action_strength("cl_forward"), 0.6), str(Input.get_action_strength("cl_forward")))
	_t.check("press refuses an action the game does not bind", not console.commands.run_one_detailed("press flyaway").ok, "")
	_t.check("release all lets every held action go", console.commands.run_one_detailed("release all").ok and not Input.is_action_pressed("cl_forward"), "")
	console.commands.run_one("press jump")
	_t.check("a held action is listed until released", console.fight.held_actions() == ["cl_jump"], str(console.fight.held_actions()))
	console.fight.release_all_actions()
	_t.check("releasing on teardown leaves no action stuck down", not Input.is_action_pressed("cl_jump") and console.fight.held_actions().is_empty(), "")
	_t.check("mouse sends relative motion", console.commands.run_one_detailed("mouse 12 -4").ok, "")
	var kit_tree = game.workshop().tree()
	# The retry above brought a pick that waits for the ball to be down; this block asks for a fresh one.
	game.workshop().close_all()
	kit_tree.reset(kit_tree.class_id)
	kit_tree.open_checkpoint()
	_t.check("a fresh checkpoint owes a kit pick", kit_tree.pending(), "")
	_t.check("kit open puts the owed pick on screen", console.commands.run_one_detailed("kit open").ok, "")
	var kit_res: Dictionary = console.commands.run_one_detailed("kit")
	_t.check("kit takes the owed pick at once", kit_res.ok and int(kit_res.data.taken) == 1 and not kit_tree.pending(), str(kit_res))
	_t.check("kit open refuses when nothing is owed", console.commands.run_one("kit open").begins_with("!"), "")
	_t.check("kit auto turns on", console.commands.run_one_detailed("kit auto on").ok and console.kit_auto, "")
	kit_tree.reset(kit_tree.class_id)
	kit_tree.open_checkpoint()
	await process_frame
	_t.check("kit auto takes a pick offered mid-fight before it can pause play", not kit_tree.pending(), "")
	console.commands.run_one("kit auto off")
	kit_tree.reset(kit_tree.class_id)
	kit_tree.open_checkpoint()
	await process_frame
	_t.check("with kit auto off an offered pick stays owed", kit_tree.pending(), "")
	console.commands.run_one("kit")
	_t.check("give grants part", console.commands.run_one_detailed("give hot_rivets 2").ok and "hot_rivets" in game.run.parts, "")
	_t.check("parts list succeeds", console.commands.run_one_detailed("parts list").ok, "")
	_t.check("parts clear empties parts", console.commands.run_one_detailed("parts clear").ok and game.run.parts.is_empty(), "")
	_t.check("panel grants panel", console.commands.run_one_detailed("panel hull_tile 2").ok, "")
	_t.check("drop_scale updates dropper", console.commands.run_one_detailed("drop_scale 3").ok and is_equal_approx(game.build.dropper.scale, 3.0), "")
	_t.check("relic adds pilot relic", console.commands.run_one_detailed("relic crater_heart").ok, "")
	_t.check("tune overrides cruise", console.commands.run_one_detailed("tune cruise 15").ok and is_equal_approx(game.tuning.base("cruise"), 15.0), "")
	_t.check("tune reset restores defaults", console.commands.run_one_detailed("tune reset").ok, "")
	_t.check("quality low switches preset", console.commands.run_one_detailed("quality low").ok, "")
	_t.check("quality high restores preset", console.commands.run_one_detailed("quality high").ok, "")
	_t.check("warden command answers cleanly", console.commands.run_one("warden") != "", "")
	_t.check("beacon status succeeds in stage", console.commands.run_one_detailed("beacon").ok, "")
	_t.check("flood command answers cleanly", console.commands.run_one("flood") != "", "")

	console.run("freeze")
	_t.check("freeze pauses the tree without zeroing Engine.time_scale", paused and Engine.time_scale > 0.0, "")
	var before_rt: float = game.run.run_time
	var tick_res: Dictionary = await console.fight.step_physics(5)
	_t.check("step_physics advances while frozen and keeps freeze", tick_res.ok and paused and game.run.run_time > before_rt and Engine.time_scale > 0.0, str(tick_res))
	game.toggle_pause()
	var paused_tick: Dictionary = await console.fight.step_physics(2)
	_t.check("step_physics refuses while pause menu wants pause", not paused_tick.ok, str(paused_tick))
	game.toggle_pause()
	console.run("freeze")
	_t.check("unfreeze resumes", not paused, "")


func _test_inspect_and_assertions(game, console) -> void:
	var insp: DevInspect = console.inspect
	_t.check("DevInspect is mounted", insp != null and insp.is_inside_tree(), "")
	insp.clear_events()
	insp.reset_assertions()
	_t.check("events recording turns on", console.commands.run_one_detailed("events on").ok, "")
	_t.check("damage hurts hull", console.commands.run_one_detailed("damage 15").ok, "")
	_t.check("events tail records player_hit", console.commands.run_one_detailed("events tail 10").ok and insp.event_count("player_hit") >= 1, "")

	for topic in DevInspect.TOPICS:
		var snap: Dictionary = insp.snapshot(topic)
		var json_str := JSON.stringify(snap)
		_t.check("inspect topic '%s' serializes to JSON cleanly" % topic, JSON.parse_string(json_str) != null, topic)

	for ok_cmd in [
		"assert finite",
		"assert no_anomalies",
		"assert state beacon",
		"assert stage 2",
		"assert enemies 0",
		"assert hp > 0",
		"assert event player_hit 1",
		"assert no_event boss_defeated",
		"assert expr flow.in_play()",
	]:
		var res: Dictionary = console.commands.run_one_detailed(ok_cmd)
		_t.check("%s passes" % ok_cmd, res.ok, str(res))

	var fail_state: Dictionary = console.commands.run_one_detailed("assert state dead")
	_t.check("assert state dead fails as negative control", not fail_state.ok, str(fail_state))
	var fail_enemies: Dictionary = console.commands.run_one_detailed("assert enemies 99")
	_t.check("assert enemies 99 fails as negative control", not fail_enemies.ok, str(fail_enemies))
	insp.reset_assertions()
	console.commands.run_one("events off")


func _test_visual_probes_and_camp(game, console) -> void:
	# 1. inspect shaders: Chaser (body override + ChaserClaws mesh surface) passes; unregistered ShaderMaterial fails.
	console.commands.run_one("clear hard")
	await process_frame
	console.commands.run_one("spawn chaser 1")
	await process_frame
	var living: Array = console.fight.living()
	var sh_ok: Dictionary = console.commands.run_one_detailed("inspect shaders")
	_t.check("inspect shaders passes on live chaser with ChaserClaws",
		sh_ok.ok and sh_ok.data is Dictionary and bool(sh_ok.data.ok) and int(sh_ok.data.shader_meshes) > 0 and int(sh_ok.data.unregistered_count) == 0,
		str(sh_ok))
	if not living.is_empty():
		# Enemy auto-registers child archetype ShaderMaterials; use a bare "enemy"-group rig to plant unregistered meshes.
		var rogue_enemy := Node3D.new()
		rogue_enemy.name = "UnregisteredShaderActor"
		rogue_enemy.add_to_group("enemy")
		game.add_child(rogue_enemy)
		var arch_mat := EnemyModelKit.shared_archetype_material("chaser_steel", {"use_vertex_color": true})
		var bad_surface := MeshInstance3D.new()
		bad_surface.name = "UnregisteredSurfaceClaw"
		var box_a := BoxMesh.new()
		box_a.surface_set_material(0, arch_mat)
		bad_surface.mesh = box_a
		rogue_enemy.add_child(bad_surface)
		var bad_override := MeshInstance3D.new()
		bad_override.name = "UnregisteredOverridePart"
		bad_override.mesh = BoxMesh.new()
		bad_override.set_surface_override_material(0, arch_mat)
		rogue_enemy.add_child(bad_override)
		var sh_fail: Dictionary = console.commands.run_one_detailed("inspect shaders")
		var paths: Array = (sh_fail.data.unregistered as Array).map(func(r): return String(r.path)) if sh_fail.data is Dictionary else []
		_t.check("inspect shaders catches unregistered mesh-surface and override ShaderMaterials",
			not sh_fail.ok and sh_fail.data is Dictionary and not bool(sh_fail.data.ok)
			and int(sh_fail.data.unregistered_count) == 2
			and paths.any(func(p: String): return p.ends_with("UnregisteredSurfaceClaw"))
			and paths.any(func(p: String): return p.ends_with("UnregisteredOverridePart")),
			str(sh_fail))
		rogue_enemy.free()
		var sh_recovered: Dictionary = console.commands.run_one_detailed("inspect shaders")
		_t.check("inspect shaders passes again once unregistered meshes are removed", sh_recovered.ok and bool(sh_recovered.data.ok), str(sh_recovered))
	console.commands.run_one("clear hard")
	await process_frame

	# 2. access reduce_flashes / reduced_motion + inspect flash-guard.
	var acc_rf_on: Dictionary = console.commands.run_one_detailed("access reduce_flashes on")
	_t.check("access reduce_flashes on toggles FlashGuard.on", acc_rf_on.ok and FlashGuard.on, str(acc_rf_on))
	var acc_rm_on: Dictionary = console.commands.run_one_detailed("access reduced_motion on")
	_t.check("access reduced_motion on toggles MotionPrefs.reduced_motion", acc_rm_on.ok and MotionPrefs.reduced_motion, str(acc_rm_on))
	var acc_rm_off: Dictionary = console.commands.run_one_detailed("access reduced_motion off")
	_t.check("access reduced_motion off restores MotionPrefs.reduced_motion", acc_rm_off.ok and not MotionPrefs.reduced_motion, str(acc_rm_off))
	var fg_ok: Dictionary = console.commands.run_one_detailed("inspect flash-guard")
	_t.check("inspect flash-guard passes cleanly under FlashGuard.on",
		fg_ok.ok and fg_ok.data is Dictionary and bool(fg_ok.data.ok) and bool(fg_ok.data.reduce_flashes) and bool(fg_ok.data.guard_checks_ok),
		str(fg_ok))
	var hot_mesh := MeshInstance3D.new()
	hot_mesh.name = "RunawayFlashEmitter"
	hot_mesh.mesh = BoxMesh.new()
	var hot_mat := StandardMaterial3D.new()
	hot_mat.emission_enabled = true
	hot_mat.emission = Color.WHITE
	hot_mat.emission_energy_multiplier = 99.0
	hot_mesh.material_override = hot_mat
	game.add_child(hot_mesh)
	var fg_fail: Dictionary = console.commands.run_one_detailed("inspect flash-guard")
	_t.check("inspect flash-guard flags over-bound emission under FlashGuard.on",
		not fg_fail.ok and fg_fail.data is Dictionary and not bool(fg_fail.data.ok)
		and float(fg_fail.data.peak_emission_energy) >= 99.0
		and not (fg_fail.data.violations as Array).is_empty(),
		str(fg_fail))
	hot_mesh.free()
	var acc_rf_off: Dictionary = console.commands.run_one_detailed("access reduce_flashes off")
	_t.check("access reduce_flashes off restores FlashGuard.on", acc_rf_off.ok and not FlashGuard.on, str(acc_rf_off))

	# 3. inspect hud-bounds at 1280x720 and 1600x900, plus off-screen clip and boss sightline negative controls.
	game.hud.visible = true
	game.hud.layout(Vector2(1280.0, 720.0))
	var hb_1280: Dictionary = console.commands.run_one_detailed("inspect hud-bounds 1280x720")
	_t.check("inspect hud-bounds passes at 1280x720 in stage play",
		hb_1280.ok and hb_1280.data is Dictionary and bool(hb_1280.data.ok) and not bool(hb_1280.data.skipped) and int(hb_1280.data.checked_count) > 0,
		str(hb_1280))
	var hb_1600: Dictionary = console.commands.run_one_detailed("inspect hud-bounds 1600x900")
	_t.check("inspect hud-bounds passes at 1600x900 in stage play",
		hb_1600.ok and hb_1600.data is Dictionary and bool(hb_1600.data.ok) and not bool(hb_1600.data.skipped),
		str(hb_1600))
	var saved_bar_pos: Vector2 = game.hud.ability_bar.position
	game.hud.ability_bar.position = Vector2(-500.0, saved_bar_pos.y)
	var hb_clip: Dictionary = console.commands.run_one_detailed("inspect hud-bounds")
	_t.check("inspect hud-bounds catches off-screen clipped control",
		not hb_clip.ok and hb_clip.data is Dictionary and not (hb_clip.data.clipped as Array).is_empty(),
		str(hb_clip))
	game.hud.ability_bar.position = saved_bar_pos
	game.hud.layout(Vector2(1280.0, 720.0))

	# Boss sightline check (750685b48): enter boss, settle launch card and toasts, verify safe-zone pass and regression failure.
	console.commands.run_one("boss")
	await process_frame
	await process_frame
	game.hud.clear_toasts()
	if game.hud.launch_card != null:
		game.hud.launch_card.visible = true
		game.hud.launch_card.visible = false
	# The notice of a new part has the goal line step aside (hud.gd _sync_objective), and comes again for the next one.
	# What is measured is the picture in which the line stands.
	for i in GOAL_BACK_FRAMES:
		await process_frame
		game.hud._process(0.016)
		game.hud.layout(Vector2(1280.0, 720.0))
		var hud: Hud = game.hud
		var goal := hud.objective_rect()
		if goal.has_area():
			break
	var hb_boss: Dictionary = console.commands.run_one_detailed("inspect hud-bounds 1280x720")
	_t.check("inspect hud-bounds passes in boss arena at 1280x720 with objective clear of sightline",
		hb_boss.ok and hb_boss.data is Dictionary and bool(hb_boss.data.ok)
		and game.hud.objective_rect().has_area()
		and hb_boss.data.sightline_safe_zone != null
		and (hb_boss.data.sightline_intrusions as Array).is_empty(),
		str(hb_boss))
	if game.hud.boss_plate != null and game.hud.launch_card != null and game.hud.launch_card.get_parent() is Control:
		var heading_box := game.hud.launch_card.get_parent() as Control
		# Under the plate, where the line of sight to the objective is. On the plate itself it would be an overlap.
		var origin := heading_box.global_position
		@warning_ignore("unsafe_cast")
		var plate_box := (game.hud.boss_plate as Control).get_global_rect()
		heading_box.global_position = plate_box.position + Vector2(24.0, plate_box.size.y + 24.0)
		var hb_intrude: Dictionary = console.commands.run_one_detailed("inspect hud-bounds")
		_t.check("inspect hud-bounds catches objective intrusion into boss/cockpit sightline",
			not hb_intrude.ok and hb_intrude.data is Dictionary and not (hb_intrude.data.sightline_intrusions as Array).is_empty()
			and hb_intrude.data.overlaps == [], str(hb_intrude))
		heading_box.global_position = origin

	# 4. camp jump command from run -> camp hub -> leave camp -> re-enter from title -> back to run.
	var camp_in: Dictionary = console.commands.run_one_detailed("camp")
	await process_frame
	_t.check("camp command jumps straight into Camp Hub from a run",
		camp_in.ok and game.screens.walking() and game.screens.camp_open(),
		str(camp_in))
	var camp_out: Dictionary = console.commands.run_one_detailed("camp off")
	await process_frame
	_t.check("camp off leaves Camp Hub cleanly", camp_out.ok and not game.screens.walking(), str(camp_out))
	var camp_again: Dictionary = console.commands.run_one_detailed("camp")
	await process_frame
	_t.check("camp command enters Camp Hub directly from title", camp_again.ok and game.screens.walking(), str(camp_again))
	console.commands.run_one("camp off")
	await process_frame
	console.commands.run_one("run 1")
	await process_frame
	console.commands.run_one("pick 1")
	await process_frame


func _test_agent(console) -> void:
	var out_dir := "user://dev_test_out_%d" % OS.get_process_id()
	var receipt: Dictionary = await console.agent.run_scenario(["inspect state", "assert finite"], {"out": out_dir, "reset_assertions": true})
	_t.check("DevAgent.run_scenario passes and writes receipt", receipt.ok and int(receipt.steps_total) == 2 and FileAccess.file_exists(String(receipt.receipt_path)) and FileAccess.file_exists(String(receipt.steps_path)), str(receipt))
	var parsed_receipt = SafeStore.parse(FileAccess.get_file_as_string(String(receipt.receipt_path)), TYPE_DICTIONARY)
	_t.check("receipt.json contains steps array and elapsed_ms", parsed_receipt is Dictionary and parsed_receipt.has("steps") and parsed_receipt.has("elapsed_ms"), "")
	_rm_dir_recursive(ProjectSettings.globalize_path(out_dir))

	var fail_receipt: Dictionary = await console.agent.run_scenario(["assert enemies 99"], {"reset_assertions": true})
	_t.check("DevAgent.run_scenario returns ok=false when assertion fails", not fail_receipt.ok and int(fail_receipt.steps_failed) == 1, str(fail_receipt))

	var inbox := "user://dev_test_inbox_%d" % OS.get_process_id()
	var g_inbox := ProjectSettings.globalize_path(inbox)
	console.agent.inbox_dir = inbox
	console.agent._start_mailbox()
	_t.check("mailbox writes ready.json", FileAccess.file_exists(g_inbox.path_join("ready.json")), g_inbox)
	SafeStore.write_atomic(g_inbox.path_join("in").path_join("0001.req.json"), JSON.stringify({"id": "0001", "cmd": "inspect state; assert finite"}))
	var res_path := g_inbox.path_join("out").path_join("0001.res.json")
	for i in 20:
		await process_frame
		if FileAccess.file_exists(res_path):
			break
	var res_doc = SafeStore.parse(FileAccess.get_file_as_string(res_path), TYPE_DICTIONARY) if FileAccess.file_exists(res_path) else null
	_t.check("mailbox answers atomic request cleanly", res_doc is Dictionary and bool(res_doc.get("ok", false)) and (res_doc.get("results", []) as Array).size() == 2, str(res_doc))
	console.agent._cleanup_ready()
	_t.check("mailbox cleanup removes ready.json", not FileAccess.file_exists(g_inbox.path_join("ready.json")), "")
	console.agent.inbox_dir = ""
	_rm_dir_recursive(g_inbox)


func _test_session() -> void:
	var session := DevSession.start(self, {"calm": true, "seed": 77, "start_run": true})
	await process_frame
	await session.tick(3)
	var snap: Dictionary = session.inspect("player")
	_t.check("DevSession runs in-process and inspects player", not snap.is_empty() and snap.has("hp"), str(snap))
	var ok_res: Dictionary = session.assert_ok("assert finite")
	_t.check("DevSession.assert_ok succeeds", ok_res.ok, str(ok_res))
	if session.game.flow.start_pick_open():
		session.exec("pick 1")
	session.exec("warp ahead 116; vel 0 0 0")
	await session.tick(4)
	# This checks calm filtering, so keep the pilot at the warning origin. Rolling into
	# the director's safety gap cancels that arrival even when explicitly requested.
	var ball = session.game.player.body()
	ball.freeze = true
	var queued: Dictionary = session.exec("spawn chaser 2 stamp arrive; spawn lobb arrive")
	_t.check("an affixed wave and a single enemy can announce themselves", queued.ok, queued.text)
	_t.check("director-only arrivals refuse a boss", not session.exec("spawn warden arrive").ok, "")
	_t.check("an unknown affix cannot fall back to instant spawn", not session.exec("spawn chaser bogus arrive").ok, "")
	# A normal wave already in flight must still be suppressed by calm.
	var director = session.game.world.director
	if not director.arrivals.is_empty():
		var ambient: Dictionary = director.arrivals.back().duplicate()
		ambient.erase("requested")
		ambient.left = 0.25
		director.arrivals.append(ambient)
	_t.check("queued enemies are absent at the start of the warning", session.exec("assert enemies 0").ok, "")
	await session.tick(Engine.physics_ticks_per_second - 3)
	_t.check("calm waits for the whole arrival warning", session.exec("assert enemies 0").ok, "")
	# They land one after the other.
	await session.tick(6 + 2 * World.LAND_EVERY)
	_t.check("explicit arrivals survive calm", session.exec("assert enemies 3").ok, "")
	ball.freeze = false
	_t.check("plain spawn still adds bodies immediately", session.exec("spawn chaser 2; assert enemies 5").ok, "")
	session.exec("spawn plated_brute")
	var fighters: Dictionary = session.inspect("enemies")
	_t.eq("Inspect keeps the full crowd including an ordinary brute", fighters.count, 6)
	_t.eq("Inspect returns the IDs of the two equipped crests",
		fighters.items.filter(func(e): return e.affix == "stamp" and e.kind == "chaser").size(), 2)
	_t.eq("An ordinary brute carries no affix ID",
		fighters.items.filter(func(e): return e.kind == "plated_brute" and e.affix == "").size(), 1)
	session.close()


func _test_boot_dev_console(use_card: bool) -> void:
	var label := "card boot" if use_card else "sync boot"
	var tmp_dir := "user://dev_boot_%s_%d" % ["card" if use_card else "sync", OS.get_process_id()]
	var g_tmp := ProjectSettings.globalize_path(tmp_dir)
	DirAccess.make_dir_recursive_absolute(g_tmp)
	var state := {
		"game": null,
		"hook_count": 0,
		"title_events": 0,
		"title_events_at_hook": -1,
		"handed_off": false,
		"handed_off_on_deferred": false,
		"can_process_on_deferred": false,
		"current_on_deferred": false,
		"flow_on_deferred": "",
		"done": false,
		"receipt": {},
	}
	var on_added := func(node: Node):
		if node.name == "Game" and node.get_parent() == root and state["game"] == null:
			var boot_node = node
			state["game"] = boot_node
			boot_node.dev = true
			boot_node.storage_dir = tmp_dir
			boot_node.run_store_path = tmp_dir.path_join("run.json")
			boot_node.child_entered_tree.connect(func(child: Node):
				if child.name == "GameEvents":
					var events_node = child
					events_node.flow_changed.connect(func(flow_state: String):
						if flow_state == "title":
							state["title_events"] = int(state["title_events"]) + 1)
				elif child.get_script() == DevConsole:
					state["hook_count"] = int(state["hook_count"]) + 1
					state["title_events_at_hook"] = int(state["title_events"])
					_run_boot_scenario.call_deferred(boot_node, child, state, use_card))
	node_added.connect(on_added)
	var boot = load("res://src/boot/boot.tscn").instantiate()
	boot.force_card = use_card
	boot.force_sync = not use_card
	boot.handed_off.connect(func(_handed: Node): state["handed_off"] = true)
	root.add_child(boot)
	for i in 4000:
		if bool(state["done"]):
			break
		await process_frame
	node_added.disconnect(on_added)
	var boot_game = state["game"]
	var receipt: Dictionary = state["receipt"]
	var want_stage := 2 if use_card else 1
	_t.check("%s hands off the game and hooks DevConsole once" % label,
		boot_game != null and int(state["hook_count"]) == 1,
		"game=%s hooks=%d" % [boot_game != null, int(state["hook_count"])])
	_t.eq("%s hooks DevConsole only after show_title" % label, int(state["title_events_at_hook"]), 1)
	_t.check("%s runs deferred console script after boot hand-off with game live" % label,
		bool(state["handed_off_on_deferred"]) and bool(state["can_process_on_deferred"]) and bool(state["current_on_deferred"]) and String(state["flow_on_deferred"]) == "title",
		"handed_off=%s can_process=%s current=%s flow=%s" % [state["handed_off_on_deferred"], state["can_process_on_deferred"], state["current_on_deferred"], state["flow_on_deferred"]])
	_t.check("%s deferred script survives through run and pick without title reset" % label,
		bool(state["done"]) and bool(receipt.get("ok", false)) and boot_game != null and boot_game.flow.in_play() and int(boot_game.run.stage) == want_stage and int(state["title_events"]) == 1,
		"done=%s ok=%s flow=%s stage=%s title_events=%d receipt=%s" % [
			state["done"], receipt.get("ok", false),
			boot_game.flow.state_name() if boot_game != null else "null",
			boot_game.run.stage if boot_game != null else -1,
			int(state["title_events"]), str(receipt)])
	Engine.time_scale = 1.0
	paused = false
	if is_instance_valid(boot):
		boot.free()
	if boot_game != null and is_instance_valid(boot_game):
		var boot_console = boot_game.get_node_or_null("DevConsole")
		if boot_console != null and is_instance_valid(boot_console):
			boot_console.free()
		boot_game.free()
	await process_frame
	_rm_dir_recursive(g_tmp)


func _run_boot_scenario(boot_game, console_node, state: Dictionary, check_stage_jump: bool) -> void:
	state["handed_off_on_deferred"] = bool(state["handed_off"])
	state["can_process_on_deferred"] = boot_game.can_process()
	state["current_on_deferred"] = current_scene == boot_game
	state["flow_on_deferred"] = boot_game.flow.state_name()
	var steps: Array = ["calm on", "god on", "run 1", "wait 3", "pick 1"]
	if check_stage_jump:
		steps.append_array(["stage flume", "assert stage 2"])
	else:
		steps.append("assert stage 1")
	steps.append("assert finite")
	state["receipt"] = await console_node.agent.run_scenario(steps, {"reset_assertions": true})
	state["done"] = true


static func _rm_dir_recursive(dir_path: String) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub in d.get_directories():
		_rm_dir_recursive(dir_path.path_join(sub))
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(dir_path)
