extends Node3D

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")

const ALLEGIANCE := "neutral"
const MACHINE_KIND := "works_utility_hauler"
const SURGE_SOURCE := "works_surge"
const GROUP_NAME := "neutral_works"
const STENCILS := ["04", "17", "29"]
const SELF_FACTS := ["shift_over", "launcher_charging", "reactor_vented"]
const PATROL_ROLL_RAD := 0.045
const PATROL_PITCH_RAD := 0.025
const HARVEST_PITCH_RAD := 0.14
const HARVEST_ROLL_RAD := 0.22
const HARVEST_DROP_M := 0.08
const POSE_PIVOT := Vector3(0.0, 0.20, 0.0)

const MIN_COUNT := 2
const MAX_COUNT := 3
const COG_CAP := 6
const HARVEST_COGS := 2
const HARVEST_SCRAP := 6
const RAM_MIN_PER_CRUISE := 0.85
const STALL_MAX_PER_CRUISE := 0.45
const HARVEST_REACH := 3.0
const SLAM_REACH := 4.5
const SENSOR_RADIUS := 3.2
const HARPOON_TRIGGER_RADIUS := 9.0
const SURGE_WARN_S := 0.75
const SURGE_RADIUS := 7.5
const SURGE_REACH := 3.0
const SURGE_ENEMY_DAMAGE := 24.0
const SURGE_ENEMY_TOSS := 16.0
const SURGE_BALL_DAMAGE := 14.0
const SURGE_BALL_TOSS := 14.0
const SURGE_BALL_LIFT := 6.0
const SURGE_COOLDOWN_S := 4.0
const PATROL_RADIUS := 5.5
const PATROL_SPEED := 2.2
const SPAWN_CLEAR_M := 24.0
# The least ground a landmark's fight takes. Its own row says how much more.
const LANDMARK_CLEAR_M := 28.0
# How far from its place a truck does harm: its round, and its blow from there.
const TRUCK_REACH_M := PATROL_RADIUS + SURGE_RADIUS
const PAIR_CLEAR_M := 22.0
const RECT_MARGIN_M := 18.0
const TRIES := 48
# Decks over open sky cover little of the park, so it takes more tries to hit one.
const TRIES_OPEN_SKY := 480
# Where every try failed, the park is searched on a grid of so many places a side.
const FALLBACK_SIDE := 8
const PATROL_EDGE_M := 4.0
const PATROL_LEVEL_M := 3.0


class HeightProxy extends RefCounted:
	var fn := Callable()

	func height(x: float, z: float) -> float:
		return float(fn.call(x, z)) if fn.is_valid() else 0.0


class Hauler extends RefCounted:
	var id := ""
	var stencil := ""
	var home := Vector3.ZERO
	var phase := 0.0
	var state := "patrol"
	var warn_left := 0.0
	var warn_elapsed := 0.0
	var cooldown_left := 0.0
	var trigger_cause := ""
	var node: Node3D = null
	var sensor: Area3D = null
	var body_cb := Callable()
	var area_cb := Callable()
	var core_mat: StandardMaterial3D = null
	var telegraph: Node3D = null
	var visual_parts: Array[MeshInstance3D] = []
	var visual_bases: Array[Transform3D] = []
	var visual_tilt := Vector3.ZERO


var _haulers: Array[Hauler] = []
var _terrain: Object = null
var _height_fn := Callable()
var _height_proxy: HeightProxy = null
var _on_harvest := Callable()
var _on_player_hit := Callable()
var _on_warn := Callable()
var _on_discharge := Callable()
var _cruise := 14.0
var _no_visuals := false
var _calm := false
var _exiting := false
var _cogs_paid := 0
var _scrap_paid := 0
var _harvested := 0
var _discharges := 0
var _enemies_struck := 0
var _player_hits := 0
var _last_discharge_source := ""
var _last_warn_seconds := 0.0
var _slams: Array[Vector3] = []
var _mesh_cache := {}
var _pending_visuals: Array[Hauler] = []
var _entry_skip_frame := -1


func build(stage_seed: int, stage: int, map: Variant, config := {}) -> int:
	teardown()
	_exiting = false
	var shared_cache: Variant = config.get("mesh_cache", null)
	_mesh_cache = shared_cache if shared_cache is Dictionary else {}
	_terrain = config.get("terrain", null) as Object
	var h_val: Variant = config.get("height", Callable())
	_height_fn = h_val if h_val is Callable else Callable()
	if not _height_fn.is_valid() and _terrain != null and _terrain.has_method("height"):
		_height_fn = Callable(_terrain, "height")
	_height_proxy = HeightProxy.new()
	_height_proxy.fn = _height_fn
	var harvest_cb: Variant = config.get("on_harvest", Callable())
	_on_harvest = harvest_cb if harvest_cb is Callable else Callable()
	var hit_cb: Variant = config.get("on_player_hit", Callable())
	_on_player_hit = hit_cb if hit_cb is Callable else Callable()
	var warn_cb: Variant = config.get("on_warn", Callable())
	_on_warn = warn_cb if warn_cb is Callable else Callable()
	var discharge_cb: Variant = config.get("on_discharge", Callable())
	_on_discharge = discharge_cb if discharge_cb is Callable else Callable()
	_cruise = maxf(1.0, float(config.get("cruise", 14.0)))
	_no_visuals = bool(config.get("no_visuals", false))
	_calm = bool(config.get("calm", false))
	var explicit_spots: Array = config.get("spots", []) as Array
	var spots: Array[Vector3] = []
	if not explicit_spots.is_empty():
		for i in mini(explicit_spots.size(), MAX_COUNT):
			spots.append(explicit_spots[i] as Vector3)
	else:
		spots = _pick_park_spots(stage_seed, stage, map)
	var defer_vis: bool = bool(config.get("defer", false)) and explicit_spots.is_empty() and not _no_visuals
	if defer_vis:
		_entry_skip_frame = Engine.get_process_frames() + 2
	for i in spots.size():
		_spawn_hauler(i, spots[i], defer_vis)
	return _haulers.size()


