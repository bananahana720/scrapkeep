extends Node

const AbilityState := preload("res://src/core/ability_state.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Ultimate := preload("res://src/combat/ultimate.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Augments := preload("res://src/movement/augments.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Palette := preload("res://src/core/palette.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const TerrainFaces := preload("res://src/combat/terrain_faces.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const ChainState := preload("res://src/combat/chain.gd")
const MOVING_GROUP := "park_row_moving"

const SET_PIECES := ["foundry_cutter", "prism_cutter", "juggernaut_drive"]
const BEAM_PIECES := ["foundry_cutter", "prism_cutter"]
const SHAPE_DISPATCH := {
	"foundry_cutter": ["tech", "peak", "landing"],
	"prism_cutter": ["tech", "peak", "landing"],
	"juggernaut_drive": ["tech", "peak", "landing", "drive_step"],
}
const LINE_TRUE_PUNCHES := 10
const SHRUG_HITS := 30
const CUTTER_CARD_CUTS := 3
const PIN_WINDOW := 1.5
const ARROW_LENGTH := 6.0

class VolumeIndicator extends Indicator:
	var scar_mesh := ArrayMesh.new()
	var _drawn_shapes := {}
	var _built := {}
	static var _strip_unit := PackedVector3Array([Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 1), Vector3(-1, 0, 0)])
	static var _cap_unit := _cap_points(EDGE * 0.5)

	func _ready() -> void:
		super._ready()
		_mesh.mesh = scar_mesh
		_mesh.material_override = _materials[0]

	func _process(delta: float) -> void:
		if shapes == _drawn_shapes and _collapsing.is_empty():
			return
		_drawn_shapes = shapes.duplicate()
		for layer in _collapsing.keys():
			_collapsing[layer]["t"] += delta
			if _collapsing[layer]["t"] >= COLLAPSE:
				_collapsing.erase(layer)
		scar_mesh.clear_surfaces()
		if shapes.is_empty() and _collapsing.is_empty():
			return
		var now := Time.get_ticks_msec() / 1000.0
		var vertices := PackedVector3Array()
		var colors := PackedColorArray()
		var built := {}
		for layer in shapes:
			var cached: Dictionary = _built.get(layer, {})
			if cached.is_empty() or not is_same(cached["shape"], shapes[layer]):
				cached = _build(shapes[layer], now)
			built[layer] = cached
			vertices.append_array(_placed(cached, 1.0))
			colors.append_array(cached["colors"])
		_built = built
		for layer in _collapsing:
			var entry: Dictionary = _collapsing[layer]
			if not entry.has("drawn"):
				entry["drawn"] = _build(entry["shape"], now)
			var drawn: Dictionary = entry["drawn"]
			vertices.append_array(_placed(drawn, 1.0 - clampf(entry["t"] / COLLAPSE, 0.0, 1.0)))
			colors.append_array(drawn["colors"])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_COLOR] = colors
		scar_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		scar_mesh.surface_set_material(0, _materials[0])

	func set_shape(layer: String, shape: Dictionary) -> void:
		if (shape["cells"] as Array).all(func(cell): return (cell["faces"] as Array).is_empty()):
			clear(layer)
			last_shape[layer] = shape
			return
		super.set_shape(layer, shape)

	static func _placed(drawn: Dictionary, k: float) -> PackedVector3Array:
		var origin: Vector3 = drawn["shape"]["origin"]
		return Transform3D(Basis.from_scale(Vector3.ONE * k), origin * (1.0 - k) + Vector3.UP * LIFT) * (drawn["vertices"] as PackedVector3Array)

	static func _build(shape: Dictionary, now: float) -> Dictionary:
		var look := style(shape, now)
		var fill: Color = look["fill"]
		var keyline := PackedColorArray()
		keyline.resize(6)
		keyline.fill(Palette.CHARCOAL)
		var strip := PackedColorArray()
		strip.resize(6)
		strip.fill(look["edge"])
		var cap := PackedColorArray()
		cap.resize(_cap_unit.size())
		cap.fill(look["edge"])
		var vertices := PackedVector3Array()
		var colors := PackedColorArray()
		var keylines := PackedVector3Array()
		var keyline_colors := PackedColorArray()
		var edges := PackedVector3Array()
		var edge_colors := PackedColorArray()
		var edged := {}
		var capped := {}
		for cell in shape["cells"]:
			for face in cell["faces"]:
				for i in range(1, face.size() - 1):
					vertices.append(face[0])
					vertices.append(face[i])
					vertices.append(face[i + 1])
					colors.append(fill)
					colors.append(fill)
					colors.append(fill)
				for i in face.size():
					var a: Vector3 = face[i]
					var b: Vector3 = face[(i + 1) % face.size()]
					if (edged.get(a, {}) as Dictionary).has(b) or (edged.get(b, {}) as Dictionary).has(a):
						continue
					if not edged.has(a):
						edged[a] = {}
					edged[a][b] = true
					var along := b - a
					var flat := Vector3(along.x, 0.0, along.z)
					var side := flat.cross(Vector3.UP).normalized() if flat.length_squared() > 0.0001 else Vector3.RIGHT
					keylines.append_array(Transform3D(Basis(side * (EDGE * 0.5 + KEYLINE), Vector3.UP, along), a) * _strip_unit)
					keyline_colors.append_array(keyline)
					edges.append_array(Transform3D(Basis(side * (EDGE * 0.5), Vector3.UP, along), a) * _strip_unit)
					edge_colors.append_array(strip)
					for corner: Vector3 in [a, b]:
						if not capped.has(corner):
							capped[corner] = true
							edges.append_array(Transform3D(Basis.IDENTITY, corner) * _cap_unit)
							edge_colors.append_array(cap)
		vertices.append_array(keylines)
		vertices.append_array(edges)
		colors.append_array(keyline_colors)
		colors.append_array(edge_colors)
		return {"shape": shape, "vertices": vertices, "colors": colors}

	static func _cap_points(radius: float) -> PackedVector3Array:
		var points := PackedVector3Array()
		for i in 8:
			points.append(Vector3.ZERO)
			points.append(_around(TAU * float(i) / 8.0) * radius)
			points.append(_around(TAU * float(i + 1) / 8.0) * radius)
		return points


var volume_indicator: VolumeIndicator
var combat
var ctx
var pulses: Array = []
var haul := {}
var rail_ride := {}
var last_rail_ride := {}
var _rail_regrab_cd := 0.0
var _cached_stage := -999
var _cached_rails: Array = []
var _extra_rails: Array = []
var last_cue := {}
var last_punch := {}
var beam_shapes: Array = []
var selected_shapes: Array = []
var terrain := TerrainFaces.new()
const STATIC_CELL := 64.0
var _pending_colliders: Array = []
var _moving_colliders: Array = []
var _static_grid := {}
var _compiled_by_id := {}
var _bodies_by_shape := {}
var _statics_seeded := false
var _statics_tree: SceneTree = null
var _warm_volume: Node3D = null
var _shape_aabbs := {}
var _shape_watched := {}


static func shape_paths() -> Array:
	var paths: Array = []
	for id in SHAPE_DISPATCH:
		for entry in SHAPE_DISPATCH[id]:
			paths.append({"id": id, "entry": entry})
	return paths


static func ultimate_row(owner, id: String) -> Dictionary:
	return {"tech": func(beat, ball, aim, mult): return owner.get_node("RivetKit").tech(id, beat, ball, aim, mult),
		"peak": func(at): owner.get_node("RivetKit").peak(id, at),
		"landing": func(at, heft, chain): return owner.get_node("RivetKit").landing(id, at, heft, chain)}
var _last_aim := Vector3.ZERO
var _clock := 0.0
var _piece := ""
var _cut := {}
var _rammed := {}
var _shoulder := 0.0
var _excepted: Array = []
var _scar_left := 0.0
var _punches := 0
var _shrugs := 0
var _entry_shrugs := 0
var _cards := {}
var _card_frame := -1


