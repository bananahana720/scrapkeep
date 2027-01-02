extends "res://src/combat/creature_counter.gd"

const FloorRule := preload("res://src/combat/floor_rule.gd")
const Spoil := preload("res://src/combat/burrower_spoil.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")

const HP := 45.0
const BURST_RADIUS := 2.6
const LEAD := 0.5
const MARKER_RADIUS := 1.6
const BURST_DAMAGE := 10.0
const POP := 9.0
const SHOVE := 3.0
const SINK := 3.0
const TUNNEL_SPEED := 4.5
const SETTLED_M := 0.1
const WARN := 1.0
const BURST_REACH := 18.0
const PRIMARY_LIVE := 1.2

# A ball at cruise or faster is gone before it gets there. So it goes where that ball will be, and its ring stands there
# for so long first: whoever reads the ground steers round it, jumps it or slams it.
const HEAD_OFF_WARN := 1.2
const HEAD_OFF_REACH := 30.0
# The spot must lie on the ball's own floor, no more than this over or under it.
const HEAD_OFF_STEP := 4.0
# One of them at a time heads a ball off, and the next only once that one may strike again.
const HEADING_OFF := &"burrowers_heading_off"

const WALL_SKIM_WARN := 0.9
const WALL_SKIM_LIVE := 1.1
const WALL_SKIM_LENGTH := 16.0
const WALL_SKIM_WIDTH := 2.8
const WALL_SKIM_DAMAGE := 9.0
const WALL_SKIM_SHOVE := 5.0
const WALL_SKIM_ARC_H := 4.5
const AIRBORNE_PIN_RADIUS := 3.2
# Freshly turned earth tones (darker desaturated grey-brown than the road, never orange).
const EARTH_TONES := {"park_pit": Color("5e544b"), "park_sinkhole": Color("353230")}
const EARTH_FALLBACK := Color("5a5149")
static var _earth_mats := {}


static func reset_for_tests() -> void:
	_earth_mats.clear()

var hidden := true
var bursts := 0
var slam_kills := 0
var wall_skims := 0
var airborne_pins := 0
var airborne_skim := false
var next_attack := ""
var last_pin := {}
var _ring_had_ball := false
var _wall_skim := false
var _tunnel_from := Vector3.ZERO
var _tick_from := Vector3.ZERO
var _skim_origin := Vector3.ZERO
var _skim_dir := Vector3.FORWARD
var _skim_hit := false
var _marker: MeshInstance3D
var _marker_lip := -1
var _pose_clock := 0.0
var _surfaced := false
var _dived := false
var _spoil: Spoil
var _claws: Forge.Assembly
var _marker_y := 0.0


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	if _marker == null:
		_build_marker()
		_marker_y = _marker.position.y
		_claws = Forge.cluster(_visual_parent(), "BreachClaws", 6, Palette.SODIUM)
		_spoil = Spoil.new(self)
		if machine != null:
			_spoil.use_earth_clods(_earth_material())
	remove_from_group(HEADING_OFF)
	_surfaced = false
	_dived = false
	_pose_clock = 0.0
	_set_hidden(true)
	if _reaction_bus != null:
		_reaction_bus.slammed.connect(_on_slammed)


# The exposed hull only appears during an attack. The distance model is
# the closed claws and the ground plate, which stays outside the recoil pivot.
func crowd_model_root() -> Node3D:
	return self


func set_proxy_rendered(proxied: bool) -> void:
	super(proxied and hidden)
	if _marker != null:
		_marker.visible = hidden and not is_proxy_rendered()
	if _spoil != null and is_proxy_rendered():
		_spoil.hide()


func set_lod_tier(next_tier: int) -> void:
	super(next_tier)
	if hidden:
		set_collision_layer_value(3, false)


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	weight = 1.4
	walk_speed = TUNNEL_SPEED
	warn_seconds = WARN
	live_seconds = 1.2
	rest_seconds = 3.0
	attack_range = BURST_REACH


