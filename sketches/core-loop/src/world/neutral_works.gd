extends Node3D

const Palette := preload("res://src/core/palette.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")

const ALLEGIANCE := "neutral"
const MACHINE_KIND := "works_utility_hauler"
const SURGE_SOURCE := "works_surge"
const GROUP_NAME := "neutral_works"
const STENCILS := ["04", "17", "29"]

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
const LANDMARK_CLEAR_M := 28.0
const PAIR_CLEAR_M := 22.0
const RECT_MARGIN_M := 18.0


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


var _haulers: Array[Hauler] = []
var _terrain: Object = null
var _height_fn := Callable()
var _height_proxy: HeightProxy = null
var _on_harvest := Callable()
var _on_player_hit := Callable()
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


func build(stage_seed: int, stage: int, map: Variant, config := {}) -> int:
	teardown()
	_exiting = false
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
	for i in spots.size():
		_spawn_hauler(i, spots[i])
	return _haulers.size()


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
	_haulers.clear()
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
				_check_cross_aggro(h)
			"warning":
				_step_warning(h, delta, ball_pos, ball_vel, planar, live_cruise)


func _step_patrol(h: Hauler, delta: float) -> void:
	h.phase += (PATROL_SPEED / maxf(PATROL_RADIUS, 1.0)) * delta
	var x := h.home.x + cos(h.phase) * PATROL_RADIUS
	var z := h.home.z + sin(h.phase) * PATROL_RADIUS
	var y := _ground_y(x, z)
	h.node.global_position = Vector3(x, y, z)
	h.node.rotation.y = -h.phase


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
	if h.core_mat != null:
		h.core_mat.albedo_color = Palette.CHARCOAL
		h.core_mat.emission_enabled = false
	var cogs := mini(HARVEST_COGS, maxi(0, COG_CAP - _cogs_paid))
	var scrap := HARVEST_SCRAP
	_cogs_paid += cogs
	_scrap_paid += scrap
	_harvested += 1
	if _on_harvest.is_valid():
		_on_harvest.call({"id": h.id, "stencil": h.stencil, "at": h.node.global_position, "cogs": cogs, "scrap": scrap})


func _check_cross_aggro(h: Hauler) -> void:
	if h.cooldown_left > 0.0 or not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	var at := h.node.global_position
	for shot in tree.get_nodes_in_group("enemy_shot"):
		if shot is Node3D and is_instance_valid(shot):
			var dist := Vector2((shot as Node3D).global_position.x - at.x, (shot as Node3D).global_position.z - at.z).length()
			if dist <= SENSOR_RADIUS:
				_arm_discharge(h, "hostile_fire")
				return
	for threat in tree.get_nodes_in_group(Threat.GROUP):
		if threat == h.telegraph or not is_instance_valid(threat) or not threat.has_method("contains"):
			continue
		var live := false
		if threat.has_method("is_live"):
			live = bool(threat.call("is_live"))
		elif threat.get("progress") != null:
			live = float(threat.get("progress")) >= 1.0
		if live and bool(threat.call("contains", at)):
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
		h.core_mat.emission_energy_multiplier = 2.0
	return true


func _step_warning(h: Hauler, delta: float, ball_pos: Vector3, ball_vel: Vector3, planar: float, live_cruise: float) -> void:
	if h.telegraph == null or not is_instance_valid(h.telegraph):
		h.state = "patrol"
		return
	h.warn_elapsed += delta
	h.warn_left = maxf(0.0, h.warn_left - delta)
	h.telegraph.step(delta)
	if h.warn_left > 0.0:
		return
	_discharge(h, ball_pos, ball_vel, planar, live_cruise)


func _discharge(h: Hauler, ball_pos: Vector3, ball_vel: Vector3, planar: float, live_cruise: float) -> void:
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
			_on_player_hit.call(SURGE_BALL_DAMAGE, ball_vel + toss, SURGE_SOURCE)
	if _on_discharge.is_valid():
		_on_discharge.call({"id": h.id, "at": origin, "source": SURGE_SOURCE, "cause": h.trigger_cause,
			"warn_seconds": h.warn_elapsed, "enemies_struck": hit_count})
	_clear_telegraph(h)
	h.state = "patrol"
	h.cooldown_left = SURGE_COOLDOWN_S
	if h.core_mat != null:
		h.core_mat.albedo_color = Palette.ANCIENT
		h.core_mat.emission_enabled = true
		h.core_mat.emission = Palette.ANCIENT
		h.core_mat.emission_energy_multiplier = 1.4


func _clear_telegraph(h: Hauler) -> void:
	if h.telegraph != null and is_instance_valid(h.telegraph):
		if not _exiting and h.telegraph.get_parent() == self:
			remove_child(h.telegraph)
		h.telegraph.queue_free()
	h.telegraph = null