static func line_row(owner) -> Dictionary:
	var kit = load("res://src/combat/rivet_kit.gd").new()
	kit.name = "RivetKit"
	owner.add_child(kit)
	kit.setup(owner)
	return {"on_body": kit.on_body, "on_world": kit.on_world, "geometry": kit.geometry}


func setup(owner) -> void:
	combat = owner
	ctx = owner.ctx
	volume_indicator = VolumeIndicator.new()
	add_child(volume_indicator)
	process_physics_priority = 10
	ctx.events.run_started.connect(func(_pilot: String):
		_shrugs = 0
		_entry_shrugs = 0
		_punches = 0
		_cards.clear()
		_clear())
	ctx.events.stage_entered.connect(func(_stage: int, retry: bool):
		_shrugs = _entry_shrugs if retry else _shrugs
		_entry_shrugs = _shrugs
		_punches = 0
		_cards.clear()
		_clear()
		call_deferred("_warm_static_index"))
	ctx.events.stage_content_cleared.connect(func(_reason: String):
		_disconnect_statics()
		_clear())
	ctx.events.player_died.connect(_clear)
	ctx.events.ultimate_started.connect(func(id: String, _path: String, _from: Vector3, _to: Vector3, _seconds: float):
		_clear_piece()
		if id in SET_PIECES:
			_piece = id)
	ctx.events.ultimate_cancelled.connect(func(_id: String, _reason: String, _refund: bool): _clear_piece())
	ctx.events.enemy_pinned.connect(_on_pinned)
	ctx.events.cc_ignored.connect(_on_cc_ignored)
	ctx.events.synergy_discovered.connect(func(_id: String, _category: String, _first: bool):
		_card_frame = Engine.get_physics_frames())


func _rivet() -> bool:
	return ctx.player.class_def != null and ctx.player.class_def.id == "runner_gunner"


func _class() -> int:
	return clampi(int(ctx.run.heft_class()), 1, 5)


func _alive(enemy) -> bool:
	return not DamageDoor.dead(enemy)


func _warden(enemy: Node3D) -> bool:
	return enemy.has_method("_apply_posture") and enemy.has_method("staggered")


func _boss(enemy: Node3D) -> bool:
	return combat.target_class(enemy) == "boss"


func _enemies() -> Array:
	return get_tree().get_nodes_in_group("enemy").filter(func(enemy): return _alive(enemy))


func _knob(name: String, fallback):
	return combat.ultimate.knob(name, fallback) if combat.ultimate != null else fallback


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func ram_force(punch: float) -> float:
	var base: float = combat.punch_of("ram", 0.0)
	var per: float = combat.punch_of("ram", 1.0) - base
	return (punch - base) / per if per > 0.0001 else 0.0


func slam_force(punch: float) -> float:
	var per: float = combat.punch_of("slam", 1.0)
	return punch / per if per > 0.0001 else 0.0


func punch_dir(target: Node3D) -> Vector3:
	var d := _flat(target.global_position - ctx.player.ball_position())
	return d.normalized() if d.length() > 0.01 else _flat(combat.flat_aim()).normalized()


func punch_force() -> float:
	return maxf(Weapons.LINE_PUNCH_FLOOR, Weapons.LINE_PUNCH_SHARE * ctx.player.planar_velocity().length())


func haul_stop(anchor: Vector3) -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	var d := anchor - ball
	return anchor - d.normalized() * Augments.MIN_ROPE if d.length() > Augments.MIN_ROPE else ball


func geometry(_fraction: float) -> Dictionary:
	var kit = ctx.player.kit
	var ball: Vector3 = ctx.player.ball_position()
	if kit.hooked and kit.on_body and is_instance_valid(kit.anchor_body):
		var at: Vector3 = kit.anchor_body.global_position
		var to: Vector3 = at + punch_dir(kit.anchor_body) * ARROW_LENGTH
		return ctx.player.yours({"kind": "line", "from": at, "to": to, "full_to": to, "width": 1.0, "fill": 1.0})
	var anchor: Vector3 = kit.anchor if kit.hooked else ball + combat.flat_aim() * ctx.player.grapple_range()
	var stop := haul_stop(anchor)
	return ctx.player.yours({"kind": "line", "from": ball, "to": stop, "full_to": stop, "width": 1.0, "fill": 1.0})


func on_body(target: Node3D, _fraction: float, mult: float) -> void:
	last_cue = {"on": "body", "delay": 0.0}
	if not _alive(target):
		return
	combat.weapon_driver.top_up_cylinder()
	var delay: float = ctx.player.ball_position().distance_to(target.global_position) / Weapons.LINE_PULSE_SPEED
	pulses.append({"target": target, "force": punch_force(), "mult": mult, "dir": punch_dir(target), "left": delay})
	last_cue = {"on": "body", "delay": delay}
	combat.effects.arc(ctx.player.ball_position() + Vector3.UP * 0.5, target.global_position + Vector3.UP * 0.5, ctx.player.class_color())


func on_world(anchor: Vector3, _fraction: float, _mult: float) -> void:
	last_cue = {"on": "world", "seconds": 0.0}
	var player = ctx.player
	var ball: Vector3 = player.ball_position()
	var stop := haul_stop(anchor)
	var d := stop - ball
	var rail_hit := RideRail.find_nearest_rail(map_rails(), anchor, d, Weapons.RIVET_RAIL_SNAP_RADIUS)
	if not rail_hit.is_empty():
		combat.weapon_driver.top_up_cylinder()
		_start_rail_ride(rail_hit, "haul")
		last_cue = {"on": "world", "seconds": float(rail_ride["ride"].flight)}
		return
	if d.length() < 0.05:
		player.kit.drop_line("let_go")
		return
	combat.weapon_driver.top_up_cylinder()
	var speed := maxf(player.state.velocity.length(), Weapons.LINE_HAUL_SPEED)
	var ride = RideRail.new()
	ride.kind = "rivet_haul"
	ride.mode = RideRail.LINE
	ride.origin = ball
	ride.target = stop
	ride.velocity = d.normalized() * speed
	ride.flight = d.length() / speed + RideRail.LET_GO
	ride.release_speed = speed
	ride.heading = _flat(d).normalized() if _flat(d).length() > 0.01 else Vector3.FORWARD
	ride.allow_fire = true
	ride.active = true
	haul = {"ride": ride, "anchor": anchor, "seconds": ride.flight}
	last_cue = {"on": "world", "seconds": ride.flight}
	player.grant_immunity(ride.flight + Weapons.LINE_HAUL_GRACE)
	player.body().set_velocity_now(ride.velocity)
	player.indicator.set_shape("rivet_haul", player.yours({"kind": "line", "from": ball, "to": stop, "full_to": stop, "width": 1.0, "fill": 1.0}))


func map_rails() -> Array:
	var stage_idx := int(ctx.flow.stage()) if ctx != null and ctx.flow != null and ctx.flow.has_method("stage") else -1
	if stage_idx != _cached_stage:
		_cached_stage = stage_idx
		_cached_rails.clear()
		if ctx != null and ctx.terrain != null and ctx.terrain.has_method("map"):
			_cached_rails = RideRail.extract_map_rails(ctx.terrain.map())
	if _extra_rails.is_empty():
		return _cached_rails
	return _cached_rails + _extra_rails


func set_extra_rails(rails: Array) -> void:
	_extra_rails = rails.duplicate(true)