func is_built() -> bool:
	return _pending_visuals.is_empty()


func finish_build() -> void:
	while not _pending_visuals.is_empty():
		var h: Hauler = _pending_visuals.pop_front()
		if h.node != null and is_instance_valid(h.node) and h.core_mat == null and not _no_visuals:
			h.core_mat = _build_chassis(h.node, h)


func _process(_delta: float) -> void:
	prepare_frame()


func prepare_frame() -> void:
	if _pending_visuals.is_empty():
		return
	if Engine.get_process_frames() <= _entry_skip_frame:
		return
	_entry_skip_frame = -1
	var h: Hauler = _pending_visuals.pop_front()
	if h.node != null and is_instance_valid(h.node) and h.core_mat == null and not _no_visuals:
		h.core_mat = _build_chassis(h.node, h)


func set_calm(value: bool) -> void:
	_calm = value


func set_cruise(value: float) -> void:
	_cruise = maxf(1.0, value)


func teardown() -> void:
	for h in _haulers:
		_clear_telegraph(h)
		if h.sensor != null and is_instance_valid(h.sensor):
			if h.body_cb.is_valid() and h.sensor.body_entered.is_connected(h.body_cb):
				h.sensor.body_entered.disconnect(h.body_cb)
			if h.area_cb.is_valid() and h.sensor.area_entered.is_connected(h.area_cb):
				h.sensor.area_entered.disconnect(h.area_cb)
			if not _exiting and h.sensor.get_parent() != null:
				h.sensor.get_parent().remove_child(h.sensor)
			h.sensor.queue_free()
		h.sensor = null
		h.body_cb = Callable()
		h.area_cb = Callable()
		if h.node != null and is_instance_valid(h.node):
			if h.node.is_in_group(GROUP_NAME):
				h.node.remove_from_group(GROUP_NAME)
			if not _exiting and h.node.get_parent() == self:
				remove_child(h.node)
			h.node.queue_free()
		h.node = null
		h.core_mat = null
		h.visual_parts.clear()
		h.visual_bases.clear()
		h.visual_tilt = Vector3.ZERO
	_haulers.clear()
	_pending_visuals.clear()
	_slams.clear()
	_cogs_paid = 0
	_scrap_paid = 0
	_harvested = 0
	_discharges = 0
	_enemies_struck = 0
	_player_hits = 0
	_last_discharge_source = ""
	_last_warn_seconds = 0.0
	_terrain = null
	_height_fn = Callable()
	_height_proxy = null
	_on_harvest = Callable()
	_on_player_hit = Callable()
	_on_warn = Callable()
	_on_discharge = Callable()


func prepare_reap() -> void:
	_pending_visuals.clear()
	set_process(false)
	for h in _haulers:
		if h.sensor != null and is_instance_valid(h.sensor):
			if h.body_cb.is_valid() and h.sensor.body_entered.is_connected(h.body_cb):
				h.sensor.body_entered.disconnect(h.body_cb)
			if h.area_cb.is_valid() and h.sensor.area_entered.is_connected(h.area_cb):
				h.sensor.area_entered.disconnect(h.area_cb)
		h.body_cb = Callable()
		h.area_cb = Callable()
	_haulers.clear()
	_slams.clear()
	_terrain = null
	_height_fn = Callable()
	_height_proxy = null
	_on_harvest = Callable()
	_on_player_hit = Callable()
	_on_warn = Callable()
	_on_discharge = Callable()


func _exit_tree() -> void:
	_exiting = true
	teardown()


func hauler_count() -> int:
	return _haulers.size()


func sensor_count() -> int:
	var n := 0
	for h in _haulers:
		if h.sensor != null and is_instance_valid(h.sensor):
			n += 1
	return n


func active_telegraph_count() -> int:
	var n := 0
	for h in _haulers:
		if h.telegraph != null and is_instance_valid(h.telegraph):
			n += 1
	return n


func hauler_nodes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for h in _haulers:
		if h.node != null and is_instance_valid(h.node):
			out.append(h.node)
	return out


func hauler_state(index: int) -> String:
	return _haulers[index].state if index >= 0 and index < _haulers.size() else ""


func hauler_position(index: int) -> Vector3:
	if index < 0 or index >= _haulers.size():
		return Vector3.ZERO
	var h := _haulers[index]
	return h.node.global_position if h.node != null and is_instance_valid(h.node) else h.home


func hauler_telegraph(index: int) -> Node3D:
	if index < 0 or index >= _haulers.size():
		return null
	var tele := _haulers[index].telegraph
	return tele if tele != null and is_instance_valid(tele) else null


