extends Node3D

const Activities := preload("res://src/world/activities.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const DamageFamilies := preload("res://src/combat/damage_families.gd")
const Palette := preload("res://src/core/palette.gd")
# The knock wheel, as OXIDE in tools/blender/overtime_props.py. Rust brown: red is kept for what hurts.
const OLD_IRON := Color("8a5a3c")
const LoopTally := preload("res://src/core/loop_tally.gd")
const WaveCross := preload("res://src/world/wave_cross.gd")
const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SluiceWheel := preload("res://src/world/sluice_wheel.gd")
const EventDirector := preload("res://src/world/event_director.gd")

const BELL_GLB := "res://assets/models/world_one/overtime_bell.glb"
const POT_GLB := "res://assets/models/world_one/overtime_pot.glb"
const SLUICE_GLB := "res://assets/models/world_one/overtime_sluice_wheel.glb"
const GUIDE_ARC_SEGS := 20
const BELL_SWING_DECAY := 3.4
const BELL_SWING_FREQ := 11.0
const POT_POP_DECAY := 5.5
const WHEEL_SPIN_WARN := 1.4
const WHEEL_SPIN_FLOOD := 5.2


const MAX_RINGS := 3
const PROP_SIDE_M := 9.0
const SLUICE_UP_M := 14.0
const TOUCH_M := 2.9
const TOUCH_GAP_S := 0.8
const SLUICE_WARN_S := 4.0
const FLOOD_S := [2.0, 3.0, 5.0, 7.0]
const FLOOD_CARRY := 1.4
const FLOOD_ACCEL := 4.0
const FLOOD_KNOCK := 9.0
const FLOOD_KNOCK_GAP_S := 0.25
const WET_S := 8.0
const ARC_JUMP_M := 8.0
const ARC_JUMP_SHARE := 0.6
const ELITE_KIND := "plated_brute"
const WORLD_ELITES := {
	1: "plated_brute",
	2: "pit_jaw",
	3: "ballast_heavy",
}
const OVERTIME_SEQ := 910000
const WAVE_CROSS_HOLD_S := 1.5
const WATER_ALPHA := 0.45
const WARN_ALPHA := 0.15
const ACTIVE_STATES := ["offered"]
const ACTIVE_SLUICE_STATES := ["warning", "flooding"]

var ctx
var state := ""
var rings := 0
var centre := Vector3.ZERO
var radius := 26.0
var flow_dir := Vector3.FORWARD
var sluice := ""
var sluice_left := 0.0
var flood_left := 0.0
var cashed := false
var _row := {}
var _facing := 0.0
var _touched := {}
var _clock := 0.0
var _knock_wait := 0.0
var _crew: Array = []
var _soaked: Array = []
var _conducting := false
var _props: Node3D
var _bell: Node3D
var _bell_head: Node3D
var _pot: MeshInstance3D
var _pot_post: Node3D
var _pot_glow: MeshInstance3D
var _pot_glow_mat: StandardMaterial3D
var _wheel: Node3D
var _wheel_spin_node: Node3D
var _water: MeshInstance3D
var _water_mat: StandardMaterial3D
var _water_rim: MeshInstance3D
var _water_rim_mat: StandardMaterial3D
var _pot_next: MeshInstance3D
var _bands: Array[MeshInstance3D] = []
var _tier_rings: Array[MeshInstance3D] = []
var _tier_ring_mats: Array[StandardMaterial3D] = []
var _guide_arc: MeshInstance3D
var _bell_prompt: Label3D
var _pot_prompt: Label3D
var _bell_swing := 0.0
var _bell_swing_t := 0.0
var _pot_pop := 0.0
var _mesh_cache := {}

signal changed(state: String, rings: int)


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Overtime"
	ctx.events.enemy_struck.connect(_on_enemy_struck)
	set_physics_process(false)


func enabled() -> bool:
	return ctx != null and ctx.player != null and ctx.player.get("tuning") != null \
		and ctx.player.tuning.option("overtime") == "on"


func offer(at: Vector3, facing: float, lock: Dictionary) -> void:
	clear()
	_row = lock.get("overtime", {}).duplicate()
	if _row.is_empty() or not enabled():
		return
	_row["waves"] = lock.get("waves", [])
	centre = at
	_facing = facing
	radius = float(lock.get("radius_m", 26.0))
	var flow: Array = _row.get("flow", [])
	flow_dir = Vector3(float(flow[0]), 0.0, float(flow[2])).normalized() if flow.size() == 3 \
		else Vector3(cos(facing), 0.0, sin(facing))
	state = "offered"
	rings = 0
	sluice = "ready"
	set_physics_process(true)
	_build_props()
	ctx.events.world_fact.emit("overtime_offered", _bell.global_position)
	changed.emit(state, rings)


func clear() -> void:
	state = ""
	rings = 0
	sluice = ""
	sluice_left = 0.0
	flood_left = 0.0
	cashed = false
	_touched.clear()
	_crew.clear()
	_soaked.clear()
	if _props != null:
		_props.queue_free()
	_props = null
	_bell = null
	_bell_head = null
	_pot = null
	_pot_post = null
	_pot_glow = null
	_pot_glow_mat = null
	_wheel = null
	_wheel_spin_node = null
	_water = null
	_water_mat = null
	_water_rim = null
	_water_rim_mat = null
	_pot_next = null
	_guide_arc = null
	_bell_prompt = null
	_pot_prompt = null
	_bell_swing = 0.0
	_bell_swing_t = 0.0
	_pot_pop = 0.0
	_bands.clear()
	_tier_rings.clear()
	_tier_ring_mats.clear()
	set_physics_process(false)


static func pot_for(count: int) -> Dictionary:
	return {"panels": 1 if count >= 1 else 0, "rares": (1 if count >= 2 else 0) + (1 if count >= 3 else 0),
		"cores": 1 if count >= 3 else 0}


func ring() -> bool:
	if state != "offered" or rings >= MAX_RINGS:
		return false
	rings += 1
	_bell_swing = 0.55
	_bell_swing_t = 0.0
	_pot_pop = 0.42
	LoopTally.note(ctx.run, "overtime")
	ctx.events.world_fact.emit("overtime_rung", _bell.global_position)
	_land_wave()
	_dress_pot()
	changed.emit(state, rings)
	return true


func cash() -> bool:
	if state != "offered" or rings <= 0:
		return false
	state = "spent"
	cashed = true
	if ctx.get("build") != null and ctx.build.has_method("overtime_paid"):
		ctx.build.overtime_paid(_pot.global_position, rings)
	ctx.events.world_fact.emit("overtime_paid", _pot.global_position)
	if _pot != null:
		_pot.visible = false
	if _pot_next != null:
		_pot_next.visible = false
	_dress_pot()
	changed.emit(state, rings)
	return true


func open_sluice() -> bool:
	if sluice != "ready" or _wheel == null:
		return false
	sluice = "warning"
	sluice_left = SLUICE_WARN_S
	ctx.events.world_fact.emit("sluice_warning", _wheel.global_position)
	_show_water(true)
	return true


func prop_at(id: String) -> Vector3:
	var node: Node3D = {"bell": _bell, "pot": _pot, "sluice": _wheel}.get(id)
	return node.global_position if _props != null and node != null and is_instance_valid(node) else Vector3.INF


func water_shown() -> String:
	if _water == null or not _water.visible:
		return ""
	return "flooding" if sluice == "flooding" else "warning"


func crew_alive() -> Array:
	return _crew.filter(_alive)


func is_active() -> bool:
	return state in ACTIVE_STATES or sluice in ACTIVE_SLUICE_STATES or not crew_alive().is_empty()


func _physics_process(delta: float) -> void:
	if state == "" or ctx == null or ctx.player == null:
		return
	_clock += delta
	_step_touches()
	_step_sluice(delta)
	_animate_props(delta)


func _step_touches() -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var speed: float = ctx.player.planar_velocity().length()
	if speed < Activities.RAM_MIN_PER_CRUISE * float(ctx.player.tuning.tier_cruise()):
		return
	for prop in [_bell, _pot, _wheel]:
		if prop == null or not prop.visible or _flat(ball, prop.global_position) > TOUCH_M:
			continue
		if _clock - float(_touched.get(prop.name, -INF)) < TOUCH_GAP_S:
			continue
		_touched[prop.name] = _clock
		if prop == _bell:
			ring()
		elif prop == _pot:
			cash()
		else:
			open_sluice()


func _step_sluice(delta: float) -> void:
	match sluice:
		"warning":
			sluice_left -= delta
			if sluice_left <= 0.0:
				sluice = "flooding"
				flood_left = float(FLOOD_S[clampi(rings, 0, FLOOD_S.size() - 1)])
				_knock_wait = 0.0
				ctx.events.world_fact.emit("sluice_open", centre)
				_show_water(true)
		"flooding":
			flood_left -= delta
			_carry(delta)
			if flood_left <= 0.0:
				sluice = "spent"
				_show_water(false)


func _carry(delta: float) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	if _flat(ball, centre) <= radius:
		var along: float = ctx.player.planar_velocity().dot(flow_dir)
		var want: float = FLOOD_CARRY * float(ctx.player.tuning.tier_cruise())
		if along < want:
			ctx.player.add_external_accel(EventDirector.never_brake(flow_dir * (want - along) * FLOOD_ACCEL, ctx.player.planar_velocity()))
	_knock_wait -= delta
	if _knock_wait > 0.0:
		return
	_knock_wait = FLOOD_KNOCK_GAP_S
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not _alive(enemy) or _flat(enemy.global_position, centre) > radius:
			continue
		enemy.knock(flow_dir, FLOOD_KNOCK)
		if enemy.has_method("soak"):
			enemy.soak(WET_S)
			if not _soaked.any(func(ref: WeakRef): return ref.get_ref() == enemy):
				_soaked.append(weakref(enemy))


func _on_enemy_struck(enemy: Node3D, kind: String, force: float) -> void:
	if _conducting or state == "" or DamageFamilies.family(kind) != DamageFamilies.ARC:
		return
	if not is_instance_valid(enemy) or not enemy.has_method("wet") or not enemy.wet():
		return
	var targets: Array = []
	for ref in _soaked:
		var other = ref.get_ref()
		if other != enemy and _alive(other) and other.wet() and other.global_position.distance_to(enemy.global_position) <= ARC_JUMP_M:
			targets.append(other)
	if targets.is_empty():
		return
	_conducting = true
	for other in targets:
		ctx.spawner.strike(other, kind, force * ARC_JUMP_SHARE)
	_conducting = false


# Lands an overtime crew now, from a lock row, around a point.
func call_wave(row: Dictionary, at: Vector3) -> void:
	var kept := _row
	_row = row
	centre = at
	_land_wave()
	_row = kept


func _land_wave() -> void:
	if not ctx.can_spawn():
		return
	var waves: Array = _row_waves()
	var kinds: Array = (waves[waves.size() - 1] as Array).duplicate() if not waves.is_empty() else []
	var world := 1
	if ctx != null and ctx.get("stages") != null and ctx.get("terrain") != null:
		world = int(ctx.stages.world_of(int(ctx.terrain.stage)))
	kinds.append(elite_kind_for(_row, world))
	var crew := PackMuster.form(kinds, world, int(ctx.run.stage))
	var ball: Vector3 = ctx.player.ball_position()
	var away := atan2(centre.z - ball.z, centre.x - ball.x)
	var drops: Array[Vector3] = []
	for i in crew.size():
		var a := away + (float(i) - (crew.size() - 1) * 0.5) * 0.5
		var spot := centre + Vector3(cos(a), 0.0, sin(a)) * radius * 0.6
		drops.append(ctx.terrain.drop_point(spot.x, spot.z, 2.4))
		var enemy = PackMuster.send(ctx.spawner, crew[i], drops[i])
		if enemy is Node3D:
			enemy.set_meta("pack_seq", OVERTIME_SEQ + rings)
			enemy.set_meta("yard_crew", true)
			_crew.append(enemy)
			enemy.died.connect(func(_at, _scrap): _crew.erase(enemy), CONNECT_ONE_SHOT)
	WaveCross.mark(self, drops, 0.0, WAVE_CROSS_HOLD_S)
	ctx.events.world_fact.emit("arena_wave", centre)


func _row_waves() -> Array:
	return _row.get("waves", [])


static func elite_kind_for(row: Dictionary, world := 1) -> String:
	var explicit := String(row.get("elite", ""))
	if explicit != "":
		return explicit
	return String(WORLD_ELITES.get(world, ELITE_KIND))


func _alive(enemy) -> bool:
	return enemy != null and is_instance_valid(enemy) and not (enemy.has_method("is_dead") and enemy.is_dead())


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _build_props() -> void:
	_props = Node3D.new()
	_props.name = "OvertimeProps"
	add_child(_props)
	var side := Vector3(cos(_facing + PI * 0.5), 0.0, sin(_facing + PI * 0.5))
	var iron_mat := CraftMeshes.weathered_material(Palette.CHARCOAL.lerp(Palette.STEEL, 0.28), 0.68, 0.55, 0.0, "ot_iron", true)
	var brass_mat := CraftMeshes.weathered_material(Palette.BRASS, 0.32, 0.84, FlashGuard.emit(0.32), "ot_brass", true)
	var oxide_mat := CraftMeshes.weathered_material(OLD_IRON, 0.48, 0.24, FlashGuard.emit(0.18), "ot_oxide", true)
	var steel_mat := CraftMeshes.weathered_material(Palette.STEEL.lerp(Palette.SAND, 0.18), 0.48, 0.45, 0.0, "ot_steel", true)

	_bell = Node3D.new()
	_bell.name = "Bell"
	_props.add_child(_bell)
	_bell.global_position = ctx.terrain.drop_point((centre + side * PROP_SIDE_M).x, (centre + side * PROP_SIDE_M).z, 0.0)
	_bell.add_child(_ao_pad(1.55))
	var bell_glb := _try_glb(BELL_GLB)
	if bell_glb != null:
		_bell.add_child(bell_glb)
		var sub_bell := bell_glb.find_child("Bell", true, false) as Node3D
		_bell_head = sub_bell if sub_bell != null else bell_glb
	else:
		var b_post := MeshInstance3D.new()
		b_post.mesh = _bell_stand_mesh()
		b_post.material_override = iron_mat
		_bell.add_child(b_post)
		_bell_head = Node3D.new()
		_bell_head.position = Vector3(0.0, 4.15, 0.0)
		_bell.add_child(_bell_head)
		var dome := MeshInstance3D.new()
		dome.mesh = _bell_dome_mesh()
		dome.material_override = brass_mat
		dome.position = Vector3(0.0, -0.55, 0.0)
		_bell_head.add_child(dome)
		var clapper := MeshInstance3D.new()
		clapper.mesh = _clapper_mesh()
		clapper.material_override = steel_mat
		clapper.position = Vector3(0.0, -1.25, 0.0)
		_bell_head.add_child(clapper)
	for i in MAX_RINGS:
		var band := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.34
		torus.outer_radius = 0.44
		band.mesh = torus
		var b_mat := Palette.solid(Palette.BRASS, FlashGuard.emit(0.95))
		b_mat.roughness = 0.30
		b_mat.metallic = 0.78
		band.material_override = b_mat
		band.position = Vector3.UP * (0.78 + 0.42 * i)
		_bell.add_child(band)
		_bands.append(band)
	_bell_prompt = _prompt(_bell, Vector3(0.0, 5.15, 0.0), "BELL 0/3", Palette.BRASS)

	_pot_post = Node3D.new()
	_pot_post.name = "PotPost"
	_props.add_child(_pot_post)
	_pot_post.global_position = ctx.terrain.drop_point((centre - side * PROP_SIDE_M).x, (centre - side * PROP_SIDE_M).z, 0.0)
	_pot_post.add_child(_ao_pad(1.65))
	var pot_glb := _try_glb(POT_GLB)
	var pot_net := _pot_basket_mesh()
	if pot_glb != null:
		_pot_post.add_child(pot_glb)
		var sub_pot := pot_glb.find_child("Pot", true, false) as MeshInstance3D
		if sub_pot != null:
			_pot = sub_pot
			_pot.name = "Pot"
		else:
			_pot = MeshInstance3D.new()
			_pot.name = "Pot"
			_pot.mesh = pot_net
			_pot.position = Vector3.UP * 3.1
			_pot.visible = false
			_pot_post.add_child(_pot)
	else:
		var stand := MeshInstance3D.new()
		stand.mesh = _pot_stand_mesh()
		stand.material_override = iron_mat
		_pot_post.add_child(stand)
		_pot = MeshInstance3D.new()
		_pot.name = "Pot"
		_pot.mesh = pot_net
		_pot.material_override = CraftMeshes.weathered_material(Palette.SAND.lerp(Palette.BRASS, 0.45), 0.36, 0.65, FlashGuard.emit(0.55), "ot_pot", true)
		_pot.position = Vector3.UP * 3.1
		_pot_post.add_child(_pot)
	_pot_glow = MeshInstance3D.new()
	_pot_glow.mesh = _cached_mesh("ot_pot_glow", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.52, 0.62, 0.24, 12, 0.03, 0.6))
	_pot_glow_mat = Palette.solid(Palette.AMBER, FlashGuard.emit(1.2))
	_pot_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pot_glow_mat.albedo_color.a = 0.72
	_pot_glow.material_override = _pot_glow_mat
	_pot_glow.position = Vector3.UP * 3.85
	_pot_post.add_child(_pot_glow)
	_pot_next = MeshInstance3D.new()
	_pot_next.mesh = pot_net
	var ghost := Palette.unshaded(Color(Palette.BRASS, 0.16))
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pot_next.material_override = ghost
	_pot_next.position = _pot.position
	_pot_post.add_child(_pot_next)
	_pot_prompt = _prompt(_pot_post, Vector3(0.0, 5.05, 0.0), "POT · RING", Palette.LEDGER_CREAM)

	_wheel = Node3D.new()
	_wheel.name = "Sluice"
	_props.add_child(_wheel)
	_wheel.global_position = ctx.terrain.drop_point((centre - flow_dir * SLUICE_UP_M).x, (centre - flow_dir * SLUICE_UP_M).z, 0.0)
	if flow_dir.length_squared() > 0.01:
		_wheel.global_basis = Basis.looking_at(flow_dir, Vector3.UP)
	_wheel.add_child(_ao_pad(1.45))
	var wheel_glb := _try_glb(SLUICE_GLB)
	if wheel_glb != null:
		_wheel.add_child(wheel_glb)
		_wheel_spin_node = SluiceWheel.take_off(wheel_glb.find_child("Wheel", true, false) as MeshInstance3D)
	else:
		var w_stand := MeshInstance3D.new()
		w_stand.mesh = _sluice_stand_mesh()
		w_stand.material_override = iron_mat
		_wheel.add_child(w_stand)
		_wheel_spin_node = Node3D.new()
		_wheel_spin_node.position = Vector3(0.0, 3.0, 0.35)
		_wheel.add_child(_wheel_spin_node)
		var wheel := MeshInstance3D.new()
		wheel.mesh = _sluice_wheel_mesh()
		wheel.material_override = oxide_mat
		_wheel_spin_node.add_child(wheel)
		var hub := MeshInstance3D.new()
		hub.mesh = _cached_mesh("ot_wheel_hub", func(st: SurfaceTool):
			CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.28, 0.24, 0.32, 8, 0.04, 0.6, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)))
		hub.material_override = brass_mat
		_wheel_spin_node.add_child(hub)
	_prompt(_wheel, Vector3(0.0, 4.75, 0.0), "SLUICE", Palette.LEDGER_CREAM)

	_build_floor_signifiers()

	_water = MeshInstance3D.new()
	_water.name = "SluiceWater"
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.08
	_water.mesh = disc
	_water_mat = Palette.unshaded(Color(Palette.water_tone(), WATER_ALPHA))
	_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water.material_override = _water_mat
	_water.position = Vector3(centre.x, ctx.terrain.height(centre.x, centre.z) + 0.55, centre.z)
	_water.visible = false
	_props.add_child(_water)
	_water_rim = MeshInstance3D.new()
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = radius - 0.55
	rim_mesh.outer_radius = radius + 0.15
	_water_rim.mesh = rim_mesh
	_water_rim_mat = Palette.unshaded(Color(Color.WHITE, 0.65))
	_water_rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water_rim.material_override = _water_rim_mat
	_water_rim.position = _water.position + Vector3.UP * 0.06
	_water_rim.visible = false
	_props.add_child(_water_rim)
	_dress_pot()


