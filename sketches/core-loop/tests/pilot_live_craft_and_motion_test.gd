# PLANT --plant-sunk-ground -> [there is ground to roll on beside the flatcar]
extends SceneTree

const Mecha := preload("res://src/presentation/mecha_motion.gd")
const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const CampLayout := preload("res://src/world/camp_layout.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const WeaponRigFx := preload("res://src/presentation/weapon_rig_fx.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("pilot_live_craft_and_motion_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	await _frames(4)
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()


func _primitive_meshes(scope: Node) -> Array:
	var out := []
	for node in scope.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).mesh is PrimitiveMesh:
			out.append(node.name)
	return out


func _check_camp_floor_and_turntable() -> void:
	var screens = _game.screens
	_game.screen_key(KEY_K)
	await _frames(3)
	var hub = _game.camp_hub
	_t.check("camp walk entered", screens.walk_live() and hub.walking)
	# The ball rolls on what is drawn: solid ground lies under every place, at the height the land says.
	var space: PhysicsDirectSpaceState3D = hub.root.get_world_3d().direct_space_state
	for id: String in CampLayout.PLACES:
		# The flatcar is 17 m long with a ramp at each end, so beside it is across it.
		var beside := Vector2(0.0, 9.0) if id == "flatcar" else Vector2(9.0, 0.0)
		var spot: Vector2 = CampLayout.spot(id) + beside
		var top: Vector3 = hub.root.to_global(Vector3(spot.x, hub.plaza_top(spot), spot.y))
		if "--plant-sunk-ground" in OS.get_cmdline_user_args():
			top += Vector3.DOWN * 1.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP * 0.5, top - Vector3.UP * 0.5))
		_t.check("there is ground to roll on beside the %s" % id, not hit.is_empty() and absf(hit.position.y - top.y) < 0.3, str(hit.get("position", "none")))

	var customize = screens._camp.customize
	customize.reduced_motion = true
	customize._open_from_camp()
	await _frames(3)
	_t.check("customize page opened from the lockers", customize.visible)
	var prims := _primitive_meshes(customize)
	_t.eq("CustomizePage holds zero PrimitiveMesh instances", prims, [])
	var pedestal := customize.find_child("TurntablePedestal", true, false) as MeshInstance3D
	_t.check("Customize turntable is a sculpted ArrayMesh pedestal", pedestal != null and pedestal.mesh is ArrayMesh and pedestal.material_override is ShaderMaterial)
	customize.close()
	await _frames(2)
	_game.screen_key(KEY_K)
	await _frames(2)