# The park's haulers paid this much before the run was closed; their caps count it.
func paid_before(left: Variant) -> void:
	if left is Dictionary:
		_cogs_paid = int(left.get("cogs", 0))
		_scrap_paid = int(left.get("scrap", 0))


func loot_paid() -> Dictionary:
	return {"cogs": _cogs_paid, "scrap": _scrap_paid, "harvested": _harvested}


func discharge_stats() -> Dictionary:
	return {
		"discharges": _discharges,
		"enemies_struck": _enemies_struck,
		"player_hits": _player_hits,
		"source": _last_discharge_source,
		"warn_seconds": _last_warn_seconds,
	}


func note_slam(at: Vector3) -> void:
	_slams.append(at)


func note_world_hazard(at: Vector3, radius: float, cause := "world_hazard") -> int:
	if cause in SELF_FACTS:
		return 0
	var triggered := 0
	for h in _haulers:
		if h.state != "patrol" or h.cooldown_left > 0.0 or h.node == null or not is_instance_valid(h.node):
			continue
		var flat := Vector2(h.node.global_position.x - at.x, h.node.global_position.z - at.z).length()
		if flat <= radius + SENSOR_RADIUS:
			if _arm_discharge(h, cause):
				triggered += 1
	return triggered


func note_harpoon_fling(at: Vector3, cause := "harpoon_fling") -> int:
	var triggered := 0
	for h in _haulers:
		if h.state != "patrol" or h.cooldown_left > 0.0 or h.node == null or not is_instance_valid(h.node):
			continue
		var flat := Vector2(h.node.global_position.x - at.x, h.node.global_position.z - at.z).length()
		if flat <= HARPOON_TRIGGER_RADIUS:
			if _arm_discharge(h, cause):
				triggered += 1
	return triggered


func provoke(index: int, cause := "hostile_fire") -> bool:
	if index < 0 or index >= _haulers.size():
		return false
	return _arm_discharge(_haulers[index], cause)


func step(delta: float, ball_pos: Vector3, ball_vel: Vector3, cruise_override := -1.0) -> void:
	var live_cruise := cruise_override if cruise_override > 0.0 else _cruise
	var planar := Vector2(ball_vel.x, ball_vel.z).length()
	var slams := _slams.duplicate()
	_slams.clear()
	var tree := get_tree() if is_inside_tree() else null
	var shots: Array = tree.get_nodes_in_group("enemy_shot") if tree != null else []
	var live_threats: Array = []
	if tree != null:
		for threat in tree.get_nodes_in_group(Threat.GROUP):
			if not is_instance_valid(threat) or not threat.has_method("contains"):
				continue
			var live := false
			if threat.has_method("is_live"):
				live = bool(threat.call("is_live"))
			elif threat.get("progress") != null:
				live = float(threat.get("progress")) >= 1.0
			if live:
				live_threats.append(threat)
	var has_aggro_hazards := not shots.is_empty() or not live_threats.is_empty()
	for h in _haulers:
		if h.node == null or not is_instance_valid(h.node):
			continue
		if h.cooldown_left > 0.0:
			h.cooldown_left = maxf(0.0, h.cooldown_left - delta)
		match h.state:
			"patrol":
				_step_patrol(h, delta)
				if _check_harvest(h, ball_pos, planar, live_cruise, slams):
					continue
				if has_aggro_hazards:
					_check_cross_aggro(h, shots, live_threats)
			"warning":
				_step_warning(h, delta, ball_pos, ball_vel, planar, live_cruise)


func _step_patrol(h: Hauler, delta: float) -> void:
	h.phase += (PATROL_SPEED / maxf(PATROL_RADIUS, 1.0)) * delta
	var x := h.home.x + cos(h.phase) * PATROL_RADIUS
	var z := h.home.z + sin(h.phase) * PATROL_RADIUS
	var y := _ground_y(x, z)
	h.node.global_position = Vector3(x, y, z)
	h.node.rotation.y = -h.phase
	if not _no_visuals:
		var roll := sin(h.phase * 3.0) * PATROL_ROLL_RAD
		var pitch := cos(h.phase * 2.0) * PATROL_PITCH_RAD
		_apply_visual_pose(h, pitch, roll, 0.0)


func _apply_visual_pose(h: Hauler, pitch: float, roll: float, drop_y := 0.0) -> void:
	if _no_visuals or h.visual_parts.is_empty():
		return
	h.visual_tilt = Vector3(pitch, 0.0, roll)
	var tilt_basis := Basis.from_euler(Vector3(pitch, 0.0, roll))
	var xf := Transform3D(tilt_basis, POSE_PIVOT + Vector3(0.0, -drop_y, 0.0)) * Transform3D(Basis.IDENTITY, -POSE_PIVOT)
	for i in h.visual_parts.size():
		var part := h.visual_parts[i]
		if part != null and is_instance_valid(part):
			part.transform = xf * h.visual_bases[i]


func _check_harvest(h: Hauler, ball_pos: Vector3, planar: float, live_cruise: float, slams: Array) -> bool:
	var at := h.node.global_position
	var flat_dist := Vector2(ball_pos.x - at.x, ball_pos.z - at.z).length()
	var rammed := planar >= live_cruise * RAM_MIN_PER_CRUISE and flat_dist <= HARVEST_REACH and absf(ball_pos.y - at.y) <= 3.0
	var slammed := false
	for slam_at in slams:
		if (slam_at as Vector3).distance_to(at) <= SLAM_REACH:
			slammed = true
			break
	if not rammed and not slammed:
		return false
	_harvest(h)
	return true