func _build_floor_signifiers() -> void:
	var yard_y: float = float(ctx.terrain.height(centre.x, centre.z)) + 0.18
	for i in MAX_RINGS:
		var r := 6.0 + float(i) * 3.1
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = r - 0.16
		ring_mesh.outer_radius = r + 0.16
		var ring := MeshInstance3D.new()
		ring.name = "OvertimeRing%d" % (i + 1)
		ring.mesh = ring_mesh
		var rmat := Palette.solid(Palette.BRASS, FlashGuard.emit(0.5))
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color.a = 0.22
		ring.material_override = rmat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(centre.x, yard_y, centre.z)
		_props.add_child(ring)
		_tier_rings.append(ring)
		_tier_ring_mats.append(rmat)
	if _bell != null and _pot_post != null:
		var a := _bell.global_position
		var b := _pot_post.global_position
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in GUIDE_ARC_SEGS:
			var t0 := float(k) / float(GUIDE_ARC_SEGS)
			var t1 := float(k + 1) / float(GUIDE_ARC_SEGS)
			var p0 := a.lerp(b, t0) + Vector3.FORWARD * 0.0
			var p1 := a.lerp(b, t1)
			p0.y = ctx.terrain.height(p0.x, p0.z) + 0.26 + sin(t0 * PI) * 0.12
			p1.y = ctx.terrain.height(p1.x, p1.z) + 0.26 + sin(t1 * PI) * 0.12
			var seg_dir := (p1 - p0)
			if seg_dir.length_squared() < 0.0001:
				continue
			var side := seg_dir.cross(Vector3.UP).normalized() * 0.22
			st.set_normal(Vector3.UP)
			st.add_vertex(p0 - side)
			st.add_vertex(p0 + side)
			st.add_vertex(p1 + side)
			st.add_vertex(p0 - side)
			st.add_vertex(p1 + side)
			st.add_vertex(p1 - side)
		_guide_arc = MeshInstance3D.new()
		_guide_arc.name = "BellPotGuide"
		_guide_arc.mesh = st.commit()
		var gmat := Palette.solid(Palette.BRASS, FlashGuard.emit(0.95))
		gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gmat.albedo_color.a = 0.52
		gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_guide_arc.material_override = gmat
		_guide_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_props.add_child(_guide_arc)


