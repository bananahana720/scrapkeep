# PLANT --plant-old-body -> [dispatcher is a crew machine]
extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const AllyHuskLook := preload("res://src/presentation/ally_husk_look.gd")
const CuttingTorch := preload("res://src/combat/actives/cutting_torch.gd")
const GlassLance := preload("res://src/combat/actives/glass_lance.gd")
const LiftPulse := preload("res://src/combat/actives/lift_pulse.gd")
const QuakeKnock := preload("res://src/combat/actives/quake_knock.gd")
const ScrapRockets := preload("res://src/combat/actives/scrap_rockets.gd")
const SiloBattery := preload("res://src/combat/actives/silo_battery.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const WeakPart := preload("res://src/boss/weak_part.gd")
const WeakPoints := preload("res://src/boss/weak_points.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const OffscreenWindow := preload("res://tools/offscreen_window.gd")

# A far machine has its turn within a second.
const FAR_WAIT_TICKS := 60
const FORGED_CLIP_KINDS := [
	"dispatcher", "foreman", "linker", "miniboss",
	"reactor_relic", "splitter", "swarm_remnant", "vault",
	"burrower", "drill_crew", "lamp_swarm", "pit_jaw", "prop_crew",
	"line_cutter", "anchor_crew", "kite_drone", "ballast_heavy", "gap_net",
]

var _t := T.new("tom_deep_assets_wired_test")
var _capture_dir := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			_capture_dir = arg.trim_prefix("--capture-dir=")
	if _capture_dir != "":
		OffscreenWindow.apply(root)
		_run_capture.call_deferred()
	else:
		_run.call_deferred()


func _frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _run() -> void:
	await _check_18_skeletal_clips()
	_check_13_bespoke_models()
	_check_static_cache_resets()
	quit(_t.verdict())


func _check_18_skeletal_clips() -> void:
	EnemyClips.reset_for_tests()
	EnemyClips.headless = true
	EnemyMotion.motion_scale = 1.0
	var want_clips: Array = EnemyClips.CLIPS.duplicate()
	want_clips.sort()
	for kind in FORGED_CLIP_KINDS:
		_t.check("%s has_clips true" % kind, EnemyClips.has_clips(kind), EnemyClips.path_for(kind))
		var lib := EnemyClips.library(kind)
		var got: Array = lib.get("anims", {}).keys()
		got.sort()
		_t.check("%s library has all 6 clips" % kind, got == want_clips, str(got))

	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 23
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()

	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	for kind in FORGED_CLIP_KINDS:
		if MachineBody.built(kind):
			_check_machine(game, kind)
	# The clips of those kinds still stand behind the "machines off" switch. The rest play theirs in the parks.
	MachineBody.enabled = false
	for special_mode in [false, true]:
		EnemyMotion.headless_idle = special_mode
		var subset := ["dispatcher", "foreman", "splitter", "linker"] if special_mode else FORGED_CLIP_KINDS
		for kind in subset:
			var enemy = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(-100.0, -90.0, 2.0))
			enemy.hp = 100000.0
			await _frames(2)
			# It stands far from the ball, where a machine is stepped only now and then.
			for i in FAR_WAIT_TICKS:
				@warning_ignore("unsafe_method_access")
				if enemy.seated_clips() != null:
					break
				await _frames(1)
			@warning_ignore("unsafe_method_access")
			var driver = enemy.seated_clips()
			var mode_tag := "rig" if special_mode else "std"
			_t.check("%s (%s) seats baked GLB EnemyClips" % [kind, mode_tag],
				driver != null and not driver._procedural and not driver._joints.is_empty())
			if driver != null and not driver._procedural:
				enemy.set_physics_process(false)
				enemy._atk = {}
				driver._physics_process(dt)
				var saw_idle: bool = driver.clip in ["idle", "move"]
				if enemy is CharacterBody3D:
					enemy.velocity = Vector3(6.0, 0.0, 0.0)
				driver._physics_process(dt)
				var saw_move: bool = (driver.clip == "move") if enemy is CharacterBody3D else true
				if enemy is CharacterBody3D:
					enemy.velocity = Vector3.ZERO
				enemy._atk = {"phase": "windup", "progress": 0.5, "tele": null}
				driver._physics_process(dt)
				var saw_windup: bool = driver.clip == "windup"
				enemy._atk = {"phase": "strike", "progress": 1.0, "tele": null}
				driver._on_attack_phase({"phase": "strike"})
				driver._physics_process(dt)
				var saw_attack: bool = driver.clip == "attack"
				enemy._atk = {}
				var atk_len := float(driver.lib.anims.attack.length)
				for _f in int(ceil(atk_len / dt)) + 8:
					driver._physics_process(dt)
				driver.hit()
				driver._physics_process(dt)
				var saw_hit: bool = driver.clip == "hit"
				var died: bool = driver.die(Vector3.RIGHT)
				var saw_death: bool = died and driver.clip == "death"
				_t.check("%s (%s) plays all 6 clips" % [kind, mode_tag],
					saw_idle and saw_move and saw_windup and saw_attack and saw_hit and saw_death,
					"idle=%s move=%s windup=%s attack=%s hit=%s death=%s" % [saw_idle, saw_move, saw_windup, saw_attack, saw_hit, saw_death])
				if is_instance_valid(driver._holder):
					driver._holder.free()
			enemy.free()

	EnemyMotion.headless_idle = false
	MachineBody.enabled = true
	EnemyClips.reset_for_tests()
	game.free()


# What stands in the parks: a machine that poses itself (machine_bodies_test.gd has its poses) and has no clips.
func _check_machine(game, kind: String) -> void:
	MachineBody.enabled = not T.plant_active("--plant-old-body")
	var enemy = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(-100.0, -90.0, 2.0))
	_t.check("%s is a crew machine" % kind, enemy.machine != null and enemy.machine.skin != null and enemy.seated_clips() == null)
	enemy.free()