func _harvest(h: Hauler) -> void:
	h.state = "harvested"
	_clear_telegraph(h)
	if h.sensor != null and is_instance_valid(h.sensor):
		h.sensor.monitoring = false
		h.sensor.monitorable = false
	if h.node != null and is_instance_valid(h.node):
		h.node.set_meta("surge_warning", false)
	if h.core_mat != null:
		h.core_mat.albedo_color = Palette.CHARCOAL
		h.core_mat.emission_enabled = false
	_apply_visual_pose(h, HARVEST_PITCH_RAD, HARVEST_ROLL_RAD, HARVEST_DROP_M)
	var cogs := mini(HARVEST_COGS, maxi(0, COG_CAP - _cogs_paid))
	var scrap := HARVEST_SCRAP
	_cogs_paid += cogs
	_scrap_paid += scrap
	_harvested += 1
	if _on_harvest.is_valid():
		_on_harvest.call({"id": h.id, "stencil": h.stencil, "at": h.node.global_position, "cogs": cogs, "scrap": scrap})


func _check_cross_aggro(h: Hauler, shots: Array, live_threats: Array) -> void:
	if h.cooldown_left > 0.0:
		return
	var at := h.node.global_position
	for shot in shots:
		if shot is Node3D and is_instance_valid(shot):
			var dist := Vector2((shot as Node3D).global_position.x - at.x, (shot as Node3D).global_position.z - at.z).length()
			if dist <= SENSOR_RADIUS:
				_arm_discharge(h, "hostile_fire")
				return
	for threat in live_threats:
		if threat == h.telegraph or not is_instance_valid(threat):
			continue
		if bool(threat.call("contains", at)):
			_arm_discharge(h, "world_hazard")
			return


func _arm_discharge(h: Hauler, cause: String) -> bool:
	if h.state != "patrol" or h.cooldown_left > 0.0 or h.node == null or not is_instance_valid(h.node):
		return false
	_clear_telegraph(h)
	h.state = "warning"
	h.warn_left = SURGE_WARN_S
	h.warn_elapsed = 0.0
	h.trigger_cause = cause
	h.node.set_meta("surge_warning", true)
	var terrain_ref: Variant = _terrain if _terrain != null else _height_proxy
	var tele := Telegraph.secondary_ring(self, terrain_ref, Threat.Type.INSTANT, h.node.global_position, SURGE_RADIUS, SURGE_WARN_S, SURGE_REACH)
	tele.warn_seconds = SURGE_WARN_S
	tele.mechanic_tag = "klaxon"
	tele.owner_voice = SURGE_SOURCE
	tele.set_meta("works_source", SURGE_SOURCE)
	tele.set_meta("striped_ground", true)
	h.telegraph = tele
	if h.core_mat != null:
		h.core_mat.albedo_color = Palette.AMBER
		h.core_mat.emission_enabled = true
		h.core_mat.emission = Palette.AMBER
		h.core_mat.emission_energy_multiplier = FlashGuard.emit(2.0)
	if _on_warn.is_valid():
		_on_warn.call({"id": h.id, "stencil": h.stencil, "at": h.node.global_position, "cause": cause, "warn_seconds": SURGE_WARN_S})
	return true


func _step_warning(h: Hauler, delta: float, ball_pos: Vector3, ball_vel: Vector3, planar: float, live_cruise: float) -> void:
	if h.telegraph == null or not is_instance_valid(h.telegraph):
		h.state = "patrol"
		return
	h.warn_elapsed += delta
	h.warn_left = maxf(0.0, h.warn_left - delta)
	h.telegraph.step(delta)
	if not _no_visuals:
		var tremor := sin(h.warn_elapsed * 28.0) * 0.035
		_apply_visual_pose(h, -0.04, tremor, 0.0)
	if h.warn_left > 0.0:
		return
	_discharge(h, ball_pos, ball_vel, planar, live_cruise)


func _discharge(h: Hauler, ball_pos: Vector3, _ball_vel: Vector3, planar: float, live_cruise: float) -> void:
	var tele := h.telegraph
	var origin := h.node.global_position
	var struck := {}
	var tree := get_tree() if is_inside_tree() else null
	var hit_count := 0
	if tree != null and tele != null and is_instance_valid(tele):
		hit_count = HazardHits.strike(tree, tele.contains, SURGE_SOURCE, SURGE_ENEMY_DAMAGE, SURGE_ENEMY_TOSS, struck,
			func(feet: Vector3) -> Vector3:
				var away := Vector3(feet.x - origin.x, 0.0, feet.z - origin.z)
				return (away.normalized() if away.length() > 0.05 else Vector3.FORWARD) + Vector3.UP * 0.35)
	_discharges += 1
	_enemies_struck += hit_count
	_last_discharge_source = SURGE_SOURCE
	_last_warn_seconds = h.warn_elapsed
	var stalled := planar < live_cruise * STALL_MAX_PER_CRUISE and SpeedTier.of(planar, live_cruise) < SpeedTier.CRUISE
	if not _calm and stalled and tele != null and is_instance_valid(tele) and tele.contains(ball_pos):
		_player_hits += 1
		var away := Vector3(ball_pos.x - origin.x, 0.0, ball_pos.z - origin.z)
		var dir := away.normalized() if away.length() > 0.05 else Vector3.FORWARD
		var toss := dir * SURGE_BALL_TOSS + Vector3.UP * SURGE_BALL_LIFT
		if _on_player_hit.is_valid():
			_on_player_hit.call(SURGE_BALL_DAMAGE, toss, SURGE_SOURCE)
	if _on_discharge.is_valid():
		_on_discharge.call({"id": h.id, "at": origin, "source": SURGE_SOURCE, "cause": h.trigger_cause,
			"warn_seconds": h.warn_elapsed, "enemies_struck": hit_count})
	_clear_telegraph(h)
	h.state = "patrol"
	h.cooldown_left = SURGE_COOLDOWN_S
	if h.node != null and is_instance_valid(h.node):
		h.node.set_meta("surge_warning", false)
	if h.core_mat != null:
		h.core_mat.albedo_color = Palette.ANCIENT
		h.core_mat.emission_enabled = true
		h.core_mat.emission = Palette.ANCIENT
		h.core_mat.emission_energy_multiplier = FlashGuard.emit(1.4)
	_apply_visual_pose(h, 0.0, 0.0, 0.0)


