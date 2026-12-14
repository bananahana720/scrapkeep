extends "res://src/world/device.gd"


const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const SECONDS := 30.0
const RING := 10.0
const BAND_SIZE := 1.42
const PACK := ["chaser", "chaser", "lobber"]

var _signal: SalvageSignal
var running := false
var won := false
var pack: Array = []
var left := 0.0
var _ring: Node3D
var _cap: Node3D
var _beacon_mat: StandardMaterial3D
var _gauge_needle: Node3D
var _clock := 0.0

const ModelKit := preload("res://src/world/model_kit.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MODEL := "res://assets/models/world_one/ambush_altar.glb"
const REQUIRED := ["AltarPost", "AltarCap", "AltarBand", "AltarRing"]

var _beacon_ring: MeshInstance3D


func _init() -> void:
	family = "fight"


func build() -> void:
	_ring = null
	_cap = dress(self)
	if _cap == null:
		_build_greybox()
	_build_state_fixtures()
	_signal = SalvageSignal.mount(self, Vector3.UP * 5.45, Interactables.row(family).shape)
	_sync_state_visuals()


static func parts() -> Array:
	return ModelKit.device_parts(MODEL, REQUIRED)


static func dress(parent: Node3D) -> MeshInstance3D:
	var kit := parts()
	if kit.is_empty():
		return null
	ModelKit.attach(kit, "AltarPost", parent).material_override = finish(Palette.VERDIGRIS)
	ModelKit.attach(kit, "AltarBand", parent).material_override = _bone_material(true)
	var cap := ModelKit.attach(kit, "AltarCap", parent)
	cap.material_override = finish(Palette.BRASS)
	return cap


func _build_greybox() -> void:
	var verdigris := finish(Palette.VERDIGRIS)
	var brass := finish(Palette.BRASS)
	var charcoal := finish(Palette.CHARCOAL)
	cylinder(0.82, 0.42, Vector3.UP * 0.21, charcoal)
	cylinder(0.48, 3.0, Vector3.UP * 1.7, verdigris)
	for s in [-1.0, 1.0]:
		box(Vector3(0.14, 2.5, 0.14), Vector3(s * 0.46, 1.65, 0.0), brass, false)
		box(Vector3(0.14, 2.5, 0.14), Vector3(0.0, 1.65, s * 0.46), brass, false)
	_cap = box(Vector3(1.4, 0.6, 1.4), Vector3.UP * 3.5, brass)
	box(Vector3(BAND_SIZE, 0.12, BAND_SIZE), Vector3.UP * 3.22, _bone_material(false), false)
	_ring = null


func _build_state_fixtures() -> void:
	_beacon_mat = Palette.solid(Palette.AMBER, 1.1)
	_beacon_mat.vertex_color_use_as_albedo = true
	var ring_mesh := MeshInstance3D.new()
	ring_mesh.name = "AltarBeaconRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.02
	ring_mesh.mesh = torus
	ring_mesh.material_override = _beacon_mat
	ring_mesh.position = Vector3.UP * 3.92
	add_child(ring_mesh)
	_beacon_ring = ring_mesh
	var dial_hub := Node3D.new()
	dial_hub.name = "AltarTimerGauge"
	dial_hub.position = Vector3(0.0, 2.35, 0.56)
	add_child(dial_hub)
	var face := cylinder(0.32, 0.06, Vector3.ZERO, finish(Palette.SAND), dial_hub)
	face.rotation.x = PI * 0.5
	_gauge_needle = Node3D.new()
	_gauge_needle.name = "AltarGaugeNeedle"
	_gauge_needle.position = Vector3(0.0, 0.0, 0.05)
	dial_hub.add_child(_gauge_needle)
	cylinder(0.03, 0.24, Vector3(0.0, 0.1, 0.0), finish(Palette.CHARCOAL), _gauge_needle)


static func finish(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE / 4.0
	material.roughness = 0.82
	return material


static func _bone_material(dressed: bool) -> StandardMaterial3D:
	var material := finish(Palette.SAND) if dressed else StandardMaterial3D.new()
	material.resource_name = "altar_bone_band"
	material.albedo_color = Palette.SAND
	material.roughness = 0.82
	return material


func reach_point() -> Vector3:
	return global_position + Vector3.UP * 1.6


func ready_now() -> bool:
	if ctx == null:
		return false
	return not spent and not running and ctx.spawner != null and ctx.spawner.has_method("spawn_enemy") and not ctx.calm


func visual_state() -> String:
	if running:
		return "active"
	if spent:
		return "spent_won" if won else "spent"
	return "armed"


func gauge() -> float:
	return left / SECONDS if running else -1.0


func terms() -> String:
	return "core in %d s" % int(SECONDS)


func fire() -> bool:
	pack.clear()
	for i in PACK.size():
		var a := TAU * float(i) / PACK.size() + rotation.y
		var spot := global_position + Vector3(cos(a), 0.0, sin(a)) * RING
		var enemy = ctx.spawner.spawn_enemy(PACK[i], ctx.terrain.drop_point(spot.x, spot.z, 2.4))
		if enemy != null:
			pack.append(enemy)
	running = true
	left = SECONDS
	_sync_state_visuals()
	return true


func alive() -> int:
	var n := 0
	for enemy in pack:
		if is_instance_valid(enemy) and not (enemy.has_method("is_dead") and enemy.is_dead()):
			n += 1
	return n


func tick(delta: float) -> void:
	_clock += delta
	if _cap != null and not spent and not MotionPrefs.reduced_motion:
		_cap.rotation.y += delta * (4.0 if running else 0.6)
	_sync_state_visuals()
	if not running:
		return
	left = maxf(0.0, left - delta)
	if alive() == 0:
		_end(true)
	elif left <= 0.0:
		_end(false)


func _sync_state_visuals() -> void:
	var calm := MotionPrefs.reduced_motion
	_signal.available(ready_now())
	if _gauge_needle != null:
		var frac := clampf(left / SECONDS, 0.0, 1.0) if running else (1.0 if not spent else 0.0)
		_gauge_needle.rotation.z = lerpf(PI * 0.7, -PI * 0.7, frac)
	if _beacon_ring != null and _beacon_mat != null:
		_beacon_ring.visible = not spent
		if running:
			var wave := 1.0 if calm else 0.5 + 0.5 * sin(_clock * TAU * FlashGuard.rate(1.2))
			_beacon_mat.albedo_color = Palette.HAZARD
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.HAZARD
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike(1.3, 1.3 + 0.9 * wave)
			_beacon_ring.scale = Vector3.ONE * (1.0 if calm else 1.0 + 0.08 * wave)
		elif not spent:
			var breathe := 1.0 if calm else 0.8 + 0.2 * sin(_clock * 2.4)
			_beacon_mat.albedo_color = Palette.AMBER
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.AMBER
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike(0.92, 1.15 * breathe)
			_beacon_ring.scale = Vector3.ONE


func _end(cleared: bool) -> void:
	running = false
	spent = true
	won = cleared
	_signal.finish(cleared)
	_sync_state_visuals()
	if cleared:
		ctx.run.add_core("ambush", reach_point())
	ctx.events.ambush_ended.emit(id, cleared, reach_point())