func _build_marker() -> void:
	if EnemyClips.has_machine(kind):
		# Low bulging ground hump (matte freshly turned park earth, zero ink outline, skirt sunk -0.35 m below ground).
		_marker = MeshInstance3D.new()
		_marker.name = "BurrowMarker"
		_marker.mesh = _earth_hump_mesh(2.05, 0.42, 0.35)
		_marker.mesh.set_meta("ink_hull", false)
		_marker.material_override = _earth_material()
		_marker.position.y = -half_height
		_marker.top_level = false
		_marker.set_meta(BodyPixels.GROUND, true)
		add_child(_marker)
		return
	for part in _parts():
		if part.name == "BurrowMarker":
			_marker = MeshInstance3D.new()
			_marker.name = part.name
			_marker.mesh = part.mesh
			_marker.transform = part.xform
			_marker.material_override = _material
			add_child(_marker)
			_marker_lip = _marker.find_blend_shape_by_name("MarkerWorkingLip")
			return
	_marker = MeshInstance3D.new()
	_marker.name = "BurrowMarker"
	_marker.mesh = EnemyBossCraft.burrow_marker_mesh(MARKER_RADIUS, 0.05)
	var marker_mat := StandardMaterial3D.new()
	marker_mat.albedo_color = Palette.CHARCOAL
	marker_mat.roughness = 0.72
	marker_mat.metallic = 0.24
	Palette.surface_grain(marker_mat)
	_marker.material_override = marker_mat
	_marker.position.y = -half_height
	_marker.top_level = false
	add_child(_marker)


func _build_tool() -> void:
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		if machine != null and machine.skin != null:
			machine.skin.name = "BurrowBody"
		if _spoil != null:
			_spoil.use_earth_clods(_earth_material())
		return
	for part in _parts():
		if part.name == "BurrowHull":
			_crew.free()
			_crew = MeshInstance3D.new()
			_crew.name = "BurrowBody"
			_crew.mesh = part.mesh
			_crew.transform = part.xform
			_base_color = Color.WHITE
			_material.albedo_color = _base_color
			_material.vertex_color_use_as_albedo = true
			Palette.machine_grain(_material)
			_crew.set_surface_override_material(part.flash, _material)
			_visual_parent().add_child(_crew)
			return