func _ao_pad(rad: float) -> MeshInstance3D:
	var pad := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = rad
	disc.bottom_radius = rad
	disc.height = 0.05
	pad.mesh = disc
	var mat := Palette.unshaded(Color(0.05, 0.04, 0.04, 0.42))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad.material_override = mat
	pad.position = Vector3.UP * 0.04
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pad


func _prompt(parent: Node3D, offset: Vector3, words: String, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.shaded = false
	label.no_depth_test = true
	label.font_size = 42
	label.outline_size = 14
	label.pixel_size = 0.0085
	label.modulate = tint
	label.outline_modulate = Color(0.06, 0.05, 0.05, 0.96)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = offset
	parent.add_child(label)
	return label


func _try_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene = load(path)
	if scene is PackedScene:
		var inst = (scene as PackedScene).instantiate()
		if inst is Node3D:
			_enable_vc_albedo(inst)
			return inst
	return null


func _enable_vc_albedo(root_node: Node3D) -> void:
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not (mi.mesh is ArrayMesh):
			continue
		var am := mi.mesh as ArrayMesh
		for s in am.get_surface_count():
			if (am.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) == 0:
				continue
			var active := mi.get_active_material(s)
			if active is StandardMaterial3D and not (active as StandardMaterial3D).vertex_color_use_as_albedo:
				var copy := (active as StandardMaterial3D).duplicate() as StandardMaterial3D
				copy.vertex_color_use_as_albedo = true
				mi.set_surface_override_material(s, copy)


func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


func _bell_stand_mesh() -> ArrayMesh:
	return _cached_mesh("ot_bell_stand", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.18, 0.0), Vector3(1.32, 0.36, 1.32), 0.06, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.46, 0.0), Vector3(0.92, 0.24, 0.92), 0.04, 0.5)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 2.35, 0.0), 0.28, 0.22, 3.85, 8, 0.04, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 4.35, 0.28), Vector3(0.32, 0.28, 1.15), 0.04, 0.6)
		CraftMeshes.bevel_box(st, Vector3(0.0, 3.88, 0.0), Vector3(0.64, 0.26, 0.64), 0.04, 0.6))