func _start_rail_ride(hit: Dictionary, via: String) -> void:
	var player = ctx.player
	var ball: Vector3 = player.ball_position()
	var planar: float = player.planar_velocity().length()
	var sprint_top := float(player.tuning.f("cruise")) * Augments.SPRINT_CRUISE
	var top_base := maxf(Weapons.LINE_HAUL_SPEED, sprint_top) if via == "haul" else sprint_top
	var ride = RideRail.rivet_grind(hit, ball, planar, top_base)
	rail_ride = {"ride": ride, "hit": hit, "via": via, "spark_t": 0.0}
	last_rail_ride = {
		"id": String(hit.get("id", "")),
		"kind": String(hit.get("kind", "rail")),
		"via": via,
		"speed": float(ride.release_speed),
		"allow_fire": bool(ride.allow_fire),
		"chain_cap": ChainState.MAX_CHAINS_PER_PILOT,
	}
	player.grant_immunity(ride.flight + Weapons.LINE_HAUL_GRACE)
	player.body().set_velocity_now(ride.velocity)
	player.indicator.set_shape("rivet_rail", player.yours({
		"kind": "line",
		"from": ride.origin,
		"to": ride.target,
		"full_to": ride.target,
		"width": 1.0,
		"fill": 1.0,
	}))
	combat.effects.spark(hit["closest"], Palette.AMBER)
	ctx.events.emit_signal("world_fact", "ride_grapple_line", hit["closest"])


func _step_rail_grind(delta: float) -> void:
	_rail_regrab_cd = maxf(0.0, _rail_regrab_cd - delta)
	var player = ctx.player
	if not rail_ride.is_empty():
		if not _rivet() or player.in_set_piece() or player.intent.jump_pressed \
				or (String(rail_ride.get("via", "")) == "sprint" and not player.kit.sprinting):
			_end_rail_ride(false)
			return
		var ride = rail_ride["ride"]
		var v = ride.step(delta)
		if v == null:
			_end_rail_ride(true)
			return
		player.body().set_velocity_now(v)
		rail_ride["spark_t"] = float(rail_ride.get("spark_t", 0.0)) + delta
		if float(rail_ride["spark_t"]) >= 0.08:
			rail_ride["spark_t"] = 0.0
			combat.effects.spark(player.ball_position() - Vector3.UP * 0.65, Palette.AMBER)
		return
	if not _rivet() or not player.kit.sprinting or not haul.is_empty() or player.in_set_piece() or _rail_regrab_cd > 0.0:
		return
	var ball: Vector3 = player.ball_position()
	var vel: Vector3 = player.planar_velocity()
	var heading := vel.normalized() if vel.length() > 0.5 else _flat(combat.flat_aim()).normalized()
	var hit := RideRail.find_nearest_rail(map_rails(), ball, heading, Weapons.RIVET_RAIL_SNAP_RADIUS)
	if not hit.is_empty():
		_start_rail_ride(hit, "sprint")


func _end_rail_ride(arrived: bool) -> void:
	if not rail_ride.is_empty():
		var ride = rail_ride["ride"]
		if arrived:
			ctx.player.body().set_velocity_now(ride.velocity)
		if String(rail_ride.get("via", "")) == "haul" and ctx.player.kit.hooked:
			ctx.player.kit.drop_line("let_go")
	rail_ride = {}
	_rail_regrab_cd = 0.45
	if ctx != null and ctx.player != null and ctx.player.indicator != null:
		ctx.player.indicator.clear("rivet_rail")


func _step_pulses(delta: float) -> void:
	for rec in pulses.duplicate():
		rec["left"] = float(rec["left"]) - delta
		if float(rec["left"]) > 0.0:
			continue
		pulses.erase(rec)
		if not is_instance_valid(rec["target"]):
			continue
		var target: Node3D = rec["target"]
		var kit = ctx.player.kit
		if not _alive(target) or not kit.hooked or not kit.on_body or kit.anchor_body != target:
			continue
		_punch(target, float(rec["force"]), float(rec["mult"]), rec["dir"])


func _punch(target: Node3D, force: float, mult: float, dir: Vector3) -> void:
	var punch: float = combat.punch_of("ram", force) * mult
	if _warden(target):
		var result: Dictionary = target.judge_hit("ram", punch, false, 0)
		result["shatter"] = false
		if not target.staggered():
			result["gain"] = minf(float(result.get("gain", 0.0)), Weapons.LINE_WARDEN_POSTURE)
			result["crack"] = false
			ctx.events.strike_deflected.emit(target, "ram", float(result["punch"]), float(result["plating"]))
		target._apply_posture(result)
	elif _boss(target):
		combat.strike(target, "ram", ram_force(punch * Ultimate.BOSS_MULT), "", "special")
	else:
		combat.apply_kit_hit(target, "ram", ram_force(punch), dir, {"knock": Weapons.LINE_PUNCH_KNOCK, "source": "special", "impact": "overdrive"})
	last_punch = {"id": target.get_instance_id(), "clock": _clock, "punch": punch, "dir": dir}
	_punches += 1
	if _punches == LINE_TRUE_PUNCHES:
		_discover("rivet_line_true", "loaded_line", target.global_position)


func _on_pinned(victim: Node3D, _damage: float) -> void:
	if last_punch.is_empty() or _clock - float(last_punch["clock"]) > PIN_WINDOW:
		return
	if is_instance_valid(victim) and victim.get_instance_id() != int(last_punch["id"]):
		_discover("rivet_line_drive", "loaded_line", victim.global_position)


func _step_haul(_delta: float) -> void:
	if haul.is_empty():
		return
	var kit = ctx.player.kit
	if not kit.hooked or kit.on_body:
		_end_haul(false)
		return
	var ride = haul["ride"]
	var v = ride.step(_delta)
	if v != null:
		ctx.player.body().set_velocity_now(v)
		return
	_end_haul(true)


func _end_haul(arrived: bool) -> void:
	if arrived:
		ctx.player.body().set_velocity_now(haul["ride"].velocity)
		ctx.player.kit.drop_line("let_go")
	haul = {}
	ctx.player.indicator.clear("rivet_haul")


func _step_preview() -> void:
	var player = ctx.player
	var kit = player.kit
	if _rivet() and haul.is_empty() and player.abilities.selected == AbilityState.LINE and kit.hooked \
			and player.abilities.id_of(AbilityState.LINE) == "line_drive":
		player.indicator.set_shape("rivet_line", geometry(1.0))
		if not kit.on_body:
			player.indicator.set_shape("rivet_arrival", player.yours({"kind": "ring", "centre": haul_stop(kit.anchor), "radius": player.tuning.RADIUS}))
		else:
			player.indicator.clear("rivet_arrival")
	else:
		player.indicator.clear("rivet_line")
		player.indicator.clear("rivet_arrival")


func _on_cc_ignored(_kind: String) -> void:
	if not _rivet():
		return
	_shrugs += 1
	if _shrugs == SHRUG_HITS:
		_discover("rivet_shrugged", "", ctx.player.ball_position())


func _heading() -> Vector3:
	var ult = combat.ultimate
	if ult != null and ult.flight_ride() != null:
		return ult.flight_ride().heading
	return combat.flat_aim()


func beam_dir(aim: Vector3, heading := Vector3.ZERO) -> Vector3:
	var h := _flat(heading if heading != Vector3.ZERO else _heading()).normalized()
	var flat := _flat(aim)
	if flat.length() < 0.001:
		return aim.normalized() if aim.length_squared() > 0.0001 else h
	var angle := h.signed_angle_to(flat.normalized(), Vector3.UP)
	var limit := deg_to_rad(Weapons.CUTTER_CLAMP_DEG)
	var unit := aim.normalized()
	return h.rotated(Vector3.UP, clampf(angle, -limit, limit)) * Vector2(unit.x, unit.z).length() + Vector3.UP * unit.y


func beam_width(id: String) -> float:
	if id == "prism_cutter":
		return Weapons.PRISM_WIDTH + Weapons.PRISM_WIDTH_STEP * float(_class() - 1)
	return float(Weapons.CUTTER_WIDTH[_class() - 1])