static func _earth_hump_mesh(radius: float, peak: float, sink: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 6
	var segs := 18
	for r in rings:
		var f0 := float(r) / rings
		var f1 := float(r + 1) / rings
		for s in segs:
			var a0 := float(s) / segs * TAU
			var a1 := float(s + 1) / segs * TAU
			var p00 := _hump_pt(f0, a0, radius, peak, sink)
			var p10 := _hump_pt(f1, a0, radius, peak, sink)
			var p11 := _hump_pt(f1, a1, radius, peak, sink)
			var p01 := _hump_pt(f0, a1, radius, peak, sink)
			for p: Vector3 in [p00, p11, p01, p00, p10, p11]:
				var shade := 0.86 + 0.14 * clampf(p.y / maxf(peak, 0.01), -0.6, 1.0)
				st.set_color(Color(shade, shade, shade, 1.0))
				st.set_uv(Vector2(p.x, p.z))
				st.set_uv2(Vector2(12.5 / 16.0, 0.0))
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()


# What it leaves on the ground as it goes down.
func warm_later() -> Array[Node3D]:
	return [Spoil.warm_clod(_earth_material())]


func _earth_material() -> StandardMaterial3D:
	var map_id := String(terrain.park.get("map", "")) if terrain != null and "park" in terrain and terrain.park is Dictionary else ""
	var tone: Color = EARTH_TONES.get(map_id, EARTH_FALLBACK)
	var key := tone.to_html(false)
	if not _earth_mats.has(key):
		var mat := Palette.solid(tone, 0.0).duplicate() as StandardMaterial3D
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.96
		mat.metallic = 0.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		Palette.surface_grain(mat)
		_earth_mats[key] = mat
	return _earth_mats[key]


static func _hump_pt(frac: float, angle: float, radius: float, peak: float, sink: float) -> Vector3:
	var r := radius * frac
	var lump := (1.0 - frac * frac) * (0.055 * sin(angle * 5.0) + 0.045 * cos(angle * 3.0 + frac * 2.5))
	var y := lerpf(peak, -sink, pow(frac, 1.75)) + lump
	return Vector3(cos(angle) * r, y, sin(angle) * r)


static func warm_model() -> void:
	_parts()


static func _parts() -> Array:
	return EnemyCasting.parts("res://assets/models/world_two/enemy_burrower.glb", "burrower")


func _fitting_parent() -> Node3D:
	return _crew


func _floor_point(point: Vector3) -> Vector3:
	point.y = Telegraph.ground_under(terrain, point) if terrain != null else point.y - half_height
	return point


func _tunnel(progress: float, motion: float) -> void:
	if not is_inside_tree() or is_proxy_rendered():
		if _spoil != null:
			_spoil.hide()
		return
	var point := _floor_point(global_position)
	var age := _t if _surfaced else -1.0
	_spoil.pose(point, _pose_clock, progress, age, _t if _dived and phase == Phase.ROAM else -1.0, motion)
	_claws.visible = hidden or (_surfaced and age < 0.28 and motion > 0.0)
	if not _claws.visible:
		return
	var burst := smoothstep(0.08, 0.28, age)
	var snap := smoothstep(0.0, 0.08, age) - burst
	var rise := smoothstep(0.43, 1.0, progress) if hidden else 1.0 - burst
	var spin := Basis(Vector3.UP, (_pose_clock * 0.57 + (progress if hidden else 1.0) * 1.6 + snap * 0.54) * motion)
	if phase == Phase.ROAM:
		# Bake the closed claws below the hump peak so only the earth mound shows while travelling.
		_claws.transform = Transform3D(spin, Vector3.DOWN * (half_height / body_size + (0.95 if machine != null else 0.61)))
	else:
		# Only reveal claw tips right as the burrower is about to erupt (progress > 0.55).
		var tip_rise := smoothstep(0.55, 1.0, progress) if (hidden and machine != null) else rise
		var depth := -0.95 if (machine != null and hidden and progress <= 0.55) else (-0.61 + 0.51 * tip_rise - burst * 0.55)
		_claws.global_transform = Transform3D(spin.scaled(Vector3.ONE * body_size), point + Vector3.UP * depth * body_size)
	for index in 6:
		var turn := Basis(Vector3.UP, TAU * index / 6.0)
		var angle := -0.16 + 0.46 * rise + 0.62 * snap - 1.27 * burst
		var at := turn * Vector3(1.06 + burst * 0.79, 0.06 * sin(_pose_clock * 8.0 + index) * motion, 0.0)
		_claws.place(index, Transform3D(turn * Basis(Vector3.BACK, angle), at))


func _pose() -> void:
	var progress := clampf(_warn_progress(), 0.0, 1.0) if phase == Phase.WARN else 0.0
	if _marker != null and _marker_lip >= 0:
		_marker.set_blend_shape_value(_marker_lip, progress)
	var motion := _creature_motion()
	_tunnel(progress, motion)
	if motion <= 0.0:
		if _marker != null:
			_marker.position.y = _marker_y
			_marker.scale = Vector3.ONE
			_marker.rotation.y = 0.0
		if _crew != null:
			_crew.position.y = -SINK if hidden else 0.0
			_crew.rotation = Vector3.ZERO
			_crew.scale = Vector3.ONE
		return
	if _marker != null and _marker.visible:
		var pulse := 1.0 + (0.04 * sin(_pose_clock * 4.5) + 0.10 * progress * progress) * motion
		_marker.rotation.y = (0.35 * _pose_clock + 0.9 * progress * progress) * motion
		_marker.scale = Vector3(pulse, 1.0 + 0.25 * progress * motion, pulse)
		_marker.position.y = _marker_y + (half_height / body_size + _marker_y) * (_marker.scale.y - 1.0)
	if _crew != null and not hidden:
		if _surfaced and _t < 0.28:
			var u := _t / 0.28
			_crew.position.y = (-1.55 * (1.0 - smoothstep(0.0, 0.42, u)) + 0.54 * sin(u * PI)) * motion
			var stretch := 1.0 + (0.28 * sin(u * PI) - 0.13 * sin(u * TAU) * (1.0 - u)) * motion
			var inv := 1.0 / sqrt(maxf(stretch, 0.5))
			_crew.scale = Vector3(inv, stretch, inv)
		else:
			var dive := smoothstep(live_seconds - 0.19, live_seconds, _t) * motion if _surfaced else 0.0
			_crew.position.y = -0.56 * dive
			_crew.scale = Vector3(1.0 + 0.15 * dive, 1.0 - 0.29 * dive, 1.0 + 0.15 * dive)
		if airborne_skim:
			var frac := clampf(_t / maxf(WALL_SKIM_LIVE, 0.05), 0.0, 1.0)
			_crew.rotation.x = deg_to_rad(lerpf(-34.0, 34.0, frac)) * motion
			_crew.rotation.z = deg_to_rad(13.0 * sin(_pose_clock * 14.0)) * motion
		else:
			_crew.rotation.x = deg_to_rad(-12.0 * sin(_pose_clock * 6.0)) * motion
			_crew.rotation.z = deg_to_rad(5.0 * cos(_pose_clock * 4.5)) * motion
	elif _crew != null:
		_crew.rotation = Vector3.ZERO
		_crew.scale = Vector3.ONE
	elif machine != null and machine.skin != null:
		var dive := smoothstep(live_seconds - 0.19, live_seconds, _t) * motion if (not hidden and _surfaced and _t >= 0.28) else 0.0
		machine.skin.scale = Vector3(1.0 + 0.15 * dive, 1.0 - 0.29 * dive, 1.0 + 0.15 * dive)


# The hidden hull follows the travelling spoil. It is already seated
# at the ring when the warning ends and the collision layer comes back.
func _move_body(delta: float, desired: Vector3) -> void:
	if phase == Phase.WARN and not _wall_skim and telegraph() != null:
		_follow_ring(telegraph(), _warn_progress())
		return
	super(delta, desired)


# Only its way to the ring is its own.
func _moves_own_way() -> bool:
	return phase != Phase.ROAM


func _follow_ring(ring: Node3D, progress: float) -> void:
	var f := smoothstep(0.0, 0.83, progress)
	var point := _tunnel_from.lerp(ring.center, f)
	global_position = _floor_point(point) + Vector3.UP * half_height


func _step_counter(delta: float, tick_dt: float) -> void:
	_pose_clock += delta
	_tick_from = global_position
	super(delta, tick_dt)


func _set_hidden(value: bool) -> void:
	hidden = value
	collision_layer = 0
	if not value:
		set_collision_layer_value(3, true)
	if _crew != null:
		_crew.position.y = -SINK if value else 0.0
		_crew.visible = not value
	if machine != null and machine.skin != null:
		machine.skin.visible = not value
	if is_instance_valid(_elite_cue):
		var crown := _elite_cue.get_node_or_null("AffixCrown") as Node3D
		if crown != null:
			crown.visible = not value
	if _marker != null:
		_marker.visible = value and not is_proxy_rendered()
		_tunnel(0.0, 0.0)


# A body that is solid in the tick it is set down strikes with the speed of that step. The hull that came up a stretch on
# is there to see at once, and to touch one tick later, when it stands.
func _be_solid_next_tick() -> void:
	set_collision_layer_value(3, false)
	get_tree().physics_frame.connect(_stand_solid, CONNECT_ONE_SHOT)


func _stand_solid() -> void:
	if not hidden and not is_dead():
		set_collision_layer_value(3, true)


# It only goes for a ball on the floor.
func _wants_attack(to_ball: Vector3) -> bool:
	remove_from_group(HEADING_OFF)
	var player = _player()
	if player == null or not FloorRule.on_floor(player.state):
		return false
	if _is_fast():
		return not get_tree().get_nodes_in_group(HEADING_OFF).any(func(other: Node) -> bool: return other.call(&"has_the_turn")) and _reaches(_crossing())
	return to_ball.length() <= attack_range


# One that is held or hauls something may strike again and does not ask: it keeps nobody waiting.
func has_the_turn() -> bool:
	return phase != Phase.ROAM or _rest > 0.0


func _is_fast() -> bool:
	return _player() != null and _player().speed_tier() >= SpeedTier.CRUISE


# Where a ball that keeps its speed and its turn will be when the ring is full.
func _crossing() -> Vector3:
	return _floor_point(PackPressure.predict(target, HEAD_OFF_WARN))


func _reaches(spot: Vector3) -> bool:
	var ball := _floor_point(_real_ball())
	return Vector2(spot.x - global_position.x, spot.z - global_position.z).length() <= HEAD_OFF_REACH and absf(spot.y - ball.y) <= HEAD_OFF_STEP


func attack_lead(to_ball: Vector3) -> float:
	return HEAD_OFF_WARN if _is_fast() else super(to_ball)


func _use_wall_skim() -> bool:
	if next_attack == "wall_skim":
		return true
	if next_attack == "burst":
		return false
	return bursts > wall_skims


func _commit(to_ball: Vector3) -> Node3D:
	if _is_fast():
		return _head_off()
	var is_skim := _use_wall_skim()
	_wall_skim = is_skim
	next_attack = ""
	if is_skim:
		warn_seconds = WALL_SKIM_WARN
		live_seconds = WALL_SKIM_LIVE
		var flat := Vector3(to_ball.x, 0.0, to_ball.z)
		_skim_dir = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
		_skim_origin = global_position
		_skim_hit = false
		_facing(_skim_dir)
		return _commit_lane(Threat.Type.LANE, global_position, _skim_dir, WALL_SKIM_LENGTH, WALL_SKIM_WIDTH, 3.0)
	warn_seconds = WARN
	live_seconds = PRIMARY_LIVE
	_tunnel_from = global_position
	var aim: Vector3 = _ball() + target.planar_velocity() * LEAD
	var reach: Vector3 = aim - global_position
	reach.y = 0.0
	if reach.length() > BURST_REACH:
		aim = global_position + reach.normalized() * BURST_REACH + Vector3.UP * (aim.y - global_position.y)
	_facing(aim - global_position)
	var ring := _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, aim, grown(BURST_RADIUS), 2.0, Palette.HAZARD, true))
	_ring_had_ball = ring != null and ring.contains(_real_ball())
	return ring