func _bell_dome_mesh() -> ArrayMesh:
	return _cached_mesh("ot_bell_dome", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 1.08, 0.48, 1.32, 12, 0.05, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, -0.58, 0.0), 1.18, 1.08, 0.22, 12, 0.03, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.68, 0.0), 0.44, 0.28, 0.28, 10, 0.03, 0.6))


func _clapper_mesh() -> ArrayMesh:
	return _cached_mesh("ot_clapper", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.24, 0.0), 0.07, 0.07, 0.48, 6, 0.01, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 0.24, 0.22, 0.28, 8, 0.05, 0.6))


func _pot_stand_mesh() -> ArrayMesh:
	return _cached_mesh("ot_pot_stand", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.16, 0.0), Vector3(1.52, 0.32, 1.52), 0.06, 0.5)
		for i in 3:
			var a := TAU * float(i) / 3.0
			var leg_pos := Vector3(cos(a) * 0.58, 1.35, sin(a) * 0.58)
			var xf := Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.22), leg_pos)
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.18, 2.55, 0.22), 0.03, 0.6, xf)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 2.55, 0.0), 0.78, 0.72, 0.24, 12, 0.04, 0.6))


func _pot_basket_mesh() -> ArrayMesh:
	return _cached_mesh("ot_pot_basket", func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 0.58, 0.86, 1.24, 10, 0.05, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.62, 0.0), 0.94, 0.90, 0.22, 10, 0.04, 0.6)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, -0.54, 0.0), 0.66, 0.62, 0.18, 10, 0.03, 0.6))