func _has_array_mesh(node: Node) -> bool:
	if node == null:
		return false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh is ArrayMesh:
		return true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh is ArrayMesh:
			return true
	return false


func _check_13_bespoke_models() -> void:
	var stage := Node3D.new()
	root.add_child(stage)

	var active_models := {
		"cutting_torch_nozzle": CuttingTorch.instantiate_model(),
		"glass_lance_spear": GlassLance.instantiate_model(),
		"lift_pulse_coil": LiftPulse.instantiate_model(),
		"quake_knock_hammer": QuakeKnock.instantiate_model(),
		"scrap_rocket_pod": ScrapRockets.instantiate_model(),
		"silo_battery_missile": SiloBattery.instantiate_model(),
	}
	for label in active_models:
		var m: Node3D = active_models[label]
		if m != null:
			stage.add_child(m)
		_t.check("active GLB %s instantiates with ArrayMesh" % label, _has_array_mesh(m))

	Projectile.reset_for_tests()
	var mortar_mesh := Projectile._load_mortar_glb_mesh()
	_t.check("projectile GLB ordnance_lobber_mortar loads 2-surface ArrayMesh",
		mortar_mesh is ArrayMesh and mortar_mesh.get_surface_count() == 2)

	Sticky.reset_for_tests()
	var sticky := Sticky.new()
	stage.add_child(sticky)
	var charge := sticky.drop(Vector3.ZERO, 20.0, 3.5, 2.0, 0.0)
	var snode := charge["node"] as MeshInstance3D
	_t.check("sticky GLB ordnance_sticky_satchel wired with LedCollar",
		snode != null and snode.mesh == Sticky.load_satchel_glb_mesh() and snode.find_child("LedCollar", true, false) != null)
	sticky.clear()

	WeakPart.reset_for_tests()
	var wp := WeakPart.new()
	stage.add_child(wp)
	wp.setup("deep_test_hatch", Vector3.BACK)
	var vent := wp.find_child("BossShutterVent", true, false)
	_t.check("weak_part GLB boss_shutter_vent mounted under Cover",
		vent != null and _has_array_mesh(vent))

	AllyHuskLook.reset_for_tests()
	var host := Node3D.new()
	stage.add_child(host)
	var shackle_root := AllyHuskLook.build_takeover_shackle(host, 1.0, 1.5, Palette.HAZARD, 2.0)
	var shackle_l := shackle_root.get_node_or_null("TakeoverRing/ClampJawL/ClampShackleMesh")
	var shackle_r := shackle_root.get_node_or_null("TakeoverRing/ClampJawR/ClampShackleMesh")
	_t.check("ally_husk_look GLB ally_clamp_shackle mounted on both ClampJaws",
		_has_array_mesh(shackle_l) and _has_array_mesh(shackle_r))

	Contraptions.reset_for_tests()
	var c := Contraptions.new()
	stage.add_child(c)
	var flat := func(x: float, z: float, y: float) -> Vector3: return Vector3(x, y, z)
	c.begin(preload("res://src/world/map_gorge.gd").new(), flat, 14.0, 26.0)
	c._build_sluice_valve({"id": "sv_deep", "at": Vector2(0.0, 0.0), "lane": {"from": Vector2.ZERO, "dir": Vector2(0.0, 1.0), "length": 16.0}})
	c._build_cinder({"id": "cinder_deep", "strips": [[0.0, 0.0, 0.0, 10.0, 3.0]]})
	c._build_thermal({"id": "thermal_deep", "at": Vector2(10.0, 0.0), "radius": 5.0, "height": 20.0})
	_t.check("contraptions mounts w1_sluice_gauge_tower on sluice_valve",
		_has_array_mesh(c.find_child("SluiceGaugeTower", true, false)))
	_t.check("contraptions mounts w2_dig_bore_thumper on cinder",
		_has_array_mesh(c.find_child("DigBoreThumper", true, false)))
	_t.check("contraptions mounts w3_highdraft_wind_pylon on thermal",
		_has_array_mesh(c.find_child("HighdraftWindPylon", true, false)))

	stage.free()


