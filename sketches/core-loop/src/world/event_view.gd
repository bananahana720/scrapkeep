extends Node3D

const SimClock := preload("res://src/core/sim_clock.gd")
const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ArrivalGates := preload("res://src/world/arrival_gates.gd")
const HordeMast := preload("res://src/world/horde_mast.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")


const BEAM_HEIGHT := 70.0
const GATE_RADIUS := 6.0
const MAST_BEHIND_M := 4.0
const FOG_COLOR := Color("c8a878")
const PILLAR_ALPHA := 0.45
const PILLAR_FADE := Vector2(4.0, 20.0)
const RELAY_MAST := "res://assets/models/world_one/relay_mast.glb"
const VAULT_PROMPT_REACH := 60.0

var director
var terrain
var player

var _vault_pillar: MeshInstance3D
var _vault_anchor: Node3D
var _vault_seal: SalvageSignal
var vault_prompt
var _arrival_gates: ArrivalGates
var _horde_mast: HordeMast

var _offer_nodes: Array[Dictionary] = []
var _dust_wall: Node3D
var _dust_materials: Array[ShaderMaterial] = []
var _surge_materials: Array[ShaderMaterial] = []
var _base_fog := 0.0009
var _base_fog_color := Color.WHITE
var _last_motion_val := -1.0


static func reset_for_tests() -> void:
	CraftPropMeshes.reset_for_tests()


func setup(terrain_ref, player_ref = null) -> void:
	terrain = terrain_ref
	player = player_ref
	_arrival_gates = ArrivalGates.new()
	add_child(_arrival_gates)
	_vault_pillar = _pillar(Palette.AMBER)
	_vault_pillar.visible = false
	add_child(_vault_pillar)
	_vault_anchor = Node3D.new()
	add_child(_vault_anchor)
	_vault_seal = SalvageSignal.mount(_vault_anchor, Vector3.UP * 2.8, "diamond", 1.2, -3.0)
	_vault_seal.hide()
	vault_prompt = WorldPrompt.new()
	vault_prompt.add_theme_color_override("font_color", Palette.AMBER)
	vault_prompt.attach(_vault_anchor, Vector3.ZERO, VAULT_PROMPT_REACH)
	_vault_anchor.add_child(vault_prompt)
	record_fog()
	_dust_wall = _build_dust_wall()
	_dust_wall.visible = false
	add_child(_dust_wall)


func record_fog() -> void:
	if terrain != null and terrain.environment != null:
		_base_fog = terrain.environment.fog_density
		_base_fog_color = terrain.environment.fog_light_color


func rebuild(director_ref) -> void:
	director = director_ref
	for entry in _offer_nodes:
		entry["root"].queue_free()
	_offer_nodes.clear()
	_surge_materials.clear()
	for offer in director.offers:
		_offer_nodes.append(_build_offer(offer))
	_apply_fog(0.0)


func clear() -> void:
	director = null
	for entry in _offer_nodes:
		entry["root"].queue_free()
	_offer_nodes.clear()
	_surge_materials.clear()
	show_arrivals([])
	if _horde_mast != null:
		_horde_mast.away()
	set_vault(Vector3.ZERO, false)
	if _dust_wall != null:
		_dust_wall.visible = false
	_apply_fog(0.0)


func _build_offer(offer: Dictionary) -> Dictionary:
	var model = offer["model"]
	var root := Node3D.new()
	add_child(root)
	var hazard := EventKinds.color("event_started")
	var ground := _ground(model.ring)
	var shape := String(EventKinds.activity_row(offer["id"]).get("shape", "star"))
	var seal := SalvageSignal.mount(root, ground + Vector3.UP * 4.8, shape, 1.3, ground.y)
	root.hide()

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = model.ring_radius - 0.8
	torus.outer_radius = model.ring_radius
	ring.mesh = torus
	var ring_mat := Palette.solid(hazard, 1.6)
	ring.material_override = ring_mat
	ring.position = ground + Vector3.UP * 0.3
	root.add_child(ring)

	var beam := _pillar(hazard)
	beam.position = ground + Vector3.UP * BEAM_HEIGHT * 0.5
	root.add_child(beam)

	var sign := _label(offer["id"].replace("_", " ").capitalize() + "\nroll in: milestone part + bonus core", hazard)
	sign.position = ground + Vector3.UP * 9.0
	root.add_child(sign)

	var status := _label("", Palette.SAND)
	status.visible = false
	root.add_child(status)

	var entry := {"offer": offer, "root": root, "ring": ring, "ring_mat": ring_mat, "beam": beam,
		"sign": sign, "status": status, "seal": seal, "parts": []}
	match offer["id"]:
		"surge_run":
			_build_surge(entry, model)
		"hold_the_relay":
			_build_relay(entry, model)
		"scrap_stampede":
			_build_hauler(entry)
	return entry