func _head_off() -> Node3D:
	_wall_skim = false
	next_attack = ""
	warn_seconds = HEAD_OFF_WARN
	live_seconds = PRIMARY_LIVE
	_tunnel_from = global_position
	var spot := _crossing()
	_facing(spot - global_position)
	add_to_group(HEADING_OFF)
	var ring := _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, spot, grown(BURST_RADIUS), 2.0, Palette.HAZARD, true))
	_ring_had_ball = false
	return ring


# It tunnelled to the ring during the wind-up and breaks the floor there; on Wall-Skim
# Eruption it vaults airborne down its committed lane, exposed to an airborne slam pin.
func _go_live() -> void:
	_surfaced = true
	_dived = false
	if _wall_skim:
		_spoil.breach(_floor_point(global_position))
		_set_hidden(false)
		airborne_skim = true
		wall_skims += 1
		_skim_origin = global_position
		_skim_hit = false
		return
	var ring := telegraph()
	if ring != null:
		_follow_ring(ring, 1.0)
	_spoil.breach(_floor_point(global_position))
	_set_hidden(false)
	if _tick_from.distance_to(global_position) > SETTLED_M:
		_be_solid_next_tick()
	bursts += 1
	if ring == null:
		return
	var player = _player()
	var ball := _real_ball()
	if ring.contains(ball) and player != null and FloorRule.on_floor(player.state):
		var out: Vector3 = ball - ring.center
		out.y = 0.0
		var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
		hit_player.emit(BURST_DAMAGE, dir * SHOVE + Vector3.UP * POP)
	elif (_ring_had_ball or _is_over(ring, ball)) and fleet != null and player != null and not FloorRule.on_floor(player.state):
		fleet.discover("burrow_lane", ball)