func _sluice_stand_mesh() -> ArrayMesh:
	return _cached_mesh("ot_sluice_stand", func(st: SurfaceTool):
		CraftMeshes.bevel_box(st, Vector3(0.0, 0.18, 0.0), Vector3(1.24, 0.36, 1.24), 0.06, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 1.65, 0.0), Vector3(0.56, 2.75, 0.56), 0.05, 0.5)
		CraftMeshes.bevel_box(st, Vector3(0.0, 3.0, 0.0), Vector3(0.88, 0.82, 0.66), 0.06, 0.55))


func _sluice_wheel_mesh() -> ArrayMesh:
	return _cached_mesh("ot_sluice_wheel", func(st: SurfaceTool):
		for i in 12:
			var a := TAU * float(i) / 12.0
			var pos := Vector3(cos(a) * 1.05, sin(a) * 1.05, 0.0)
			var xf := Transform3D(Basis(Vector3.BACK, a), pos)
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.24, 0.62, 0.24), 0.035, 0.6, xf)
		for s in 6:
			var a := TAU * float(s) / 6.0
			var pos := Vector3(cos(a) * 0.52, sin(a) * 0.52, 0.0)
			var xf := Transform3D(Basis(Vector3.BACK, a), pos)
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.95, 0.14, 0.14), 0.025, 0.6, xf))