func _clear_telegraph(h: Hauler) -> void:
	if h.telegraph != null and is_instance_valid(h.telegraph):
		if not _exiting and h.telegraph.get_parent() == self:
			remove_child(h.telegraph)
		h.telegraph.queue_free()
	h.telegraph = null


func _spawn_hauler(index: int, at: Vector3, defer_visuals := false) -> void:
	var h := Hauler.new()
	h.stencil = STENCILS[index % STENCILS.size()]
	h.id = "works_hauler_%s" % h.stencil
	h.home = Vector3(at.x, _ground_y(at.x, at.z), at.z)
	h.phase = float(index) * (TAU / float(MAX_COUNT))
	var root_node := Node3D.new()
	root_node.name = "WorksHauler_%s" % h.stencil
	root_node.set_meta("allegiance", ALLEGIANCE)
	root_node.set_meta("machine_kind", MACHINE_KIND)
	root_node.set_meta("stencil", h.stencil)
	root_node.set_meta("surge_warning", false)
	root_node.add_to_group(GROUP_NAME)
	add_child(root_node)
	root_node.global_position = h.home
	if not _no_visuals:
		if defer_visuals:
			_pending_visuals.append(h)
		else:
			h.core_mat = _build_chassis(root_node, h)
	var sensor := Area3D.new()
	sensor.name = "Sensor"
	sensor.monitoring = true
	sensor.monitorable = true
	sensor.collision_layer = 0
	sensor.collision_mask = 0
	sensor.set_collision_mask_value(3, true)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = SENSOR_RADIUS
	shape.shape = sphere
	sensor.add_child(shape)
	root_node.add_child(sensor)
	h.body_cb = _on_sensor_body.bind(h)
	h.area_cb = _on_sensor_area.bind(h)
	sensor.body_entered.connect(h.body_cb)
	sensor.area_entered.connect(h.area_cb)
	h.node = root_node
	h.sensor = sensor
	_haulers.append(h)


func _build_chassis(parent: Node3D, h: Hauler) -> StandardMaterial3D:
	var cast_mat: StandardMaterial3D = _mesh_cache.get("cast_mat", null)
	if cast_mat == null:
		# Bright and dull enough that its panels show on the shade side too.
		cast_mat = Palette.solid(Palette.STEEL_RIM)
		cast_mat.metallic = 0.0
		cast_mat.roughness = 0.45
		cast_mat.vertex_color_use_as_albedo = true
		cast_mat.vertex_color_is_srgb = true
		_mesh_cache["cast_mat"] = cast_mat
	var steel_mat: StandardMaterial3D = _mesh_cache.get("steel_mat", null)
	if steel_mat == null:
		steel_mat = Palette.solid(Palette.STEEL)
		steel_mat.metallic = 0.55
		steel_mat.roughness = 0.5
		steel_mat.vertex_color_use_as_albedo = true
		steel_mat.vertex_color_is_srgb = true
		_mesh_cache["steel_mat"] = steel_mat
	var plate_mat: StandardMaterial3D = _mesh_cache.get("plate_mat", null)
	if plate_mat == null:
		plate_mat = Palette.solid(Palette.LEDGER_CREAM)
		plate_mat.metallic = 0.08
		plate_mat.roughness = 0.62
		plate_mat.vertex_color_use_as_albedo = true
		plate_mat.vertex_color_is_srgb = true
		_mesh_cache["plate_mat"] = plate_mat
	var core_mat := Palette.solid(Palette.ANCIENT, 1.4)
	core_mat.metallic = 0.15
	core_mat.roughness = 0.32
	core_mat.vertex_color_use_as_albedo = true
	core_mat.vertex_color_is_srgb = true

	var body := _register_visual(parent, h, "CastChassis", _mesh_cast_chassis(), cast_mat, Vector3(0.0, 0.75, 0.0))
	_register_visual(parent, h, "Bumper", _mesh_bumper(), steel_mat, Vector3(0.0, 0.35, 0.0))
	_register_visual(parent, h, "StencilPlate", _mesh_stencil_plate(h.stencil), plate_mat, Vector3(0.0, 1.29, 0.45))
	_register_visual(parent, h, "UraniumCore", _mesh_uranium_core(), core_mat, Vector3(0.0, 1.45, -0.35))
	_register_visual(parent, h, "UraniumSeam", _mesh_uranium_seam(), core_mat, body.position)
	return core_mat


