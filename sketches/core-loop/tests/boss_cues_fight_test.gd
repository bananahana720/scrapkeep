extends SceneTree

# PLANT --plant-dry-bite -> [the first bite fills its mark, strikes when it is full and clears the floor]
# PLANT --plant-closed-jaws -> [a leaf that can go opens its jaws and lights its ring]
# PLANT --plant-cracked-below -> [the broken deck goes and the next one arrives whole]
# PLANT --plant-stuck-debris -> [only the removed deck sheds plates and reduced motion hides them]
# PLANT --plant-stuck-halo -> [the Mind draws its halo up and snaps it down on the live lane]
# PLANT --plant-muted-slam -> [the miniboss draws in its slam and shows the weak window on landing]
# PLANT --plant-close-works -> [the hanging machinery clears the full boss camera arm]
# PLANT --plant-dark-hive -> [the Warden keeps unmasked enamel at rest and opens warm cream streams]
# PLANT --plant-lit-lime -> [while open the opened part glows cream and secondary seams dim]
# PLANT --plant-family-point -> [the last boss places its open light on strike_point]
# PLANT --plant-still-dial -> [the Foreman winds the dial at lens height and releases it on impact]
# PLANT --plant-orbiting-clock -> [the Foreman dial stays on the mast as the active socket moves]