func _beam_aim(from: Vector3, aim: Vector3, reach: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var resolved := Hitscan.aim(space, ctx.aim_origin(), aim, from, reach)
	var toward: Vector3 = resolved["point"] - from
	return beam_dir(toward if toward.length_squared() > 0.0001 else aim)


func _commit_beam(from: Vector3, dir: Vector3, length: float, width: float) -> Dictionary:
	var endpoint := from + dir * length
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var cover := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, endpoint, Hitscan.WORLD))
	if not cover.is_empty():
		endpoint = cover["position"]
	return ctx.player.yours({"origin": from, "direction": dir, "endpoint": endpoint, "width": width,
		"kind": "line", "rivet_shape": true, "from": from, "to": endpoint, "full_to": endpoint, "fill": 1.0,
		"cover": [cover["position"], cover["normal"]]} if not cover.is_empty() else {"origin": from, "direction": dir, "endpoint": endpoint, "width": width,
		"kind": "line", "rivet_shape": true, "from": from, "to": endpoint, "full_to": endpoint, "fill": 1.0})


var carver := SectorCarver.new()


func select(shape: Dictionary) -> Array:
	selected_shapes.append(shape.duplicate())
	var picks: Array = []
	var boxes := SectorCarver.cell_boxes(shape)
	for enemy in _enemies():
		var r = enemy.get("radius")
		var hull := float(r) if r != null else 1.0
		if SectorCarver.in_shape(shape, enemy.global_position, hull, boxes):
			picks.append(enemy)
	var origin: Vector3 = shape["origin"]
	if shape["kind"] == "line":
		picks.sort_custom(func(a, b): return (a.global_position - origin).dot(shape["direction"]) < (b.global_position - origin).dot(shape["direction"]))
	else:
		picks.sort_custom(func(a, b): return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin))
	return picks


func _commit_terrain(origin: Vector3, cells: Array, shadows: Array, hull: Array = []) -> Array:
	return carver.carve(origin, cells, shadows, hull, _terrain_near(origin, cells))


func _terrain_near(origin: Vector3, cells: Array) -> Dictionary:
	var bounds := AABB(origin, Vector3.ZERO)
	for cell in cells:
		for face in cell["faces"]:
			for vertex in face:
				bounds = bounds.expand(vertex)
	var margin := 0.0
	for enemy in _enemies():
		margin = maxf(margin, combat.enemy_hull(enemy))
	bounds = bounds.grow(margin)
	var faces: Array = []
	var merged: Array = []
	var query := bounds.grow(0.0001)
	for item in _world_shapes_in(bounds, false):
		var shape := item[0] as Shape3D
		var xf := item[1] as Transform3D
		var moving: bool = (item as Array).size() > 2 and bool((item as Array)[2])
		if moving and (shape is BoxShape3D or shape is CylinderShape3D or (shape is ConvexPolygonShape3D and SectorCarver.convex_kept(shape.points))):
			var mlocal: Array = []
			for lf in SectorCarver.collider_faces(shape):
				var wf: Array = []
				var fb := AABB()
				var first := true
				for v: Vector3 in lf:
					var wv := xf * v
					wf.append(wv)
					fb = AABB(wv, Vector3.ZERO) if first else fb.expand(wv)
					first = false
				if not first and query.intersects(fb):
					faces.append(wf)
					mlocal.append(wf)
			if not mlocal.is_empty():
				merged.append_array(TerrainFaces.merge(mlocal))
			continue
		var entry := _terrain_entry(shape, xf)
		if entry.is_empty() or not terrain.readable(entry):
			return {"faces": faces, "merged": merged, "unreadable": true}
		faces.append_array(terrain.faces_near(entry, query))
		merged.append_array(terrain.merged_faces_near(entry, query))
	return {"faces": faces, "merged": merged}


func _terrain_entry(shape: Shape3D, transform: Transform3D) -> Dictionary:
	var entry := terrain.cached(shape, transform)
	if not entry.is_empty():
		return entry
	if shape is ConvexPolygonShape3D and not SectorCarver.convex_kept(shape.points):
		return terrain.request(shape, transform, SectorCarver.convex_faces.bind(shape.points))
	var local_faces = (shape as ConcavePolygonShape3D).get_faces() if shape is ConcavePolygonShape3D else SectorCarver.collider_faces(shape)
	if local_faces.is_empty():
		return {}
	return terrain.request(shape, transform, local_faces)


func _commit_sector(origin: Vector3, dir: Vector3, reach: float, half: float, width: float, inner := 0.0) -> Dictionary:
	var sector := _sector_cells(origin, dir, reach, half, width, inner)
	var shadows: Array = []
	var cells := _commit_terrain(origin, sector["cells"], shadows, sector["hull"])
	return _sector_shape(sector, cells, shadows)


func _sector_cells(origin: Vector3, dir: Vector3, reach: float, half: float, width: float, inner := 0.0) -> Dictionary:
	return SectorCarver.sector_cells({"origin": origin, "dir": dir, "reach": reach, "half": half, "width": width,
		"inner": inner, "segments": ctx.player.indicator.SEGMENTS})


func _sector_shape(sector: Dictionary, cells: Array, shadows: Array, centre := {}) -> Dictionary:
	if centre.is_empty():
		centre = _commit_beam(sector["origin"], sector["direction"], sector["length"], sector["width"])
	return ctx.player.yours({"kind": "rivet_volume", "rivet_shape": true, "origin": sector["origin"], "direction": sector["direction"],
		"length": sector["length"], "half_angle": sector["half_angle"], "width": sector["width"], "inner": sector["inner"], "up": sector["up"],
		"cells": cells, "shadows": shadows, "centre_endpoint": centre["endpoint"]})


func _draw_shape(layer: String, shape: Dictionary) -> void:
	volume_indicator.set_shape(layer, shape)


func _draw_beam(index: int, beam: Dictionary) -> void:
	beam_shapes.append(beam)
	ctx.player.indicator.set_shape("rivet_beam_%d" % index, beam)
	combat.effects.arc(beam["origin"], beam["endpoint"], ctx.player.class_color())


func _clear_beams() -> void:
	for i in Weapons.PRISM_BEAMS:
		ctx.player.indicator.clear("rivet_beam_%d" % i)
	beam_shapes = []


func _beam_hit(enemy: Node3D, damage: float, from: Vector3) -> void:
	_cut[enemy.get_instance_id()] = true
	if _warden(enemy):
		combat.apply_ult_hit(enemy, "runner", damage, from, false)
	elif _boss(enemy):
		combat.strike(enemy, "runner", damage * Ultimate.BOSS_MULT, "", "special")
	else:
		combat.apply_kit_hit(enemy, "runner", damage, enemy.global_position - from, {"source": "special"})


func _peak_beat(beat: int) -> bool:
	var ult = combat.ultimate
	return ult.is_peak_beat(beat)


func tech(id: String, beat: int, ball: Vector3, aim: Vector3, heft: float) -> int:
	selected_shapes.clear()
	_clear_beams()
	_last_aim = aim
	if id == "juggernaut_drive":
		return _bow_wave(ball)
	if _peak_beat(beat):
		return 0
	var extra := int(_knob("ult_volley", 0))
	var hits := 0
	if id == "prism_cutter":
		var centre := _beam_aim(ball, aim, Weapons.PRISM_LENGTH)
		for i in Weapons.PRISM_BEAMS:
			var dir := centre.rotated(Vector3.UP, deg_to_rad(Weapons.PRISM_SPREAD_DEG * float(i - 1)))
			var beam := _commit_beam(ball, dir, Weapons.PRISM_LENGTH, beam_width(id))
			_draw_beam(i, beam)
			for enemy in select(beam).slice(0, Weapons.PRISM_PIERCE + extra):
				_beam_hit(enemy, Weapons.PRISM_DAMAGE * heft, ball)
				hits += 1
		return hits
	var d := _beam_aim(ball, aim, Weapons.CUTTER_LENGTH)
	var beam := _commit_beam(ball, d, Weapons.CUTTER_LENGTH, beam_width(id))
	_draw_beam(0, beam)
	for enemy in select(beam).slice(0, Weapons.CUTTER_PIERCE + extra):
		_beam_hit(enemy, Weapons.CUTTER_DAMAGE * heft, ball)
		hits += 1
	return hits