func _build_surge(entry: Dictionary, model) -> void:
	var gates: Array = []
	for i in model.gates.size():
		var g := gate_ring(_ground(model.gates[i]), model.route.tangent(model.gate_distances[i]))
		g.visible = false
		entry["root"].add_child(g)
		gates.append(g)
	entry["gates"] = gates
	var front := _build_storm_front()
	front.visible = false
	entry["root"].add_child(front)
	entry["front"] = front


func _build_storm_front() -> Node3D:
	var front := Node3D.new()
	front.name = "StormFront"
	var base_tone := Palette.VERDIGRIS.lerp(Palette.ARC, 0.45)
	var crest_tone := Palette.ARC.lerp(Palette.SAND, 0.35)
	var layers := [
		{"name": "SurgeCrest", "mesh": _surge_wave_mesh(34.0, 5.2, 2.8, 0.0), "z": 0.0, "y": 0.0,
			"alpha": 0.78, "speed": 1.35, "freq": 2.4, "foam": 0.55},
		{"name": "SurgeRibbonMid", "mesh": _surge_wave_mesh(36.0, 4.4, 2.2, 1.3), "z": 1.8, "y": 0.35,
			"alpha": 0.56, "speed": 1.85, "freq": 3.6, "foam": 0.42},
		{"name": "SurgeRibbonSpray", "mesh": _surge_wave_mesh(38.0, 3.6, 1.6, 2.7), "z": 3.4, "y": 0.75,
			"alpha": 0.36, "speed": 2.35, "freq": 4.8, "foam": 0.30},
	]
	for spec in layers:
		var ribbon := MeshInstance3D.new()
		ribbon.name = spec.name
		ribbon.mesh = spec.mesh
		var mat := _make_surge_material(base_tone, crest_tone, spec.alpha, spec.speed, spec.freq, spec.foam)
		ribbon.material_override = mat
		ribbon.position = Vector3(0.0, spec.y, spec.z)
		front.add_child(ribbon)
		_surge_materials.append(mat)
	return front


func _build_dust_wall() -> Node3D:
	var wall := Node3D.new()
	wall.name = "DustWall"
	_dust_materials.clear()
	var layers := [
		{"name": "DustRibbonFront", "w": 420.0, "h": 62.0, "bow": 18.0, "z": 0.0, "y": 0.0,
			"alpha": 0.44, "speed": 0.32, "seed": 0.0, "tint": FOG_COLOR},
		{"name": "DustRibbonMid", "w": 440.0, "h": 54.0, "bow": 26.0, "z": 12.0, "y": 4.0,
			"alpha": 0.34, "speed": 0.48, "seed": 2.1, "tint": FOG_COLOR.lerp(Palette.SANDSTONE, 0.35)},
		{"name": "DustRibbonHigh", "w": 460.0, "h": 46.0, "bow": 34.0, "z": 24.0, "y": 9.0,
			"alpha": 0.24, "speed": 0.65, "seed": 4.3, "tint": FOG_COLOR.lerp(Palette.SAND, 0.35)},
	]
	for spec in layers:
		var ribbon := MeshInstance3D.new()
		ribbon.name = spec.name
		ribbon.mesh = _dust_ribbon_mesh(spec.w, spec.h, spec.bow, spec.seed)
		var mat := _make_dust_material(spec.tint, spec.alpha, spec.speed, spec.seed)
		ribbon.material_override = mat
		ribbon.position = Vector3(0.0, spec.y, spec.z)
		wall.add_child(ribbon)
		_dust_materials.append(mat)
	return wall


func _build_relay(entry: Dictionary, model) -> void:
	var foot := _ground(model.relay)
	var coil_mat := Palette.solid(Palette.ARC, 0.3)
	entry["coil_mat"] = coil_mat
	if ResourceLoader.exists(RELAY_MAST):
		var dressed := (load(RELAY_MAST) as PackedScene).instantiate() as Node3D
		var glow := dressed.find_child("CoilGlow", true, false) as MeshInstance3D
		if glow != null:
			glow.material_override = coil_mat
			dressed.position = foot
			entry["root"].add_child(dressed)
			return
		dressed.free()
	var relay := build_relay_tower(coil_mat)
	relay.position = foot
	entry["root"].add_child(relay)