func _spawn_hauler(index: int, at: Vector3) -> void:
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
	root_node.add_to_group(GROUP_NAME)
	add_child(root_node)
	root_node.global_position = h.home
	if not _no_visuals:
		h.core_mat = _build_chassis(root_node)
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


func _build_chassis(parent: Node3D) -> StandardMaterial3D:
	var cast_mat := Palette.solid(Palette.CHARCOAL)
	cast_mat.metallic = 0.65
	cast_mat.roughness = 0.45
	var steel_mat := Palette.solid(Palette.STEEL)
	steel_mat.metallic = 0.55
	steel_mat.roughness = 0.5
	var brass_mat := Palette.solid(Palette.BRASS)
	brass_mat.metallic = 0.5
	brass_mat.roughness = 0.4
	var core_mat := Palette.solid(Palette.ANCIENT, 1.4)
	var body := MeshInstance3D.new()
	body.name = "CastChassis"
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.9, 1.0, 2.3)
	body.mesh = body_mesh
	body.material_override = cast_mat
	body.position = Vector3(0.0, 0.75, 0.0)
	parent.add_child(body)
	var bumper := MeshInstance3D.new()
	bumper.name = "Bumper"
	var bumper_mesh := BoxMesh.new()
	bumper_mesh.size = Vector3(2.15, 0.34, 2.55)
	bumper.mesh = bumper_mesh
	bumper.material_override = steel_mat
	bumper.position = Vector3(0.0, 0.35, 0.0)
	parent.add_child(bumper)
	var plate := MeshInstance3D.new()
	plate.name = "StencilPlate"
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(1.1, 0.08, 0.7)
	plate.mesh = plate_mesh
	plate.material_override = brass_mat
	plate.position = Vector3(0.0, 1.29, 0.45)
	parent.add_child(plate)
	var core := MeshInstance3D.new()
	core.name = "UraniumCore"
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.38
	core_mesh.bottom_radius = 0.44
	core_mesh.height = 0.65
	core.mesh = core_mesh
	core.material_override = core_mat
	core.position = Vector3(0.0, 1.45, -0.35)
	parent.add_child(core)
	return core_mat


func _on_sensor_body(body: Node3D, h: Hauler) -> void:
	if body != null and is_instance_valid(body) and body.is_in_group("enemy_shot"):
		_arm_discharge(h, "hostile_fire")


func _on_sensor_area(area: Area3D, h: Hauler) -> void:
	if area != null and is_instance_valid(area) and (area.is_in_group("enemy_shot") or area.is_in_group(Threat.GROUP)):
		_arm_discharge(h, "hostile_fire")


func _pick_park_spots(stage_seed: int, stage: int, map: Variant) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if map == null or not ("park" in map) or (map.park as Dictionary).is_empty():
		return out
	var park: Dictionary = map.park
	var rect: Rect2 = map.play_rect if "play_rect" in map else Rect2(-120.0, -120.0, 240.0, 240.0)
	var spawn_arr: Array = park.get("spawn", {}).get("at", [0.0, 0.0]) as Array
	var spawn := Vector2(float(spawn_arr[0]), float(spawn_arr[1])) if spawn_arr.size() >= 2 else Vector2.ZERO
	var beacon_arr: Array = park.get("landmark", {}).get("beacon", [0.0, 0.0]) as Array
	var landmark := Vector2(float(beacon_arr[0]), float(beacon_arr[1])) if beacon_arr.size() >= 2 else Vector2.INF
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
	for _attempt in 48:
		if chosen.size() >= want:
			break
		var cand := Vector2(sub_rng.randf_range(lo.x, hi.x), sub_rng.randf_range(lo.y, hi.y))
		if cand.distance_to(spawn) < SPAWN_CLEAR_M:
			continue
		if landmark.is_finite() and cand.distance_to(landmark) < LANDMARK_CLEAR_M:
			continue
		var clear := true
		for prev in chosen:
			if cand.distance_to(prev) < PAIR_CLEAR_M:
				clear = false
				break
		if clear:
			chosen.append(cand)
	while chosen.size() < MIN_COUNT:
		var angle := float(chosen.size()) * (TAU / float(MIN_COUNT))
		var fallback := rect.get_center() + Vector2(cos(angle), sin(angle)) * minf(rect.size.x, rect.size.y) * 0.25
		chosen.append(fallback)
	for p in chosen:
		out.append(Vector3(p.x, _ground_y(p.x, p.y), p.y))
	return out


func _ground_y(x: float, z: float) -> float:
	return float(_height_fn.call(x, z)) if _height_fn.is_valid() else 0.0