func _bow_wave(ball: Vector3) -> int:
	var heading := _flat(_heading()).normalized()
	var side := Vector3(-heading.z, 0.0, heading.x)
	var cells: Array = []
	var shadows: Array = []
	for sign in [-1.0, 1.0]:
		var near: Vector3 = side * Weapons.DRIVE_WAVE_NEAR * sign
		var far: Vector3 = side * Weapons.DRIVE_WAVE_FAR * sign
		cells.append(SectorCarver.commit_cell([ball + near, ball + far, ball + far + heading * Weapons.DRIVE_WAVE_AHEAD, ball + near + heading * Weapons.DRIVE_WAVE_AHEAD], Vector3.UP, ctx.player.tuning.RADIUS))
	cells = _commit_terrain(ball, cells, shadows)
	var shape: Dictionary = ctx.player.yours({"kind": "rivet_volume", "rivet_shape": true, "origin": ball, "cells": cells, "shadows": shadows, "hull_forgiveness": false})
	_draw_shape("rivet_wave", shape)
	var thrown := 0
	for enemy in select(shape):
		if _warden(enemy) or _boss(enemy):
			continue
		var lateral: float = (enemy.global_position - ball).dot(side)
		var falloff := 1.0 - (absf(lateral) - Weapons.DRIVE_WAVE_NEAR) / (Weapons.DRIVE_WAVE_FAR - Weapons.DRIVE_WAVE_NEAR)
		enemy.knock(side * signf(lateral) + Vector3.UP * 0.3, Weapons.DRIVE_WAVE_KNOCK * falloff)
		enemy.flash()
		thrown += 1
	return thrown


func peak(id: String, at: Vector3) -> void:
	selected_shapes.clear()
	var heft: float = Ultimate.HEFT_MULT[_class() - 1]
	var hits := 0
	if id == "juggernaut_drive":
		var ult = combat.ultimate
		_shoulder = ult.beat_length() if ult.beat_length() > 0.0 else 0.35
		return
	if id == "prism_cutter":
		var d := _beam_aim(at, _peak_aim(), Weapons.CUTTER_LENGTH)
		var beam := _commit_beam(at, d, Weapons.CUTTER_LENGTH, Weapons.PRISM_FOCUS_WIDTH)
		_draw_beam(0, beam)
		for enemy in select(beam).slice(0, Weapons.PRISM_FOCUS_PIERCE):
			_beam_hit(enemy, Weapons.PRISM_FOCUS_DAMAGE * heft, at)
			hits += 1
	else:
		hits = full_cut(at, _beam_aim(at, _peak_aim(), Weapons.FULL_CUT_REACH), heft)
	if combat.ultimate != null:
		combat.ultimate.add_record_count("volley_hits", hits)


func _peak_aim() -> Vector3:
	return _last_aim if _last_aim != Vector3.ZERO else ctx.aim_forward()


const CUT_TICKS := LATE_TICKS
var cut_ticks := CUT_TICKS
var _cuts_due: Array = []


func full_cut(at: Vector3, dir: Vector3, heft: float) -> int:
	carve_stats["full_cut"] += 1
	var sector := _sector_cells(at, dir, Weapons.FULL_CUT_REACH, deg_to_rad(Weapons.FULL_CUT_DEG * 0.5), Weapons.FULL_CUT_WIDTH)
	if cut_ticks <= 0:
		var shadows: Array = []
		var cells := _commit_terrain(at, sector["cells"], shadows, sector["hull"])
		return _land_cut(_sector_shape(sector, cells, shadows), at, heft)
	var found := _terrain_near(at, sector["cells"])
	var out := {}
	var job := {"due": Engine.get_physics_frames() + cut_ticks, "sector": sector, "at": at, "heft": heft, "out": out,
		"record": combat.ultimate.current_record() if combat.ultimate != null else {}}
	job["task"] = WorkerThreadPool.add_task(_carve_off.bind(at, sector["cells"], sector["hull"], found, out), true, "rivet full cut")
	_cuts_due.append(job)
	return 0


static func _carve_off(origin: Vector3, cells: Array, hull: Array, found: Dictionary, out: Dictionary) -> void:
	var shadows: Array = []
	out["cells"] = SectorCarver.new().carve(origin, cells, shadows, hull, found)
	out["shadows"] = shadows


func _land_cut(shape: Dictionary, at: Vector3, heft: float) -> int:
	var hits := 0
	for enemy in select(shape):
		_beam_hit(enemy, Weapons.FULL_CUT_DAMAGE * heft, at)
		hits += 1
	_draw_shape("rivet_scar", shape)
	_scar_left = Weapons.FULL_CUT_SCAR
	return hits


func _step_cuts(now := Engine.get_physics_frames()) -> void:
	while not _cuts_due.is_empty() and now >= int(_cuts_due[0]["due"]):
		var job: Dictionary = _cuts_due.pop_front()
		WorkerThreadPool.wait_for_task_completion(job["task"])
		var out: Dictionary = job["out"]
		var hits := _land_cut(_sector_shape(job["sector"], out["cells"], out["shadows"]), job["at"], job["heft"])
		var record: Dictionary = job["record"]
		if not record.is_empty():
			record["volley_hits"] = int(record.get("volley_hits", 0)) + hits


func _drop_cuts() -> void:
	for job in _cuts_due:
		WorkerThreadPool.wait_for_task_completion(job["task"])
	_cuts_due = []


func breach_reach() -> float:
	return Weapons.BREACH_REACH_SCALE * float(Ultimate.LANDING_RADIUS[_class() - 1]) + float(_knob("ult_radius", 0.0))


func landing(id: String, at: Vector3, heft: float, chain: float) -> Array:
	selected_shapes.clear()
	var heading := _flat(_heading()).normalized()
	var reach := breach_reach()
	var pins: float = float(_knob("ult_pins", 1.0))
	var damage: float = Ultimate.LANDING_DAMAGE * heft * chain
	ctx.break_props(at, combat.ultimate.landing_radius(), "ultimate")
	var late := _carve_late(id, at, heading, reach, pins, damage)
	last_landing = late
	var result: Array = [0, 0.0, "late"]
	if _shade_late(late, landing_work(bool(late["level"]))):
		result = _breach(_late_shape(late), at, heading, reach, pins, damage)
	else:
		_late.append(late)
	var ride = combat.ultimate.flight_ride() if combat.ultimate != null else null
	if ride != null:
		ride.mode = RideRail.LINE
		ride.velocity = ride.heading * ride.release_speed
	ctx.player.abilities.grant(AbilityState.MOVEMENT, Weapons.BREACH_SPRINT)
	if id == "juggernaut_drive":
		ctx.player.grant_immunity(Ultimate.RECOVER_SECONDS + Weapons.DRIVE_IMMUNE)
	if id in BEAM_PIECES and _cut.size() >= CUTTER_CARD_CUTS:
		_discover("rivet_foundry_cutter", "set_piece", at)
	var more: bool = combat.ultimate != null and combat.ultimate.has_more_legs()
	if more:
		_rammed = {}
		_cut = {}
		_shoulder = 0.0
	else:
		_clear_piece()
	return result