func _check_static_cache_resets() -> void:
	EnemyClips.reset_for_tests()
	CuttingTorch.reset_for_tests()
	GlassLance.reset_for_tests()
	LiftPulse.reset_for_tests()
	QuakeKnock.reset_for_tests()
	ScrapRockets.reset_for_tests()
	SiloBattery.reset_for_tests()
	Projectile.reset_for_tests()
	Sticky.reset_for_tests()
	WeakPart.reset_for_tests()
	AllyHuskLook.reset_for_tests()
	Contraptions.reset_for_tests()
	_t.check("all static GLB caches cleared by reset_for_tests()",
		EnemyClips._libraries.is_empty()
		and CuttingTorch._model_scene == null
		and GlassLance._model_scene == null
		and LiftPulse._model_scene == null
		and QuakeKnock._model_scene == null
		and ScrapRockets._model_scene == null
		and SiloBattery._model_scene == null
		and Projectile._shell_mesh == null
		and Sticky._satchel_glb_mesh == null
		and WeakPart._vent_scene == null
		and AllyHuskLook._shackle_scene == null
		and Contraptions._landmark_scenes.is_empty())


func _make_studio(sz: Vector2i) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = sz
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.13, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.72, 0.78)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world_env.environment = env
	vp.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.75
	key.light_color = Color(1.0, 0.95, 0.86)
	key.rotation_degrees = Vector3(-40.0, 32.0, 0.0)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.8
	rim.light_color = Color(0.68, 0.86, 1.0)
	rim.rotation_degrees = Vector3(-22.0, -140.0, 0.0)
	vp.add_child(rim)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(48.0, 48.0)
	floor_mi.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.22, 0.24, 0.27)
	fmat.roughness = 0.88
	floor_mi.material_override = fmat
	vp.add_child(floor_mi)
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.current = true
	vp.add_child(cam)
	var holder := Node3D.new()
	vp.add_child(holder)
	return {"vp": vp, "cam": cam, "holder": holder}