func _animate_props(delta: float) -> void:
	var motion_on := not MotionPrefs.reduced_motion
	if _bell_head != null:
		if motion_on and _bell_swing > 0.002:
			_bell_swing_t += delta
			_bell_swing = maxf(0.0, _bell_swing - delta * BELL_SWING_DECAY * 0.28)
			_bell_head.rotation.z = sin(_bell_swing_t * BELL_SWING_FREQ) * _bell_swing
		else:
			_bell_head.rotation.z = 0.0
	if _pot_pop > 0.0:
		_pot_pop = maxf(0.0, _pot_pop - delta * POT_POP_DECAY)
		if _pot != null and _pot.visible:
			var base_s := 1.0 + 0.42 * rings
			_pot.scale = Vector3.ONE * (base_s + (0.28 * _pot_pop if motion_on else 0.0))
	if _wheel_spin_node != null and motion_on:
		var rate := 0.0
		if sluice == "warning":
			rate = WHEEL_SPIN_WARN
		elif sluice == "flooding":
			rate = WHEEL_SPIN_FLOOD
		if rate > 0.0:
			_wheel_spin_node.rotate_z(delta * rate)
	if _pot_glow_mat != null:
		var pulse := 0.5 + 0.5 * sin(_clock * (2.6 + float(rings) * 1.1)) if motion_on else 0.5
		var base_e := 0.65 + 0.45 * float(rings)
		_pot_glow_mat.emission_energy_multiplier = FlashGuard.spike(base_e, base_e + 0.55 * pulse)