func _check_live_pilot() -> void:
	var rec: Dictionary = _game.presentation.hero_assets.shell_of(_game.player)
	var pilot = rec.get("pilot")
	_t.check("live run seats an animated pilot", pilot != null and is_instance_valid(pilot))
	if pilot == null:
		return
	# A hand-built pilot has goggles and tags modelled on; the others get them bolted to a bone.
	var hand_built: bool = CraftBall.KITS.has(_game.player.class_def.id)
	var gear: Array = (pilot as Node).find_children("Worn*", "MeshInstance3D", true, false) if hand_built else (pilot as Node).find_children("CraftGear_*", "BoneAttachment3D", true, false)
	_t.check("live pilot wears its gear", gear.size() >= 2 and gear.all(func(n: Node3D) -> bool: return n.is_visible_in_tree()), str(gear.map(func(n: Node) -> StringName: return n.name)))
	var live = rec.get("liveliness")
	_t.check("live pilot carries PilotLiveliness", live != null and is_instance_valid(live))
	if live == null:
		return
	var pod := rec.get("pod") as Node3D
	var cockpit := pod.get_node_or_null("CraftCockpitRig") as Node3D if pod != null else null
	var yoke := cockpit.get_node_or_null("YokeRig") as Node3D if cockpit != null else null
	_t.check("live pod mounts CraftCockpitRig with YokeRig/GaugeCluster/ThrottleLever/Pedals",
		cockpit != null and yoke != null and cockpit.get_node_or_null("GaugeCluster") != null and cockpit.get_node_or_null("ThrottleLever") != null)
	# What the hands hold: in a hand-built ball the two levers, whose node turns the yoke's grips into their places.
	if hand_built:
		yoke = pod.get_node_or_null("CraftBall/Level/Grips") as Node3D
	_t.check("live PilotLiveliness binds what the hands hold", yoke != null and live.cockpit_control("yoke") == yoke)
	_game.set_reduced_motion(false)
	live.reset_state()
	if yoke != null:
		var yoke_rest: Transform3D = yoke.transform
		var skel := (pilot as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var hl := skel.find_bone("hand.L")
		var hr := skel.find_bone("hand.R")
		var tick_dt := 1.0 / float(Engine.physics_ticks_per_second)
		var steps := maxi(int(round(0.4 * float(Engine.physics_ticks_per_second))), 12)
		for _i in steps:
			live.step_motion(tick_dt, Vector3(4.0, 0.0, -18.0), 3.4, Vector3(0.55, 0.08, -0.82).normalized(), 0.0, 0.0)
		skel.reset_bone_poses()
		live.step_now()
		var yxf := yoke.global_transform
		var err_l := (skel.global_transform * skel.get_bone_global_pose(hl).origin).distance_to(yxf * Vector3(-0.320, 0.215, 0.020))
		var err_r := (skel.global_transform * skel.get_bone_global_pose(hr).origin).distance_to(yxf * Vector3(0.320, 0.215, 0.020))
		var max_err := maxf(err_l, err_r)
		_t.check("live hand-to-yoke IK grip error <= 0.015 m", max_err <= 0.015, "err=%.4fm" % max_err)
		live.reset_state()
		_t.check("live.reset_state() returns what the hands hold to rest", yoke.transform.is_equal_approx(yoke_rest))
	_game.ctx.events.player_hit.emit(5.0, "test")
	var kicked: float = absf(float(live.get("_recoil_vel")))
	await _frames(3)
	_t.check("events.player_hit kicks the live pilot's recoil", kicked > 0.5 and absf(float(live.snapshot().recoil)) > 0.0, "vel=%.3f recoil=%.4f" % [kicked, float(live.snapshot().recoil)])
	live.reset_state()
	_t.eq("shot_fired and boss_defeated reach the live pilot", [_game.presentation.hero_assets.pilot_impulse("shot_fired"), _game.presentation.hero_assets.pilot_impulse("boss_defeated")], [1, 1])
	live.reset_state()
	_game.set_reduced_motion(true)
	_game.ctx.events.player_hit.emit(5.0, "test")
	_t.near("Less motion holds the pilot still on a hit", float(live.get("_recoil_vel")), 0.0, 0.0001)
	_game.set_reduced_motion(false)
	live.reset_state()
	await _check_cutaway_cockpit()


func _check_cutaway_cockpit() -> void:
	var switches: Tuning = _game.ctx.tuning
	var was_look: String = switches.option("ball_look")
	var _set: bool = switches.set_option("ball_look", "cutaway")
	await _frames(2)
	var painter: HeroAssets = _game.presentation.hero_assets
	var rec: Dictionary = painter.shell_of(_game.player)
	var pilot: Node = rec.get("pilot")
	var gear: Array = pilot.find_children("CraftGear_*", "BoneAttachment3D", true, false) if pilot != null else []
	var _said: bool = _t.check("live pilot wears CraftGear_* pieces", gear.size() >= 2, str(gear.map(func(n): return n.name)))
	var live: PilotLiveliness = rec.get("liveliness")
	var pod: Node3D = rec.get("pod")
	var cockpit := pod.get_node_or_null("CraftCockpitRig") as Node3D if pod != null else null
	var yoke := cockpit.get_node_or_null("YokeRig") as Node3D if cockpit != null else null
	_said = _t.check("live PilotLiveliness binds CraftCockpitRig yoke", live != null and yoke != null and live.cockpit_control("yoke") == yoke)
	if live != null and yoke != null:
		live.reset_state()
		var yoke_rest: Transform3D = yoke.transform
		var tick_dt := 1.0 / float(Engine.physics_ticks_per_second)
		for _i in 6:
			live.step_motion(tick_dt, Vector3(4.0, 0.0, -18.0), 3.4, Vector3(0.55, 0.08, -0.82).normalized(), 0.0, 0.0)
		live.reset_state()
		_said = _t.check("live live.reset_state() returns YokeRig to rest", yoke.transform.is_equal_approx(yoke_rest))
	_set = switches.set_option("ball_look", was_look)
	await _frames(2)


func _spin_per_second(rig: Node3D, reduced: bool) -> float:
	_game.set_reduced_motion(reduced)
	await _frames(6)
	var start: float = rig.spin_angle()
	var elapsed := 0.0
	for i in 30:
		await process_frame
		elapsed += root.get_process_delta_time()
	return (rig.spin_angle() - start) / maxf(elapsed, 0.0001)


func _check_weapon_rig_motion() -> void:
	var rec: Dictionary = _game.presentation.hero_assets.shell_of(_game.player)
	var pod = rec.get("pod")
	var ring: Node3D = (pod as Node3D).get_node_or_null("WeaponRing") if pod != null else null
	var rig: Node3D = WeaponRigFx.ensure_on(ring)
	_t.check("live ball's weapon ring carries a WeaponRigFx", rig != null)
	if rig == null:
		return
	var full: float = await _spin_per_second(rig, false)
	var calm: float = await _spin_per_second(rig, true)
	_game.set_reduced_motion(false)
	_t.check("Less motion slows WeaponRigFx spin to about %.2fx" % WeaponRigFx.REDUCED_RECOIL_SCALE,
		full > 0.0 and calm / full > WeaponRigFx.REDUCED_RECOIL_SCALE - 0.12 and calm / full < WeaponRigFx.REDUCED_RECOIL_SCALE + 0.12,
		"full=%.3f calm=%.3f ratio=%.3f" % [full, calm, calm / maxf(full, 0.0001)])
	_game.run.parts.append("hot_rivets")
	await _frames(3)
	var carriage := rig.get_node_or_null("RecoilCarriage") as Node3D
	_t.check("a kinetic part dresses the WeaponRigFx with a recoil carriage", carriage != null, str(rig.active_mods()))
	if carriage != null:
		var ratios := []
		for reduced in [true, false]:
			_game.set_reduced_motion(reduced)
			rig.on_shot_fired("plain", 1.0)
			await process_frame
			ratios.append(carriage.position.z / maxf(rig.recoil_offset(), 0.0001))
		_game.set_reduced_motion(false)
		_t.check("Less motion scales WeaponRigFx recoil to %.2fx" % WeaponRigFx.REDUCED_RECOIL_SCALE,
			absf(ratios[0] - WeaponRigFx.REDUCED_RECOIL_SCALE) < 0.01 and absf(ratios[1] - 1.0) < 0.01, str(ratios))
	_game.run.parts.erase("hot_rivets")
	await _frames(2)


func _check_flush_pod_scale() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	if root.has_meta(AttackBudget.LAST_META):
		root.remove_meta(AttackBudget.LAST_META)
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	var ball: Vector3 = _game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	_game.player.reset_to(ball)
	var at := Vector3(ball.x + 14.0, 0.0, ball.z + 4.0)
	at.y = _game.ctx.terrain.height(at.x, at.z)
	var rig: Node3D = _game.combat.spawn_enemy("dispatcher", at)
	rig._rest = 0.0
	rig.ignored_seconds = Dispatcher.FLUSH_IGNORE_S + 0.5
	var flushed := []
	rig.cargo_flushed.connect(func(pod: Node3D): flushed.append(pod))
	await _physics(6)
	_t.check("dispatcher commits an Express Cargo Flush", rig._flush_active)
	await _physics(int(ceil((Dispatcher.FLUSH_SIREN + 0.25) * Engine.physics_ticks_per_second)))
	_t.eq("flush pod launched", flushed.size(), 1)
	var pod := rig.get("_pod") as Node3D
	_t.check("flush pod in flight", pod != null and is_instance_valid(pod))
	if pod != null and is_instance_valid(pod):
		var scale: Vector3 = pod.global_basis.get_scale()
		_t.check("flush pod keeps its 1.4x scale in flight", scale.is_equal_approx(Vector3.ONE * 1.4), str(scale))
	rig.free()


func _check_handle_moves(seat: MeshInstance3D, handle: Node3D, contact: Dictionary) -> void:
	var motion := Mecha.new(seat, null, "")
	var control := handle.get_parent() as Node3D
	var hinge := control.transform
	var grip := hinge * handle.position
	var rest := seat.bake_mesh_from_current_blend_shape_mix()
	motion.cast("", contact.control, contact.seconds)
	motion.step(contact.seconds + Mecha.THROW_S * 0.5)
	var thrown := seat.bake_mesh_from_current_blend_shape_mix()
	var turn := control.transform * hinge.affine_inverse()
	motion.step(Mecha.THROW_S + Mecha.RETURN_S)
	var released := seat.bake_mesh_from_current_blend_shape_mix()
	var nearest := INF
	var error := 0.0
	for i in rest.get_surface_count():
		var before: PackedVector3Array = rest.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		var after: PackedVector3Array = thrown.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		var back: PackedVector3Array = released.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for v in before.size():
			error = maxf(error, before[v].distance_to(back[v]))
			if before[v].distance_to(after[v]) > 0.001:
				nearest = minf(nearest, grip.distance_to(before[v]))
				error = maxf(error, (turn * before[v]).distance_to(after[v]))
	_t.check("%s moves the visible handle rigidly and returns home" % contact.control,
		nearest < 0.055 and error < 0.001, "nearest moved vertex %.4f m, drift %.4f m" % [nearest, error])


func _check_cast_contacts() -> void:
	var hero = _game.presentation.hero_assets
	var checked := 0
	for pilot in hero.PILOTS:
		_game.player.fit_class(ClassDef.by_id(pilot))
		await _frames(2)
		var rec: Dictionary = hero.shell_of(_game.player)
		var skel: Skeleton3D = rec.pilot.find_children("*", "Skeleton3D", true, false)[0]
		var hand := skel.find_bone("hand.R")
		var player: AnimationPlayer = rec.animator
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for clip in ["cast_special", "cast_line"]:
			var contact: Dictionary = hero.cast_contact(rec, clip)
			var handle: Node3D = rec.mecha.handle(contact.control)
			if not _t.check("%s %s has a grip" % [pilot, clip], handle != null):
				continue
			_check_handle_moves(rec.pod, handle, contact)
			var target: Vector3 = rec.pod.to_local(handle.global_position)
			player.play(clip, 0.0)
			player.advance(contact.seconds)
			# The animation pose is provisional. Steering and glance modify it before drawing.
			var gaps: Array[float] = []
			var measure := func():
				var wrist := skel.global_transform * skel.get_bone_global_pose(hand).origin
				gaps.append(target.distance_to(rec.pod.to_local(wrist)))
			skel.skeleton_updated.connect(measure)
			await _frames(2)
			skel.skeleton_updated.disconnect(measure)
			_t.check("%s %s reaches the control after steering" % [pilot, clip],
				not gaps.is_empty() and gaps.max() < 0.01, "hand gaps (m): %s" % [gaps])
			checked += 1
	_t.eq("two cockpit actions for every pilot", checked, 14)


func _run() -> void:
	await _boot()
	await _check_camp_floor_and_turntable()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _physics(6)
	await _frames(4)
	await _check_live_pilot()
	await _check_weapon_rig_motion()
	await _check_flush_pod_scale()
	await _check_cast_contacts()
	_game.set_reduced_motion(false)
	_game.free()
	quit(_t.verdict())