static func _register_visual(parent: Node3D, h: Hauler, label: String, mesh: ArrayMesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	parent.add_child(part)
	h.visual_parts.append(part)
	h.visual_bases.append(part.transform)
	return part


func _mesh_cast_chassis() -> ArrayMesh:
	var cached: ArrayMesh = _mesh_cache.get("cast_chassis", null)
	if cached != null:
		return cached
	var s := _CastSculpt.new()
	s.chamfered(Vector3(0.0, -0.02, 0.0), Vector3(0.95, 0.44, 1.12), 0.14, Color.WHITE)
	s.tapered_slab(Vector3(0.0, -0.08, 1.16), Vector2(0.80, 0.16), Vector2(0.64, 0.08), 0.60, Color(0.94, 0.94, 0.94))
	s.chamfered(Vector3(0.0, 0.48, -0.78), Vector3(0.72, 0.22, 0.34), 0.09, Color(0.96, 0.96, 0.96))
	for sx in [-1.0, 1.0]:
		s.chamfered(Vector3(sx * 0.68, 0.42, -0.22), Vector3(0.22, 0.18, 0.78), 0.07, Color(0.92, 0.92, 0.92))
	s.chamfered(Vector3(0.0, 0.44, 0.45), Vector3(0.64, 0.08, 0.44), 0.04, Color(0.90, 0.90, 0.90))
	cached = s.commit()
	_mesh_cache["cast_chassis"] = cached
	return cached


func _mesh_bumper() -> ArrayMesh:
	var cached: ArrayMesh = _mesh_cache.get("bumper", null)
	if cached != null:
		return cached
	var s := _CastSculpt.new()
	s.chamfered(Vector3(0.0, 0.0, 0.0), Vector3(1.06, 0.14, 1.26), 0.06, Color.WHITE)
	for sz in [-1.0, 1.0]:
		s.chamfered(Vector3(0.0, 0.02, sz * 1.24), Vector3(0.86, 0.17, 0.14), 0.05, Color(0.93, 0.93, 0.93))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			s.chamfered(Vector3(sx * 0.92, 0.0, sz * 0.78), Vector3(0.22, 0.16, 0.28), 0.06, Color(0.88, 0.88, 0.88))
			s.oct_prism(Vector3(sx * 0.94, -0.15, sz * 0.78), 0.215, 0.215, 0.30, 0.04, Color(0.66, 0.68, 0.68), 0)
	cached = s.commit()
	_mesh_cache["bumper"] = cached
	return cached


func _mesh_stencil_plate(stencil: String) -> ArrayMesh:
	var key := "stencil_" + stencil
	var cached: ArrayMesh = _mesh_cache.get(key, null)
	if cached != null:
		return cached
	var s := _CastSculpt.new()
	var ink := Color(0.18, 0.20, 0.19, 1.0)
	s.chamfered(Vector3(0.0, 0.0, 0.0), Vector3(0.56, 0.045, 0.36), 0.02, Color.WHITE)
	s.chamfered(Vector3(0.0, 0.048, -0.22), Vector3(0.44, 0.012, 0.028), 0.006, ink)
	s.chamfered(Vector3(0.0, 0.048, 0.22), Vector3(0.44, 0.012, 0.028), 0.006, ink)
	var bars := 3 if stencil == "17" else (4 if stencil == "29" else 2)
	for i in bars:
		var t := (float(i) + 0.5) / float(bars)
		var x := lerpf(-0.34, 0.34, t)
		var w := 0.055 if i % 2 == 0 else 0.032
		s.chamfered(Vector3(x, 0.048, 0.0), Vector3(w, 0.014, 0.11), 0.006, ink)
	cached = s.commit()
	_mesh_cache[key] = cached
	return cached


func _mesh_uranium_core() -> ArrayMesh:
	var cached: ArrayMesh = _mesh_cache.get("uranium_core", null)
	if cached != null:
		return cached
	var s := _CastSculpt.new()
	s.oct_prism(Vector3(0.0, -0.20, 0.0), 0.46, 0.42, 0.24, 0.05, Color(0.92, 0.92, 0.92), 1)
	s.oct_prism(Vector3(0.0, 0.04, 0.0), 0.38, 0.36, 0.30, 0.04, Color.WHITE, 1)
	s.oct_prism(Vector3(0.0, 0.25, 0.0), 0.40, 0.28, 0.16, 0.04, Color(0.95, 0.95, 0.95), 1)
	cached = s.commit()
	_mesh_cache["uranium_core"] = cached
	return cached


func _mesh_uranium_seam() -> ArrayMesh:
	var cached: ArrayMesh = _mesh_cache.get("uranium_seam", null)
	if cached != null:
		return cached
	var s := _CastSculpt.new()
	for sx in [-1.0, 1.0]:
		s.chamfered(Vector3(sx * 0.945, 0.06, -0.05), Vector3(0.032, 0.042, 0.84), 0.012, Color.WHITE)
	s.chamfered(Vector3(0.0, 0.56, -0.78), Vector3(0.46, 0.035, 0.045), 0.012, Color.WHITE)
	cached = s.commit()
	_mesh_cache["uranium_seam"] = cached
	return cached


class _CastSculpt extends RefCounted:
	var tool := SurfaceTool.new()

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func commit() -> ArrayMesh:
		tool.index()
		return tool.commit()

	func tri(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, color: Color) -> void:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 0.0000001:
			return
		n = n.normalized()
		if n.dot((a + b + c) / 3.0 - inside) < 0.0:
			var swap := b
			b = c
			c = swap
			n = -n
		tool.set_color(color)
		tool.set_normal(n)
		tool.add_vertex(a)
		tool.add_vertex(c)
		tool.add_vertex(b)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, color: Color) -> void:
		tri(a, b, c, inside, color)
		tri(a, c, d, inside, color)

	func chamfered(centre: Vector3, half: Vector3, bevel: float, color: Color) -> void:
		var bv := minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.45)
		var strip := Color(color.r * 0.93, color.g * 0.93, color.b * 0.93, 1.0)
		var facet := Color(color.r * 0.87, color.g * 0.87, color.b * 0.87, 1.0)
		for axis in 3:
			for sign_a in [-1.0, 1.0]:
				var pts: Array[Vector3] = []
				for corner in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]:
					pts.append(centre + _face_point(half, bv, axis, sign_a, _on_face(corner, axis)))
				quad(pts[0], pts[1], pts[2], pts[3], centre, color)
		if bv <= 0.0:
			return
		for c_axis in 3:
			var a_axis := (c_axis + 1) % 3
			var b_axis := (c_axis + 2) % 3
			for sa in [-1.0, 1.0]:
				for sb in [-1.0, 1.0]:
					var p: Array[Vector3] = []
					for sc in [-1.0, 1.0]:
						p.append(centre + _face_point(half, bv, a_axis, sa, _axis_vec(a_axis, sa, b_axis, sb, c_axis, sc)))
					for sc in [1.0, -1.0]:
						p.append(centre + _face_point(half, bv, b_axis, sb, _axis_vec(a_axis, sa, b_axis, sb, c_axis, sc)))
					quad(p[0], p[1], p[2], p[3], centre, strip)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var corner := Vector3(sx, sy, sz)
					tri(centre + _face_point(half, bv, 0, sx, corner), centre + _face_point(half, bv, 1, sy, corner),
						centre + _face_point(half, bv, 2, sz, corner), centre, facet)

	func tapered_slab(centre: Vector3, bottom: Vector2, top: Vector2, height: float, color: Color) -> void:
		var y0 := -height * 0.5
		var y1 := height * 0.5
		var p: Array[Vector3] = []
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(centre + Vector3(corner.x * bottom.x, y0, corner.y * bottom.y))
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(centre + Vector3(corner.x * top.x, y1, corner.y * top.y))
		quad(p[0], p[1], p[2], p[3], centre, color)
		quad(p[4], p[5], p[6], p[7], centre, color)
		for i in 4:
			var j := (i + 1) % 4
			quad(p[i], p[j], p[j + 4], p[i + 4], centre, color)

	func oct_prism(centre: Vector3, bottom_r: float, top_r: float, height: float, bevel: float, color: Color, axis := 1) -> void:
		var half_h := height * 0.5
		var bv := minf(bevel, minf(half_h * 0.45, minf(bottom_r, top_r) * 0.45))
		var strip := Color(color.r * 0.92, color.g * 0.92, color.b * 0.92, 1.0)
		var ys: Array[float] = [-half_h, -half_h + bv, half_h - bv, half_h]
		var rs: Array[float] = [maxf(0.02, bottom_r - bv), bottom_r, top_r, maxf(0.02, top_r - bv)]
		var rings: Array = []
		for k in 4:
			var ring: Array[Vector3] = []
			for i in 8:
				var a := (float(i) + 0.5) * (TAU / 8.0)
				var u := cos(a) * rs[k]
				var v := sin(a) * rs[k]
				var pt := Vector3(ys[k], u, v) if axis == 0 else Vector3(u, ys[k], v)
				ring.append(centre + pt)
			rings.append(ring)
		var bot_c := centre + (Vector3(-half_h, 0.0, 0.0) if axis == 0 else Vector3(0.0, -half_h, 0.0))
		var top_c := centre + (Vector3(half_h, 0.0, 0.0) if axis == 0 else Vector3(0.0, half_h, 0.0))
		for i in 8:
			var j := (i + 1) % 8
			tri(bot_c, rings[0][i], rings[0][j], centre, color)
			tri(top_c, rings[3][i], rings[3][j], centre, color)
			quad(rings[0][i], rings[0][j], rings[1][j], rings[1][i], centre, strip)
			quad(rings[1][i], rings[1][j], rings[2][j], rings[2][i], centre, color)
			quad(rings[2][i], rings[2][j], rings[3][j], rings[3][i], centre, strip)

	static func _on_face(corner: Vector3, axis: int) -> Vector3:
		match axis:
			0:
				return Vector3(1.0, corner.x, corner.y)
			1:
				return Vector3(corner.x, 1.0, corner.y)
		return Vector3(corner.x, corner.y, 1.0)

	static func _axis_vec(a_axis: int, sa: float, b_axis: int, sb: float, c_axis: int, sc: float) -> Vector3:
		var v := Vector3.ZERO
		v[a_axis] = sa
		v[b_axis] = sb
		v[c_axis] = sc
		return v

	static func _face_point(half: Vector3, bv: float, axis: int, sign_a: float, s: Vector3) -> Vector3:
		var p := Vector3.ZERO
		for k in 3:
			if k == axis:
				p[k] = sign_a * half[k]
			else:
				p[k] = s[k] * (half[k] - bv)
		return p