func next_reward() -> String:
	if rings >= MAX_RINGS:
		return ""
	var now := pot_for(rings)
	var after := pot_for(rings + 1)
	var gains := PackedStringArray()
	for key in ["panels", "rares", "cores"]:
		if after[key] > now[key]:
			gains.append("+" + key.trim_suffix("s").to_upper())
	return " ".join(gains)


func _dress_pot() -> void:
	if _pot != null:
		_pot.scale = Vector3.ONE * (1.0 + 0.42 * rings)
	if _pot != null and _pot_post != null:
		var use_glb := _pot.get_parent() != _pot_post
		if _pot_glow != null:
			_pot_glow.visible = rings > 0 and state == "offered" and not use_glb
			_pot_glow.position.y = _pot.position.y + 0.68 * (1.0 + 0.42 * rings)
			_pot_glow.scale = Vector3.ONE * (0.8 + 0.36 * rings)
		if _pot_next != null:
			_pot_next.visible = rings < MAX_RINGS and state == "offered" and not use_glb
			_pot_next.position = _pot.position
			_pot_next.scale = Vector3.ONE * (1.0 + 0.42 * (rings + 1))
	for i in _bands.size():
		_bands[i].visible = i < MAX_RINGS - rings
	for i in _tier_ring_mats.size():
		var lit := i < rings
		_tier_rings[i].visible = state == "offered"
		var mat := _tier_ring_mats[i]
		mat.albedo_color = Color(Palette.BRASS if lit else Palette.STEEL, 0.72 if lit else 0.16)
		mat.emission = Palette.AMBER if lit else Palette.STEEL
		mat.emission_energy_multiplier = FlashGuard.emit(1.65 if lit else 0.12)
	if _guide_arc != null:
		_guide_arc.visible = state == "offered"
	if _pot_prompt != null:
		_pot_prompt.visible = state == "offered"
		var detail := "POT · RING"
		if rings == 1:
			detail = "POT · 1 PANEL"
		elif rings == 2:
			detail = "POT · 1 RARE"
		elif rings >= 3:
			detail = "POT · 2 RARE+CORE"
		_pot_prompt.text = detail
		_pot_prompt.position.y = 4.95 + float(rings) * 0.75
		_pot_prompt.modulate = Palette.SODIUM if rings >= 3 else (Palette.BRASS if rings > 0 else Palette.LEDGER_CREAM)
	if _bell_prompt != null:
		_bell_prompt.visible = state == "offered"
		_bell_prompt.text = "BELL MAX" if rings >= MAX_RINGS else "BELL %d/%d · %s" % [rings, MAX_RINGS, next_reward()]


func _show_water(on: bool) -> void:
	if _water == null:
		return
	_water.visible = on
	_water_mat.albedo_color.a = WATER_ALPHA if sluice == "flooding" else WARN_ALPHA
	if _water_rim != null:
		_water_rim.visible = on
		_water_rim_mat.albedo_color.a = 0.75 if sluice == "flooding" else 0.35