func _breach(shape: Dictionary, at: Vector3, heading: Vector3, reach: float, pins: float, damage: float) -> Array:
	carve_stats["breach_hits"] += 1
	var hits := 0
	var dealt := 0.0
	shape["strict_angle"] = true
	for enemy in select(shape):
		if _warden(enemy) or _boss(enemy):
			dealt += combat.apply_ult_hit(enemy, "slam", damage, at, true)
		else:
			if enemy.has_method("_on_slammed"):
				enemy._on_slammed(at, 1.0, 1.0)
			var falloff := clampf(1.0 - _flat(enemy.global_position - at).length() / reach, 0.0, 1.0)
			combat.apply_kit_hit(enemy, "slam", slam_force(damage), heading, {"knock": Ultimate.LANDING_KNOCK * falloff * pins, "source": "special", "impact": "slam"})
			dealt += damage
		hits += 1
	_draw_shape("rivet_breach", shape)
	_scar_left = maxf(_scar_left, Weapons.FULL_CUT_SCAR)
	return [hits, dealt]


const LATE_TICKS := 5
const LATE_WORK := 182
const LANDING_WORK := 160
const LEVEL_GROUND_DEG := 5.0
const LEVEL_TOLERANCE_DEG := 2.0
const LEVEL_DEVIATION := 0.05
const LEVEL_LANDING_WORK := 400

var last_landing := {}

var late_work := LATE_WORK


func landing_work(level: bool) -> int:
	if level:
		return maxi(1, roundi(float(late_work) * LEVEL_LANDING_WORK / LATE_WORK))
	return mini(late_work, LANDING_WORK)


func level_ground(faces: Array, at: Vector3) -> bool:
	var normal := TerrainFaces.ground_normal(faces, at)
	return normal.y >= cos(deg_to_rad(LEVEL_GROUND_DEG))

var _late: Array = []

var carve_stats := {"full_cut": 0, "breach_started": 0, "breach_flat": 0, "breach_slope": 0, "breach_uncut": 0, "shares": 0, "breach_hits": 0}


func _carve_late(id: String, at: Vector3, heading: Vector3, reach: float, pins: float, damage: float) -> Dictionary:
	var sector := _sector_cells(at, heading, reach, acos(PlayerBall.SKID_CONE), 0.0, Weapons.BREACH_INNER)
	var cells: Array = sector["cells"]
	var found := _terrain_near(at, cells)
	var shadows: Array = []
	var level := level_ground(found["faces"], at)
	var src: Array = found.get("merged", found["faces"])
	var merged: Array = TerrainFaces.merge_level(src, LEVEL_GROUND_DEG, LEVEL_TOLERANCE_DEG, LEVEL_DEVIATION) if level else TerrainFaces.merge(src)
	var cut_list := SectorCarver.cuts(at, merged, cells, shadows, sector["hull"])
	var start := Engine.get_physics_frames()
	var late := {"centre": _commit_beam(at, heading, reach, 0.0), "start": start, "due": start + LATE_TICKS, "sector": sector,
		"cell_cuts": [], "next": 0, "shaded": -1, "lit": [], "shadows": shadows, "id": id, "at": at, "heading": heading,
		"reach": reach, "pins": pins, "damage": damage, "level": level, "record": combat.ultimate.current_record() if combat.ultimate != null else {}}
	carve_stats["breach_started"] += 1
	late["shares"] = 0
	if found.has("unreadable"):
		late["result"] = []
		carve_stats["breach_uncut"] += 1
	elif cut_list.is_empty():
		late["result"] = cells
		carve_stats["breach_uncut"] += 1
	else:
		for cell in cells:
			(late["cell_cuts"] as Array).append(SectorCarver.cell_cuts(cut_list, cell))
	return late


func _shade_late(late: Dictionary, budget := -1) -> bool:
	if late.has("result"):
		return true
	if budget < 0:
		budget = late_work
	var cells: Array = late["sector"]["cells"]
	var cell_cuts: Array = late["cell_cuts"]
	var lit: Array = late["lit"]
	carver.shade_work = 0
	late["shares"] = int(late["shares"]) + 1
	carve_stats["shares"] += 1
	while int(late["next"]) < cells.size() and carver.shade_work < budget:
		var i: int = late["next"]
		lit.append_array(carver.shade_cell(late["at"], cell_cuts[i], [cells[i]]))
		late["next"] = i + 1
	late["work"] = int(late.get("work", 0)) + carver.shade_work
	if int(late["next"]) == cells.size():
		late["result"] = lit
		carve_stats["breach_flat" if int(late["shares"]) == 1 else "breach_slope"] += 1
	return late.has("result")


func _late_shape(late: Dictionary) -> Dictionary:
	return _sector_shape(late["sector"], late["result"], late["shadows"], late["centre"])


func _step_late(now := Engine.get_physics_frames()) -> void:
	for late in _late:
		if now > int(late["start"]) and now > int(late["shaded"]) and not late.has("result"):
			late["shaded"] = now
			if _shade_late(late):
				late["carved"] = now
	while not _late.is_empty() and _late[0].has("result") and now >= int(_late[0]["due"]) and now > int(_late[0].get("carved", -1)):
		var late: Dictionary = _late.pop_front()
		var result := _breach(_late_shape(late), late["at"], late["heading"], late["reach"], late["pins"], late["damage"])
		if combat.ultimate != null:
			combat.ultimate.report_landing(late["record"], late["id"], late["at"], result)


func _drop_late(report := false) -> void:
	var dropped := _late
	_late = []
	if report and combat.ultimate != null:
		for late in dropped:
			combat.ultimate.report_landing(late["record"], late["id"], late["at"], [0, 0.0])


func _step_piece(delta: float) -> void:
	_shoulder = maxf(0.0, _shoulder - delta)
	if _scar_left > 0.0:
		_scar_left -= delta
		if _scar_left <= 0.0:
			volume_indicator.clear("rivet_scar")
			volume_indicator.clear("rivet_breach")
	if _piece != "juggernaut_drive" or combat.ultimate == null or combat.ultimate.phase() != Ultimate.FLIGHT:
		return
	drive_step(ctx.player.ball_position())


func drive_reach() -> float:
	if _shoulder > 0.0:
		return Weapons.DRIVE_SHOULDER_REACH
	return Weapons.DRIVE_REACH + float(_knob("ult_volley", 0))


func drive_step(ball: Vector3) -> int:
	selected_shapes.clear()
	var heading := _flat(_heading()).normalized()
	var heft: float = Ultimate.HEFT_MULT[_class() - 1]
	var held = ctx.player.exceptions
	var rams := 0
	for enemy in _enemies():
		var to := _flat(enemy.global_position - ball)
		var closed_guard: bool = _warden(enemy) and not enemy.staggered()
		if closed_guard and _excepted.has(enemy):
			held.release(enemy)
			_excepted.erase(enemy)
		if enemy is PhysicsBody3D and not closed_guard and not _excepted.has(enemy) and to.length() < Weapons.DRIVE_WAVE_AHEAD * 2.0:
			held.hold(enemy)
			_excepted.append(enemy)
	var shape := _commit_sector(ball, heading, drive_reach(), PI, 0.0, ctx.player.tuning.RADIUS)
	_draw_shape("rivet_ram", shape)
	for enemy in select(shape):
		var to: Vector3 = enemy.global_position - ball
		var id: int = enemy.get_instance_id()
		if _rammed.has(id):
			continue
		_rammed[id] = true
		var damage: float = Weapons.DRIVE_DAMAGE * heft * Weapons.DRIVE_RAM_MULT * (Weapons.DRIVE_SHOULDER_MULT if _shoulder > 0.0 else 1.0)
		var side := Vector3(-heading.z, 0.0, heading.x)
		var outward := side * (1.0 if to.dot(side) >= 0.0 else -1.0)
		if _warden(enemy):
			combat.strike(enemy, "ram", ram_force(damage), "", "special")
		elif _boss(enemy):
			combat.strike(enemy, "ram", ram_force(damage * Ultimate.BOSS_MULT), "", "special")
		else:
			combat.apply_kit_hit(enemy, "ram", ram_force(damage), (outward + heading).normalized(), {"knock": Weapons.DRIVE_KNOCK * float(_knob("ult_pins", 1.0)), "source": "special", "impact": "overdrive"})
		rams += 1
	return rams