static func build_relay_tower(coil_mat: Material) -> Node3D:
	var tower := Node3D.new()
	tower.name = "RelayTower"
	var body := MeshInstance3D.new()
	body.name = "RelayMastStructure"
	body.mesh = _relay_mast_mesh()
	body.material_override = CraftPropMeshes.weathered_material(Palette.COPPER.lerp(Palette.RUST, 0.25), 0.72, 0.36, 0.0, "relay_mast")
	tower.add_child(body)

	var frame := MeshInstance3D.new()
	frame.name = "RelayInsulatorCage"
	frame.mesh = _relay_cage_mesh()
	frame.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.14), 0.66, 0.45, 0.0, "relay_cage")
	tower.add_child(frame)

	var glow := MeshInstance3D.new()
	glow.name = "CoilGlow"
	glow.mesh = _relay_coil_mesh()
	glow.material_override = coil_mat
	glow.position = Vector3(0.0, 16.6, 0.0)
	tower.add_child(glow)
	return tower


func _build_hauler(entry: Dictionary) -> void:
	var hauler := build_hauler_rig()
	hauler.visible = false
	entry["root"].add_child(hauler)
	entry["hauler"] = hauler


static func build_hauler_rig() -> Node3D:
	var hauler := Node3D.new()
	hauler.name = "ScrapHauler"

	var hull := MeshInstance3D.new()
	hull.name = "HaulerHull"
	hull.mesh = _hauler_hull_mesh()
	hull.material_override = CraftPropMeshes.weathered_material(Palette.COPPER.lerp(Palette.RUST, 0.35), 0.72, 0.32, 0.0, "hauler_hull")
	hauler.add_child(hull)

	var chassis := MeshInstance3D.new()
	chassis.name = "HaulerChassis"
	chassis.mesh = _hauler_chassis_mesh()
	chassis.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.12), 0.68, 0.44, 0.0, "hauler_chassis")
	hauler.add_child(chassis)

	var trim := MeshInstance3D.new()
	trim.name = "HaulerTrim"
	trim.mesh = _hauler_trim_mesh()
	trim.material_override = CraftPropMeshes.weathered_material(Palette.BRASS, 0.54, 0.48, 0.0, "hauler_trim")
	hauler.add_child(trim)

	var lamp_cage := MeshInstance3D.new()
	lamp_cage.name = "HaulerBeaconCage"
	lamp_cage.mesh = _hauler_beacon_cage_mesh()
	lamp_cage.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.16), 0.62, 0.5, 0.0, "hauler_cage")
	lamp_cage.position = Vector3(0.0, 1.8, 0.0)
	hauler.add_child(lamp_cage)

	var lamp := MeshInstance3D.new()
	lamp.name = "HaulerBeaconLens"
	lamp.mesh = _hauler_beacon_lens_mesh()
	lamp.material_override = Palette.solid(Palette.AMBER, 3.0)
	lamp.position = Vector3(0.0, 1.8, 0.0)
	hauler.add_child(lamp)
	return hauler