const Game := preload("res://src/game.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Discharge := preload("res://src/combat/core_discharge.gd")
const OpenBeaconShader := preload("res://src/presentation/open_beacon.gdshader")
const OpenSpillShader := preload("res://src/presentation/open_spill.gdshader")
const Warden := preload("res://src/combat/warden.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("boss_cues_fight_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	_game.ctx.calm = true
	ChallengeDials.set_overrides({"waking.weak_points": 0.0, "waking.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0]})
	Harness.boot(_game)
	await _warden()
	await _open_spot_drains_seams()
	await _miniboss()
	Harness.enter_world(_game, 2)
	var waking = Harness.module(_game, 2)
	_camera_clearance(waking)
	await _waking(waking)
	waking.exit_arena()
	await process_frame
	Harness.enter_world(_game, 3)
	var mind = Harness.module(_game, 3)
	await _mind(mind)
	mind.exit_arena()
	await process_frame
	ChallengeDials.reset()
	_game.free()
	await process_frame
	quit(_t.verdict())


func _warden() -> void:
	var hive := Warden.new()
	_game.ctx.root.add_child(hive)
	hive.global_position = _game.ctx.terrain.spawn_point(1) + Vector3.RIGHT * 72.0
	hive.setup(_game.player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0,
		{"family": "swarm", "stage": 4, "mounting": "sinkhole", "harpoon_anchor": true})
	for i in 5:
		await process_frame
	var assets = _game.presentation.hero_assets
	var plate: StandardMaterial3D = assets.warden_of(hive).materials.ancient_enamel
	var shared: StandardMaterial3D = assets.material("ancient_enamel")
	var rest_color := plate.emission
	var rest_energy := plate.emission_energy_multiplier
	hive.apply_posture_hit({"gain": 100.0})
	for i in 5:
		await process_frame
	var socket := hive.find_child("CoreDischarge", true, false) as MultiMeshInstance3D
	var cue := socket.material_override as ShaderMaterial if socket != null else null
	var cream: Color = cue.get_shader_parameter("light_color") if cue != null else Color.BLACK
	if T.plant_active("--plant-dark-hive"):
		plate.emission_energy_multiplier = 0.84
	_t.check("the Warden keeps unmasked enamel at rest and opens warm cream streams",
		plate != shared and plate.emission.is_equal_approx(rest_color)
		and is_equal_approx(plate.emission_energy_multiplier, rest_energy)
		and socket != null and socket.visible
		and socket.global_position.is_equal_approx(hive.family_point_at())
		and cue.get_shader_parameter("beat") == Discharge.Beat.OPEN
		and cream.is_equal_approx(Discharge.OPEN_COLOR))
	hive.queue_free()
	await process_frame


func _open_spot_drains_seams() -> void:
	var assets = _game.presentation.hero_assets
	var ok := true
	var detail := ""
	for spec in [
		{"family": "reactor", "stage": 1, "mounting": "dam_face", "harpoon_anchor": true},
		{"family": "mind", "variant": "choir", "stage": 6, "mounting": "spires", "harpoon_anchor": true},
	]:
		var w := Warden.new()
		_game.ctx.root.add_child(w)
		w.global_position = _game.ctx.terrain.spawn_point(1) + Vector3.RIGHT * 72.0
		w.setup(_game.player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0, spec)
		for i in 5:
			await process_frame
		var rec: Dictionary = assets.warden_of(w)
		var open_mat := rec.get("open_mat") as StandardMaterial3D
		var rest_col: Color = open_mat.emission if open_mat != null else Color.BLACK
		var open_slot: String = rec.get("open_slot", "")
		w.apply_posture_hit({"gain": 100.0})
		for i in 5:
			await process_frame
		var open_e: float = open_mat.emission_energy_multiplier if open_mat != null else 0.0
		var max_other := 0.0
		for key in rec.materials:
			if String(key).begins_with("ancient_light") and String(key) != open_slot:
				var lm := rec.materials[key] as StandardMaterial3D
				if T.plant_active("--plant-lit-lime"):
					lm.emission_energy_multiplier = 5.0
				max_other = maxf(max_other, lm.emission_energy_multiplier)
		var crown := w.find_child("VariantCrown", true, false)
		if crown != null:
			for mi: MeshInstance3D in crown.find_children("*", "MeshInstance3D", true, false):
				var ov := mi.material_override as StandardMaterial3D
				if ov != null and ov.emission.g > ov.emission.r * 1.2:
					max_other = maxf(max_other, ov.emission_energy_multiplier)
		var opened_ok: bool = open_mat != null \
			and open_mat.emission.is_equal_approx(Discharge.OPEN_COLOR) \
			and open_e > 1.0 and max_other <= 0.15 and max_other < open_e * 0.5
		if not opened_ok:
			detail += "%s(open=%.2f,other=%.2f) " % [spec.family, open_e, max_other]
		if spec.family == "reactor":
			var spill_ok := false
			var cage := w.find_child("CageL", true, false) as MeshInstance3D
			if cage != null and cage.mesh != null:
				for s in cage.mesh.get_surface_count():
					var ov := cage.get_surface_override_material(s) as ShaderMaterial
					if ov != null and ov.shader == OpenSpillShader:
						spill_ok = true
			ok = ok and spill_ok
			if not spill_ok:
				detail += "reactor(no-open-spill) "
		w.posture_model().step(w.stagger_left() + 0.1)
		for i in 5:
			await process_frame
		var restored_ok: bool = open_mat != null and open_mat.emission.is_equal_approx(rest_col)
		if not restored_ok:
			detail += "%s(not-restored) " % spec.family
		ok = ok and opened_ok and restored_ok
		w.queue_free()
		await process_frame
	# Single shared lamp (>2 m from blow): un-varianted Sinkhole shared seam drains dark while open and restores on close.
	# (Lamp Warden `variant = "brood"` uses the zinc open-coat contract verified in warden_iron_test.gd.)
	var sinkhole := Warden.new()
	_game.ctx.root.add_child(sinkhole)
	sinkhole.global_position = _game.ctx.terrain.spawn_point(1) + Vector3.RIGHT * 72.0
	sinkhole.setup(_game.player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0,
		{"family": "swarm", "stage": 4, "mounting": "sinkhole", "harpoon_anchor": true})
	for i in 5:
		await process_frame
	var srec: Dictionary = assets.warden_of(sinkhole)
	var smat := srec.materials.get("ancient_light") as StandardMaterial3D
	var srest: Color = smat.emission if smat != null else Color.BLACK
	sinkhole.apply_posture_hit({"gain": 100.0})
	for i in 5:
		await process_frame
	if T.plant_active("--plant-lit-lime") and smat != null:
		smat.emission_energy_multiplier = 5.0
	var s_drained: bool = smat != null and smat.emission_energy_multiplier <= 0.15
	if not s_drained:
		detail += "sinkhole(e=%.2f) " % (smat.emission_energy_multiplier if smat != null else -1.0)
	sinkhole.posture_model().step(sinkhole.stagger_left() + 0.1)
	for i in 5:
		await process_frame
	var s_restored: bool = smat != null and smat.emission.is_equal_approx(srest)
	if not s_restored:
		detail += "sinkhole(not-restored) "
	ok = ok and s_drained and s_restored
	sinkhole.queue_free()
	await process_frame
	_t.check("while open the opened part glows cream and secondary seams dim", ok, detail)


func _miniboss() -> void:
	var terrain = _game.ctx.terrain
	var anchor: Vector3 = terrain.spawn_point(1)
	var ahead: Vector3 = anchor + terrain.entry_heading(1) * 14.0
	var at: Vector3 = terrain.drop_point(ahead.x, ahead.z, Miniboss.HALF_HEIGHT + 0.2)
	var mini = _game.ctx.spawner.spawn_enemy("miniboss", at)
	var socket := mini.find_child("CoreDischarge", true, false) as MultiMeshInstance3D
	var core := mini.find_child("MinibossCore", true, false) as MeshInstance3D
	var cue := socket.material_override as ShaderMaterial
	var wound := false
	var opened := false
	for i in 6 * Engine.physics_ticks_per_second:
		_game.player.reset_to(anchor)
		await physics_frame
		if T.plant_active("--plant-muted-slam"):
			socket.hide()
		if socket.visible and mini.telegraph() != null and cue.get_shader_parameter("beat") == Discharge.Beat.WIND:
			wound = wound or float(cue.get_shader_parameter("progress")) > 0.65
		if mini.is_weak():
			opened = socket.visible and cue.get_shader_parameter("beat") == Discharge.Beat.OPEN \
				and socket.global_position.is_equal_approx(core.global_position)
			break
	_t.check("the miniboss draws in its slam and shows the weak window on landing", wound and opened)


func _camera_clearance(mod) -> void:
	var hoists := mod.get_node("ArenaWakingDress/ShaftVents/Hoists") as MeshInstance3D
	if T.plant_active("--plant-close-works"):
		hoists.scale = Vector3.ONE * 0.85
	var required: float = ChaseCamera.PROFILES["boss"]["arm"] + 2.0
	var nearest := INF
	var origin: Vector3 = mod.arena_center()
	for v: Vector3 in hoists.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := hoists.global_transform * v - origin
		var beyond_bank: float = Vector2(at.x, at.z).length() - mod.PAD_RADIUS
		var above_bank: float = at.y - mod.BANK_RISE
		nearest = minf(nearest, maxf(beyond_bank, above_bank))
	_t.check("the hanging machinery clears the full boss camera arm",
		is_finite(nearest) and nearest > required, "nearest %.2f m, need >%.2f m" % [nearest, required])


# The floor is the boss here: its drum, its marks and its leaves say what is coming.
func _waking(mod) -> void:
	var f = mod.floors
	var pieces := mod.get_node("ArenaWakingDress/ShaftVents/FallingPlates") as MeshInstance3D
	var original_y: float = mod.ground_height_at(mod.arena_center())
	var intact := not pieces.visible
	var leaf := f.sector(f.hump) as int
	var view: Node3D = mod.find_children("*", "Node3D", true, false).filter(func(n): return "leaves" in n)[0]
	var row: Dictionary = view.leaves[1][leaf]
	var plain: bool = view.ring_lit(leaf)
	var wound := false
	var full := false
	var gone := false
	# The first attack waits until the player has met it, nine seconds at the most.
	for i in 14 * Engine.physics_ticks_per_second:
		var was: float = f.bite_left
		await physics_frame
		var mark = mod.blow()
		if mark != null and f.bite_left > 0.0:
			wound = wound or (mark.warn_fraction() > 0.7 and mark.centre.distance_to(mod.arena_center() + f.hump) < 30.0)
		if was > 0.0 and f.bite_left <= 0.0:
			full = mark != null and mark.warn_fraction() >= 1.0 and mark.is_live() and f.bite_rise > 0.9
			if T.plant_active("--plant-dry-bite"):
				full = false
			for tick in ceili(0.2 * Engine.physics_ticks_per_second):
				await physics_frame
			gone = mod.blow() == null
			break
	_t.check("the first bite fills its mark, strikes when it is full and clears the floor", wound and full and gone)
	f.leaves[posmod(leaf + 3, f.LEAVES)] = f.TORN
	f.leaves[leaf] = f.CRACK
	f.hump = f.target(leaf)
	await physics_frame
	await physics_frame
	if T.plant_active("--plant-closed-jaws"):
		row.jaws.hide()
	_t.check("a leaf that can go opens its jaws and lights its ring", f.ready(leaf) and row.jaws.visible and view.ring_lit(leaf) and not plain)
	var at: Vector3 = mod.arena_center() + f.target(leaf)
	at.y = original_y
	mod.ctx.player.reset_to(at + Vector3.UP, Vector3.ZERO)
	mod.ctx.events.slammed.emit(at, 1.0, 1.0)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if mod.phase == 2:
			break
	if T.plant_active("--plant-cracked-below"):
		f.leaves[0] = f.CRACK
	_t.check("the broken deck goes and the next one arrives whole",
		not mod.floor_bodies().has(1) and mod.floor_bodies().has(2) and f.leaves.all(func(state): return state == f.WHOLE))
	var falling := pieces.visible and is_equal_approx(pieces.global_position.y, original_y)
	var calm := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	await physics_frame
	var hidden := not pieces.visible
	MotionPrefs.reduced_motion = calm
	for i in ceili(1.2 * Engine.physics_ticks_per_second):
		await physics_frame
	if T.plant_active("--plant-stuck-debris"):
		pieces.show()
	_t.check("only the removed deck sheds plates and reduced motion hides them", intact and falling and hidden and not pieces.visible)


func _mind(mod) -> void:
	var halo := mod.find_child("MindPhaseCrown", true, false) as Node3D
	var dial := mod.find_child("ForemanDial", true, false) as MeshInstance3D
	var face := dial.material_override as ShaderMaterial
	var loaded := false
	var recoiled := false
	var centered := true
	var rose := false
	var struck := false
	# The first attack waits until the player has met it, nine seconds at the most.
	for i in 16 * Engine.physics_ticks_per_second:
		await physics_frame
		if mod.attacks.is_empty() or mod.attacks.front().hazards.is_empty():
			continue
		var h = mod.attacks.front().hazards.front()
		if T.plant_active("--plant-stuck-halo"):
			halo.position.y = 0.0
		if T.plant_active("--plant-still-dial"):
			face.set_shader_parameter("stroke", Vector4.ZERO)
		if T.plant_active("--plant-orbiting-clock"):
			dial.position.x = 3.0
		var offset: Vector3 = dial.global_position - mod.warden.global_position
		centered = centered and Vector2(offset.x, offset.z).length() < 0.01
		var clock: Vector4 = face.get_shader_parameter("stroke")
		if not h.is_live():
			rose = rose or (halo.position.y > 0.55 and h.warn_fraction() > 0.7)
			loaded = loaded or (clock.x > 0.75 and dial.visible and absf(dial.global_position.y - mod.warden.family_point_at().y) < 0.1)
		else:
			struck = h.has_node("AttackRupture") and halo.position.y < -0.35
			recoiled = clock.y > 0.85 and clock.x < 0.1
			break
	_t.check("the Mind draws its halo up and snaps it down on the live lane", rose and struck)
	_t.check("the Foreman winds the dial at lens height and releases it on impact", loaded and recoiled)
	_t.check("the Foreman dial stays on the mast as the active socket moves", centered)
	var socket := mod.warden.find_child("CoreDischarge", true, false) as MultiMeshInstance3D
	mod.warden.apply_posture_hit({"gain": 100.0})
	await physics_frame
	if T.plant_active("--plant-family-point") and socket != null:
		socket.global_position = mod.warden.family_point_at()
	var dist_m: float = socket.global_position.distance_to(mod.strike_point()) if socket != null else INF
	_t.check("the last boss places its open light on strike_point", socket != null and socket.visible and dist_m < 0.5,
		"dist %.2f m" % dist_m)
	var beacon := mod.warden.find_child("OpenBeacon", true, false) as MeshInstance3D
	var ring := mod.warden.find_child("OpenBeaconRing", true, false) as MeshInstance3D
	var no_colliders := (beacon == null or beacon.find_children("*", "CollisionObject3D", true, false).is_empty()) \
		and (ring == null or ring.find_children("*", "CollisionObject3D", true, false).is_empty())
	var open_vis := beacon != null and beacon.visible and ring != null and ring.visible \
		and beacon.material_override is ShaderMaterial and (beacon.material_override as ShaderMaterial).shader == OpenBeaconShader
	var b_ref: WeakRef = weakref(beacon) if beacon != null else null
	var r_ref: WeakRef = weakref(ring) if ring != null else null
	mod.warden.posture_model().step(mod.warden.stagger_left() + 0.1)
	for _i in 4:
		await process_frame
	var shut_hidden := beacon != null and not beacon.visible and ring != null and not ring.visible
	mod.warden.queue_free()
	for _i in 4:
		await process_frame
	var freed_ok := b_ref != null and b_ref.get_ref() == null and r_ref != null and r_ref.get_ref() == null
	_t.check("OpenBeacon and OpenBeaconRing hide when closed, have no colliders, and free with the boss",
		open_vis and no_colliders and shut_hidden and freed_ok,
		"open=%s nocoll=%s shut=%s freed=%s" % [open_vis, no_colliders, shut_hidden, freed_ok])