func _release_exceptions() -> void:
	var held = ctx.player.exceptions if ctx != null and ctx.player != null else null
	for enemy in _excepted:
		if held != null:
			held.release(enemy)
	_excepted.clear()


func _discover(id: String, after: String, at: Vector3) -> void:
	_cards[id] = {"after": after, "at": at, "queued": Engine.get_physics_frames()}


func _step_cards() -> void:
	for id in _cards.keys():
		var entry: Dictionary = _cards[id]
		var frame := Engine.get_physics_frames()
		if frame <= _card_frame or frame <= int(entry["queued"]):
			continue
		var after := String(entry["after"])
		if after == "":
			combat.discover(id, entry["at"])
		elif not combat.discover_when_known(id, after, entry["at"]):
			continue
		_cards.erase(id)
		_card_frame = frame
		break


func _physics_process(delta: float) -> void:
	if ctx == null or ctx.flow == null or not ctx.flow.in_play():
		return
	step(delta)


func step(delta: float) -> void:
	_clock += delta
	_warm_terrain()
	_step_pulses(delta)
	_step_haul(delta)
	_step_rail_grind(delta)
	_step_preview()
	_step_piece(delta)
	_step_late()
	_step_cuts()
	_step_cards()


const WARM_EVERY := 135
const WARM_REACH := 60.0


func _exit_tree() -> void:
	_drop_warm_volume()
	_drop_late()
	_drop_cuts()
	_disconnect_statics()
	for id in _shape_watched:
		var wr: WeakRef = _shape_watched[id]
		var s = wr.get_ref() if wr != null else null
		if s is Shape3D:
			var cb := _forget_shape_aabb.bind(int(id))
			if (s as Shape3D).changed.is_connected(cb):
				(s as Shape3D).changed.disconnect(cb)
	_shape_aabbs.clear()
	_shape_watched.clear()
	terrain.finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_drop_cuts()


func _drop_warm_volume() -> void:
	if is_instance_valid(_warm_volume):
		_warm_volume.queue_free()
	_warm_volume = null


func _prune_shape_caches() -> void:
	var dead: Array = []
	for id in _shape_watched:
		var wr: WeakRef = _shape_watched[id]
		if wr == null or wr.get_ref() == null:
			dead.append(id)
	for id in dead:
		_shape_watched.erase(id)
		_shape_aabbs.erase(id)


func _disconnect_statics() -> void:
	if _statics_tree != null and is_instance_valid(_statics_tree) and _statics_tree.node_added.is_connected(_on_tree_node_added):
		_statics_tree.node_added.disconnect(_on_tree_node_added)
	_statics_tree = null
	_statics_seeded = false
	_pending_colliders.clear()
	_moving_colliders.clear()
	_static_grid.clear()
	_compiled_by_id.clear()
	_bodies_by_shape.clear()
	_prune_shape_caches()


func _warm_static_index() -> void:
	_seed_statics()
	_drain_pending_colliders()
	_warm_volume_materials()


func _warm_volume_materials() -> void:
	_drop_warm_volume()
	if AppShell.headless() or ctx == null or ctx.root == null or not ctx.root.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.name = "RivetVolumeWarm"
	holder.scale = Vector3.ONE * 0.001
	var tri := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.05, 0.0, 0.0), Vector3(0.0, 0.0, 0.05)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	tri.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for aim in [false, true]:
		var iv := MeshInstance3D.new()
		iv.mesh = tri
		iv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		iv.extra_cull_margin = 16384.0
		iv.material_override = Indicator.material(aim)
		holder.add_child(iv)
	var raw_iv := MeshInstance3D.new()
	raw_iv.mesh = tri
	raw_iv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raw_iv.extra_cull_margin = 16384.0
	holder.add_child(raw_iv)
	ctx.root.add_child(holder)
	_warm_volume = holder
	if ctx.player != null:
		holder.global_position = ctx.player.ball_position() + Vector3.UP * 2.0
	_drop_warm_volume_later(holder)


func _drop_warm_volume_later(holder: Node3D) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for _i in 3:
		await tree.process_frame
	if is_instance_valid(holder):
		holder.queue_free()
	if _warm_volume == holder:
		_warm_volume = null