static func gate_ring(ground: Vector3, along: Vector2) -> MeshInstance3D:
	var g := MeshInstance3D.new()
	g.mesh = CraftPropMeshes.surge_gate_ring(GATE_RADIUS)
	g.material_override = Palette.solid(Palette.SAND, 0.6)
	g.position = ground + Vector3.UP * (GATE_RADIUS - 1.0)
	g.basis = Basis.looking_at(Vector3(along.x, 0.0, along.y), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	return g


static func _pillar(color: Color) -> MeshInstance3D:
	var beam := MeshInstance3D.new()
	beam.mesh = CraftPropMeshes.scrap_beacon_column(0.9, 0.5, BEAM_HEIGHT)
	beam.material_override = Palette.unshaded(Color(color.r, color.g, color.b, PILLAR_ALPHA))
	beam.add_to_group("sky_pillar")
	return beam


func show_arrivals(arrivals: Array) -> void:
	var toward: Vector3 = player.shown_position() if player != null and not arrivals.is_empty() else Vector3.ZERO
	_arrival_gates.present(arrivals, terrain, toward)


## The alarm mast stands behind the first gate of a horde, seen from the ball, and `false` lets it sink.
func show_horde(coming: bool, gate := Vector3.ZERO) -> void:
	if not coming:
		if _horde_mast != null:
			_horde_mast.sink()
		return
	if _horde_mast == null:
		_horde_mast = HordeMast.new()
		add_child(_horde_mast)
	var way := gate
	var seen_from: Object = player
	if seen_from != null:
		var ball: Vector3 = seen_from.call(&"shown_position")
		way -= ball
	way.y = 0.0
	var spot: Vector3 = gate + way.normalized() * MAST_BEHIND_M
	var land: Object = terrain
	var ground: Vector3 = land.call(&"drop_point", spot.x, spot.z, 0.0)
	_horde_mast.raise_at(ground)


func set_vault(at: Vector3, standing: bool, plating := -1.0) -> void:
	_vault_pillar.visible = standing
	_vault_seal.visible = standing
	_vault_pillar.position = at + Vector3.UP * BEAM_HEIGHT * 0.5
	_vault_anchor.position = at + Vector3.UP * 3.0
	vault_prompt.text = vault_text(plating) if standing else ""


static func vault_text(plating: float) -> String:
	var guard := " (plating %d)" % int(plating) if plating >= 0.0 else ""
	return "Vault: rare part + bonus core" + guard


func _process(delta: float) -> void:
	if _horde_mast != null:
		_horde_mast.step(delta)
	var motion := 0.0 if MotionPrefs.reduced_motion else 1.0
	if motion != _last_motion_val:
		_last_motion_val = motion
		for mat in _dust_materials:
			mat.set_shader_parameter("motion", motion)
		for mat in _surge_materials:
			mat.set_shader_parameter("motion", motion)
	if director == null:
		return
	var pulse := 0.5 + 0.5 * sin(SimClock.display_msec() * 0.008)
	var beam_shown := false
	for entry in _offer_nodes:
		_update_offer(entry, pulse)
		var phase: int = entry["offer"]["phase"]
		var open := phase == EventDirector.ANNOUNCED or phase == EventDirector.ARMED
		entry["beam"].visible = open and not beam_shown
		beam_shown = beam_shown or open
		_fade(entry["beam"])
	_fade(_vault_pillar)
	_update_squall()


func _fade(beam: MeshInstance3D) -> void:
	if not beam.visible or player == null:
		return
	var d := _flat_to(beam, player.ball_position())
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		d = minf(d, _flat_to(beam, cam.global_position))
	var mat: StandardMaterial3D = beam.material_override
	mat.albedo_color.a = PILLAR_ALPHA * smoothstep(PILLAR_FADE.x, PILLAR_FADE.y, d)


static func _flat_to(beam: Node3D, point: Vector3) -> float:
	return Vector2(point.x - beam.global_position.x, point.z - beam.global_position.z).length()


func _update_offer(entry: Dictionary, pulse: float) -> void:
	var offer: Dictionary = entry["offer"]
	var model = offer["model"]
	var phase: int = offer["phase"]
	var shown := phase == EventDirector.ANNOUNCED or phase == EventDirector.ARMED or phase == EventDirector.LIVE
	entry["root"].visible = shown
	if not shown:
		return
	var armed := phase == EventDirector.ARMED
	entry["ring_mat"].emission_energy_multiplier = FlashGuard.spike(0.4, 0.4 + (pulse * 2.4 if armed else 0.0))
	entry["sign"].visible = phase != EventDirector.LIVE
	entry["seal"].visible = phase != EventDirector.LIVE
	entry["seal"].available(armed)
	var status: Label3D = entry["status"]
	status.visible = phase == EventDirector.LIVE
	if phase == EventDirector.LIVE:
		status.text = model.status()
	match offer["id"]:
		"surge_run":
			_update_surge(entry, model, phase == EventDirector.LIVE, pulse)
		"hold_the_relay":
			entry["coil_mat"].emission_energy_multiplier = FlashGuard.spike(0.3 + model.progress() * 2.4, 0.3 + model.progress() * 4.0 * (0.6 + 0.4 * pulse))
			status.position = _ground(model.relay) + Vector3.UP * 22.0
		"scrap_stampede":
			var hauler: Node3D = entry["hauler"]
			hauler.visible = phase == EventDirector.LIVE
			if hauler.visible:
				var at: Vector3 = model.hauler_position()
				var t: Vector2 = model.route.tangent(model.hauler)
				hauler.position = at
				hauler.basis = Basis.looking_at(Vector3(t.x, 0.0, t.y), Vector3.UP)
				status.position = at + Vector3.UP * 5.0


func _update_surge(entry: Dictionary, model, live: bool, pulse: float) -> void:
	var gates: Array = entry["gates"]
	for i in gates.size():
		var g: MeshInstance3D = gates[i]
		g.visible = live and i >= model.next_gate
		if g.visible:
			var next: bool = i == model.next_gate
			var mat: StandardMaterial3D = g.material_override
			mat.albedo_color = EventKinds.color("event_started") if next else Palette.SAND
			mat.emission = mat.albedo_color
			mat.emission_energy_multiplier = FlashGuard.spike(1.2, 1.2 + pulse * 2.0) if next else 0.4
	var front: Node3D = entry["front"]
	front.visible = live and model.front > 0.0
	if front.visible:
		var p: Vector2 = model.front_point()
		var t: Vector2 = model.front_tangent()
		front.position = _ground(p) + Vector3.UP * 2.0
		front.basis = Basis.looking_at(Vector3(t.x, 0.0, t.y), Vector3.UP)
	if live and model.next_gate < model.gates.size():
		entry["status"].position = _ground(model.gates[model.next_gate]) + Vector3.UP * (GATE_RADIUS * 2.0 + 1.5)


func _update_squall() -> void:
	var squall = director.squall
	if squall == null:
		_dust_wall.visible = false
		return
	var warn: float = director.squall_warning()
	var intensity: float = squall.intensity()
	_dust_wall.visible = warn > 0.0
	if _dust_wall.visible:
		var cam := get_viewport().get_camera_3d()
		var centre := cam.global_position if cam != null else Vector3.ZERO
		var upwind := Vector3(-squall.wind.x, 0.0, -squall.wind.y)
		_dust_wall.position = Vector3(centre.x, 20.0, centre.z) + upwind * lerpf(190.0, 40.0, warn)
		_dust_wall.basis = Basis.looking_at(-upwind, Vector3.UP)
	_apply_fog(intensity)


func _apply_fog(intensity: float) -> void:
	var env: Environment = terrain.environment if terrain != null else null
	if env == null:
		return
	var squall = director.squall if director != null else null
	env.fog_density = squall.fog_density(_base_fog) if squall != null else _base_fog
	env.fog_light_color = _base_fog_color.lerp(FOG_COLOR, intensity)


func _ground(at: Vector2) -> Vector3:
	return terrain.drop_point(at.x, at.y, 0.0)


static func _label(text: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.outline_modulate = Palette.CHARCOAL
	label.outline_size = 12
	label.font_size = 56
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


static func _build_mesh(builder: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	return st.commit()


static func _hauler_hull_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.15, 0.25), Vector3(2.95, 1.55, 4.4), 0.16, 0.4)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.85, -1.05), Vector3(2.4, 0.95, 2.05), 0.14, 0.4)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.15, -2.35), Vector3(2.6, 0.95, 0.75), 0.14, 0.4)
		for sx in [-1.0, 1.0]:
			CraftPropMeshes.bevel_box(st, Vector3(sx * 1.48, -0.05, 0.2), Vector3(0.28, 0.75, 4.2), 0.06, 0.5)
			CraftPropMeshes.bevel_box(st, Vector3(sx * 1.12, 1.05, 1.05), Vector3(0.32, 0.52, 2.45), 0.05, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 1.02, 2.15), Vector3(2.45, 0.55, 0.34), 0.06, 0.5)
	)