func _snap(vp: SubViewport) -> Image:
	await process_frame
	await process_frame
	await process_frame
	return vp.get_texture().get_image()


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	var sizes := [
		{"tag": "1920x1080", "size": Vector2i(1920, 1080)},
		{"tag": "1280x720", "size": Vector2i(1280, 720)},
	]
	for spec in sizes:
		var st := _make_studio(spec["size"])
		var holder: Node3D = st["holder"]
		var cam: Camera3D = st["cam"]

		var landmarks := [
			["sluice_gauge_tower", Vector3(-6.2, 0.0, -4.4)],
			["dig_bore_thumper", Vector3(0.0, 0.0, -4.6)],
			["highdraft_wind_pylon", Vector3(5.6, 0.0, -4.4)],
		]
		for row in landmarks:
			var n := Contraptions.instantiate_landmark(String(row[0]))
			if n != null:
				n.position = row[1]
				n.rotation_degrees.y = 22.0
				holder.add_child(n)

		var wp := WeakPart.new()
		wp.position = Vector3(-3.6, 1.5, -0.8)
		wp.rotation_degrees.y = 180.0
		holder.add_child(wp)
		wp.setup("show_hatch", Vector3.BACK)
		wp.set_state(WeakPoints.SHUT)

		var shackle_host := Node3D.new()
		shackle_host.position = Vector3(0.2, 0.0, -0.6)
		holder.add_child(shackle_host)
		AllyHuskLook.build_takeover_shackle(shackle_host, 1.0, 1.5, Palette.HAZARD, 2.0)

		Projectile._ensure_visual_assets()
		var mortar := MeshInstance3D.new()
		mortar.mesh = Projectile._load_mortar_glb_mesh()
		mortar.set_surface_override_material(0, Projectile._shell_body_mat)
		mortar.set_surface_override_material(1, Projectile._shell_band_mat)
		mortar.position = Vector3(3.0, 1.1, -0.5)
		mortar.rotation_degrees = Vector3(18.0, -25.0, 10.0)
		holder.add_child(mortar)

		var satchel := MeshInstance3D.new()
		satchel.mesh = Sticky.load_satchel_glb_mesh()
		var sat_mat := StandardMaterial3D.new()
		sat_mat.vertex_color_use_as_albedo = true
		sat_mat.metallic = 0.45
		sat_mat.roughness = 0.40
		satchel.set_surface_override_material(0, sat_mat)
		satchel.position = Vector3(5.2, 0.35, -0.5)
		satchel.scale = Vector3.ONE * 1.6
		holder.add_child(satchel)
		var led := MeshInstance3D.new()
		led.mesh = Sticky.build_led_collar_mesh(false)
		led.material_override = Palette.solid(Palette.AMBER, 2.4, false)
		satchel.add_child(led)

		var actives := [
			[CuttingTorch.instantiate_model(), Vector3(-5.0, 0.5, 2.6)],
			[GlassLance.instantiate_model(), Vector3(-3.0, 0.5, 2.6)],
			[LiftPulse.instantiate_model(), Vector3(-1.0, 0.2, 2.6)],
			[QuakeKnock.instantiate_model(), Vector3(1.0, 0.2, 2.6)],
			[ScrapRockets.instantiate_model(), Vector3(3.0, 0.4, 2.6)],
			[SiloBattery.instantiate_model(), Vector3(5.0, 0.2, 2.6)],
		]
		for row in actives:
			var a: Node3D = row[0]
			if a != null:
				a.position = row[1]
				a.rotation_degrees.y = 28.0
				a.scale = Vector3.ONE * 1.25
				holder.add_child(a)

		cam.look_at_from_position(Vector3(0.0, 5.2, 11.8), Vector3(0.0, 1.3, -0.6), Vector3.UP)
		var img := await _snap(st["vp"])
		var out_path := _capture_dir.path_join("deep_assets_models_%s.png" % spec["tag"])
		img.save_png(out_path)
		print("CAPTURED ", out_path)
		(st["vp"] as SubViewport).queue_free()
		await process_frame

	_check_static_cache_resets()
	quit(0)