func _seed_statics() -> void:
	if _statics_seeded or ctx == null or ctx.root == null or not ctx.root.is_inside_tree():
		return
	_statics_seeded = true
	_pending_colliders.clear()
	_moving_colliders.clear()
	_static_grid.clear()
	_compiled_by_id.clear()
	_bodies_by_shape.clear()
	var stack: Array[Node] = [ctx.root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is PhysicsBody3D:
			_pending_colliders.append(cur as PhysicsBody3D)
		for child in cur.get_children():
			stack.append(child)
	_statics_tree = ctx.root.get_tree()
	if _statics_tree != null and not _statics_tree.node_added.is_connected(_on_tree_node_added):
		_statics_tree.node_added.connect(_on_tree_node_added)


func _on_tree_node_added(node: Node) -> void:
	if node is PhysicsBody3D:
		_pending_colliders.append(node)
	elif node is CollisionShape3D and node.get_parent() is PhysicsBody3D:
		_pending_colliders.append(node.get_parent())


func _shape_local_aabb(shape: Shape3D, watch := true) -> AABB:
	var id := shape.get_instance_id()
	if watch and _shape_aabbs.has(id):
		return _shape_aabbs[id]
	if watch and not _shape_watched.has(id):
		_shape_watched[id] = weakref(shape)
		var cb := _forget_shape_aabb.bind(id)
		if not shape.changed.is_connected(cb):
			shape.changed.connect(cb)
	var box := AABB()
	if shape is BoxShape3D:
		var s: Vector3 = (shape as BoxShape3D).size
		box = AABB(-s * 0.5, s)
	elif shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		box = AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	elif shape is SphereShape3D:
		var r: float = (shape as SphereShape3D).radius
		box = AABB(Vector3(-r, -r, -r), Vector3.ONE * (r * 2.0))
	elif shape is ConvexPolygonShape3D:
		var pts: PackedVector3Array = (shape as ConvexPolygonShape3D).points
		if not pts.is_empty():
			box = AABB(pts[0], Vector3.ZERO)
			for p in pts:
				box = box.expand(p)
	elif shape is ConcavePolygonShape3D:
		var faces: PackedVector3Array = (shape as ConcavePolygonShape3D).get_faces()
		if not faces.is_empty():
			box = AABB(faces[0], Vector3.ZERO)
			for p in faces:
				box = box.expand(p)
	if watch:
		_shape_aabbs[id] = box
	return box


func _collider_shape_world_aabb(collider: CollisionObject3D, shape: Shape3D, world_xf: Transform3D, watch := true) -> AABB:
	if shape is ConcavePolygonShape3D:
		var parent := collider.get_parent()
		if parent is VisualInstance3D:
			var vb := (parent as VisualInstance3D).get_aabb()
			if vb.size != Vector3.ZERO:
				return (parent as VisualInstance3D).global_transform * vb
	return world_xf * _shape_local_aabb(shape, watch)


func _forget_shape_aabb(id: int) -> void:
	_shape_aabbs.erase(id)
	var users: Dictionary = _bodies_by_shape.get(id, {})
	if users.is_empty():
		return
	for body_id in users.keys():
		var rec = _compiled_by_id.get(body_id)
		if rec == null:
			continue
		var body = rec["body"]
		_remove_static_rec(rec as Dictionary)
		if is_instance_valid(body):
			_pending_colliders.append(body)


func _remove_static_rec(rec: Dictionary) -> void:
	var id: int = rec["id"]
	for sid in rec.get("shape_ids", []):
		var users: Dictionary = _bodies_by_shape.get(sid, {})
		users.erase(id)
		if users.is_empty():
			_bodies_by_shape.erase(sid)
	for cell in rec["cells"]:
		var bucket: Array = _static_grid.get(cell, [])
		bucket.erase(rec)
		if bucket.is_empty():
			_static_grid.erase(cell)
	_compiled_by_id.erase(id)


func _compile_static_body(body: StaticBody3D) -> Dictionary:
	var id := body.get_instance_id()
	if _compiled_by_id.has(id):
		_remove_static_rec(_compiled_by_id[id] as Dictionary)
	var body_xf := body.global_transform
	var owners: Array = []
	var shape_ids: Array[int] = []
	var merged := AABB()
	var has_box := false
	for owner in body.get_shape_owners():
		var owner_xf := body_xf * body.shape_owner_get_transform(owner)
		var shapes: Array = []
		for i in body.shape_owner_get_shape_count(owner):
			var shape := body.shape_owner_get_shape(owner, i)
			if shape == null:
				continue
			var sid := shape.get_instance_id()
			if not shape_ids.has(sid):
				shape_ids.append(sid)
			var wa := _collider_shape_world_aabb(body, shape, owner_xf, true)
			shapes.append([shape, owner_xf, wa])
			merged = merged.merge(wa) if has_box else wa
			has_box = true
		if not shapes.is_empty():
			owners.append({"owner": owner, "shapes": shapes})
	var cells: Array[Vector2i] = []
	if has_box:
		var x0 := floori(merged.position.x / STATIC_CELL)
		var x1 := floori(merged.end.x / STATIC_CELL)
		var z0 := floori(merged.position.z / STATIC_CELL)
		var z1 := floori(merged.end.z / STATIC_CELL)
		for cx in range(x0, x1 + 1):
			for cz in range(z0, z1 + 1):
				cells.append(Vector2i(cx, cz))
	var rec := {"id": id, "body": body, "body_xf": body_xf, "owners": owners, "cells": cells, "shape_ids": shape_ids}
	_compiled_by_id[id] = rec
	for sid in shape_ids:
		if not _bodies_by_shape.has(sid):
			_bodies_by_shape[sid] = {}
		(_bodies_by_shape[sid] as Dictionary)[id] = true
	for cell in cells:
		if not _static_grid.has(cell):
			_static_grid[cell] = []
		(_static_grid[cell] as Array).append(rec)
	return rec


func _drain_pending_colliders() -> void:
	if _pending_colliders.is_empty():
		return
	var deferred: Array = []
	for col in _pending_colliders:
		if not is_instance_valid(col):
			continue
		if not col.is_inside_tree():
			deferred.append(col)
			continue
		if col.get_class() == "StaticBody3D" and not _moves(col):
			_compile_static_body(col as StaticBody3D)
		elif not _moving_colliders.has(col):
			_moving_colliders.append(col)
	_pending_colliders = deferred


func _world_shapes_in(box: AABB, static_only: bool) -> Array:
	_seed_statics()
	_drain_pending_colliders()
	var out: Array = []
	var seen := {}
	var x0 := floori(box.position.x / STATIC_CELL)
	var x1 := floori(box.end.x / STATIC_CELL)
	var z0 := floori(box.position.z / STATIC_CELL)
	var z1 := floori(box.end.z / STATIC_CELL)
	var stale: Array = []
	var recompile: Array = []
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var bucket: Array = _static_grid.get(Vector2i(cx, cz), [])
			for rec in bucket:
				var id: int = rec["id"]
				if seen.has(id):
					continue
				seen[id] = true
				var body = rec["body"]
				if not is_instance_valid(body):
					stale.append(rec)
					continue
				if not body.is_inside_tree() or (body.collision_layer & Hitscan.WORLD) == 0:
					continue
				if not body.global_transform.is_equal_approx(rec["body_xf"]):
					recompile.append(body)
					continue
				for o in rec["owners"]:
					if body.is_shape_owner_disabled(int(o["owner"])):
						continue
					for s in o["shapes"]:
						if box.intersects(s[2] as AABB):
							out.append([s[0], s[1]])
	for rec in stale:
		_remove_static_rec(rec as Dictionary)
	for body in recompile:
		var fresh := _compile_static_body(body as StaticBody3D)
		if (body.collision_layer & Hitscan.WORLD) == 0:
			continue
		for o in fresh["owners"]:
			if body.is_shape_owner_disabled(int(o["owner"])):
				continue
			for s in o["shapes"]:
				if box.intersects(s[2] as AABB):
					out.append([s[0], s[1]])
	if not static_only:
		var keep := 0
		for idx in _moving_colliders.size():
			var col = _moving_colliders[idx]
			if not is_instance_valid(col):
				continue
			_moving_colliders[keep] = col
			keep += 1
			if not col.is_inside_tree() or (col.collision_layer & Hitscan.WORLD) == 0:
				continue
			var col_obj := col as CollisionObject3D
			for owner in col_obj.get_shape_owners():
				if col_obj.is_shape_owner_disabled(owner):
					continue
				var xf := col_obj.global_transform * col_obj.shape_owner_get_transform(owner)
				for i in col_obj.shape_owner_get_shape_count(owner):
					var shape := col_obj.shape_owner_get_shape(owner, i)
					if shape != null and box.intersects(_collider_shape_world_aabb(col_obj, shape, xf, false)):
						out.append([shape, xf, true])
		if keep < _moving_colliders.size():
			_moving_colliders.resize(keep)
	return out


var warm_cycles := 0


func _warm_terrain() -> void:
	if Engine.get_physics_frames() % WARM_EVERY != 0 or ctx.player == null or not _rivet():
		return
	warm_cycle()


static func _moves(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur.is_in_group(MOVING_GROUP) or cur.is_in_group("enemy"):
			return true
		if cur != node and (cur is CharacterBody3D or cur is AnimatableBody3D or cur is RigidBody3D):
			return true
		cur = cur.get_parent()
	return false


func warm_cycle() -> void:
	warm_cycles += 1
	terrain.prune()
	var center: Vector3 = ctx.player.ball_position()
	var warm_box := AABB(center - Vector3.ONE * WARM_REACH, Vector3.ONE * (WARM_REACH * 2.0))
	for item in _world_shapes_in(warm_box, true):
		_terrain_entry(item[0] as Shape3D, item[1] as Transform3D)


func _clear_piece() -> void:
	_piece = ""
	_last_aim = Vector3.ZERO
	_cut = {}
	_rammed = {}
	_shoulder = 0.0
	_release_exceptions()
	if ctx != null:
		_clear_beams()
		volume_indicator.clear("rivet_wave")
		volume_indicator.clear("rivet_ram")


func _clear() -> void:
	_drop_warm_volume()
	selected_shapes.clear()
	_drop_late(true)
	_drop_cuts()
	pulses.clear()
	if not haul.is_empty():
		_end_haul(false)
	if not rail_ride.is_empty():
		_end_rail_ride(false)
	_rail_regrab_cd = 0.0
	_cached_stage = -999
	_cached_rails.clear()
	_extra_rails.clear()
	last_punch = {}
	_clear_piece()
	_scar_left = 0.0
	if ctx != null:
		for layer in ["rivet_line", "rivet_arrival", "rivet_haul", "rivet_rail", "rivet_scar", "rivet_breach", "rivet_wave", "rivet_ram"]:
			ctx.player.indicator.clear(layer)
			volume_indicator.clear(layer)