static func _hauler_chassis_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.82, 0.0), Vector3(2.55, 0.42, 5.15), 0.08, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.45, -2.68), Vector3(3.2, 0.68, 0.42), 0.08, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.55, 2.65), Vector3(2.95, 0.48, 0.36), 0.07, 0.5)
		for sx in [-1.0, 1.0]:
			CraftPropMeshes.bevel_box(st, Vector3(sx * 1.42, -0.88, 0.05), Vector3(0.55, 0.64, 4.45), 0.10, 0.5)
			for z_off in [-1.65, -0.55, 0.55, 1.65]:
				var xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(sx * 1.44, -0.92, z_off))
				CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.36, 0.36, 0.62, 10, 0.04, 0.6, xf)
			CraftPropMeshes.bevel_cyl(st, Vector3(sx * 1.05, 1.38, -0.05), 0.14, 0.16, 1.45, 8, 0.02, 0.6)
			CraftPropMeshes.bevel_box(st, Vector3(sx * 1.25, 0.55, -1.95), Vector3(0.22, 0.85, 0.22), 0.03, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 1.38, -0.35), Vector3(2.5, 0.16, 0.2), 0.03, 0.5)
	)


static func _hauler_trim_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.32, -2.55), Vector3(2.15, 0.34, 0.18), 0.04, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 1.24, -1.85), Vector3(1.95, 0.22, 0.16), 0.03, 0.5)
		for sx in [-1.0, 1.0]:
			CraftPropMeshes.bevel_box(st, Vector3(sx * 1.56, 0.28, -0.35), Vector3(0.14, 0.24, 2.85), 0.03, 0.5)
			CraftPropMeshes.bevel_box(st, Vector3(sx * 1.22, -0.45, -2.82), Vector3(0.42, 0.42, 0.18), 0.04, 0.5)
	)