# A ball that jumps the ring has read it too.
func _is_over(ring: Node3D, ball: Vector3) -> bool:
	var at: Vector3 = ring.get("center")
	var wide: float = ring.get("radius")
	return Vector2(ball.x - at.x, ball.z - at.z).length() <= wide


func _live(_delta: float) -> bool:
	if not _wall_skim:
		return true
	var tele := telegraph()
	if tele == null:
		return false
	var frac := clampf(_t / maxf(WALL_SKIM_LIVE, 0.05), 0.0, 1.0)
	var horiz := _skim_origin + _skim_dir * (WALL_SKIM_LENGTH * 0.65 * frac)
	var ground_y := Telegraph.ground_under(terrain, horiz) + half_height
	global_position = Vector3(horiz.x, ground_y + sin(frac * PI) * WALL_SKIM_ARC_H, horiz.z)
	if not _skim_hit:
		var player = _player()
		var ball := _real_ball()
		if player != null and FloorRule.on_floor(player.state) and player.speed_tier() < SpeedTier.CRUISE and tele.contains(ball):
			_skim_hit = true
			var side := _skim_dir.cross(Vector3.UP).normalized()
			hit_player.emit(WALL_SKIM_DAMAGE, side * WALL_SKIM_SHOVE + Vector3.UP * (POP * 0.65))
	return true


