extends "res://src/world/device.gd"


const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const Cards := preload("res://src/world/director_cards.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Lean := preload("res://src/core/lean.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const MAST_HEIGHT := 16.0
const COIL_RADIUS := 2.2
const MODEL := "res://assets/models/world_one/relay_stake_post.glb"
const STAKE_RINGS := ["Stake1", "Stake2", "Stake3", "Stake4"]
const STAKE_SWEEP := 0.5
const RING_LIT := 3.0
# The mast is 16 m high: this moves it by a foot and a half at the height of the lens.
const LEANS := 0.08
const FOOT_M := 1.2

var relay
var _coil_mat: StandardMaterial3D
var _ring_mats: Array[StandardMaterial3D] = []
var _dressed_mats := {}
var _needle: Node3D
var _beacon_rotor: Node3D
var _beacon_mat: StandardMaterial3D
var _clock := 0.0
var _stand: Node3D
var _lean: Lean


static func _painted_solid(color: Color, emit := 0.0, tile_m := 1.4) -> StandardMaterial3D:
	var mat := Palette.solid(color, emit)
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / tile_m
	return mat


func _dress_model_materials(model: Node3D, skip_nodes: Array) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or mi in skip_nodes:
			continue
		for s in mi.mesh.get_surface_count():
			var active := mi.get_active_material(s)
			if not (active is StandardMaterial3D):
				continue
			var std := active as StandardMaterial3D
			var has_vc := (mi.mesh is ArrayMesh) and ((mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0
			if std.albedo_texture != null and (not has_vc or std.vertex_color_use_as_albedo):
				continue
			var key := [std.get_instance_id(), has_vc]
			if not _dressed_mats.has(key) or not is_instance_valid(_dressed_mats[key]):
				var copy := std.duplicate() as StandardMaterial3D
				if has_vc:
					copy.vertex_color_use_as_albedo = true
				if copy.albedo_texture == null:
					copy.albedo_texture = Palette.painted_texture()
					copy.uv1_triplanar = true
					copy.uv1_scale = Vector3.ONE / 1.4
				_dressed_mats[key] = copy
			mi.set_surface_override_material(s, _dressed_mats[key])


func _init() -> void:
	family = "fight"


func build() -> void:
	var kept := get_children()
	_raise()
	# All of the mast stands on one foot, so that it leans as one.
	_stand = Node3D.new()
	_stand.name = "Stand"
	for part in get_children():
		if not part in kept:
			remove_child(part)
			_stand.add_child(part)
	add_child(_stand)
	_lean = Lean.new(_stand, LEANS)


func _raise() -> void:
	_ring_mats.clear()
	var kit_row: Dictionary = AlphaDefs.ACTIVITY_KITS[stage_world()]
	if kit_row.finish == "sluice" and ResourceLoader.exists(MODEL):
		var model := (load(MODEL) as PackedScene).instantiate() as Node3D
		var rings: Array[MeshInstance3D] = []
		for ring_name in STAKE_RINGS:
			rings.append(model.find_child(ring_name, true, false) as MeshInstance3D)
		var glow := model.find_child("CoilGlow", true, false) as MeshInstance3D
		_needle = model.find_child("StakeNeedle", true, false) as Node3D
		if glow != null and _needle != null and rings.all(is_instance_valid):
			add_child(model)
			_dress_model_materials(model, rings + [glow])
			for ring in rings:
				var mat := _painted_solid(Palette.ARC, RING_LIT)
				mat.albedo_color = Palette.ARC.darkened(0.6)
				ring.material_override = mat
				_ring_mats.append(mat)
			_coil_mat = _painted_solid(Palette.ARC, 0.3)
			glow.material_override = _coil_mat
			_attach_beacon_collar(MAST_HEIGHT - 1.2)
			_show_stakes(0)
			return
		push_warning("relay_stake: %s lacks a stake ring, the dial needle or the coil; using the braced tower" % MODEL)
		model.free()
		_needle = null
	var steel_mat := PropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.08), 0.62, 0.5, 0.0, "relay_collar")
	var kit := IndustrialKit.new()
	kit.pier(Vector3.UP * MAST_HEIGHT, -0.2, 1.15)
	for side in [-1.0, 1.0]:
		IndustrialKit.beam(kit.steel, Vector3(side * 1.7, 0, 0), Vector3.UP * float(kit_row.relay_height), 0.36)
	kit.mount(self, "RelayTower", kit_row.finish)
	for i in STAKE_RINGS.size():
		var ring_node := MeshInstance3D.new()
		ring_node.name = STAKE_RINGS[i]
		ring_node.mesh = PropMeshes.mend_ward_ring(1.25, 0.26)
		var rmat := _painted_solid(Palette.ARC, RING_LIT)
		rmat.albedo_color = Palette.ARC.darkened(0.6)
		ring_node.material_override = rmat
		ring_node.position = Vector3.UP * (3.2 + float(i) * 2.4)
		add_child(ring_node)
		_ring_mats.append(rmat)
	_needle = Node3D.new()
	_needle.name = "StakeNeedle"
	_needle.position = Vector3(0.0, 2.2, 1.25)
	add_child(_needle)
	var pointer := MeshInstance3D.new()
	pointer.mesh = PropMeshes.dial_needle()
	pointer.material_override = steel_mat
	_needle.add_child(pointer)
	var coil := MeshInstance3D.new()
	coil.mesh = PropMeshes.beacon_cap_dome(COIL_RADIUS, 1.8, 2.4)
	_coil_mat = _painted_solid(Palette.ARC, 0.3)
	coil.material_override = _coil_mat
	coil.position = Vector3.UP * (MAST_HEIGHT + 1.0)
	add_child(coil)
	_attach_beacon_collar(MAST_HEIGHT - 0.8)
	_show_stakes(0)


func _attach_beacon_collar(height_y: float) -> void:
	_beacon_rotor = Node3D.new()
	_beacon_rotor.name = "RelayBeaconRotor"
	_beacon_rotor.position = Vector3.UP * height_y
	add_child(_beacon_rotor)
	_beacon_mat = _painted_solid(Palette.ARC, 1.0)
	var collar := MeshInstance3D.new()
	collar.mesh = PropMeshes.relay_beacon_collar()
	collar.material_override = _beacon_mat
	_beacon_rotor.add_child(collar)
	for s in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		wing.mesh = PropMeshes.bevel_prop_box(Vector3(0.8, 0.22, 0.16))
		wing.material_override = _beacon_mat
		wing.position = Vector3(s * 1.9, 0.0, 0.0)
		_beacon_rotor.add_child(wing)


func reach_point() -> Vector3:
	return global_position + Vector3.UP * 2.0


func ready_now() -> bool:
	return relay != null and not spent and not relay.charging()


func visual_state() -> String:
	if spent:
		return "spent"
	if relay != null and relay.charging():
		return "active"
	return "armed"


func terms() -> String:
	if relay == null:
		return ""
	var next: int = (relay.stakes + 1) % (Cards.RELAY_STAKE_MAX + 1)
	if next == 0:
		return "clear the stake"
	return "x%d stake, %d parts" % [next, next + 1]


func fire() -> bool:
	if relay != null:
		relay.stake_up()
	return true


func _show_stakes(k: int) -> void:
	for i in _ring_mats.size():
		_ring_mats[i].emission_enabled = i < k
		_ring_mats[i].albedo_color = Palette.ARC if i < k else Palette.ARC.darkened(0.6)
	if _needle != null:
		_needle.rotation.z = -STAKE_SWEEP * float(k)


# It has no body. Every touch makes it lean the way the ball goes and ring, whatever the relay is doing.
func _feel_ball(delta: float) -> void:
	var player = ctx.get("player") if ctx != null else null
	if player == null or _lean == null:
		return
	_lean.step(delta)
	var ball: Vector3 = player.ball_position()
	var velocity: Vector3 = player.state.velocity
	var share := _lean.touched(ball - global_position, velocity, Tuning.RADIUS + FOOT_M, MAST_HEIGHT)
	if share > 0.0:
		_lean.knock(global_basis.inverse() * velocity, share)
		ctx.events.world_fact.emit("wheel_knocked", ball)


func tick(delta: float) -> void:
	_clock += delta
	_feel_ball(delta)
	if relay == null or _coil_mat == null:
		return
	_show_stakes(int(relay.stakes))
	var glow: float = 0.3 + 0.5 * float(relay.stakes)
	var charging: bool = relay.charging()
	if charging:
		glow += 1.5 * relay.progress()
	_coil_mat.emission_energy_multiplier = FlashGuard.spike(0.3 + 0.5 * float(relay.stakes), glow)
	var calm := MotionPrefs.reduced_motion
	var prog := float(relay.progress())
	if _beacon_rotor != null and is_instance_valid(_beacon_rotor) and not calm:
		var speed: float = 0.0 if spent else (3.8 * (0.5 + prog) if charging else 0.7 + 0.35 * float(relay.stakes))
		_beacon_rotor.rotation.y = wrapf(_beacon_rotor.rotation.y + delta * speed, 0.0, TAU)
	if _beacon_mat != null:
		if spent:
			_beacon_mat.albedo_color = Palette.CHARCOAL
			_beacon_mat.emission_enabled = false
		elif charging:
			var wave := 1.0 if calm else 0.5 + 0.5 * sin(_clock * TAU * FlashGuard.rate(1.0))
			var peak: float = (1.5 + 1.1 * prog) * (0.7 + 0.3 * wave)
			_beacon_mat.albedo_color = Palette.AMBER
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.AMBER
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike((1.5 + 1.1 * prog) * 0.7, peak)
		else:
			_beacon_mat.albedo_color = Palette.ARC
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.ARC
			_beacon_mat.emission_energy_multiplier = FlashGuard.emit(0.85 + 0.35 * float(relay.stakes))