static func _hauler_beacon_cage_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -0.52, 0.0), 0.84, 0.78, 0.24, 10, 0.03, 0.6)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.62, 0.0), 0.78, 0.56, 0.22, 10, 0.03, 0.6)
		for k in 6:
			var a := TAU * float(k) / 6.0
			CraftPropMeshes.bevel_box(st, Vector3(cos(a) * 0.74, 0.05, sin(a) * 0.74), Vector3(0.09, 1.05, 0.09), 0.02, 0.6)
	)


static func _hauler_beacon_lens_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.05, 0.0), 0.58, 0.52, 0.92, 8, 0.12, 0.6)
	)


static func _relay_mast_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.75, 0.0), 2.35, 1.95, 1.5, 8, 0.12, 0.4)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 8.2, 0.0), 1.15, 0.62, 13.8, 8, 0.06, 0.4)
		for y in [3.5, 7.2, 10.8, 14.2]:
			var r := lerpf(1.38, 0.92, (y - 3.5) / 10.7)
			CraftPropMeshes.bevel_cyl(st, Vector3(0.0, y, 0.0), r, r, 0.34, 8, 0.04, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 15.2, 0.0), 1.55, 1.35, 0.52, 8, 0.06, 0.5)
	)


static func _relay_cage_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		for k in 4:
			var a := PI * 0.25 + k * PI * 0.5
			var bx := cos(a)
			var bz := sin(a)
			CraftPropMeshes.bevel_box(st, Vector3(bx * 1.45, 8.0, bz * 1.45), Vector3(0.24, 14.2, 0.24), 0.04, 0.5)
			CraftPropMeshes.bevel_box(st, Vector3(bx * 2.15, 16.6, bz * 2.15), Vector3(0.22, 3.6, 0.22), 0.04, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 18.6, 0.0), 2.35, 1.65, 0.45, 8, 0.06, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 19.8, 0.0), 0.16, 0.06, 2.2, 8, 0.02, 0.6)
	)


static func _relay_coil_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -0.95, 0.0), 1.45, 1.85, 0.72, 10, 0.14, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 1.92, 1.92, 0.96, 10, 0.18, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.95, 0.0), 1.85, 1.45, 0.72, 10, 0.14, 0.5)
	)