func _on_sensor_body(body: Node3D, h: Hauler) -> void:
	if body != null and is_instance_valid(body) and body.is_in_group("enemy_shot"):
		_arm_discharge(h, "hostile_fire")


func _on_sensor_area(area: Area3D, h: Hauler) -> void:
	if area != null and is_instance_valid(area) and (area.is_in_group("enemy_shot") or area.is_in_group(Threat.GROUP)):
		_arm_discharge(h, "hostile_fire")


# How far from its beacon the fight at a landmark goes. The boss reaches reach_m from every place he stands, not from
# the beacon, and what he guards, the dock and the gates, is part of his ground.
static func fight_ground_m(landmark: Dictionary) -> float:
	var out := LANDMARK_CLEAR_M
	var beacon := _flat_point(landmark.get("beacon"))
	if not beacon.is_finite():
		return out
	var reach := float(landmark.get("reach_m", 0.0))
	out = maxf(out, reach)
	var warden: Dictionary = landmark.get("warden", {})
	for post in [warden.get("anchor")] + (warden.get("path", []) as Array):
		var at := _flat_point(post)
		if at.is_finite():
			out = maxf(out, at.distance_to(beacon) + reach)
	for place in [landmark.get("bay_dock", {})] + (landmark.get("gate_slots", []) as Array):
		var at := _flat_point((place as Dictionary).get("at"))
		if at.is_finite():
			out = maxf(out, at.distance_to(beacon))
	return out