func _live_motion(_to_ball: Vector3) -> Vector3:
	return Vector3.ZERO


func _on_end() -> void:
	_dived = _surfaced
	_surfaced = false
	if _dived and not is_dead():
		_spoil.dive(_floor_point(global_position))
	airborne_skim = false
	_wall_skim = false
	warn_seconds = WARN
	live_seconds = PRIMARY_LIVE
	if not is_dead():
		if terrain != null:
			global_position.y = Telegraph.ground_under(terrain, global_position) + half_height
		_set_hidden(true)


# Held while it is up, it stays up: its attack ends without the dive that follows one.
func hold_still() -> void:
	var up := not hidden
	super()
	if up and not is_dead():
		_dived = false
		_spoil.hide()
		_set_hidden(false)
		_pose()


func let_go() -> void:
	if hidden or phase != Phase.ROAM or is_dead() or not is_inside_tree():
		return
	_dived = true
	_t = 0.0
	_spoil.dive(_floor_point(global_position))
	_set_hidden(true)


func _pin_airborne(at: Vector3) -> void:
	if not airborne_skim or is_dead():
		return
	airborne_pins += 1
	airborne_skim = false
	broken_by = "airborne_pin"
	if terrain != null:
		global_position.y = Telegraph.ground_under(terrain, global_position) + half_height
	last_pin = {"at": global_position, "slam_at": at, "frame": Engine.get_physics_frames()}
	if fleet != null:
		fleet.discover("burrow_lane", global_position)
	take_damage(hp)


func _die() -> void:
	if _marker != null and _marker.visible:
		_marker.visible = false
		if machine != null and world_root != null:
			Spoil.drop_earth_clods(world_root, _floor_point(global_position), terrain, _earth_material())
	elif machine != null and _spoil != null:
		_spoil.hide()
	super._die()


func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	if _gait != null:
		_gait.flinch(_react_direction, 1.0)
	if kind_hit == "slam" and airborne_skim and not is_dead():
		_pin_airborne(global_position)


func _on_slammed(at: Vector3, _strength: float, _flatness: float) -> void:
	if is_dead():
		return
	if airborne_skim:
		if Vector2(at.x - global_position.x, at.z - global_position.z).length() <= grown(AIRBORNE_PIN_RADIUS):
			_pin_airborne(at)
		return
	if not hidden:
		return
	if Vector2(at.x - global_position.x, at.z - global_position.z).length() <= MARKER_RADIUS * body_size:
		slam_kills += 1
		take_damage(hp)