static func _surge_wave_mesh(width: float, height: float, depth: float, phase: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 24
	var rows := 6
	for r in rows:
		var v0 := float(r) / float(rows)
		var v1 := float(r + 1) / float(rows)
		for c in cols:
			var u0 := float(c) / float(cols)
			var u1 := float(c + 1) / float(cols)
			var p00 := _surge_point(u0, v0, width, height, depth, phase)
			var p10 := _surge_point(u1, v0, width, height, depth, phase)
			var p11 := _surge_point(u1, v1, width, height, depth, phase)
			var p01 := _surge_point(u0, v1, width, height, depth, phase)
			_emit_uv_quad(st, p00, p10, p11, p01, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
	st.generate_normals()
	return st.commit()


static func _surge_point(u: float, v: float, width: float, height: float, depth: float, phase: float) -> Vector3:
	var x := (u - 0.5) * width
	var y := (v - 0.5) * height + sin(u * PI * 3.0 + phase) * 0.45 * v
	var arch := sin(u * PI)
	var curl := sin(v * PI * 0.85)
	var z := -curl * depth * (0.65 + 0.35 * arch) + cos(u * TAU * 2.0 + phase) * 0.35
	return Vector3(x, y, z)


static func _dust_ribbon_mesh(width: float, height: float, bow: float, seed_val: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 20
	var rows := 4
	for r in rows:
		var v0 := float(r) / float(rows)
		var v1 := float(r + 1) / float(rows)
		for c in cols:
			var u0 := float(c) / float(cols)
			var u1 := float(c + 1) / float(cols)
			var p00 := _dust_point(u0, v0, width, height, bow, seed_val)
			var p10 := _dust_point(u1, v0, width, height, bow, seed_val)
			var p11 := _dust_point(u1, v1, width, height, bow, seed_val)
			var p01 := _dust_point(u0, v1, width, height, bow, seed_val)
			_emit_uv_quad(st, p00, p10, p11, p01, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
	st.generate_normals()
	return st.commit()


static func _dust_point(u: float, v: float, width: float, height: float, bow: float, seed_val: float) -> Vector3:
	var x := (u - 0.5) * width
	var y := (v - 0.5) * height + sin(u * TAU * 2.0 + seed_val) * 2.4 * v
	var curve := (u - 0.5) * 2.0
	var z := curve * curve * bow + sin(v * PI) * 4.5
	return Vector3(x, y, z)


static func _emit_uv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(uc)
	st.add_vertex(c)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(uc)
	st.add_vertex(c)
	st.set_uv(ud)
	st.add_vertex(d)


static func _make_dust_material(tint: Color, base_alpha: float, speed: float, seed_val: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec3 dust_color : source_color = vec3(0.78, 0.66, 0.47);
uniform float base_alpha = 0.42;
uniform float scroll_speed = 0.35;
uniform float seed_offset = 0.0;
uniform float motion = 1.0;

void fragment() {
	float t = TIME * scroll_speed * motion;
	float edge_x = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float edge_y = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.72, UV.y);
	float band_a = 0.5 + 0.5 * sin(UV.x * 16.0 - t * 2.6 + sin(UV.y * 9.0 + seed_offset) * 1.4);
	float band_b = 0.5 + 0.5 * sin(UV.x * 31.0 + t * 1.9 + UV.y * 12.0 + seed_offset * 1.7);
	float wisp = mix(0.45, 1.0, band_a * 0.62 + band_b * 0.38);
	vec3 col = mix(dust_color * 0.82, dust_color * 1.15, UV.y * 0.65 + band_a * 0.35);
	ALBEDO = col;
	ALPHA = clamp(edge_x * edge_y * wisp * base_alpha, 0.0, 0.85);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("dust_color", tint)
	mat.set_shader_parameter("base_alpha", base_alpha)
	mat.set_shader_parameter("scroll_speed", speed)
	mat.set_shader_parameter("seed_offset", seed_val)
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return mat


static func _make_surge_material(base_tone: Color, crest_tone: Color, base_alpha: float, speed: float, freq: float, foam_bias: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec3 base_color : source_color = vec3(0.32, 0.64, 0.58);
uniform vec3 crest_color : source_color = vec3(0.65, 0.94, 0.86);
uniform float base_alpha = 0.72;
uniform float scroll_speed = 1.4;
uniform float streak_freq = 3.0;
uniform float foam_bias = 0.45;
uniform float motion = 1.0;

void fragment() {
	float t = TIME * scroll_speed * motion;
	float edge_x = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	float edge_y = smoothstep(0.0, 0.15, UV.y) * smoothstep(1.0, 0.82, UV.y);
	float streak = 0.5 + 0.5 * sin(UV.x * streak_freq * 8.0 - t * 3.8 + sin(UV.y * 10.0 - t * 2.2));
	float crest = smoothstep(0.45, 0.96, UV.y + (streak - 0.5) * 0.26);
	float foam = clamp(crest * 0.75 + streak * foam_bias, 0.0, 1.0);
	ALBEDO = mix(base_color, crest_color, foam);
	ALPHA = clamp(edge_x * edge_y * mix(0.65, 1.0, foam) * base_alpha, 0.0, 0.92);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("base_color", base_tone)
	mat.set_shader_parameter("crest_color", crest_tone)
	mat.set_shader_parameter("base_alpha", base_alpha)
	mat.set_shader_parameter("scroll_speed", speed)
	mat.set_shader_parameter("streak_freq", freq)
	mat.set_shader_parameter("foam_bias", foam_bias)
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return mat