# A park row writes a place as [x, z] or [x, y, z].
static func _flat_point(row: Variant) -> Vector2:
	if not row is Array or row.size() < 2:
		return Vector2.INF
	return Vector2(float(row[0]), float(row[-1]))


func _pick_park_spots(stage_seed: int, stage: int, map: Variant) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if map == null or not ("park" in map) or (map.park as Dictionary).is_empty():
		return out
	var park: Dictionary = map.park
	var rect: Rect2 = map.play_rect if "play_rect" in map else Rect2(-120.0, -120.0, 240.0, 240.0)
	var spawn_arr: Array = park.get("spawn", {}).get("at", [0.0, 0.0]) as Array
	var spawn := Vector2(float(spawn_arr[0]), float(spawn_arr[1])) if spawn_arr.size() >= 2 else Vector2.ZERO
	var mark: Dictionary = park.get("landmark", {})
	var landmark := _flat_point(mark.get("beacon", [0.0, 0.0]))
	var landmark_clear := fight_ground_m(mark) + TRUCK_REACH_M
	var sub_rng := RandomNumberGenerator.new()
	sub_rng.seed = hash("neutral_works") ^ stage_seed ^ (stage * 7919)
	var want := MIN_COUNT + int(sub_rng.randi() % (MAX_COUNT - MIN_COUNT + 1))
	var lo := rect.position + Vector2.ONE * RECT_MARGIN_M
	var hi := rect.end - Vector2.ONE * RECT_MARGIN_M
	if hi.x <= lo.x:
		lo.x = rect.position.x
		hi.x = rect.end.x
	if hi.y <= lo.y:
		lo.y = rect.position.y
		hi.y = rect.end.y
	var chosen: Array[Vector2] = []
	var sky: float = map.sky_below() if map is Object and map.has_method("sky_below") else -INF
	var free := func(at: Vector2) -> bool:
		if at.distance_to(spawn) < SPAWN_CLEAR_M or (landmark.is_finite() and at.distance_to(landmark) < landmark_clear):
			return false
		for prev in chosen:
			if at.distance_to(prev) < PAIR_CLEAR_M:
				return false
		return sky == -INF or _on_deck(at, sky)
	for _attempt in TRIES if sky == -INF else TRIES_OPEN_SKY:
		if chosen.size() >= want:
			break
		var cand := Vector2(sub_rng.randf_range(lo.x, hi.x), sub_rng.randf_range(lo.y, hi.y))
		if free.call(cand):
			chosen.append(cand)
	# A park with no room left outside the fight keeps fewer trucks.
	if sky == -INF and chosen.size() < MIN_COUNT:
		for i in FALLBACK_SIDE * FALLBACK_SIDE:
			var cell := Vector2(i % FALLBACK_SIDE, i / FALLBACK_SIDE) + Vector2.ONE * 0.5
			var spot := lo + (hi - lo) * cell / FALLBACK_SIDE
			if free.call(spot):
				chosen.append(spot)
				if chosen.size() >= MIN_COUNT:
					break
	for p in chosen:
		out.append(Vector3(p.x, _ground_y(p.x, p.y), p.y))
	return out


# Its whole round stays on one deck.
func _on_deck(at: Vector2, sky: float) -> bool:
	var level := _ground_y(at.x, at.y)
	if level < sky:
		return false
	for i in 8:
		var spot := at + Vector2.from_angle(TAU * i / 8.0) * (PATROL_RADIUS + PATROL_EDGE_M)
		if absf(_ground_y(spot.x, spot.y) - level) > PATROL_LEVEL_M:
			return false
	return true


func _ground_y(x: float, z: float) -> float:
	return float(_height_fn.call(x, z)) if _height_fn.is_valid() else 0.0
